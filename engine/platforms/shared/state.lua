-- platforms/shared/state.lua (L4)
-- Bridges external emulator savestate/loadstate triggers (repo1)
-- into unified L2/L3 event dispatchers for L5 scripts.

_G.emu = _G.emu or {}

emu.loadstate = create_dispatcher("emu.loadstate")
emu.savestate = create_dispatcher("emu.savestate")

-- Extern callbacks invoked by host emulator (repo1)
function emu.loadstate_run()
    emu.loadstate.run()
end

function emu.savestate_run()
    emu.savestate.run()
end

-- Persistent L4 teardown: wipe L5 savestate/loadstate listeners before every hot-reload
core_reload.add(function()
    emu.loadstate.clear()
    emu.savestate.clear()
end)

expose_globals({
    loadstate      = emu.loadstate,
    savestate      = emu.savestate,
    loadstate_hook = emu.loadstate.add,
    savestate_hook = emu.savestate.add,
})