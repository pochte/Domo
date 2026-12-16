-- data/BuyNpcs.lua — saved buy targets for //domo buy
--
--   //domo buy prize powder fill       fills your bag, using the nearest NPC below
--   //domo buy acheron shield fill
--   //domo buy forbidden key fill
--
-- Key   = item name, lower case.
-- npcs  = NPC names (any part of the name matches, lower/upper case ignored).
--         You have to be standing within 6 yalms of one of them.
-- currency / cost = what one item costs and in what. Domo uses this to work out
--         how many you can afford. 'gil' items need no cost (the shop tells us).
--
-- NPCs whose menu is NOT a normal shop (Unity, Sparks, maybe Cruor) need a one-time
--   //domo buy learn <item> <how many you buy by hand>
-- See cheatsheet.txt. Campaign NPCs are not saved here: their stock changes every
-- week. Target one and use //domo buy <item> fill instead.
return {
    items = {
        ['prize powder'] = {
            currency = 'Unity Accolades', cost = 10,
            npcs = { 'Igsli', 'Nunaarl Bthtrogg', 'Teldro-Kesdrodo', 'Urbiolaine', 'Yonolala' },
        },
        ['acheron shield'] = {
            currency = 'Sparks of Eminence', cost = 2755,
            npcs = { 'Rolandienne', 'Isakoth', 'Fhelm Jobeizat', 'Eternal Flame' },
        },
        ['forbidden key'] = {
            currency = 'Cruor', cost = 500,
            npcs = { 'Cruor Prospector' },
        },
    },
}
