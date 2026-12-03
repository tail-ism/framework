-- lifecycle/reload.lua (L3)
-- Polls L5+ unlocked modules on disk and hot-reloads them cleanly in load order.
-- Two teardown tiers:
--   core_reload : persistent engine hooks (L4 platforms: cpu, patcher, state listeners)
--   on_reload   : transient modder hooks (cleared and re-registered by L5 scripts each reload)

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

-- Scan all unlocked modules and capture their current disk timestamps
local function sync_watched_files()
    for _, target_path in ipairs(registry.modules) do
        local file_path = package.searchpath(target_path, package.path)
        if file_path and not watched_files[file_path] then
            watched_files[file_path] = get_file_timestamp(file_path)
        end
    end
end

M.core_reload = create_dispatcher("core_reload") -- Persistent (L4: cpu, patcher, state)
M.on_reload   = create_dispatcher("on_reload")   -- Transient (re-registered by L5 scripts)

function M.reload_all()
    print("🔄 Reloading all project modules...")

    -- 1. Tear down active hooks, bitmasks, ROM patches, and state listeners
    M.core_reload.run()
    M.on_reload.run()
    M.on_reload.clear()

    -- 2. Wipe only unlocked L5+ modules from cache (L1-L4 remain intact)
    for _, target_path in ipairs(registry.modules) do
        package.loaded[target_path] = nil
    end

    -- 3. Re-execute unlocked modules in original load order
    for _, target_path in ipairs(registry.modules) do
        err_ctx_source = target_path
        xpcall(function() return require(target_path) end, error_handler)
    end

    -- 4. Pick up any newly added files and re-run WRAM overlays if present
    sync_watched_files()

    if wram_overlays then
        wram_overlays.run()
    end

    print("✅ Reload complete (" .. #registry.modules .. " modules).")
end

local last_poll_sec = 0
local POLL_INTERVAL_SEC = 0.5 -- 500 ms

function M.check_hot_reload()
    -- Lazily populate file timestamps once all startup modules have finished loading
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
