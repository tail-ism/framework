-- toolkit/aob.lua (L2)
-- Signature parsing and SIMD-accelerated Array-of-Bytes (AOB) memory scanning.
-- Supports hex strings ("A9 ?? $ 8D"), numeric byte tables, "?" / "??" wildcards, and "$" anchor offsets.

local ffi = require("ffi")
local M = {}

pcall(ffi.cdef, [[
    void *memchr(const void *s, int c, size_t n);
]])

local uint8_ptr = ffi.typeof("uint8_t *")

-- Normalizes a hex string or mixed table into { byte | false, ... } and returns (bytes, anchor_offset)
function M.flatten_aob(input)
    local list = (type(input) == "string") and { input } or input
    local bytes = {}
    local offset = 0

    for i = 1, #list do
        local v = list[i]

        if type(v) == "number" then
            assert(v >= 0 and v <= 0xFF, "flatten_aob - byte out of range: " .. tostring(v))
            bytes[#bytes + 1] = v

        elseif type(v) == "string" then
            for token in v:gmatch("%S+") do
                if token == "$" then
                    offset = #bytes

                elseif token == "?" or token == "??" then
                    bytes[#bytes + 1] = false

                else
                    local byte = tonumber(token, 16)
                    assert(byte ~= nil and byte >= 0 and byte <= 0xFF,
                        "flatten_aob - invalid hex token: '" .. token .. "'")
                    bytes[#bytes + 1] = byte
                end
            end
        else
            error("flatten_aob - unsupported entry type: " .. type(v), 2)
        end
    end

    return bytes, offset
end

-- Scans memory [start, stop] (inclusive) for pattern (table or hex string).
-- Returns: found (bool), matched_offset_from_start (number)
function M.aob_scan(mem, pattern, start, stop)
    local list, anchor = pattern, 0
    if type(pattern) == "string" then
        list, anchor = M.flatten_aob(pattern)
    end

    local pat_len = #list
    if pat_len == 0 then return true, 0 end

    local last_start = stop - pat_len + 1
    if last_start < start then return false, 0 end

    -- Extract only concrete (non-wildcard) byte offsets and values
    local check_offsets = {}
    local check_values  = {}
    local check_count   = 0

    for j = 1, pat_len do
        local v = list[j]
        if type(v) == "number" then
            check_count = check_count + 1
            check_offsets[check_count] = j - 1
            check_values[check_count]  = v
        end
    end

    -- Pattern is 100% wildcards and fits inside [start, stop]
    if check_count == 0 then
        return true, anchor
    end

    local base_ptr   = ffi.cast(uint8_ptr, mem)
    local first_off  = check_offsets[1]
    local first_byte = check_values[1]

    local cur = start + first_off
    local end_search = last_start + first_off

    while cur <= end_search do
        local found_ptr = ffi.C.memchr(base_ptr + cur, first_byte, (end_search - cur) + 1)
        if found_ptr == nil then
            return false, 0
        end

        local match_pos = tonumber(ffi.cast(uint8_ptr, found_ptr) - base_ptr)
        local candidate = match_pos - first_off

        local matched = true
        for k = 2, check_count do
            if base_ptr[candidate + check_offsets[k]] ~= check_values[k] then
                matched = false
                break
            end
        end

        if matched then
            return true, (candidate - start) + anchor
        end

        cur = match_pos + 1
    end

    return false, 0
end

expose_globals(M)

return M
