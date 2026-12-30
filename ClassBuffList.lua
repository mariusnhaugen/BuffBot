local _, BuffBot = ...
local class = BuffBot.playerclass
local debug = BuffBot.debug

-- Each class's own buffs, in the order the button casts them. These are the
-- defaults; the Class Buff Order page can reorder them and turn them off
-- (Lists.lua). "Unique", "Imbue" and "Blessing" stand for the armor, aura,
-- imbue or blessing picked in the settings.
BuffBot.CastOrder = {}
local InitalClassBuffLists = BuffBot.CastOrder
InitalClassBuffLists.DRUID = { "Mark of the Wild", "Thorns" }
InitalClassBuffLists.HUNTER = { "Trueshot Aura", "Aspect of the Hawk" }
InitalClassBuffLists.MAGE = { "Unique", "Arcane Intellect", "Dampen Magic" }
InitalClassBuffLists.PALADIN = { "Unique", "Blessing", "Righteous Fury", "Oath of Light" }
InitalClassBuffLists.PRIEST = { "Power Word: Fortitude", "Shadowform", "Divine Spirit", "Inner Fire" }
InitalClassBuffLists.ROGUE = { "Main Hand Poison", "Off Hand Poison" }
InitalClassBuffLists.SHAMAN = { "Water Shield", "Lightning Shield", "Imbue" }
InitalClassBuffLists.WARLOCK = { "Unique" }
InitalClassBuffLists.WARRIOR = { "Battle Shout" }

-- Buffs that cover each other: with any one up, the others aren't missing
local UniqueBuffsByClass = {}
UniqueBuffsByClass.HUNTER = { "Aspect of the Hawk", "Aspect of the Monkey", "Aspect of the Wild", "Aspect of the Beast" }
-- Mages have none: only the armor picked in the settings counts
UniqueBuffsByClass.WARLOCK = { "Demon Skin", "Demon Armor" }
-- A Shaman has one shield up at a time
UniqueBuffsByClass.SHAMAN = { "Water Shield", "Lightning Shield" }
UniqueBuffsByClass.PALADIN = { "Devotion Aura", "Concentration Aura", "Retribution Aura",
    "Frost Resistance Aura", "Shadow Resistance Aura", "Fire Resistance Aura" }

-- Weapon enchants rather than auras, checked with BuffBot.HasWeaponEnchant
BuffBot.WeaponImbues = {
    ["Rockbiter Weapon"] = true,
    ["Flametongue Weapon"] = true,
    ["Frostbrand Weapon"] = true,
    ["Windfury Weapon"] = true,
}

BuffBot.WeaponPoisons = {
    ["Main Hand Poison"] = { invSlot = 16, weaponSlot = 0, setting = "ROGUE_POISON_MAINHAND" },
    ["Off Hand Poison"] = { invSlot = 17, weaponSlot = 1, setting = "ROGUE_POISON_OFFHAND" },
}

-- The blessings a Paladin can pick for themselves
BuffBot.SelfBlessings = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings" }

-- The armors a Mage can pick. "Ice Armor" stands for Frost Armor until Ice
-- Armor is learned.
BuffBot.MageArmors = { "Ice Armor", "Mage Armor" }

-- The auras a Paladin can pick
BuffBot.PaladinAuras = { "Retribution Aura", "Devotion Aura",
    "Fire Resistance Aura", "Frost Resistance Aura", "Shadow Resistance Aura" }

-- Fallback order when the chosen poison runs out
BuffBot.PoisonTypes = { "Instant Poison", "Deadly Poison", "Crippling Poison", "Mind-numbing Poison", "Wound Poison" }

-- Item IDs for each poison by rank, lowest first
local poisonItemIDs = {
    ["Instant Poison"] = { 6947, 6949, 6950, 8926, 8927, 8928 },
    ["Deadly Poison"] = { 2892, 2893, 8984, 8985, 20844 },
    ["Crippling Poison"] = { 3775, 3776 },
    ["Mind-numbing Poison"] = { 5237, 6951, 9186 },
    ["Wound Poison"] = { 10918, 10920, 10921, 10922 },
}

