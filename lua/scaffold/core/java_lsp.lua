-- Java (JDTLS) project and language-server helpers.
--
-- Opt-in only: this module builds LSP config tables and workspace paths.
-- Nothing is executed or started unless the user enables the client with
-- vim.lsp.config()/vim.lsp.enable() or calls vim.lsp.start() themselves.

local fs = require("scaffold.core.filesystem")
local process = require("scaffold.core.process")
local validator = require("scaffold.core.validator")

local M = {}

local ROOT_MARKERS = {
  "pom.xml",
  "build.gradle",
  "build.gradle.kts",
  "settings.gradle",
  "settings.gradle.kts",
  ".git",
}

local function input_dir(path)
  if type(path) ~= "string" or path == "" then
    return vim.uv.cwd()
  end
  local expanded = fs.expand(path)
  local stat = vim.uv.fs_stat(expanded)
  if stat and stat.type == "file" then
    return fs.dirname(expanded)
  end
  return expanded
end

-- Plain Java projects have no Maven/Gradle marker. When the path points into
-- src/ (or src/main/java/...), treat the directory above src as the root.
local function root_above_src(dir)
  if type(dir) ~= "string" or dir == "" then
    return nil
  end
  local parent = dir:match("^(.*)/src$")
  if not parent then
    parent = dir:match("^(.*)/src/")
  end
  if parent and parent ~= "" then
    return parent
  end
  return nil
end

local function buffer_root(bufnr)
  local root = vim.fs.root(bufnr, ROOT_MARKERS)
  if root then
    return fs.normalize(root)
  end
  local name = vim.api.nvim_buf_get_name(bufnr)
  if type(name) == "string" and name ~= "" then
    local dir = fs.dirname(name)
    return fs.normalize(root_above_src(dir) or dir)
  end
  return fs.normalize(vim.uv.cwd())
end

function M.find_root(path)
  local dir = input_dir(path)
  local root = vim.fs.root(dir, ROOT_MARKERS)
  if root then
    return fs.normalize(root)
  end
  return fs.normalize(root_above_src(dir) or dir)
end

local function hash_path(path)
  return vim.fn.sha256(path):sub(1, 16)
end

-- Stable per-project jdtls data/workspace directory. It lives in Neovim's
-- cache directory so generated projects stay free of IDE metadata.
function M.workspace_dir(path)
  local root = M.find_root(path)
  return fs.join(vim.fn.stdpath("cache"), "scaffold", "jdtls", hash_path(root))
end

function M.settings(root)
  local java = {
    import = {
      generatesMetadataFilesAtProjectRoot = false,
    },
    configuration = {
      updateBuildConfiguration = "automatic",
    },
    compile = {
      nullAnalysis = { mode = "automatic" },
    },
    signatureHelp = { enabled = true },
    contentProvider = { preferred = "fernflower" },
  }
  if type(root) == "string" and root ~= "" then
    local has_maven = fs.exists(fs.join(root, "pom.xml"))
    local has_gradle = fs.exists(fs.join(root, "build.gradle"))
      or fs.exists(fs.join(root, "build.gradle.kts"))
    java.import.maven = { enabled = has_maven }
    java.import.gradle = { enabled = has_gradle }
    if not has_maven and not has_gradle then
      -- Plain Java projects have no build tool to describe source/output paths.
      java.project = {
        sourcePaths = { "src" },
        outputPath = "out",
      }
    end
  end
  return { java = java }
end

local function replace_table(target, source)
  for key in pairs(target) do
    target[key] = nil
  end
  for key, value in pairs(source) do
    target[key] = type(value) == "table" and vim.deepcopy(value) or value
  end
end

-- Keep config.settings as the same table reference: Neovim 0.11 stores it
-- before before_init runs, so reassigning config.settings would be ignored.
function M.before_init(_, config)
  if type(config) ~= "table" then
    return
  end
  if type(config.settings) ~= "table" then
    config.settings = {}
  end
  local root = nil
  if type(config.root_dir) == "string" and config.root_dir ~= "" then
    root = fs.normalize(config.root_dir)
  else
    local ok, buf = pcall(vim.api.nvim_get_current_buf)
    if ok then
      root = buffer_root(buf)
    end
  end
  local merged = vim.tbl_deep_extend("force", M.settings(root), config.settings)
  replace_table(config.settings, merged)
end

local function build_command(root, opts)
  local workspace = opts.workspace and fs.expand(opts.workspace) or M.workspace_dir(root)
  if opts.cmd then
    local argv = vim.deepcopy(opts.cmd)
    local has_data = false
    for _, arg in ipairs(argv) do
      if arg == "-data" then
        has_data = true
        break
      end
    end
    if not has_data then
      argv[#argv + 1] = "-data"
      argv[#argv + 1] = workspace
    end
    return argv, workspace, nil
  end
  local exe = process.which("jdtls")
  if not exe then
    return nil,
      workspace,
      "jdtls was not found on PATH. Install it with :ScaffoldInstall jdtls or pass opts.cmd to java_lsp_config()."
  end
  return { exe, "-data", workspace }, workspace, nil
end

local function resolve_root(pinned_root, maybe_config)
  if type(maybe_config) == "table" and type(maybe_config.root_dir) == "string" and maybe_config.root_dir ~= "" then
    return fs.normalize(maybe_config.root_dir)
  end
  if pinned_root then
    return pinned_root
  end
  return buffer_root(vim.api.nvim_get_current_buf())
end

-- Returns an opt-in config table for vim.lsp.config("jdtls", ...).
-- Optional path pins the config to one project; without it, root_markers
-- detect the root per buffer and the jdtls workspace is derived from it.
function M.config(path, opts)
  if type(path) == "table" and opts == nil then
    opts = path
    path = nil
  end
  opts = opts or {}
  if type(opts) ~= "table" then
    return nil, "java_lsp_config options must be a table"
  end
  if opts.cmd ~= nil then
    local ok, err = validator.command(opts.cmd)
    if not ok then
      return nil, "java_lsp_config: " .. err
    end
  end
  if opts.workspace ~= nil and (type(opts.workspace) ~= "string" or opts.workspace == "") then
    return nil, "java_lsp_config: workspace must be a non-empty string"
  end
  if opts.settings ~= nil and type(opts.settings) ~= "table" then
    return nil, "java_lsp_config: settings must be a table"
  end

  local pinned_root = nil
  if type(path) == "string" then
    pinned_root = M.find_root(path)
  elseif path ~= nil then
    return nil, "java_lsp_config: path must be a string"
  end

  local settings = vim.tbl_deep_extend("force", M.settings(pinned_root), opts.settings or {})
  local config = {
    filetypes = { "java" },
    root_markers = vim.deepcopy(ROOT_MARKERS),
    settings = settings,
    before_init = M.before_init,
  }
  if pinned_root then
    config.root_dir = pinned_root
  end

  config.cmd = function(dispatchers, maybe_config)
    local root = resolve_root(pinned_root, maybe_config)
    local argv, workspace, err = build_command(root, opts)
    if not argv then
      error("Scaffold: " .. tostring(err), 0)
    end
    local ok, workspace_err = fs.mkdirp(workspace)
    if not ok then
      error("Scaffold: could not create jdtls workspace: " .. tostring(workspace_err), 0)
    end
    return vim.lsp.rpc.start(argv, dispatchers, { cwd = root })
  end

  return config
end

return M
