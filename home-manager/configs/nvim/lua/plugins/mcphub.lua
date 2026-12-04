return {
  {
    "ravitemer/mcphub.nvim",
    dependencies = {
      "nvim-lua/plenary.nvim",
    },
    -- build = "bundled_build.lua", -- Bundles `mcp-hub` binary along with the neovim plugin
    opts = {
      extensions = {
        avante = { enabled = false },
        copilotchat = { enabled = false },
      },
    },
  },
}