local function HighestRankInBags(poison)
    local ranks = poisonItemIDs[poison] or {}
    for i = #ranks, 1, -1 do
        if C_Item.GetItemCount(ranks[i]) > 0 then return ranks[i] end
    end
end

-- The client's name for a poison, from its rank 1 item. Item names can be
-- missing until the item is cached, so it falls back to the English name.
function BuffBot.PoisonName(poison)
    return C_Item.GetItemNameByID(poisonItemIDs[poison][1]) or poison
end

-- A poison's icon, from its rank 1 item
function BuffBot.PoisonIcon(poison)
    local ranks = poisonItemIDs[poison]
    return ranks and C_Item.GetItemIconByID(ranks[1])
end

-- The item ID for a hand: the highest rank of the chosen poison in the bags,
-- or of the first other poison there is. nil with no poison at all.
function BuffBot.PoisonItem(handKey)
    local chosen = BuffBot.config[BuffBot.WeaponPoisons[handKey].setting]
    local item = HighestRankInBags(chosen)
    if item then return item end
    for _, poison in ipairs(BuffBot.PoisonTypes) do
        item = HighestRankInBags(poison)
        if item then return item end
    end
end

-- Auras every Paladin in the group can provide; only the player's own count
BuffBot.OwnOnlyBuffs = {}
for _, aura in ipairs(UniqueBuffsByClass.PALADIN) do
    BuffBot.OwnOnlyBuffs[aura] = true
end
-- Every Holy Paladin has their own Oath, and they stack
BuffBot.OwnOnlyBuffs["Oath of Light"] = true

-- Group versions that cover a single-target buff
BuffBot.GroupVersions = {
    ["Mark of the Wild"] = { "Gift of the Wild" },
    ["Arcane Intellect"] = { "Arcane Brilliance" },
    ["Power Word: Fortitude"] = { "Prayer of Fortitude" },
    ["Divine Spirit"] = { "Prayer of Spirit" },
    ["Blessing of Might"] = { "Greater Blessing of Might" },
    ["Blessing of Wisdom"] = { "Greater Blessing of Wisdom" },
    ["Blessing of Kings"] = { "Greater Blessing of Kings" },
}

