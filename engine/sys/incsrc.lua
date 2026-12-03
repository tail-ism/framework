-- sys/incsrc.lua
-- Note: L4 (platforms) unlocks _incsrc_registry.locked = false before loading L5 hacks.

_G._incsrc_registry = _G._incsrc_registry or {
    modules = {},    -- Ordered list of reloadable module paths
    is_tracked = {}, -- Deduplication lookup
    locked = true,
}

local M = {}
local registry = _G._incsrc_registry
local current_source = nil

local function on_error(err)
    print(string.format(
        "\n--------------------------------------------------\n" ..
        "MODULE LOAD ERROR: %s\n" ..
        "Reason: %s\n%s\n" ..
        "--------------------------------------------------",
        tostring(current_source), tostring(err), debug.traceback("", 2)
    ))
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

    if not registry.locked and not registry.is_tracked[target] then
        registry.is_tracked[target] = true
        registry.modules[#registry.modules + 1] = target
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

-- Single-file loaders
function M.incsrc(path)
    return load_mod(debug.getinfo(2, "S"), path, false, false)
end

function M.incsrc_critical(path)
    return load_mod(debug.getinfo(2, "S"), path, false, true)
end

function M.reload(path)
    return load_mod(debug.getinfo(2, "S"), path, true, false)
end

-- Folder batch loaders: include '.' { 'a', 'b' }
local function make_batch_loader(force_reload, critical)
    return function(prefix)
        local base = (prefix == "." or prefix == "") and "" or (prefix .. "/")
        return function(list)
            local info = debug.getinfo(2, "S")
            for i = 1, #list do
                load_mod(info, base .. list[i], force_reload, critical)
            end
        end
    end
end

M.include          = make_batch_loader(false, false)
M.reinclude        = make_batch_loader(true, false)
M.include_critical = make_batch_loader(false, true)

expose_globals(M)

return M
