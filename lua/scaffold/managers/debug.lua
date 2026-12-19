-- Debug command resolution and execution.
--
-- Runs interactive CLI debuggers in a terminal buffer. No debugger plugin or
-- adapter is required; languages without a usable CLI debugger return a clear
-- message instead of silently running the program.

local fs = require("scaffold.core.filesystem")
local process = require("scaffold.core.process")
local project_mod = require("scaffold.core.project")
local registry = require("scaffold.core.registry")
local validator = require("scaffold.core.validator")
local build = require("scaffold.managers.build")
local utils = require("scaffold.utils")

local M = {}

local function recorded(project)
  if project and project.id then
    return registry.get(project.id) or project
  end
  return project
end

local function extra_args(opts)
  if opts.args == nil then
    return {}
  end
  if type(opts.args) ~= "table" then
    return nil, "'args' must be a list of strings"
  end
  for index, value in ipairs(opts.args) do
    if type(value) ~= "string" or value == "" or value:find("%z") then
      return nil, ("debug argument %d must be a non-empty string"):format(index)
    end
  end
  return vim.deepcopy(opts.args)
end

local function append(list, values)
  for _, value in ipairs(values or {}) do
    list[#list + 1] = value
  end
  return list
end

local function make_spec(argv, path, note)
  local ok, err = validator.command(argv)
  if not ok then
    return nil, err
  end
  return {
    argv = argv,
    cwd = path,
    source = "heuristic",
    kind = "debug",
    confirm = false,
    note = note,
  }
end

local function native_debugger(opts, binary, args)
  local extra, extra_err = extra_args(opts)
  if not extra then
    return nil, extra_err
  end
  local debugger = opts.debugger
  if debugger ~= nil then
    if type(debugger) ~= "string" or debugger == "" then
      return nil, "'debugger' must be a non-empty string"
    end
    if not process.executable(debugger) then
      return nil, "debugger not found on PATH: " .. debugger
    end
    local argv
    if debugger:match("lldb") then
      argv = { debugger, "--", binary }
    else
      argv = { debugger, "--args", binary }
    end
    return append(argv, extra)
  end
  if process.executable("gdb") then
    local argv = { "gdb", "--args", binary }
    return append(argv, extra)
  end
  if process.executable("lldb") then
    local argv = { "lldb", "--", binary }
    return append(argv, extra)
  end
  return nil, "no CLI debugger found; install gdb/lldb or pass opts.debugger"
end

local function find_binary(path, project)
  local binary = build.find_binary(path, project)
  if binary then
    return binary
  end
  local names = {}
  if project and project.name then
    names[#names + 1] = utils.slugify(project.name)
    names[#names + 1] = project.name
    names[#names + 1] = project.name:gsub("[^%w_]", "_")
  end
  local cargo = fs.read(fs.join(path, "Cargo.toml"))
  if cargo then
    local package_name = cargo:match('%[package%][^%[]-name%s*=%s*"([^"]+)"')
    if package_name then
      names[#names + 1] = package_name
    end
  end
  local base = fs.basename(path)
  names[#names + 1] = utils.slugify(base)
  names[#names + 1] = base:gsub("[^%w_]", "_")
  for _, name in ipairs(names) do
    local candidate = fs.join(path, "target", "debug", name)
    if fs.is_file(candidate) and process.executable(candidate) then
      return "./target/debug/" .. name
    end
  end
  return nil
end

local function scan_java_main(dir, root, depth)
  if depth > 6 or not fs.is_dir(dir) then
    return nil
  end
  for _, entry in ipairs(fs.list_details(dir)) do
    if entry.name:sub(1, 1) ~= "." then
      local full = fs.join(dir, entry.name)
      if entry.type == "directory" or fs.is_dir(full) then
        local found = scan_java_main(full, root, depth + 1)
        if found then
          return found
        end
      elseif entry.name:match("%.java$") and fs.is_file(full) then
        local relative = full:sub(#root + 2):gsub("%.java$", ""):gsub("/", ".")
        return relative
      end
    end
  end
  return nil
end

local function java_main_class(project, path, opts)
  if opts.main_class ~= nil then
    if type(opts.main_class) ~= "string" or opts.main_class == "" then
      return nil, "'main_class' must be a non-empty string"
    end
    return opts.main_class
  end
  local package = project.options and project.options.package
  if type(package) == "string" and package ~= "" then
    local class = "Main"
    if project.template == "java-maven" or project.template == "java-gradle" then
      class = "App"
    elseif project.template == nil then
      class = nil
    end
    if class then
      return package .. "." .. class
    end
  end
  for _, relative_dir in ipairs({ "src/main/java", "src" }) do
    local root = fs.join(path, relative_dir)
    local found = scan_java_main(root, root, 0)
    if found then
      return found
    end
  end
  return nil, "could not determine Java main class; pass opts.main_class"
end

local function java_debug_spec(project, path, opts)
  local build_system = build.detect_build_system(path, project)
  local classpath
  if build_system == "maven" then
    classpath = "target/classes"
  elseif build_system == "gradle" then
    classpath = "build/classes/java/main"
    if fs.is_dir(fs.join(path, "build", "resources", "main")) then
      classpath = classpath .. ":build/resources/main"
    end
  elseif build_system == "javac" then
    classpath = "out"
  else
    classpath = "out"
  end
  if not fs.is_dir(fs.join(path, classpath:match("^[^:]+"))) then
    return nil, "compiled classes not found; run :ScaffoldBuild first"
  end
  if not process.executable("jdb") then
    return nil, "jdb was not found on PATH (install a JDK or use an opt-in DAP client)"
  end
  local main_class, class_err = java_main_class(project, path, opts)
  if not main_class then
    return nil, class_err
  end
  local extra, extra_err = extra_args(opts)
  if not extra then
    return nil, extra_err
  end
  local argv = { "jdb", "-classpath", classpath, main_class }
  append(argv, extra)
  local spec, spec_err = make_spec(argv, path)
  if not spec then
    return nil, spec_err
  end
  spec.note = "Starting jdb. Build first when classes change, then use `run` at the jdb prompt."
  return spec
end

local function python_debug_spec(project, path, opts)
  local run_spec, run_err = build.resolve(project, "run", {})
  if not run_spec then
    return nil, "could not resolve run command: " .. tostring(run_err)
  end
  local argv = run_spec.argv
  local extra, extra_err = extra_args(opts)
  if not extra then
    return nil, extra_err
  end
  local debug_argv
  if argv[1] == "uv" and argv[2] == "run" and argv[3] == "python" then
    debug_argv = { "uv", "run", "python", "-m", "pdb" }
    for index = 4, #argv do
      debug_argv[#debug_argv + 1] = argv[index]
    end
  elseif type(argv[1]) == "string" and (argv[1] == "python" or argv[1] == "python3" or argv[1]:match("python$")) then
    debug_argv = { argv[1], "-m", "pdb" }
    if argv[2] == "-m" and argv[3] then
      debug_argv[#debug_argv + 1] = "-m"
      debug_argv[#debug_argv + 1] = argv[3]
      for index = 4, #argv do
        debug_argv[#debug_argv + 1] = argv[index]
      end
    else
      for index = 2, #argv do
        debug_argv[#debug_argv + 1] = argv[index]
      end
    end
  else
    return nil, "could not map the project run command to pdb"
  end
  append(debug_argv, extra)
  local spec, spec_err = make_spec(debug_argv, run_spec.cwd or path)
  if not spec then
    return nil, spec_err
  end
  spec.note = "Starting Python pdb."
  return spec
end

local function package_script(path, script_name)
  local raw = fs.read(fs.join(path, "package.json"))
  if not raw then
    return nil
  end
  local ok, data = pcall(vim.json.decode, raw)
  if not ok or type(data) ~= "table" or type(data.scripts) ~= "table" then
    return nil
  end
  local script = data.scripts[script_name]
  if type(script) ~= "string" then
    return nil
  end
  for token in script:gmatch("%S+") do
    if not token:match("^%-") and token:match("%.[cm]?[jt]sx?$") then
      return token
    end
  end
  return nil
end

local function web_debug_spec(project, path, opts)
  local run_spec = build.resolve(project, "run", {}) or {}
  local argv = run_spec.argv or {}
  local script = nil
  for index = 2, #argv do
    if type(argv[index]) == "string" and argv[index]:match("%.[cm]?[jt]sx?$") then
      script = argv[index]
      break
    end
  end
  script = script or package_script(path, "start") or package_script(path, "dev")
  if not script then
    return nil, "could not determine a JavaScript/TypeScript entry point for debugging"
  end
  local extra, extra_err = extra_args(opts)
  if not extra then
    return nil, extra_err
  end
  local extension = script:match("%.([%w_]+)$")
  extension = extension and extension:lower() or ""
  local debug_script = script
  if extension == "ts" or extension == "tsx" or extension == "mts" or extension == "cts" then
    local dist = script:gsub("^src/", "dist/"):gsub("%.[cm]?tsx?$", ".js")
    if not fs.is_file(fs.join(path, dist)) then
      return nil, "compile TypeScript first (or use an editor DAP debugger) so node inspect can debug dist output"
    end
    debug_script = dist
  end
  if not process.executable("node") then
    return nil, "node was not found on PATH"
  end
  local debug_argv = { "node", "inspect", debug_script }
  append(debug_argv, extra)
  local spec, spec_err = make_spec(debug_argv, run_spec.cwd or path)
  if not spec then
    return nil, spec_err
  end
  spec.note = "Starting Node.js inspector. Type `help` at the debug prompt for commands."
  return spec
end

local function php_debug_spec(project, path, opts)
  local run_spec = build.resolve(project, "run", {}) or {}
  local argv = run_spec.argv or {}
  local script = "bin/main.php"
  if argv[1] == "php" and type(argv[2]) == "string" then
    script = argv[2]
  end
  local extra, extra_err = extra_args(opts)
  if not extra then
    return nil, extra_err
  end
  local phpdbg = opts.debugger or (process.executable("phpdbg") and "phpdbg" or nil)
  if not phpdbg then
    return nil, "phpdbg was not found on PATH; use an opt-in DAP debugger"
  end
  if not process.executable(phpdbg) then
    return nil, "debugger not found on PATH: " .. phpdbg
  end
  local debug_argv = { phpdbg, script }
  append(debug_argv, extra)
  local spec, spec_err = make_spec(debug_argv, path)
  if not spec then
    return nil, spec_err
  end
  spec.note = "Starting phpdbg."
  return spec
end

local function rust_debug_spec(project, path, opts)
  local binary = find_binary(path, project)
  if not binary then
    return nil, "no debug executable found; run :ScaffoldBuild first"
  end
  local debugger = opts.debugger
  if debugger == nil then
    if process.executable("rust-gdb") then
      debugger = "rust-gdb"
    elseif process.executable("gdb") then
      debugger = "gdb"
    elseif process.executable("lldb") then
      debugger = "lldb"
    end
  end
  if not debugger then
    return nil, "no CLI debugger found; install gdb/lldb or rust-gdb"
  end
  local extra, extra_err = extra_args(opts)
  if not extra then
    return nil, extra_err
  end
  if not process.executable(debugger) then
    return nil, "debugger not found on PATH: " .. debugger
  end
  local debug_argv
  if debugger:match("lldb") then
    debug_argv = { debugger, "--", binary }
  else
    debug_argv = { debugger, "--args", binary }
  end
  append(debug_argv, extra)
  local spec, spec_err = make_spec(debug_argv, path)
  if not spec then
    return nil, spec_err
  end
  spec.note = "Starting Rust debugger."
  return spec
end

function M.resolve(opts)
  opts = opts or {}
  local project = recorded(opts.project or project_mod.current())
  if not project then
    return nil, "no current project"
  end
  local path = fs.expand(project.path)
  if not fs.is_dir(path) then
    return nil, "project directory does not exist: " .. path
  end
  local language = project.language
  if language == "c" or language == "cpp" then
    local binary = build.find_binary(path, project)
    if not binary then
      return nil, "no executable found; run :ScaffoldBuild first"
    end
    local debug_argv, debug_err = native_debugger(opts, binary)
    if not debug_argv then
      return nil, debug_err
    end
    return make_spec(debug_argv, path, "Starting native debugger.")
  elseif language == "rust" then
    return rust_debug_spec(project, path, opts)
  elseif language == "java" then
    return java_debug_spec(project, path, opts)
  elseif language == "python" then
    return python_debug_spec(project, path, opts)
  elseif language == "javascript" or language == "typescript" or language == "bun" then
    return web_debug_spec(project, path, opts)
  elseif language == "php" then
    return php_debug_spec(project, path, opts)
  elseif language == "lua" then
    return nil, "no built-in Lua CLI debugger; use a DAP client with local-lua-debugger"
  elseif language == "dart" then
    return nil, "Dart CLI debugging needs a VM service client; use a DAP/VSCode-style debugger"
  end
  return nil, "debugging is not supported for language: " .. tostring(language)
end

function M.execute(opts)
  opts = opts or {}
  local spec, err = M.resolve(opts)
  if not spec then
    utils.warn("Scaffold: " .. tostring(err))
    return nil, err
  end
  if opts.confirm then
    local select = require("scaffold.ui.select")
    if not select.confirm(("Run debugger?\n\n  %s\n\nin %s?"):format(utils.display_argv(spec.argv), spec.cwd), { default = false }) then
      utils.notify("Scaffold: debug cancelled.")
      return nil, "cancelled"
    end
  end
  if spec.note then
    utils.notify(spec.note)
  end
  local job_id, buf = process.terminal(spec.argv, {
    cwd = spec.cwd,
    label = "debug",
    split = opts.split,
  })
  if not job_id then
    utils.error("Scaffold: could not start debugger: " .. tostring(buf))
    return nil, buf
  end
  utils.notify(("Scaffold debug: %s\ncwd: %s"):format(utils.display_argv(spec.argv), spec.cwd))
  return job_id, spec
end

return M
