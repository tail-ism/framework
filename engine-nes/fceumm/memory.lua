-- platforms/nes/fceumm/memory.lua (L4)
-- Wraps FCEUmm raw_memory pointers (repo1) into typed LuaJIT FFI pointers.
-- Note: Optional cart regions (wram, exram, chrram) normalize NULL pointers to Lua nil.

local ffi = require("ffi")

_G.emu.ffi_mem = _G.emu.ffi_mem or {}

local _mem = _G.emu.ffi_mem

pcall(ffi.cdef, [[
    typedef int (*read_fn)(int);
    typedef void (*write_fn)(int, int);
]])

-- Casts pointer and normalizes C NULL -> Lua nil so optional mapper RAM can be safely checked
local function cast_opt(ctype, raw_ptr)
    local ptr = safecast(ctype, raw_ptr)
    return (ptr == nil) and nil or ptr
end

-- Core console & PRG-ROM
_mem.rom     = safecast("uint8_t *",  raw_memory.rom)
_mem.romsize = safecast("uint32_t *", raw_memory.romsize)
_mem.ram     = safecast("uint8_t *",  raw_memory.ram)

-- Optional cartridge RAM (nil if current mapper has none)
_mem.wram     = cast_opt("uint8_t *",   raw_memory.wram)
_mem.wramsize = safecast("uint32_t *",  raw_memory.wramsize)
_mem.exram    = cast_opt("uint8_t *",   raw_memory.exram)

-- Pattern memory (CHR-ROM / CHR-RAM)
_mem.chr        = cast_opt("uint8_t *", raw_memory.chr)
_mem.chrram     = cast_opt("uint8_t *", raw_memory.chrram)
_mem.chrsize    = safecast("uint32_t *", raw_memory.chrsize)
_mem.chrramsize = safecast("uint32_t *", raw_memory.chrramsize)

-- 6502 16-bit address bus function tables (ARead / BWrite [0x0000..0xFFFF])
_mem.read  = safecast("read_fn *", raw_memory.read)
_mem.write = safecast("write_fn *", raw_memory.write)
