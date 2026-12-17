local M = {}

local THIS_FILE = debug.getinfo(1, "S").source
local current_origin = "unknown:line 0"

local function error_handler(err)
    log_crash("HOOK CRASHED", "Origin", current_origin, err, safe_traceback(2))
end

function M.caller_origin(skip)
    for level = 2 + (skip or 0), 12 do
        local info = debug.getinfo(level, "Sl")
        if not info then break end
        if info.source ~= THIS_FILE and info.what ~= "C" then
            return string.format("%s:line %d", info.short_src or "?", info.currentline or 0)
        end
    end
    return "unknown:line 0"
end

function M.create_hook_system(name)
    local map = {}

    local function add(addr, pre_fn, post_fn, origin)
        assert(addr ~= nil and (pre_fn or post_fn), "hooks.add: invalid args")
        local list = map[addr]
        if not list then list = {}; map[addr] = list end
        local entry = {
            pre    = pre_fn,
            post   = post_fn,
            origin = type(origin) == "string" and origin or M.caller_origin(origin),
        }
        list[#list + 1] = entry
        return entry
    end

    local function remove(addr, target)
        local list = map[addr]
        if not list then return false end
        for i = #list, 1, -1 do
            local e = list[i]
            if e == target or e.pre == target or e.post == target then
                table.remove(list, i)
            end
        end
        if #list == 0 then map[addr] = nil; return false end
        return true
    end

    local function run_phase(phase, addr, ...)
        local list = map[addr]
        if not list then return end
        local prev = current_origin
        local i = 1
        while i <= #list do
            local e = list[i]
            local fn = e and e[phase]
            if fn then
                current_origin = e.origin
                if xpcall(fn, error_handler, ...) then
                    if list[i] == e then i = i + 1 end
                else
                    remove(addr, e)
                end
            else
                i = i + 1
            end
        end
        current_origin = prev
    end

    return {
        name     = name,
        add      = add,
        remove   = remove,
        clear    = function() map = {} end,
        pre_run  = function(addr, ...) run_phase("pre", addr, ...) end,
        post_run = function(addr, ...) run_phase("post", addr, ...) end,
    }
end

expose_globals(M)
return M
