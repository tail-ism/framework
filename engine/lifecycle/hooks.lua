-- lifecycle/hooks.lua (L3)
-- Address-keyed 3-phase execution hook system:
--   cond_fn(...) -> soft assert; if falsy, skips both pre_fn and post_fn
--   pre_fn(...)  -> runs before opcode/event executes
--   post_fn(...) -> runs after opcode/event executes (if cond_fn passed)

local M = {}

local THIS_FILE = debug.getinfo(1, "S").source

local origin_stack = {}
local origin_depth = 0

local function error_handler(err)
    local traceback = debug.traceback("", 2)
    local origin = origin_stack[origin_depth] or "unknown"

    print(string.format(
        "--------------------------------------------------\n" ..
        "❌ EXECUTION HOOK CRASHED!\n" ..
        "Origin: %s\n" ..
        "Reason: %s\n" ..
        "%s\n" ..
        "--------------------------------------------------\n",
        origin, tostring(err), traceback
    ))
end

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

function M.create_hook_system(system_name)
    local buckets = {} -- [addr] = { entry1, entry2, ... }

    -- Compact inactive entries in a single bucket when safe (origin_depth == 0)
    local function compact_bucket(addr)
        local list = buckets[addr]
        if not list then return false end

        local write_idx = 0
        for read_idx = 1, #list do
            local entry = list[read_idx]
            if entry.active then
                write_idx = write_idx + 1
                list[write_idx] = entry
            end
        end

        for i = write_idx + 1, #list do
            list[i] = nil
        end

        if write_idx == 0 then
            buckets[addr] = nil
            return false
        end

        return true
    end

    -- [API] Register a 3-phase hook at `addr`
    -- Supports both:
    --   add(addr, cond_fn, pre_fn, post_fn)
    --   add(addr, pre_fn) -- shorthand when no cond_fn or post_fn is needed
    local function add(addr, cond_fn, pre_fn, post_fn)
        assert(addr ~= nil, "hooks.add: address cannot be nil")

        if pre_fn == nil and post_fn == nil and type(cond_fn) == "function" then
            pre_fn  = cond_fn
            cond_fn = nil
        end

        assert(pre_fn ~= nil or post_fn ~= nil, "hooks.add: requires at least pre_fn or post_fn")

        local list = buckets[addr]
        if not list then
            list = {}
            buckets[addr] = list
        end

        local loc, src = get_caller_info()

        -- Safe slot reuse only when outside active pre_run/post_run loops
        if origin_depth == 0 then
            for i = 1, #list do
                local slot = list[i]
                if not slot.active then
                    slot.active = true
                    slot.cond   = cond_fn or false
                    slot.pre    = pre_fn or false
                    slot.post   = post_fn or false
                    slot.passed = false
                    slot.origin = loc
                    slot.source = src
                    return slot
                end
            end
        end

        local entry = {
            active = true,
            cond   = cond_fn or false,
            pre    = pre_fn or false,
            post   = post_fn or false,
            passed = false,
            origin = loc,
            source = src,
        }

        list[#list + 1] = entry
        return entry
    end

    -- [API] Returns true if at least one active hook remains at `addr`
    local function has_active(addr)
        local list = buckets[addr]
        if not list then return false end

        for i = 1, #list do
            if list[i].active then
                return true
            end
        end
        return false
    end

    -- [API] Remove/tombstone a specific callback at `addr` (pass either entry handle or fn)
    -- Returns true if at least one active hook still remains at `addr`.
    local function remove(addr, target)
        local list = buckets[addr]
        if not list then return false end

        for i = 1, #list do
            local entry = list[i]
            if entry == target or entry.pre == target or entry.post == target then
                entry.active = false
                entry.passed = false
            end
        end

        if origin_depth == 0 then
            return compact_bucket(addr)
        end

        return has_active(addr)
    end

    -- [API] Tombstone all hooks registered by a specific L5 file during hot-reload
    local function remove_by_source(source_path)
        for addr, list in pairs(buckets) do
            for i = 1, #list do
                local entry = list[i]
                if entry.source == source_path then
                    entry.active = false
                    entry.passed = false
                end
            end
            if origin_depth == 0 then
                compact_bucket(addr)
            end
        end
    end

    -- [API] Compact tombstoned entries across all buckets (no-op if called mid-dispatch)
    local function vacuum()
        if origin_depth ~= 0 then return end
        for addr in pairs(buckets) do
            compact_bucket(addr)
        end
    end

    -- [API] Full wipe
    local function clear()
        buckets = {}
    end

    -- [Phase 1: Before Opcode] Evaluates cond_fn and runs pre_fn for `addr`
    local function pre_run(addr, ...)
        local list = buckets[addr]
        if not list then return end

        local count = #list
        local depth = origin_depth + 1
        origin_depth = depth

        for i = 1, count do
            local entry = list[i]
            if entry.active then
                origin_stack[depth] = entry.origin
                local ok = true
                local should_run = true

                -- 1. Evaluate soft assert (cond_fn)
                if entry.cond then
                    ok, should_run = xpcall(entry.cond, error_handler, ...)
                    if not ok then
                        entry.active = false
                        should_run = false
                    end
                end

                entry.passed = should_run and true or false

                -- 2. Execute pre_fn if cond_fn passed
                if should_run and entry.pre then
                    ok = xpcall(entry.pre, error_handler, ...)
                    if not ok then
                        entry.active = false
                    end
                end
            end
        end

        origin_stack[depth] = nil
        origin_depth = depth - 1
    end

    -- Clear pending post_fn flags if pre_run skipped instruction execution (CPU_SKIP)
    local function reset_passed(addr)
        local list = buckets[addr]
        if not list then return end

        for i = 1, #list do
            list[i].passed = false
        end
    end


    -- [Phase 2: After Opcode] Runs post_fn for entries at `addr` whose cond_fn passed
    local function post_run(addr, ...)
        local list = buckets[addr]
        if not list then return end

        local count = #list
        local depth = origin_depth + 1
        origin_depth = depth

        for i = 1, count do
            local entry = list[i]
            if entry.active and entry.passed then
                entry.passed = false -- Reset for next cycle
                if entry.post then
                    origin_stack[depth] = entry.origin
                    local ok = xpcall(entry.post, error_handler, ...)
                    if not ok then
                        entry.active = false
                    end
                end
            end
        end

        origin_stack[depth] = nil
        origin_depth = depth - 1
    end

    return {
        name             = system_name,
        add              = add,
        has_active       = has_active,
        remove           = remove,
        remove_by_source = remove_by_source,
        vacuum           = vacuum,
        clear            = clear,
        pre_run          = pre_run,
        reset_passed     = reset_passed,
		post_run         = post_run,
    }
end

expose_globals(M)

return M
