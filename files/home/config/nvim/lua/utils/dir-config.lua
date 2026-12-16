local M = {}

M.project_cache_dir = vim.fn.stdpath "cache" .. "/utils/dir-configs"

local function path_to_percent(path)
    return (path:gsub("[/\\:]", "%%"))
end

local function path_to_slug(path)
    if vim.fs.slug then
        return vim.fs.slug(path)
    end
    return path_to_percent(path)
end

function M.get_path(cwd)
    return M.project_cache_dir .. "/" .. path_to_slug(cwd) .. ".lua"
end

local function legacy_path(cwd)
    return M.project_cache_dir .. "/" .. path_to_percent(cwd) .. ".lua"
end

function M.resolve_path(cwd)
    local new_path = M.get_path(cwd)
    if vim.fn.filereadable(new_path) == 1 then
        return new_path
    end
    local old_path = legacy_path(cwd)
    if vim.fn.filereadable(old_path) == 1 then
        return old_path
    end
    return new_path
end

function M.load(path)
    if vim.fn.filereadable(path) == 1 then
        dofile(path)
    end
end

function M.edit(path)
    vim.cmd.edit(vim.fn.fnameescape(path))
end

function M.remove(path)
    if vim.fn.filereadable(path) == 1 then
        vim.fn.delete(path)
    end
end

function M.setup()
    if vim.fn.isdirectory(M.project_cache_dir) == 0 then
        vim.fn.mkdir(M.project_cache_dir, "p")
    end

    local global_config_path = M.resolve_path "global"
    local config_path = M.resolve_path(vim.fn.getcwd())

    M.load(global_config_path)
    M.load(config_path)

    vim.api.nvim_create_user_command("EditConfig", function()
        M.edit(config_path)
    end, { desc = "Edit Config" })

    vim.api.nvim_create_user_command("RemoveConfig", function()
        M.remove(config_path)
    end, { desc = "Remove Config" })

    vim.api.nvim_create_user_command("EditGlobalConfig", function()
        M.edit(global_config_path)
    end, { desc = "Edit Global Config" })
end

return M
