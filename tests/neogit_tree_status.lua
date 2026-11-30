-- With this config installed, run nvim --headless -i NONE -c "luafile tests/neogit_tree_status.lua"
local function test()
  local repo = vim.fn.tempname()
  vim.fn.mkdir(repo, "p")
  vim.api.nvim_set_current_dir(repo)
  local function git(...)
    local result = vim.system(vim.list_extend({ "git", "--no-optional-locks" }, { ... }), { text = true }):wait()
    assert(result.code == 0, result.stderr)
    return result.stdout
  end
  git("init", "-q")
  vim.fn.writefile({ "initial" }, "sample.txt")
  git("add", "sample.txt")
  git("-c", "user.name=Test", "-c", "user.email=test@example.org", "commit", "--no-gpg-sign", "-qm", "initial")
  vim.fn.writefile({ "changed" }, "sample.txt")

  local editor = vim.api.nvim_get_current_tabpage()
  vim.cmd("Neotree show filesystem left")
  local buf
  assert(
    vim.wait(4000, function()
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(editor)) do
        buf = vim.api.nvim_win_get_buf(win)
        if vim.bo[buf].filetype == "neo-tree" then
          return true
        end
      end
    end),
    "missing filesystem tree"
  )
  local symbols = require("neo-tree").config.default_component_configs.git_status.symbols
  local function expect_icon(status)
    local row
    local matched = vim.wait(4000, function()
      for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
        if line:find("sample.txt", 1, true) then
          row = line
          return row:find(symbols[status], 1, true) ~= nil
        end
      end
    end)
    assert(matched, ("expected %s icon for sample.txt, saw %s"):format(status, row or "no file"))
  end
  expect_icon("unstaged")

  vim.cmd.Neogit()
  assert(
    vim.wait(4000, function()
      return vim.bo.filetype == "NeogitStatus" and vim.fn.search("sample.txt", "nw") > 0
    end),
    "Neogit did not display the changed file"
  )
  local neogit = vim.api.nvim_get_current_tabpage()
  assert(neogit ~= editor, "expected Neogit to open in another tab")

  local function apply(key, porcelain, status)
    vim.api.nvim_set_current_tabpage(neogit)
    assert(vim.fn.search("sample.txt", "cw") > 0)
    vim.cmd.normal(key)
    assert(
      vim.wait(4000, function()
        return git("status", "--porcelain"):sub(1, 2) == porcelain
      end),
      "Neogit did not change the index"
    )
    -- Let the filesystem watcher deliver the index change while Neogit's tab is active.
    vim.wait(800)
    vim.api.nvim_set_current_tabpage(editor)
    expect_icon(status)
  end
  apply("s", "M ", "staged")
  apply("u", " M", "unstaged")
end

vim.schedule(function()
  local ok, err = xpcall(test, debug.traceback)
  if not ok then
    io.stderr:write(err .. "\n")
    vim.cmd("cquit 1")
  end
  print("Neo-tree Git icons updated after staging and unstaging in Neogit")
  vim.cmd("qa!")
end)
