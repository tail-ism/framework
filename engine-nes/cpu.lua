-- platforms/nes/cpu.lua (L4)
-- Unified NES 6502 CPU abstraction over core-specific FFI pointers (emu.ffi_cpu).
-- Exposes registers, status flags, flow-control helpers (jsr/jmp/rts/skip),
-- PC execution hooks, and ROM-offset condition helpers.

local ffi = require("ffi")

local ADDR_MAX = 0x10000

-- #########################
-- Precache
-- #########################

local _cpu = emu.ffi_cpu
local _mem = emu.ffi_mem

local _read_mem  = _mem.read
local _write_mem = _mem.write

local _hooks = _cpu.hooks
local _trace = _cpu.debug

local _rom_addr = _cpu.rom_addr
local _cpu_run  = _cpu.run

-- #########################
-- Constants
-- #########################

local HOOK_PC    = 1
local HOOK_READ  = 2
local HOOK_WRITE = 4

local CPU_WAIT = 0x100 -- 1-cycle nop
local CPU_FAST = 0x200 -- 0-cycle time
local CPU_SKIP = 0x400 -- skip opcode

-- #########################
-- Helpers
-- #########################

local _fast_active = false

local function _read_cpu(addr)
    return _read_mem[addr](addr)
end

local function _write_cpu(addr, val)
    _write_mem[addr](addr, val)
end

-- Stall CPU for 1 cycle without advancing PC.
-- Spin-wait contract: emu.cpu_run() will re-enter pre_run(_pc) on the very next cycle
-- until the hook stops calling cpu.wait() (used for scanline/HBlank polling loops).
local function _wait_cpu()
    _hooks.flags |= CPU_WAIT
end

-- Toggle fast/turbo CPU mode; no cycles
local function _fast_cpu(enabled)
    if enabled == nil then enabled = true end
    _fast_active = enabled and true or false

    if _fast_active then
        _hooks.flags |= CPU_FAST
    else
        _hooks.flags &= ~CPU_FAST
    end
end

local function _is_fast_cpu()
    return _fast_active or ((_hooks.flags & CPU_FAST) ~= 0)
end

-- Ignore opcode (optionally advance PC by `value` bytes)
local function _skip_cpu(value)
    value = value or 0
    emu.cpu.pc += value
    _hooks.flags |= CPU_SKIP
end

-- Simulate 6502 JSR (pushes return address - 1 onto $0100 stack and jumps to call_pc)
local function _jsr_cpu(call_pc, ret_pc)
    local _c = emu.cpu
    local _ram = emu.mem.ram
    ret_pc = (ret_pc or _c.pc) - 1 -- 6502 RTS pulls address and adds 1

    _ram[0x0100 + _c.s] = (ret_pc >> 8) & 0xFF -- high byte
    _c.s = (_c.s - 1) & 0xFF

    _ram[0x0100 + _c.s] = ret_pc & 0xFF        -- low byte
    _c.s = (_c.s - 1) & 0xFF

    _c.pc = call_pc
    _skip_cpu()
end

-- Simulate 6502 RTS (pulls return address from $0100 stack and jumps to addr + 1)
local function _rts_cpu()
    local _c = emu.cpu
    local _ram = emu.mem.ram

    _c.s = (_c.s + 1) & 0xFF
    local ret_pc = _ram[0x0100 + _c.s] -- low byte

    _c.s = (_c.s + 1) & 0xFF
    ret_pc += _ram[0x0100 + _c.s] << 8 -- high byte

    _c.pc = (ret_pc + 1) & 0xFFFF

    _skip_cpu()
end

-- Redirect PC immediately and skip current opcode
local function _jmp_cpu(new_pc)
    emu.cpu.pc = new_pc
    _skip_cpu()
end

local function _ld_flags(value)
    local _c = emu.cpu
    _c.zf = (value == 0) and 1 or 0
    _c.nf = ((value >= 128) or (value < 0)) and 1 or 0 -- signed/unsigned 8-bit check
end

local function _lda_cpu(value)
    emu.cpu.a = value
    _ld_flags(value)
end

local function _ldx_cpu(value)
    emu.cpu.x = value
    _ld_flags(value)
end

local function _ldy_cpu(value)
    emu.cpu.y = value
    _ld_flags(value)
end

-- #########################
-- FFI Struct & Metatype
-- #########################

