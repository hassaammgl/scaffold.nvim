-- Test explorer: discover test files and run one file or the whole suite.

local project_mod = require("scaffold.core.project")
local test_manager = require("scaffold.managers.test")
local select = require("scaffold.ui.select")
local utils = require("scaffold.utils")

local M = {}

function M.open(opts)
  opts = opts or {}
  local project = opts.project or project_mod.current()
  if not project then
    utils.warn("Scaffold: no current project. Open or create a project first.")
    return nil
  end
  local files = test_manager.files({ project = project })
  local choices = {
    {
      label = "Run all tests",
      detail = "project test command",
      kind = "all",
    },
  }
  for _, file in ipairs(files or {}) do
    choices[#choices + 1] = {
      label = file.relative,
      detail = "single test file",
      kind = "file",
      file = file,
    }
  end
  local choice = select.choose("Test explorer", choices, {
    format_item = function(item)
      if item.detail then
        return item.label .. " — " .. item.detail
      end
      return item.label
    end,
  })
  if not choice then
    return nil
  end
  if choice.kind == "all" then
    return test_manager.execute({ project = project, split = opts.split })
  end
  return test_manager.execute_file(choice.file, { project = project, split = opts.split })
end

return M
