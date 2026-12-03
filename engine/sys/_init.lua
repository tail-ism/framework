require(((... or ""):match("(.-)[^%.]+$") or "") .. 'globals')		-- expose fast globals
require(((... or ""):match("(.-)[^%.]+$") or "") .. 'incsrc')		-- relative loading



-- ffi
include_critical '.' {
	'fastmem',			-- malloc, memcpy
	'filetime',			-- file timestamps
	'safecast',			-- cast, ctype
	'time',				-- monotonic clock
}
