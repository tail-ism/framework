-- platforms/nes/fceumm/cpu.lua (L4)
-- Wraps FCEUmm X6502 CPU registers, execution hooks bitmask, and PC ring buffer (repo1).

local ffi = require("ffi")

_G.emu.ffi_cpu = _G.emu.ffi_cpu or {}

local _cpu = _G.emu.ffi_cpu

-- Matches FCEUmm x6502struct.h
pcall(ffi.cdef, [[
    typedef struct {
        int32_t  tcount;

        uint16_t pc;
        uint8_t  a;
        uint8_t  x;
        uint8_t  y;
        uint8_t  s;
        uint8_t  p;

        uint8_t  mooPI;
        uint8_t  jammed;
        int32_t  count;
        uint32_t IRQlow;
        uint8_t  db;
    } ffi_cpu_t;

    typedef struct {
        int     flags;
        uint8_t hooks[0x10000 / 8];
    } hook_t;

    typedef struct {
        uint16_t pc[1024];
        int      pc_idx;
    } debug_t;

    typedef int (*run_fn)(int);
    typedef int (*rom_addr_fn)(int);
]])

-- Direct typed pointers into live X6502 registers
local cpu_regs = safecast("uint8_t *", raw_cpu.regs)

_cpu.pc     = safecast("uint16_t *", cpu_regs + safeoffset("ffi_cpu_t", "pc"))
_cpu.a      = safecast("uint8_t *",  cpu_regs + safeoffset("ffi_cpu_t", "a"))
_cpu.x      = safecast("uint8_t *",  cpu_regs + safeoffset("ffi_cpu_t", "x"))
_cpu.y      = safecast("uint8_t *",  cpu_regs + safeoffset("ffi_cpu_t", "y"))
_cpu.s      = safecast("uint8_t *",  cpu_regs + safeoffset("ffi_cpu_t", "s"))
_cpu.p      = safecast("uint8_t *",  cpu_regs + safeoffset("ffi_cpu_t", "p"))
_cpu.cycles = safecast("int32_t *",  cpu_regs + safeoffset("ffi_cpu_t", "count"))
_cpu.jammed = safecast("uint8_t *",  cpu_regs + safeoffset("ffi_cpu_t", "jammed"))

-- Core execution & ROM offset lookup functions
_cpu.run      = safecast("run_fn",      raw_cpu.run)
_cpu.rom_addr = safecast("rom_addr_fn", raw_cpu.rom_addr)

-- 6502 address hook bitmask & recent PC trace ring buffer
local hooks_ptr = safecast("hook_t *", raw_cpu.cpu_hooks)
local debug_ptr = safecast("debug_t *", raw_cpu.cpu_d)

_cpu.hooks = (hooks_ptr == nil) and nil or hooks_ptr
_cpu.debug = (debug_ptr == nil) and nil or debug_ptr

-- Helper: toggle a single 6502 address bit in the 8KB hook bitmask
function _cpu.set_hook_bit(addr, enabled)
    if not _cpu.hooks then return end
    addr &= 0xFFFF
    local byte_idx = addr >> 3
    local bit_mask = 1 << (addr & 7)

    if enabled then
        _cpu.hooks.hooks[byte_idx] |= bit_mask
    else
        _cpu.hooks.hooks[byte_idx] &= ~bit_mask
    end
end
