return {
    {
        "mason-org/mason.nvim",
        opts = function(_, opts)
            vim.list_extend(opts.ensure_installed, {
                "clangd",
                "kotlin-language-server",
                "pyright",
            })
        end,
    },

    {
        "neovim/nvim-lspconfig",
        opts = {
            servers = {
                clangd = {
                    cmd = { "clangd",
                        "--background-index",
                        "--clang-tidy",
                        "--header-insertion=never",
                    },
                },
                ["kotlin_language_server"] = {},
                pyright = {},
            },
        },
    },

    {
        "neovim/nvim-lspconfig",
        opts = function(_, opts)
            local keys = opts.servers["*"] and opts.servers["*"].keys
            if keys then
                for i = #keys, 1, -1 do
                    if keys[i][1] == "<leader>sS" then
                        table.remove(keys, i)
                    end
                end
            end
            return opts
        end,
    },
}
