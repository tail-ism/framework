local M = {}

local function expose_globals(mod)
    for k, v in pairs(mod) do
        assert(_G[k] == nil, "Global collision detected: " .. tostring(k))
        _G[k] = v
    end
end

M.expose_globals = expose_globals

expose_globals(M)

return M
