-- DangerMobs.lua: monsters Domo must keep away from, per zone.
-- Edit freely. Names are the monster names exactly as the game shows them.
--   zone      zone id (King Ranperre's Tomb is 190); zone_name is also matched, so a wrong id still works
--   radius    yalms. Domo never picks a target within this distance of one of these monsters,
--             and if YOU get that close (and neither Sneak nor Invisible is on) it warns once per
--             fight and walks you back toward the origin. Danger Mode must be ON (Character > Modes).
Danger_Zones = {
    {
        zone = 190,
        zone_name = "King Ranperre's Tomb",
        radius = 35,
        -- Aggressive on sight and sound: they will see you and kill you.
        names = {
            'Locus Cutlass Scorpion',
            'Locus Thousand Eyes',
            'Locus Hati',
            'Locus Spartoi Sorcerer',
            'Locus Spartoi Warrior',
            'Locus Lemures',
        },
    },
}
