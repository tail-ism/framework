-- toolkit/dispatcher.lua (L2)
-- High-performance, priority-sorted callback dispatcher using parallel arrays.
-- Reused by L3 (lifecycle) for overlays, frame hooks, memory/exec hooks, etc.

local tab_new   = require("table.new")
local tab_clear = require("table.clear")

local M = {}

local DEFAULT_TABLE_SIZE = 512
local THIS_FILE = debug.getinfo(1, "S").source

-- Stack-safe error context (handles nested dispatches cleanly)
local origin_stack = {}
local origin_depth = 0

local function error_handler(err)
    local traceback = debug.traceback("", 2)
    local origin = origin_stack[origin_depth] or "unknown"

    print(string.format(
        "--------------------------------------------------\n" ..
        "❌ DISPATCH CALLBACK CRASHED!\n" ..
        "Origin: %s\n" ..
        "Reason: %s\n" ..
        "%s\n" ..
        "--------------------------------------------------\n",
        origin, tostring(err), traceback
    ))
end

-- Walk stack to find the first caller outside dispatcher.lua
local function get_caller_info()
    for level = 2, 10 do
        local info = debug.getinfo(level, "Sl")
        if not info then break end
        if info.source ~= THIS_FILE then
            local loc = string.format("%s:line %d", info.short_src or "unknown", info.currentline or 0)
            return loc, info.source
        end
    end
    return "unknown:line 0", nil
end

function M.create_dispatcher(system_name, table_size)
    table_size = table_size or DEFAULT_TABLE_SIZE

    local fns        = tab_new(table_size, 0)
    local origins    = tab_new(table_size, 0)
    local sources    = tab_new(table_size, 0) -- Raw source path for L5 hot-reload cleanup
    local priorities = tab_new(table_size, 0)
    local count      = 0
    local dirty      = false

    -- Insertion sort: O(n) on already-sorted hooks, zero allocations, preserves registration order
    local function sort_entries()
        if not dirty then return end

        for i = 2, count do
            local fn   = fns[i]
            local orig = origins[i]
            local src  = sources[i]
            local prio = priorities[i]
            local j    = i - 1

            while j >= 1 and priorities[j] < prio do
                fns[j + 1]        = fns[j]
                origins[j + 1]    = origins[j]
                sources[j + 1]    = sources[j]
                priorities[j + 1] = priorities[j]
                j = j - 1
            end

            fns[j + 1]        = fn
            origins[j + 1]    = orig
            sources[j + 1]    = src
            priorities[j + 1] = prio
        end

        dirty = false
    end

    -- [API] Register a callback (higher priority runs first; default = 0)
    local function add(fn, priority)
        assert(type(fn) == "function", "dispatcher.add expects a function")
        priority = priority or 0
        count += 1 -- LuaJIT compound assignment (L0)

        local loc, src = get_caller_info()
        fns[count]        = fn
        origins[count]    = loc
        sources[count]    = src
        priorities[count] = priority

        if count > 1 and priority > priorities[count - 1] then
            dirty = true
        end

        return fn -- Return fn so callers can easily store handle for remove()
    end

    -- [API] Tombstone a specific callback (safe to call mid-dispatch)
    local function remove(target_fn)
        for i = 1, count do
            if fns[i] == target_fn then
                fns[i]     = false
                origins[i] = false
                sources[i] = false
            end
        end
    end

    -- [API] Tombstone all callbacks registered by a specific file (used by L3 hot-reloader)
    local function remove_by_source(source_path)
        for i = 1, count do
            if sources[i] == source_path then
                fns[i]     = false
                origins[i] = false
                sources[i] = false
            end
        end
    end

    -- [API] Full wipe
    local function clear()
        tab_clear(fns)
        tab_clear(origins)
        tab_clear(sources)
        tab_clear(priorities)
        count = 0
        dirty = false
    end

    -- [API] Compact tombstoned slots when idle (call outside hot frame loops)
    local function vacuum()
        local write_idx = 0

        for read_idx = 1, count do
            local fn = fns[read_idx]
            if fn then
                write_idx += 1
                fns[write_idx]        = fn
                origins[write_idx]    = origins[read_idx]
                sources[write_idx]    = sources[read_idx]
                priorities[write_idx] = priorities[read_idx]
            end
        end

        for i = write_idx + 1, count do
            fns[i]        = nil
            origins[i]    = nil
            sources[i]    = nil
            priorities[i] = nil
        end

        count = write_idx
    end

    -- [API] Execute all active callbacks (supports optional args for hooks)
    local function run(...)
        if count == 0 then return end
        if dirty then sort_entries() end

        local active_count = count -- Snapshot length against mid-dispatch additions
        local depth = origin_depth + 1
        origin_depth = depth

        for i = 1, active_count do
            local fn = fns[i]
            if fn then
                origin_stack[depth] = origins[i]
                local ok = xpcall(fn, error_handler, ...)

                -- Auto-tombstone broken callbacks so they don't spam errors every frame
                if not ok then
                    fns[i]     = false
                    origins[i] = false
                    sources[i] = false
                end
            end
        end

        origin_stack[depth] = nil
        origin_depth = depth - 1
    end

    return {
        name             = system_name,
        add              = add,
        remove           = remove,
        remove_by_source = remove_by_source,
        clear            = clear,
        vacuum           = vacuum,
        run              = run,
    }
end

expose_globals(M)

return M
