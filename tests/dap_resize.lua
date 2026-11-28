-- Run from the repository root with nvim -l tests/dap_resize.lua.
local state = vim.fn.tempname()
local child = vim.fn.jobstart({ vim.v.progpath, "--embed", "--headless", "--clean", "-i", "NONE" }, {
  rpc = true,
  env = { XDG_STATE_HOME = state, XDG_CACHE_HOME = state },
})
local function command(cmd)
  vim.rpcrequest(child, "nvim_command", cmd)
end
local function lua(code)
  return vim.rpcrequest(child, "nvim_exec_lua", code, {})
end

local function test()
  command("set columns=160 lines=48 laststatus=3")
  lua([[
    vim.opt.rtp:prepend(vim.fn.getcwd())
    for _, name in ipairs({ "lazy.nvim", "LazyVim", "nvim-dap", "nvim-nio", "nvim-dap-ui" }) do
      vim.opt.rtp:append(vim.fn.stdpath("data") .. "/lazy/" .. name)
    end
    LazyVim = require("lazyvim.util")
    require("lazyvim.config.autocmds")
    require("config.autocmds")
    local spec = require("plugins.nvim-dap-ui")[1]
    spec.config(nil, spec.opts)
    require("dapui").open({ reset = true })
    vim.cmd("leftabove vsplit")
    vim.cmd("vertical resize 39")
  ]])
  local function sizes()
    return lua([[
      local sizes = {}
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        local ft = vim.bo[vim.api.nvim_win_get_buf(win)].filetype
        if ft == "" then
          ft = win == vim.api.nvim_get_current_win() and "first" or "second"
        end
        sizes[ft] = { vim.api.nvim_win_get_width(win), vim.api.nvim_win_get_height(win) }
      end
      return sizes
    ]])
  end
  local before = sizes()
  local function check(columns)
    local after = sizes()
    assert(after.dapui_scopes[1] == 40, ("sidebar at %d columns is %d wide"):format(columns, after.dapui_scopes[1]))
    assert(after.dapui_console[2] == 10, "bottom panel height changed")
    assert(math.abs(after.dapui_console[1] - after["dap-repl"][1]) <= 1, "bottom split lost its proportions")
    local available = after.first[1] + after.second[1]
    local expected = available * before.first[1] / (before.first[1] + before.second[1])
    assert(math.abs(after.first[1] - expected) <= 1, "editor split lost its proportions")
  end

  for _, grid in ipairs({ { 240, 72 }, { 120, 36 }, { 160, 48 } }) do
    command(("set columns=%d lines=%d"):format(unpack(grid)))
    check(grid[1])
  end

  -- A fresh divider adjustment becomes the reference for the next drag.
  command("vertical resize 72")
  before = sizes()
  for columns = 161, 190 do
    command("set columns=" .. columns)
  end
  check(190)
end

local ok, err = xpcall(test, debug.traceback)
vim.fn.jobstop(child)
vim.fn.jobwait({ child }, 2000)
vim.fn.delete(state, "rf")
assert(ok, err)
print("DAP resize passed")
