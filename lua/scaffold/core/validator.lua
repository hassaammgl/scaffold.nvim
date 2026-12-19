-- Input validation. Every filesystem or process boundary in Scaffold goes
-- through these functions. They never touch the filesystem except for
-- destination checks (which only stat paths).

local constants = require("scaffold.constants")
local utils = require("scaffold.utils")
local fs = require("scaffold.core.filesystem")

local M = {}

local JAVA_KEYWORDS = {
  ["abstract"] = true,
  ["assert"] = true,
  ["boolean"] = true,
  ["break"] = true,
  ["byte"] = true,
  ["case"] = true,
  ["catch"] = true,
  ["char"] = true,
  ["class"] = true,
  ["const"] = true,
  ["continue"] = true,
  ["default"] = true,
  ["do"] = true,
  ["double"] = true,
  ["else"] = true,
  ["enum"] = true,
  ["extends"] = true,
  ["final"] = true,
  ["finally"] = true,
  ["float"] = true,
  ["for"] = true,
  ["goto"] = true,
  ["if"] = true,
  ["implements"] = true,
  ["import"] = true,
  ["instanceof"] = true,
  ["int"] = true,
  ["interface"] = true,
  ["long"] = true,
  ["native"] = true,
  ["new"] = true,
  ["package"] = true,
  ["private"] = true,
  ["protected"] = true,
  ["public"] = true,
  ["return"] = true,
  ["short"] = true,
  ["static"] = true,
  ["strictfp"] = true,
  ["super"] = true,
  ["switch"] = true,
  ["synchronized"] = true,
  ["this"] = true,
  ["throw"] = true,
  ["throws"] = true,
  ["transient"] = true,
  ["try"] = true,
  ["void"] = true,
  ["volatile"] = true,
  ["while"] = true,
  ["true"] = true,
  ["false"] = true,
  ["null"] = true,
  ["_"] = true,
  ["record"] = true,
  ["sealed"] = true,
  ["permits"] = true,
  ["var"] = true,
  ["yield"] = true,
}

local function is_absolute(path)
  return path:match("^/") ~= nil or path:match("^%a:[/\\]") ~= nil
end

function M.project_name(name)
  if type(name) ~= "string" then
    return nil, "project name must be a string"
  end
  name = utils.trim(name)
  if name == "" then
    return nil, "project name is required"
  end
  if #name > constants.MAX_PROJECT_NAME then
    return nil, ("project name must be at most %d characters"):format(constants.MAX_PROJECT_NAME)
  end
  if not name:match(constants.PROJECT_NAME_PATTERN) then
    return nil,
      "project name may only contain letters, digits, '_', '-', and '.' and must start with a letter, digit, or '_'"
  end
  if name:find("..", 1, true) then
    return nil, "project name may not contain '..'"
  end
  if constants.RESERVED_NAMES[name:lower()] then
    return nil, "project name is reserved: " .. name
  end
  return true, name
end

function M.slug(name)
  return utils.slugify(name)
end

-- Validate a template-relative path. Rejects absolute paths, "..", empty
-- segments, NUL bytes, and backslashes.
function M.relative_path(path)
  if type(path) ~= "string" or path == "" then
    return nil, "path must be a non-empty string"
  end
  if #path > constants.MAX_PATH_LENGTH then
    return nil, "path is too long"
  end
  if path:find("%z") then
    return nil, "path contains a NUL byte"
  end
  if path:find("\\", 1, true) then
    return nil, "backslashes are not allowed in template paths"
  end
  if is_absolute(path) then
    return nil, "absolute paths are not allowed in templates"
  end
  for segment in path:gmatch("[^/]+") do
    if segment == "." or segment == ".." then
      return nil, "path traversal is not allowed: " .. path
    end
  end
  if path:match("^/") or path:match("/$") or path:match("//") then
    return nil, "invalid path: " .. path
  end
  return true, path
end

function M.absolute_path(path)
  if type(path) ~= "string" or path == "" then
    return nil, "path must be a non-empty string"
  end
  if #path > constants.MAX_PATH_LENGTH then
    return nil, "path is too long"
  end
  if path:find("%z") then
    return nil, "path contains a NUL byte"
  end
  local expanded = fs.expand(path)
  if not is_absolute(expanded) then
    return nil, "path must be absolute: " .. tostring(expanded)
  end
  return true, expanded
end

