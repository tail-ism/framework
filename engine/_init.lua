require(((... or ""):match("(.-)[^%.]+$") or "") .. 'sys._init')	-- L1 = ffi


incsrc_critical('toolkit._init')		-- L2 = reusable tools
incsrc_critical('lifecycle._init')		-- L3 = time and state survival
incsrc_critical('platforms._init')		-- L4 = emulator bridge



-- Start tracking game/mod scripts for hot-reload from this point forward
_G._incsrc_registry.locked = false
