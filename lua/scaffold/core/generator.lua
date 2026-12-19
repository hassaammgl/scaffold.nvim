-- Code generators for Java and C++ source items.
--
-- Generators are plan-first: validation and target paths are computed before
-- anything is written, and existing files are never overwritten unless
-- opts.overwrite is explicitly true.

local fs = require("scaffold.core.filesystem")
local utils = require("scaffold.utils")
local validator = require("scaffold.core.validator")

local M = {}

local LANGUAGE_KINDS = {
  c = { "header", "source" },
  cpp = { "class", "struct", "interface", "enum", "header", "source" },
  java = { "package", "class", "interface", "enum", "record", "annotation", "test" },
  javascript = { "module", "class", "function", "test" },
  typescript = { "module", "class", "interface", "type", "test" },
  bun = { "module", "class", "interface", "test" },
  python = { "package", "module", "class", "test" },
  lua = { "module", "test" },
  rust = { "module", "struct", "enum", "trait", "test" },
  php = { "class", "interface", "enum", "trait", "test" },
  dart = { "class", "enum", "mixin", "test" },
}

local LANGUAGE_IDS = {
  "c",
  "cpp",
  "java",
  "javascript",
  "typescript",
  "bun",
  "python",
  "lua",
  "rust",
  "php",
  "dart",
}

local JAVA_MARKERS = {
  "pom.xml",
  "build.gradle",
  "build.gradle.kts",
  "settings.gradle",
  "settings.gradle.kts",
  ".git",
}

local CPP_MARKERS = {
  "CMakeLists.txt",
  "compile_commands.json",
  "Makefile",
  "makefile",
  "GNUmakefile",
  ".git",
}

local JS_MARKERS = {
  "package.json",
  "tsconfig.json",
  "jsconfig.json",
  "bun.lock",
  "bun.lockb",
  "bunfig.toml",
  ".git",
}

local PYTHON_MARKERS = {
  "pyproject.toml",
  "requirements.txt",
  "setup.py",
  "setup.cfg",
  "uv.lock",
  ".git",
}

local LUA_MARKERS = {
  ".luarc.json",
  "stylua.toml",
  ".stylua.toml",
  ".luacheckrc",
  "Makefile",
  ".git",
}

local RUST_MARKERS = {
  "Cargo.toml",
  "Cargo.lock",
  "rust-toolchain.toml",
  "rust-toolchain",
  ".git",
}

local PHP_MARKERS = {
  "composer.json",
  "composer.lock",
  "phpunit.xml",
  "phpunit.xml.dist",
  ".git",
}

local DART_MARKERS = {
  "pubspec.yaml",
  "pubspec.lock",
  "analysis_options.yaml",
  ".git",
}

local CPP_KEYWORDS = {
  ["alignas"] = true,
  ["alignof"] = true,
  ["and"] = true,
  ["and_eq"] = true,
  ["asm"] = true,
  ["auto"] = true,
  ["bitand"] = true,
  ["bitor"] = true,
  ["bool"] = true,
  ["break"] = true,
  ["case"] = true,
  ["catch"] = true,
  ["char"] = true,
  ["char8_t"] = true,
  ["char16_t"] = true,
  ["char32_t"] = true,
  ["class"] = true,
  ["compl"] = true,
  ["concept"] = true,
  ["const"] = true,
  ["consteval"] = true,
  ["constexpr"] = true,
  ["constinit"] = true,
  ["const_cast"] = true,
  ["continue"] = true,
  ["co_await"] = true,
  ["co_return"] = true,
  ["co_yield"] = true,
  ["decltype"] = true,
  ["default"] = true,
  ["delete"] = true,
  ["do"] = true,
  ["double"] = true,
  ["dynamic_cast"] = true,
  ["else"] = true,
  ["enum"] = true,
  ["explicit"] = true,
  ["export"] = true,
  ["extern"] = true,
  ["false"] = true,
  ["float"] = true,
  ["for"] = true,
  ["friend"] = true,
  ["goto"] = true,
  ["if"] = true,
  ["inline"] = true,
  ["int"] = true,
  ["long"] = true,
  ["mutable"] = true,
  ["namespace"] = true,
  ["new"] = true,
  ["noexcept"] = true,
  ["not"] = true,
  ["not_eq"] = true,
  ["nullptr"] = true,
  ["operator"] = true,
  ["or"] = true,
  ["or_eq"] = true,
  ["private"] = true,
  ["protected"] = true,
  ["public"] = true,
  ["register"] = true,
  ["reinterpret_cast"] = true,
  ["requires"] = true,
  ["return"] = true,
  ["short"] = true,
  ["signed"] = true,
  ["sizeof"] = true,
  ["static"] = true,
  ["static_assert"] = true,
  ["static_cast"] = true,
  ["struct"] = true,
  ["switch"] = true,
  ["template"] = true,
  ["this"] = true,
  ["thread_local"] = true,
  ["throw"] = true,
  ["true"] = true,
  ["try"] = true,
  ["typedef"] = true,
  ["typeid"] = true,
  ["typename"] = true,
  ["union"] = true,
  ["unsigned"] = true,
  ["using"] = true,
  ["virtual"] = true,
  ["void"] = true,
  ["volatile"] = true,
  ["wchar_t"] = true,
  ["while"] = true,
  ["xor"] = true,
  ["xor_eq"] = true,
}

local function kinds_for(language)
  return LANGUAGE_KINDS[language] or {}
end

local function kind_supported(language, kind)
  for _, candidate in ipairs(kinds_for(language)) do
    if candidate == kind then
      return true
    end
  end
  return false
end

