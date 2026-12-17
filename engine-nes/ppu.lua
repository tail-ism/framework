-- engine-nes/ppu.lua (L4)
-- Unified NES PPU abstraction over core-specific FFI pointers (emu.ffi_ppu).
-- Exposes Loopy internal registers (v, t, x, w), PPU regs, timing, CHR banking,
-- extended shadow palettes (spr_pal, nt_pal), and hardware helpers.

local ffi = require("ffi")

local _ppu = emu.ffi_ppu

local _get_cycle    = _ppu.get_cycle
local _get_scanline = _ppu.get_scanline
local _get_xbuf     = _ppu.get_xbuf

local _get_chrbank  = _ppu.chr_bank
local _get_chrpage  = _ppu.get_chrpage
local _set_chrpage  = _ppu.set_chrpage
local _clear_ext    = _ppu.clear_ext_pal

local EXT_CHR_BASE  = 0xFE00
local EXT_CHR_TILES = 511

-- #########################
-- Hardware Helpers
-- #########################

local function _get_hblank()
    return _get_cycle() >= 257
end

local function _get_vblank()
    return _get_scanline() >= 240
end

-- Performs the classic 4-write ($2006/$2005/$2005/$2006) mid-frame split-scroll sequence.
-- Sets Loopy v, t, and fine_x cleanly without waiting for vblank.
local function _write_scroll(coarse_x, fine_x, coarse_y, fine_y, nametable)
    coarse_x  &= 31        -- 0..31 horizontal tiles
    coarse_y  %= 30        -- 0..29 vertical tiles (rows 30-31 are attribute bytes)
    fine_x    &= 7         -- 0..7 horizontal pixel offset
    fine_y    &= 7         -- 0..7 vertical pixel offset
    nametable &= 3         -- 0..3 nametable ($2000, $2400, $2800, $2C00)

    local _cpu = emu.cpu
    _cpu.read(0x2002)                                   -- Reset $2005/$2006 write latch (w = 0)
    _cpu.write(0x2006, nametable << 2)                  -- t: ...NN.. ........
    _cpu.write(0x2005, (coarse_y << 3) | fine_y)        -- t: .yyy..Y YYYY....
    _cpu.write(0x2005, (coarse_x << 3) | fine_x)        -- t: ....... ...XXXXX, x: xxx
    _cpu.write(0x2006, (coarse_y << 5) | coarse_x)      -- t: ....... YYYXXXXX -> copies t into v
end

-- Uploads sprite OAM via $2003/$2004 loop (bypasses $4014 DMA 513-cycle stall).
-- `src` can be a uint8_t* pointer or a 6502 RAM offset (defaults to $0200).
local function _sprite_dma(src, size)
    if src == nil then
        src = emu.mem.ram + 0x200
    elseif type(src) == "number" then
        src = emu.mem.ram + (src & 0x07FF)
    end
    size = size or 256

    local _cpu = emu.cpu
    _cpu.write(0x2003, 0)
    for i = 0, size - 1 do
        _cpu.write(0x2004, src[i])
    end
end

-- Returns the `ppu.nt_tile` value for custom `ext_chr` slot `id` (0..510).
local function _ext_tile_id(id)
    assert(id >= 0 and id < EXT_CHR_TILES, "ext_tile_id out of range (0..510)")
    return EXT_CHR_BASE + id
end

-- Packs an 8-row 1bpp bitmap (e.g. FONT_8X8) into NES 2bpp planar format at `ext_chr[id]`.
-- `pen` selects which palette index (1..3, default 1) lit pixels draw with.
local function _set_ext_glyph(id, rows, pen)
    if not _ppu.ext_chr or id < 0 or id >= EXT_CHR_TILES then return end
    pen = pen or 1
    local p0_on = (pen & 1) ~= 0
    local p1_on = (pen & 2) ~= 0
    local dst   = _ppu.ext_chr[id]
    for r = 0, 7 do
        local bits = rows[r + 1] or 0
        dst[r]     = p0_on and bits or 0
        dst[r + 8] = p1_on and bits or 0
    end
end

-- Packs an 8x8 array (64 entries, values 0..3) into NES 2bpp planar format at `ext_chr[id]`.
local function _set_ext_pixels(id, px64)
    if not _ppu.ext_chr or id < 0 or id >= EXT_CHR_TILES then return end
    local dst = _ppu.ext_chr[id]
    for r = 0, 7 do
        local p0, p1 = 0, 0
        local base = r * 8
        for c = 0, 7 do
            local pen = px64[base + c + 1] or 0
            local bit = 0x80 >> c
            if (pen & 1) ~= 0 then p0 |= bit end
            if (pen & 2) ~= 0 then p1 |= bit end
        end
        dst[r]     = p0
        dst[r + 8] = p1
    end
end

