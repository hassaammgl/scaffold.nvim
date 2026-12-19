-- Test discovery and per-file test command resolution.
--
-- Discovery is bounded to common test directories and source/test naming
-- patterns. Nothing is executed here; per-file commands are argv arrays run
-- through the normal Scaffold terminal workflow.

local fs = require("scaffold.core.filesystem")
local process = require("scaffold.core.process")
local project_mod = require("scaffold.core.project")
local python_env = require("scaffold.core.python_env")
local build = require("scaffold.managers.build")

local M = {}

local SKIP_DIRS = {
  ["."] = true,
  [".."] = true,
  [".git"] = true,
  [".hg"] = true,
  [".svn"] = true,
  ["node_modules"] = true,
  [".venv"] = true,
  ["venv"] = true,
  ["vendor"] = true,
  ["target"] = true,
  ["build"] = true,
  ["dist"] = true,
  [".dart_tool"] = true,
  [".idea"] = true,
  ["__pycache__"] = true,
}

local TEST_EXTENSIONS = {
  c = { c = true, h = true },
  cpp = { cpp = true, cc = true, cxx = true, hpp = true, hh = true, hxx = true },
  java = { java = true },
  javascript = { js = true, jsx = true, mjs = true, cjs = true },
  typescript = { ts = true, tsx = true, mts = true, cts = true },
  bun = { ts = true, tsx = true, js = true, jsx = true },
  python = { py = true },
  lua = { lua = true },
  rust = { rs = true },
  php = { php = true },
  dart = { dart = true },
}

local function language_for(project, path)
  if project and project.language then
    return project.language
  end
  local detected = require("scaffold.core.detector").detect(path)
  return detected and detected.language or nil
end

local function test_matcher(language, name)
  local lower = name:lower()
  if language == "python" then
    return lower:match("^test_.*%.py$") ~= nil or lower:match("_test%.py$") ~= nil
  end
  if language == "javascript" or language == "typescript" or language == "bun" then
    return lower:match("%.test%.[%w_]+$") ~= nil
      or lower:match("%.spec%.[%w_]+$") ~= nil
      or lower:match("_test%.[%w_]+$") ~= nil
      or lower:match("_spec%.[%w_]+$") ~= nil
  end
  if language == "php" then
    return lower:match("test%.php$") ~= nil
  end
  if language == "dart" then
    return lower:match("_test%.dart$") ~= nil
  end
  if language == "rust" then
    return lower:match("%.rs$") ~= nil
  end
  if language == "lua" then
    return lower:match("%.lua$") ~= nil
  end
  if language == "java" then
    return lower:match("%.java$") ~= nil
  end
  if language == "c" or language == "cpp" then
    return lower:match("test.*%.[ch]") ~= nil or lower:match("test.*%.cpp$") ~= nil
  end
  return false
end

