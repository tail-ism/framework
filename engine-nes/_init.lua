require(((... or ""):match("(.-)[^%.]+%.[^%.]+$") or "") .. "engine-0._init")


assert(type(raw_system) == "table" and type(raw_system.platform) == "string",
    "platforms: missing raw_system.platform from host emulator")


emu.platform = raw_system.platform
emu.core     = raw_system.core or "unknown"


incdir_critical 'fceumm' {
	'memory',		-- cart, fceu

	'cpu',			-- x6502
	'ppu',			-- ppu
}


include_critical '.' {
	'cpu',
	'input',
	'memory',
	'ppu',

	'hooks',
}



-- Start tracking game scripts for hot-reload from this point forward
_G._incsrc_registry.locked = false
