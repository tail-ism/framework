-- L4: platforms/_init.lua
-- Platform abstraction manifest.
-- Initializes shared emulator bindings first, then loads console/computer abstractions.

_G.emu = _G.emu or {}

incsrc_critical("shared._init")

local systems = {
    -- 8-bit consoles (6502 / Z80)
    -- "a2600",
    -- "a5200",
    -- "a7800",
    "nes",
    -- "gg",
    -- "sms",

    -- 16-bit & 64-bit consoles
    -- "snes",
    -- "smd",
    -- "n64",

    -- Handhelds
    -- "gbc",
    -- "wswan",
    -- "ngp",
    -- "gba",

    -- Home computers
    -- "c64",
    -- "amiga",

    -- PC / Japanese microcomputers
    -- "dos",
    -- "pc88",
    -- "pc98",
}

for _, sys in ipairs(systems) do
    incsrc(sys .. "._init")
end
