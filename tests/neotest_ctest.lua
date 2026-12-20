-- Run from the repository root with nvim -l tests/neotest_ctest.lua.
vim.opt.rtp:prepend(vim.fn.getcwd())
for _, plugin in ipairs({ "neotest", "neotest-ctest", "nvim-nio", "plenary.nvim" }) do
  vim.opt.rtp:append(vim.fn.stdpath("data") .. "/lazy/" .. plugin)
end

local adapter = require("local_plugins.neotest_ctest")
local nearest = require("neotest.lib").positions.nearest
local root = vim.fn.tempname()
local path = root .. "/test_example.cpp"
vim.fn.mkdir(root .. "/build/Debug", "p")
vim.fn.mkdir(root .. "/web/.git", "p")
vim.fn.writefile({ "{}" }, root .. "/web/package.json")
vim.fn.writefile({
  "#include <catch2/catch_test_macros.hpp>",
  'TEST_CASE_METHOD(Fixture, "first", "[tag]") {}',
  'TEST_CASE("second case", "[tag]") {',
  "  REQUIRE(true);",
  "}",
}, path)
-- Only CTest discovery runs. Use a known executable as a stand-in for the build.
vim.fn.writefile({
  ('add_test("first" "%s" "first")'):format(vim.v.progpath),
  ('add_test("second case" "%s" "second case")'):format(vim.v.progpath),
}, root .. "/build/Debug/CTestTestfile.cmake")

local done, failure
require("nio").run(function()
  assert(not adapter.root(root .. "/web"), "CTest claimed a JavaScript package")
  vim.fn.writefile({}, root .. "/web/CMakeLists.txt")
  assert(adapter.root(root .. "/web") == root .. "/web", "CTest missed a mixed project")
  assert(adapter.is_test_file(path) and adapter.is_test_file("example_test.cc"))
  assert(not adapter.is_test_file("test_example.py"))
  local tree = assert(adapter.discover_positions(path))
  assert(nearest(tree, 1):data().name == "first")
  local test = nearest(tree, 3)
  assert(test:data().name == "second case")
  local spec = adapter.build_spec({ tree = test, strategy = "dap" })
  assert(spec.strategy.type == "codelldb" and spec.strategy.program() == vim.v.progpath)
  assert(vim.deep_equal(spec.strategy.args, { "second case" }))
  for code, status in pairs({ [0] = "passed", [1] = "failed" }) do
    local results = adapter.results(spec, { code = code }, test)
    assert(results[test:data().id].status == status)
  end
end, function(ok, err)
  done, failure = true, not ok and err
end)
vim.wait(5000, function()
  return done
end)
vim.fn.delete(root, "rf")
assert(done, "CTest discovery timed out")
assert(not failure, failure)
print("CTest debug nearest passed")
