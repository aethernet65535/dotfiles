vim.g.mapleader = " "
-- save file
vim.keymap.set({ "i", "x", "n", "s" }, "<C-s>", "<cmd>w<cr><esc>", { desc = "Save File" })
-- ZZ in V-Line Mode
vim.keymap.set("v", "ZZ", "<Esc>:wq<CR>", { desc = "Save and quit from Visual mode" })
-- Workspace symbols, also from buffers that have no LSP client attached yet
vim.keymap.set("n", "<leader>sS", function()
    require("config.workspace_symbols").pick()
end, { desc = "LSP Workspace Symbols" })
