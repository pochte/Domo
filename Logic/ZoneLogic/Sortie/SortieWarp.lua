-- SortieWarp: the Sortie buttons (Settings > Zones > Sortie) on top of Superwarp.
--
-- Superwarp's Sortie options (from its own source, map/sortie.lua):
--   sw so 0 | s | a | b | c | d   Diaphanous DEVICES (entrance, sectors A-D)
--   sw so port                    Diaphanous BITZERS (basement) and GADGETS (boss rooms)
--
-- This file never blocks anything. Every button sends its command, whatever zone you are in
-- and whatever is next to you; Superwarp itself says so if it cannot do it. The only
-- "smart" part is the Entrance button, which picks `port` when a Bitzer or Gadget is the
-- nearest thing and `0` otherwise.
local NEAR_YALMS = 10
local KINDS = {
    { prefix = 'diaphanous device', kind = 'device' },
    { prefix = 'diaphanous bitzer', kind = 'bitzer' },
    { prefix = 'diaphanous gadget', kind = 'gadget' },
}

-- What am I standing next to? Returns kind ('device' | 'bitzer' | 'gadget'), name, yalms.
function Sortie_Nearest_Object()
    local best_kind, best_name, best_d
    for _, mob in pairs(windower.ffxi.get_mob_array() or {}) do
        local name = mob and mob.name and string.lower(mob.name)
        if name and type(mob.distance) == 'number' then
            for _, k in ipairs(KINDS) do
                if name:find(k.prefix, 1, true) == 1 then
                    local d = math.sqrt(mob.distance)
                    if d <= NEAR_YALMS and (not best_d or d < best_d) then
                        best_kind, best_name, best_d = k.kind, mob.name, d
                    end
                end
            end
        end
    end
    return best_kind, best_name, best_d
end

-- dest: 'port' | '0' | 'a'..'d' | 'smart'
function Sortie_Warp(dest)
    dest = string.lower(tostring(dest or 'smart'))
    if dest == 'smart' then
        local kind = Sortie_Nearest_Object()
        dest = (kind == 'bitzer' or kind == 'gadget') and 'port' or '0'
    end
    windower.send_command('sw so ' .. dest)
    return true
end
