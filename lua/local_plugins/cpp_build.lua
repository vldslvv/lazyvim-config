local nio = require("nio")
local M = {}

local function build_progress(args, done)
  local notified = false
  return function(line)
    if notified or args[1] ~= "--build" or not line then
      return
    end
    -- Make prints "Built target" even when up to date. Ninja uses [1/2] instead of [ 50%].
    local action = line:match("^%[.-%]%s+(%w+)")
    if action == "Building" or action == "Linking" or action == "Generating" then
      notified = true
      local targets = args[3] == "--target" and table.concat(args, ", ", 4) or "default targets"
      vim.notify("Rebuilding " .. targets .. "…", vim.log.levels.INFO, {
        title = "CMake",
        timeout = 750,
        keep = function()
          return not done.is_set()
        end,
      })
    end
  end
end

-- Use the CMake Tools executor directly. Its top-level build command writes
-- every modified buffer and can switch to a different build preset.
local function cmake(root, args)
  local quickfix = require("cmake-tools.quickfix")
  if quickfix.has_active_job() then
    return false
  end
  local done = nio.control.future()
  local opts = { show = "only_on_error", position = "belowright", size = 10, encoding = "utf-8" }
  quickfix.run("cmake", nil, {}, args, root, opts, done.set, build_progress(args, done))
  return done.wait() == 0
end

local function ready(root, dir)
  for _, buf in ipairs(vim.fn.getbufinfo({ bufmodified = 1 })) do
    local ft = vim.bo[buf.bufnr].filetype
    if (ft == "cpp" or ft == "c" or ft == "cmake") and vim.fs.relpath(root, buf.name) then
      vim.notify("Save " .. buf.name .. " before building", vim.log.levels.WARN)
      return false
    end
  end

  if not vim.uv.fs_stat(dir .. "/CMakeCache.txt") then
    vim.notify("Configure CMake in " .. dir .. " first", vim.log.levels.ERROR)
    return false
  end
  return true
end

local function build(root, dir, select_targets)
  if not ready(root, dir) then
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

  if not targets:is_ok() then
    return cmake(root, { "--build", dir })
  end
  local names = select_targets(targets.data)
  if not names then
    return false
  end
  if #names == 0 then
    return cmake(root, { "--build", dir })
  end
  return cmake(root, { "--build", dir, "--target", unpack(names) })
end

-- The Quickfix executor can only handle one build at a time.
local builds = nio.control.semaphore(1)
local function build_serially(root, dir, select_targets)
  local ok
  builds.with(function()
    nio.scheduler()
    ok = build(root, dir, select_targets)
  end)
  return ok
end

---@param paths table<string, boolean> Set of absolute source paths
function M.for_sources(root, dir, paths)
  return build_serially(root, dir, function(targets)
    local unmatched, names = vim.deepcopy(paths), {}
    for _, source in ipairs(targets.sources) do
      if source.type == "executable" and paths[source.path] then
        names[source.name] = true
        unmatched[source.path] = nil
      end
    end
    -- Fall back to the default build if any file has no known target.
    return next(unmatched) and {} or vim.tbl_keys(names)
  end)
end

function M.for_executable(path)
  local program = vim.fs.normalize(vim.fn.fnamemodify(path, ":p"))
  local dir = vim.fs.root(program, "CMakeCache.txt")
  if not dir then
    return true
  end
  local cache = vim.fn.readfile(dir .. "/CMakeCache.txt")
  local root = table.concat(cache, "\n"):match("CMAKE_HOME_DIRECTORY:INTERNAL=([^\n]+)")
  if not root then
    vim.notify("Cannot find the CMake source directory for " .. program, vim.log.levels.ERROR)
    return false
  end
  return build_serially(root, dir, function(targets)
    for i, artifact in ipairs(targets.abs_paths) do
      if vim.fs.normalize(artifact) == program then
        return { targets.targets[i] }
      end
    end
    vim.notify("No CMake target found for " .. program, vim.log.levels.ERROR)
    return nil
  end)
end

return M
