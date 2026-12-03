-- GEO LOGIC
-- Indi / Entrust / Geo preferences live in JobSettings (Job_GEO_*).
-- Combat casting still uses the job profile; this file holds helpers.

function Is_Geo_Job()
    local p = windower.ffxi.get_player()
    return p and (p.main_job == 'GEO' or p.sub_job == 'GEO')
end

function Geo_Preferred_Indi()
    return Job_GEO_Indi and Job_GEO_Indi() or 'Indi-Fury'
end

function Geo_Preferred_Entrust()
    return Job_GEO_Entrust and Job_GEO_Entrust() or 'Indi-Haste'
end

function Geo_Preferred_Spell()
    return Job_GEO_Spell and Job_GEO_Spell() or 'Geo-Frailty'
end