pcall(ffi.cdef, [[
    typedef union {
        struct {
            uint8_t c : 1; // carry
            uint8_t z : 1; // zero
            uint8_t i : 1; // interrupt
            uint8_t d : 1; // decimal
            uint8_t b : 1; // break
            uint8_t u : 1; // unused
            uint8_t v : 1; // overflow
            uint8_t n : 1; // negative
        };
        uint8_t reg;
    } emu_cpu_flags_t;

    typedef struct {
        uint16_t *_pc;
        uint8_t  *_a;
        uint8_t  *_x;
        uint8_t  *_y;
        uint8_t  *_s;
        emu_cpu_flags_t *_p;
        int32_t  *_cycles;
        uint8_t  *_jammed;
    } emu_cpu_t;
]])

pcall(ffi.metatype, "emu_cpu_t", {
    __index = function(self, key)
        if key == "pc"     then return self._pc[0]     end
        if key == "a"      then return self._a[0]      end
        if key == "x"      then return self._x[0]      end
        if key == "y"      then return self._y[0]      end

        if key == "s" or key == "sp"  then return self._s[0]      end
        if key == "p" or key == "sr"  then return self._p[0].reg  end
        if key == "cycles"            then return self._cycles[0] end

        -- Status flags
        if key == "cf" then return self._p[0].c end
        if key == "zf" then return self._p[0].z end
        if key == "if" then return self._p[0].i end
        if key == "df" then return self._p[0].d end
        if key == "vf" or key == "of" then return self._p[0].v end
        if key == "nf" or key == "sf" then return self._p[0].n end

        -- Bus & flow-control methods
        if key == "read"    then return _read_cpu    end
        if key == "write"   then return _write_cpu   end

        if key == "wait"    then return _wait_cpu    end
        if key == "fast"    then return _fast_cpu    end
        if key == "is_fast" then return _is_fast_cpu() end
        if key == "skip"    then return _skip_cpu    end

        if key == "call" or key == "jsr" then return _jsr_cpu end
        if key == "jmp"  then return _jmp_cpu end
        if key == "rts"  then return _rts_cpu end

        if key == "lda"  then return _lda_cpu end
        if key == "ldx"  then return _ldx_cpu end
        if key == "ldy"  then return _ldy_cpu end

        if key == "is_jammed" or key == "jammed" then return self._jammed[0] != 0 end

        error(string.format("cpu_r: '%s' is not a valid property", tostring(key)), 2)
    end,

    __newindex = function(self, key, val)
        if key == "pc" then self._pc[0] = val return end
        if key == "a"  then self._a[0]  = val return end
        if key == "x"  then self._x[0]  = val return end
        if key == "y"  then self._y[0]  = val return end

        if key == "s" or key == "sp" then self._s[0]     = val return end
        if key == "p" or key == "sr" then self._p[0].reg = val return end

        if key == "cf" then self._p[0].c = val return end
        if key == "zf" then self._p[0].z = val return end
        if key == "if" then self._p[0].i = val return end
        if key == "df" then self._p[0].d = val return end
        if key == "vf" or key == "of" then self._p[0].v = val return end
        if key == "nf" or key == "sf" then self._p[0].n = val return end

        if key == "is_fast" then _fast_cpu(val) return end

        error(string.format("cpu_w: '%s' is not a valid property", tostring(key)), 2)
    end,
})

emu.cpu = ffi.new("emu_cpu_t", {
    _pc     = safecast("uint16_t *",        _cpu.pc),
    _a      = safecast("uint8_t *",         _cpu.a),
    _x      = safecast("uint8_t *",         _cpu.x),
    _y      = safecast("uint8_t *",         _cpu.y),
    _s      = safecast("uint8_t *",         _cpu.s),
    _p      = safecast("emu_cpu_flags_t *", _cpu.p),
    _cycles = safecast("int32_t *",         _cpu.cycles),
    _jammed = safecast("uint8_t *",         _cpu.jammed),
})

-- #########################
-- Execution Hooks & Trace
-- #########################

local function is_cpu_skipped()
    return (_hooks.flags & CPU_SKIP) ~= 0
end

local cpu_sys = create_hook_system("cpu", is_cpu_skipped)

