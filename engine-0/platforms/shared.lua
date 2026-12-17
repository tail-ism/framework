-- platforms/shared.lua (L4)
-- Bridges host emulator frame and savestate callbacks into L2 dispatchers.

_G.emu = _G.emu or {}

emu.pre_frame  = create_dispatcher("emu.pre_frame")
emu.draw_frame = create_dispatcher("emu.draw_frame")
emu.post_frame = create_dispatcher("emu.post_frame")
emu.loadstate  = create_dispatcher("emu.loadstate")
emu.savestate  = create_dispatcher("emu.savestate")

function emu.pre_frame_run()
    check_hot_reload()
    emu.pre_frame.run()
    emu.pre_frame.vacuum()
end

function emu.draw_frame_run()
    emu.draw_frame.run()
    emu.draw_frame.vacuum()
end

function emu.post_frame_run()
    emu.post_frame.run()
    emu.post_frame.vacuum()
end

function emu.loadstate_run()
    emu.loadstate.run()
end

function emu.savestate_run()
    emu.savestate.run()
end

core_reload.add(function()
    emu.pre_frame.clear()
	emu.draw_frame.clear()
    emu.post_frame.clear()
    emu.loadstate.clear()
    emu.savestate.clear()
end)

expose_globals({
    pre_frame       = emu.pre_frame,
	draw_frame      = emu.draw_frame,
    post_frame      = emu.post_frame,
    pre_frame_hook  = emu.pre_frame.add,
	draw_frame_hook = emu.draw_frame.add,
    post_frame_hook = emu.post_frame.add,
    loadstate       = emu.loadstate,
    savestate       = emu.savestate,
    loadstate_hook  = emu.loadstate.add,
    savestate_hook  = emu.savestate.add,
})
