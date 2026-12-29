-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- Escape with the shared combo.
vim.keymap.set("i", vim.g.escape_combo, "<Esc>", { noremap = true, silent = true })
vim.keymap.set("t", vim.g.escape_combo, "<C-\\><C-n>", { noremap = true, silent = true })

-- Ignore indentation by pressing Alt+Enter
vim.keymap.set("i", "<a-cr>", "<cr><C-u>")

-- Prevent function keys from inserting text in Insert mode.
for _, modifier in ipairs({ "", "S-", "C-", "A-" }) do
  for key = 1, 12 do
    vim.keymap.set("i", ("<%sF%d>"):format(modifier, key), "<Nop>")
  end
end

-- Open and label terminals in the current editing window.
local function open_workspace_terminal(cmd, label)
  if cmd and cmd ~= "" then
    vim.cmd.terminal(cmd)
  else
    vim.cmd.terminal()
  end

  vim.b.workspace_terminal_name = label or "Shell"

  vim.cmd.startinsert()
end

-- Terminal in current window (regular buffer)
vim.keymap.set("n", "<leader>wt", function()
  open_workspace_terminal()
end, { desc = "Terminal" })

local use_cursor = vim.g.ai_terminal == "cursor"
local assistant_cmd = use_cursor and "agent" or "codex --no-alt-screen"
local assistant_label = use_cursor and "Cursor" or "Codex"
vim.keymap.set("n", "<leader>wa", function()
  open_workspace_terminal(assistant_cmd, assistant_label)
end, { desc = "Terminal with " .. assistant_label })

vim.keymap.set("n", "<leader>wc", function()
  open_workspace_terminal("claude", "Claude")
end, { desc = "Terminal with claude" })

vim.keymap.set("n", "<leader>wz", function()
  open_workspace_terminal("opencode", "OpenCode")
end, { desc = "Terminal with opencode" })

vim.keymap.set("n", "<leader>wr", function()
  require("terminal_picker").rename()
end, { desc = "Rename Terminal" })
