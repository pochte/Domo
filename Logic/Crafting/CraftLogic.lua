-- CRAFT LOGIC (initial, extensible)
-- Craft Record: player performs one synthesis; Domo notes it succeeded.
-- Start Craft: repeats via /lastsynth until materials fail or stop.
-- Does nothing while inactive.

craft_recording = false
craft_running = false
craft_recipe = craft_recipe or nil
local last_synth = 0
local synth_busy_until = 0

function Craft_Record_Toggle()
    if craft_running then
        craft_running = false
    end
    craft_recording = not craft_recording
    if craft_recording then
        craft_recipe = nil
        windower.add_to_chat(2, '[Domo] Craft Record ON — complete one synthesis manually.')
    else
        windower.add_to_chat(2, '[Domo] Craft Record OFF'
            .. (craft_recipe and ' (recipe kept).' or '.'))
    end
end

function Craft_Start_Toggle()
    if craft_running then
        Craft_Stop()
        windower.add_to_chat(2, '[Domo] Craft stopped.')
        return
    end
    if not craft_recipe then
        windower.add_to_chat(167, '[Domo] No recorded recipe. Use Craft Record first.')
        return
    end
    craft_recording = false
    craft_running = true
    last_synth = 0
    windower.add_to_chat(2, '[Domo] Craft started — /lastsynth until materials run out or you stop.')
end

function Craft_Stop()
    craft_running = false
    craft_recording = false
end

local function Note_Fail(reason)
    if craft_running then
        craft_running = false
        windower.add_to_chat(167, '[Domo] Craft stopped — ' .. tostring(reason))
    end
end

windower.register_event('incoming text', function(original)
    if not original then return end
    local low = original:lower()

    if craft_recording and (low:find('synthesi', 1, true) or low:find('you synthesize', 1, true)) then
        craft_recipe = {
            note = original,
            ts = os.time(),
        }
        craft_recording = false
        windower.add_to_chat(2, '[Domo] Recipe recorded. Use Start Craft to repeat.')
        return
    end

    if not craft_running then return end

    if low:find('you synthesize', 1, true) or low:find('synthesizes an?', 1, true)
        or low:find('successful', 1, true) and low:find('synth', 1, true) then
        synth_busy_until = os.clock() + 4
        return
    end

    if low:find('you lost', 1, true) and low:find('synth', 1, true) then
        synth_busy_until = os.clock() + 4
        return
    end

    if low:find('not have the necessary', 1, true)
        or low:find('you cannot', 1, true) and low:find('synth', 1, true)
        or low:find('unable to', 1, true)
        or low:find('lack the required', 1, true)
        or low:find('you need a', 1, true) and low:find('crystal', 1, true)
    then
        Note_Fail('materials / crystal / cannot synthesize')
    end
end)

windower.register_event('zone change', function()
    Craft_Stop()
end)

function Craft_Tick()
    if not craft_running or not craft_recipe then return end
    if isCasting or (isBusy or 0) > 0 then return end
    if os.clock() < (synth_busy_until or 0) then return end
    if os.clock() - (last_synth or 0) < 6 then return end
    last_synth = os.clock()
    synth_busy_until = os.clock() + 5
    windower.send_command('input /lastsynth')
end
