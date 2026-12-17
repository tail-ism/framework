local _cpu   = emu.ffi_cpu
local _hooks = _cpu.hooks
local _run   = _cpu.run

local HOOK_PC  = 1
local CPU_FAST = 0x200
local CPU_SKIP = 0x400

local cpu_sys = create_hook_system("cpu")
local M = {}

local function set_bit(addr, on)
    local i, b = addr >> 3, 1 << (addr & 7)
    _hooks.hooks[i] = on and (_hooks.hooks[i] | b) or (_hooks.hooks[i] & ~b)
end

local function resolve_args(a, b, sig, pre, post)
    if type(a) == "table" then
        local t = a[rom_version] or (a[1] and a)
        if type(b) == "function" or b == nil then
            pre, post, sig = b, sig, nil
        else
            pre, post, sig = sig, pre, b
        end
        if not t then return nil end
        return t.pc or t[1], t.rom or t.wram or t[2], sig, pre, post
    end

    if type(sig) == "function" or sig == nil then
        pre, post, sig = sig, pre, nil
    end
    return a, b, sig, pre, post
end

function M.pc_hook(addr, pre, post, origin)
    assert(type(addr) == "number" and addr >= 0 and addr < 0x10000, "Bad pc_hook addr")
    set_bit(addr, true)
    return cpu_sys.add(addr, pre, post, type(origin) == "string" and origin or caller_origin(1))
end

function M.pc_unhook(addr, target)
    if not cpu_sys.remove(addr, target) then set_bit(addr, false) end
end

function M.pc_clear()
    cpu_sys.clear()
    memset(_hooks.hooks, 0, 0x2000)
end

function M.rom_hook(a, b, sig, pre, post)
    local origin = caller_origin(1)
    local pc, rom_off, s, pre_fn, post_fn = resolve_args(a, b, sig, pre, post)
    if not pc then return nil end
    assert(pre_fn or post_fn, "rom_hook requires pre_fn or post_fn (" .. origin .. ")")

    if s and not romcmp(rom_off, s) then
        printf("[%s] warning: rom_hook anchor mismatch at $%04X (ROM 0x%X)", origin, pc, rom_off)
        return nil
    end

    local bank_matched = false
    local wrap_pre = (pre_fn or post_fn) and function(...)
        bank_matched = (_cpu.rom_addr(emu.cpu.pc) == rom_off)
        if bank_matched and pre_fn then pre_fn(...) end
    end
    local wrap_post = post_fn and function(...)
        if bank_matched then post_fn(...) end
    end

    return M.pc_hook(pc, wrap_pre, wrap_post, origin)
end

function M.wram_hook(a, b, sig, pre, post)
    local origin = caller_origin(1)
    local pc, wram_off, s, pre_fn, post_fn = resolve_args(a, b, sig, pre, post)
    if not pc then return nil end
    assert(pre_fn or post_fn, "wram_hook requires pre_fn or post_fn (" .. origin .. ")")

    local active = nil
    local function install()
        if active then M.pc_unhook(pc, active); active = nil end
        if s and not wramcmp(wram_off, s) then
            printf("[%s] warning: wram_hook anchor mismatch at $%04X (WRAM +0x%X)", origin, pc, wram_off)
            return
        end
        local wrap_pre  = pre_fn  and function(...) if not s or wramcmp(wram_off, s) then pre_fn(...) end end
        local wrap_post = post_fn and function(...) if not s or wramcmp(wram_off, s) then post_fn(...) end end
        active = M.pc_hook(pc, wrap_pre, wrap_post, origin)
    end

    if wram then install() end
    if wram_overlays then wram_overlays.add(install) end
end

function emu.cpu_run()
    local pre_run, post_run, c = cpu_sys.pre_run, cpu_sys.post_run, emu.cpu
    _hooks.flags &= CPU_FAST
    if c.is_jammed then return end

    while _run(0) == 0 and not c.is_jammed do
        local pc = c.pc
        if (_hooks.flags & HOOK_PC) ~= 0 then
            pre_run(pc)
            if (_hooks.flags & CPU_SKIP) == 0 then
                _run(1)
                post_run(pc)
            end
        end
        _hooks.flags &= CPU_FAST
    end

    if c.is_jammed then
        printf("cpu jammed %x", c.pc)
        for i = 0, 100 do printf("cpu %d = %x", i, trace_pc(i)) end
    end
end

expose_globals(M)
core_reload.add(M.pc_clear)
return M
