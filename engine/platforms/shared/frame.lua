-- platforms/shared/frame.lua (L4)
-- Bridges pre-frame and post-frame emulator ticks (repo1)
-- into priority-sorted L2 dispatchers for L5 scripts.

_G.emu = _G.emu or {}

emu.pre_frame  = create_dispatcher("emu.pre_frame")
emu.post_frame = create_dispatcher("emu.post_frame")

-- Invoked before FCEUI_Emulate (input/state setup + hot-reload polling)
function emu.pre_frame_run()
    check_hot_reload()
    emu.pre_frame.run()
    emu.pre_frame.vacuum()
end

-- Invoked after FCEUI_Emulate (post-render inspection & frame cleanup)
function emu.post_frame_run()
    emu.post_frame.run()
    emu.post_frame.vacuum()
end

-- Persistent L4 teardown: wipe L5 per-frame listeners before every hot-reload
core_reload.add(function()
    emu.pre_frame.clear()
    emu.post_frame.clear()
end)

expose_globals({
    pre_frame       = emu.pre_frame,
    post_frame      = emu.post_frame,
    pre_frame_hook  = emu.pre_frame.add,
    post_frame_hook = emu.post_frame.add,
})