local function set_hook_bit(addr, enabled)
    if type(addr) ~= "number" or addr < 0 or addr >= ADDR_MAX then return end
    local index = addr >> 3
    local bit   = addr & 7
    if enabled then
        _hooks.hooks[index] |= (1 << bit)
    else
        _hooks.hooks[index] &= ~(1 << bit)
    end
end

local M = {}

-- Supports both:
--   pc_hook(addr, cond_fn, pre_fn, post_fn)
--   pc_hook(addr, pre_fn)
function M.pc_hook(addr, cond_fn, pre_fn, post_fn)
    if type(addr) ~= "number" or addr < 0 or addr >= ADDR_MAX then
        error("Bad pc_hook address: " .. tostring(addr), 2)
    end

    if pre_fn == nil and post_fn == nil and type(cond_fn) == "function" then
        pre_fn  = cond_fn
        cond_fn = nil
    end

    if pre_fn or post_fn then
        set_hook_bit(addr, true)
    end

    return cpu_sys.add(addr, cond_fn, pre_fn, post_fn)
end

function M.pc_unhook(addr, target)
    local still_active = cpu_sys.remove(addr, target)
    if not still_active then
        set_hook_bit(addr, false)
    end
end

function M.pc_clear()
    cpu_sys.clear()
    memset(_hooks.hooks, 0, ADDR_MAX / 8)
end

function M.last_pc()
    return _trace.pc[(_trace.pc_idx - 1) & 1023]
end

function M.trace_pc(idx)
    idx = idx or 0
    return _trace.pc[(_trace.pc_idx - idx - 1) & 1023] -- current pc = -1 index
end

function M.trace_rom_addr(idx)
    idx = idx or 0
    return _rom_addr(M.trace_pc(idx))
end

M.pc_old = M.trace_pc
M.pc_rom = M.trace_rom_addr

function M.rom_addr(addr)
    return _rom_addr(addr & 0xFFFF)
end

function M.rom_cond(addr)
    return function()
		--printf('rom %x', _rom_addr(0xC000))
		--printf('rom %x', last_pc())
		--printf('rom_cond %x %x %x', emu.cpu.pc, addr, _rom_addr(emu.cpu.pc))
        return _rom_addr(emu.cpu.pc & 0xFFFF) == addr
    end
end

function M.wram_cond(addr, aob, anchor)
    local base = addr - (anchor or 0)
    return function()
        return wramcmp(base, aob)
    end
end

-- #########################
-- Extern Emulator Entrypoints
-- #########################

function emu.cpu_run()
    local pre_run            = cpu_sys.pre_run
    local clear_pending_post = cpu_sys.clear_pending_post
    local post_run           = cpu_sys.post_run
    local _c       = emu.cpu

    _hooks.flags &= CPU_FAST

    if _c.is_jammed then return end

    while _cpu_run(0) == 0 and not _c.is_jammed do
        local _pc = _c.pc

        if (_hooks.flags & HOOK_PC) == 0 then goto continue end
        pre_run(_pc)  -- pre-detour

        if (_hooks.flags & CPU_SKIP) ~= 0 then
            clear_pending_post(_pc)
            goto continue
        end

        if (_hooks.flags & CPU_WAIT) ~= 0 then
            -- Burns 1 cycle in lua_step without advancing PC, then loops back to
            -- re-evaluate pre_run(_pc) on the next cycle (spin-wait polling contract).
            _cpu_run(1)
            goto continue
        end

        _cpu_run(1)   -- step 1 opcode
        post_run(_pc) -- post-detour

        ::continue::
        -- Clear per-instruction flags while preserving persistent CPU_FAST state
        _hooks.flags &= CPU_FAST
    end

    if _c.is_jammed then
        printf('cpu jammed %x', _c.pc)

        for i = 0, 100 do
            printf('cpu %d = %x', i, trace_pc(i))
        end
    end
end

-- Persistent L4 post-frame hook vacuum (never wiped by core_reload)
local _orig_post_frame_run = emu.post_frame_run
function emu.post_frame_run()
    if _orig_post_frame_run then
        _orig_post_frame_run()
    end
    local emptied = cpu_sys.vacuum()
    if emptied then
        for i = 1, #emptied do
            set_hook_bit(emptied[i], false)
        end
    end
end

-- Global aliases
M.cpu = emu.cpu
M.CPU = emu.cpu
M.Cpu = emu.cpu

expose_globals(M)

core_reload.add(M.pc_clear)

return M