-- Validate a directory that Scaffold intends to create. Options:
--   allow_missing_parent: accept a missing parent as long as its nearest
--   existing ancestor is a directory (project.create may then mkdir it).
function M.destination(path, opts)
  opts = opts or {}
  local ok, expanded = M.absolute_path(path)
  if not ok then
    return nil, expanded
  end
  if expanded == "/" then
    return nil, "refusing to use the filesystem root as a project directory"
  end
  local home = vim.fs.normalize(vim.fn.expand("~"))
  if expanded == home then
    return nil, "refusing to use the home directory as a project directory"
  end

  local parent = fs.dirname(expanded)
  if not parent or parent == "" then
    return nil, "could not determine parent directory"
  end
  if not fs.is_dir(parent) then
    if not opts.allow_missing_parent then
      return nil, "parent directory does not exist: " .. parent
    end
    -- Walk up until we find something that exists.
    local probe = parent
    while probe and probe ~= "/" do
      if fs.exists(probe) then
        if not fs.is_dir(probe) then
          return nil, "path component is not a directory: " .. probe
        end
        break
      end
      probe = fs.dirname(probe)
    end
  end

  if fs.exists(expanded) then
    if not fs.is_dir(expanded) then
      return nil, "destination exists and is not a directory: " .. expanded
    end
    if not fs.is_empty_dir(expanded) then
      return nil, "destination directory is not empty: " .. expanded
    end
  end

  return true, expanded
end

function M.command(argv)
  if type(argv) ~= "table" then
    return nil, "command must be an argv array"
  end
  if #argv == 0 then
    return nil, "command must not be empty"
  end
  for index, value in ipairs(argv) do
    if type(value) ~= "string" then
      return nil, ("command argument %d must be a string"):format(index)
    end
    if value == "" then
      return nil, ("command argument %d must not be empty"):format(index)
    end
    if value:find("%z") then
      return nil, ("command argument %d contains a NUL byte"):format(index)
    end
  end
  return true
end

function M.java_identifier(value)
  if type(value) ~= "string" or value == "" then
    return nil, "invalid Java identifier: " .. tostring(value)
  end
  if not value:match("^[A-Za-z_$][A-Za-z0-9_$]*$") or JAVA_KEYWORDS[value] then
    return nil, "invalid Java identifier: " .. value
  end
  return true, value
end

-- opts.allow_empty permits the default package (empty string).
function M.java_package(value, opts)
  opts = opts or {}
  if type(value) ~= "string" then
    return nil, "package name must be a string"
  end
  value = utils.trim(value)
  if value == "" then
    if opts.allow_empty then
      return true, ""
    end
    return nil, "package name is required"
  end
  if value:sub(1, 1) == "." or value:sub(-1) == "." or value:find("..", 1, true) then
    return nil, "invalid Java package: " .. value
  end
  for segment in value:gmatch("[^%.]+") do
    if not M.java_identifier(segment) then
      return nil, "invalid Java package segment: " .. segment
    end
  end
  return true, value
end

function M.language_id(id)
  if type(id) ~= "string" or not id:match(constants.LANGUAGE_ID_PATTERN) then
    return nil, "invalid language id: " .. tostring(id)
  end
  return true, id
end

function M.template_id(id)
  if type(id) ~= "string" or not id:match(constants.TEMPLATE_ID_PATTERN) then
    return nil, "invalid template id: " .. tostring(id)
  end
  return true, id
end

local function validate_command_value(value, where)
  if type(value) == "table" and not utils.is_list(value) and value.argv ~= nil then
    local ok, err = M.command(value.argv)
    if not ok then
      return nil, where .. ": " .. err
    end
    if value.cwd ~= nil and type(value.cwd) ~= "string" then
      return nil, where .. ": cwd must be a string"
    end
    return true
  end
  local ok, err = M.command(value)
  if not ok then
    return nil, where .. ": " .. err
  end
  return true
end

-- Validate a declarative project configuration (.scaffold.json or the return
-- value of an approved .scaffold.lua).
function M.project_config(config)
  if type(config) ~= "table" then
    return nil, "project configuration must be a table"
  end
  if config.language ~= nil then
    local ok, err = M.language_id(config.language)
    if not ok then
      return nil, err
    end
  end
  for _, field in ipairs({ "runtime", "build_system", "package_manager", "template" }) do
    if config[field] ~= nil and type(config[field]) ~= "string" then
      return nil, ("'%s' must be a string"):format(field)
    end
  end
  if config.options ~= nil and type(config.options) ~= "table" then
    return nil, "'options' must be a table"
  end
  if config.commands ~= nil then
    if type(config.commands) ~= "table" then
      return nil, "'commands' must be a table"
    end
    for kind, value in pairs(config.commands) do
      if type(kind) ~= "string" then
        return nil, "command names must be strings"
      end
      -- Older registry records stored the working directory next to the
      -- command as `<kind>_cwd`. Accept those records when they are updated.
      if kind:match("_cwd$") then
        if type(value) ~= "string" or value == "" then
          return nil, ("commands.%s must be a non-empty string"):format(kind)
        end
      else
        local ok, err = validate_command_value(value, "commands." .. kind)
        if not ok then
          return nil, err
        end
      end
    end
  end
  return true, config
end

return M
