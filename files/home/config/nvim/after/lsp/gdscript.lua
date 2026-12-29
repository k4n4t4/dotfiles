local godot = require "utils.godot"

return {
    filetypes = { "gdscript" },
    root_dir = function(buf, on_dir)
        local root = godot.root(vim.api.nvim_buf_get_name(buf))
        local server = godot.start(root)
        if server then
            godot.wait(server, "lsp", function()
                if vim.api.nvim_buf_is_valid(buf) and godot.root(vim.api.nvim_buf_get_name(buf)) == root then
                    on_dir(root)
                end
            end)
        end
    end,
    cmd = godot.connect,
    handlers = {
        ["gdscript_client/changeWorkspace"] = function(_, params, ctx)
            local client = vim.lsp.get_client_by_id(ctx.client_id)
            if client and params and godot.root(params.path) ~= client.config.root_dir then
                vim.notify("Godot LSP is serving another project", vim.log.levels.ERROR)
                client:stop(true)
            end
        end,
    },
}
