local function focus_picked_window()
  local win = require("window-picker").pick_window()
  if win then
    vim.api.nvim_set_current_win(win)
  end
end

return {
  {
    "s1n7ax/nvim-window-picker",
    name = "window-picker",
    event = "VeryLazy",
    version = "2.*",
    keys = {
      { "<M-w>", focus_picked_window, desc = "Pick Window to Focus" },
      { "<leader>wp", focus_picked_window, desc = "Pick Window to Focus" },
    },
    opts = {
      hint = "floating-big-letter",
      -- Include terminals while keeping the default utility-window filters.
      filter_rules = { bo = { buftype = {} } },
    },
  },
}
