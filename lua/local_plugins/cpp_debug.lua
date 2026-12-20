local M = {}

local function pick_executable(prompt)
  local bin = vim.fs.joinpath(vim.fn.getcwd(), "build-debug", "bin")
  if vim.fn.isdirectory(bin) == 0 then
    return prompt()
  end
  return require("dap.utils").pick_file({
    path = bin,
    filter = function(path)
      local name = vim.fs.basename(path)
      return not (name:match("%.so$") or name:match("%.so%.") or name:match("%.dylib$"))
    end,
  })
end

-- DAP accepts a coroutine for an asynchronously resolved program.
local function resolve(program, build)
  if type(program) ~= "string" or program == "" then
    return program
  end
  return coroutine.create(function(co)
    require("nio").run(build, function(ok, built)
      if not ok then
        vim.notify(tostring(built), vim.log.levels.ERROR)
      end
      coroutine.resume(co, ok and built and program or require("dap").ABORT)
    end)
  end)
end

-- Neotest already built the initial launch. DAP replays bypass Neotest.
function M.on_replay(program, rebuild)
  local first = true
  return function()
    if first then
      first = false
      return program
    end
    return resolve(program, rebuild)
  end
end

function M.setup()
  local dap = require("dap")
  for _, ft in ipairs({ "c", "cpp" }) do
    for _, config in ipairs(dap.configurations[ft] or {}) do
      if config.type == "codelldb" and config.name == "Launch file" then
        local prompt = config.program
        config.program = function()
          local program = pick_executable(prompt)
          return resolve(program, function()
            return require("local_plugins.cpp_build").for_executable(program)
          end)
        end
      end
    end
  end
end

return M
