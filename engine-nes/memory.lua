local ffi = require("ffi")

local uint8_ptr = ffi.typeof("uint8_t *")
local _mem = emu.ffi_mem

pcall(ffi.cdef, [[
    typedef struct {
        uint8_t *_rom;
        uint8_t *_ram;
        uint8_t *_wram;
        uint8_t *_exram;
        uint8_t *_chr;
        uint8_t *_chrram;
    } t_mem;
]])

pcall(ffi.metatype, "t_mem", {
    __index = function(self, key)
        if key == "rom"    then return self._rom    end
        if key == "ram"    then return self._ram    end

        if key == "wram"   then return self._wram   end
        if key == "sram"   then return self._wram   end

        if key == "exram"  then return self._exram  end

        if key == "chr"    then return self._chr    end
        if key == "chrram" then return self._chrram end
        if key == "chr2"   then return self._chrram end
        if key == "exchr"  then return self._chrram end

        error(string.format("mem: '%s' is not a valid memory region", tostring(key)), 2)
    end,

    __newindex = function(_, key, _)
        error(string.format("mem: cannot overwrite base pointer '%s' (use mem.%s[offset] = val)",
            tostring(key), tostring(key)), 2)
    end,
})

emu.mem = ffi.new("t_mem", {
    _rom    = _mem.rom,
    _ram    = _mem.ram,
    _wram   = _mem.wram,
    _exram  = _mem.exram,
    _chr    = _mem.chr,
    _chrram = _mem.chrram,
})

local M = {}

function M.memcmp(addr, list)
    local ptr = ffi.cast(uint8_ptr, addr)
    for i = 0, #list - 1 do
        local v = list[i + 1]
        if type(v) == "number" and ptr[i] ~= v then return false end
    end
    return true
end

function M.romcmp(offset, list)
    return M.memcmp(_mem.rom + offset, list)
end

function M.ramcmp(offset, list)
    return M.memcmp(_mem.ram + offset, list)
end

function M.wramcmp(offset, list)
    if not _mem.wram then return false end
    return M.memcmp(_mem.wram + offset, list)
end

-- Patches PRG-ROM bytes with signature verification and automatic hot-reload restore.
-- `targets`: ROM offset (number) or revision map `{ usa_10 = 0x..., jpn = 0x... }`.
-- `bytes`:   1-based byte table (index 1 = `addr + 0`, index 2 = `addr + 1`, e.g. `{ 0x69, 0x00 }` or `{ [2] = 0x00 }`).
function M.rom_patch(targets, sig, bytes)
    local addr = (type(targets) == "table") and targets[rom_version] or targets
    if not addr then return false end

    if sig and not M.romcmp(addr, sig) then
        local info = debug.getinfo(2, "Sl")
        printf("[%s:%d] warning: rom_patch anchor mismatch at 0x%X",
            info and info.short_src or "?", info and info.currentline or 0, addr)
        return false
    end

    local saved = {}
    for k, v in pairs(bytes) do
        local dst = addr + k - 1
        saved[#saved + 1] = { addr = dst, orig = _mem.rom[dst] }
        _mem.rom[dst] = v
    end

    on_reload.add(function()
        for i = 1, #saved do
            _mem.rom[saved[i].addr] = saved[i].orig
        end
    end)

    return true
end

expose_globals(M)

expose_globals({
    rom  = emu.mem.rom,  ROM  = emu.mem.rom,  Rom  = emu.mem.rom,
    ram  = emu.mem.ram,  RAM  = emu.mem.ram,  Ram  = emu.mem.ram,
    wram = emu.mem.wram, WRAM = emu.mem.wram, Wram = emu.mem.wram,
    chr  = emu.mem.chr,  CHR  = emu.mem.chr,  Chr  = emu.mem.chr,
})

return M