local function scan_dir(root, dir, language, results, seen, depth, max_depth, limit)
  if depth > max_depth or #results >= limit then
    return
  end
  for _, entry in ipairs(fs.list_details(dir)) do
    if #results >= limit then
      return
    end
    if not SKIP_DIRS[entry.name] then
      local full = fs.join(dir, entry.name)
      if entry.type == "directory" or fs.is_dir(full) then
        scan_dir(root, full, language, results, seen, depth + 1, max_depth, limit)
      elseif fs.is_file(full) and test_matcher(language, entry.name) then
        local relative = full:sub(#root + 2)
        if not seen[full] then
          seen[full] = true
          results[#results + 1] = {
            path = full,
            relative = relative,
            name = entry.name,
            language = language,
          }
        end
      end
    end
  end
end

local function discover_dirs(language, path)
  if language == "java" then
    return { "src/test/java", "src/test", "test", "tests" }
  end
  if language == "javascript" or language == "typescript" or language == "bun" then
    return { "test", "tests", "__tests__", "spec", "src" }
  end
  if language == "python" then
    return { "tests", "test" }
  end
  if language == "lua" then
    return { "tests", "spec" }
  end
  if language == "rust" then
    return { "tests" }
  end
  if language == "php" then
    return { "tests", "test" }
  end
  if language == "dart" then
    return { "test", "tests" }
  end
  if language == "c" or language == "cpp" then
    return { "tests", "test" }
  end
  return {}
end

function M.discover(project, opts)
  opts = opts or {}
  project = project or project_mod.current()
  if not project then
    return {}, "no current project"
  end
  local path = fs.expand(project.path)
  if not fs.is_dir(path) then
    return {}, "project directory does not exist: " .. path
  end
  local language = language_for(project, path)
  if not language or not TEST_EXTENSIONS[language] then
    return {}, "no test discovery support for this project language"
  end
  local results = {}
  local seen = {}
  local limit = opts.limit or 200
  for _, relative_dir in ipairs(discover_dirs(language, path)) do
    local dir = fs.join(path, relative_dir)
    if fs.is_dir(dir) then
      scan_dir(path, dir, language, results, seen, 0, opts.max_depth or 5, limit)
    end
  end
  table.sort(results, function(a, b)
    return a.relative < b.relative
  end)
  return results
end

local function resolve_project_all(project, opts)
  return build.resolve(project, "test", opts)
end

local function relative_under(path, base)
  if not path or not base then
    return nil
  end
  local normalized_path = fs.normalize(path)
  local normalized_base = fs.normalize(base):gsub("/+$", "")
  local prefix = normalized_base .. "/"
  if normalized_path:sub(1, #prefix) == prefix then
    return normalized_path:sub(#prefix + 1)
  end
  return nil
end

local function first_executable(candidates)
  for _, candidate in ipairs(candidates) do
    if process.executable(candidate) then
      return candidate
    end
  end
  return nil
end

local function python_file_spec(project, path, file, opts)
  local info = python_env.info(path)
  local relative = file.relative
  local all_spec = resolve_project_all(project, opts)
  local all_argv = all_spec and all_spec.argv or {}
  local uses_unittest = false
  for _, arg in ipairs(all_argv) do
    if arg == "unittest" then
      uses_unittest = true
      break
    end
  end
  if uses_unittest then
    local python = info.python or "python3"
    local dir = fs.dirname(relative)
    if dir == "." or dir == "" then
      dir = "."
    end
    return {
      argv = { python, "-m", "unittest", "discover", "-s", dir, "-p", fs.basename(relative), "-v" },
      cwd = path,
      source = "test file",
      kind = "test",
      confirm = false,
    }
  end
  if info.uv and info.uv_available then
    return {
      argv = { "uv", "run", "pytest", relative, "-q" },
      cwd = path,
      source = "test file",
      kind = "test",
      confirm = false,
    }
  end
  local python = info.venv and info.venv.python or info.python or "python3"
  return {
    argv = { python, "-m", "pytest", relative, "-q" },
    cwd = path,
    source = "test file",
    kind = "test",
    confirm = false,
  }
end

local function java_file_spec(project, path, file, opts)
  local build_system = build.detect_build_system(path, project)
  local base = fs.basename(file.relative)
  local class = base:gsub("%.java$", "")
  local test_root = fs.join(path, "src", "test", "java")
  local fqn_relative = relative_under(file.path, test_root)
  local fqn = class
  if fqn_relative then
    fqn = fqn_relative:gsub("%.java$", ""):gsub("/", ".")
  end
  if build_system == "maven" then
    return {
      argv = { "mvn", "-q", "-Dtest=" .. class, "test" },
      cwd = path,
      source = "test file",
      kind = "test",
      confirm = false,
    }
  elseif build_system == "gradle" then
    return {
      argv = { "gradle", "test", "--tests", fqn },
      cwd = path,
      source = "test file",
      kind = "test",
      confirm = false,
    }
  end
  return nil, "no per-file test command for this Java project; use :ScaffoldTest to run all tests"
end

local function web_file_spec(project, path, file, opts)
  local language = file.language
  local relative = file.relative
  local extension = relative:match("%.([%w_]+)$")
  extension = extension and extension:lower() or ""
  local bun_project = language == "bun"
    or project.package_manager == "bun"
    or project.runtime == "bun"
    or fs.is_file(fs.join(path, "bun.lock"))
    or fs.is_file(fs.join(path, "bun.lockb"))
    or fs.is_file(fs.join(path, "bunfig.toml"))
  if bun_project then
    return {
      argv = { "bun", "test", relative },
      cwd = path,
      source = "test file",
      kind = "test",
      confirm = false,
    }
  end
  if language == "javascript" or extension == "js" or extension == "mjs" or extension == "cjs" then
    return {
      argv = { "node", "--test", relative },
      cwd = path,
      source = "test file",
      kind = "test",
      confirm = false,
    }
  end
  local tsx = fs.join(path, "node_modules", ".bin", "tsx")
  if fs.is_file(tsx) then
    return {
      argv = { "./node_modules/.bin/tsx", "--test", relative },
      cwd = path,
      source = "test file",
      kind = "test",
      confirm = false,
    }
  end
  return nil, "per-file TypeScript tests need local tsx; install dependencies or use :ScaffoldTest"
end

local function php_file_spec(project, path, file, opts)
  local phpunit = fs.join(path, "vendor", "bin", "phpunit")
  if fs.is_file(phpunit) then
    return {
      argv = { "php", "vendor/bin/phpunit", file.relative },
      cwd = path,
      source = "test file",
      kind = "test",
      confirm = false,
    }
  end
  return {
    argv = { "composer", "exec", "phpunit", "--", file.relative },
    cwd = path,
    source = "test file",
    kind = "test",
    confirm = false,
  }
end

local function lua_file_spec(project, path, file, opts)
  local all_spec = resolve_project_all(project, opts)
  local all_argv = all_spec and all_spec.argv or {}
  local uses_nvim = project.template == "lua-nvim-plugin"
  for _, arg in ipairs(all_argv) do
    if arg == "nvim" or (type(arg) == "string" and arg:match("/nvim$")) then
      uses_nvim = true
      break
    end
  end
  if uses_nvim then
    return {
      argv = { "nvim", "--headless", "--clean", "-u", "NONE", "-l", file.relative },
      cwd = path,
      source = "test file",
      kind = "test",
      confirm = false,
    }
  end
  if file.name:match("_spec%.lua$") and process.executable("busted") then
    return {
      argv = { "busted", file.relative },
      cwd = path,
      source = "test file",
      kind = "test",
      confirm = false,
    }
  end
  local lua = {
    project.runtime == "luajit" and "luajit" or "lua",
  }
  if not process.executable(lua[1]) then
    lua[1] = first_executable({ "lua", "luajit" })
  end
  if not lua[1] then
    return nil, "no Lua interpreter found on PATH"
  end
  lua[#lua + 1] = file.relative
  return {
    argv = lua,
    cwd = path,
    source = "test file",
    kind = "test",
    confirm = false,
  }
end

local function c_file_spec(project, path, file, opts)
  local build_system = build.detect_build_system(path, project)
  local stem = file.name:gsub("%.[^%.]+$", "")
  if build_system == "cmake" then
    return {
      argv = { "ctest", "--test-dir", "build", "-R", stem, "--output-on-failure" },
      cwd = path,
      source = "test file",
      kind = "test",
      confirm = false,
    }
  end
  return resolve_project_all(project, opts)
end

-- Returns a command spec for one test file, or nil, message.
function M.command(project, file, opts)
  opts = opts or {}
  project = project or project_mod.current()
  if not project then
    return nil, "no current project"
  end
  local path = fs.expand(project.path)
  if type(file) == "string" then
    local full = file
    if not full:match("^/") and not full:match("^%a:[/\\]") then
      full = fs.join(path, full)
    end
    full = fs.expand(full)
    file = {
      path = full,
      relative = relative_under(full, path) or fs.basename(full),
      name = fs.basename(full),
      language = language_for(project, path),
    }
  end
  if type(file) ~= "table" or type(file.relative) ~= "string" then
    return nil, "test file is required"
  end
  local language = file.language or language_for(project, path)
  file.language = language
  if language == "python" then
    return python_file_spec(project, path, file, opts)
  elseif language == "java" then
    return java_file_spec(project, path, file, opts)
  elseif language == "javascript" or language == "typescript" or language == "bun" then
    return web_file_spec(project, path, file, opts)
  elseif language == "php" then
    return php_file_spec(project, path, file, opts)
  elseif language == "lua" then
    return lua_file_spec(project, path, file, opts)
  elseif language == "c" or language == "cpp" then
    return c_file_spec(project, path, file, opts)
  elseif language == "rust" then
    local relative = file.relative
    if relative:match("^tests/") then
      local name = file.name:gsub("%.rs$", "")
      return {
        argv = { "cargo", "test", "--test", name },
        cwd = path,
        source = "test file",
        kind = "test",
        confirm = false,
      }
    end
    return resolve_project_all(project, opts)
  elseif language == "dart" then
    local pubspec = fs.read(fs.join(path, "pubspec.yaml")) or ""
    local tool = (project.build_system == "flutter" or pubspec:find("sdk:%s*flutter"))
        and "flutter"
      or "dart"
    return {
      argv = { tool, "test", file.relative },
      cwd = path,
      source = "test file",
      kind = "test",
      confirm = false,
    }
  end
  return resolve_project_all(project, opts)
end

return M
