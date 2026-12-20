local nio = require("nio")
local M = {}

function M.build(tree)
  -- Use the same build directory as CTest discovery.
  local root = require("neotest-ctest").root(tree:data().path) or vim.uv.cwd()
  local CTest = require("neotest-ctest.ctest")
  local ok, ctest = pcall(CTest.new, CTest, root)
  if not ok then
    nio.scheduler()
    vim.notify("Check the CTest configuration first. " .. ctest, vim.log.levels.ERROR)
    return false
  end

  -- Build all selected files together before Neotest starts parallel runs.
  local paths = {}
  for _, pos in tree:iter() do
    if pos.type ~= "dir" then
      paths[pos.path] = true
    end
  end
  return require("local_plugins.cpp_build").for_sources(root, ctest._test_dir, paths)
end

-- Wrap only the run consumer's client. This also covers run_last, summary and
-- watch, and lets us cancel before Neotest marks any tests as running.
function M.run(client)
  local run_tree = client.run_tree
  function client:run_tree(tree, args)
    local pos = tree:data()
    local adapter = args.adapter or self:get_adapter(pos.id)
    if adapter and vim.startswith(adapter, "neotest-ctest:") then
      if not args[1] and not args.suite and pos.type ~= "test" then
        vim.notify("Place the cursor in a C++ test", vim.log.levels.WARN)
        return
      end
      if not M.build(tree) then
        return
      end
    end
    return run_tree(self, tree, args)
  end
  return require("neotest.consumers.run")(client)
end

-- Mixed-language projects can have several adapters claiming the same directory.
M.run_all = nio.create(function()
  local cwd = vim.uv.cwd()
  local root = require("neotest-ctest").root(cwd) or cwd
  require("neotest").run.run({ cwd, adapter = "neotest-ctest:" .. root })
end, 0)

return M
