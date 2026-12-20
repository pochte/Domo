                 --
-- CU_core  -  shared helpers for the Cleanup family
-- Loaded first by Logic/Misc/Cleanup/CleanupLogic.lua. The other CU_* files plug in
-- through the CU table: CU.commands (//domo trash/sell/trade/mimic), CU.on_tick,
-- and CU.on_reload (list files).
                 --
CU = CU or {}
CU.commands  = {}   -- [command name] = function(args, sub)
CU.on_tick   = {}   -- functions run by Cleanup_Tick, in load order
CU.on_reload = {}   -- functions run by Cleanup_Reload_Lists
local function Say(msg)
    windower.add_to_chat(2, '[Domo] ' .. tostring(msg))
end
local function Lower(s)
    return string.lower(tostring(s or ''))
end
local function Zone_Id()
    local info = windower.ffxi.get_info()
    return info and info.zone or nil
end
local function Idle_And_Free()
    if isCasting or (isBusy or 0) > 0 then return false end
    local info = windower.ffxi.get_info()
    if not info or not info.logged_in or info.mog_house then
        return false
    end
    -- chat_open intentionally NOT checked: blocks chest/auto-trash too often.
    local player = windower.ffxi.get_player()
    if not player or player.status ~= 0 then return false end
    return true
end
local function Item_Name(id)
    if not id or not res or not res.items or not res.items[id] then
        return nil
    end
    return res.items[id].en or res.items[id].enl
end
local function Find_Inventory_Matches(name_set)
    local hits = {}
    local inv = windower.ffxi.get_items(0)
    if not inv then return hits end
    for index = 1, (inv.max or 80) do
        local it = inv[index]
        if it and it.id and it.id ~= 0 and (it.status or 0) == 0 then
            local name = Item_Name(it.id)
            if name and name_set[Lower(name)] then
                hits[#hits + 1] = {
                    index = index,
                    id = it.id,
                    count = it.count or 1,
                    name = name,
                }
            end
        end
    end
    return hits
end
local function Inventory_Count_By_Id(id)
    local total = 0
    local inv = windower.ffxi.get_items(0)
    if not inv then return total end
    for index = 1, (inv.max or 80) do
        local it = inv[index]
        if it and it.id == id and (it.status or 0) == 0 then
            total = total + (it.count or 1)
        end
    end
    return total
end
local function Has_Item_Named(want)
    return #Find_Inventory_Matches({
        [Lower(want)] = true,
    }) > 0
end
local function Load_List_File(rel, dest, set)
    for k in pairs(set) do set[k] = nil end
    for i = #dest, 1, -1 do dest[i] = nil end
    local path = windower.addon_path .. rel
    local ok, data = pcall(dofile, path)
    if ok and type(data) == 'table' then
        for _, name in ipairs(data) do
            if type(name) == 'string' and name ~= '' then
                dest[#dest + 1] = name
                set[Lower(name)] = true
            end
        end
    end
end
local function Save_List_File(rel, list)
    local path = windower.addon_path .. rel
    local f = io.open(path, 'w')
    if not f then
        Say('Could not write ' .. rel)
        return false
    end
    f:write('-- Auto-managed by Domo. Prefer //domo trash/sell add|remove\n')
    f:write('return {\n')
    for _, name in ipairs(list) do
        f:write(string.format('    %q,\n', name))
    end
    f:write('}\n')
    f:close()
    return true
end
function Cleanup_Reload_Lists()
    for _, fn in ipairs(CU.on_reload) do
        pcall(fn)
    end
end
local CITY_ZONES = {
    [230] = true, [231] = true, [232] = true,
    [234] = true, [235] = true, [236] = true,
    [237] = true, [238] = true, [239] = true,
    [240] = true, [241] = true, [242] = true,
    [243] = true, [244] = true, [245] = true,
    [246] = true, [247] = true, [248] = true,
    [249] = true, [250] = true, [252] = true,
    [26] = true, [48] = true, [50] = true, [53] = true,
    [256] = true, [257] = true,
    [280] = true, -- Mog Garden
}
function Cleanup_In_City()
    local z = Zone_Id()
    return z ~= nil and CITY_ZONES[z] == true
end
local function Cleanup_Parse_Item_Name(args, start_i)
    start_i = start_i or 1
    local parts = {}
    for i = start_i, #(args or {}) do
        parts[#parts + 1] = args[i]
    end
    local name = table.concat(parts, ' ')
    name = tostring(name or ''):match('^%s*(.-)%s*$') or ''
    name = name:gsub('^"(.*)"$', '%1')
    name = name:gsub("^'(.*)'$", '%1')
    name = name:match('^%s*(.-)%s*$') or ''
    if windower.convert_auto_trans then
        name = windower.convert_auto_trans(name) or name
    end
    return name
end
CU.Say, CU.Lower, CU.Zone_Id = Say, Lower, Zone_Id
CU.Idle_And_Free, CU.Item_Name = Idle_And_Free, Item_Name
CU.Find_Inventory_Matches = Find_Inventory_Matches
CU.Inventory_Count_By_Id, CU.Has_Item_Named = Inventory_Count_By_Id, Has_Item_Named
CU.Load_List_File, CU.Save_List_File = Load_List_File, Save_List_File
CU.Parse_Item_Name = Cleanup_Parse_Item_Name
CU.CITY_ZONES = CITY_ZONES
-- One bad module must not stop the others; show each error at most every 30 s.
local last_error_at = {}
function CU.Report_Error(where, err)
    local key = tostring(where) .. tostring(err)
    local now = os.clock()
    if now - (last_error_at[key] or -999) < 30 then return end
    last_error_at[key] = now
    Say('Cleanup error (' .. tostring(where) .. '): ' .. tostring(err))
end
function Cleanup_Tick()
    for i, fn in ipairs(CU.on_tick) do
        local ok, err = pcall(fn)
        if not ok then CU.Report_Error('tick ' .. i, err) end
    end
end
-- //domo trash | sell | trade | mimic are handled by their own CU_* files.
function Cleanup_Command(cmd, args)
    cmd = Lower(cmd or '')
    local handler = CU.commands[cmd]
    if handler then
        handler(args, Lower((args or {})[1] or ''))
        return true
    elseif cmd == 'cleanup' then
        Say('Cleanup is UI-only. Use the Cleanup tab buttons.')
        return true
    end
    return false
end
windower.register_event('load', function()
    Cleanup_Reload_Lists()
end)
