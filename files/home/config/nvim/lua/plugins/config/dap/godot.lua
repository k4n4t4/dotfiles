local dap = require "dap"
local godot = require "utils.godot"

dap.adapters.godot = function(callback, config)
    local server = godot.start(config.project)
    if server then
        godot.wait(server, "dap", function()
            callback { type = "server", host = server.host, port = server.dap }
        end)
    end
end

dap.configurations.gdscript = {
    {
        name = "Godot",
        type = "godot",
        request = "launch",
        project = function()
            local root = godot.root(vim.api.nvim_buf_get_name(0)) or godot.root(vim.fn.getcwd())
            if not root or vim.fn.executable "godot" ~= 1 then
                vim.notify("Open a Godot project with godot on PATH", vim.log.levels.WARN)
                return dap.ABORT
            end
            return root
        end,
        scene = "main",
        noDebug = false,
    },
}
