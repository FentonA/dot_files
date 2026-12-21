return {
  {
    "greggh/claude-code.nvim",
    dependencies = {
      "nvim-lua/plenary.nvim",
    },
    config = function()
      require("claude-code").setup({
        command = "claude --chrome",
        keymaps = {
          toggle = {
            normal = "<leader>ac",
            terminal = "<leader>ac",
          },
        },
      })
    end,
  },
}
