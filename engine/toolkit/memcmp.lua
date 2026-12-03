-- toolkit/memcmp.lua (L2)
-- Compares a uint8_t* buffer against a Lua byte-pattern table.
-- Non-number entries in `list` (e.g. "?" or false) act as wildcards.

local ffi = require("ffi")
local M = {}

local uint8_ptr = ffi.typeof("uint8_t *")

function M.memcmp(addr, list)
    local ptr = ffi.cast(uint8_ptr, addr)

    for i = 0, #list - 1 do
        local v = list[i + 1]
        if type(v) == "number" and ptr[i] ~= v then
            return false
        end
    end

    return true
end

expose_globals(M)

return M
