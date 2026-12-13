--[[
    Windower 4 -> Ashita v4 compatibility shim (rewritten for Ashita v4).

    The original shim in this repository targeted Ashita v3 (ashita.register_event,
    AshitaCore:GetDataManager(), _addon.path, lpack, ashita.timer, ...), none of
    which exist in Ashita v4. This version maps the subset of the Windower API
    used by Battlemod onto the Ashita v4 API.

    Must be the first require in the addon's main file.
]]

debugging = debugging or false

local bit = require('bit')
local ffi = require('ffi')

----------------------------------------------------------------------------------------------------
-- Paths
----------------------------------------------------------------------------------------------------
local function normalize_dir(p)
    p = tostring(p or ''):gsub('/', '\\'):gsub('\\+$', '')
    return p .. '\\'
end

local ADDON_PATH = normalize_dir(addon and addon.path or '.')

-- Windower-style addon metadata table (battlemod fills in name/version/commands later).
_addon = _addon or {}
_addon.path = ADDON_PATH
_addon.language = _addon.language or 'english'

----------------------------------------------------------------------------------------------------
-- require() redirection to the bundled Windower libraries
----------------------------------------------------------------------------------------------------
local _lua_require = require

local _windower_libs = {
    ['actions'] = 1, ['chat'] = 1, ['chat.chars'] = 1, ['chat.colors'] = 1,
    ['chat.controls'] = 1, ['chat.icons'] = 1, ['config'] = 1, ['files'] = 1,
    ['functions'] = 1, ['json'] = 1, ['lists'] = 1, ['logger'] = 1, ['maths'] = 1,
    ['pack'] = 1, ['resources'] = 1, ['sets'] = 1, ['strings'] = 1, ['tables'] = 1,
    ['xml'] = 1,
}

require = function(module)
    module = module:gsub('\\', '.'):gsub('/', '.')
    if _windower_libs[module] == 1 then
        return _lua_require('windower.' .. module)
    end
    return _lua_require(module)
end

----------------------------------------------------------------------------------------------------
-- windower base table
----------------------------------------------------------------------------------------------------
windower = windower or {}
windower.addon_path    = ADDON_PATH
windower.windower_path = ADDON_PATH .. 'windower\\'

-- Simple Windower wildcard match (* and ?), needed by strings.lua at load time.
windower.wc_match = function(str, pattern)
    if str == nil or pattern == nil then return false end
    local p = '^' .. pattern:gsub('[%^%$%(%)%%%.%[%]%+%-]', '%%%0'):gsub('%*', '.*'):gsub('%?', '.') .. '$'
    return str:match(p) ~= nil
end

windower.debug = function(s) if debugging then print('[battlemod] DEBUG: ' .. tostring(s)) end end
windower.error = function(s) print('[battlemod] ERROR: ' .. tostring(s)) end
windower.to_shift_jis   = function(s) return s end
windower.from_shift_jis = function(s) return s end

----------------------------------------------------------------------------------------------------
-- Scheduler (replaces Windower coroutine.schedule / coroutine.sleep)
----------------------------------------------------------------------------------------------------
local clock = os.clock
local managed = setmetatable({}, { __mode = 'k' })   -- coroutines owned by this scheduler
local queue = {}                                      -- { t = wake_time, co = coroutine, args = {} }
local v4_sleep = coroutine.sleep                      -- Ashita v4's native sleep (if any)

local function resume(co, ...)
    local ok, err = coroutine.resume(co, ...)
    if not ok then windower.error(tostring(err)) end
end

coroutine.schedule = function(fn, time)
    local co = coroutine.create(fn)
    managed[co] = true
    table.insert(queue, { t = clock() + (tonumber(time) or 0), co = co })
    return co
end

coroutine.sleep = function(time)
    local co = coroutine.running()
    if co and managed[co] then
        table.insert(queue, { t = clock() + (tonumber(time) or 0), co = co })
        return coroutine.yield()
    elseif v4_sleep then
        return v4_sleep(time)
    end
end

coroutine.close = function(co)
    for i = #queue, 1, -1 do
        if queue[i].co == co then table.remove(queue, i) end
    end
end

local function run_managed(fn, ...)
    local co = coroutine.create(fn)
    managed[co] = true
    resume(co, ...)
end

local function process_queue()
    if #queue == 0 then return end
    local now = clock()
    local due = {}
    for i = #queue, 1, -1 do
        if queue[i].t <= now then
            table.insert(due, 1, queue[i])
            table.remove(queue, i)
        end
    end
    for _, item in ipairs(due) do
        if coroutine.status(item.co) == 'suspended' then
            resume(item.co)
        end
    end
