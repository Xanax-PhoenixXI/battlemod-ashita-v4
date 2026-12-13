--[[
    Pure-Lua replacement for the 'lpack' C module (not shipped with Ashita v4).
    Implements pack.unpack(str, fmt, pos) -> next_pos, values...
    Supported (little-endian, lpack style):
        b = uint8   c = int8
        H = uint16  h = int16
        I = uint32  i = int32
        L = uint32  l = int32
        f = float   d = double
        A<n> = raw string of n bytes
]]

pack = pack or {}

local ffi = require('ffi')
local floor = math.floor

local function u8(s, p)  return s:byte(p) or 0 end
local function u16(s, p) local a, b = s:byte(p, p + 1); return (a or 0) + (b or 0) * 0x100 end
local function u32(s, p)
    local a, b, c, d = s:byte(p, p + 3)
    return (a or 0) + (b or 0) * 0x100 + (c or 0) * 0x10000 + (d or 0) * 0x1000000
end

local fbuf = ffi.new('uint8_t[8]')

local function read_float(s, p, n, ctype)
    for k = 0, n - 1 do fbuf[k] = s:byte(p + k) or 0 end
    return ffi.cast(ctype, fbuf)[0]
end

function pack.unpack(str, fmt, pos)
    pos = pos or 1
    local out = {}
    local i, n = 1, #fmt
    while i <= n do
        local c = fmt:sub(i, i)
        i = i + 1
        local count = fmt:match('^%d+', i)
        if count then i = i + #count; count = tonumber(count) end

        if c == 'A' then
            local len = count or 1
            out[#out + 1] = str:sub(pos, pos + len - 1)
            pos = pos + len
        elseif c ~= '<' and c ~= '>' and c ~= '=' and c ~= ' ' then
            for _ = 1, (count or 1) do
                local v
                if c == 'b' then v = u8(str, pos); pos = pos + 1
                elseif c == 'c' then v = u8(str, pos); if v >= 0x80 then v = v - 0x100 end; pos = pos + 1
                elseif c == 'H' then v = u16(str, pos); pos = pos + 2
                elseif c == 'h' then v = u16(str, pos); if v >= 0x8000 then v = v - 0x10000 end; pos = pos + 2
                elseif c == 'I' or c == 'L' then v = u32(str, pos); pos = pos + 4
                elseif c == 'i' or c == 'l' then v = u32(str, pos); if v >= 0x80000000 then v = v - 0x100000000 end; pos = pos + 4
                elseif c == 'f' then v = tonumber(read_float(str, pos, 4, 'float*')); pos = pos + 4
                elseif c == 'd' then v = tonumber(read_float(str, pos, 8, 'double*')); pos = pos + 8
                else
                    error('pack.unpack: unsupported format character ' .. c)
                end
                out[#out + 1] = v
            end
        end
    end
    return pos, unpack(out)
end

string.unpack = function(str, fmt, pos)
    fmt = string.gsub(fmt, '[CqB]', 'b')
    return select(2, pack.unpack(str, fmt, pos))
end

return pack
