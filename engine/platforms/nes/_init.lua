incsrc('utils._init')
incsrc_critical('fceumm._init')		-- emu bridge



include_critical '.' {
	'cpu',
	'memory',
	'ppu',
}
