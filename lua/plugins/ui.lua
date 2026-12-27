return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        ["*"] = {
          keys = {
            {
              "K",
              function()
                local opts = { border = "rounded" }
                if vim.bo.filetype == "cpp" and vim.g.cpp_smart_hover then
                  return require("local_plugins.cpp_hover").hover(opts)
                end
                vim.lsp.buf.hover(opts)
              end,
              desc = "Hover",
            },
          },
        },
      },
    },
  },
  {
    "folke/noice.nvim",
    -- Keep the command-line popup while native hover handles documentation.
    opts = { lsp = { hover = { enabled = false } } },
  },
  { "stevearc/dressing.nvim", enabled = false },
  {
    "nvim-telescope/telescope.nvim",
    dependencies = { "nvim-telescope/telescope-ui-select.nvim" },
    init = function()
      local previous_select = vim.ui.select
      vim.ui.select = function(...)
        -- Remove this wrapper first. If Telescope already loaded, its picker is the previous selector.
        vim.ui.select = previous_select
        require("lazy").load({ plugins = { "telescope.nvim" } })
        return vim.ui.select(...)
      end
    end,
    config = function(_, opts)
      require("telescope").setup(opts)
      require("telescope").load_extension("ui-select")
    end,
  },
  -- LazyVim already enables Snacks input for rename and other text prompts.
}
