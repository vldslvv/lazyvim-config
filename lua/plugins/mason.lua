return {
  {
    "mason-org/mason.nvim",
    opts = {
      ensure_installed = {
        "clang-format",
        "debugpy",
        "hlint",
        "ruff",
      },
    },
  },
}
