-- Known placeholders + NM names for NM Hunt.
--
-- PH (by server ID): target -> "PH selected! Engaging the PH of <NM>!" + run-in /attack
-- NM (by exact name): target -> "NM TARGETED!" + run-in /attack
--
-- Sources: Empyrean Trial of the Magians / Miraculous Dale PH lists + prior Domo entries.
-- Formula (reference): 16777216 + (ZoneID * 4096) + Entity_Index
--
-- Add more: edit this file, or //domo nm ph add [<id>] [NM Name] / //domo nm name add
-- Actual NM entity IDs are NOT listed as PHs (would mis-label as PH); use Known_NMs by name.

Known_PHs = Known_PHs or {
    -- Ah Puch
    [17428808] = { nm = 'Ah Puch', note = 'Temple of Uggalepih (H-8) Tonberry Cutter PH (0x148)' },
    -- Ankabut
    [17137701] = { nm = 'Ankabut', note = 'North Gustaberg [S] (F-9) Huge Spider PH (0x025)' },
    -- Barbastelle
    [17461332] = { nm = 'Barbastelle', note = 'Bostaunieux Oubliette (H-8) Funnel Bats PH (0x054)' },
    -- Bashe
    [16879737] = { nm = 'Bashe', note = 'Misareaux Coast (I-11) Odqan PH (0x079)' },
    -- Be'Hya Hundredwall
    [17379497] = { nm = "Be'Hya Hundredwall", note = 'Beadeaux (H-8) Brass Quadav PH (0x0A9)' },
    -- Black Triple Stars
    [17227968] = { nm = 'Black Triple Stars', note = 'Rolanberry Fields (I-9) 2nd terrace Midnight Wing PH (0x0C0)' },
    [17227988] = { nm = 'Black Triple Stars', note = 'Rolanberry Fields (I-10) 2nd terrace Midnight Wing PH (0x0D4)' },
    -- Bloodpool Vorax
    [17293640] = { nm = 'Bloodpool Vorax', note = 'Qufim Island (F-7) Land Worm PH (0x148)' },
    -- Blubbery Bulge
    [17387919] = { nm = 'Blubbery Bulge', note = 'Davoi (E-10) Davoi Mush PH (0x18F)' },
    -- Buburimboo
    [17261001] = { nm = 'Buburimboo', note = 'Buburimu Peninsula (J-9) Shoal Pugil PH (0x1C9)' },
    -- Bugbear Strongman
    [16822421] = { nm = 'Bugbear Strongman', note = 'Oldton Movalpolos (I-11) Bugbear Bondman PH (0x095)' },
    [16822426] = { nm = 'Bugbear Strongman', note = 'Oldton Movalpolos (J-11) Bugbear Bondman PH (0x09A)' },
    -- Cactuar Cantautor
    [17289559] = { nm = 'Cactuar Cantautor', note = 'Western Altepa Desert (F-9) Cactuar PH (0x157)' },
    -- Daggerclaw Dracos
    [17264818] = { nm = 'Daggerclaw Dracos', note = 'Meriphataud Mountains (K-8) Crane Fly PH (0x0B2)' },
    -- Deadly Dodo
    [17268847] = { nm = 'Deadly Dodo', note = 'Sauromugue Champaign (J-6) Tabar Beak PH (0x06F)' },
    -- Desmodont
    [17490042] = { nm = 'Desmodont', note = 'Kuftal Tunnel (H-8) Sabotender/Goblin PH (0x07A)' },
    -- Donggu
    [16875777] = { nm = 'Donggu', note = 'Lufaise Meadows (J-8) Tavnazian Ram PH (0x101)' },
    -- Drooling Daisy
    [17228235] = { nm = 'Drooling Daisy', note = 'Rolanberry Fields (D-11) Ochu PH (0x1CB)' },
    -- Dune Widow
    [17244395] = { nm = 'Dune Widow', note = 'Eastern Altepa Desert (I-8) Giant Spider PH (0x0EB)' },
    -- Gargantua
    [17232078] = { nm = 'Gargantua', note = 'Beaucedine Glacier (J-8/9) Stone Golem PH (0x0CE)' },
    -- Ge'Dha Evileye
    [17379450] = { nm = "Ge'Dha Evileye", note = 'Beadeaux (I-7) Copper Quadav PH (0x07A)' },
    -- Gloomanita
    [17137817] = { nm = 'Gloomanita', note = 'North Gustaberg [S] (E-8) Coppercap PH (0x099)' },
    -- Golden Bat
    [17199438] = { nm = 'Golden Bat', note = 'Valkurm Dunes (F-7) Night Bat PH (0x14E)' },
    -- Hawkeyed Dnatbat
    [17387566] = { nm = 'Hawkeyed Dnatbat', note = 'Davoi (J-8) Orcish Cursemaker PH (0x02E)' },
    -- Helldiver
    [17260906] = { nm = 'Helldiver', note = 'Buburimu Peninsula (I-9) Zu PH (0x16A)' },
    -- Herbage Hunter
    [17256834] = { nm = 'Herbage Hunter', note = 'Tahrongi Canyon (F-6) Canyon Crawler PH (0x182)' },
    -- Hoo Mjuu the Torrent
    [17395866] = { nm = 'Hoo Mjuu the Torrent', note = 'Castle Oztroja (I-8) Yagudo Persecutor PH (0x09A)' },
    -- Hovering Hotpot
    [17596624] = { nm = 'Hovering Hotpot', note = 'Garlaige Citadel Map 3 (J-8) Fallen Major PH (0x0D0)' },
    [17596626] = { nm = 'Hovering Hotpot', note = 'Garlaige Citadel Map 3 (J-8) Fallen Mage PH (0x0D2)' },
    -- Hyakume
    [17457242] = { nm = 'Hyakume', note = 'Ranguemont Pass (I-9) Hecteyes PH (0x05A)' },
    -- Intulo
    [16793740] = { nm = 'Intulo', note = 'Bibiki Bay (H-7/8) Eft PH (0x08C)' },
    -- Jolly Green
    [17223888] = { nm = 'Jolly Green', note = 'Pashhow Marshlands (I-8) Marsh Murre PH (0x0D0)' },
    -- Keeper of Halidom
    [17272977] = { nm = 'Keeper of Halidom', note = "Sanctuary of Zi'Tah (J-11) Goobbue Gardener PH (0x091)" },
    -- Kirata
    [17268908] = { nm = 'Kirata', note = 'Sauromugue Champaign (K-9) Tabar Beak PH (0x0AC)' },
    -- La Velue
    [17121554] = { nm = 'La Velue', note = 'Batallia Downs [S] (G-8) Smilodon PH (0x112)' },
    -- Lumbering Lambert
    [17195317] = { nm = 'Lumbering Lambert', note = 'La Theine Plateau (E-8) Battering Ram PH (0x135)' },
    -- Megalobugard
    [16875711] = { nm = 'Megalobugard', note = 'Lufaise Meadows (G/H-7/8) Gigantobugard Group 1 PH (0x0BF)' },
    [16875720] = { nm = 'Megalobugard', note = 'Lufaise Meadows (G/H-7/8) Gigantobugard Group 2 PH (0x0C8)' },
    [16875739] = { nm = 'Megalobugard', note = 'Lufaise Meadows (G/H-7/8) Gigantobugard Group 4 PH (0x0DB)' },
    -- Mischievous Micholas
    [17281148] = { nm = 'Mischievous Micholas', note = 'Yuhtunga Jungle (G-9) Young Opo-opo PH (0x07C)' },
    -- Moo Ouzi the Swiftblade
    [17395898] = { nm = 'Moo Ouzi the Swiftblade', note = 'Castle Oztroja (H-8) Yagudo Assassin PH (0x0BA)' },
    -- Namtar
    [17567801] = { nm = 'Namtar', note = "Ordelle's Caves (H-9) Stroper PH (0x039)" },
    -- Ni'Zho Bladebender
    [17223740] = { nm = "Ni'Zho Bladebender", note = 'Pashhow Marshlands (G-6) Copper Quadav PH (0x03C)' },
    -- Nocuous Weapon
    [17563797] = { nm = 'Nocuous Weapon', note = 'Inner Horutoto Ruins Map 3 (I-9) Boggart PH (0x095)' },
    [17563799] = { nm = 'Nocuous Weapon', note = 'Inner Horutoto Ruins Map 3 (I-9) Boggart PH (0x097)' },
    -- Okyupete
    [16879847] = { nm = 'Okyupete', note = 'Misareaux Coast (F-7) Diatryma PH (0x0E7)' },
    -- Orctrap
    [16785675] = { nm = 'Orctrap', note = "Carpenters' Landing (I-9) Flytrap PH (0x10B)" },
    -- Panzer Percival
    [17203581] = { nm = 'Panzer Percival', note = 'Jugner Forest (H-6) Walking Sapling PH (0x17D)' },
    -- Ramponneau
    [17113174] = { nm = 'Ramponneau', note = 'Jugner Forest [S] (I-8) Bog Body PH (0x056)' },
    -- Ratatoskr
    [17170472] = { nm = 'Ratatoskr', note = 'Fort Karugo-Narugo [S] (H-10/11) Vorpal Bunny PH (0x028)' },
    -- Serpopard Ishtar
    [17256560] = { nm = 'Serpopard Ishtar', note = 'Tahrongi Canyon (H-8/I-8) South Wild Dhalmel PH (0x070)' },
    [17256686] = { nm = 'Serpopard Ishtar', note = 'Tahrongi Canyon (H-5/6) North Wild Dhalmel PH (0x0EE)' },
    [17256830] = { nm = 'Serpopard Ishtar', note = 'Tahrongi Canyon (G-4/5) NW Wild Dhalmel PH (0x17E)' },
    -- Serra
    [16793645] = { nm = 'Serra', note = 'Bibiki Bay (F-9) Jagil PH (0x02D)' },
    -- Seww the Squidlimbed
    [17498520] = { nm = 'Seww the Squidlimbed', note = 'Sea Serpent Grotto (M-5) Devil Manta PH (0x198)' },
    -- Shadow Eye
    [17236174] = { nm = 'Shadow Eye', note = 'Xarcabard (E-7/8) Evil Eye PH (0x0CE)' },
    -- Sharp-Eared Ropipi
    [17252507] = { nm = 'Sharp-Eared Ropipi', note = 'East Sarutabaruta (J-10/11) Savanna Rarab PH (0x09B)' },
    -- Slendlix Spindlethumb
    [17195314] = { nm = 'Slendlix Spindlethumb', note = 'La Theine Plateau (K-8) Goblin Tinkerer PH (0x132)' },
    -- Slippery Sucker
    [17629211] = { nm = 'Slippery Sucker', note = 'Quicksand Caves (E-8) Sand Eater PH (0x01B)' },
    -- Stray Mary
    [17219791] = { nm = 'Stray Mary', note = 'Konschtat Highlands (F-7) Mad Sheep PH (0x0CF)' },
    [17219928] = { nm = 'Stray Mary', note = 'Konschtat Highlands (I-9) Mad Sheep PH (0x158)' },
    -- Teporingo
    [17219761] = { nm = 'Teporingo', note = 'Konschtat Highlands (G-8) Tremor Ram PH (0x0B1)' },
    -- Tottering Toby
    [17207449] = { nm = 'Tottering Toby', note = 'Batallia Downs (G-6/7) Stalking Sapling PH (0x099)' },
    -- Trembler Tabitha
    [17588276] = { nm = 'Trembler Tabitha', note = 'Maze of Shakhrami (I-8) Maze Maker PH (0x034)' },
    -- Trickster Kinetix
    [17293536] = { nm = 'Trickster Kinetix', note = 'Qufim Island (G-7) Dancing Weapon PH (0x0E0)' },
    -- Tumbling Truffle
    [17195259] = { nm = 'Tumbling Truffle', note = 'La Theine Plateau (I-7) Walking Sapling PH (0x0FB)' },
    -- Valkurm Emperor
    [17199434] = { nm = 'Valkurm Emperor', note = 'Valkurm Dunes (E-8) Damselfly PH (0x14A)' },
    -- Vuu Puqu the Beguiler
    [17371514] = { nm = 'Vuu Puqu the Beguiler', note = 'Giddeus (G-7) Yagudo Mendicant PH (0x17A)' },
    -- Zi'Ghi Boneeater
    [17363207] = { nm = "Zi'Ghi Boneeater", note = 'Palborough Mines (H-8) Veteran Quadav PH (0x107)' },
    -- Zo'Khu Blackcloud
    [17396023] = { nm = "Zo'Khu Blackcloud", note = 'Castle Oztroja (I-8) Yagudo Herald PH (0x137)' },
}
-- Exact in-game NM names (case-insensitive match).
Known_NMs = Known_NMs or {
    ['Ah Puch'] = { note = 'Temple of Uggalepih' },
    ['Ankabut'] = { note = 'North Gustaberg [S]' },
    ['Barbastelle'] = { note = 'Bostaunieux Oubliette' },
    ['Bashe'] = { note = 'Misareaux Coast' },
    ["Be'Hya Hundredwall"] = { note = 'Beadeaux' },
    ['Black Triple Stars'] = { note = 'Rolanberry Fields' },
    ['Bloodpool Vorax'] = { note = 'Qufim Island' },
    ['Blubbery Bulge'] = { note = 'Davoi' },
    ['Buburimboo'] = { note = 'Buburimu Peninsula' },
    ['Bugbear Strongman'] = { note = 'Oldton Movalpolos' },
    ['Cactuar Cantautor'] = { note = 'Western Altepa Desert' },
    ['Daggerclaw Dracos'] = { note = 'Meriphataud Mountains' },
    ['Deadly Dodo'] = { note = 'Sauromugue Champaign' },
    ['Desmodont'] = { note = 'Kuftal Tunnel' },
    ['Donggu'] = { note = 'Lufaise Meadows' },
    ['Drooling Daisy'] = { note = 'Rolanberry Fields' },
    ['Dune Widow'] = { note = 'Eastern Altepa Desert' },
    ['Feuerunke'] = { note = 'VNM (Colorful Abyssite) Xarcabard / Beaucedine (+[S]) Trial 9' },
    ['Gargantua'] = { note = 'Beaucedine Glacier' },
    ["Ge'Dha Evileye"] = { note = 'Beadeaux' },
    ['Gloomanita'] = { note = 'North Gustaberg [S]' },
    ['Golden Bat'] = { note = 'Valkurm Dunes' },
    ['Hawkeyed Dnatbat'] = { note = 'Davoi' },
    ['Helldiver'] = { note = 'Buburimu Peninsula' },
    ['Herbage Hunter'] = { note = 'Tahrongi Canyon' },
    ['Hoo Mjuu the Torrent'] = { note = 'Castle Oztroja' },
    ['Hovering Hotpot'] = { note = 'Garlaige Citadel Map 3' },
    ['Hyakume'] = { note = 'Ranguemont Pass' },
    ['Intulo'] = { note = 'Bibiki Bay' },
    ['Jolly Green'] = { note = 'Pashhow Marshlands' },
    ['Keeper of Halidom'] = { note = "Sanctuary of Zi'Tah" },
    ['Kirata'] = { note = 'Sauromugue Champaign' },
    ['La Velue'] = { note = 'Batallia Downs [S]' },
    ['Lumbering Lambert'] = { note = 'La Theine Plateau' },
    ['Megalobugard'] = { note = 'Lufaise Meadows' },
    ['Mischievous Micholas'] = { note = 'Yuhtunga Jungle' },
    ['Moo Ouzi the Swiftblade'] = { note = 'Castle Oztroja' },
    ['Namtar'] = { note = "Ordelle's Caves" },
    ["Ni'Zho Bladebender"] = { note = 'Pashhow Marshlands' },
    ['Nocuous Weapon'] = { note = 'Inner Horutoto Ruins Map 3' },
    ['Okyupete'] = { note = 'Misareaux Coast' },
    ['Orctrap'] = { note = "Carpenters' Landing" },
    ['Panzer Percival'] = { note = 'Jugner Forest' },
    ['Ramponneau'] = { note = 'Jugner Forest [S]' },
    ['Ratatoskr'] = { note = 'Fort Karugo-Narugo [S]' },
    ['Serpopard Ishtar'] = { note = 'Tahrongi Canyon' },
    ['Serra'] = { note = 'Bibiki Bay' },
    ['Seww the Squidlimbed'] = { note = 'Sea Serpent Grotto' },
    ['Shadow Eye'] = { note = 'Xarcabard' },
    ['Sharp-Eared Ropipi'] = { note = 'East Sarutabaruta' },
    ['Slendlix Spindlethumb'] = { note = 'La Theine Plateau' },
    ['Slippery Sucker'] = { note = 'Quicksand Caves' },
    ['Stray Mary'] = { note = 'Konschtat Highlands' },
    ['Tammuz'] = { note = 'VNM (Colorful Abyssite) Konschtat / La Theine / Tahrongi Trial 1092' },
    ['Teporingo'] = { note = 'Konschtat Highlands' },
    ['Tottering Toby'] = { note = 'Batallia Downs' },
    ['Trembler Tabitha'] = { note = 'Maze of Shakhrami' },
    ['Trickster Kinetix'] = { note = 'Qufim Island' },
    ['Tumbling Truffle'] = { note = 'La Theine Plateau' },
    ['Valkurm Emperor'] = { note = 'Valkurm Dunes' },
    ['Vuu Puqu the Beguiler'] = { note = 'Giddeus' },
    ['Yacumama'] = { note = 'VNM (Colorful Abyssite) East Ronfaure / Jugner (+[S]) Trial 8' },
    ["Zi'Ghi Boneeater"] = { note = 'Palborough Mines' },
    ["Zo'Khu Blackcloud"] = { note = 'Castle Oztroja' },
}
function Is_Known_PH(id)
    return id and Known_PHs and Known_PHs[id] and true or false
end
function Known_PH_Info(id)
    if not id or not Known_PHs then
        return nil
    end
    return Known_PHs[id]
end
function Is_Known_NM_Name(name)
    if not name or not Known_NMs then
        return false
    end
    if Known_NMs[name] then
        return true
    end
    local lower = string.lower(name)
    for nm, _ in pairs(Known_NMs) do
        if string.lower(nm) == lower then
            return true
        end
    end
    return false
end
function Known_NM_Info(name)
    if not name or not Known_NMs then
        return nil
    end
    if Known_NMs[name] then
        return Known_NMs[name]
    end
    local lower = string.lower(name)
    for nm, info in pairs(Known_NMs) do
        if string.lower(nm) == lower then
            return info
        end
    end
    return nil
end
