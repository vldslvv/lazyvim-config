-- Run from the repository root with nvim -l tests/terminal_resize.lua.
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.opt.rtp:append(vim.fn.stdpath("data") .. "/lazy/snacks.nvim")
local terminal = require("snacks").terminal
local opts = require("plugins.terminal").opts.terminal
opts.shell = "cat"
opts.interactive = false
opts.win.height = 6
vim.o.laststatus = 3

local function heights()
  local rows = {}
  for _, pane in ipairs(vim.fn.winlayout()[2]) do
    if vim.bo[vim.api.nvim_win_get_buf(pane[2])].buftype ~= "terminal" then
      table.insert(rows, vim.api.nvim_win_get_height(pane[2]))
    end
  end
  return rows
end

local function total(rows)
  return vim.iter(rows):fold(0, function(sum, height)
    return sum + height
  end)
end

local function check_proportions(before)
  local after = heights()
  local scale = total(after) / total(before)
  for i, height in ipairs(before) do
    assert(math.abs(after[i] - height * scale) < 1, vim.inspect({ before, after }))
  end
end

local function check_toggles()
  local before = heights()
  for _ = 1, 3 do
    local term = terminal(nil, opts)
    assert(vim.api.nvim_win_get_height(term.win) == opts.win.height)
    if math.max(unpack(before)) - math.min(unpack(before)) <= 1 then
      local rows = heights()
      assert(math.max(unpack(rows)) - math.min(unpack(rows)) <= 1, vim.inspect(rows))
    else
      check_proportions(before)
    end
    term:hide()
    assert(
      vim.wait(200, function()
        return vim.deep_equal(heights(), before)
      end),
      "original heights were not restored"
    )
  end
end

vim.cmd.split()
vim.cmd("1resize 14")
check_toggles()

vim.cmd.split()
vim.cmd("1resize 7")
vim.cmd("2resize 6")
check_toggles()
vim.cmd("1resize 10")
vim.cmd("2resize 6")
check_toggles()

-- Moving a divider while the terminal is open replaces the original proportions.
local term = terminal(nil, opts)
vim.fn.win_move_statusline(1, -2)
local adjusted = heights()
term:hide()
local closed = false
vim.schedule(function()
  closed = true
end)
assert(vim.wait(200, function()
  return closed
end))
check_proportions(adjusted)

-- A fixed results pane below two resizable editors, as with Neotest and Trouble.
vim.o.cmdheight = 0
vim.cmd("3resize 4")
vim.cmd("1resize 11")
local panel = vim.fn.win_getid(3)
vim.wo[panel].winfixheight = true
local original = heights()
for _ = 1, 3 do
  term:show()
  local rows = heights()
  assert(rows[3] == original[3], "fixed panel changed height")
  local expected = (rows[1] + rows[2]) * original[1] / (original[1] + original[2])
  assert(math.abs(rows[1] - expected) < 1, vim.inspect({ original, rows }))
  term:hide()
  assert(
    vim.wait(200, function()
      return vim.deep_equal(heights(), original)
    end),
    "layout with fixed panel drifted"
  )
end
assert(vim.wo[panel].winfixheight)

-- When the terminal would squeeze a fixed pane, shrink the terminal instead.
local requested = term.opts.height
term.opts.height = 18
term:show()
assert(heights()[3] == original[3], "large terminal squeezed the fixed panel")
term:hide()
assert(vim.wait(200, function()
  return vim.deep_equal(heights(), original)
end))
term.opts.height = requested

-- The editor stack can also be beside a fixed-width sidebar.
vim.cmd("topleft 18vsplit")
local sidebar = vim.api.nvim_get_current_win()
vim.wo[sidebar].winfixwidth = true
local top, bottom = vim.fn.win_getid(2), vim.fn.win_getid(3)
local height = vim.api.nvim_win_get_height
term:show()
assert(vim.api.nvim_win_get_width(sidebar) == 18)
assert(height(panel) == original[3])
local expected = (height(top) + height(bottom)) * original[1] / (original[1] + original[2])
assert(math.abs(height(top) - expected) < 1, "nested panes lost their proportions")
term:hide()
assert(
  vim.wait(200, function()
    return vim.deep_equal({ height(top), height(bottom), height(panel) }, original)
  end),
  "nested layout drifted"
)
assert(vim.api.nvim_win_get_width(sidebar) == 18)
term:close()
print("Terminal resize passed")
