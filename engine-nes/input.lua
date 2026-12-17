-- engine-nes/input.lua (L4)
-- Unified NES controller input abstraction over core-specific FFI pointers (raw_input).

local ffi = require("ffi")

local MAX_PORTS = 4

local _pad      = safecast("uint16_t *", raw_input.pad)
local _override = safecast("uint8_t *",  raw_input.nes_override)
local _mask     = safecast("uint8_t *",  raw_input.nes_mask)

local M = {
    A      = 0x01,
    B      = 0x02,
    SELECT = 0x04,
    START  = 0x08,
    UP     = 0x10,
    DOWN   = 0x20,
    LEFT   = 0x40,
    RIGHT  = 0x80,
}

function M.get_pad(port)
    port = port or 0
    if port < 0 or port >= MAX_PORTS then return 0 end
    return _pad[port]
end

function M.set_override(port, mask, buttons)
    port = port or 0
    if port < 0 or port >= MAX_PORTS then return end
    _mask[port]     = mask or 0
    _override[port] = buttons or 0
end

function M.clear_override(port)
    if port == nil then
        for i = 0, MAX_PORTS - 1 do
            _mask[i]     = 0
            _override[i] = 0
        end
    elseif port >= 0 and port < MAX_PORTS then
        _mask[port]     = 0
        _override[port] = 0
    end
end

emu.input = M

expose_globals({
    input = emu.input,
    INPUT = emu.input,
    Input = emu.input,
})

core_reload.add(M.clear_override)

return M
