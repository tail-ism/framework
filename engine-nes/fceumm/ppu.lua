-- engine-nes/fceumm/ppu.lua (L4)
-- Wraps FCEUmm raw_ppu pointers and PPU CHR page bank math.
-- Note: FCEUmm stores VPage[0..7] pre-offset by -(slot * 0x400) so VPage[addr >> 10][addr]
-- indexes directly without masking. get_chrpage/set_chrpage handle this offset automatically.

local ffi = require("ffi")

_G.emu.ffi_ppu = _G.emu.ffi_ppu or {}

local _ppu = _G.emu.ffi_ppu
local _mem = _G.emu.ffi_mem

pcall(ffi.cdef, [[
    typedef int (*getcycle_fn)(void);
    typedef int (*getscanline_fn)(void);
]])

-- Internal PPU registers & latches
_ppu.vram_addr   = safecast("uint32_t *", raw_ppu.refreshaddr)
_ppu.temp_addr   = safecast("uint32_t *", raw_ppu.tempaddr)
_ppu.fine_x      = safecast("uint8_t *",  raw_ppu.xofs)
_ppu.write_latch = safecast("uint8_t *",  raw_ppu.vtoggle)

-- PPU memory-mapped registers ($2000-$2007), Palette RAM, OAM Sprite RAM, and Framebuffer
_ppu.regs    = safecast("uint8_t *",  raw_ppu.regs)
_ppu.pal_ram = safecast("uint8_t *",  raw_ppu.palram)
_ppu.spr_ram = safecast("uint8_t *",  raw_ppu.spram)
_ppu.nta_ram = safecast("uint8_t *",  raw_ppu.ntaram)
local xbuf_ptr = safecast("uint8_t **", raw_ppu.xbuf)

function _ppu.get_xbuf()
    return (xbuf_ptr ~= nil) and xbuf_ptr[0] or nil
end

-- Extended shadow palettes (0xFF = passthrough to vanilla PALRAM)
_ppu.spr_pal = raw_ppu.sprpal and safecast("uint8_t (*)[4]",       raw_ppu.sprpal) or nil
_ppu.nt_pal  = raw_ppu.ntpal  and safecast("uint8_t (*)[960][4]",  raw_ppu.ntpal)  or nil
_ppu.nt_tile = raw_ppu.nttile and safecast("uint16_t (*)[960]",    raw_ppu.nttile) or nil
_ppu.ext_chr = raw_ppu.extchr and safecast("uint8_t (*)[16]",      raw_ppu.extchr) or nil

function _ppu.clear_ext_pal()
    if _ppu.spr_pal then memset(_ppu.spr_pal, 0xFF, 64 * 4) end
    if _ppu.nt_pal  then memset(_ppu.nt_pal,  0xFF, 4 * 960 * 4) end
	if _ppu.nt_tile then memset(_ppu.nt_tile, 0xFF, 4 * 960 * 2) end
	if _ppu.ext_chr then memset(_ppu.ext_chr, 0x00, 511 * 16) end
end

-- Nametable & CHR pattern page pointer tables
_ppu.nt_page  = safecast("uint8_t **", raw_ppu.ntpage)
local chr_page = safecast("uint8_t **", raw_ppu.chrpage)

local chr_pagesize = 0x400 -- 1KB per page (8 pages = 8KB PPU $0000-$1FFF)
local chr_pagemask = chr_pagesize - 1

-- PPU timing functions
_ppu.get_cycle    = safecast("getcycle_fn",    raw_ppu.getcycle)
_ppu.get_scanline = safecast("getscanline_fn", raw_ppu.getscanline)

-- Accepts either slot index (0..7) or PPU pattern address (0x0000..0x1FFF).
-- Returns direct host uint8_t* pointer to the mapped 1KB CHR page.
function _ppu.get_chrpage(addr)
    local slot = addr >> 10
    local page_base = addr & ~chr_pagemask
    return chr_page[slot] + page_base -- Undo FCEUmm's pre-applied slot offset
end

-- Maps slot index (0..7) or PPU pattern address (0x0000..0x1FFF) to a host uint8_t* buffer.
function _ppu.set_chrpage(addr, ptr)
    local slot = addr >> 10
    local page_base = addr & ~chr_pagemask
    chr_page[slot] = ptr - page_base -- Apply FCEUmm's pre-subtracted slot offset
end

-- Returns the 1KB CHR-ROM bank index currently mapped at `addr` (0..7 or 0x0000..0x1FFF),
-- or -1 if mapped to CHR-RAM / open bus.
function _ppu.chr_bank(addr)
    if not _mem.chr then return -1 end

    local ptr = _ppu.get_chrpage(addr) - _mem.chr
    return (ptr >= 0 and ptr < _mem.chrsize[0]) and (ptr >> 10) or -1
end
