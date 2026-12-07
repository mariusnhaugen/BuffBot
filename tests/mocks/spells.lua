-- Spell name <-> ID table for the fake game. Covers every spell the addon
-- looks up by ID plus the auras it checks by name.
local byName = {
    -- DRUID
    ["Moonkin Form"] = 24858,
    ["Moonkin Aura"] = 24907,
    ["Leader of the Pack"] = 24932,
    ["Cat Form"] = 768,
    ["Mark of the Wild"] = 1126,
    ["Gift of the Wild"] = 21849,
    ["Thorns"] = 467,
    -- HUNTER
    ["Trueshot Aura"] = 19506,
    ["Aspect of the Hawk"] = 13165,
    ["Aspect of the Monkey"] = 13163,
    ["Aspect of the Wild"] = 20043,
    ["Aspect of the Beast"] = 13161,
    ["Aspect of the Cheetah"] = 5118,
    ["Aspect of the Pack"] = 13159,
    -- MAGE
    ["Frost Armor"] = 168,
    ["Ice Armor"] = 7302,
    ["Mage Armor"] = 6117,
    ["Arcane Intellect"] = 1459,
    ["Arcane Brilliance"] = 23028,
    ["Dampen Magic"] = 604,
    -- PALADIN
    ["Devotion Aura"] = 465,
    ["Concentration Aura"] = 19746,
    ["Retribution Aura"] = 7294,
    ["Frost Resistance Aura"] = 19888,
    ["Shadow Resistance Aura"] = 19876,
    ["Fire Resistance Aura"] = 19891,
    ["Blessing of Might"] = 19740,
    ["Blessing of Wisdom"] = 19742,
    ["Greater Blessing of Might"] = 25782,
    ["Greater Blessing of Wisdom"] = 25894,
    ["Blessing of Kings"] = 20217,
    ["Greater Blessing of Kings"] = 25898,
    ["Righteous Fury"] = 25780,
    ["Improved Righteous Fury"] = 20468, -- a talent, rank 1
    ["Oath of Light"] = 1328548,
    -- PRIEST
    ["Power Word: Fortitude"] = 1243,
    ["Prayer of Fortitude"] = 21562,
    ["Shadowform"] = 15473,
    ["Divine Spirit"] = 14752,
    ["Prayer of Spirit"] = 27681,
    ["Inner Fire"] = 588,
    -- SHAMAN
    ["Lightning Shield"] = 324,
    ["Water Shield"] = 408510,
    ["Rockbiter Weapon"] = 8017,
    ["Flametongue Weapon"] = 8024,
    ["Frostbrand Weapon"] = 8033,
    ["Windfury Weapon"] = 8232,
    -- WARLOCK
    ["Demon Skin"] = 687,
    ["Demon Armor"] = 706,
    ["Fire Shield"] = 2947,
    -- WARRIOR
    ["Battle Shout"] = 6673,
    ["Bloodrage"] = 2687,
    -- SCROLLS
    ["Intellect"] = 8096,
    ["Stamina"] = 8099,
    -- FOOD
    ["Well Fed"] = 19705,
    ["Food"] = 433,
    -- ITEMS
    ["Magical Awareness"] = 1297774,
    -- TRACKING
    ["Find Minerals"] = 2580,
    ["Find Herbs"] = 2383,
    ["Find Treasure"] = 2481,
    ["Track Beasts"] = 1494,
    ["Track Humanoids"] = 19883,
    ["Track Undead"] = 19884,
    ["Track Hidden"] = 19885,
    ["Track Elementals"] = 19880,
    ["Track Demons"] = 19878,
    ["Track Giants"] = 19882,
    ["Track Dragonkin"] = 19879,
    -- Signature talents (Roles.lua)
    ["Eclipse"] = 408248,
    ["Primal Bite"] = 407995,
    ["Shifting Power"] = 1322605,
    ["Shredding Attacks"] = 16966,
    ["Swiftmend"] = 18562,
    ["Lightning Mastery"] = 16166,
    ["Stormstrike"] = 17364,
    ["Elemental Alacrity"] = 16578,
    ["Mental Dexterity"] = 415140,
    ["Tidal Mastery"] = 16194,
    ["Nature's Swiftness"] = 16188,
    ["Holy Shield"] = 20925,
    ["Shield Specialization"] = 20150,
    ["Repentance"] = 20066,
    ["Seal of Command"] = 20375,
    ["Shield Slam"] = 23922,
    -- Legacy perk, a trait rather than a spellbook spell
    ["Reagent Economy"] = 1225503,
}

local byID = {}
for name, id in pairs(byName) do
    byID[id] = name
end

local Spells = {}

function Spells.idOf(name)
    return byName[name]
end

function Spells.nameOf(id)
    return byID[id]
end

function Spells.names()
    local names = {}
    for name in pairs(byName) do table.insert(names, name) end
    return names
end

function Spells.iconOf(name)
    return "Interface\\Icons\\" .. name
end

return Spells
