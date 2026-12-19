-- Interactive code-item generation for all built-in languages.
--
-- Uses the same native prompts as project creation. The actual validation and
-- file planning live in scaffold.core.generator; nothing is written until the
-- name passes validation and no existing file would be overwritten.

local detector = require("scaffold.core.detector")
local fs = require("scaffold.core.filesystem")
local generator = require("scaffold.core.generator")
local project_mod = require("scaffold.core.project")
local validator = require("scaffold.core.validator")
local input = require("scaffold.ui.input")
local select = require("scaffold.ui.select")
local utils = require("scaffold.utils")

local M = {}

local LANGUAGE_LABELS = {
  c = "C",
  cpp = "C++",
  java = "Java",
  javascript = "JavaScript",
  typescript = "TypeScript",
  bun = "Bun",
  python = "Python",
  lua = "Lua",
  rust = "Rust",
  php = "PHP",
  dart = "Dart",
}

local KIND_LABELS = {
  package = "Package",
  module = "Module",
  class = "Class",
  interface = "Interface",
  enum = "Enum",
  record = "Record",
  annotation = "Annotation",
  ["function"] = "Function",
  type = "Type",
  trait = "Trait",
  mixin = "Mixin",
  test = "Test",
  struct = "Struct",
  header = "Header file",
  source = "Source file",
}

local BUFFER_LANGUAGES = {
  c = "c",
  java = "java",
  cpp = "cpp",
  cc = "cpp",
  cxx = "cpp",
  hpp = "cpp",
  hh = "cpp",
  hxx = "cpp",
  ipp = "cpp",
  tpp = "cpp",
  js = "javascript",
  mjs = "javascript",
  cjs = "javascript",
  jsx = "javascript",
  ts = "typescript",
  tsx = "typescript",
  mts = "typescript",
  cts = "typescript",
  py = "python",
  pyi = "python",
  lua = "lua",
  rs = "rust",
  php = "php",
  dart = "dart",
}

local function is_language(value)
  return type(value) == "string" and utils.tbl_contains(generator.languages(), value)
end

local function is_kind(value)
  if type(value) ~= "string" then
    return false
  end
  for _, language in ipairs(generator.languages()) do
    if utils.tbl_contains(generator.kinds(language), value) then
      return true
    end
  end
  return false
end

