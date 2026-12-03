include_critical '.' {
	'hooks',			-- detours, trampolines
	'persist',			-- hot reloading
	'reload',			-- reload files		depends: [dispatcher, filetime]
}
