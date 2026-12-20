return {
  {
    "mfussenegger/nvim-dap",
    opts = function()
      require("local_plugins.cpp_debug").setup()
    end,
  },
  {
    "nvim-neotest/neotest",
    dependencies = { "orjangj/neotest-ctest" },
    -- stylua: ignore
    keys = {
      { "<leader>tT", function() require("local_plugins.cpp_test").run_all() end, ft = "cpp", desc = "Build and Run C++ Tests" },
    },
    opts = function(_, opts)
      require("neotest.consumers").run = require("local_plugins.cpp_test").run
      opts.adapters["local_plugins.neotest_ctest"] = {}
    end,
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
