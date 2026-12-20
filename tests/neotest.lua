-- Run from the repository root with nvim -l tests/neotest.lua.
local spec = dofile("lua/plugins/neotest.lua")[1]
local client = { listeners = {} }
spec.opts.consumers.test_output(client)
local format = vim.diagnostic.config(nil, vim.api.nvim_create_namespace("neotest")).virtual_text.format

local function check(message, expected)
  local diagnostic = { message = message }
  assert(format(diagnostic) == expected, message)
  assert(diagnostic.message == message)
end

check("AssertionError: assert 1 == 2\nextra details", "AssertionError: assert 1 == 2")
check("Traceback (most recent call last):\n  file.py\nValueError: invalid input\n", "ValueError: invalid input")
check("thread 'tests::unhappy' (123) panicked at src/lib.rs:15:9:\nmissing user", "missing user")
check("test/Spec.hs:10:\nexpected: 5\nbut got: 4", "expected: 5, but got: 4")
check("test/Spec.hs:12:\nmissing user", "missing user")
check("due to a fatal error condition:\n  SIGSEGV", "💥 SIGSEGV")
check("  CHECK( valid )\nwith expansion:\n  false", "false")
check("  CHECK_THROWS_AS( f(), Error )\ndue to unexpected exception with message:\n  bad input", "Threw bad input")
check("  CHECK_THROWS( f() )\nbecause no exception was thrown where one was expected:", "No exception thrown")

local results = {
  native = { short = "adapter output", errors = { { message = "error" } } },
  fallback = { errors = { { message = "first" }, { message = "second" } } },
  passed = { output = "run.log" },
}
client.listeners.results("example", results)
assert(results.native.short == "adapter output")
assert(results.fallback.short == "first\n\nsecond")
assert(results.passed.short == nil and results.passed.output == "run.log")
print("Shared Neotest output passed")
