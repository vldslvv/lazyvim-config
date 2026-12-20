-- Run from the repository root with nvim -l tests/split_layout.lua.
vim.opt.rtp:prepend(vim.fn.getcwd())
local splits = require("local_plugins.split_layout")

-- Restoring another tab must leave the active tab's layout and focus alone.
vim.cmd.split()
vim.cmd("1resize 13")
local target = vim.fn.win_getid(1)
local original = vim.api.nvim_win_get_height(target)
local saved = splits.capture()
vim.cmd("1resize 8")
vim.cmd.tabnew()
vim.cmd.vsplit()
vim.cmd("vertical resize 22")
local other = vim.api.nvim_get_current_win()
local sizes = vim.fn.winrestcmd()
assert(splits.restore(saved))
assert(vim.api.nvim_win_get_height(target) == original)
assert(vim.api.nvim_get_current_win() == other)
assert(vim.fn.winrestcmd() == sizes)

-- A new split opened before the scheduled restore makes the snapshot stale.
vim.cmd.tabprevious()
vim.cmd("botright 5new")
splits.fit_bottom_split(saved, vim.api.nvim_get_current_win())
splits.restore_after_close(saved)
vim.cmd.close()
vim.cmd.vsplit()
vim.cmd("vertical resize 27")
sizes = vim.fn.winrestcmd()
local done = false
vim.schedule(function()
  done = true
end)
assert(vim.wait(200, function()
  return done
end))
assert(vim.fn.winrestcmd() == sizes)
assert(not splits.restore(saved))
vim.cmd.tabclose()
assert(not splits.restore(saved))
print("Split layout passed")
