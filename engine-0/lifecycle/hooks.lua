-- lifecycle/hooks.lua (L3)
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

function M.create_hook_system(system_name, should_abort_fn)
    local buckets = {}
    local dirty_buckets = {}

    local function compact_bucket(addr)
        local list = buckets[addr]
        if not list then return false, true end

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
            return false, true
        end

        return true, false
    end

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

    local function remove(addr, target)
        local list = buckets[addr]
        if not list then return false end

        for i = 1, #list do
            local entry = list[i]
            if entry == target or entry.pre == target or entry.post == target then
                entry.active = false
                entry.passed = false
                dirty_buckets[addr] = true
            end
        end

        if origin_depth == 0 then
            local still_active = compact_bucket(addr)
            return still_active
        end

        return has_active(addr)
    end

    local function remove_by_source(source_path)
        for addr, list in pairs(buckets) do
            for i = 1, #list do
                local entry = list[i]
                if entry.source == source_path then
                    entry.active = false
                    entry.passed = false
                    dirty_buckets[addr] = true
                end
            end
            if origin_depth == 0 then
                compact_bucket(addr)
            end
        end
    end

    local function vacuum()
        if origin_depth ~= 0 or next(dirty_buckets) == nil then return nil end
        local emptied = nil
        for addr in pairs(dirty_buckets) do
            local _, is_empty = compact_bucket(addr)
            if is_empty then
                emptied = emptied or {}
                emptied[#emptied + 1] = addr
            end
        end
        dirty_buckets = {}
        return emptied
    end

    local function clear()
        buckets = {}
        dirty_buckets = {}
    end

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

                if entry.cond then
                    ok, should_run = xpcall(entry.cond, error_handler, ...)
                    if not ok then
                        entry.active = false
                        dirty_buckets[addr] = true
                        should_run = false
                    end
                end

                entry.passed = should_run and true or false

                if should_run and entry.pre then
                    ok = xpcall(entry.pre, error_handler, ...)
                    if not ok then
                        entry.active = false
                        dirty_buckets[addr] = true
                    end
                end

                if should_abort_fn and should_abort_fn() then
                    break
                end
            end
        end

        origin_stack[depth] = nil
        origin_depth = depth - 1
    end

    local function clear_pending_post(addr)
        local list = buckets[addr]
        if not list then return end

        for i = 1, #list do
            list[i].passed = false
        end
    end

    local function post_run(addr, ...)
        local list = buckets[addr]
        if not list then return end

        local count = #list
        local depth = origin_depth + 1
        origin_depth = depth

        for i = 1, count do
            local entry = list[i]
            if entry.active and entry.passed then
                entry.passed = false
                if entry.post then
                    origin_stack[depth] = entry.origin
                    local ok = xpcall(entry.post, error_handler, ...)
                    if not ok then
                        entry.active = false
                        dirty_buckets[addr] = true
                    end
                end
            end
        end

        origin_stack[depth] = nil
        origin_depth = depth - 1
    end

    return {
        name               = system_name,
        add                = add,
        has_active         = has_active,
        remove             = remove,
        remove_by_source   = remove_by_source,
        vacuum             = vacuum,
        clear              = clear,
        pre_run            = pre_run,
        clear_pending_post = clear_pending_post,
        post_run           = post_run,
    }
end

expose_globals(M)

return M
