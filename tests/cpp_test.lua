-- Run from the repository root with nvim -l tests/cpp_test.lua.
vim.opt.rtp:prepend(vim.fn.getcwd())
for _, plugin in ipairs({ "neotest", "neotest-ctest", "cmake-tools.nvim", "nvim-nio", "plenary.nvim" }) do
  vim.opt.rtp:append(vim.fn.stdpath("data") .. "/lazy/" .. plugin)
end

local root = vim.fn.tempname()
local dir = root .. "/build/Debug"
local path = root .. "/test_example.cpp"
vim.fn.mkdir(root)
vim.fn.writefile({
  "cmake_minimum_required(VERSION 3.20)",
  "project(example LANGUAGES CXX)",
  "enable_testing()",
  "add_executable(suite test_example.cpp)",
  "add_test(NAME example COMMAND suite)",
  "add_executable(unrelated broken.cpp)",
}, root .. "/CMakeLists.txt")
vim.fn.writefile({ "#error wrong target" }, root .. "/broken.cpp")
vim.fn.writefile({ '#include "value.hpp"', "int main() { return VALUE; }" }, path)
local header = root .. "/value.hpp"
vim.fn.writefile({ "#define VALUE 0" }, header)

-- Keep real CMake, CTest discovery and Quickfix. Record launches at the Neotest boundary.
local launches = {}
local position = { type = "test", path = path, id = path .. "::example" }
local tree = {
  data = function()
    return position
  end,
}
require("neotest").run = {
  get_tree_from_args = function()
    return tree
  end,
  run = function(args)
    table.insert(launches, args)
  end,
}
local nearest = require("local_plugins.cpp_test")
local function test()
  local result = vim.system({ "cmake", "-S", root, "-B", dir }):wait()
  assert(result.code == 0, result.stderr)
  nearest("dap")
  assert(vim.deep_equal(launches, { { position.id, strategy = "dap" } }))
  assert(vim.fn.executable(dir .. "/suite") == 1)

  vim.fn.writefile({ "#error stale header" }, header)
  nearest("dap")
  assert(#launches == 1, "debugged an old executable after compilation failed")
  local qf = vim.fn.getqflist({ winid = 0, items = 0 })
  assert(qf.winid > 0 and vim.inspect(qf.items):find("stale header"), "missing Quickfix error")
  vim.cmd.cclose()

  vim.fn.writefile({ "#define VALUE 1" }, header)
  nearest()
  assert(#launches == 2 and launches[2][1] == position.id and not launches[2].strategy)
  assert(vim.system({ dir .. "/suite" }):wait().code == 1, "header change was not rebuilt")

  vim.cmd.edit(header)
  vim.bo.filetype = "cpp"
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "#define VALUE 2" })
  nearest()
  assert(vim.bo.modified and #launches == 2, "unsaved changes were ignored or written")
end

local done, failure
require("nio").run(test, function(ok, err)
  done, failure = true, not ok and err
end)
vim.wait(30000, function()
  return done
end)
vim.fn.delete(root, "rf")
assert(done, "CMake build timed out")
assert(not failure, failure)
print("C++ build before test passed")
