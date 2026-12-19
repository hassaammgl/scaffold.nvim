-- Test command manager and test explorer helpers.

local build = require("scaffold.managers.build")
local process = require("scaffold.core.process")
local project_mod = require("scaffold.core.project")
local test_files = require("scaffold.core.test_files")
local utils = require("scaffold.utils")

local M = {}

function M.resolve(opts)
  return build.resolve(opts and opts.project, "test", opts)
end

function M.execute(opts)
  return build.execute("test", opts)
end

function M.files(opts)
  opts = opts or {}
  return test_files.discover(opts.project, opts)
end

function M.resolve_file(file, opts)
  opts = opts or {}
  local project = opts.project or project_mod.current()
  return test_files.command(project, file, opts)
end

function M.execute_file(file, opts)
  opts = opts or {}
  local spec, err = M.resolve_file(file, opts)
  if not spec then
    utils.warn("Scaffold: " .. tostring(err))
    return nil, err
  end
  if not build.confirm(spec, spec.cwd, { confirm = opts.confirm }) then
    utils.notify("Scaffold: test cancelled.")
    return nil, "cancelled"
  end
  local job_id, buf = process.terminal(spec.argv, {
    cwd = spec.cwd,
    label = "test",
    split = opts.split,
  })
  if not job_id then
    utils.error("Scaffold: could not start test: " .. tostring(buf))
    return nil, buf
  end
  utils.notify(("Scaffold test: %s\ncwd: %s"):format(utils.display_argv(spec.argv), spec.cwd))
  return job_id, spec
end

return M