-- #########################
-- FFI Struct & Metatype
-- #########################

pcall(ffi.cdef, [[
    typedef struct {
        uint32_t *_vram_addr;
        uint32_t *_temp_addr;
        uint8_t  *_fine_x;
        uint8_t  *_write_latch;
        uint8_t  *_regs;
        uint8_t  *_palram;
        uint8_t  *_sprram;
		uint8_t  *_ntaram;
        uint8_t  (*_spr_pal)[4];
        uint8_t  (*_nt_pal)[960][4];
		uint16_t (*_nt_tile)[960];
		uint8_t  (*_ext_chr)[16];
    } t_ppu;
]])

pcall(ffi.metatype, "t_ppu", {
    __index = function(self, key)
        -- Loopy internal PPU registers
        if key == "vram_addr" or key == "vaddr" or key == "v" then return self._vram_addr[0]   end
        if key == "temp_addr" or key == "taddr" or key == "t" then return self._temp_addr[0]   end
        if key == "fine_x"    or key == "x"                   then return self._fine_x[0]      end
        if key == "write_latch" or key == "latch" or key == "w" then return self._write_latch[0] end

        -- Memory-mapped PPU registers ($2000-$2003)
        if key == "control"  or key == "ctrl" then return self._regs[0] end
        if key == "mask"                      then return self._regs[1] end
        if key == "status"   or key == "stat" then return self._regs[2] end
        if key == "oam_addr"                  then return self._regs[3] end

        -- Palette, OAM, Shadow Palettes & Framebuffer pointers
        if key == "pal"     or key == "palram" then return self._palram  end
        if key == "spr"     or key == "sprram" then return self._sprram  end
        if key == "spr_pal" or key == "sprpal" then return self._spr_pal end
        if key == "nt_pal"  or key == "ntpal"  then return self._nt_pal  end
        if key == "nt_tile" or key == "nttile" then return self._nt_tile end
        if key == "ext_chr" or key == "extchr" then return self._ext_chr end
        if key == "EXT_CHR_BASE"               then return EXT_CHR_BASE  end
		if key == "fb"      or key == "xbuf"   then return _get_xbuf()   end
		if key == "nt"      or key == "ntaram" then return self._ntaram end

        -- Timing & blanking state
        if key == "cycle"    then return _get_cycle()    end
        if key == "scanline" then return _get_scanline() end
        if key == "hblank"   then return _get_hblank()   end
        if key == "vblank"   then return _get_vblank()   end

        -- Hardware & CHR banking helpers
        if key == "write_scroll"  then return _write_scroll end
        if key == "chrbank"       then return _get_chrbank  end
        if key == "get_chrpage"   then return _get_chrpage  end
        if key == "set_chrpage"   then return _set_chrpage  end
        if key == "clear_ext_pal" then return _clear_ext    end
        if key == "dma"           then return _sprite_dma   end
        if key == "ext_tile_id"   then return _ext_tile_id    end
        if key == "set_ext_glyph" then return _set_ext_glyph  end
        if key == "set_ext_pixels" then return _set_ext_pixels end
 
        error(string.format("ppu_r: '%s' is not a valid property", tostring(key)), 2)
    end,

    __newindex = function(self, key, val)
        if key == "vram_addr" or key == "vaddr" or key == "v" then self._vram_addr[0]   = val return end
        if key == "temp_addr" or key == "taddr" or key == "t" then self._temp_addr[0]   = val return end
        if key == "fine_x"    or key == "x"                   then self._fine_x[0]      = val return end
        if key == "write_latch" or key == "latch" or key == "w" then self._write_latch[0] = val return end

        if key == "control"  or key == "ctrl" then self._regs[0] = val return end
        if key == "mask"                      then self._regs[1] = val return end
        if key == "status"   or key == "stat" then self._regs[2] = val return end
        if key == "oam_addr"                  then self._regs[3] = val return end

        error(string.format("ppu_w: '%s' is not a valid property", tostring(key)), 2)
    end,
})

emu.ppu = ffi.new("t_ppu", {
    _vram_addr   = _ppu.vram_addr,
    _temp_addr   = _ppu.temp_addr,
    _fine_x      = _ppu.fine_x,
    _write_latch = _ppu.write_latch,
    _regs        = _ppu.regs,
    _palram      = _ppu.pal_ram,
    _sprram      = _ppu.spr_ram,
	_ntaram      = _ppu.nta_ram,
    _spr_pal     = _ppu.spr_pal,
    _nt_pal      = _ppu.nt_pal,
	_nt_tile     = _ppu.nt_tile,
	_ext_chr     = _ppu.ext_chr,
})

expose_globals({
    ppu = emu.ppu,
    PPU = emu.ppu,
    Ppu = emu.ppu,
})

core_reload.add(_clear_ext)
