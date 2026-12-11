-- sys/filetime.lua (L1)
local ffi = require("ffi")
local M = {}

if ffi.os == "Windows" then
    pcall(ffi.cdef, [[
        typedef struct {
            uint32_t dwLowDateTime;
            uint32_t dwHighDateTime;
        } FILETIME;
        typedef struct {
            uint32_t dwFileAttributes;
            FILETIME ftCreationTime;
            FILETIME ftLastAccessTime;
            FILETIME ftLastWriteTime;
            uint32_t nFileSizeHigh;
            uint32_t nFileSizeLow;
        } WIN32_FILE_ATTRIBUTE_DATA;

        int GetFileAttributesExA(const char* lpFileName, int fInfoLevelId, void* lpFileInformation);
    ]])

    local info = ffi.new("WIN32_FILE_ATTRIBUTE_DATA")

    function M.get_file_timestamp(path)
        if ffi.C.GetFileAttributesExA(path, 0, info) == 0 then
            return 0ULL
        end

        local high = ffi.cast("uint64_t", info.ftLastWriteTime.dwHighDateTime)
        local low  = ffi.cast("uint64_t", info.ftLastWriteTime.dwLowDateTime)
        return (high * 0x100000000ULL) + low
    end
else
    if ffi.arch == "arm64" then
        pcall(ffi.cdef, [[
            struct stat {
                unsigned long st_dev;
                unsigned long st_ino;
                unsigned int  st_mode;
                unsigned int  st_nlink;
                unsigned int  st_uid;
                unsigned int  st_gid;
                unsigned long st_rdev;
                unsigned long __pad1;
                long          st_size;
                int           st_blksize;
                int           __pad2;
                long          st_blocks;
                long          st_atime;
                long          st_atime_nsec;
                long          st_mtime;
                long          st_mtime_nsec;
                long          st_ctime;
                long          st_ctime_nsec;
                unsigned int  __unused4;
                unsigned int  __unused5;
            };
            int stat(const char *path, struct stat *buf);
        ]])
    else
        pcall(ffi.cdef, [[
            struct stat {
                unsigned long st_dev;
                unsigned long st_ino;
                unsigned long st_nlink;
                unsigned int  st_mode;
                unsigned int  st_uid;
                unsigned int  st_gid;
                int           __pad0;
                unsigned long st_rdev;
                long          st_size;
                long          st_blksize;
                long          st_blocks;
                long          st_atime;
                long          st_atime_nsec;
                long          st_mtime;
                long          st_mtime_nsec;
                long          st_ctime;
                long          st_ctime_nsec;
            };
            int stat(const char *path, struct stat *buf);
        ]])
    end

    local stat_buf = ffi.new("struct stat")

    function M.get_file_timestamp(path)
        if ffi.C.stat(path, stat_buf) ~= 0 then
            return 0ULL
        end

        return ffi.cast("uint64_t", stat_buf.st_mtime) * 1000000000ULL
             + ffi.cast("uint64_t", stat_buf.st_mtime_nsec)
    end
end

expose_globals(M)

return M
