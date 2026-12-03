-- sys/safecast.lua
-- CRITICAL WARNING: Uncaught errors inside raw ffi.cast / ffi.offsetof during
-- JIT traces or C callbacks will hard-crash the host emulator process.
-- Always validate via pcall before returning raw FFI results.

local ffi = require("ffi")
local M = {}

function M.safecast(ctype, val)
    if val == nil then
        error("safecast - invalid value (nil)", 2)
    end

    -- warn: raw ffi.cast throwing inside a trace/callback will hard crash system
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

    -- warn: raw ffi.offsetof throwing inside a trace/callback will hard crash system
    local ok, offset = pcall(ffi.offsetof, ctype, name)
    if not ok then
        error("safeoffset - invalid field '" .. tostring(name) .. "' on " .. tostring(ctype), 2)
    end

    return offset
end

expose_globals(M)

return M