end

----------------------------------------------------------------------------------------------------
-- Load the core Windower libraries now that require/wc_match/scheduler are available
----------------------------------------------------------------------------------------------------
require('tables')
require('strings')
require('functions')
require('sets')
require('pack')

----------------------------------------------------------------------------------------------------
-- Memory helpers (Ashita v4)
----------------------------------------------------------------------------------------------------
local function mm()     return AshitaCore:GetMemoryManager() end
local function ent()    return mm():GetEntity() end
local function party()  return mm():GetParty() end
local function player() return mm():GetPlayer() end

local jobs_short = {
    [0] = 'NONE', 'WAR', 'MNK', 'WHM', 'BLM', 'RDM', 'THF', 'PLD', 'DRK', 'BST', 'BRD', 'RNG',
    'SAM', 'NIN', 'DRG', 'SMN', 'BLU', 'COR', 'PUP', 'DNC', 'SCH', 'GEO', 'RUN',
}

local function is_logged_in()
    local ok, res = pcall(function()
        local p = party()
        return p:GetMemberIsActive(0) ~= 0 and p:GetMemberServerId(0) ~= 0
    end)
    return ok and res or false
end

local function self_name()
    local ok, n = pcall(function() return party():GetMemberName(0) end)
    return ok and n or ''
end

local function map_entity(index)
    if type(index) ~= 'number' or index < 0 or index > 2303 then return nil end
    local e = ent()
    local id = e:GetServerId(index)
    if id == nil or id == 0 then return nil end

    local flags = e:GetSpawnFlags(index) or 0
    local res = {}
    res.id           = id
    res.index        = index
    res.name         = e:GetName(index) or ''
    res.hpp          = e:GetHPPercent(index)
    res.status       = e:GetStatus(index)
    res.race         = e:GetRace(index)
    res.spawn_type   = flags
    res.is_npc       = bit.band(flags, 0x01) == 0
    res.in_party     = bit.band(flags, 0x04) ~= 0
    res.in_alliance  = bit.band(flags, 0x08) ~= 0
    res.claim_id     = bit.band(e:GetClaimStatus(index) or 0, 0x00FFFFFF)
    local pet        = e:GetPetTargetIndex(index)
    res.pet_index    = (pet and pet ~= 0) and pet or nil
    res.fellow_index = nil
    res.charmed      = false
    return res
end

-- server id -> entity index cache (cleared on zone)
local id_cache = {}
local miss_cache = {}

local function find_index_by_id(id)
    if type(id) ~= 'number' or id == 0 then return nil end
    local e = ent()

    -- NPCs / mobs / pets: the low 12 bits of the server id are the entity index.
    if id >= 0x01000000 then
        local idx = bit.band(id, 0x0FFF)
        if idx <= 2303 and e:GetServerId(idx) == id then return idx end
    end

    local idx = id_cache[id]
    if idx and e:GetServerId(idx) == id then return idx end
    id_cache[id] = nil

    -- Party / alliance members
    local p = party()
    for i = 0, 17 do
        if p:GetMemberIsActive(i) ~= 0 and p:GetMemberServerId(i) == id then
            local t = p:GetMemberTargetIndex(i)
            if t and t ~= 0 and e:GetServerId(t) == id then
                id_cache[id] = t
                return t
            end
        end
    end

    -- Full scan as a last resort (rate-limited per id).
    local now = clock()
    if miss_cache[id] and now - miss_cache[id] < 2 then return nil end
    for i = 0, 2303 do
        if e:GetServerId(i) == id then
            id_cache[id] = i
            miss_cache[id] = nil
            return i
        end
    end
    miss_cache[id] = now
    return nil
end

----------------------------------------------------------------------------------------------------
-- windower.ffxi
----------------------------------------------------------------------------------------------------
windower.ffxi = windower.ffxi or {}

windower.ffxi.get_info = function()
    local zone = 0
    pcall(function() zone = party():GetMemberZone(0) end)
    return {
        zone = zone,
        logged_in = is_logged_in(),
        menu_open = false,
        chat_open = false,
        language = 'en',
        server = 0,
        mog_house = false,
    }
end

windower.ffxi.get_mob_by_index = function(index) return map_entity(index) end

windower.ffxi.get_mob_by_id = function(id)
    local idx = find_index_by_id(id)
    return idx and map_entity(idx) or nil
end

