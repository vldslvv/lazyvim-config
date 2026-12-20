-- Run from the repository root with nvim -l tests/cpp_test.lua.
vim.opt.rtp:prepend(vim.fn.getcwd())
for _, plugin in ipairs({ "neotest", "neotest-ctest", "cmake-tools.nvim", "nvim-nio", "plenary.nvim", "nvim-dap" }) do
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
  "add_executable(other test_other.cpp)",
  "add_executable(unrelated broken.cpp)",
}, root .. "/CMakeLists.txt")
vim.fn.writefile({ "#error wrong target" }, root .. "/broken.cpp")
vim.fn.writefile({ '#include "value.hpp"', "int main() { return VALUE; }" }, path)
local other = root .. "/test_other.cpp"
vim.fn.writefile({ "int main() { return 0; }" }, other)
local header = root .. "/value.hpp"
vim.fn.writefile({ "#define VALUE 0" }, header)

-- Keep real CMake, CTest discovery and Quickfix. Record launches at the Neotest boundary.
local launches = {}
local adapter = "neotest-ctest:" .. root
local id = path .. "::example"
local suite = require("neotest.types").Tree.from_list({
  { type = "dir", path = root, id = root },
  { { type = "file", path = path, id = path }, { type = "test", path = path, id = id, name = "example" } },
  { type = "file", path = other, id = other },
}, function(pos)
  return pos.id
end)
local client = {
  get_adapter = function()
    return adapter
  end,
  get_nearest = function()
    return suite:get_key(id), adapter
  end,
  get_position = function(_, key)
    return suite:get_key(vim.fs.normalize(key)), adapter
  end,
  run_tree = function(_, tree, args)
    table.insert(launches, { tree:data().id, args.strategy })
  end,
}
local dap = require("dap")
local executable = dir .. "/suite"
local function pick()
  return executable
end
dap.configurations.cpp = { { type = "codelldb", name = "Launch file", program = pick } }
for _, plugin in ipairs(dofile("lua/plugins/cpp.lua")) do
  if plugin[1] == "nvim-neotest/neotest" then
    plugin.opts(nil, { adapters = {} })
  elseif plugin[1] == "mfussenegger/nvim-dap" then
    plugin.opts()
  end
end
local run = require("neotest.consumers").run(client)
local launch = dap.configurations.cpp[1]
local notices, notify = {}, vim.notify
vim.notify = function(msg, level, opts)
  if opts and opts.title == "CMake" then
    table.insert(notices, { msg = msg, active = opts.keep(), keep = opts.keep })
    return
  end
  return notify(msg, level, opts)
end

local function debug_program(config)
  local resolved
  coroutine.wrap(function()
    resolved = dap.listeners.on_config["dap.expand_variable"](config).program
  end)()
  assert(
    vim.wait(5000, function()
      return resolved ~= nil
    end),
    "DAP program lookup timed out"
  )
  return resolved
end

local function test()
  local result = vim.system({ "cmake", "-S", root, "-B", dir }):wait()
  assert(result.code == 0, result.stderr)
  run.run({ strategy = "dap" })
  assert(vim.deep_equal(launches, { { id, "dap" } }))
  assert(vim.fn.executable(dir .. "/suite") == 1)
  assert(#notices == 1 and notices[1].msg:find("suite"), "expected one notification for the target")
  assert(notices[1].active and not notices[1].keep(), "notification lifetime did not match build")
  assert(debug_program(launch) == executable)
  assert(#notices == 1, "notified for an up-to-date executable")
  local ctest = require("local_plugins.neotest_ctest")
  local test_launch = ctest.build_spec({ tree = suite:get_key(id), strategy = "dap" }).strategy
  assert(test_launch.program() == executable, "first debug launch requested a second build")

  vim.fn.writefile({ "#error stale header" }, header)
  run.run(path)
  assert(#launches == 1, "ran a stale file after compilation failed")
  assert(#notices == 2 and not notices[2].keep(), "failed build left a notification active")
  local qf = vim.fn.getqflist({ winid = 0, items = 0 })
  assert(qf.winid > 0 and vim.inspect(qf.items):find("stale header"), "missing Quickfix error")
  vim.cmd.cclose()
  assert(debug_program(test_launch) == dap.ABORT, "replayed a stale binary after compilation failed")
  vim.cmd.cclose()

  vim.fn.writefile({ "#define VALUE 1" }, header)
  run.run(path)
  assert(#launches == 2 and launches[2][1] == path)
  assert(vim.system({ dir .. "/suite" }):wait().code == 1, "file run missed a header change")

  vim.fn.writefile({ "#define VALUE 2" }, header)
  run.run_last()
  assert(
    vim.wait(5000, function()
      return #launches == 3
    end),
    "run last timed out"
  )
  assert(vim.system({ dir .. "/suite" }):wait().code == 2, "run last missed a header change")

  vim.fn.writefile({ "#define VALUE 3" }, header)
  local before = #notices
  run.run({ root, adapter = adapter })
  assert(#notices == before + 1 and notices[#notices].msg:find("other"), "expected one directory build notification")
  assert(#launches == 4 and launches[4][1] == root)
  assert(vim.fn.executable(dir .. "/other") == 1, "suite missed a test target")
  assert(vim.system({ dir .. "/suite" }):wait().code == 3, "suite missed a header change")

  vim.fn.writefile({ "#define VALUE 4" }, header)
  before = #notices
  assert(debug_program(launch) == executable)
  assert(#notices == before + 1, "standalone DAP missed build notification")
  assert(vim.system({ dir .. "/suite" }):wait().code == 4, "standalone DAP missed a header change")
  vim.fn.writefile({ "#define VALUE 5" }, header)
  assert(debug_program(test_launch) == executable)
  assert(#notices == before + 2, "DAP replay missed build notification")
  assert(vim.system({ dir .. "/suite" }):wait().code == 5, "DAP replay missed a header change")

  vim.cmd.edit(header)
  vim.bo.filetype = "cpp"
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "#define VALUE 6" })
  assert(debug_program(launch) == dap.ABORT)
  assert(debug_program(test_launch) == dap.ABORT)
  run.run()
  run.run({ id, adapter = adapter, strategy = "dap" })
  run.run(path)
  run.run(root)
  assert(#notices == before + 2, "notified for a cancelled build")
  assert(vim.bo.modified and #launches == 4, "unsaved changes were ignored or written")
  run.run({ path, adapter = "neotest-python:" .. root })
  assert(#launches == 5, "intercepted another adapter")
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
