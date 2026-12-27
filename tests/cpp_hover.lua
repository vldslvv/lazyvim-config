-- With this config, clangd and the C++ parser installed:
-- nvim --headless -i NONE -c "luafile tests/cpp_hover.lua"
local api = vim.api

local function test()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ "-std=c++20" }, dir .. "/compile_flags.txt")
  vim.fn.writefile({
    "template<class T> struct Box { T value; };",
    "template<class T> void example(T arg) {",
    "  auto box = Box<T>{arg};",
    "  (void)box;",
    "  auto unknown = arg.foo();",
    "  int count = 1;",
    "}",
    "template<class T> void inspect(T arg) {",
    "  const auto& member = arg.value;",
    "}",
    "template void inspect(Box<int>);",
  }, dir .. "/test.cpp")
  vim.cmd.edit(vim.fn.fnameescape(dir .. "/test.cpp"))
  local buf = api.nvim_get_current_buf()
  assert(
    vim.wait(10000, function()
      return #vim.lsp.get_clients({ bufnr = buf, name = "clangd", method = "textDocument/hover" }) > 0
        and vim.fn.maparg("K", "n", false, true).desc == "Hover"
    end),
    "clangd did not attach"
  )

  local function hover(line, word, expected)
    local col = assert(vim.fn.getline(line):find(word, 1, true)) - 1
    api.nvim_win_set_cursor(0, { line, col })
    api.nvim_feedkeys("K", "xt", false)
    local win
    assert(
      vim.wait(5000, function()
        win = vim.b[buf].lsp_floating_preview
        return win and api.nvim_win_is_valid(win)
      end),
      "missing hover for " .. word
    )
    local text = table.concat(api.nvim_buf_get_lines(api.nvim_win_get_buf(win), 0, -1, false), "\n")
    assert(text:find(expected, 1, true), text)
    assert(api.nvim_win_get_config(win).border[1] == "╭")
    api.nvim_win_close(win, true)
  end

  vim.g.cpp_smart_hover = false
  hover(4, "box", "Type: `auto`")
  assert(not package.loaded["local_plugins.cpp_hover"])
  vim.g.cpp_smart_hover = true
  hover(3, "box", "Type: `Box<T>`")
  hover(4, "box", "Type: `Box<T>`")
  hover(5, "unknown", "Type: `auto`")
  hover(6, "count", "Type: `int`")
  assert(
    vim.wait(3000, function()
      for _, item in ipairs(vim.lsp.inlay_hint.get({ bufnr = buf })) do
        if item.inlay_hint.position.line == 8 then
          return true
        end
      end
    end),
    "missing inlay hint on member"
  )
  hover(9, "member", "Inlay hint: `int const &`")

  -- Move away before clangd replies, then wait past the fallback timer.
  api.nvim_win_set_cursor(0, { 4, 8 })
  api.nvim_feedkeys("Kj", "xt", false)
  assert(api.nvim_win_get_cursor(0)[1] == 5)
  assert(not vim.wait(600, function()
    return vim.b[buf].lsp_floating_preview ~= nil
  end), "stale hover after cursor movement")

  vim.g.cpp_smart_hover = false
  hover(4, "box", "Type: `auto`")
end

vim.schedule(function()
  local ok, err = xpcall(test, debug.traceback)
  if not ok then
    io.stderr:write(err .. "\n")
    vim.cmd("cquit 1")
  end
  vim.cmd("qa!")
end)
