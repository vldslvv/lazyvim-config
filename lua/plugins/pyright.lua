return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        pyright = {
          -- Pyright relies on client file events to resolve imports after a module moves.
          capabilities = { workspace = { didChangeWatchedFiles = { dynamicRegistration = true } } },
        },
      },
    },
  },
}
