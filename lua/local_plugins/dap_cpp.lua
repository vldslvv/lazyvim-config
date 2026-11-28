local M = {}

function M.setup()
  local dap = require("dap")
  for _, ft in ipairs({ "c", "cpp" }) do
    for _, config in ipairs(dap.configurations[ft] or {}) do
      if config.type == "codelldb" and config.name == "Launch file" then
        local prompt_for_path = config.program
        config.program = function()
          local bin = vim.fs.joinpath(vim.fn.getcwd(), "build-debug", "bin")
          if vim.fn.isdirectory(bin) == 0 then
            return prompt_for_path()
          end

          return require("dap.utils").pick_file({
            path = bin,
            filter = function(path)
              local name = vim.fs.basename(path)
              return not (name:match("%.so$") or name:match("%.so%.") or name:match("%.dylib$"))
            end,
          })
        end
      end
    end
  end
end

return M
