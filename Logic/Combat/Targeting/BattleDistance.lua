-- Logic/Misc/BattleDistance.lua
-- Single-file per-job Battle Distance store backed by settings/BD_setting.xml.
-- Rules:
--   * Whatever is in <defaults> is the baseline default (no separate hardcoded reset).
--   * Save Now writes only the current job's block in BD_setting.xml.
--   * Reset sets the active/UI values back to <defaults> (does not wipe saved job blocks).
--   * Prev Settings loads the saved block for the current job; if none exists, falls back to <defaults>.

local BD_PATH = windower.addon_path .. 'settings/BD_setting.xml'

BD_Defaults = BD_Defaults or { travel = 18, combat = 3, pull = 15, cast = 18 }
BD_Saved_Jobs = BD_Saved_Jobs or {}
BD_Current = BD_Current or { travel = 18, combat = 3, pull = 15, cast = 18 }

local function xml_escape(s)
    return tostring(s or ''):gsub('&', '&amp;'):gsub('<', '&lt;'):gsub('>', '&gt;')
end

local function clone_bd(t)
    t = t or {}
    return {
        travel = tonumber(t.travel) or BD_Defaults.travel,
        combat = tonumber(t.combat) or BD_Defaults.combat,
        pull   = tonumber(t.pull)   or BD_Defaults.pull,
        cast   = tonumber(t.cast)   or BD_Defaults.cast,
    }
end

local function current_job_code()
    local p = windower.ffxi.get_player()
    if p and p.main_job and p.main_job ~= '' then
        return tostring(p.main_job):upper()
    end
    return 'DEFAULT'
end

local function parse_bd_block(xml_chunk, base)
    local out = clone_bd(base)
    for _, k in ipairs({ 'travel', 'combat', 'pull', 'cast' }) do
        local v = xml_chunk:match('<' .. k .. '>%s*([%d%.]+)%s*</' .. k .. '>')
        if v and tonumber(v) then
            out[k] = tonumber(v)
        end
    end
    return out
end

function BD_Load_XML()
    local f = io.open(BD_PATH, 'r')
    if not f then
        BD_Saved_Jobs = {}
        BD_Current = clone_bd(BD_Defaults)
        BD_Save_XML()
        return false
    end
    local content = f:read('*all') or ''
    f:close()

    local def_chunk = content:match('<defaults>(.-)</defaults>')
    if def_chunk then
        BD_Defaults = parse_bd_block(def_chunk, BD_Defaults)
    end

    local jobs = {}
    local jobs_chunk = content:match('<jobs>(.-)</jobs>')
    if jobs_chunk then
        for tag, inner in jobs_chunk:gmatch('<([A-Za-z0-9_]+)>(.-)</%1>') do
            jobs[tag:upper()] = parse_bd_block(inner, BD_Defaults)
        end
    end
    BD_Saved_Jobs = jobs
    return true
end

