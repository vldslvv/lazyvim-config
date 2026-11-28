"""Check restored pane sizing and status-line placement with installed plugins."""

import argparse
import os
import subprocess
import tempfile
from pathlib import Path

COMMON = r"""
vim.opt.rtp:prepend(vim.env.REPO)
local function utility_window(filetype)
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == (filetype or vim.env.POSITION) then
      return win
    end
  end
end
local function setup_tree()
  local opts = require("plugins.neo-tree")[1].opts(nil, {})
  opts.enable_git_status = false
  opts.enable_diagnostics = false
  opts.filesystem.use_libuv_file_watcher = false
  require("neo-tree").setup(opts)
end

local function run(test)
  vim.schedule(function()
    local ok, err = xpcall(test, debug.traceback)
    if not ok then
      io.stderr:write(err .. "\n")
      vim.cmd("cquit 1")
    end
    vim.cmd("qa!")
  end)
end
"""

INIT = r"""
for _, name in ipairs({ "plenary.nvim", "nui.nvim", "neo-tree.nvim", "persistence.nvim", "noice.nvim" }) do
  vim.opt.rtp:append(vim.env.PLUGINS .. "/" .. name)
end
vim.o.columns = vim.env.STAGE == "restore-wide" and 197 or 160
vim.o.lines = 48
vim.o.equalalways = true
vim.o.laststatus = 3
require("noice").setup({
  lsp = { hover = { enabled = false }, signature = { enabled = false } },
})
local vertical = vim.env.POSITION == "left" or vim.env.POSITION == "right"
local dimension = vertical and vim.api.nvim_win_get_width or vim.api.nvim_win_get_height
local with_dap = vim.env.STAGE == "save-dap" or vim.env.STAGE == "restore-dap"
if with_dap then
  for _, name in ipairs({ "nvim-dap", "nvim-dap-ui", "nvim-nio" }) do
    vim.opt.rtp:append(vim.env.PLUGINS .. "/" .. name)
  end
end
setup_tree()
require("local_plugins.session_restore").setup()

run(function()
  assert(vim.wait(3000, function() return vim.o.cmdheight == 0 end), "Noice did not hide the command line")
  -- Persistence loads on the first file, after Noice. On exit, Noice detaches
  -- first, reserving a command-line row before the session sizes are captured.
  require("plugins.persistence")[1].config(nil, { dir = vim.env.CASE .. "/sessions/", branch = false })
  if vim.env.STAGE == "save" or vim.env.STAGE == "save-dap" then
    vim.cmd.edit(vim.env.CASE .. "/file.txt")
    require("neo-tree.command").execute({ position = vim.env.POSITION, dir = vim.env.CASE })
    assert(vim.wait(3000, function() return utility_window("neo-tree") ~= nil end), "tree did not open")
    if with_dap then
      local spec = require("plugins.nvim-dap-ui")[1]
      require("dapui").setup(spec.opts)
      require("dapui").open()
    end
    if vertical then
      vim.api.nvim_win_set_width(utility_window("neo-tree"), 37)
    else
      vim.api.nvim_win_set_height(utility_window("neo-tree"), 11)
    end
    vim.api.nvim_set_current_win(vim.fn.bufwinid(vim.env.CASE .. "/file.txt"))
    vim.fn.writefile({ tostring(dimension(utility_window("neo-tree"))) }, vim.env.CASE .. "/size")
    vim.cmd.tabnew(vim.env.CASE .. "/file.txt")
    if with_dap then
      require("dapui").open()
      local console = require("dapui").elements.console.buffer()
      vim.api.nvim_buf_call(console, function()
        vim.fn.jobstart({ "sh", "-c", 'printf x >> "$CASE/dap-console-starts"; sleep 5' }, { term = true })
      end)
      vim.bo[console].buflisted = true
      assert(vim.wait(3000, function()
        return vim.fn.filereadable(vim.env.CASE .. "/dap-console-starts") == 1
      end), "DAP console did not start")
    end
    vim.cmd.tabprevious()
    -- Normal exit exercises PersistenceSavePre and :mksession.
  else
    require("persistence").load()
    assert(vim.wait(3000, function()
      local win = utility_window("neo-tree")
      return win and vim.b[vim.api.nvim_win_get_buf(win)].neo_tree_source ~= nil
    end), "tree did not restore")
    vim.wait(100, function() return false end)
    local selected = vim.api.nvim_get_current_tabpage()
    assert(#vim.api.nvim_list_tabpages() == 2, "session did not restore both tabs")
    if with_dap then
      for index, tab in ipairs(vim.api.nvim_list_tabpages()) do
        assert(#vim.api.nvim_tabpage_list_wins(tab) == (index == 1 and 2 or 1),
          "session restored DAP splits")
      end
      assert(vim.fn.readfile(vim.env.CASE .. "/dap-console-starts")[1] == "x", "session restarted the DAP console")
    end
    for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
      vim.api.nvim_set_current_tabpage(tab)
      assert(vim.o.cmdheight == 0, "restoring pane sizes moved the status line above a blank command-line row")
    end
    vim.api.nvim_set_current_tabpage(selected)
    local tree = utility_window("neo-tree")
    local expected = tonumber(vim.fn.readfile(vim.env.CASE .. "/size")[1])
    assert(dimension(tree) == expected, string.format(
      "%s initial restored size differs: expected=%d, actual=%d", vim.env.POSITION, expected, dimension(tree)
    ))
    vim.api.nvim_set_current_win(vim.fn.bufwinid(vim.env.CASE .. "/file.txt"))
    if vertical then
      vim.cmd.vsplit()
    else
      vim.cmd.split()
    end
    vim.cmd.close()
    vim.wait(100, function() return false end)
    local actual = dimension(tree)
    print(string.format("%s Neo-tree size: saved=%d, after split/close=%d", vim.env.POSITION, expected, actual))
    assert(actual == expected, "restored Neo-tree expanded after closing the split")
    require("persistence").stop()
  end
end)
"""

