return {
  {
    "nvim-neotest/neotest",
    dependencies = { "orjangj/neotest-ctest" },
    opts = function(_, opts)
      table.insert(opts.adapters, require("local_plugins.neotest_ctest"))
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
