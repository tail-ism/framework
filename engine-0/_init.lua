_G.log_error = print
_G.log_warn = print



-- L1 = ffi
require(((... or ""):match("(.-)[^%.]+$") or "") .. 'sys.incsrc')

incdir_critical 'sys' {
	'fastmem',			-- malloc, memcpy, typed carrays
	'filetime',			-- 64-bit file timestamps
	'safecast',			-- pcall-guarded cast & offsetof
	'time',				-- monotonic clock
}



-- L2 = reusable tools
incdir_critical 'toolkit' {
	'dispatcher',		-- priority event bus
	'print',			-- printf, hexrow
}



-- L3 = time and state survival
incdir_critical 'lifecycle' {
	'hooks',			-- 3-phase execution hooks
	'persist',			-- reload-surviving state
	'reload',			-- disk-polling hot-reloader
}



-- L4 = emulator bridge
incsrc_critical("platforms/shared")