function M.kinds(language)
  local result = {}
  for _, kind in ipairs(kinds_for(language)) do
    result[#result + 1] = kind
  end
  return result
end

function M.languages()
  return vim.deepcopy(LANGUAGE_IDS)
end

local function valid_cpp_identifier(value)
  if type(value) ~= "string" or value == "" then
    return false
  end
  if not value:match("^[A-Za-z_][A-Za-z0-9_]*$") then
    return false
  end
  return not CPP_KEYWORDS[value]
end

local function split_double_colon(value)
  local parts = {}
  local pos = 1
  while true do
    local start_index = value:find("::", pos, true)
    if not start_index then
      parts[#parts + 1] = value:sub(pos)
      break
    end
    parts[#parts + 1] = value:sub(pos, start_index - 1)
    pos = start_index + 2
  end
  return parts
end

local function valid_cpp_namespace(value)
  if type(value) ~= "string" then
    return nil, "namespace must be a string"
  end
  if value == "" then
    return true, ""
  end
  local parts = split_double_colon(value)
  for _, part in ipairs(parts) do
    if not valid_cpp_identifier(part) then
      return nil, "invalid C++ namespace segment: " .. tostring(part)
    end
  end
  return true, table.concat(parts, "::")
end

local function parse_cpp_qualified_name(raw, opts)
  if type(raw) ~= "string" then
    return nil, "name must be a string"
  end
  local name = utils.trim(raw)
  if name == "" then
    return nil, "name is required"
  end
  local parts = split_double_colon(name)
  for _, part in ipairs(parts) do
    if not valid_cpp_identifier(part) then
      return nil, "invalid C++ identifier: " .. tostring(part)
    end
  end

  local namespace_option = opts.namespace
  if namespace_option ~= nil and type(namespace_option) ~= "string" then
    return nil, "'namespace' must be a string"
  end
  if namespace_option == "" then
    namespace_option = nil
  end

  if #parts > 1 then
    if namespace_option then
      return nil, "provide namespace in name or opts.namespace, not both"
    end
    local namespace = table.concat(parts, "::", 1, #parts - 1)
    return parts[#parts], namespace
  end

  local namespace = nil
  if namespace_option then
    local ok, normalized = valid_cpp_namespace(namespace_option)
    if not ok then
      return nil, normalized
    end
    if normalized ~= "" then
      namespace = normalized
    end
  end
  return parts[1], namespace
end

local function check_boolean_option(opts, key)
  if opts[key] ~= nil and type(opts[key]) ~= "boolean" then
    return nil, ("'%s' must be a boolean"):format(key)
  end
  return true
end

local function context_dir(opts)
  if opts.path ~= nil then
    if type(opts.path) ~= "string" or opts.path == "" then
      return nil, "'path' must be a non-empty string"
    end
    local expanded = fs.expand(opts.path)
    if fs.is_file(expanded) then
      return fs.dirname(expanded)
    end
    return expanded
  end

  local buf = vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(buf)
  if type(name) == "string" and name ~= "" and not name:match("^%a+://") then
    return fs.dirname(name)
  end
  return vim.uv.cwd()
end

local function ends_with(value, suffix)
  return #value >= #suffix and value:sub(-#suffix) == suffix
end

local function root_above_layout(dir, suffixes)
  for _, suffix in ipairs(suffixes) do
    if ends_with(dir, suffix) then
      local parent = dir:sub(1, #dir - #suffix)
      if parent ~= "" then
        return parent
      end
    end
    local index = dir:find(suffix .. "/", 1, true)
    if index and index > 1 then
      return dir:sub(1, index - 1)
    end
  end
  return nil
end

local function find_root(start, markers, suffixes, opts)
  if opts.root ~= nil then
    if type(opts.root) ~= "string" or opts.root == "" then
      return nil, "'root' must be a non-empty string"
    end
    local root = fs.expand(opts.root)
    if not fs.is_dir(root) then
      return nil, "project root does not exist: " .. root
    end
    return fs.normalize(root)
  end

  -- Prefer real build markers over .git. A plain Java/C++ source tree nested
  -- inside a Git monorepo should resolve to the directory above its src/ or
  -- include/ layout, not to the repository root.
  local build_markers = {}
  for _, marker in ipairs(markers) do
    if marker ~= ".git" then
      build_markers[#build_markers + 1] = marker
    end
  end
  local root = vim.fs.root(start, build_markers)
  if root then
    return fs.normalize(root)
  end
  local layout_root = root_above_layout(start, suffixes)
  if layout_root and fs.is_dir(layout_root) then
    return fs.normalize(layout_root)
  end
  root = vim.fs.root(start, markers)
  if root then
    return fs.normalize(root)
  end
  return fs.normalize(start)
end

local function resolve_subdir(root, value, option_name)
  if type(value) ~= "string" or value == "" then
    return nil, ("'%s' must be a non-empty string"):format(option_name)
  end
  local expanded = value
  if not expanded:match("^/") and not expanded:match("^%a:[/\\]") then
    expanded = fs.join(root, expanded)
  else
    expanded = fs.expand(expanded)
  end
  expanded = fs.normalize(expanded)
  if not fs.is_subpath(expanded, root) then
    return nil, ("'%s' must stay inside the project root"):format(option_name)
  end
  return expanded
end

local function join_relative(base, relative)
  local result = base
  for part in relative:gmatch("[^/]+") do
    result = fs.join(result, part)
  end
  return result
end

local function add_file(plan, path, content, opts)
  if not fs.is_subpath(path, plan.root) then
    return nil, "refusing to write outside project root: " .. path
  end
  if fs.exists(path) and opts.overwrite ~= true then
    return nil, "refusing to overwrite existing file: " .. path
  end
  plan.files[#plan.files + 1] = { path = path, content = content }
  return true
end

-- Java ---------------------------------------------------------------------

local function java_layout(start, opts)
  local root, err = find_root(start, JAVA_MARKERS, {
    "/src/main/java",
    "/src/test/java",
    "/src/main/resources",
    "/src/test/resources",
    "/src",
  }, opts)
  if not root then
    return nil, err
  end

  local build_tool = fs.is_file(fs.join(root, "pom.xml"))
    or fs.is_file(fs.join(root, "build.gradle"))
    or fs.is_file(fs.join(root, "build.gradle.kts"))
    or fs.is_file(fs.join(root, "settings.gradle"))
    or fs.is_file(fs.join(root, "settings.gradle.kts"))
  local standard_layout = build_tool
    or fs.is_dir(fs.join(root, "src", "main", "java"))
    or fs.is_dir(fs.join(root, "src", "test", "java"))

  local main_source
  if opts.source_root ~= nil then
    local resolved, resolve_err = resolve_subdir(root, opts.source_root, "source_root")
    if not resolved then
      return nil, resolve_err
    end
    main_source = resolved
  elseif standard_layout then
    main_source = fs.join(root, "src", "main", "java")
  else
    main_source = fs.join(root, "src")
  end

  local test_source
  if opts.test_source_root ~= nil then
    local resolved, resolve_err = resolve_subdir(root, opts.test_source_root, "test_source_root")
    if not resolved then
      return nil, resolve_err
    end
    test_source = resolved
  elseif standard_layout then
    test_source = fs.join(root, "src", "test", "java")
  else
    test_source = main_source
  end

  return {
    root = root,
    source_root = main_source,
    test_source_root = test_source,
    build_tool = build_tool,
  }
end

local function package_from_path(start, source_root)
  local source = fs.normalize(source_root)
  local dir = fs.normalize(start)
  if dir == source then
    return ""
  end
  local prefix = source .. "/"
  if dir:sub(1, #prefix) ~= prefix then
    return nil
  end
  local relative = dir:sub(#prefix + 1)
  if relative == "" then
    return ""
  end
  return (relative:gsub("/", "."))
end

local function infer_java_package(start, layout, kind)
  local primary = kind == "test" and layout.test_source_root or layout.source_root
  local package = package_from_path(start, primary)
  if package then
    return package
  end
  local secondary = kind == "test" and layout.source_root or layout.test_source_root
  package = package_from_path(start, secondary)
  if package then
    return package
  end
  return ""
end

local function package_directory(source_root, package)
  local directory = source_root
  if package ~= "" then
    for segment in package:gmatch("[^%.]+") do
      directory = fs.join(directory, segment)
    end
  end
  return directory
end

local function java_content(kind, simple_name, package, opts)
  local lines = {}
  if package ~= "" then
    lines[#lines + 1] = "package " .. package .. ";"
    lines[#lines + 1] = ""
  end

  if kind == "test" then
    lines[#lines + 1] = "import org.junit.jupiter.api.Test;"
    lines[#lines + 1] = ""
    local modifier = opts.public == true and "public " or ""
    lines[#lines + 1] = modifier .. "class " .. simple_name .. " {"
    lines[#lines + 1] = "    @Test"
    lines[#lines + 1] = "    void placeholder() {"
    lines[#lines + 1] = "    }"
    lines[#lines + 1] = "}"
  else
    local modifier = opts.public ~= false and "public " or ""
    if kind == "class" then
      lines[#lines + 1] = modifier .. "class " .. simple_name .. " {"
      lines[#lines + 1] = "}"
    elseif kind == "interface" then
      lines[#lines + 1] = modifier .. "interface " .. simple_name .. " {"
      lines[#lines + 1] = "}"
    elseif kind == "enum" then
      lines[#lines + 1] = modifier .. "enum " .. simple_name .. " {"
      lines[#lines + 1] = "}"
    elseif kind == "record" then
      lines[#lines + 1] = modifier .. "record " .. simple_name .. "() {"
      lines[#lines + 1] = "}"
    elseif kind == "annotation" then
      lines[#lines + 1] = modifier .. "@interface " .. simple_name .. " {"
      lines[#lines + 1] = "}"
    else
      return nil
    end
  end
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function java_plan(kind, name, opts)
  if opts.package ~= nil and type(opts.package) ~= "string" then
    return nil, "'package' must be a string"
  end
  for _, key in ipairs({ "package_info", "public" }) do
    local ok, err = check_boolean_option(opts, key)
    if not ok then
      return nil, err
    end
  end

  local start, context_err = context_dir(opts)
  if not start then
    return nil, context_err
  end
  local layout, layout_err = java_layout(start, opts)
  if not layout then
    return nil, layout_err
  end

  local plan = {
    language = "java",
    kind = kind,
    root = layout.root,
    source_root = layout.source_root,
    test_source_root = layout.test_source_root,
    files = {},
    directories = {},
  }

  if kind == "package" then
    if type(name) ~= "string" then
      return nil, "package name must be a string"
    end
    local package_ok, package_or_err = validator.java_package(name)
    if not package_ok then
      return nil, package_or_err
    end
    local package = package_or_err
    local directory = package_directory(layout.source_root, package)
    plan.name = package
    plan.package = package
    plan.directory = directory
    plan.path = directory
    plan.directories[#plan.directories + 1] = directory
    if opts.package_info == true then
      local content = table.concat({
        "/**",
        (" * %s package."):format(package),
        " */",
        ("package %s;"):format(package),
        "",
      }, "\n")
      local ok, file_err = add_file(plan, fs.join(directory, "package-info.java"), content, opts)
      if not ok then
        return nil, file_err
      end
      plan.path = plan.files[1].path
    end
    return plan
  end

  if type(name) ~= "string" then
    return nil, "name must be a string"
  end
  local raw_name = utils.trim(name)
  if raw_name:sub(-5) == ".java" then
    raw_name = raw_name:sub(1, -6)
  end
  if raw_name == "" then
    return nil, "name is required"
  end

  local package_prefix, simple_name = raw_name:match("^(.+)%.([^%.]+)$")
  local package
  if package_prefix then
    if opts.package ~= nil and opts.package ~= package_prefix then
      return nil, "package in name does not match opts.package"
    end
    package = package_prefix
  else
    simple_name = raw_name
    if opts.package ~= nil then
      package = opts.package
    else
      package = infer_java_package(start, layout, kind)
    end
  end

  local identifier_ok, identifier_or_err = validator.java_identifier(simple_name)
  if not identifier_ok then
    return nil, identifier_or_err
  end
  local package_ok, package_or_err = validator.java_package(package, { allow_empty = true })
  if not package_ok then
    return nil, package_or_err
  end
  package = package_or_err

  local source_root = kind == "test" and layout.test_source_root or layout.source_root
  local directory = package_directory(source_root, package)
  local target = fs.join(directory, simple_name .. ".java")
  local content = java_content(kind, simple_name, package, opts)
  if not content then
    return nil, "unknown Java kind: " .. tostring(kind)
  end
  local ok, file_err = add_file(plan, target, content, opts)
  if not ok then
    return nil, file_err
  end

  plan.name = simple_name
  plan.package = package
  plan.source_root = source_root
  plan.directory = directory
  plan.path = target
  return plan
end

-- C++ ----------------------------------------------------------------------

local function cpp_layout(start, opts)
  local root, err = find_root(start, CPP_MARKERS, { "/include", "/src", "/source" }, opts)
  if not root then
    return nil, err
  end

  local source_dir
  if opts.source_dir ~= nil then
    local resolved, resolve_err = resolve_subdir(root, opts.source_dir, "source_dir")
    if not resolved then
      return nil, resolve_err
    end
    source_dir = resolved
  else
    local src = fs.join(root, "src")
    local source = fs.join(root, "source")
    if fs.is_dir(src) then
      source_dir = src
    elseif fs.is_dir(source) then
      source_dir = source
    else
      source_dir = src
    end
  end

  local include_root = fs.join(root, "include")
  local header_dir
  if opts.header_dir ~= nil then
    local resolved, resolve_err = resolve_subdir(root, opts.header_dir, "header_dir")
    if not resolved then
      return nil, resolve_err
    end
    header_dir = resolved
  elseif fs.is_dir(include_root) then
    local dirs = {}
    local files = {}
    for _, entry in ipairs(fs.list_details(include_root)) do
      if entry.name:sub(1, 1) ~= "." then
        if entry.type == "directory" then
          dirs[#dirs + 1] = entry.name
        else
          files[#files + 1] = entry.name
        end
      end
    end
    if #dirs == 1 and #files == 0 then
      header_dir = fs.join(include_root, dirs[1])
    else
      header_dir = include_root
    end
  else
    header_dir = source_dir
  end

  return {
    root = root,
    source_dir = source_dir,
    header_dir = header_dir,
    include_root = include_root,
  }
end

local function relative_to(base, path)
  local normalized_base = fs.normalize(base)
  local normalized_path = fs.normalize(path)
  if normalized_path == normalized_base then
    return ""
  end
  local prefix = normalized_base .. "/"
  if normalized_path:sub(1, #prefix) == prefix then
    return normalized_path:sub(#prefix + 1)
  end
  return nil
end

local function path_segments(path)
  local segments = {}
  for segment in fs.normalize(path):gmatch("[^/]+") do
    segments[#segments + 1] = segment
  end
  return segments
end

-- Relative path from a directory to a target file (used for quoted includes
-- when the header is not under include/).
local function relative_path_between(from_dir, target)
  local from = path_segments(from_dir)
  local to = path_segments(target)
  local common = 0
  while common < #from and common < #to and from[common + 1] == to[common + 1] do
    common = common + 1
  end
  local parts = {}
  for _ = common + 1, #from do
    parts[#parts + 1] = ".."
  end
  for index = common + 1, #to do
    parts[#parts + 1] = to[index]
  end
  return table.concat(parts, "/")
end

local function header_include_path(header_path, source_path, layout)
  local relative_include = relative_to(layout.include_root, header_path)
  if relative_include and relative_include ~= "" then
    return relative_include
  end
  local relative_source = relative_path_between(fs.dirname(source_path), header_path)
  if relative_source ~= "" then
    return relative_source
  end
  return fs.basename(header_path)
end

local function cpp_file_name(raw, default_ext)
  if type(raw) ~= "string" then
    return nil, "name must be a string"
  end
  local value = utils.trim(raw)
  if value == "" then
    return nil, "name is required"
  end
  local normalized = value:gsub("\\", "/")
  if normalized:sub(-1) == "/" then
    return nil, "invalid file name: " .. value
  end
  local basename = fs.basename(normalized)
  if
    basename == ""
    or basename == "."
    or basename == ".."
    or basename:sub(1, 1) == "."
    or basename:sub(-1) == "."
  then
    return nil, "invalid file name: " .. value
  end
  local extension = basename:match("%.([^%.]+)$")
  if extension then
    if not extension:match("^[%a][%w_]*$") then
      return nil, "invalid file extension in: " .. value
    end
  else
    normalized = normalized .. "." .. default_ext
  end
  local ok, relative_or_err = validator.relative_path(normalized)
  if not ok then
    return nil, relative_or_err
  end
  return relative_or_err
end

local function push_namespace_open(lines, namespace)
  if namespace and namespace ~= "" then
    lines[#lines + 1] = "namespace " .. namespace .. " {"
    lines[#lines + 1] = ""
  end
end

local function push_namespace_close(lines, namespace)
  if namespace and namespace ~= "" then
    lines[#lines + 1] = ""
    lines[#lines + 1] = "} // namespace " .. namespace
  end
end

local function cpp_type_header(kind, simple_name, namespace, opts)
  local lines = { "#pragma once", "" }
  push_namespace_open(lines, namespace)
  if kind == "class" or kind == "struct" then
    lines[#lines + 1] = kind .. " " .. simple_name .. " {"
    if kind == "class" then
      lines[#lines + 1] = "public:"
    end
    if opts.header_only == true then
      lines[#lines + 1] = "    " .. simple_name .. "() = default;"
      lines[#lines + 1] = "    ~" .. simple_name .. "() = default;"
    else
      lines[#lines + 1] = "    " .. simple_name .. "();"
      lines[#lines + 1] = "    ~" .. simple_name .. "();"
    end
    lines[#lines + 1] = "};"
  elseif kind == "interface" then
    lines[#lines + 1] = "class " .. simple_name .. " {"
    lines[#lines + 1] = "public:"
    lines[#lines + 1] = "    virtual ~" .. simple_name .. "() = default;"
    lines[#lines + 1] = ""
    lines[#lines + 1] = "    " .. simple_name .. "(const " .. simple_name .. "&) = delete;"
    lines[#lines + 1] = "    " .. simple_name .. "& operator=(const " .. simple_name .. "&) = delete;"
    lines[#lines + 1] = "    " .. simple_name .. "(" .. simple_name .. "&&) = delete;"
    lines[#lines + 1] = "    " .. simple_name .. "& operator=(" .. simple_name .. "&&) = delete;"
    lines[#lines + 1] = ""
    lines[#lines + 1] = "protected:"
    lines[#lines + 1] = "    " .. simple_name .. "() = default;"
    lines[#lines + 1] = "};"
  elseif kind == "enum" then
    local keyword = opts.scoped == false and "enum" or "enum class"
    lines[#lines + 1] = keyword .. " " .. simple_name .. " {"
    lines[#lines + 1] = "};"
  else
    return nil
  end
  push_namespace_close(lines, namespace)
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function cpp_type_source(simple_name, include_path, namespace)
  local lines = { ('#include "%s"'):format(include_path), "" }
  push_namespace_open(lines, namespace)
  lines[#lines + 1] = simple_name .. "::" .. simple_name .. "() = default;"
  lines[#lines + 1] = ""
  lines[#lines + 1] = simple_name .. "::~" .. simple_name .. "() = default;"
  push_namespace_close(lines, namespace)
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function cpp_header_content(namespace)
  local lines = { "#pragma once", "" }
  if namespace and namespace ~= "" then
    lines[#lines + 1] = "namespace " .. namespace .. " {"
    lines[#lines + 1] = ""
    lines[#lines + 1] = "} // namespace " .. namespace
    lines[#lines + 1] = ""
  end
  return table.concat(lines, "\n")
end

local function cpp_source_content(include_path, namespace)
  local lines = { ('#include "%s"'):format(include_path) }
  if namespace and namespace ~= "" then
    lines[#lines + 1] = ""
    lines[#lines + 1] = "namespace " .. namespace .. " {"
    lines[#lines + 1] = ""
    lines[#lines + 1] = "} // namespace " .. namespace
  end
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function cpp_plan(kind, name, opts)
  local header_ext = opts.header_ext or "hpp"
  local source_ext = opts.source_ext or "cpp"
  if type(header_ext) ~= "string" then
    return nil, "'header_ext' must be a string"
  end
  if type(source_ext) ~= "string" then
    return nil, "'source_ext' must be a string"
  end
  header_ext = header_ext:gsub("^%.", "")
  source_ext = source_ext:gsub("^%.", "")
  if not header_ext:match("^[%a][%w_]*$") then
    return nil, "invalid 'header_ext': " .. header_ext
  end
  if not source_ext:match("^[%a][%w_]*$") then
    return nil, "invalid 'source_ext': " .. source_ext
  end
  for _, key in ipairs({ "header_only", "scoped" }) do
    local ok, err = check_boolean_option(opts, key)
    if not ok then
      return nil, err
    end
  end

  local start, context_err = context_dir(opts)
  if not start then
    return nil, context_err
  end
  local layout, layout_err = cpp_layout(start, opts)
  if not layout then
    return nil, layout_err
  end

  local plan = {
    language = "cpp",
    kind = kind,
    root = layout.root,
    source_root = layout.source_dir,
    files = {},
    directories = {},
  }

  if kind == "header" or kind == "source" then
    local namespace = nil
    if opts.namespace ~= nil then
      if type(opts.namespace) ~= "string" then
        return nil, "'namespace' must be a string"
      end
      local namespace_ok, namespace_or_err = valid_cpp_namespace(opts.namespace)
      if not namespace_ok then
        return nil, namespace_or_err
      end
      if namespace_or_err ~= "" then
        namespace = namespace_or_err
      end
    end

    local default_ext = kind == "header" and header_ext or source_ext
    local relative, file_err = cpp_file_name(name, default_ext)
    if not relative then
      return nil, file_err
    end
    local base_dir = kind == "header" and layout.header_dir or layout.source_dir
    local target = join_relative(base_dir, relative)
    local content
    if kind == "header" then
      content = cpp_header_content(namespace)
    else
      local relative_without_ext = relative:gsub("%.[^%.]+$", "")
      local header_candidate = join_relative(layout.header_dir, relative_without_ext .. "." .. header_ext)
      content = cpp_source_content(header_include_path(header_candidate, target, layout), namespace)
    end
    local ok, add_err = add_file(plan, target, content, opts)
    if not ok then
      return nil, add_err
    end
    plan.name = fs.basename(relative)
    plan.namespace = namespace
    plan.directory = fs.dirname(target)
    plan.path = target
    return plan
  end

  local simple_name, namespace_or_err = parse_cpp_qualified_name(name, opts)
  if not simple_name then
    return nil, namespace_or_err
  end
  local namespace = namespace_or_err

  local header_path = join_relative(layout.header_dir, simple_name .. "." .. header_ext)
  local header_content = cpp_type_header(kind, simple_name, namespace, opts)
  if not header_content then
    return nil, "unknown C++ kind: " .. tostring(kind)
  end
  local ok, header_err = add_file(plan, header_path, header_content, opts)
  if not ok then
    return nil, header_err
  end

  if (kind == "class" or kind == "struct") and opts.header_only ~= true then
    local source_path = join_relative(layout.source_dir, simple_name .. "." .. source_ext)
    local include_path = header_include_path(header_path, source_path, layout)
    local source_content = cpp_type_source(simple_name, include_path, namespace)
    local source_ok, source_err = add_file(plan, source_path, source_content, opts)
    if not source_ok then
      return nil, source_err
    end
  end

  plan.name = simple_name
  plan.namespace = namespace
  plan.directory = fs.dirname(header_path)
  plan.path = header_path
  return plan
end

-- Shared helpers for additional languages ---------------------------------

local function strip_extension(value)
  return (value:gsub("%.[^%./]+$", ""))
end

local function clean_identifier(raw, fallback)
  local value = strip_extension(fs.basename(tostring(raw or "")))
  value = value:gsub("[^%w_]", "_")
  if value == "" then
    value = fallback or "item"
  end
  if value:match("^%d") then
    value = "_" .. value
  end
  return value
end

local function pascal_identifier(raw, fallback)
  local base = strip_extension(fs.basename(tostring(raw or "")))
  local parts = {}
  for part in base:gmatch("[%w]+") do
    parts[#parts + 1] = part:sub(1, 1):upper() .. part:sub(2)
  end
  if #parts == 0 then
    return clean_identifier(raw, fallback)
  end
  local value = table.concat(parts)
  if value:match("^%d") then
    value = "_" .. value
  end
  return value
end

local function snake_identifier(raw, fallback)
  local base = strip_extension(fs.basename(tostring(raw or "")))
  base = base:gsub("([a-z0-9])([A-Z])", "%1_%2")
  base = base:gsub("[^%w_]", "_"):lower()
  base = base:gsub("_+", "_"):gsub("^_+", ""):gsub("_+$", "")
  if base == "" then
    base = "item"
  end
  if base:match("^%d") then
    base = "_" .. base
  end
  return base
end

local function normalize_source_path(raw, default_ext)
  if type(raw) ~= "string" then
    return nil, "name must be a string"
  end
  local value = utils.trim(raw):gsub("\\", "/")
  if value == "" then
    return nil, "name is required"
  end
  if value:sub(-1) == "/" then
    return nil, "invalid file name: " .. raw
  end
  local basename = fs.basename(value)
  if
    basename == ""
    or basename == "."
    or basename == ".."
    or basename:sub(1, 1) == "."
    or basename:sub(-1) == "."
  then
    return nil, "invalid file name: " .. raw
  end
  local extension = basename:match("%.([^%.]+)$")
  if extension then
    if not extension:match("^[%a][%w_]*$") then
      return nil, "invalid file extension in: " .. raw
    end
  else
    value = value .. "." .. default_ext
  end
  local ok, relative_or_err = validator.relative_path(value)
  if not ok then
    return nil, relative_or_err
  end
  return relative_or_err
end

local function dotted_path(raw)
  local value = utils.trim(raw):gsub("\\", "/")
  value = value:gsub("%.", "/")
  return value
end

local function simple_name(raw)
  local value = utils.trim(raw):gsub("\\", "/")
  return not value:find("/", 1, true) and not value:find(".", 1, true)
end

local function first_existing_dir(root, names, fallback)
  for _, name in ipairs(names) do
    local candidate = fs.join(root, name)
    if fs.is_dir(candidate) then
      return candidate
    end
  end
  if fallback then
    return fs.join(root, fallback)
  end
  return root
end

local function base_for_name(start, source_root, raw)
  if simple_name(raw) and fs.is_subpath(start, source_root) and fs.is_dir(start) then
    return start
  end
  return source_root
end

local function new_plan(language, kind, layout)
  return {
    language = language,
    kind = kind,
    root = layout.root,
    source_root = layout.source_root,
    test_source_root = layout.test_source_root,
    files = {},
    directories = {},
  }
end

local function finish_plan(plan, target, content, opts)
  local ok, file_err = add_file(plan, target, content, opts)
  if not ok then
    return nil, file_err
  end
  plan.directory = fs.dirname(target)
  plan.path = target
  return plan
end

-- C ------------------------------------------------------------------------

local function c_plan(kind, name, opts)
  local header_ext = opts.header_ext or "h"
  local source_ext = opts.source_ext or "c"
  if type(header_ext) ~= "string" then
    return nil, "'header_ext' must be a string"
  end
  if type(source_ext) ~= "string" then
    return nil, "'source_ext' must be a string"
  end
  header_ext = header_ext:gsub("^%.", "")
  source_ext = source_ext:gsub("^%.", "")
  if not header_ext:match("^[%a][%w_]*$") then
    return nil, "invalid 'header_ext': " .. header_ext
  end
  if not source_ext:match("^[%a][%w_]*$") then
    return nil, "invalid 'source_ext': " .. source_ext
  end

  local start, context_err = context_dir(opts)
  if not start then
    return nil, context_err
  end
  local layout, layout_err = cpp_layout(start, opts)
  if not layout then
    return nil, layout_err
  end

  local plan = new_plan("c", kind, {
    root = layout.root,
    source_root = layout.source_dir,
    test_source_root = layout.source_dir,
  })
  local default_ext = kind == "header" and header_ext or source_ext
  local relative, file_err = normalize_source_path(name, default_ext)
  if not relative then
    return nil, file_err
  end
  local base_dir = kind == "header" and layout.header_dir or layout.source_dir
  local target = join_relative(base_dir, relative)
  local content
  if kind == "header" then
    local guard = strip_extension(fs.basename(relative)):upper():gsub("[^A-Z0-9]", "_") .. "_H"
    content = table.concat({
      "#ifndef " .. guard,
      "#define " .. guard,
      "",
      "#endif // " .. guard,
      "",
    }, "\n")
  else
    local relative_without_ext = relative:gsub("%.[^%.]+$", "")
    local header_candidate = join_relative(layout.header_dir, relative_without_ext .. "." .. header_ext)
    content = ('#include "%s"\n\n'):format(header_include_path(header_candidate, target, layout))
  end
  local ok, add_err = add_file(plan, target, content, opts)
  if not ok then
    return nil, add_err
  end
  plan.name = strip_extension(fs.basename(relative))
  plan.directory = fs.dirname(target)
  plan.path = target
  return plan
end

-- JavaScript / TypeScript / Bun -------------------------------------------

local WEB_EXTENSIONS = {
  js = true,
  jsx = true,
  mjs = true,
  cjs = true,
  ts = true,
  tsx = true,
  mts = true,
  cts = true,
}

local function web_layout(start, opts, language)
  local root = find_root(start, JS_MARKERS, { "/src", "/lib", "/test", "/tests", "/__tests__" }, opts)
  if not root then
    return nil, "project root not found"
  end
  local source_root
  if opts.source_root ~= nil then
    local resolved, err = resolve_subdir(root, opts.source_root, "source_root")
    if not resolved then
      return nil, err
    end
    source_root = resolved
  else
    source_root = first_existing_dir(root, { "src", "lib", "app" })
  end
  local test_root
  if opts.test_source_root ~= nil then
    local resolved, err = resolve_subdir(root, opts.test_source_root, "test_source_root")
    if not resolved then
      return nil, err
    end
    test_root = resolved
  else
    test_root = first_existing_dir(root, { "test", "tests", "__tests__" }, "test")
  end
  local package_text = fs.read(fs.join(root, "package.json")) or ""
  local bun = language == "bun"
    or fs.is_file(fs.join(root, "bun.lock"))
    or fs.is_file(fs.join(root, "bun.lockb"))
    or fs.is_file(fs.join(root, "bunfig.toml"))
    or package_text:find('"bun test"', 1, true) ~= nil
  return {
    root = root,
    source_root = source_root,
    test_source_root = test_root,
    bun = bun,
  }
end

local function web_plan(language, kind, name, opts)
  if type(name) ~= "string" then
    return nil, "name must be a string"
  end
  local start, context_err = context_dir(opts)
  if not start then
    return nil, context_err
  end
  local layout, layout_err = web_layout(start, opts, language)
  if not layout then
    return nil, layout_err
  end
  local default_ext = language == "javascript" and "js" or "ts"
  local plan = new_plan(language, kind, layout)

  if kind == "test" then
    local value = utils.trim(name):gsub("\\", "/")
    local extension = value:match("%.([%w_]+)$")
    local target_ext = default_ext
    if extension and WEB_EXTENSIONS[extension:lower()] then
      target_ext = extension:lower()
      value = value:sub(1, -(#extension + 2))
    end
    if not value:match("%.test$") and not value:match("%.spec$") then
      value = value .. ".test"
    end
    local relative, file_err = normalize_source_path(value .. "." .. target_ext, target_ext)
    if not relative then
      return nil, file_err
    end
    local target = join_relative(layout.test_source_root, relative)
    local identifier = clean_identifier(relative)
    local content
    if layout.bun then
      content = table.concat({
        'import { expect, test } from "bun:test";',
        "",
        ('test("%s", () => {'):format(identifier),
        "  expect(true).toBe(true);",
        "});",
        "",
      }, "\n")
    else
      content = table.concat({
        'import test from "node:test";',
        'import assert from "node:assert/strict";',
        "",
        ('test("%s", () => {'):format(identifier),
        "  assert.equal(true, true);",
        "});",
        "",
      }, "\n")
    end
    plan.name = strip_extension(fs.basename(relative))
    return finish_plan(plan, target, content, opts)
  end

  local relative, file_err = normalize_source_path(name, default_ext)
  if not relative then
    return nil, file_err
  end
  local base = base_for_name(start, layout.source_root, name)
  local target = join_relative(base, relative)
  local identifier = clean_identifier(relative)
  local type_identifier = pascal_identifier(relative)
  local content
  if kind == "module" then
    content = table.concat({
      ("/** %s module. */"):format(identifier),
      "export {};",
      "",
    }, "\n")
  elseif kind == "class" then
    content = table.concat({
      ("export class %s {"):format(type_identifier),
      ("  constructor() {}"),
      "}",
      "",
      ("export default %s;"):format(type_identifier),
      "",
    }, "\n")
  elseif kind == "function" then
    content = table.concat({
      ("export function %s() {"):format(identifier),
      "}",
      "",
    }, "\n")
  elseif kind == "interface" then
    content = table.concat({
      ("export interface %s {"):format(type_identifier),
      "}",
      "",
    }, "\n")
  elseif kind == "type" then
    content = table.concat({
      ("export type %s = string;"):format(type_identifier),
      "",
    }, "\n")
  else
    return nil, ("unknown %s kind '%s'"):format(language, tostring(kind))
  end
  plan.name = strip_extension(fs.basename(relative))
  return finish_plan(plan, target, content, opts)
end

-- Python -------------------------------------------------------------------

local function python_layout(start, opts)
  local root = find_root(start, PYTHON_MARKERS, { "/src", "/tests", "/test" }, opts)
  if not root then
    return nil, "project root not found"
  end
  local source_root
  if opts.source_root ~= nil then
    local resolved, err = resolve_subdir(root, opts.source_root, "source_root")
    if not resolved then
      return nil, err
    end
    source_root = resolved
  else
    source_root = fs.is_dir(fs.join(root, "src")) and fs.join(root, "src") or root
  end
  local test_root
  if opts.test_source_root ~= nil then
    local resolved, err = resolve_subdir(root, opts.test_source_root, "test_source_root")
    if not resolved then
      return nil, err
    end
    test_root = resolved
  else
    test_root = first_existing_dir(root, { "tests", "test" }, "tests")
  end
  return {
    root = root,
    source_root = source_root,
    test_source_root = test_root,
  }
end

local function python_relative(raw, kind)
  if type(raw) ~= "string" then
    return nil, "name must be a string"
  end
  local value = utils.trim(raw):gsub("\\", "/")
  if value == "" then
    return nil, "name is required"
  end
  if value:sub(-3) == ".py" then
    value = value:sub(1, -4)
  end
  if kind == "test" then
    local base = fs.basename(value)
    if not base:match("^test_") and not base:match("_test$") then
      local dir = fs.dirname(value)
      if dir == "." or dir == "" then
        value = "test_" .. value
      else
        value = dir .. "/test_" .. base
      end
    end
    return normalize_source_path(value, "py")
  end
  value = dotted_path(value)
  return normalize_source_path(value, "py")
end

local function python_plan(kind, name, opts)
  local start, context_err = context_dir(opts)
  if not start then
    return nil, context_err
  end
  local layout, layout_err = python_layout(start, opts)
  if not layout then
    return nil, layout_err
  end
  local plan = new_plan("python", kind, layout)

  if kind == "package" then
    if type(name) ~= "string" then
      return nil, "package name must be a string"
    end
    local raw = utils.trim(name):gsub("\\", "/")
    if raw == "" then
      return nil, "package name is required"
    end
    if raw:sub(-3) == ".py" then
      raw = raw:sub(1, -4)
    end
    if raw:find("..", 1, true) or raw:sub(1, 1) == "." or raw:sub(-1) == "." then
      return nil, "invalid Python package: " .. raw
    end
    local base = base_for_name(start, layout.source_root, raw)
    local path = dotted_path(raw)
    local candidate = fs.join(base, path)
    if not fs.is_subpath(candidate, layout.root) then
      return nil, "refusing to write outside project root: " .. candidate
    end
    local relative = relative_to(layout.root, candidate)
    if not relative then
      return nil, "refusing to write outside project root: " .. candidate
    end
    local ok, rel_err = validator.relative_path(relative)
    if not ok then
      return nil, rel_err
    end
    local segments = {}
    for segment in raw:gmatch("[^%./]+") do
      segments[#segments + 1] = segment
    end
    if #segments == 0 then
      return nil, "package name is required"
    end
    local current = base
    for index, segment in ipairs(segments) do
      current = fs.join(current, segment)
      local init = fs.join(current, "__init__.py")
      local is_last = index == #segments
      if fs.exists(init) and not is_last then
        -- keep existing parent package initializer
      else
        local doc = ('"""%s package."""\n'):format(table.concat(segments, ".", 1, index))
        local added, add_err = add_file(plan, init, doc, is_last and opts or { overwrite = false })
        if not added then
          return nil, add_err
        end
      end
      plan.directories[#plan.directories + 1] = current
    end
    plan.name = raw
    plan.package = raw
    plan.directory = current
    plan.path = fs.join(current, "__init__.py")
    if #plan.files > 0 then
      plan.path = plan.files[#plan.files].path
    end
    return plan
  end

  if kind == "test" then
    local relative, file_err = python_relative(name, "test")
    if not relative then
      return nil, file_err
    end
    local target = join_relative(layout.test_source_root, relative)
    local class_name = pascal_identifier(relative)
    if not class_name:match("^Test") and not class_name:match("Test$") then
      class_name = "Test" .. class_name
    end
    local content = table.concat({
      "import unittest",
      "",
      "",
      ("class %s(unittest.TestCase):"):format(class_name),
      "    def test_placeholder(self) -> None:",
      "        self.assertTrue(True)",
      "",
    }, "\n")
    plan.name = strip_extension(fs.basename(relative))
    return finish_plan(plan, target, content, opts)
  end

  local relative, file_err = python_relative(name, kind)
  if not relative then
    return nil, file_err
  end
  local target = join_relative(base_for_name(start, layout.source_root, name), relative)
  local identifier = clean_identifier(relative)
  local class_name = pascal_identifier(relative)
  local content
  if kind == "module" then
    content = ('"""%s module."""\n\n'):format(identifier)
  elseif kind == "class" then
    content = table.concat({
      ("class %s:"):format(class_name),
      ('    """%s."""'):format(class_name),
      "",
      "    def __init__(self) -> None:",
      "        pass",
      "",
    }, "\n")
  else
    return nil, ("unknown python kind '%s'"):format(tostring(kind))
  end
  plan.name = strip_extension(fs.basename(relative))
  return finish_plan(plan, target, content, opts)
end

-- Lua ----------------------------------------------------------------------

local function lua_layout(start, opts)
  local root = find_root(start, LUA_MARKERS, { "/lua", "/tests", "/spec", "/src" }, opts)
  if not root then
    return nil, "project root not found"
  end
  local source_root
  if opts.source_root ~= nil then
    local resolved, err = resolve_subdir(root, opts.source_root, "source_root")
    if not resolved then
      return nil, err
    end
    source_root = resolved
  elseif fs.is_dir(fs.join(root, "lua")) then
    source_root = fs.join(root, "lua")
  elseif fs.is_dir(fs.join(root, "src")) then
    source_root = fs.join(root, "src")
  else
    source_root = root
  end
  local test_root
  if opts.test_source_root ~= nil then
    local resolved, err = resolve_subdir(root, opts.test_source_root, "test_source_root")
    if not resolved then
      return nil, err
    end
    test_root = resolved
  else
    test_root = first_existing_dir(root, { "tests", "spec" }, "tests")
  end
  return {
    root = root,
    source_root = source_root,
    test_source_root = test_root,
  }
end

local function lua_plan(kind, name, opts)
  if type(name) ~= "string" then
    return nil, "name must be a string"
  end
  local start, context_err = context_dir(opts)
  if not start then
    return nil, context_err
  end
  local layout, layout_err = lua_layout(start, opts)
  if not layout then
    return nil, layout_err
  end
  local plan = new_plan("lua", kind, layout)

  if kind == "test" then
    local value = utils.trim(name):gsub("\\", "/")
    if value:sub(-4) == ".lua" then
      value = value:sub(1, -5)
    end
    local relative, file_err = normalize_source_path(value, "lua")
    if not relative then
      return nil, file_err
    end
    local target = join_relative(layout.test_source_root, relative)
    local content = table.concat({
      "local function test(name, fn)",
      "  local ok, err = pcall(fn)",
      "  if not ok then",
      '    io.stderr:write("FAIL " .. name .. ": " .. tostring(err) .. "\\n")',
      "    os.exit(1)",
      "  end",
      "end",
      "",
      'test("placeholder", function()',
      "  assert(true)",
      "end)",
      "",
      'print("ok")',
      "",
    }, "\n")
    plan.name = strip_extension(fs.basename(relative))
    return finish_plan(plan, target, content, opts)
  end

  local value = utils.trim(name):gsub("\\", "/")
  if value:sub(-4) == ".lua" then
    value = value:sub(1, -5)
  end
  local dotted = dotted_path(value)
  local relative, file_err = normalize_source_path(dotted, "lua")
  if not relative then
    return nil, file_err
  end
  local target = join_relative(base_for_name(start, layout.source_root, dotted), relative)
  local identifier = clean_identifier(relative)
  local content = table.concat({
    ("-- %s module."):format(identifier),
    "",
    "local M = {}",
    "",
    "function M.placeholder()",
    "end",
    "",
    "return M",
    "",
  }, "\n")
  plan.name = strip_extension(fs.basename(relative))
  return finish_plan(plan, target, content, opts)
end

-- Rust ---------------------------------------------------------------------

local RUST_KEYWORDS = {
  ["as"] = true,
  ["async"] = true,
  ["await"] = true,
  ["break"] = true,
  ["const"] = true,
  ["continue"] = true,
  ["crate"] = true,
  ["dyn"] = true,
  ["else"] = true,
  ["enum"] = true,
  ["extern"] = true,
  ["false"] = true,
  ["fn"] = true,
  ["for"] = true,
  ["if"] = true,
  ["impl"] = true,
  ["in"] = true,
  ["let"] = true,
  ["loop"] = true,
  ["match"] = true,
  ["mod"] = true,
  ["move"] = true,
  ["mut"] = true,
  ["pub"] = true,
  ["ref"] = true,
  ["return"] = true,
  ["self"] = true,
  ["Self"] = true,
  ["static"] = true,
  ["struct"] = true,
  ["super"] = true,
  ["trait"] = true,
  ["true"] = true,
  ["type"] = true,
  ["unsafe"] = true,
  ["use"] = true,
  ["where"] = true,
  ["while"] = true,
}

local function rust_identifier(value)
  if type(value) ~= "string" or not value:match("^[A-Za-z_][A-Za-z0-9_]*$") or RUST_KEYWORDS[value] then
    return nil, "invalid Rust identifier: " .. tostring(value)
  end
  return true, value
end

local function rust_layout(start, opts)
  local root = find_root(start, RUST_MARKERS, { "/src", "/tests", "/examples" }, opts)
  if not root then
    return nil, "project root not found"
  end
  local source_root
  if opts.source_root ~= nil then
    local resolved, err = resolve_subdir(root, opts.source_root, "source_root")
    if not resolved then
      return nil, err
    end
    source_root = resolved
  else
    source_root = fs.join(root, "src")
  end
  local test_root
  if opts.test_source_root ~= nil then
    local resolved, err = resolve_subdir(root, opts.test_source_root, "test_source_root")
    if not resolved then
      return nil, err
    end
    test_root = resolved
  else
    test_root = first_existing_dir(root, { "tests" }, "tests")
  end
  return {
    root = root,
    source_root = source_root,
    test_source_root = test_root,
  }
end

local function rust_plan(kind, name, opts)
  if type(name) ~= "string" then
    return nil, "name must be a string"
  end
  local start, context_err = context_dir(opts)
  if not start then
    return nil, context_err
  end
  local layout, layout_err = rust_layout(start, opts)
  if not layout then
    return nil, layout_err
  end
  local plan = new_plan("rust", kind, layout)

  if kind == "test" then
    local value = utils.trim(name):gsub("\\", "/")
    if value:sub(-3) == ".rs" then
      value = value:sub(1, -4)
    end
    local relative, file_err = normalize_source_path(value, "rs")
    if not relative then
      return nil, file_err
    end
    local target = join_relative(layout.test_source_root, relative)
    local identifier = snake_identifier(relative)
    local content = table.concat({
      "#[test]",
      ("fn %s() {"):format(identifier),
      "    assert!(true);",
      "}",
      "",
    }, "\n")
    plan.name = strip_extension(fs.basename(relative))
    return finish_plan(plan, target, content, opts)
  end

  if kind == "module" then
    local value = utils.trim(name):gsub("::", "/"):gsub("\\", "/")
    if value:sub(-3) == ".rs" then
      value = value:sub(1, -4)
    end
    local relative, file_err = normalize_source_path(value, "rs")
    if not relative then
      return nil, file_err
    end
    local target = join_relative(base_for_name(start, layout.source_root, value), relative)
    local identifier = clean_identifier(relative)
    local content = ("//! %s module.\n\n"):format(identifier)
    plan.name = strip_extension(fs.basename(relative))
    return finish_plan(plan, target, content, opts)
  end

  local simple = utils.trim(name)
  local ok, id_or_err = rust_identifier(simple)
  if not ok then
    return nil, id_or_err
  end
  local type_name = id_or_err
  local file_name = snake_identifier(simple) .. ".rs"
  local target = join_relative(base_for_name(start, layout.source_root, simple), file_name)
  local content
  if kind == "struct" then
    content = table.concat({
      ("/// %s type."):format(type_name),
      "#[derive(Debug, Default, Clone, PartialEq, Eq)]",
      ("pub struct %s {"):format(type_name),
      "}",
      "",
      ("impl %s {"):format(type_name),
      "    pub fn new() -> Self {",
      "        Self {}",
      "    }",
      "}",
      "",
    }, "\n")
  elseif kind == "enum" then
    content = table.concat({
      ("/// %s variants."):format(type_name),
      "#[derive(Debug, Clone, PartialEq, Eq)]",
      ("pub enum %s {"):format(type_name),
      "    Default,",
      "}",
      "",
    }, "\n")
  elseif kind == "trait" then
    content = table.concat({
      ("/// %s behavior."):format(type_name),
      ("pub trait %s {"):format(type_name),
      "}",
      "",
    }, "\n")
  else
    return nil, ("unknown rust kind '%s'"):format(tostring(kind))
  end
  plan.name = type_name
  return finish_plan(plan, target, content, opts)
end

-- PHP ----------------------------------------------------------------------

local PHP_KEYWORDS = {
  ["abstract"] = true,
  ["and"] = true,
  ["array"] = true,
  ["as"] = true,
  ["break"] = true,
  ["callable"] = true,
  ["case"] = true,
  ["catch"] = true,
  ["class"] = true,
  ["clone"] = true,
  ["const"] = true,
  ["continue"] = true,
  ["declare"] = true,
  ["default"] = true,
  ["do"] = true,
  ["echo"] = true,
  ["else"] = true,
  ["elseif"] = true,
  ["empty"] = true,
  ["enddeclare"] = true,
  ["endfor"] = true,
  ["endforeach"] = true,
  ["endif"] = true,
  ["endswitch"] = true,
  ["endwhile"] = true,
  ["enum"] = true,
  ["eval"] = true,
  ["exit"] = true,
  ["extends"] = true,
  ["final"] = true,
  ["finally"] = true,
  ["fn"] = true,
  ["for"] = true,
  ["foreach"] = true,
  ["function"] = true,
  ["global"] = true,
  ["goto"] = true,
  ["if"] = true,
  ["implements"] = true,
  ["include"] = true,
  ["include_once"] = true,
  ["instanceof"] = true,
  ["insteadof"] = true,
  ["interface"] = true,
  ["isset"] = true,
  ["list"] = true,
  ["match"] = true,
  ["namespace"] = true,
  ["new"] = true,
  ["or"] = true,
  ["print"] = true,
  ["private"] = true,
  ["protected"] = true,
  ["public"] = true,
  ["readonly"] = true,
  ["require"] = true,
  ["require_once"] = true,
  ["return"] = true,
  ["static"] = true,
  ["switch"] = true,
  ["throw"] = true,
  ["trait"] = true,
  ["try"] = true,
  ["unset"] = true,
  ["use"] = true,
  ["var"] = true,
  ["while"] = true,
  ["xor"] = true,
  ["yield"] = true,
}

local function php_identifier(value)
  if type(value) ~= "string" or not value:match("^[A-Za-z_][A-Za-z0-9_]*$") or PHP_KEYWORDS[value:lower()] then
    return nil, "invalid PHP identifier: " .. tostring(value)
  end
  return true, value
end

local function php_layout(start, opts)
  local root = find_root(start, PHP_MARKERS, { "/src", "/tests" }, opts)
  if not root then
    return nil, "project root not found"
  end
  local source_root
  if opts.source_root ~= nil then
    local resolved, err = resolve_subdir(root, opts.source_root, "source_root")
    if not resolved then
      return nil, err
    end
    source_root = resolved
  else
    source_root = fs.is_dir(fs.join(root, "src")) and fs.join(root, "src") or root
  end
  local test_root
  if opts.test_source_root ~= nil then
    local resolved, err = resolve_subdir(root, opts.test_source_root, "test_source_root")
    if not resolved then
      return nil, err
    end
    test_root = resolved
  else
    test_root = fs.is_dir(fs.join(root, "tests")) and fs.join(root, "tests") or fs.join(root, "test")
  end
  local namespace = "App"
  local test_namespace = "App\\Tests"
  local raw = fs.read(fs.join(root, "composer.json"))
  if raw then
    local decoded_ok, data = pcall(vim.json.decode, raw)
    if decoded_ok and type(data) == "table" then
      local autoload = data.autoload and data.autoload["psr-4"]
      if type(autoload) == "table" then
        local keys = utils.sorted_keys(autoload)
        if keys[1] then
          local mapped = tostring(keys[1]):gsub("\\+$", "")
          if mapped ~= "" then
            namespace = mapped
          end
        end
      end
      local dev = data["autoload-dev"] and data["autoload-dev"]["psr-4"]
      if type(dev) == "table" then
        local keys = utils.sorted_keys(dev)
        if keys[1] then
          local mapped = tostring(keys[1]):gsub("\\+$", "")
          if mapped ~= "" then
            test_namespace = mapped
          end
        end
      else
        test_namespace = namespace .. "\\Tests"
      end
    end
  end
  return {
    root = root,
    source_root = source_root,
    test_source_root = test_root,
    namespace = namespace,
    test_namespace = test_namespace,
  }
end

local function php_plan(kind, name, opts)
  if type(name) ~= "string" then
    return nil, "name must be a string"
  end
  if opts.namespace ~= nil and type(opts.namespace) ~= "string" then
    return nil, "'namespace' must be a string"
  end
  local start, context_err = context_dir(opts)
  if not start then
    return nil, context_err
  end
  local layout, layout_err = php_layout(start, opts)
  if not layout then
    return nil, layout_err
  end
  local plan = new_plan("php", kind, layout)
  local value = utils.trim(name)
  if value:sub(-4) == ".php" then
    value = value:sub(1, -5)
  end
  local base = value:match("([^\\]+)$") or value
  if kind == "test" then
    if not base:match("Test$") then
      base = base .. "Test"
    end
    value = base
  end
  local ok, id_or_err = php_identifier(value)
  if not ok then
    return nil, id_or_err
  end
  local class_name = id_or_err
  if kind == "test" then
    local target = join_relative(layout.test_source_root, class_name .. ".php")
    local ns = opts.namespace or layout.test_namespace
    if type(ns) == "string" then
      ns = ns:gsub("\\+$", "")
    end
    local content = table.concat({
      "<?php",
      "",
      "declare(strict_types=1);",
      "",
      ("namespace %s;"):format(ns),
      "",
      "use PHPUnit\\Framework\\TestCase;",
      "",
      ("final class %s extends TestCase"):format(class_name),
      "{",
      "    public function testPlaceholder(): void",
      "    {",
      "        self::assertTrue(true);",
      "    }",
      "}",
      "",
    }, "\n")
    plan.name = class_name
    return finish_plan(plan, target, content, opts)
  end
  local target = join_relative(layout.source_root, class_name .. ".php")
  local ns = opts.namespace or layout.namespace
  if type(ns) == "string" then
    ns = ns:gsub("\\+$", "")
  end
  local keyword
  if kind == "class" then
    keyword = "class " .. class_name
  elseif kind == "interface" then
    keyword = "interface " .. class_name
  elseif kind == "enum" then
    keyword = "enum " .. class_name
  elseif kind == "trait" then
    keyword = "trait " .. class_name
  else
    return nil, ("unknown php kind '%s'"):format(tostring(kind))
  end
  local content = table.concat({
    "<?php",
    "",
    "declare(strict_types=1);",
    "",
    ("namespace %s;"):format(ns),
    "",
    keyword,
    "{",
    "}",
    "",
  }, "\n")
  plan.name = class_name
  return finish_plan(plan, target, content, opts)
end

-- Dart ---------------------------------------------------------------------

local DART_KEYWORDS = {
  ["abstract"] = true,
  ["as"] = true,
  ["assert"] = true,
  ["async"] = true,
  ["await"] = true,
  ["base"] = true,
  ["break"] = true,
  ["case"] = true,
  ["catch"] = true,
  ["class"] = true,
  ["const"] = true,
  ["continue"] = true,
  ["covariant"] = true,
  ["default"] = true,
  ["deferred"] = true,
  ["do"] = true,
  ["dynamic"] = true,
  ["else"] = true,
  ["enum"] = true,
  ["export"] = true,
  ["extends"] = true,
  ["extension"] = true,
  ["external"] = true,
  ["factory"] = true,
  ["false"] = true,
  ["final"] = true,
  ["finally"] = true,
  ["for"] = true,
  ["Function"] = true,
  ["get"] = true,
  ["hide"] = true,
  ["if"] = true,
  ["implements"] = true,
  ["import"] = true,
  ["in"] = true,
  ["interface"] = true,
  ["is"] = true,
  ["late"] = true,
  ["library"] = true,
  ["mixin"] = true,
  ["new"] = true,
  ["null"] = true,
  ["on"] = true,
  ["operator"] = true,
  ["part"] = true,
  ["required"] = true,
  ["rethrow"] = true,
  ["return"] = true,
  ["sealed"] = true,
  ["set"] = true,
  ["show"] = true,
  ["static"] = true,
  ["super"] = true,
  ["switch"] = true,
  ["sync"] = true,
  ["this"] = true,
  ["throw"] = true,
  ["true"] = true,
  ["try"] = true,
  ["type"] = true,
  ["typedef"] = true,
  ["var"] = true,
  ["void"] = true,
  ["when"] = true,
  ["while"] = true,
  ["with"] = true,
  ["yield"] = true,
}

local function dart_identifier(value)
  if type(value) ~= "string" or not value:match("^[A-Za-z_][A-Za-z0-9_]*$") or DART_KEYWORDS[value] then
    return nil, "invalid Dart identifier: " .. tostring(value)
  end
  return true, value
end

local function dart_layout(start, opts)
  local root = find_root(start, DART_MARKERS, { "/lib", "/bin", "/test", "/tests" }, opts)
  if not root then
    return nil, "project root not found"
  end
  local source_root
  if opts.source_root ~= nil then
    local resolved, err = resolve_subdir(root, opts.source_root, "source_root")
    if not resolved then
      return nil, err
    end
    source_root = resolved
  elseif fs.is_dir(fs.join(root, "lib")) then
    source_root = fs.join(root, "lib")
  elseif fs.is_dir(fs.join(root, "bin")) then
    source_root = fs.join(root, "bin")
  else
    source_root = root
  end
  local test_root
  if opts.test_source_root ~= nil then
    local resolved, err = resolve_subdir(root, opts.test_source_root, "test_source_root")
    if not resolved then
      return nil, err
    end
    test_root = resolved
  else
    test_root = first_existing_dir(root, { "test", "tests" }, "test")
  end
  local pubspec = fs.read(fs.join(root, "pubspec.yaml")) or ""
  local flutter = pubspec:find("sdk:%s*flutter") ~= nil or pubspec:find("flutter_test:", 1, true) ~= nil
  return {
    root = root,
    source_root = source_root,
    test_source_root = test_root,
    flutter = flutter,
  }
end

local function dart_plan(kind, name, opts)
  if type(name) ~= "string" then
    return nil, "name must be a string"
  end
  local start, context_err = context_dir(opts)
  if not start then
    return nil, context_err
  end
  local layout, layout_err = dart_layout(start, opts)
  if not layout then
    return nil, layout_err
  end
  local plan = new_plan("dart", kind, layout)

  if kind == "test" then
    local value = utils.trim(name):gsub("\\", "/")
    if value:sub(-5) == ".dart" then
      value = value:sub(1, -6)
    end
    if not value:match("_test$") then
      value = value .. "_test"
    end
    local relative, file_err = normalize_source_path(value, "dart")
    if not relative then
      return nil, file_err
    end
    local target = join_relative(layout.test_source_root, relative)
    local identifier = clean_identifier(relative)
    local import_line = layout.flutter and "import 'package:flutter_test/flutter_test.dart';"
      or "import 'package:test/test.dart';"
    local content = table.concat({
      import_line,
      "",
      "void main() {",
      ("  test('%s', () {"):format(identifier),
      "    expect(true, isTrue);",
      "  });",
      "}",
      "",
    }, "\n")
    plan.name = strip_extension(fs.basename(relative))
    return finish_plan(plan, target, content, opts)
  end

  local simple = utils.trim(name)
  local ok, id_or_err = dart_identifier(simple)
  if not ok then
    return nil, id_or_err
  end
  local type_name = id_or_err
  local file_name = snake_identifier(simple) .. ".dart"
  local target = join_relative(base_for_name(start, layout.source_root, simple), file_name)
  local content
  if kind == "class" then
    content = table.concat({
      ("class %s {"):format(type_name),
      ("  %s();"):format(type_name),
      "}",
      "",
    }, "\n")
  elseif kind == "enum" then
    content = table.concat({
      ("enum %s {"):format(type_name),
      "  placeholder,",
      "}",
      "",
    }, "\n")
  elseif kind == "mixin" then
    content = table.concat({
      ("mixin %s {"):format(type_name),
      "}",
      "",
    }, "\n")
  else
    return nil, ("unknown dart kind '%s'"):format(tostring(kind))
  end
  plan.name = type_name
  return finish_plan(plan, target, content, opts)
end

-- Public entry points -------------------------------------------------------

local PLANNERS = {
  c = c_plan,
  cpp = cpp_plan,
  java = java_plan,
  javascript = function(kind, name, opts)
    return web_plan("javascript", kind, name, opts)
  end,
  typescript = function(kind, name, opts)
    return web_plan("typescript", kind, name, opts)
  end,
  bun = function(kind, name, opts)
    return web_plan("bun", kind, name, opts)
  end,
  python = python_plan,
  lua = lua_plan,
  rust = rust_plan,
  php = php_plan,
  dart = dart_plan,
}

function M.plan(language, kind, name, opts)
  if opts == nil then
    opts = {}
  end
  if type(opts) ~= "table" then
    return nil, "options must be a table"
  end
  if opts.overwrite ~= nil and type(opts.overwrite) ~= "boolean" then
    return nil, "'overwrite' must be a boolean"
  end
  if kind ~= nil and type(kind) ~= "string" then
    return nil, "kind must be a string"
  end
  if type(language) ~= "string" or not kinds_for(language)[1] then
    return nil, "unsupported language: " .. tostring(language)
  end
  if not kind_supported(language, kind) then
    return nil, ("unknown %s kind '%s'"):format(tostring(language), tostring(kind))
  end
  local planner = PLANNERS[language]
  if not planner then
    return nil, "unsupported language: " .. tostring(language)
  end
  return planner(kind, name, opts)
end

function M.generate(language, kind, name, opts)
  if opts == nil then
    opts = {}
  end
  if type(opts) ~= "table" then
    return nil, "options must be a table"
  end
  local plan, plan_err = M.plan(language, kind, name, opts)
  if not plan then
    return nil, plan_err
  end

  for _, directory in ipairs(plan.directories or {}) do
    local ok, mkdir_err = fs.mkdirp(directory)
    if not ok then
      return nil, "could not create directory: " .. tostring(mkdir_err)
    end
  end

  local created = {}
  for _, file in ipairs(plan.files or {}) do
    local ok, write_err = fs.write(file.path, file.content, { overwrite = opts.overwrite == true })
    if not ok then
      return nil, write_err
    end
    created[#created + 1] = file.path
  end

  return {
    language = plan.language,
    kind = plan.kind,
    name = plan.name,
    package = plan.package,
    namespace = plan.namespace,
    root = plan.root,
    source_root = plan.source_root,
    directory = plan.directory,
    path = #created > 0 and created[1] or plan.directory,
    files = created,
    created = created,
  }
end

return M
