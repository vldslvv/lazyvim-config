-- Run from the repository root with nvim -l tests/terminal_view.lua.
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.opt.rtp:append(vim.fn.stdpath("data") .. "/lazy/snacks.nvim")
local api = vim.api
local terminal = require("snacks").terminal
local opts = require("plugins.terminal").opts.terminal
opts.shell = "cat"
opts.interactive = false
opts.win.height = 6
vim.o.laststatus = 3
vim.o.splitkeep = "cursor"

local editor = api.nvim_get_current_win()
vim.cmd("rightbelow vnew")
local side, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
local height = api.nvim_win_get_height(side)
local function top()
  vim.cmd.redraw()
  return vim.fn.getwininfo(side)[1].topline
end

-- Leave scrollback above the screen and four blank rows below the prompt.
local command = ([[
  stty -echo
  seq 1 100
  printf '\033[2J\033[H'
  seq 1 %d
  printf READY
  while read -r line; do printf '\r%%s' "$line"; done
]]):format(height - 5)
local job = vim.fn.jobstart({ "sh", "-c", command }, { term = true })
assert(
  vim.wait(1000, function()
    return vim.fn.search("READY", "cw") > 0
  end),
  "missing side terminal prompt"
)
vim.fn.winrestview({ topline = api.nvim_buf_line_count(buf) - height + 1 })
local prompt = api.nvim_win_get_cursor(side)
api.nvim_set_current_win(editor)
local original = top()
assert(original > 1 and prompt[1] - original == height - 5)

local function wait_for_refresh(action)
  local tick = api.nvim_buf_get_changedtick(buf)
  action()
  assert(
    vim.wait(500, function()
      return api.nvim_buf_get_changedtick(buf) ~= tick
    end),
    "side terminal did not refresh"
  )
  local done = false
  vim.schedule(function()
    done = true
  end)
  assert(vim.wait(500, function()
    return done
  end))
end

local function toggle()
  wait_for_refresh(function()
    terminal.focus(nil, opts)
  end)
end

for _ = 1, 3 do
  toggle()
  assert(api.nvim_win_get_height(side) < height)
  toggle()
  assert(top() == original, ("side terminal scrolled from line %d to %d"):format(original, top()))
  assert(api.nvim_win_get_height(side) == height)
  assert(vim.deep_equal(api.nvim_win_get_cursor(side), prompt))
  assert(api.nvim_get_current_win() == editor)
end

-- A shell can repaint its prompt independently after the resize refresh.
wait_for_refresh(function()
  api.nvim_chan_send(job, "READY\n")
end)
assert(top() == original, "shell repaint scrolled the terminal")

-- A changed prompt is real output. Leave Neovim's normal scrolling alone.
toggle()
toggle()
wait_for_refresh(function()
  api.nvim_chan_send(job, "BUSY!\n")
end)
assert(top() + height - 1 == prompt[1], "new output restored a stale view")

-- Scrolling a terminal while the bottom split is open supersedes its saved view,
-- even if the cursor stays on the same line.
api.nvim_set_current_win(side)
api.nvim_win_set_cursor(side, { 50, 0 })
vim.cmd("normal! zz")
api.nvim_set_current_win(editor)
local centered = top()
toggle()
local bottom = api.nvim_get_current_win()
api.nvim_set_current_win(side)
vim.cmd("normal! zt")
assert(top() == 50)
api.nvim_set_current_win(bottom)
toggle()
assert(top() == 50 and top() ~= centered, "manual scroll was lost")

-- A full-screen redraw can discard scrollback and move the cursor while
-- the smaller pane is visible, then recreate the same screen on expansion.
api.nvim_set_current_win(side)
vim.cmd.enew()
buf = api.nvim_get_current_buf()
local draw = ([[
  stty -echo
  seq 1 100
  while :; do
    printf '\033[2J\033[H'
    seq 1 %d
    printf 'input> '
    read -r command || exit
    printf '\033[3J\033[2J\033[Hcompact'
    read -r command || exit
    printf '\033[2J\033[H'
    seq 1 %d
  done
]]):format(height - 6, height)
job = vim.fn.jobstart({ "sh", "-c", draw }, { term = true })
assert(vim.wait(1000, function()
  return vim.fn.search("input>", "cw") > 0
end))
local row = height - 6
api.nvim_win_set_cursor(side, { vim.fn.line("."), 3 })
vim.fn.winrestview({ topline = vim.fn.line(".") - row })
api.nvim_set_current_win(editor)
for _ = 1, 3 do
  toggle()
  wait_for_refresh(function()
    api.nvim_chan_send(job, "shrink\n")
  end)
  toggle()
  wait_for_refresh(function()
    api.nvim_chan_send(job, "expand\n")
  end)
  local expected = 2 -- one row of scrollback after repainting
  assert(top() == expected, "redraw lost the first visible row")
  assert(vim.deep_equal(api.nvim_win_get_cursor(side), { expected + row, 3 }), "cursor drifted on redraw")
end

-- Repainting a long conversation can replace the entire scrollback even
-- after the first resize refresh has put the original text back.
api.nvim_set_current_win(side)
vim.cmd.enew()
buf = api.nvim_get_current_buf()
local conversation = [[
  stty -echo
  while :; do
    printf '\033[3J\033[2J\033[H'
    seq 1 80
    printf 'input> \nstatus\nfooter'
    read -r command || exit
  done
]]
job = vim.fn.jobstart({ "sh", "-c", conversation }, { term = true })
assert(vim.wait(1000, function()
  return vim.fn.search("input>", "cw") > 0
end))
local input = { vim.fn.line("."), 3 }
api.nvim_win_set_cursor(side, input)
vim.fn.winrestview({ topline = api.nvim_buf_line_count(buf) - height + 1 })
api.nvim_set_current_win(editor)
for _ = 1, 6 do
  toggle()
  wait_for_refresh(function()
    api.nvim_chan_send(job, "redraw\n")
  end)
  assert(top() + api.nvim_win_get_height(side) - 1 == api.nvim_buf_line_count(buf), "lost latest reply")
  assert(vim.deep_equal(api.nvim_win_get_cursor(side), input), "cursor left the input after repaint")
end
print("Terminal view passed")
