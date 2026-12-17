-- Run from the repository root with nvim -l tests/ui_select.lua.
local spec
for _, plugin in ipairs(dofile("lua/plugins/ui.lua")) do
  if plugin[1] == "nvim-telescope/telescope.nvim" then
    spec = plugin
  end
end

local function check(preloaded)
  local function picker(items, _, on_choice)
    on_choice(items[1])
  end

  vim.ui.select = preloaded and picker or function()
    error("expected the Telescope picker")
  end
  local loads = 0
  package.loaded.lazy = {
    load = function(opts)
      loads = loads + 1
      assert(loads == 1, "vim.ui.select called its own loader again")
      assert(opts.plugins[1] == "telescope.nvim")
      -- Loading an already configured plugin does not reinstall its picker.
      if not preloaded then
        vim.ui.select = picker
      end
    end,
  }

  spec.init()
  for i = 1, 2 do
    local selected
    vim.ui.select({ i }, {}, function(item)
      selected = item
    end)
    assert(selected == i, "selection callback did not receive the choice")
  end
end

check(false)
check(true)
