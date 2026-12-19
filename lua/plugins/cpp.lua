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

return {
  {
    "mfussenegger/nvim-dap",
    opts = function()
      local dap = require("dap")
      for _, ft in ipairs({ "c", "cpp" }) do
        for _, config in ipairs(dap.configurations[ft] or {}) do
          if config.type == "codelldb" and config.name == "Launch file" then
            local prompt = config.program
            config.program = function()
              return pick_executable(prompt)
            end
          end
        end
      end
    end,
  },
  {
    "nvim-neotest/neotest",
    dependencies = { "orjangj/neotest-ctest" },
    -- stylua: ignore
    keys = {
      { "<leader>tr", function() require("local_plugins.cpp_test")() end, ft = "cpp", desc = "Build and Run Nearest" },
      { "<leader>td", function() require("local_plugins.cpp_test")("dap") end, ft = "cpp", desc = "Build and Debug Nearest" },
    },
    opts = { adapters = { ["local_plugins.neotest_ctest"] = {} } },
  },
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        clangd = {
          -- Read clangd/config.yaml from this Neovim config only for this server.
          cmd_env = { XDG_CONFIG_HOME = vim.fn.stdpath("config") },
          -- Request plain text completions without snippet placeholders.
          capabilities = { textDocument = { completion = { completionItem = { snippetSupport = false } } } },
        },
      },
    },
  },
  {
    "saghen/blink.cmp",
    opts = {
      -- Blink also offers local snippets independently of clangd.
      sources = { per_filetype = { cpp = { "lsp", "path", "buffer" } } },
    },
  },
}
