local ctest = require("neotest-ctest").setup({
  dap_adapter = "codelldb",
  is_test_file = function(path)
    local stem, ext = vim.fs.basename(path):match("^(.+)%.([^.]+)$")
    return (ext == "cpp" or ext == "cc" or ext == "cxx")
      and (vim.startswith(stem, "test_") or vim.endswith(stem, "_test"))
  end,
})

-- On Neovim 0.12 the anchored optional fixture in the upstream query
-- requires a fixture. Match the two argument layouts explicitly.
local catch2 = require("neotest-ctest.framework.catch2")
catch2.tests_query = [[
  (namespace_definition name: (namespace_identifier) @namespace.name) @namespace.definition
  ((expression_statement
    (call_expression
      function: (identifier) @test.kind
      (#any-of? @test.kind "TEST_CASE" "TEST_CASE_METHOD" "SCENARIO")
      arguments: [
        (argument_list . (string_literal (string_content) @test.name))
        (argument_list . (identifier) . (string_literal (string_content) @test.name))
      ])) @test.statement
   . (compound_statement) @test.body)
]]

local adapter = vim.deepcopy(ctest)
local integration = vim.fn.expand("~/ccode/parallel-translation/build/Debug/tests/test_integration")

-- CTest's .git fallback can take over Vitest's run-all shortcut.
function adapter.root(dir)
  if vim.uv.fs_stat(dir .. "/package.json") and not vim.uv.fs_stat(dir .. "/CMakeLists.txt") then
    return nil
  end
  return ctest.root(dir)
end

function adapter.build_spec(args)
  local spec = ctest.build_spec(args)
  local launch = spec and spec.strategy
  -- Only this target rewrites /home/vv in its debug symbols via -fdebug-prefix-map.
  if launch and launch.program == integration then
    launch.sourceMap = { ["/mnt/shared_linux/home_shared"] = vim.env.HOME }
  end
  if launch and launch.program then
    local tree = args.tree
    launch.program = require("local_plugins.cpp_debug").on_replay(launch.program, function()
      return require("local_plugins.cpp_test").build(tree)
    end)
  end
  return spec
end

function adapter.results(spec, result, tree)
  -- Under DAP the executable runs directly, so CTest never writes its JUnit report.
  if spec.strategy and spec.strategy.type == "codelldb" then
    return {
      [tree:data().id] = { status = result.code == 0 and "passed" or "failed", output = result.output },
    }
  end
  return ctest.results(spec, result, tree)
end

return adapter
