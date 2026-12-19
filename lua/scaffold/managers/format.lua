-- Single-file formatter resolution and execution.
--
-- Uses formatters already available on PATH (or project-local binaries). No
-- formatter is installed automatically, and unsaved buffers are never
-- overwritten.

local fs = require("scaffold.core.filesystem")
local process = require("scaffold.core.process")
local project_mod = require("scaffold.core.project")
local languages = require("scaffold.languages")
local validator = require("scaffold.core.validator")
local utils = require("scaffold.utils")

local M = {}

local function make_spec(argv, path, file, source)
  local ok, err = validator.command(argv)
  if not ok then
    return nil, err
  end
  return {
    argv = argv,
    cwd = path,
    file = file,
    source = source,
    kind = "format",
    confirm = false,
  }
end

local function local_binary(path, relative)
  local full = fs.join(path, relative)
  if fs.is_file(full) and process.executable(full) then
    return "./" .. relative
  end
  return nil
end

function M.resolve(file, opts)
  opts = opts or {}
  if type(file) ~= "string" or file == "" then
    return nil, "file is required"
  end
  local target = fs.expand(file)
  if not fs.is_file(target) then
    return nil, "file does not exist: " .. target
  end
  local project = opts.project or project_mod.current()
  local root = project and fs.expand(project.path) or fs.dirname(target)
  local language = project and project.language or nil
  if not language then
    languages.load_builtins()
    local detected = languages.by_extension(target)
    language = detected and detected.id or nil
  end
  local relative = target
  if fs.is_subpath(target, root) then
    relative = target:sub(#fs.normalize(root) + 2)
  end
  local argv
  local source
  if language == "c" or language == "cpp" then
    if not process.executable("clang-format") then
      return nil, "clang-format was not found on PATH"
    end
    argv = { "clang-format", "-i", relative }
    source = "clang-format"
  elseif language == "java" then
    if process.executable("google-java-format") then
      argv = { "google-java-format", "-i", relative }
      source = "google-java-format"
    elseif process.executable("clang-format") then
      argv = { "clang-format", "-i", relative }
      source = "clang-format"
    else
      return nil, "no Java formatter found (install google-java-format or clang-format)"
    end
  elseif language == "javascript" or language == "typescript" or language == "bun" then
    local prettier = local_binary(root, "node_modules/.bin/prettier")
      or (process.executable("prettier") and "prettier" or nil)
    if not prettier then
      return nil, "prettier was not found (install dependencies or install prettier on PATH)"
    end
    argv = { prettier, "--write", relative }
    source = "prettier"
  elseif language == "python" then
    if process.executable("ruff") then
      argv = { "ruff", "format", relative }
      source = "ruff"
    elseif process.executable("black") then
      argv = { "black", relative }
      source = "black"
    else
      return nil, "no Python formatter found (install ruff or black)"
    end
  elseif language == "lua" then
    if not process.executable("stylua") then
      return nil, "stylua was not found on PATH"
    end
    argv = { "stylua", relative }
    source = "stylua"
  elseif language == "rust" then
    if not process.executable("rustfmt") then
      return nil, "rustfmt was not found on PATH"
    end
    argv = { "rustfmt", relative }
    source = "rustfmt"
  elseif language == "php" then
    local local_fixer = local_binary(root, "vendor/bin/php-cs-fixer")
    if local_fixer then
      argv = { local_fixer, "fix", relative }
      source = "php-cs-fixer"
    elseif process.executable("php-cs-fixer") then
      argv = { "php-cs-fixer", "fix", relative }
      source = "php-cs-fixer"
    elseif process.executable("phpcbf") then
      argv = { "phpcbf", relative }
      source = "phpcbf"
    else
      return nil, "no PHP formatter found (install php-cs-fixer or phpcbf)"
    end
  elseif language == "dart" then
    if not process.executable("dart") then
      return nil, "dart was not found on PATH"
    end
    argv = { "dart", "format", relative }
    source = "dart format"
  else
    return nil, "formatting is not supported for language: " .. tostring(language)
  end
  return make_spec(argv, root, target, source)
end

function M.execute(opts)
  opts = opts or {}
  local file = opts.file
  if file == nil then
    local buffer = vim.api.nvim_get_current_buf()
    local name = vim.api.nvim_buf_get_name(buffer)
    if type(name) ~= "string" or name == "" or name:match("^%a+://") then
      utils.warn("Scaffold: current buffer is not a file")
      return nil
    end
    if vim.bo[buffer].modified then
      utils.warn("Scaffold: save the buffer before formatting")
      return nil
    end
    file = name
  end
  local spec, err = M.resolve(file, opts)
  if not spec then
    utils.warn("Scaffold: " .. tostring(err))
    return nil, err
  end
  local result, run_err = process.run_sync(spec.argv, {
    cwd = spec.cwd,
    timeout = opts.timeout or 15000,
  })
  if not result then
    utils.warn("Scaffold: " .. tostring(run_err))
    return nil, run_err
  end
  if result.code ~= 0 then
    utils.warn(("Scaffold: %s exited with code %s: %s"):format(
      spec.source,
      tostring(result.code),
      utils.trim((result.stderr or "") .. "\n" .. (result.stdout or ""))
    ))
    return nil, "formatter failed"
  end
  local buffer = vim.api.nvim_get_current_buf()
  local buffer_name = vim.api.nvim_buf_get_name(buffer)
  if
    buffer_name ~= ""
    and fs.normalize(buffer_name) == fs.normalize(spec.file)
    and not vim.bo[buffer].modified
  then
    pcall(vim.cmd, "edit")
  end
  utils.notify(("Scaffold: formatted %s with %s"):format(
    utils.fmt_path(spec.file),
    spec.source
  ))
  return true, spec
end

return M
