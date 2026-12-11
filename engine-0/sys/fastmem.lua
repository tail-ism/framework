-- sys/fastmem.lua (L1)
local ffi = require("ffi")

local M = {}

local uint8_ptr  = ffi.typeof("uint8_t *")
local uint16_ptr = ffi.typeof("uint16_t *")
local uint32_ptr = ffi.typeof("uint32_t *")
local uint64_ptr = ffi.typeof("uint64_t *")

local type_cache = {}

M.memcpy = ffi.copy

function M.memset(dst, c, len)
    return ffi.fill(dst, len, c)
end

function M.memnew(ctype, ...)
    return ffi.new(ctype, ...)
end

function M.carray(ctype_str, tbl)
    local ctype = type_cache[ctype_str]
    if not ctype then
        ctype = ffi.typeof(ctype_str .. "[?]")
        type_cache[ctype_str] = ctype
    end
    return ctype(#tbl, tbl)
end

function M.carray_u8(tbl)  return M.carray("uint8_t", tbl) end
function M.carray_u16(tbl) return M.carray("uint16_t", tbl) end
function M.carray_u32(tbl) return M.carray("uint32_t", tbl) end
function M.carray_u64(tbl) return M.carray("uint64_t", tbl) end

M.UINT8  = M.carray_u8
M.UINT16 = M.carray_u16
M.UINT32 = M.carray_u32
M.UINT64 = M.carray_u64

function M.READ8(ptr)  if ptr == nil then error("READ8: nil pointer", 2) end return ffi.cast(uint8_ptr, ptr)[0] end
function M.READ16(ptr) if ptr == nil then error("READ16: nil pointer", 2) end return ffi.cast(uint16_ptr, ptr)[0] end
function M.READ32(ptr) if ptr == nil then error("READ32: nil pointer", 2) end return ffi.cast(uint32_ptr, ptr)[0] end
function M.READ64(ptr) if ptr == nil then error("READ64: nil pointer", 2) end return ffi.cast(uint64_ptr, ptr)[0] end

function M.WRITE8(ptr, val)  if ptr == nil then error("WRITE8: nil pointer", 2) end ffi.cast(uint8_ptr, ptr)[0]  = val end
function M.WRITE16(ptr, val) if ptr == nil then error("WRITE16: nil pointer", 2) end ffi.cast(uint16_ptr, ptr)[0] = val end
function M.WRITE32(ptr, val) if ptr == nil then error("WRITE32: nil pointer", 2) end ffi.cast(uint32_ptr, ptr)[0] = val end
function M.WRITE64(ptr, val) if ptr == nil then error("WRITE64: nil pointer", 2) end ffi.cast(uint64_ptr, ptr)[0] = val end

expose_globals(M)

return M