-- Scrolls that block a weaker cast of a buff ("A more powerful spell is
-- active"), with amounts by spell ID. The aura can't report its amount: points
-- is empty (PROBE_RESULTS.md). Divine Spirit isn't here, since its rank 1 beats
-- the best Spirit scroll.
local ScrollConflicts = {
    ["Arcane Intellect"] = {
        scroll = "Intellect",
        best = 16,
        scrolls = { [8096] = 4, [8097] = 8, [8098] = 12, [12176] = 16 },
        ranks = { [1459] = 2, [1460] = 7, [1461] = 15, [10156] = 22, [10157] = 31 },
    },
    ["Power Word: Fortitude"] = {
        scroll = "Stamina",
        best = 16,
        scrolls = { [8099] = 4, [8100] = 8, [8101] = 12, [12178] = 16 },
        ranks = { [1243] = 4, [1244] = 10, [1245] = 26, [2791] = 42, [10937] = 56, [10938] = 70 },
    },
}

-- True when the unit has a scroll stronger than the rank the player would cast.
-- A rank that beats every scroll never looks at the unit's auras, and that
-- covers group versions too, which come later. A tie still offers the buff,
-- since the cast replaces the scroll. So does an amount not in the table: a
-- wasted press beats hiding one. Assumes the highest rank goes out, so a lower
-- rank landing on a low-level target isn't covered.
function BuffBot.HasStrongerScroll(unit, buffString)
    local conflict = ScrollConflicts[buffString]
    if not conflict then return false end
    local info = C_Spell.GetSpellInfo(BuffBot.SpellName(buffString))
    local rank = info and conflict.ranks[info.spellID]
    if not rank or rank >= conflict.best then return false end
    local aura = C_UnitAuras.GetAuraDataBySpellName(unit, BuffBot.SpellName(conflict.scroll))
    local scroll = aura and conflict.scrolls[aura.spellId]
    return scroll ~= nil and scroll > rank
end

-- Effects of the same kind that block a buff when stronger: Fire Shield
-- beats a weaker Thorns ("A more powerful spell is active"); a tie doesn't
-- block. Both auras report the damage they deal back in points[1], and both
-- follow the caster's spell power live (TESTING.md, "Fire Shield and Thorns").
-- school and coefficient give the player's own buff's spell power scaling:
-- Thorns is 6% of nature spell power (GetSpellBonusDamage index 4). tree is
-- the talent tree with talents that improve it: Balance (TREES in Roles.lua).
local BlockedBy = {
    ["Thorns"] = { effects = { "Fire Shield" }, school = 4, coefficient = 0.06, tree = 11328 },
}

-- The base strength of the player's own buff, without spell power, worked out
-- from the buff whenever it's up. It can't be read once the buff has dropped,
-- so the strength it would have now is the base plus the current spell power's
-- share. The tooltip can't stand in for it: it ignores spell power.
-- Saved per character in charConfig.STRENGTH, so it outlives a /reload, by
-- buff and then by the rank and the points in the talent tree that improves
-- it: a new rank or a respec starts over, and a dual spec keeps one for each.
local function BaseKey(buffString, scaling)
    local info = C_Spell.GetSpellInfo(BuffBot.SpellName(buffString))
    if not info then return nil end
    local points = BuffBot.OwnTreePoints()
    return info.spellID .. ":" .. (points and (points[scaling.tree] or 0) or "?"), info.spellID
end

-- The last spell power read per school. The game can hand it out as a secret,
-- which add-on code can't do arithmetic on; spell power rarely moves, so the
-- last readable value stands in until it can be read again.
local lastPower = {}

local function Strength(aura)
    local amount = aura and aura.points and aura.points[1]
    if type(amount) == "number" and not issecretvalue(amount) then return amount end
end

-- The player's spell power for the school, or the last one read while it's a
-- secret; nil if it has never been readable
local function SpellPower(school)
    local power = GetSpellBonusDamage(school) or 0
    if issecretvalue(power) then return lastPower[school] end
    lastPower[school] = power
    return power
end

-- The strength of the player's own buff on the unit, or nil. A lower rank
-- than the player's best says nothing about the best.
local function StrengthOn(unit, buffString, rank)
    local aura = C_UnitAuras.GetAuraDataBySpellName(unit, BuffBot.SpellName(buffString))
    if not aura or aura.sourceUnit ~= "player" then return nil end
    if issecretvalue(aura.spellId) or aura.spellId ~= rank then return nil end
    return Strength(aura)
end

-- How strong the player's own buff would be now, or nil before it's been seen
-- or while spell power has never been readable. Read from the player, or while
-- it's unknown from others given in units, who have to be near: on someone far
-- away the buff falls back to its base damage.
local function OwnStrength(buffString, scaling, units)
    local power = SpellPower(scaling.school)
    local key, rank = BaseKey(buffString, scaling)
    if not power or not key then return nil end
    local saved = BuffBot.charConfig.STRENGTH or {}
    local bases = saved[buffString] or {}
    local amount = StrengthOn("player", buffString, rank)
    if not bases[key] then
        for _, unit in ipairs(units or {}) do
            if amount then break end
            if C_Spell.IsSpellInRange(BuffBot.SpellName(buffString), unit) == true then
                amount = StrengthOn(unit, buffString, rank)
            end
        end
    end
    if amount then
        bases[key] = amount - scaling.coefficient * power
        saved[buffString] = bases
        BuffBot.charConfig.STRENGTH = saved
    end
    return bases[key] and bases[key] + scaling.coefficient * power
end

-- How strong the player's own buff would be now, for sharing with other
-- casters of it (ThornsSharing.lua), or nil before it's been seen on the
-- player or one of the units
function BuffBot.OwnStrength(buffString, units)
    local blocked = BlockedBy[buffString]
    return blocked and OwnStrength(buffString, blocked, units)
end

-- The stronger effect on the unit that blocks the buff, or nil. The player's
-- own strength is an estimate, and both amounts are rounded, so it has to win
-- by a point. With either strength unknown, the effect blocks: a hidden cast
-- costs less than one that fails.
function BuffBot.BlockingEffect(unit, buffString)
    local blocked = BlockedBy[buffString]
    if not blocked then return nil end
    local own = OwnStrength(buffString, blocked)
    for _, effect in ipairs(blocked.effects) do
        local aura = C_UnitAuras.GetAuraDataBySpellName(unit, BuffBot.SpellName(effect))
        if aura then
            local theirs = Strength(aura)
            if not own or not theirs or own < theirs + 1 then return effect end
        end
    end
end

-- Single-target buffs the button also casts on group members
BuffBot.GroupBuffs = {
    ["Mark of the Wild"] = true,
    ["Arcane Intellect"] = true,
    ["Power Word: Fortitude"] = true,
    ["Divine Spirit"] = true,
    ["Blessing of Might"] = true,
    ["Blessing of Wisdom"] = true,
    ["Blessing of Kings"] = true,
}

-- Blessings by class, best first, for parties. A Paladin has one blessing on
-- each member, and blessings from different Paladins stack, so each Paladin
-- gives a member the first one on their list that nobody has given them yet.
-- Blessings not learned yet are skipped. The player's own starts with the one
-- picked in the settings, then follows the Paladin list. In a raid, members
-- follow their role's list instead (Roles.lua).
-- Greater Blessings wait for Paladins to share out blessings over add-on
-- messages.
BuffBot.Blessings = {
    ["Blessing of Might"] = true,
    ["Blessing of Wisdom"] = true,
    ["Blessing of Kings"] = true,
}
local MIGHT, WISDOM, KINGS = "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings"
-- The defaults, which the Paladin Blessings page can change (Lists.lua). A
-- blessing the class can't use (BuffBot.SkipOnClass) comes last and starts
-- off.
BuffBot.BlessingPriority = {
    WARRIOR = { MIGHT, KINGS, WISDOM },
    ROGUE = { MIGHT, KINGS, WISDOM },
    HUNTER = { KINGS, WISDOM, MIGHT },
    PALADIN = { KINGS, WISDOM, MIGHT },
    DRUID = { KINGS, WISDOM, MIGHT },
    SHAMAN = { WISDOM, KINGS, MIGHT },
    PRIEST = { WISDOM, KINGS, MIGHT },
    MAGE = { WISDOM, KINGS, MIGHT },
    WARLOCK = { WISDOM, KINGS, MIGHT },
}

-- The aura of a blessing on a unit, or of its Greater Blessing, from anyone
local function BlessingAura(unit, blessing)
    local aura = C_UnitAuras.GetAuraDataBySpellName(unit, BuffBot.SpellName(blessing))
    if aura then return aura, false end
    for _, greater in ipairs(BuffBot.GroupVersions[blessing]) do
        aura = C_UnitAuras.GetAuraDataBySpellName(unit, BuffBot.SpellName(greater))
        if aura then return aura, true end
    end
end

-- Free to cast: learned, and not on the unit from another Paladin. The
-- player's own blessing counts as free, so a refresh can pick again.
local function BlessingFree(unit, blessing)
    if not BuffBot.CheckSpellAvailable(blessing) then return false end
    local aura = BlessingAura(unit, blessing)
    return aura == nil or aura.sourceUnit == "player"
end

-- The blessing each slot gives a member with this list: Might/Wisdom gives
-- whichever the list ranks higher. nil when it gives neither.
local SLOT_BLESSINGS = { K = KINGS, W = WISDOM, M = MIGHT }
local function SlotBlessing(slot, list)
    if slot ~= "MW" then return SLOT_BLESSINGS[slot] end
    local might, wisdom = BuffBot.IndexOf(MIGHT, list), BuffBot.IndexOf(WISDOM, list)
    if might and (not wisdom or might < wisdom) then return MIGHT end
    if wisdom then return WISDOM end
end

-- The blessing a member gets from the player while BuffBot Paladins share out
-- slots: the slot's blessing, or nothing when it does nothing for them. When
-- a Paladin outside BuffBot already gave it, the next one on their list that
-- no slot covers. When a BuffBot Paladin gave it before a handover, or a
-- Paladin who has left the raid, nothing until it runs out.
local function SlotBlessingFor(unit, list)
    local covered = {}
    for _, slot in ipairs(BuffBot.OtherSlots()) do
        local blessing = SlotBlessing(slot, list)
        if blessing then covered[blessing] = true end
    end
    local mine = SlotBlessing(BuffBot.MySlot(), list)
    if not mine or not BuffBot.IndexOf(mine, list) then return nil end
    if BlessingFree(unit, mine) then return mine end
    local aura = BlessingAura(unit, mine)
    if aura and not BuffBot.IsOutsider(aura.sourceUnit) then return nil end
    for _, blessing in ipairs(list) do
        if not covered[blessing] and BlessingFree(unit, blessing) then return blessing end
    end
end

-- Set when the self-blessing setting changes: until the picked blessing is
-- on the player, their own other blessing on themselves doesn't stand, so the
-- button swaps to it once. Then any of their own blessings stands again, so
-- one cast by hand stays quiet. As with the Paladin aura (BuffBot.PickedAura).
local blessingPicked = false
function BuffBot.PickedBlessing()
    blessingPicked = true
    BuffBot.UpdateClassBuffList()
end

-- The blessing a unit gets from the player, or nil when every blessing on
-- their list is learned by nobody or already given by other Paladins. The
-- player's blessing on them stands until it's due, then the list decides
-- again; on the player, just after the setting changes, the one picked takes
-- over as soon as it's free. A Greater Blessing went on for the class, not the member, so it
-- only counts when the list still picks it. In a raid, the list is the
-- member's role's; in a party, any role found for the member (BuffBot.RoleOf)
-- but the class default leaves the class list. With a slot among other BuffBot
-- Paladins, the slot decides, and the player is just another member; a
-- reserve gives none.
function BuffBot.BlessingFor(unit)
    local inRaid = IsInRaid()
    local slotted = inRaid and BuffBot.Coordinating()
    -- A reserve leaves the raid's blessings to the Paladins with slots
    if slotted and BuffBot.MySlot() == "-" then return nil end
    local isPlayer = unit == "player" and not slotted
    local class = select(2, UnitClass(unit))
    local list = class and BuffBot.ListOn("blessing", class) or {}
    -- Outside a raid, a role from the class alone keeps the class list. The
    -- player's own list doesn't follow a role.
    local role, source
    if not isPlayer then role, source = BuffBot.RoleOf(unit) end
    if source == "class" and not inRaid then role = nil end
    if role then
        -- Any role can go on any class, so leave out what the class can't use
        list = {}
        for _, blessing in ipairs(BuffBot.ListOn("role", role)) do
            local skip = BuffBot.SkipOnClass[blessing]
            if not (skip and skip[class]) then table.insert(list, blessing) end
        end
    end
    if isPlayer then
        list = { BuffBot.config.PALADIN_BLESSING }
        for _, blessing in ipairs(BuffBot.ListOn("blessing", "PALADIN")) do table.insert(list, blessing) end
    end
    for blessing in pairs(BuffBot.Blessings) do
        local aura, greater = BlessingAura(unit, blessing)
        if aura and aura.sourceUnit == "player" then
            local stands = not greater and BuffBot.UnitHasAssignedBuff(unit, blessing)
            if isPlayer and blessing == list[1] then blessingPicked = false end
            local switch = isPlayer and blessingPicked and blessing ~= list[1] and BlessingFree(unit, list[1])
            if stands and not switch then return blessing end
        end
    end
    if slotted then return SlotBlessingFor(unit, list) end
    for _, blessing in ipairs(list) do
        if BlessingFree(unit, blessing) then return blessing end
    end
end

-- Classes a buff does nothing for, so it's never cast on them (SKIP_LIST.md)
BuffBot.SkipOnClass = {
    ["Arcane Intellect"] = { WARRIOR = true, ROGUE = true },
    ["Divine Spirit"] = { WARRIOR = true, ROGUE = true },
    ["Blessing of Wisdom"] = { WARRIOR = true, ROGUE = true },
    ["Blessing of Might"] = { MAGE = true, PRIEST = true, WARLOCK = true },
}

-- Reagent item IDs per group version, any of which will do. Each rank wants
-- its own, but the button casts the highest rank known.
local reagents = {
    ["Gift of the Wild"] = { 17021, 17026 },    -- Wild Berries, Thornroot
    ["Arcane Brilliance"] = { 17020 },          -- Arcane Powder
    ["Prayer of Fortitude"] = { 17028, 17029 }, -- Holy Candle, Sacred Candle
    ["Prayer of Spirit"] = { 17029 },           -- Sacred Candle
    ["Greater Blessing of Might"] = { 21177 },  -- Symbol of Kings
    ["Greater Blessing of Wisdom"] = { 21177 },
    ["Greater Blessing of Kings"] = { 21177 },
}

-- The account-wide Legacy talent that removes reagent costs. It's a trait,
-- not a spellbook spell or an aura, but IsPlayerSpell sees it (PROBE_RESULTS.md).
function BuffBot.HasReagentEconomy()
    return IsPlayerSpell(1225503)
end

-- Improved Righteous Fury: the Protection talent BuffBot takes to mean the
-- Paladin tanks. On Forever every rank is this one spell, which IsPlayerSpell
-- sees, as with Reagent Economy above (PROBE_RESULTS.md).
BuffBot.ImprovedRighteousFuryID = 20468

function BuffBot.HasImprovedRighteousFury()
    return IsPlayerSpell(BuffBot.ImprovedRighteousFuryID)
end

-- Whether Righteous Fury waits for Improved Righteous Fury: the second
-- button on its Class Buff Order row. Set once on load (Lists.lua).
function BuffBot.RighteousFuryTalentOnly()
    return BuffBot.TankButtonLit("Righteous Fury")
end

-- Thorns on the group's tanks too, and in a dungeon or raid only on them,
-- whenever the player buffs the group, as Paladins give blessings
function BuffBot.ThornsOnTanks()
    return BuffBot.config.GROUP_BUFFING == true
end

local function HasReagent(groupVersion)
    for _, itemID in ipairs(reagents[groupVersion] or {}) do
        if C_Item.GetItemCount(itemID) > 0 then return true end
    end
    return false
end

-- The group version of a buff when the player can cast it, or nil
function BuffBot.CastableGroupVersion(buffString)
    local groupVersion = (BuffBot.GroupVersions[buffString] or {})[1]
    if not groupVersion or not BuffBot.CheckSpellAvailable(groupVersion) then return nil end
    if BuffBot.HasReagentEconomy() or HasReagent(groupVersion) then
        return groupVersion
    end
end

-- Every spell the add-on names, by rank 1 ID. The English names are only
-- keys: BuffBot.SpellName turns them into the client's names.
local spellIDTable = {
    --DRUID
    ["Moonkin Form"] = 24858, -- talent auras, for raid roles
    ["Moonkin Aura"] = 24907,
    ["Leader of the Pack"] = 24932,
    ["Mark of the Wild"] = 1126,
    ["Gift of the Wild"] = 21849,
    ["Thorns"] = 467,
    --HUNTER
    ["Trueshot Aura"] = 19506,
    ["Aspect of the Hawk"] = 13165,
    ["Aspect of the Monkey"] = 13163,
    ["Aspect of the Wild"] = 20043,
    ["Aspect of the Beast"] = 13161,
    ["Aspect of the Cheetah"] = 5118,
    ["Aspect of the Pack"] = 13159,
    --MAGE
    ["Frost Armor"] = 168, -- Low level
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
    ["Oath of Light"] = 1328548, -- Holy talent, from Wowhead
    -- PRIEST
    ["Power Word: Fortitude"] = 1243,
    ["Prayer of Fortitude"] = 21562,
    ["Shadowform"] = 15473,
    ["Divine Spirit"] = 14752,
    ["Prayer of Spirit"] = 27681,
    ["Inner Fire"] = 588,
    -- ROGUE
    -- SHAMAN
    ["Lightning Shield"] = 324,
    ["Water Shield"] = 408510, -- Restoration talent, probed on the live servers (2026-11-29)
    ["Rockbiter Weapon"] = 8017,
    ["Flametongue Weapon"] = 8024,
    ["Frostbrand Weapon"] = 8033,
    ["Windfury Weapon"] = 8232,
    -- WARLOCK
    ["Demon Skin"] = 687, -- Low level
    ["Demon Armor"] = 706,
    ["Fire Shield"] = 2947, -- the Imp's, which blocks Thorns
    -- WARRIOR
    ["Battle Shout"] = 6673,
    ["Bloodrage"] = 2687,
    -- SCROLLS, by the lowest rank: every rank's aura has the same name
    ["Intellect"] = 8096,
    ["Stamina"] = 8099,
    -- FOOD
    ["Well Fed"] = 19705,
    ["Food"] = 433,
    -- ITEMS
    ["Magical Awareness"] = 1297774, -- Arcane Censer, probed on the live servers (2026-12-01)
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
}

-- Arcane Censer: a bag item whose use puts Magical Awareness on the player
BuffBot.ARCANE_CENSER = 275730

function BuffBot.SpellID(spellString)
    return spellIDTable[spellString]
end


-- The client's name for a spell key. ID lookups resolve on every client and
-- names don't change in a session, so they're cached.
local spellNames = {}
function BuffBot.SpellName(spellString)
    local name = spellNames[spellString]
    if name then return name end
    local spellID = spellIDTable[spellString]
    local info = spellID and C_Spell.GetSpellInfo(spellID)
    if not info then return spellString end
    spellNames[spellString] = info.name
    return info.name
end

-- The client's name for a list entry: the poison's item name, or the spell's
function BuffBot.DisplayName(key)
    if BuffBot.WeaponPoisons[key] then
        local item = BuffBot.PoisonItem(key)
        return item and C_Item.GetItemNameByID(item) or key
    end
    return BuffBot.SpellName(key)
end

function BuffBot.CheckSpellAvailable(spellString)
    local spellID = spellIDTable[spellString]
    if not spellID then return end
    -- Some spells replace their lower ranks, so IsPlayerSpell(rank 1) can be
    -- false while a higher rank is known. Name lookups resolve the highest
    -- known rank, so look up rank 1's name by ID and find it in the spellbook.
    local info = C_Spell.GetSpellInfo(spellID)
    return info ~= nil and C_Spell.GetSpellInfo(info.name) ~= nil
end

-- The player's unique buffs under the current settings
BuffBot.uniqueBuffs = {}
local function FilterUniqueBuffs()
    local buffs = UniqueBuffsByClass[class] or {}
    if class == "HUNTER" and not BuffBot.config.CHEETAH_REMINDER then
        -- Copy so the base list is never mutated between rebuilds
        buffs = { unpack(buffs) }
        table.insert(buffs, "Aspect of the Cheetah")
        table.insert(buffs, "Aspect of the Pack")
    end
    BuffBot.uniqueBuffs = buffs
end

-- The Mage armor a setting stands for: the chosen one, with Ice Armor
-- falling back to Frost Armor and Mage Armor to the Frost line until learned
function BuffBot.ResolveMageArmor(choice)
    if choice == "Mage Armor" and BuffBot.CheckSpellAvailable("Mage Armor") then
        return "Mage Armor"
    end
    if BuffBot.CheckSpellAvailable("Ice Armor") then
        return "Ice Armor"
    end
    if BuffBot.CheckSpellAvailable("Frost Armor") then
        return "Frost Armor"
    end
end

local function RecommendUniqueBuff()
    if BuffBot.playerclass == "MAGE" then
        local inRaid = IsInRaid(LE_PARTY_CATEGORY_HOME)
        return BuffBot.ResolveMageArmor(inRaid and BuffBot.config.MAGE_ARMOR_RAID or BuffBot.config.MAGE_ARMOR)
    end

    if BuffBot.playerclass == "WARLOCK" then
        if BuffBot.CheckSpellAvailable("Demon Armor") then
            return "Demon Armor"
        end
        if BuffBot.CheckSpellAvailable("Demon Skin") then
            return "Demon Skin"
        end
    end
    if BuffBot.playerclass == "PALADIN" then
        -- The chosen aura, or Devotion until it's learned
        if BuffBot.CheckSpellAvailable(BuffBot.config.PALADIN_AURA) then
            return BuffBot.config.PALADIN_AURA
        end
        if BuffBot.CheckSpellAvailable("Devotion Aura") then
            return "Devotion Aura"
        end
    end
end

-- The entries left off the list at the last rebuild, as "Buff (reason)", for
-- /bb status and the debug log
BuffBot.leftOff = {}

function BuffBot.FilterInitialList()
    FilterUniqueBuffs()
    local FilteredClassBuffList, leftOff = {}, {}
    for _, row in ipairs(BuffBot.ListRows("cast", BuffBot.playerclass)) do
        local spellString = row.name
        if spellString == "Unique" then
            spellString = RecommendUniqueBuff()
        end
        if spellString == "Imbue" then
            -- The chosen imbue, or Rockbiter until it's learned
            spellString = BuffBot.config.SHAMAN_IMBUE
            if not BuffBot.CheckSpellAvailable(spellString) then
                spellString = "Rockbiter Weapon"
            end
        end
        if spellString == "Blessing" then
            -- The chosen blessing, or Might until it's learned
            spellString = BuffBot.config.PALADIN_BLESSING
            if not BuffBot.CheckSpellAvailable(spellString) then
                spellString = "Blessing of Might"
            end
        end

        -- Turned off on the Class Buff Order page
        local skipSpell = not row.on
        -- Poisons are items, so whether there are any is checked on each update
        local available = BuffBot.WeaponPoisons[spellString] or BuffBot.CheckSpellAvailable(spellString)

        if spellString == nil then
            -- No armor or aura to recommend: nothing to note
        elseif skipSpell then
            table.insert(leftOff, spellString .. " (off in settings)")
        elseif not available then
            local spellID = BuffBot.SpellID(spellString)
            table.insert(leftOff, spellString .. " (not known" .. (spellID and (", spell " .. spellID) or "") .. ")")
        elseif spellString == "Righteous Fury" and BuffBot.RighteousFuryTalentOnly()
                and not BuffBot.HasImprovedRighteousFury() then
            table.insert(leftOff, "Righteous Fury (no Improved Righteous Fury talent)")
        else
            table.insert(FilteredClassBuffList, spellString)
        end
    end
    local changed = table.concat(FilteredClassBuffList, ", ") ~= table.concat(BuffBot.classBuffList or {}, ", ")
        or table.concat(leftOff, ", ") ~= table.concat(BuffBot.leftOff, ", ")
    BuffBot.classBuffList, BuffBot.leftOff = FilteredClassBuffList, leftOff
    if changed then
        debug("list: " .. (#FilteredClassBuffList > 0 and table.concat(FilteredClassBuffList, ", ") or "empty"))
        if #leftOff > 0 then debug("left off: " .. table.concat(leftOff, ", ")) end
    end
end