function BD_Save_XML()
    windower.create_path(windower.addon_path .. 'settings')
    local lines = {
        '<settings>',
        '    <global>',
        '        <defaults>',
        string.format('            <travel>%s</travel>', xml_escape(BD_Defaults.travel)),
        string.format('            <combat>%s</combat>', xml_escape(BD_Defaults.combat)),
        string.format('            <pull>%s</pull>',     xml_escape(BD_Defaults.pull)),
        string.format('            <cast>%s</cast>',     xml_escape(BD_Defaults.cast)),
        '        </defaults>',
        '        <jobs>',
    }

    local keys = {}
    for k in pairs(BD_Saved_Jobs or {}) do keys[#keys + 1] = k end
    table.sort(keys)

    for _, job in ipairs(keys) do
        local vals = clone_bd(BD_Saved_Jobs[job])
        lines[#lines + 1] = string.format('            <%s>', job)
        lines[#lines + 1] = string.format('                <travel>%s</travel>', xml_escape(vals.travel))
        lines[#lines + 1] = string.format('                <combat>%s</combat>', xml_escape(vals.combat))
        lines[#lines + 1] = string.format('                <pull>%s</pull>',     xml_escape(vals.pull))
        lines[#lines + 1] = string.format('                <cast>%s</cast>',     xml_escape(vals.cast))
        lines[#lines + 1] = string.format('            </%s>', job)
    end

    lines[#lines + 1] = '        </jobs>'
    lines[#lines + 1] = '    </global>'
    lines[#lines + 1] = '</settings>'

    local f = io.open(BD_PATH, 'w')
    if not f then
        windower.add_to_chat(167, '[Domo] Failed to write settings/BD_setting.xml.')
        return false
    end
    f:write(table.concat(lines, '\n') .. '\n')
    f:close()
    return true
end

-- Prev Settings: load saved values for current job; if none exist, load <defaults>.
function BD_Load_Prev_For_Job(job)
    local code = (job or current_job_code()):upper()
    BD_Load_XML()
    if BD_Saved_Jobs[code] then
        BD_Current = clone_bd(BD_Saved_Jobs[code])
        return BD_Current, 'saved'
    end
    BD_Current = clone_bd(BD_Defaults)
    return BD_Current, 'default'
end

-- Save Now: write ONLY the current job's block into BD_setting.xml.
function BD_Save_Now_For_Job(job)
    local code = (job or current_job_code()):upper()
    BD_Load_XML()
    BD_Saved_Jobs[code] = clone_bd(BD_Current)
    local ok = BD_Save_XML()
    if ok then
        windower.add_to_chat(207, '[Domo] Saved Battle Distance for ' .. code .. ' in BD_setting.xml.')
    end
    return ok
end

-- Reset: apply <defaults> to active/current values (does not touch other jobs' saved blocks).
function BD_Reset_To_Default()
    BD_Load_XML()
    BD_Current = clone_bd(BD_Defaults)
    windower.add_to_chat(207, '[Domo] Battle Distance reset to <defaults> from BD_setting.xml.')
    return BD_Current
end

-- Optional: update the <defaults> block in BD_setting.xml itself.
function BD_Set_Defaults(vals)
    BD_Load_XML()
    BD_Defaults = clone_bd(vals or BD_Current)
    BD_Save_XML()
    windower.add_to_chat(207, '[Domo] Updated <defaults> in BD_setting.xml.')
end

function BD_Get(key)
    local cur = BD_Current or BD_Defaults
    return tonumber(cur[key]) or tonumber(BD_Defaults[key]) or 0
end

function BD_Set(key, val)
    local num = tonumber(val)
    if not num then return false end
    BD_Current = clone_bd(BD_Current)
    BD_Current[key] = num
    return true
end

function BD_Command(args)
    local sub = args and args[2] and args[2]:lower() or 'status'
    if sub == 'save' or sub == 'savenow' then
        BD_Save_Now_For_Job()
        return true
    elseif sub == 'reset' then
        BD_Reset_To_Default()
        return true
    elseif sub == 'prev' or sub == 'load' then
        local _, src = BD_Load_Prev_For_Job()
        windower.add_to_chat(207, '[Domo] Loaded ' .. current_job_code() .. ' Battle Distance (' .. src .. ').')
        return true
    elseif sub == 'setdefault' then
        BD_Set_Defaults(BD_Current)
        return true
    elseif sub == 'set' then
        local k = args[3] and args[3]:lower()
        local v = tonumber(args[4])
        if k and v and BD_Set(k, v) then
            windower.add_to_chat(207, string.format('[Domo] %s = %s (un-saved; use //domo bd save for %s)', k, v, current_job_code()))
        else
            windower.add_to_chat(167, '[Domo] Usage: //domo bd set <travel|combat|pull|cast> <num>')
        end
        return true
    end
    local c = clone_bd(BD_Current)
    windower.add_to_chat(207, string.format('[Domo] BD (%s): travel=%s combat=%s pull=%s cast=%s',
        current_job_code(), c.travel, c.combat, c.pull, c.cast))
    return true
end

-- Initial load on addon/file load
BD_Load_Prev_For_Job()

windower.register_event('job change', function(new_job_id)
    local res = require('resources')
    local j = res and res.jobs and res.jobs[new_job_id] and res.jobs[new_job_id].short
    BD_Load_Prev_For_Job(j)
end)