UTILITY_INIT = r"""
for _, name in ipairs({ "lazy.nvim", "LazyVim", "plenary.nvim", "nui.nvim", "neo-tree.nvim", "neogit", "snacks.nvim" }) do
  vim.opt.rtp:append(vim.env.PLUGINS .. "/" .. name)
end
vim.o.columns = 160
vim.o.lines = 48
vim.opt.sessionoptions = { "buffers", "curdir", "tabpages", "winsize", "help", "globals", "skiprtp", "folds" }
local persistence
for _, spec in ipairs(require("lazyvim.plugins.util")) do
  if spec[1] == "folke/persistence.nvim" then
    persistence = spec
    persistence.dir = vim.env.PLUGINS .. "/persistence.nvim"
    persistence.opts = { dir = vim.env.CASE .. "/sessions/", branch = false }
  end
end
require("lazy").setup({
  spec = { persistence, require("plugins.persistence")[1] },
  install = { missing = false },
  checker = { enabled = false },
  change_detection = { enabled = false },
  performance = { rtp = { reset = false } },
  lockfile = vim.env.CASE .. "/lazy-lock.json",
})
local function open_tree()
  setup_tree()
  require("neo-tree.command").execute({ position = "left", dir = vim.env.CASE })
end
local function open_neogit(kind)
  require("neogit").setup({ integrations = { diffview = false, telescope = false } })
  require("neogit").open({ kind = kind, cwd = vim.env.CASE })
end
run(function()
  local stage = vim.env.STAGE
  if stage == "seed" then
    vim.cmd.edit(vim.env.CASE .. "/file.txt")
  elseif stage == "idle" then
    -- An untouched startup screen must keep the previous session.
  elseif stage == "loaded-idle" then
    -- Loading the session picker and cancelling must keep it too.
    require("persistence")
  elseif stage == "save-layout" or stage == "save-layout-legacy" or stage == "save-order-legacy" then
    vim.cmd.lcd(vim.fn.fnameescape(vim.env.CASE .. "/work"))
    vim.cmd.terminal("pwd; exec sleep 15")
    vim.cmd.lcd(vim.fn.fnameescape(vim.env.CASE))
    if stage ~= "save-order-legacy" then
      local terminal = vim.api.nvim_get_current_win()
      open_tree()
      assert(vim.wait(3000, function() return utility_window("neo-tree") ~= nil end), "tree did not open")
      vim.api.nvim_win_set_width(utility_window("neo-tree"), 37)
      vim.api.nvim_set_current_win(terminal)
    end
    open_neogit("tab")
    assert(vim.wait(3000, function() return utility_window() ~= nil end), "Neogit did not open")
    vim.cmd.tabfirst()
    if stage ~= "save-layout" then
      vim.opt.sessionoptions:remove("terminal")
      local persistence = require("persistence")
      persistence.save = function()
        vim.cmd("mksession! " .. vim.fn.fnameescape(persistence.current()))
      end
    end
  elseif stage == "restore-layout" or stage == "restore-layout-legacy" or stage == "restore-order-warm" then
    if stage == "restore-order-warm" then
      open_neogit("replace")
      assert(vim.wait(3000, function() return utility_window() ~= nil end), "warm Neogit did not open")
    end
    require("persistence").load()
    assert(vim.wait(3000, function() return utility_window() ~= nil end), "Neogit did not restore")
    vim.wait(100, function() return false end)
    local tabs = vim.api.nvim_list_tabpages()
    assert(#tabs == 2, "restore changed the tab count")
    assert(vim.api.nvim_win_get_tabpage(utility_window()) == tabs[2], "Neogit moved from tab 2")
    assert(vim.api.nvim_get_current_tabpage() == tabs[1], "Neogit took focus from tab 1")
    if stage ~= "restore-order-warm" then
      local wins = vim.api.nvim_tabpage_list_wins(tabs[1])
      assert(#wins == 2, "restore lost the editing split beside Neo-tree")
      assert(vim.bo[vim.api.nvim_win_get_buf(wins[1])].filetype == "neo-tree", "Neo-tree moved from the sidebar")
      assert(vim.api.nvim_win_get_width(wins[1]) == 37, "Neo-tree lost its saved width")
      assert(vim.api.nvim_get_current_win() == wins[2], "restore did not focus the editing split")
      local buf = vim.api.nvim_win_get_buf(wins[2])
      if stage == "restore-layout-legacy" then
        assert(vim.api.nvim_buf_get_name(buf) == "", "legacy session lost its empty editing pane")
      else
        assert(vim.bo[buf].buftype == "terminal", "restored terminal pane is empty")
        assert(vim.wait(3000, function()
          return vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == vim.env.CASE .. "/work"
        end), "terminal command did not run in its original directory")
      end
    end
    require("persistence").stop()
  elseif stage == "save" then
    require("snacks").setup({ dashboard = { enabled = false } })
    require("snacks").dashboard.open({ buf = 0, win = 0, sections = { { text = "Session fixture" } } })
    if vim.env.POSITION == "neo-tree" then
      open_tree()
    else
      open_neogit("replace")
    end
    assert(vim.wait(3000, function() return utility_window() ~= nil end), "utility pane did not open")
    if vim.env.POSITION == "neo-tree" then
      vim.api.nvim_win_set_width(utility_window(), 37)
    end
    vim.api.nvim_set_current_win(utility_window())
  else
    require("persistence").load()
    assert(vim.wait(3000, function()
      local win = utility_window()
      return win and (vim.env.POSITION ~= "neo-tree" or vim.b[vim.api.nvim_win_get_buf(win)].neo_tree_source ~= nil)
    end), "utility-only session restored the older file session instead of the utility pane")
    vim.wait(100, function() return false end)
    assert(vim.api.nvim_get_current_win() == utility_window(), "restored utility pane lost focus")
    if vim.env.POSITION == "neo-tree" then
      assert(vim.api.nvim_win_get_width(utility_window()) == 37, "restored tree lost its saved width")
      local state = require("neo-tree.sources.manager").get_state_for_window(utility_window())
      assert(state.path == vim.env.CASE, "restored tree lost its root")
    end
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      assert(vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win)) ~= vim.env.CASE .. "/file.txt",
        "restore reopened a stale file from the previous session")
    end
    require("persistence").stop()
  end
end)
"""


