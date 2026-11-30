-- With this config and Pyright installed, run from the repository root:
-- nvim --headless -i NONE -c "luafile tests/python_module_move.lua"
local function test()
  local project = vim.fn.tempname()
  vim.fn.mkdir(project .. "/pkg", "p")
  vim.cmd.cd(vim.fn.fnameescape(project))
  vim.fn.writefile({}, "pyproject.toml")
  vim.fn.writefile({}, "pkg/__init__.py")
  vim.fn.writefile({ "def greet():", "    return 42" }, "pkg/service.py")
  vim.fn.writefile({ "from pkg.service import greet", "greet()" }, "app.py")
  vim.cmd.edit("app.py")
  local caller = vim.api.nvim_get_current_buf()
  assert(
    vim.wait(10000, function()
      return #vim.lsp.get_clients({ name = "pyright", bufnr = caller }) > 0 and vim.fn.maparg("gd", "n") ~= ""
    end),
    "Pyright did not attach to app.py"
  )

  local function expect_jump(path)
    local expected = vim.fs.joinpath(project, path)
    local function arrived()
      return vim.api.nvim_buf_get_name(0) == expected
    end
    -- Filesystem notifications and LSP replies both arrive asynchronously.
    for _ = 1, 10 do
      vim.api.nvim_set_current_buf(caller)
      vim.api.nvim_win_set_cursor(0, { 1, 10 }) -- service in pkg.service
      vim.cmd.normal("gd")
      if vim.wait(300, arrived) then
        return
      end
    end
    error("gd expected " .. path .. ", opened " .. vim.fn.expand("%:."))
  end

  expect_jump("pkg/service.py")
  vim.api.nvim_set_current_buf(caller)
  vim.fn.mkdir("pkg/service")
  assert(vim.uv.fs_rename("pkg/service.py", "pkg/service/__init__.py"))
  expect_jump("pkg/service/__init__.py")
end

vim.schedule(function()
  local ok, err = xpcall(test, debug.traceback)
  if not ok then
    io.stderr:write(err .. "\n")
    vim.cmd("cquit 1")
  end
  vim.cmd("qa!")
end)
