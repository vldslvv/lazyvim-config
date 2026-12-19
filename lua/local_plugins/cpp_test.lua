local nio = require("nio")
local quickfix = require("cmake-tools.quickfix")
local CTest = require("neotest-ctest.ctest")

-- Use the CMake Tools executor directly. Its top-level build command writes
-- every modified buffer and can switch to a different build preset.
local function cmake(root, args)
  if quickfix.has_active_job() then
    return false
  end
  local done = nio.control.future()
  local opts = { show = "only_on_error", position = "belowright", size = 10, encoding = "utf-8" }
  quickfix.run("cmake", nil, {}, args, root, opts, done.set, function() end)
  return done.wait() == 0
end

local function build(path)
  local root = require("neotest-ctest").root(path) or vim.uv.cwd()
  nio.scheduler()
  for _, buf in ipairs(vim.fn.getbufinfo({ bufmodified = 1 })) do
    local ft = vim.bo[buf.bufnr].filetype
    if (ft == "cpp" or ft == "c" or ft == "cmake") and vim.fs.relpath(root, buf.name) then
      vim.notify("Save " .. buf.name .. " before running tests", vim.log.levels.WARN)
      return false
    end
  end

  -- Build in the exact directory the adapter will use for test discovery.
  local ok, ctest = pcall(CTest.new, CTest, root)
  nio.scheduler()
  if not ok then
    vim.notify("Check the CTest configuration first. " .. ctest, vim.log.levels.ERROR)
    return false
  end
  local dir = ctest._test_dir
  if not vim.uv.fs_stat(dir .. "/CMakeCache.txt") then
    vim.notify("Configure CMake in " .. dir .. " first", vim.log.levels.ERROR)
    return false
  end
  local config = require("cmake-tools.config"):new({ cmake_build_directory = dir })
  config.cwd = root
  -- Bootstrap the File API in existing builds, reusing the cached Conan toolchain.
  local targets = config:launch_targets_with_sources()
  if not targets:is_ok() then
    local query = config:generate_query_files()
    assert(query:is_ok(), query.message)
    if not cmake(root, { "-S", root, "-B", dir }) then
      return false
    end
    targets = config:launch_targets_with_sources()
  end

  local names = {}
  for _, source in ipairs(targets:is_ok() and targets.data.sources or {}) do
    if source.type == "executable" and source.path == path then
      table.insert(names, source.name)
    end
  end
  if #names > 0 then
    return cmake(root, { "--build", dir, "--target", unpack(names) })
  end
  return cmake(root, { "--build", dir })
end

return nio.create(function(strategy)
  local run = require("neotest").run
  local tree = run.get_tree_from_args()
  nio.scheduler()
  local test = tree and tree:data()
  if not test or test.type ~= "test" then
    vim.notify("Place the cursor in a C++ test", vim.log.levels.WARN)
    return
  end
  -- Keep the original selection even if the cursor moves during compilation.
  if build(test.path) then
    run.run({ test.id, strategy = strategy })
  end
end, 1)
