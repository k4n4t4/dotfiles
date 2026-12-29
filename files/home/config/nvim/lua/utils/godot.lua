local M = {}
local host = "127.0.0.1"
local servers = {}
local exiting = false
local cleanup_registered = false

function M.root(path)
    if not path or path == "" then
        return nil
    end
    local root = vim.fs.root(path, "project.godot")
    return root and (vim.uv.fs_realpath(root) or root)
end

local function ports()
    local sockets, result = {}, {}
    for _ = 1, 3 do
        local socket = vim.uv.new_tcp()
        if not socket then
            break
        end
        sockets[#sockets + 1] = socket
        if not socket:bind(host, 0) then
            break
        end
        result[#result + 1] = socket:getsockname().port
    end
    for _, socket in ipairs(sockets) do
        socket:close()
    end
    return #result == 3 and result or nil
end

function M.start(root)
    if exiting or not root or vim.fn.executable "godot" ~= 1 then
        return nil
    end
    if servers[root] then
        return servers[root]
    end

    local available = ports()
    if not available then
        vim.notify("Could not allocate Godot server ports", vim.log.levels.ERROR)
        return nil
    end
    local server = {
        host = host,
        lsp = available[1],
        dap = available[2],
        running = true,
    }
    local last_error = ""
    server.job = vim.fn.jobstart({
        vim.fn.exepath "godot",
        "--headless",
        "--editor",
        "--path",
        root,
        "--lsp-port",
        tostring(server.lsp),
        "--dap-port",
        tostring(server.dap),
        "--debug-server",
        ("tcp://%s:%d"):format(host, available[3]),
    }, {
        cwd = root,
        on_stderr = function(_, lines)
            for _, line in ipairs(lines) do
                if line ~= "" then
                    last_error = line
                end
            end
        end,
        on_exit = function(_, code)
            server.running = false
            if servers[root] == server then
                servers[root] = nil
            end
            if not exiting and code ~= 0 then
                vim.notify(("Godot editor exited (%d): %s"):format(code, last_error), vim.log.levels.WARN)
            end
        end,
    })
    if server.job <= 0 then
        vim.notify("Could not start Godot editor", vim.log.levels.ERROR)
        return nil
    end
    servers[root] = server
    if not cleanup_registered then
        vim.api.nvim_create_autocmd("VimLeavePre", {
            once = true,
            callback = M.stop,
        })
        cleanup_registered = true
    end
    return server
end

function M.wait(server, protocol, callback)
    -- The language server starts after the editor has loaded the project.
    local deadline = vim.uv.hrtime() + 120 * 1e9
    local function failed(reason)
        if exiting then
            return
        end
        server.reported = server.reported or {}
        if not server.reported[protocol] then
            server.reported[protocol] = true
            vim.notify("Godot " .. protocol:upper() .. ": " .. reason, vim.log.levels.WARN)
        end
    end
    local function try_connect()
        if exiting then
            return
        end
        if not server.running then
            failed("editor stopped before connection")
            return
        end
        if vim.uv.hrtime() >= deadline then
            failed("server is not ready; editor may still be importing the project")
            return
        end
        local socket = vim.uv.new_tcp()
        if not socket then
            failed("could not open a TCP socket")
            return
        end
        local function connected(err)
            socket:close()
            vim.schedule(function()
                if exiting then
                    return
                end
                if not server.running then
                    failed("editor stopped before connection")
                elseif err then
                    vim.defer_fn(try_connect, 200)
                else
                    if server.reported then
                        server.reported[protocol] = nil
                    end
                    callback(server)
                end
            end)
        end
        local request, err = socket:connect(server.host, server[protocol], connected)
        if not request then
            connected(err)
        end
    end
    try_connect()
end

function M.connect(dispatchers, config)
    local server = servers[config.root_dir]
    if not server or not server.running then
        error("Godot editor stopped before LSP connection")
    end
    return vim.lsp.rpc.connect(server.host, server.lsp)(dispatchers)
end

function M.stop()
    exiting = true
    local dap = package.loaded.dap
    local session = dap and dap.session()
    if session and session.config.type == "godot" and servers[session.config.project] then
        dap.terminate()
        vim.wait(1500, function()
            return not dap.session()
        end)
    end
    for _, server in pairs(servers) do
        vim.fn.jobstop(server.job)
    end
end

return M
