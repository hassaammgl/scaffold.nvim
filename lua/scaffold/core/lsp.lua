-- Opt-in language-server config tables for all built-in languages.
--
-- Nothing is started or enabled here. Users pass the returned table to
-- vim.lsp.config(server_name, ...) and vim.lsp.enable(server_name).

local fs = require("scaffold.core.filesystem")
local process = require("scaffold.core.process")
local validator = require("scaffold.core.validator")

local M = {}

local SPECS = {
  c = {
    filetypes = { "c" },
    root_markers = { "CMakeLists.txt", "compile_commands.json", "Makefile", ".git" },
    candidates = { { "clangd" } },
  },
  cpp = {
    filetypes = { "cpp", "c" },
    root_markers = { "CMakeLists.txt", "compile_commands.json", "Makefile", ".git" },
    candidates = { { "clangd" } },
  },
  javascript = {
    filetypes = { "javascript", "javascriptreact" },
    root_markers = { "package.json", "jsconfig.json", "tsconfig.json", ".git" },
    candidates = { { "vtsls", "--stdio" }, { "typescript-language-server", "--stdio" } },
  },
  typescript = {
    filetypes = { "typescript", "typescriptreact", "javascript", "javascriptreact" },
    root_markers = { "tsconfig.json", "package.json", "jsconfig.json", ".git" },
    candidates = { { "vtsls", "--stdio" }, { "typescript-language-server", "--stdio" } },
  },
  bun = {
    filetypes = { "typescript", "typescriptreact", "javascript", "javascriptreact" },
    root_markers = { "bun.lock", "bun.lockb", "bunfig.toml", "tsconfig.json", "package.json", ".git" },
    candidates = { { "vtsls", "--stdio" }, { "typescript-language-server", "--stdio" } },
  },
  python = {
    filetypes = { "python" },
    root_markers = { "pyproject.toml", "requirements.txt", "setup.py", "setup.cfg", "uv.lock", ".git" },
    candidates = {
      { "basedpyright-langserver", "--stdio" },
      { "pyright-langserver", "--stdio" },
      { "pylsp" },
    },
  },
  lua = {
    filetypes = { "lua" },
    root_markers = { ".luarc.json", "stylua.toml", ".stylua.toml", ".luacheckrc", ".git" },
    candidates = { { "lua-language-server" }, { "lua-ls" } },
  },
  rust = {
    filetypes = { "rust" },
    root_markers = { "Cargo.toml", "Cargo.lock", "rust-toolchain.toml", "rust-toolchain", ".git" },
    candidates = { { "rust-analyzer" } },
  },
  php = {
    filetypes = { "php" },
    root_markers = { "composer.json", "composer.lock", "phpunit.xml", "phpunit.xml.dist", ".git" },
    candidates = { { "phpactor", "language-server" }, { "intelephense", "--stdio" } },
  },
  dart = {
    filetypes = { "dart" },
    root_markers = { "pubspec.yaml", "pubspec.lock", "analysis_options.yaml", ".git" },
    candidates = {
      { "dart", "language-server", "--protocol=lsp" },
      { "flutter", "language-server", "--protocol=lsp" },
    },
  },
}

local function choose_argv(candidates, opts)
  if opts.cmd ~= nil then
    local ok, err = validator.command(opts.cmd)
    if not ok then
      return nil, err
    end
    return vim.deepcopy(opts.cmd), nil
  end
  for _, argv in ipairs(candidates) do
    if process.executable(argv[1]) then
      return vim.deepcopy(argv), nil
    end
  end
  return vim.deepcopy(candidates[1]), nil
end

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

function M.config(language, path, opts)
  if type(path) == "table" and opts == nil then
    opts = path
    path = nil
  end
  opts = opts or {}
  if type(opts) ~= "table" then
    return nil, "lsp_config options must be a table"
  end
  if type(language) ~= "string" or language == "" then
    return nil, "language is required"
  end
  if path ~= nil and type(path) ~= "string" then
    return nil, "path must be a string"
  end
  if language == "java" then
    return require("scaffold.core.java_lsp").config(path, opts)
  end
  local spec = SPECS[language]
  if not spec then
    return nil, "unsupported language: " .. language
  end
  if opts.settings ~= nil and type(opts.settings) ~= "table" then
    return nil, "settings must be a table"
  end
  if opts.root_markers ~= nil then
    if type(opts.root_markers) ~= "table" or #opts.root_markers == 0 then
      return nil, "root_markers must be a non-empty list"
    end
    for _, marker in ipairs(opts.root_markers) do
      if type(marker) ~= "string" or marker == "" then
        return nil, "root_markers must contain non-empty strings"
      end
    end
  end
  local argv, cmd_err = choose_argv(spec.candidates, opts)
  if not argv then
    return nil, "lsp_config: " .. tostring(cmd_err)
  end
  local config = {
    filetypes = vim.deepcopy(spec.filetypes),
    root_markers = vim.deepcopy(opts.root_markers or spec.root_markers),
    cmd = argv,
    settings = vim.deepcopy(opts.settings or {}),
  }
  if type(path) == "string" and path ~= "" then
    local dir = input_dir(path)
    local root = vim.fs.root(dir, config.root_markers) or dir
    config.root_dir = fs.normalize(root)
  end
  return config
end

return M
