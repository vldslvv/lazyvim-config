-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua

-- Editor appearance
-- Startup theme when no saved picker theme is available.
vim.g.default_colorscheme = "catppuccin-frappe"
vim.opt.wrap = true
-- Set to true to let the terminal background show through.
vim.g.transparent_background = false

-- Keep absolute line numbers on by default; <leader>uL still toggles relative numbers.
vim.opt.relativenumber = false

-- Make title include current directory
vim.opt.title = true
vim.opt.titlestring = "%{"
  .. "len(fnamemodify(getcwd(), ':t')) > 20"
  .. " ? strcharpart(fnamemodify(getcwd(), ':t'), 0, 19) . '…'"
  .. " : fnamemodify(getcwd(), ':t')"
  .. "} - nvim"

-- Editing behavior
-- Shared escape combo for editing, terminals, and Telescope.
vim.g.escape_combo = "jk"
-- Time to complete key sequences, including the escape combo (milliseconds).
vim.opt.timeoutlen = 300

-- Disable formatting on save by default; filetype overrides may enable it.
vim.g.autoformat = false
vim.g.minipairs_disable = true

-- Use one indentation level after an opening parenthesis in Python.
vim.g.python_indent = {
  open_paren = "shiftwidth()",
}

-- Completion and hover
-- Set true for automatic LSP hover on CursorHold; manual K works either way.
vim.g.autohover_enabled = false
-- Set false to use the standard rounded K popup for C++ too.
vim.g.cpp_smart_hover = true
-- Initial automatic completion popup state; toggle at runtime with <leader>u.
vim.g.blink_enable_auto_completion = true

-- Language support
vim.g.rust_enabled = true
vim.g.golang_enabled = false
vim.g.haskell_enabled = true
vim.g.helm_enabled = true
vim.g.terraform_enabled = false
vim.g.typescript_enabled = false
vim.g.gitlab_ci_enabled = false

vim.g.lazyvim_python_lsp = "pyright"
vim.g.lazyvim_python_ruff = "ruff"

-- Navigation and layout
vim.opt.splitkeep = "cursor"
vim.g.root_spec = { "cwd" }
vim.g.lazyvim_picker = "telescope"
vim.g.neotree_width = 40

-- Assistant opened by <leader>wa: "codex" or "cursor" (Cursor CLI).
vim.g.ai_terminal = "codex"

-- DAP UI dimensions (columns / lines)
vim.g.dapui_sidebar_width = 40
vim.g.dapui_bottom_height = 10
