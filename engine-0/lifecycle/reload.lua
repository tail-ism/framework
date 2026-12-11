-- lifecycle/reload.lua (L3)
local M = {}

local registry = _G._incsrc_registry
local watched_files = {}
local err_ctx_source = nil

local function error_handler(err)
    local traceback = debug.traceback("", 2)

    print(string.format(
        "--------------------------------------------------\n" ..
        "❌ MOD RELOAD CRASHED!\n" ..
        "Module: %s\n" ..
        "Error Reason: %s\n" ..
        "%s\n" ..
        "--------------------------------------------------\n",
        tostring(err_ctx_source), tostring(err), traceback
    ))
end

local function sync_watched_files()
    local active = {}
    for _, target_path in ipairs(registry.modules) do
        local file_path = package.searchpath(target_path, package.path)
        if file_path then
            active[file_path] = watched_files[file_path] or get_file_timestamp(file_path)
        end
    end
    watched_files = active
end

M.core_reload = create_dispatcher("core_reload")
M.on_reload   = create_dispatcher("on_reload")

function M.reload_all()
    print("🔄 Reloading all project modules...")

    M.core_reload.run()
    M.on_reload.run()
    M.on_reload.clear()

    local prev_roots = registry.roots
    for _, target_path in ipairs(registry.modules) do
        package.loaded[target_path] = nil
    end

    registry.roots      = {}
    registry.is_root    = {}
    registry.modules    = {}
    registry.is_tracked = {}

    for _, target_path in ipairs(prev_roots) do
        err_ctx_source = target_path
        registry.is_root[target_path] = true
        registry.roots[#registry.roots + 1] = target_path
        registry.is_tracked[target_path] = true
        registry.modules[#registry.modules + 1] = target_path

        xpcall(function() return require(target_path) end, error_handler)
    end

    sync_watched_files()

    if wram_overlays then
        wram_overlays.run()
    end

    print("✅ Reload complete (" .. #registry.modules .. " modules).")
end

local last_poll_sec = 0
local POLL_INTERVAL_SEC = 0.5

function M.check_hot_reload()
    if next(watched_files) == nil then
        sync_watched_files()
        return
    end

    local now = now_sec()
    if (now - last_poll_sec) < POLL_INTERVAL_SEC then return end
    last_poll_sec = now

    local changed = false
    for path, last_time in pairs(watched_files) do
        local current_time = get_file_timestamp(path)

        if current_time > 0ULL and current_time ~= last_time then
            watched_files[path] = current_time
            changed = true
        end
    end

    if changed then
        M.reload_all()
    end
end

expose_globals(M)

return M
