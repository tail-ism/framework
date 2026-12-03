-- lifecycle/persist.lua (L3)
-- Survives L5 script hot-reloads.
-- Note: L2/L3 reload teardown must NOT wipe _G.MOD_REGISTRY.

_G.MOD_REGISTRY = _G.MOD_REGISTRY or {}

local M = {}

-- Returns a persistent table reference keyed by `key`.
-- On first load, initializes with `default_table` (defaults to {}).
-- On subsequent L5 hot-reloads, returns the existing live table untouched.
function M.persist(key, default_table)
    assert(key ~= nil, "persist - key cannot be nil")
    default_table = default_table or {}
    assert(type(default_table) == "table", "persist - default value must be a table (e.g. persist('my_mod', { count = 0 }))")

    if _G.MOD_REGISTRY[key] == nil then
        _G.MOD_REGISTRY[key] = default_table
    end

    -- Return the actual table reference so #, pairs(), ipairs(), and JIT field access work natively
    return _G.MOD_REGISTRY[key]
end

-- Optional helper to manually clear a mod's persistent state
function M.persist_reset(key)
    if key == nil then
        _G.MOD_REGISTRY = {}
    else
        _G.MOD_REGISTRY[key] = nil
    end
end

expose_globals(M)

return M
