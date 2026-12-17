-- toolkit/print.lua (L2)
local M = {}

function M.printf(fmt, ...)
    print(string.format(tostring(fmt), ...))
end

function M.hexrow(cdata, rows, width)
    rows  = rows or 1
    width = width or 16

    for i = 0, (rows * width) - 1, width do
        local row = {}
        for j = 1, width do
            row[j] = string.format("%02X", cdata[i + j - 1])
        end
        print(table.concat(row, " "))
    end
end

function M.warnf(fmt, ...)
    local info = debug.getinfo(2, "Sl")
    local msg = string.format(tostring(fmt), ...)
    print(string.format("[%s:%d] %s", info.short_src, info.currentline, msg))
end

expose_globals(M)

return M