local function languages_for_kind(kind)
  local matches = {}
  for _, language in ipairs(generator.languages()) do
    if utils.tbl_contains(generator.kinds(language), kind) then
      matches[#matches + 1] = language
    end
  end
  return matches
end

local function language_label(language)
  return LANGUAGE_LABELS[language] or language
end

local function kind_label(kind)
  return KIND_LABELS[kind] or kind
end

local function choose_language(prompt, languages)
  return select.choose(prompt, languages or generator.languages(), {
    format_item = language_label,
  })
end

local function detect_language()
  local buffer = vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(buffer)
  local extension_language = nil
  if type(name) == "string" and name ~= "" and not name:match("^%a+://") then
    local extension = name:match("%.([%w_]+)$")
    extension = extension and extension:lower()
    extension_language = extension and BUFFER_LANGUAGES[extension]
  end

  local current = project_mod.current()
  local project_language = current and is_language(current.language) and current.language or nil
  if project_language == "bun" and (extension_language == "javascript" or extension_language == "typescript") then
    return project_language
  end
  if extension_language then
    return extension_language
  end
  if project_language then
    return project_language
  end

  local detected = detector.detect(vim.uv.cwd())
  if detected and is_language(detected.language) then
    return detected.language
  end
  return nil
end

local function name_prompt(language, kind)
  if language == "java" then
    if kind == "package" then
      return "Package name: "
    end
    return ("%s name (or package-qualified name): "):format(kind_label(kind))
  end
  if language == "python" and kind == "package" then
    return "Package name: "
  end
  if language == "lua" and kind == "module" then
    return "Module name (dots allowed): "
  end
  if kind == "header" then
    return "Header file name relative to include/ or src/: "
  end
  if kind == "source" then
    if language == "cpp" then
      return "Source file name relative to src/: "
    end
    return "Source file name: "
  end
  if language == "cpp" then
    return ("%s name (optionally ns::Name): "):format(kind_label(kind))
  end
  if kind == "test" then
    return "Test file name: "
  end
  return ("%s name: "):format(kind_label(kind))
end

local function relative_display(root, path)
  local normalized = fs.normalize(path)
  if type(root) ~= "string" or root == "" then
    return utils.fmt_path(normalized)
  end
  local normalized_root = fs.normalize(root):gsub("/+$", "")
  if normalized_root == "" then
    normalized_root = "/"
  end
  if normalized_root == "/" then
    return normalized:gsub("^/+", "")
  end
  local prefix = normalized_root .. "/"
  if normalized:sub(1, #prefix) == prefix then
    return normalized:sub(#prefix + 1)
  end
  return utils.fmt_path(normalized)
end

function M.run(opts)
  opts = opts or {}
  if type(opts) ~= "table" then
    utils.warn("Scaffold: generate options must be a table")
    return nil
  end

  local language = opts.language
  local kind = opts.kind
  local name = opts.name
  local gen_opts = {}
  if opts.options ~= nil then
    if type(opts.options) ~= "table" then
      utils.warn("Scaffold: generator options must be a table")
      return nil
    end
    gen_opts = vim.deepcopy(opts.options)
  end

  if language ~= nil and not is_language(language) then
    utils.warn(("Scaffold: generator supports %s, not '%s'"):format(
      table.concat(generator.languages(), ", "),
      tostring(language)
    ))
    return nil
  end
  if kind ~= nil and not is_kind(kind) then
    local all = {}
    local seen = {}
    for _, candidate_language in ipairs(generator.languages()) do
      for _, candidate_kind in ipairs(generator.kinds(candidate_language)) do
        if not seen[candidate_kind] then
          seen[candidate_kind] = true
          all[#all + 1] = candidate_kind
        end
      end
    end
    utils.warn(("Scaffold: unknown code kind '%s'. Available: %s"):format(
      tostring(kind),
      table.concat(all, ", ")
    ))
    return nil
  end
  if name ~= nil and type(name) ~= "string" then
    utils.warn("Scaffold: name must be a string")
    return nil
  end

  if language == nil then
    if kind ~= nil then
      local matches = languages_for_kind(kind)
      if #matches == 1 then
        language = matches[1]
      else
        local detected = detect_language()
        if detected and utils.tbl_contains(matches, detected) then
          language = detected
        else
          language = choose_language("Language", matches)
        end
      end
    else
      local detected = detect_language()
      language = detected or choose_language("Language")
    end
    if not language then
      return nil
    end
  end

  local available_kinds = generator.kinds(language)
  if kind == nil then
    if #available_kinds == 1 then
      kind = available_kinds[1]
    else
      kind = select.choose(
        "New " .. language_label(language) .. " item",
        available_kinds,
        { format_item = kind_label }
      )
    end
    if not kind then
      return nil
    end
  elseif not utils.tbl_contains(available_kinds, kind) then
    utils.warn(("Scaffold: '%s' is not available for %s. Kinds: %s"):format(
      kind,
      language_label(language),
      table.concat(available_kinds, ", ")
    ))
    return nil
  end

  if
    language == "cpp"
    and (kind == "class" or kind == "struct")
    and gen_opts.header_only == nil
  then
    local create_source = select.confirm("Generate a .cpp implementation file too?", { default = true })
    gen_opts.header_only = not create_source
  end

  if name == nil then
    name = input.validated(name_prompt(language, kind), {}, function(value)
      local plan, plan_err = generator.plan(language, kind, value, gen_opts)
      if not plan then
        return nil, plan_err
      end
      return true, value
    end)
    if name == nil then
      return nil
    end
  end

  if language == "java" and kind ~= "package" and gen_opts.package == nil then
    local bare_name = utils.trim(name):gsub("%.java$", "")
    if not bare_name:find(".", 1, true) then
      local base_plan, base_err = generator.plan(language, kind, name, gen_opts)
      if not base_plan then
        utils.warn("Scaffold: " .. tostring(base_err))
        return nil
      end
      local default_package = base_plan.package or ""
      local package = input.validated("Package name: ", {
        default = default_package ~= "" and default_package or nil,
      }, function(value)
        local normalized = utils.trim(value)
        if normalized == "" then
          normalized = ""
        else
          local ok, package_or_err = validator.java_package(normalized, { allow_empty = true })
          if not ok then
            return nil, package_or_err
          end
          normalized = package_or_err
        end
        local package_opts = vim.deepcopy(gen_opts)
        package_opts.package = normalized
        local plan, plan_err = generator.plan(language, kind, name, package_opts)
        if not plan then
          return nil, plan_err
        end
        return true, normalized
      end)
      if package == nil then
        return nil
      end
      gen_opts.package = package
    end
  end

  local result, err = generator.generate(language, kind, name, gen_opts)
  if not result then
    utils.warn("Scaffold: " .. tostring(err))
    return nil
  end

  if #result.files > 0 then
    local labels = {}
    for _, path in ipairs(result.files) do
      labels[#labels + 1] = relative_display(result.root, path)
    end
    utils.notify("Scaffold: created " .. table.concat(labels, ", "))
  else
    utils.notify("Scaffold: created directory " .. relative_display(result.root, result.path))
  end

  if opts.open ~= false and fs.is_file(result.path) then
    local ok, open_err = pcall(vim.cmd, "edit " .. vim.fn.fnameescape(result.path))
    if not ok then
      utils.warn("Scaffold: generated file, but could not open it: " .. tostring(open_err))
    end
  end

  return result
end

return M
