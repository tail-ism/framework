-- sys/time.lua (L1)
-- Stateless cross-platform high-resolution monotonic timer.
-- Exposes: now_sec(), now_ms(), now_us()

local ffi = require("ffi")
local M = {}

if ffi.os == "Windows" then
    pcall(ffi.cdef, [[
        int QueryPerformanceCounter(int64_t *lpPerformanceCount);
        int QueryPerformanceFrequency(int64_t *lpFrequency);
        uint64_t GetTickCount64(void);
    ]])

    local freq = ffi.new("int64_t[1]")
    local counter = ffi.new("int64_t[1]")

    if ffi.C.QueryPerformanceFrequency(freq) ~= 0 and freq[0] > 0 then
        local inv_freq_sec = 1.0 / tonumber(freq[0])
        local inv_freq_ms  = 1000.0 / tonumber(freq[0])
        local inv_freq_us  = 1000000.0 / tonumber(freq[0])

        function M.now_sec()
            ffi.C.QueryPerformanceCounter(counter)
            return tonumber(counter[0]) * inv_freq_sec
        end

        function M.now_ms()
            ffi.C.QueryPerformanceCounter(counter)
            return tonumber(counter[0]) * inv_freq_ms
        end

        function M.now_us()
            ffi.C.QueryPerformanceCounter(counter)
            return tonumber(counter[0]) * inv_freq_us
        end
    else
        function M.now_sec()
            return tonumber(ffi.C.GetTickCount64()) * 0.001
        end

        function M.now_ms()
            return tonumber(ffi.C.GetTickCount64())
        end

        function M.now_us()
            return tonumber(ffi.C.GetTickCount64()) * 1000.0
        end
    end
else
    -- CLOCK_MONOTONIC: 1 on Linux, 6 on macOS/FreeBSD; CLOCK_REALTIME (0) works everywhere as fallback
    local CLOCK_MONOTONIC = (ffi.os == "Linux") and 1 or (ffi.os == "OSX" and 6 or 0)
    pcall(ffi.cdef, [[
        typedef struct {
            long tv_sec;
            long tv_nsec;
        } sys_timespec_t;
        int clock_gettime(int clk_id, sys_timespec_t *tp);
    ]])

    local ts = ffi.new("sys_timespec_t")
    if pcall(ffi.C.clock_gettime, CLOCK_MONOTONIC, ts) then
        function M.now_sec()
            ffi.C.clock_gettime(CLOCK_MONOTONIC, ts)
            return tonumber(ts.tv_sec) + tonumber(ts.tv_nsec) * 1e-9
        end

        function M.now_ms()
            ffi.C.clock_gettime(CLOCK_MONOTONIC, ts)
            return tonumber(ts.tv_sec) * 1e3 + tonumber(ts.tv_nsec) * 1e-6
        end

        function M.now_us()
            ffi.C.clock_gettime(CLOCK_MONOTONIC, ts)
            return tonumber(ts.tv_sec) * 1e6 + tonumber(ts.tv_nsec) * 1e-3
        end
    else
        M.now_sec = os.clock
        function M.now_ms() return os.clock() * 1e3 end
        function M.now_us() return os.clock() * 1e6 end
    end
end

expose_globals(M)

return M
