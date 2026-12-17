-- sys/incsrc.lua (L1)
-- Global exposure helper and relative module loader with hot-reload graph tracking.

local global_owners = {}

local function expose_globals(mod)
    for k, v in pairs(mod) do
        local owner = global_owners[k]
        assert(owner == nil or owner == current_source,
            "Global collision detected: " .. tostring(k) .. " (owned by " .. tostring(owner) .. ")")
        global_owners[k] = current_source
        _G[k] = v
    end
end

_G.expose_globals = expose_globals

_G._incsrc_registry = _G._incsrc_registry or {
    roots      = {},
    is_root    = {},
    modules    = {},
    is_tracked = {},
    locked     = true,
}

local M = {}
local registry = _G._incsrc_registry
local current_source = nil

local function safe_traceback(level)
    if type(debug) ~= "table" or type(debug.traceback) ~= "function" then
        return ""
    end
    local ok, tb = pcall(debug.traceback, "", (level or 2) + 1)
    return ok and tostring(tb) or ""
end

local function log_crash(title, origin_label, origin_val, err, tb)
    local log_fn = log_error or print
    log_fn("--------------------------------------------------")
    log_fn(title)
    log_fn(origin_label .. ": " .. tostring(origin_val))
    log_fn("Reason: " .. tostring(err))
    if tb and tb ~= "" then
        for line in tostring(tb):gmatch("[^\r\n]+") do
            log_fn(line)
        end
    end
    log_fn("--------------------------------------------------")
end

local function on_error(err)
    log_crash("MODULE LOAD ERROR", "Module", current_source, err, safe_traceback(2))
end

local function resolve_path(caller_source, rel_path)
    local raw_dir   = caller_source:match("^@?(.-)[^\\/]+$") or ""
    local clean_dir = raw_dir:gsub("[\\/]", "."):gsub("^%.+", "")

    local stack = {}
    for part in clean_dir:gmatch("[^%.]+") do
        stack[#stack + 1] = part
    end

    local normalized = rel_path:gsub("[\\/]", "."):gsub("%.%.", "\1")
    for part in normalized:gmatch("[^%.]+") do
        if part == "\1" then
            assert(#stack > 0, "incsrc traversed above project root: " .. rel_path)
            stack[#stack] = nil
        else
            stack[#stack + 1] = part
        end
    end

    return table.concat(stack, ".")
end

local function load_mod(caller_info, rel_path, force_reload, critical)
    if not caller_info or not caller_info.source then return false end

    local target = resolve_path(caller_info.source, rel_path)

    if not registry.locked then
        if current_source == nil and not registry.is_root[target] then
            registry.is_root[target] = true
            registry.roots[#registry.roots + 1] = target
        end

        if not registry.is_tracked[target] then
            registry.is_tracked[target] = true
            registry.modules[#registry.modules + 1] = target
        end
    end

    if force_reload then
        package.loaded[target] = nil
    end

    local prev_source = current_source
    current_source = target

    local ok, res = xpcall(function()
        return require(target)
    end, on_error)

    current_source = prev_source

    if not ok then
        if critical then
            error("Critical module failed: " .. target, 2)
        end
        return false
    end

    return res == nil and true or res
end

function M.incsrc(path)
    return load_mod(debug.getinfo(2, "S"), path, false, false)
end

function M.incsrc_critical(path)
    return load_mod(debug.getinfo(2, "S"), path, false, true)
end

function M.reload(path)
    return load_mod(debug.getinfo(2, "S"), path, true, false)
end

local function make_batch_loader(force_reload, critical)
    return function(prefix)
        local caller_info = debug.getinfo(2, "S")
        local base = (prefix == "." or prefix == "") and "" or (prefix .. "/")
        return function(list)
            for i = 1, #list do
                load_mod(caller_info, base .. list[i], force_reload, critical)
            end
        end
    end
end


M.include          = make_batch_loader(false, false)
M.reinclude        = make_batch_loader(true, false)
M.include_critical = make_batch_loader(false, true)

M.incdir           = M.include
M.reincdir         = M.reinclude
M.incdir_critical  = M.include_critical

M.safe_traceback   = safe_traceback
M.log_crash        = log_crash

expose_globals(M)

return M
