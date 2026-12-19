                 --
-- CU_sell  -  NPC sell list and Sell (queue) buttons
-- //domo sell ...   Sell list / Sell Trash queue.
                 --
local CU = CU
local Say, Lower = CU.Say, CU.Lower
local Item_Name, Find_Inventory_Matches = CU.Item_Name, CU.Find_Inventory_Matches
local Load_List_File, Save_List_File = CU.Load_List_File, CU.Save_List_File
local Parse_Item_Name = CU.Parse_Item_Name
local function Effective_Trash_Set() return CU.Effective_Trash_Set() end   -- from CU_trash
local sell_list = {}
local sell_set = {}
function Cleanup_Sell_Add(name)
    name = windower.convert_auto_trans and windower.convert_auto_trans(name) or name
    name = tostring(name or ''):match('^%s*(.-)%s*$') or ''
    if name == '' then return false end
    if sell_set[Lower(name)] then
        Say('Already in sell list: ' .. name)
        return false
    end
    sell_list[#sell_list + 1] = name
    sell_set[Lower(name)] = true
    Save_List_File('data/NpcSell.lua', sell_list)
    Say('Sell add: ' .. name)
    return true
end
function Cleanup_Sell_Remove(name)
    name = tostring(name or '')
    local l = Lower(name)
    local out = {}
    for _, n in ipairs(sell_list) do
        if Lower(n) ~= l then
            out[#out + 1] = n
        end
    end
    sell_list = out
    sell_set[l] = nil
    Save_List_File('data/NpcSell.lua', sell_list)
    Say('Sell remove: ' .. name)
end
function Cleanup_Sell_List()
    Say('Sell list (' .. #sell_list .. '):')
    for _, n in ipairs(sell_list) do Say('  ' .. n) end
end
CU.on_reload[#CU.on_reload + 1] = function()
    Load_List_File('data/NpcSell.lua', sell_list, sell_set)
end
-- SELL LOGIC
-- Existing NPC shop packet workflow.
local sales_que = {}
local function get_item_res(item)
    if not res or not res.items then return nil end
    local want = Lower(item)
    for _, v in pairs(res.items) do
        if v and (Lower(v.en) == want or Lower(v.enl or '') == want) then
            if not (v.flags and v.flags['No NPC Sale']) then
                return v
            end
        end
    end
    return nil
end
function Cleanup_Queue_Sell_List()
    sales_que = {}
    local n = 0
    for _, name in ipairs(sell_list) do
        local item = get_item_res(name)
        if item then
            sales_que[item.id] = true
            n = n + 1
        end
    end
    Say('Sell queue: ' .. n .. ' item type(s). Open an NPC shop to sell.')
    return n
end
function Cleanup_Queue_Sell_Trash()
    local hits = Find_Inventory_Matches(Effective_Trash_Set())
    if #hits == 0 then
        Say('No trash items in inventory.')
        return 0
    end
    local types, stacks, unsellable = 0, 0, 0
    for _, it in ipairs(hits) do
        local r = res and res.items and res.items[it.id]
        if r and not (r.flags and r.flags['No NPC Sale']) then
            if not sales_que[it.id] then
                sales_que[it.id] = true
                types = types + 1
            end
            stacks = stacks + 1
        else
            unsellable = unsellable + 1
        end
    end
    local msg = 'Sell Trash: ' .. stacks .. ' stack(s) queued (' ..
        types .. ' item type(s)). Open an NPC shop to sell.'
    if unsellable > 0 then
        msg = msg .. ' ' .. unsellable ..
            ' stack(s) cannot be sold - use Drop Trash.'
    end
    Say(msg)
    return stacks
end
-- NPC sales are sent in batches of 32 inventory slots (the largest burst that
-- has been seen to work), with a short pause between batches.
--
-- After the last batch Domo checks what is STILL in the bag. Anything the shop
-- did not take is sent again (smaller batches, slower); if the shop still refuses,
-- the leftovers go back into the sell queue so reopening the shop carries on.
local sell_job = nil
local SELL_BATCH_SIZE = 32
local SELL_BATCH_PAUSE = 0.5
local SELL_RETRY_BATCH = 16
local SELL_RETRY_PAUSE = 1.0
local SELL_SETTLE = 1.2       -- let the server catch up before checking what sold
local SELL_MAX_PASSES = 3
local function Current_Gil()
    local items = windower.ffxi.get_items()
    return items and tonumber(items.gil) or 0
end
local function Format_Gil(value)
    local text = tostring(math.floor(math.max(0, tonumber(value) or 0)))
    local out = text:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    return out:gsub('^,', '')
end
local function Finish_Sell_Job(job, unsold)
    if sell_job == job then sell_job = nil end
    unsold = unsold or {}
    -- Whatever the shop refused stays queued: reopen the shop to continue.
    for _, entry in ipairs(unsold) do
        sales_que[entry.id] = true
    end
    -- Allow the final gil update to settle before reading the wallet.
    coroutine.schedule(function()
        local earned = math.max(0, Current_Gil() - job.start_gil)
        local sold = math.max(0, job.total_slots - #unsold)
        Say('Sell complete. Total gil made: ' .. Format_Gil(earned) ..
            ' (' .. sold .. ' of ' .. job.total_slots .. ' stack(s) sold).')
        if #unsold > 0 then
            Say(#unsold .. ' stack(s) were not accepted by the shop. They are still queued: ' ..
                'close and reopen the shop to continue.')
        end
    end, 0.75)
end
local Send_Next_Sell_Batch
-- Runs once a pass has been fully sent: what is still in the bag did not sell.
local function Check_Sell_Job(job)
    if sell_job ~= job then return end
    local unsold = {}
    for _, entry in ipairs(job.items) do
        local item = windower.ffxi.get_items(0, entry.index)
        if item and item.id == entry.id and (item.status or 0) == 0 then
            unsold[#unsold + 1] = entry
        end
    end
    if #unsold == 0 then
        Finish_Sell_Job(job)
        return
    end
    local progress = job.last_unsold == nil or #unsold < job.last_unsold
    if job.pass < SELL_MAX_PASSES and progress then
        job.pass = job.pass + 1
        job.last_unsold = #unsold
        job.items = unsold
        job.next_index = 1
        job.batch = SELL_RETRY_BATCH
        job.pause = SELL_RETRY_PAUSE
        Say(#unsold .. ' stack(s) are still in your bag - sending them again (pass ' .. job.pass .. ').')
        Send_Next_Sell_Batch()
    else
        Finish_Sell_Job(job, unsold)
    end
end
Send_Next_Sell_Batch = function()
    local job = sell_job
    if not job then return end
    local batch = job.batch or SELL_BATCH_SIZE
    local sent = 0
    while job.next_index <= #job.items and sent < batch do
        local entry = job.items[job.next_index]
        job.next_index = job.next_index + 1
        -- Refresh each slot immediately before sending its sale request.
        local item = windower.ffxi.get_items(0, entry.index)
        if item and item.id == entry.id and (item.status or 0) == 0 then
            local count = item.count or 1
            windower.packets.inject_outgoing(
                0x084,
                string.char(
                    0x084, 0x06, 0, 0,
                    count % 256, math.floor(count / 256) % 256,
                    math.floor(count / 65536) % 256,
                    math.floor(count / 16777216) % 256,
                    entry.id % 256,
                    math.floor(entry.id / 256) % 256,
                    entry.index, 0
                )
            )
            windower.packets.inject_outgoing(
                0x085,
                string.char(0x085, 0x04, 0, 0, 1, 0, 0, 0)
            )
            sent = sent + 1
        end
    end
    if job.next_index <= #job.items then
        coroutine.schedule(function()
            if sell_job == job then Send_Next_Sell_Batch() end
        end, job.pause or SELL_BATCH_PAUSE)
    else
        coroutine.schedule(function()
            Check_Sell_Job(job)
        end, SELL_SETTLE)
    end
end
local function sell_all_items()
    if sell_job then return end
    local items = {}
    local total = 0
    local inv = windower.ffxi.get_items(0)
    if not inv then
        sales_que = {}
        Say('Could not read inventory for selling.')
        return
    end
    for index = 1, (inv.max or 80) do
        local item = inv[index]
        if item and item.id and sales_que[item.id] and (item.status or 0) == 0 then
            local name = Item_Name(item.id) or ('Item ' .. tostring(item.id))
            items[#items + 1] = {
                index = index,
                id = item.id,
                name = name,
            }
            total = total + (item.count or 1)
        end
    end
    sales_que = {}
    if #items == 0 then
        Say('No queued sell items found in inventory.')
        return
    end
    sell_job = {
        items = items,
        next_index = 1,
        start_gil = Current_Gil(),
        total_items = total,
        total_slots = #items,
        pass = 1,
    }
    Say('Selling ' .. total .. ' items across ' .. #items .. ' inventory slot(s)...')
    Send_Next_Sell_Batch()
end
windower.register_event('zone change', function()
    if sell_job then
        sell_job = nil
        Say('Zoned. Selling stopped.')
    end
end)
windower.register_event('incoming chunk', function(id, data)
    if id == 0x03C and next(sales_que) then
        sell_all_items()
        return
    end
end)
CU.commands.sell = function(args, sub)
    local name = Parse_Item_Name(args, 2)
    if sub == 'add' then
        if name == '' then
            print('//domo sell add "Item Name"')
        else
            Cleanup_Sell_Add(name)
        end
    elseif sub == 'remove' or sub == 'rem' then
        if name == '' then
            print('//domo sell remove "Item Name"')
        else
            Cleanup_Sell_Remove(name)
        end
    elseif sub == 'list' then
        Cleanup_Sell_List()
    elseif sub == 'queue' or sub == '' then
        Say('Use the Sell (queue) button in the Cleanup tab.')
    else
        Cleanup_Sell_Add(Parse_Item_Name(args, 1))
    end
    return true
end