def run_case(repo, plugins, position, init_source=INIT, stages=("save", "restore")):
    with tempfile.TemporaryDirectory(prefix="session-restore-") as directory:
        case = Path(directory)
        (case / "file.txt").write_text("session sizing fixture\n")
        init = case / "init.lua"
        init.write_text(COMMON + init_source)
        if position == "NeogitStatus":
            subprocess.run(["git", "init", "-q", str(case)], check=True)
            (case / "work").mkdir()
        env = dict(
            os.environ,
            REPO=str(repo),
            PLUGINS=str(plugins.resolve()),
            CASE=str(case),
            POSITION=position,
        )
        for kind in ("CONFIG", "DATA", "STATE", "CACHE"):
            env[f"XDG_{kind}_HOME"] = str(case / kind.lower())
            (case / kind.lower() / "nvim").mkdir(parents=True)
        env["NVIM_LOG_FILE"] = str(case / "nvim.log")
        for stage in stages:
            result = subprocess.run(
                ["nvim", "--headless", "-i", "NONE", "-u", str(init)],
                check=False,
                cwd=case,
                env=dict(env, STAGE=stage),
                capture_output=True,
                text=True,
                timeout=15,
            )
            print(result.stdout + result.stderr, end="")
            if result.returncode:
                raise SystemExit(result.returncode)
            if stage in ("seed", "idle", "loaded-idle"):
                sessions = {
                    p.name: p.read_bytes() for p in (case / "sessions").glob("*.vim")
                }
                if stage == "seed":
                    assert sessions, "seed session was not saved"
                    seeded = sessions
                else:
                    assert sessions == seeded, (
                        "unused editor overwrote the previous session"
                    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--plugins", type=Path, default=Path.home() / ".local/share/nvim/lazy"
    )
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[1]
    run_case(repo, args.plugins, "left", stages=("save-dap", "restore-dap"))
    run_case(repo, args.plugins, "right", stages=("save", "restore-wide"))
    for position in ("top", "bottom"):
        run_case(repo, args.plugins, position)
    for pane in ("neo-tree", "NeogitStatus"):
        idle = ("idle", "loaded-idle") if pane == "neo-tree" else ()
        run_case(
            repo, args.plugins, pane, UTILITY_INIT, ("seed", *idle, "save", "restore")
        )
    for stages in (
        ("save-layout", "restore-layout"),
        ("save-layout-legacy", "restore-layout-legacy"),
        ("save-order-legacy", "restore-order-warm"),
    ):
        run_case(
            repo, args.plugins, "NeogitStatus", init_source=UTILITY_INIT, stages=stages
        )
    print(
        "PASS: pane sizing across terminal widths, status-line placement, tab order and focus, "
        "terminal splits, DAP pane exclusion, legacy and utility-only sessions, and unused-editor preservation"
    )


if __name__ == "__main__":
    main()
