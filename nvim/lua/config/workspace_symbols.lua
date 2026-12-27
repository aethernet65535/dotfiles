local M = {}

local uv = vim.uv or vim.loop

local refresh_generation = 0

local function notify(msg, level)
    vim.notify(msg, level or vim.log.levels.INFO)
end

local function base_dir()
    local name = vim.api.nvim_buf_get_name(0)
    if name ~= "" then
        local stat = uv.fs_stat(name)
        if stat and stat.type == "directory" then
            return name
        end
        local dir = vim.fs.dirname(name)
        if dir ~= "" and dir ~= "." then
            return dir
        end
    end
    return vim.fn.getcwd()
end

local function flatten_markers(markers)
    local out = {}
    local function walk(value)
        if type(value) == "string" then
            if value ~= ".git" then
                out[#out + 1] = value
            end
        elseif type(value) == "table" then
            for _, item in ipairs(value) do
                walk(item)
            end
        end
    end
    walk(markers)
    return out
end

local function marker_exists(path)
    return uv.fs_stat(path) ~= nil
end

local function candidates(base)
    local ok = pcall(function()
        require("lazy").load({ plugins = { "nvim-lspconfig" } })
    end)
    if not ok then
        return {}
    end

    local found = {}
    for _, config in ipairs(vim.lsp.get_configs({ enabled = true })) do
        local markers = flatten_markers(config.root_markers)
        if #markers > 0 then
            local root = vim.fs.root(base, markers)
            if root then
                local score = 0
                for _, marker in ipairs(markers) do
                    if marker_exists(root .. "/" .. marker) then
                        score = score + 1
                    end
                end
                if score > 0 then
                    found[#found + 1] = {
                        config = config,
                        root = root,
                        score = score,
                        depth = #vim.fs.normalize(root),
                    }
                end
            end
        end
    end
    table.sort(found, function(a, b)
        if a.depth ~= b.depth then
            return a.depth > b.depth
        end
        if a.score ~= b.score then
            return a.score > b.score
        end
        return a.config.name < b.config.name
    end)
    return found
end

local function supports_workspace_symbols(client, bufnr)
    return client:supports_method("workspace/symbol", bufnr)
end

local function attach(origin, client)
    if not vim.lsp.buf_is_attached(origin, client.id) then
        vim.lsp.buf_attach_client(origin, client.id)
    end
end

local function open_picker()
    refresh_generation = refresh_generation + 1
    local generation = refresh_generation

    Snacks.picker.lsp_workspace_symbols({ filter = { default = true } })

    local deadline = uv.now() + 30000
    local function tick()
        if generation ~= refresh_generation then
            return
        end
        local pickers = Snacks.picker.get({ source = "lsp_workspace_symbols" })
        local picker = pickers[#pickers]
        if not picker or picker.closed then
            return
        end
        if picker:count() == 0 then
            picker:refresh()
        end
        if uv.now() < deadline then
            vim.defer_fn(tick, 1000)
        end
    end
    vim.defer_fn(tick, 500)
end

local function open_with_client(origin, client)
    attach(origin, client)
    if vim.api.nvim_get_current_buf() == origin then
        open_picker()
    end
end

local function wait_for_client(origin, candidate, tries)
    for _, client in ipairs(vim.lsp.get_clients()) do
        if
            client.name == candidate.config.name
            and client.root_dir
            and vim.fs.normalize(client.root_dir) == vim.fs.normalize(candidate.root)
            and client.initialized
        then
            if supports_workspace_symbols(client, origin) then
                open_with_client(origin, client)
            else
                notify("Workspace symbols: this LSP does not support workspace/symbol", vim.log.levels.WARN)
            end
            return
        end
    end
    if tries > 400 then
        notify("Workspace symbols: timed out waiting for LSP client", vim.log.levels.WARN)
        return
    end
    vim.defer_fn(function()
        wait_for_client(origin, candidate, tries + 1)
    end, 50)
end

local function helper_buffer(root, name, filetypes)
    local filetype = filetypes and filetypes[1] or "c"
    local extension = ({
        c = "c",
        cpp = "cpp",
        python = "py",
        kotlin = "kt",
        lua = "lua",
        luau = "luau",
        go = "go",
    })[filetype] or filetype
    local path = string.format("%s/.nvim-workspace-symbols-%s.%s", root, name, extension)
    local bufnr = vim.fn.bufadd(path)
    vim.fn.bufload(bufnr)
    vim.bo[bufnr].buflisted = false
    vim.bo[bufnr].filetype = filetype
    return bufnr
end

local function find_existing_client(config, root)
    for _, client in ipairs(vim.lsp.get_clients()) do
        if
            client.name == config.name
            and client.root_dir
            and vim.fs.normalize(client.root_dir) == vim.fs.normalize(root)
            and supports_workspace_symbols(client, vim.api.nvim_get_current_buf())
        then
            return client
        end
    end
end

function M.pick()
    local origin = vim.api.nvim_get_current_buf()

    for _, client in ipairs(vim.lsp.get_clients({ bufnr = origin })) do
        if supports_workspace_symbols(client, origin) then
            open_with_client(origin, client)
            return
        end
    end

    local base = base_dir()
    local found = candidates(base)
    if #found == 0 then
        notify("Workspace symbols: no LSP project detected for " .. base, vim.log.levels.WARN)
        return
    end

    for _, candidate in ipairs(found) do
        local client = find_existing_client(candidate.config, candidate.root)
        if client then
            open_with_client(origin, client)
            return
        end
    end

    local candidate = found[1]
    helper_buffer(candidate.root, candidate.config.name, candidate.config.filetypes)
    wait_for_client(origin, candidate, 0)
end

return M
