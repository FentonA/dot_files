return {
  {
    "nvim-treesitter/nvim-treesitter",
    init = function()
      vim.filetype.add({ extension = { hurl = "hurl" } })
    end,
    opts = { ensure_installed = { "hurl" } },
  },
}
