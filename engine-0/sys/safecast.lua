-- sys/safecast.lua (L1)
-- Guards ffi.cast / ffi.offsetof via pcall so invalid types inside C callbacks
-- throw Lua errors caught by xpcall instead of hard-crashing the host process.

local ffi = require("ffi")
local M = {}

function M.safecast(ctype, val)
    if val == nil then
        error("safecast - invalid value (nil)", 2)
    end

    local ok, res = pcall(ffi.cast, ctype, val)
    if not ok then
        error("safecast - cast failed (" .. tostring(ctype) .. "): " .. tostring(res), 2)
    end

    return res
end

function M.safeoffset(ctype, name)
    if name == nil then
        error("safeoffset - invalid name (nil)", 2)
    end

    local ok, offset = pcall(ffi.offsetof, ctype, name)
    if not ok then
        error("safeoffset - invalid field '" .. tostring(name) .. "' on " .. tostring(ctype), 2)
    end

    return offset
end

expose_globals(M)

return M
