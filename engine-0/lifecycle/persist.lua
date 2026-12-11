-- lifecycle/persist.lua (L3)
_G.MOD_REGISTRY = _G.MOD_REGISTRY or {}

local M = {}

function M.persist(key, default_table)
    assert(key ~= nil, "persist - key cannot be nil")
    default_table = default_table or {}
    assert(type(default_table) == "table", "persist - default value must be a table")

    if _G.MOD_REGISTRY[key] == nil then
        _G.MOD_REGISTRY[key] = default_table
    end

    return _G.MOD_REGISTRY[key]
end

function M.persist_reset(key)
    if key == nil then
        _G.MOD_REGISTRY = {}
    else
        _G.MOD_REGISTRY[key] = nil
    end
end

expose_globals(M)

return M
