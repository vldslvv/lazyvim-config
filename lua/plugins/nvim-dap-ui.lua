return {
  {
    "rcarriga/nvim-dap-ui",
    opts = {
      layouts = {
        {
          elements = {
            { id = "scopes", size = 0.25 },
            { id = "breakpoints", size = 0.25 },
            { id = "stacks", size = 0.25 },
            { id = "watches", size = 0.25 },
          },
          position = "right",
          size = vim.g.dapui_sidebar_width or 40,
        },
        {
          elements = {
            { id = "repl", size = 0.5 },
            { id = "console", size = 0.5 },
          },
          position = "bottom",
          size = vim.g.dapui_bottom_height or 10,
        },
      },
    },
    keys = {
      {
        "<leader>du",
        function()
          require("dapui").toggle({ reset = true })
        end,
        desc = "Dap UI",
      },
      {
        "<leader>dU",
        function()
          require("dapui").open({ reset = true })
        end,
        desc = "Dap UI (Reset Layout)",
      },
    },
    config = function(_, opts)
      local dap = require("dap")
      local dapui = require("dapui")
      dapui.setup(opts)
      -- Terminal windows follow new output when their cursor is on the last line.
      vim.api.nvim_create_autocmd({ "TermOpen", "BufWinEnter" }, {
        group = vim.api.nvim_create_augroup("DapConsoleFollow", { clear = true }),
        callback = function(event)
          local buf = event.buf
          if vim.bo[buf].filetype == "dapui_console" and vim.bo[buf].buftype == "terminal" then
            vim.schedule(function()
              for _, win in ipairs(vim.fn.win_findbuf(buf)) do
                vim.api.nvim_win_set_cursor(win, { vim.api.nvim_buf_line_count(buf), 0 })
              end
            end)
          end
        end,
      })
      dap.listeners.after.event_initialized["dapui_config"] = function()
        dapui.open({ reset = true })
      end
      -- Keep output visible after exit; close the UI manually with <leader>du.
      dap.listeners.before.event_terminated["dapui_config"] = nil
      dap.listeners.before.event_exited["dapui_config"] = nil
    end,
  },
}
