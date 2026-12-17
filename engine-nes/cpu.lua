local ffi = require("ffi")

local _cpu   = emu.ffi_cpu
local _mem   = emu.ffi_mem
local _hooks = _cpu.hooks
local _trace = _cpu.debug
local _run   = _cpu.run

local CPU_WAIT = 0x100
local CPU_FAST = 0x200
local CPU_SKIP = 0x400

local _fast = false

pcall(ffi.cdef, [[
    typedef union {
        struct { uint8_t c:1, z:1, i:1, d:1, b:1, u:1, v:1, n:1; };
        uint8_t reg;
    } emu_cpu_flags_t;

    typedef struct {
        uint16_t *_pc; uint8_t *_a, *_x, *_y, *_s;
        emu_cpu_flags_t *_p; int32_t *_cycles; uint8_t *_jammed;
    } emu_cpu_t;
]])

local function set_nz(v)
    emu.cpu.zf = (v == 0) and 1 or 0
    emu.cpu.nf = (v >= 128 or v < 0) and 1 or 0
end

local methods = {
    read  = function(a) return _mem.read[a](a) end,
    write = function(a, v) _mem.write[a](a, v) end,
    wait  = function() _hooks.flags |= CPU_WAIT end,
    step  = function() _run(1); _hooks.flags |= CPU_SKIP end,
    skip  = function(n) emu.cpu.pc += (n or 0); _hooks.flags |= CPU_SKIP end,
    jmp   = function(pc) emu.cpu.pc = pc; _hooks.flags |= CPU_SKIP end,
    fast  = function(on)
        _fast = (on == nil) and true or (on and true or false)
        _hooks.flags = _fast and (_hooks.flags | CPU_FAST) or (_hooks.flags & ~CPU_FAST)
    end,
    jsr   = function(call_pc, ret_pc)
        local c, r = emu.cpu, emu.mem.ram
        ret_pc = (ret_pc - 1) & 0xFFFF
        r[0x100 + c.s] = (ret_pc >> 8) & 0xFF; c.s = (c.s - 1) & 0xFF
        r[0x100 + c.s] = ret_pc & 0xFF;        c.s = (c.s - 1) & 0xFF
        c.pc = call_pc; _hooks.flags |= CPU_SKIP
    end,
    rts   = function()
        local c, r = emu.cpu, emu.mem.ram
        c.s = (c.s + 1) & 0xFF; local pc = r[0x100 + c.s]
        c.s = (c.s + 1) & 0xFF; pc += r[0x100 + c.s] << 8
        c.pc = (pc + 1) & 0xFFFF; _hooks.flags |= CPU_SKIP
    end,
    lda   = function(v) emu.cpu.a = v; set_nz(v) end,
    ldx   = function(v) emu.cpu.x = v; set_nz(v) end,
    ldy   = function(v) emu.cpu.y = v; set_nz(v) end,
}

local flag_map = { cf = "c", zf = "z", ["if"] = "i", df = "d", vf = "v", of = "v", nf = "n", sf = "n" }
local reg_map  = { pc = "_pc", a = "_a", x = "_x", y = "_y", s = "_s", sp = "_s", cycles = "_cycles" }

pcall(ffi.metatype, "emu_cpu_t", {
    __index = function(self, k)
        if methods[k]  then return methods[k] end
        if reg_map[k]  then return self[reg_map[k]][0] end
        if flag_map[k] then return self._p[0][flag_map[k]] end
        if k == "p" or k == "sr" then return self._p[0].reg end
        if k == "is_fast" then return _fast or ((_hooks.flags & CPU_FAST) ~= 0) end
        if k == "is_jammed" or k == "jammed" then return self._jammed[0] ~= 0 end
        error("cpu_r: invalid property " .. tostring(k), 2)
    end,
    __newindex = function(self, k, v)
        if reg_map[k]  then self[reg_map[k]][0] = v return end
        if flag_map[k] then self._p[0][flag_map[k]] = v return end
        if k == "p" or k == "sr" then self._p[0].reg = v return end
        if k == "is_fast" then methods.fast(v) return end
        error("cpu_w: invalid property " .. tostring(k), 2)
    end,
})

emu.cpu = ffi.new("emu_cpu_t", {
    _pc = safecast("uint16_t *", _cpu.pc), _a = safecast("uint8_t *", _cpu.a),
    _x  = safecast("uint8_t *", _cpu.x),   _y = safecast("uint8_t *", _cpu.y),
    _s  = safecast("uint8_t *", _cpu.s),   _p = safecast("emu_cpu_flags_t *", _cpu.p),
    _cycles = safecast("int32_t *", _cpu.cycles), _jammed = safecast("uint8_t *", _cpu.jammed),
})

local M = { cpu = emu.cpu, CPU = emu.cpu, Cpu = emu.cpu }

function M.rom_addr(addr)       return _cpu.rom_addr(addr & 0xFFFF) end
function M.trace_pc(i)          return _trace.pc[(_trace.pc_idx - (i or 0) - 1) & 1023] end
function M.trace_rom_addr(i)    return _cpu.rom_addr(M.trace_pc(i)) end
M.last_pc, M.pc_old, M.pc_rom = M.trace_pc, M.trace_pc, M.trace_rom_addr

expose_globals(M)
return M