windower.ffxi.get_mob_by_target = function(target)
    local t = (tostring(target or ''):match('<?(%a+)>?') or ''):lower()
    local idx
    if t == 'me' then
        idx = party():GetMemberTargetIndex(0)
    elseif t == 't' or t == 'st' or t == 'bt' then
        local tgt = mm():GetTarget()
        idx = tgt:GetTargetIndex(0)
        if t == 'st' then idx = tgt:GetTargetIndex(1) end
    elseif t == 'pet' then
        local me = party():GetMemberTargetIndex(0)
        idx = ent():GetPetTargetIndex(me)
    end
    if not idx or idx == 0 then return nil end
    return map_entity(idx)
end

windower.ffxi.get_player = function()
    if not is_logged_in() then return nil end
    local p, pl = party(), player()
    local index = p:GetMemberTargetIndex(0)

    local buffs = {}
    local ok, raw = pcall(function() return pl:GetBuffs() end)
    if ok and type(raw) == 'table' then
        for _, b in pairs(raw) do
            if type(b) == 'number' and b ~= -1 and b ~= 255 and b ~= 0 then buffs[#buffs + 1] = b end
        end
    end

    local main, sub = pl:GetMainJob(), pl:GetSubJob()
    local status = 0
    pcall(function() status = ent():GetStatus(index) end)

    return {
        id = p:GetMemberServerId(0),
        index = index,
        name = p:GetMemberName(0),
        main_job = jobs_short[main] or 'NONE',
        main_job_id = main,
        main_job_level = pl:GetMainJobLevel(),
        sub_job = jobs_short[sub] or 'NONE',
        sub_job_id = sub,
        sub_job_level = pl:GetSubJobLevel(),
        buffs = buffs,
        status = status,
        in_combat = (status == 1 or status == 3),
        vitals = {
            hp = p:GetMemberHP(0), mp = p:GetMemberMP(0), tp = p:GetMemberTP(0),
            hpp = p:GetMemberHPPercent(0), mpp = p:GetMemberMPPercent(0),
        },
        skills = {}, jobs = {}, merits = {}, job_points = {},
    }
end

-- get_party is called many times per action packet; cache it briefly.
local party_cache, party_cache_time = nil, -1

windower.ffxi.get_party = function()
    local now = clock()
    if party_cache and now - party_cache_time < 0.25 then return party_cache end

    local res = {}
    local ok = pcall(function()
        local p, e = party(), ent()
        local my_zone = p:GetMemberZone(0)
        local prefixes = { [0] = 'p', [1] = 'a1', [2] = 'a2' }
        for i = 0, 17 do
            if p:GetMemberIsActive(i) ~= 0 then
                local key = prefixes[math.floor(i / 6)] .. (i % 6)
                local sid = p:GetMemberServerId(i)
                local member = { name = p:GetMemberName(i), id = sid, zone = p:GetMemberZone(i) }
                local idx = p:GetMemberTargetIndex(i)
                if idx and idx ~= 0 and member.zone == my_zone and e:GetServerId(idx) == sid then
                    member.mob = map_entity(idx)
                end
                res[key] = member
            end
        end
    end)
    if not ok then res = {} end
    party_cache, party_cache_time = res, now
    return res
end

----------------------------------------------------------------------------------------------------
-- Chat / commands
----------------------------------------------------------------------------------------------------
windower.add_to_chat = function(mode, text)
    AshitaCore:GetChatManager():AddChatMessage(tonumber(mode) or 1, false, tostring(text))
end

windower.console = windower.console or {}
windower.console.write = function(text) print(text) end

windower.send_command = function(command)
    if command == nil or #command == 0 then return end
    for part in command:gmatch('[^;]+') do
        local cmd = part:gsub('^%s+', ''):gsub('%s+$', ''):gsub('^@', '')
        local sub, name = cmd:match('^lua%s+(%a+)%s+(%S+)')
        if sub == 'u' or sub == 'unload' then
            AshitaCore:GetChatManager():QueueCommand(1, '/addon unload ' .. name)
        elseif sub == 'r' or sub == 'reload' then
            AshitaCore:GetChatManager():QueueCommand(1, '/addon reload ' .. name)
        elseif cmd:match('^input%s+') then
            AshitaCore:GetChatManager():QueueCommand(1, (cmd:gsub('^input%s+', '')))
        elseif #cmd > 0 then
            AshitaCore:GetChatManager():QueueCommand(1, cmd)
        end
    end
end

windower.chat = windower.chat or {}
windower.chat.input = function(text) AshitaCore:GetChatManager():QueueCommand(1, text) end

----------------------------------------------------------------------------------------------------
-- File system
----------------------------------------------------------------------------------------------------
local function path_exists(path)
    if ashita and ashita.fs and ashita.fs.exists then
        local ok, r = pcall(ashita.fs.exists, path)
        if ok then return r and true or false end
    end
    local p = path:gsub('[\\/]+$', '')
    local ok = os.rename(p, p)
    return ok and true or false
end

windower.file_exists = function(path) return path_exists(path) end
windower.dir_exists  = function(path) return path_exists(path) end

windower.create_dir = function(path)
    if ashita and ashita.fs and ashita.fs.create_dir then
        local ok, r = pcall(ashita.fs.create_dir, path)
        if ok and path_exists(path) then return true end
    end
    os.execute('mkdir "' .. path:gsub('[\\/]+$', '') .. '"')
    return path_exists(path)
end

windower.get_dir = function(path)
    local res = {}
    if ashita and ashita.fs and ashita.fs.get_directory then
        local ok, r = pcall(ashita.fs.get_directory, path)
        if ok and type(r) == 'table' then
            for _, v in pairs(r) do res[#res + 1] = v end
            if #res > 0 then return res end
        end
    end
    local h = io.popen('dir /b "' .. path:gsub('/', '\\'):gsub('\\+$', '') .. '" 2>nul')
    if h then
        for line in h:lines() do res[#res + 1] = line end
        h:close()
    end
    return res
end

----------------------------------------------------------------------------------------------------
-- Action packet parser (0x028), FFXI little-endian bit order
----------------------------------------------------------------------------------------------------
local function read_bits(data, offset, count)
    local value, mult = 0, 1
    for i = 0, count - 1 do
        local p = offset + i
        local byte = data:byte(math.floor(p / 8) + 1) or 0
        if bit.band(byte, bit.lshift(1, p % 8)) ~= 0 then value = value + mult end
        mult = mult * 2
    end
    return value
end

windower.packets = windower.packets or {}

windower.packets.parse_action = function(packet)
    local res = {}
    if packet:byte(1) ~= 0x28 then return res end
    res.size         = read_bits(packet, 32, 8)
    res.actor_id     = read_bits(packet, 40, 32)
    res.target_count = read_bits(packet, 72, 10)
    res.category     = read_bits(packet, 82, 4)
    res.param        = read_bits(packet, 86, 16)
    res.unknown      = read_bits(packet, 102, 16)
    res.recast       = read_bits(packet, 118, 32)
    res.targets      = {}

    local offset = 150
    for _ = 1, res.target_count do
        local target = {}
        target.id = read_bits(packet, offset, 32)
        target.action_count = read_bits(packet, offset + 32, 4)
        target.actions = {}
        offset = offset + 36
        for _ = 1, target.action_count do
            local a = {}
            a.reaction  = read_bits(packet, offset, 5)
            a.animation = read_bits(packet, offset + 5, 12)
            a.effect    = read_bits(packet, offset + 17, 4)
            a.stagger   = read_bits(packet, offset + 21, 3)
            a.knockback = read_bits(packet, offset + 24, 3)
            a.param     = read_bits(packet, offset + 27, 17)
            a.message   = read_bits(packet, offset + 44, 10)
            a.unknown   = read_bits(packet, offset + 54, 31)
            a.has_add_effect = read_bits(packet, offset + 85, 1) == 1
            offset = offset + 86
            if a.has_add_effect then
                a.add_effect_animation = read_bits(packet, offset, 6)
                a.add_effect_effect    = read_bits(packet, offset + 6, 4)
                a.add_effect_param     = read_bits(packet, offset + 10, 17)
                a.add_effect_message   = read_bits(packet, offset + 27, 10)
                offset = offset + 37
            end
            a.has_spike_effect = read_bits(packet, offset, 1) == 1
            offset = offset + 1
            if a.has_spike_effect then
                a.spike_effect_animation = read_bits(packet, offset, 6)
                a.spike_effect_effect    = read_bits(packet, offset + 6, 4)
                a.spike_effect_param     = read_bits(packet, offset + 10, 14)
                a.spike_effect_message   = read_bits(packet, offset + 24, 10)
                offset = offset + 34
            end
            table.insert(target.actions, a)
        end
        table.insert(res.targets, target)
    end
    return res
end

----------------------------------------------------------------------------------------------------
-- Events
----------------------------------------------------------------------------------------------------
local handlers = {}        -- event name -> list of { id, fn }
local next_handler_id = 0

local function list(event)
    handlers[event] = handlers[event] or {}
    return handlers[event]
end

windower.register_event = function(...)
    local args = { ... }
    local fn = args[#args]
    if type(fn) ~= 'function' then return nil end
    next_handler_id = next_handler_id + 1
    for i = 1, #args - 1 do
        table.insert(list(args[i]), { id = next_handler_id, fn = fn })
    end
    return next_handler_id
end

windower.unregister_event = function(...)
    for _, id in ipairs({ ... }) do
        for _, l in pairs(handlers) do
            for i = #l, 1, -1 do
                if l[i].id == id then table.remove(l, i) end
            end
        end
    end
end

local function fire(event, ...)
    for _, h in ipairs(list(event)) do
        run_managed(h.fn, ...)
    end
end

local function call_handlers(event, ...)
    local results = {}
    for _, h in ipairs(list(event)) do
        local r = { pcall(h.fn, ...) }
        if not r[1] then
            windower.error(event .. ': ' .. tostring(r[2]))
        else
            table.insert(results, { r[2], r[3] })
        end
    end
    return results
end

-- load / unload
ashita.events.register('load', 'bm_shim_load', function()
    fire('load')
end)

ashita.events.register('unload', 'bm_shim_unload', function()
    for _, h in ipairs(list('unload')) do pcall(h.fn) end
end)

-- login / logout detection + scheduler tick
local was_logged_in = is_logged_in()
local last_poll = 0

ashita.events.register('d3d_present', 'bm_shim_present', function()
    process_queue()
    local now = clock()
    if now - last_poll >= 1 then
        last_poll = now
        local li = is_logged_in()
        if li and not was_logged_in then
            was_logged_in = true
            fire('login', self_name())
        elseif not li and was_logged_in then
            was_logged_in = false
            fire('logout', '')
        end
    end
end)

-- addon command
local function split_args(str)
    local out = {}
    local i = 1
    while i <= #str do
        local c = str:sub(i, i)
        if c:match('%s') then
            i = i + 1
        elseif c == '"' or c == "'" then
            local j = str:find(c, i + 1, true) or (#str + 1)
            out[#out + 1] = str:sub(i + 1, j - 1)
            i = j + 1
        else
            local j = str:find('%s', i) or (#str + 1)
            out[#out + 1] = str:sub(i, j - 1)
            i = j
        end
    end
    return out
end

ashita.events.register('command', 'bm_shim_command', function(e)
    local args = split_args(e.command or '')
    if #args == 0 then return end
    local prefix = args[1]:lower():gsub('^/+', '')
    local cmds = _addon.commands or {}
    local match = false
    for _, c in pairs(cmds) do
        if c:lower() == prefix then match = true break end
    end
    if not match then return end
    e.blocked = true
    table.remove(args, 1)
    call_handlers('addon command', unpack(args))
end)

-- incoming text
ashita.events.register('text_in', 'bm_shim_text_in', function(e)
    if #list('incoming text') == 0 then return end
    local original = e.message
    local modified = (e.message_modified ~= nil and e.message_modified ~= '') and e.message_modified or original
    local mode = e.mode
    local mode_mod = e.mode_modified or mode
    local blocked = e.blocked

    for _, h in ipairs(list('incoming text')) do
        local ok, r1, r2 = pcall(h.fn, original, modified, mode, mode_mod, blocked)
        if not ok then
            windower.error('incoming text: ' .. tostring(r1))
        else
            if r1 == true then
                blocked = true
            elseif type(r1) == 'string' then
                modified = r1
                if type(r2) == 'number' then mode_mod = r2 end
            elseif type(r1) == 'number' then
                mode_mod = r1
                if type(r2) == 'string' then modified = r2 end
            end
        end
    end

    if blocked then
        e.blocked = true
        return
    end
    if modified ~= original then e.message_modified = modified end
    if mode_mod ~= mode then e.mode_modified = mode_mod end
end)

-- packets
local function handle_packet(event, e)
    if #list(event) == 0 then return end
    local id = e.id
    local original = e.data
    local modified = e.data_modified or original
    local blocked = e.blocked
    local changed = false

    if event == 'incoming chunk' and (id == 0x00A or id == 0x00B) then
        id_cache, miss_cache = {}, {}
        party_cache = nil
    end

    for _, h in ipairs(list(event)) do
        local ok, r = pcall(h.fn, id, original, modified, e.injected, blocked)
        if not ok then
            windower.error(event .. ' 0x' .. string.format('%03X', id) .. ': ' .. tostring(r))
        elseif r == true then
            blocked = true
        elseif type(r) == 'string' then
            modified = r
            changed = true
        end
    end

    if blocked then
        e.blocked = true
    elseif changed then
        e.data_modified = modified
    end
end

ashita.events.register('packet_in', 'bm_shim_packet_in', function(e) handle_packet('incoming chunk', e) end)
ashita.events.register('packet_out', 'bm_shim_packet_out', function(e) handle_packet('outgoing chunk', e) end)

return windower
