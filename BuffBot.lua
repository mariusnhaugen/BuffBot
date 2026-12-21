local addonName, BuffBot = ...

local class = BuffBot.playerclass
local REMINDER_DURA_MULTIPLIER = 0.2 -- aura.Duration * REMINDER_DURA_MULTIPLIER to get reminder duration

--------------- MAIN FUNCTIONS ----------------

local RANGE_POLL = 2 -- seconds between range re-checks in a group

local polling = false
local function PollRange()
    polling = false
    if InCombatLockdown() then return end
    BuffBot.CheckPlayerBuffs()
end

-- No event says a member came into spell range, so re-check every few seconds
-- while a member in view is missing a buff and out of range. Members out of
-- view are left to the UNIT_AURA they fire on coming into view. Stops on its
-- own.
local function StartRangePoll()
    if polling then return end
    polling = true
    C_Timer.After(RANGE_POLL, PollRange)
end

-- Aura lookups come back empty for everyone, the player included, in combat
-- and during an encounter. One starts when the tank pulls a boss, and in
-- Blackfathom Deeps it stayed on after a wipe with the mobs reset, so the
-- player can be in one and out of combat. Nothing can be called missing then.
-- ShouldAurasBeSecret was true there too, and is the likely catch-all (a
-- battleground's PvPMatch restriction, the Map restriction); until probes show
-- it covers combat and encounters, all three are checked.
function BuffBot.AurasUnreadable()
    return InCombatLockdown() or C_InstanceEncounter.IsEncounterInProgress()
        or C_Secrets.ShouldAurasBeSecret()
end

function BuffBot.UpdateClassBuffList()
    BuffBot.UpdateCoordination()
    BuffBot.UpdateRoleSharing()
    BuffBot.UpdateRoles()
    BuffBot.FilterInitialList()
    BuffBot.CheckPlayerBuffs()
end

-- Set when the Paladin aura setting changes: until the picked aura is up,
-- the player's other auras don't count, so the button swaps to it once. Then
-- any aura counts again, so swapping by hand stays quiet.
local auraPicked = false
function BuffBot.PickedAura()
    auraPicked = true
    BuffBot.UpdateClassBuffList()
end

function BuffBot.ForcingAura(buffString)
    if not auraPicked then return false end
    if buffString ~= BuffBot.config.PALADIN_AURA then return false end
    if BuffBot.UnitHasAssignedBuff("player", buffString) then
        auraPicked = false
        return false
    end
    return true
end

function BuffBot.HasUniqueClassBuff()
    for i = 1, #BuffBot.uniqueBuffs, 1 do
        if BuffBot.UnitHasAssignedBuff("player", BuffBot.uniqueBuffs[i]) then
            return true
        end
    end
    return false
end

local function ShouldBloodrageFirst(buffString)
    if class ~= "WARRIOR" or buffString ~= "Battle Shout" then return false end
    return BuffBot.config.BLOODRAGE and BuffBot.CheckSpellAvailable("Bloodrage")
end

local INVSLOT_MAINHAND = 16
-- Enum.ItemClass.Weapon and Enum.ItemWeaponSubclass.Fishingpole
local ITEM_CLASS_WEAPON, WEAPON_SUBCLASS_FISHING_POLE = 2, 20

local function IsFishingPole(itemID)
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
    return classID == ITEM_CLASS_WEAPON and subclassID == WEAPON_SUBCLASS_FISHING_POLE
end

-- Why a weapon buff can't go on the weapon in this slot, or nil when it can.
-- A fishing pole means the player is fishing, not fighting.
local function WeaponSkipReason(invSlot, noWeapon)
    local itemID = GetInventoryItemID("player", invSlot)
    if not itemID then return noWeapon end
    if IsFishingPole(itemID) then return "fishing pole equipped" end
end

-- Why a buff of the player's own is skipped for now, or nil when it isn't
local function SkipReason(buffString)
    -- An imbue needs a main-hand weapon
    if BuffBot.WeaponImbues[buffString] then
        local reason = WeaponSkipReason(INVSLOT_MAINHAND, "no main-hand weapon")
        if reason then return reason end
    end
    -- A poison needs a weapon in that hand and a poison in the bags
    local poison = BuffBot.WeaponPoisons[buffString]
    if poison then
        local reason = WeaponSkipReason(poison.invSlot, "no weapon in that hand")
        if reason then return reason end
        if not BuffBot.PoisonItem(buffString) then return "none in your bags" end
    end
    -- In a group in a dungeon or raid, Thorns is for the tanks, and the
    -- player is one only when tanking
    if buffString == "Thorns" and BuffBot.ThornsOnTanks() and IsInGroup() then
        local _, instanceType = IsInInstance()
        if (instanceType == "party" or instanceType == "raid") and BuffBot.RoleOf("player") ~= "tank" then
            return "only on tanks in instances"
        end
    end
    -- A tanking Druid is one of the tanks: when another BuffBot Druid has
    -- the stronger Thorns, theirs goes on the player, and a weaker one put
    -- on first would keep theirs off (any Druid's Thorns counts)
    if buffString == "Thorns" and BuffBot.ThornsOnTanks() and IsInGroup() and not BuffBot.InPvP()
            and BuffBot.RoleOf("player") == "tank" then
        local takes, by = BuffBot.TakesTankThorns()
        if not takes then return by .. " has the stronger Thorns" end
    end
    local blocker = BuffBot.BlockingEffect("player", buffString)
    if blocker then return blocker .. " is stronger" end
    if BuffBot.IndexOf(buffString, BuffBot.uniqueBuffs) and not BuffBot.ForcingAura(buffString)
            and BuffBot.HasUniqueClassBuff() then
        return "another one is already up" -- auras and armors
    end
end

-- A unit as a person reads it, for debug lines and /bb status
function BuffBot.NameOf(unit)
    if unit == "player" then return "you" end
    if unit == "target" then return "your target" end
    return GetUnitName(unit, true) or unit
end

-- Missing the buff and any group version of it
local function UnitMissing(unit, buffString)
    if BuffBot.UnitHasAssignedBuff(unit, buffString) then return false end
    for _, groupVersion in ipairs(BuffBot.GroupVersions[buffString] or {}) do
        if BuffBot.UnitHasAssignedBuff(unit, groupVersion) then return false end
    end
    return true
end

-- A member the buff would help, alive and in view. The class check comes
-- first, so classes the buff does nothing for never cost an aura or range
-- check. Blessings are left to the lists (BuffBot.BlessingFor), where a
-- class's own list can turn one on anyway.
local function CanSeeUnit(unit, buffString)
    if unit == "player" then return true end
    local skip = not BuffBot.Blessings[buffString] and BuffBot.SkipOnClass[buffString]
    if skip and skip[select(2, UnitClass(unit))] then return false end
    return UnitExists(unit) and UnitIsConnected(unit) and UnitIsVisible(unit)
        and not UnitIsDeadOrGhost(unit)
end

local function InRange(unit, buffString)
    return unit == "player" or C_Spell.IsSpellInRange(BuffBot.SpellName(buffString), unit) == true
end

-- The units to buff, as subgroups: the player's own first, starting with the
-- player, then the rest of the raid. Only the player in a battleground or
-- arena. Pets can't be buffed in Forever.
local function GroupUnits()
    if not BuffBot.config.GROUP_BUFFING or not IsInGroup() or BuffBot.InPvP() then return { { "player" } } end
    if not IsInRaid() then
        local party = { "player" }
        for i = 1, GetNumSubgroupMembers() do
            table.insert(party, "party" .. i)
        end
        return { party }
    end
    local subgroups, own = {}, 1
    for i = 1, GetNumGroupMembers() do
        local unit = "raid" .. i
        local subgroup = select(3, GetRaidRosterInfo(i)) or 1
        subgroups[subgroup] = subgroups[subgroup] or {}
        if UnitIsUnit(unit, "player") then
            own = subgroup
            table.insert(subgroups[subgroup], 1, "player")
        else
            table.insert(subgroups[subgroup], unit)
        end
    end
    local ordered = { subgroups[own] or { "player" } }
    for subgroup = 1, 8 do
        if subgroup ~= own and subgroups[subgroup] then
            table.insert(ordered, subgroups[subgroup])
        end
    end
    return ordered
end

-- The buff a unit gets: the blessing the Paladin lists pick for them,
-- otherwise the buff itself. nil when there's no blessing left to give.
local function BuffForUnit(buffString, unit)
    if not BuffBot.Blessings[buffString] then return buffString end
    return BuffBot.BlessingFor(unit)
end

-- One subgroup's entries for a group buff: the group version when two or
-- more who'd benefit are missing it and it can be cast, else one per member.
-- Blessings are always single-target. True when a member in view is missing
-- it out of range. A member with a stronger scroll goes on the skipped list,
-- since the cast would fail.
local function AddGroupBuff(missing, skipped, buffString, units)
    local targets, outOfRange = {}, false
    for _, unit in ipairs(units) do
        local buff = BuffForUnit(buffString, unit)
        if buff and CanSeeUnit(unit, buff) and UnitMissing(unit, buff) then
            if BuffBot.HasStrongerScroll(unit, buff) then
                table.insert(skipped, buff .. " on " .. BuffBot.NameOf(unit) .. " (stronger scroll)")
            elseif InRange(unit, buff) then
                table.insert(targets, { buff = buff, unit = unit })
            else
                outOfRange = true
            end
        end
    end
    local groupVersion = #targets >= 2 and not BuffBot.Blessings[buffString]
        and BuffBot.CastableGroupVersion(buffString)
    if groupVersion then
        table.insert(missing, { buff = groupVersion, unit = targets[1].unit })
        return outOfRange
    end
    for _, target in ipairs(targets) do
        table.insert(missing, target)
    end
    return outOfRange
end

-- Who the player's Oath of Light should go back on once it runs out, by
-- full name, and why it went there. A cast on the player's target while no
-- tank was found isn't kept, so a stray target never holds the Oath over the
-- tanks. Cleared on leaving the group.
local oathKept, oathKeptWhy
-- Who wears the Oath, by full name, and where the button last sent it (a
-- name and why, or why alone for the player's target), so a new wearer can
-- be told apart: the button's pick, or the player's own
local oathWearer, oathOffer
local TARGET_WHY = "your target, no tank found"

function BuffBot.ForgetOathTarget()
    oathKept, oathKeptWhy, oathWearer, oathOffer = nil, nil, nil, nil
end

-- The group without the player, for buffs that are for someone else: Oath
-- of Light and Thorns on tanks. They aren't group buffs, so they ignore the
-- group buffing setting.
local function OtherMembers()
    local units = {}
    local prefix, count = "party", GetNumSubgroupMembers()
    if IsInRaid() then prefix, count = "raid", GetNumGroupMembers() end
    for i = 1, count do
        local unit = prefix .. i
        if not UnitIsUnit(unit, "player") then table.insert(units, unit) end
    end
    return units
end

-- A new wearer of the player's Oath: kept unless it went on the player's
-- target while no tank was found. Why comes from what the button offered,
-- else the player put it there by hand.
local function OathLanded(wearer)
    oathWearer = wearer
    local offer = oathOffer
    if offer and offer.why == TARGET_WHY then
        BuffBot.debug("Oath of Light is on", wearer, "(your target, not kept)")
        return
    end
    oathKept = wearer
    oathKeptWhy = offer and offer.name == wearer and offer.why or "you put it on them"
    BuffBot.debug("Oath of Light is on", wearer, "(" .. oathKeptWhy .. ")")
end

-- The unit for the player's Oath of Light and why, and whether it's on them
-- now: where it is, if kept; else where it was kept; else the main tank;
-- else another tank; else where it is (an unkept target, until a tank turns
-- up); else "target" for the player to pick one, only in a dungeon or raid,
-- where a party without a tank still has someone to keep it on. nil when
-- the kept target is still in the group but can't take it, since the
-- player picked them and the button never moves it.
local function OathUnit()
    local units = OtherMembers()
    local name = BuffBot.SpellName("Oath of Light")
    local wearing
    for _, unit in ipairs(units) do
        if C_UnitAuras.GetAuraDataBySpellName(unit, name, "HELPFUL|PLAYER") then
            wearing = unit
            break
        end
    end
    local wearer = wearing and GetUnitName(wearing, true)
    if wearer ~= oathWearer then
        if wearer then OathLanded(wearer) else oathWearer = nil end
    end
    local function offer(unit, why, on)
        oathOffer = unit and { name = unit ~= "target" and GetUnitName(unit, true) or nil, why = why }
        return unit, why, on
    end

    if wearer and wearer == oathKept then return offer(wearing, oathKeptWhy, true) end
    for _, unit in ipairs(units) do
        if oathKept and GetUnitName(unit, true) == oathKept then return offer(unit, oathKeptWhy) end
    end
    for _, unit in ipairs(units) do
        if GetPartyAssignment("MAINTANK", unit) then return offer(unit, "the main tank") end
    end
    for _, unit in ipairs(units) do
        local role, source = BuffBot.RoleOf(unit)
        if role == "tank" then return offer(unit, "a tank (" .. source .. ")") end
    end
    if wearing then return offer(wearing, TARGET_WHY, true) end
    local _, instanceType = IsInInstance()
    if instanceType == "party" or instanceType == "raid" then return offer("target", TARGET_WHY) end
    return offer(nil)
end

-- The player's Oath of Light, when it's due on its unit, in a group and out
-- of PvP. True when its unit is out of range. Without a target to keep it
-- on, the second result is an entry for the player's target, to go last so
-- it never holds up the other buffs.
local function AddOath(missing)
    if not IsInGroup() or BuffBot.InPvP() then return end
    local unit = OathUnit()
    if unit == "target" then return false, { buff = "Oath of Light", unit = unit } end
    if not unit or not CanSeeUnit(unit, "Oath of Light") or not UnitMissing(unit, "Oath of Light") then return end
    if not InRange(unit, "Oath of Light") then return true end
    table.insert(missing, { buff = "Oath of Light", unit = unit })
end

-- Where the player's Oath of Light goes, for /bb status
local function OathStatus()
    if not IsInGroup() then return "not in a group" end
    if BuffBot.InPvP() then return "not in battlegrounds" end
    local unit, why, on = OathUnit()
    if not unit then return "no tank, and not in a dungeon or raid" end
    if unit == "target" then return "for your target, no tank found" end
    local who = BuffBot.NameOf(unit)
    if on and why == TARGET_WHY then
        return "on " .. who .. " (" .. why .. "); moves to a tank once one is found"
    end
    if on then return "on " .. who .. " (" .. why .. ")" end
    local text = "for " .. who .. " (" .. why .. ")"
    if GetUnitName(unit, true) == oathKept then text = text .. ", where it was last" end
    if not CanSeeUnit(unit, "Oath of Light") then
        text = text .. "; waiting, they're dead, offline or out of sight"
    elseif not InRange(unit, "Oath of Light") then
        text = text .. "; waiting, out of range"
    end
    return text
end

-- Fixed order for Greater Blessings on classes missing the same number
local CLASS_ORDER = { "WARRIOR", "ROGUE", "HUNTER", "MAGE", "WARLOCK", "PRIEST", "DRUID", "SHAMAN", "PALADIN" }

-- The blessing most of a class gets from the player. A tie goes to the one
-- the class's default role ranks higher.
local function ClassBlessing(class, members)
    local counts = {}
    for _, member in ipairs(members) do counts[member.pick] = (counts[member.pick] or 0) + 1 end
    local list = BuffBot.ListOn("role", BuffBot.ClassDefaultRole[class])
    local function rank(blessing) return BuffBot.IndexOf(blessing, list) or #list + 1 end
    local best
    for blessing, count in pairs(counts) do
        if not best or count > counts[best] or (count == counts[best]
                and (rank(blessing) < rank(best) or (rank(blessing) == rank(best) and blessing < best))) then
            best = blessing
        end
    end
    return best
end

-- One class's casts: a Greater Blessing of the class blessing when it takes
-- fewer casts than singles, plus singles for the members who need another
-- blessing (exceptions). The Greater costs 1, plus 1 for each exception of
-- the player's it would replace; on a tie it still wins unless it replaces
-- one. Singles instead when the class has one member, the Greater can't be
-- cast, or most of the class is out of range. Returns the Greater entry or
-- nil, singles by unit, and whether a member is missing one out of range.
local function PlanClass(class, members)
    local blessing = ClassBlessing(class, members)
    local targets, singles, replaced, away, outOfRange = {}, {}, 0, 0, false
    for _, member in ipairs(members) do
        local unit, pick = member.unit, member.pick
        if not InRange(unit, blessing) then away = away + 1 end
        local missingIt = UnitMissing(unit, pick)
        if pick ~= blessing and not missingIt then replaced = replaced + 1 end
        if missingIt then
            if not InRange(unit, pick) then
                outOfRange = true
            elseif pick == blessing then
                table.insert(targets, unit)
            else
                singles[unit] = { buff = pick, unit = unit }
            end
        end
    end
    local greater = #members >= 2 and away * 2 <= #members and #targets > 0
        and BuffBot.CastableGroupVersion(blessing)
    local cost = 1 + replaced
    if greater and (cost < #targets or (cost == #targets and replaced == 0)) then
        return { buff = greater, unit = targets[1], class = class, count = #targets }, singles, outOfRange
    end
    for _, unit in ipairs(targets) do
        singles[unit] = { buff = blessing, unit = unit }
    end
    return nil, singles, outOfRange
end

-- Blessings in a raid go out by class. The player's own blessing goes in
-- first, unless their class gets a Greater Blessing; the rest goes in later:
-- Greater Blessings, the class with the most members missing first, then the
-- singles in subgroup order. True when a member in view is missing one out of
-- range.
local function AddRaidBlessings(missing, later, subgroups)
    local byClass, outOfRange = {}, false
    for _, units in ipairs(subgroups) do
        for _, unit in ipairs(units) do
            local pick = BuffBot.BlessingFor(unit)
            if pick and CanSeeUnit(unit, pick) then
                local class = select(2, UnitClass(unit))
                byClass[class] = byClass[class] or {}
                table.insert(byClass[class], { unit = unit, pick = pick })
            end
        end
    end

    local greaters, singles = {}, {}
    for class, members in pairs(byClass) do
        local greater, classSingles, away = PlanClass(class, members)
        outOfRange = outOfRange or away
        if greater then table.insert(greaters, greater) end
        if classSingles.player and not greater then
            table.insert(missing, classSingles.player)
            classSingles.player = nil
        end
        for unit, entry in pairs(classSingles) do singles[unit] = entry end
    end

    table.sort(greaters, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return BuffBot.IndexOf(a.class, CLASS_ORDER) < BuffBot.IndexOf(b.class, CLASS_ORDER)
    end)
    for _, greater in ipairs(greaters) do table.insert(later, greater) end
    for _, units in ipairs(subgroups) do
        for _, unit in ipairs(units) do
            if singles[unit] then table.insert(later, singles[unit]) end
        end
    end
    return outOfRange
end

-- Below the level cap, Forever's cooked food also gives more XP. Any Well Fed
-- counts, and eating takes a while, so it stays quiet during the Food aura.
local function EatReminderDue()
    if not BuffBot.config.EAT_REMINDER or BuffBot.InPvP() then return false end
    if UnitLevel("player") >= GetMaxPlayerLevel() then return false end
    local function hasAura(name)
        return C_UnitAuras.GetAuraDataBySpellName("player", BuffBot.SpellName(name)) ~= nil
    end
    return not hasAura("Well Fed") and not hasAura("Food")
end

-- The Arcane Censer when its buff, Magical Awareness, is missing or running
-- low, and the Censer is in the bags and off cooldown. A use while the buff
-- is up refreshes it. Nothing fires when the 30 second cooldown ends, so the
-- button picks it up on the next event after.
local function CenserOnCooldown()
    local start, duration = C_Container.GetItemCooldown(BuffBot.ARCANE_CENSER)
    -- Over a global cooldown, so the one after another cast doesn't count
    return start > 0 and duration > 1.5 and start + duration > GetTime()
end

local function CenserEntry()
    if not BuffBot.config.ARCANE_CENSER then return end
    if C_Item.GetItemCount(BuffBot.ARCANE_CENSER) == 0 then return end
    if CenserOnCooldown() then return end
    if not UnitMissing("player", "Magical Awareness") then return end
    return { buff = "Magical Awareness", unit = "player", item = BuffBot.ARCANE_CENSER }
end

-- Every cast the button would make, in order, as { buff, unit } entries. The
-- button casts the first, and the suggestion list shows them all. A group
-- buff goes on everyone before the next buff starts. Raid blessings come
-- after the player's own buffs. The second result is true when a member in
-- view is missing a buff out of range; the third lists buffs skipped for now,
-- as "Buff (reason)".
-- Thorns on the group's tanks, with Buff your group on, unless another
-- BuffBot Druid has the stronger Thorns (BuffBot.TakesTankThorns): entries
-- in group order, and the tanks with a
-- stronger Fire Shield on the skipped list. True when a tank in view is
-- missing it out of range. Never in PvP. A Thorns from another Druid counts
-- until it drops off.
local function AddTankThorns(missing, skipped)
    if not BuffBot.ThornsOnTanks() or not IsInGroup() or BuffBot.InPvP() then return false end
    if not BuffBot.TakesTankThorns() then return false end
    local outOfRange = false
    for _, unit in ipairs(OtherMembers()) do
        if BuffBot.RoleOf(unit) == "tank" and CanSeeUnit(unit, "Thorns") and UnitMissing(unit, "Thorns") then
            local blocker = BuffBot.BlockingEffect(unit, "Thorns")
            if blocker then
                table.insert(skipped, "Thorns on " .. BuffBot.NameOf(unit) .. " (" .. blocker .. " is stronger)")
            elseif InRange(unit, "Thorns") then
                table.insert(missing, { buff = "Thorns", unit = unit })
            else
                outOfRange = true
            end
        end
    end
    return outOfRange
end

function BuffBot.MissingBuffs()
    local missing = {}
    if BuffBot.AurasUnreadable() then return missing end
    if UnitIsDeadOrGhost("player") or UnitOnTaxi("player") then return missing end
    local classBuffs = BuffBot.classBuffList
    if classBuffs == nil then return missing end

    local subgroups, outOfRange, later, last, skipped = GroupUnits(), false, {}, nil, {}
    for i = 1, #classBuffs do
        local currentBuff = classBuffs[i]
        if BuffBot.Blessings[currentBuff] and IsInRaid() then
            -- Blessings wait while a hello's answers come in
            if not BuffBot.BlessingsOnHold() then
                outOfRange = AddRaidBlessings(missing, later, subgroups) or outOfRange
            end
        elseif currentBuff == "Oath of Light" then
            local away, onTarget = AddOath(missing)
            outOfRange = away or outOfRange
            last = onTarget
        elseif BuffBot.GroupBuffs[currentBuff] then
            for _, units in ipairs(subgroups) do
                outOfRange = AddGroupBuff(missing, skipped, currentBuff, units) or outOfRange
            end
        else
            local reason = SkipReason(currentBuff)
            if reason then
                table.insert(skipped, currentBuff .. " (" .. reason .. ")")
            elseif UnitMissing("player", currentBuff) then
                table.insert(missing, { buff = currentBuff, unit = "player" })
            end
            if currentBuff == "Thorns" then
                outOfRange = AddTankThorns(missing, skipped) or outOfRange
            end
        end
    end
    -- The player's own, so ahead of raid blessings
    local censer = CenserEntry()
    if censer then table.insert(missing, censer) end
    for _, entry in ipairs(later) do table.insert(missing, entry) end
    if last then table.insert(missing, last) end
    -- Always last, so it never gets in the way of a cast
    if EatReminderDue() then table.insert(missing, { buff = "Well Fed", unit = "player", reminder = true }) end
    return missing, outOfRange, skipped
end

-- Why the button has nothing to cast
local function QuietReason(outOfRange)
    if InCombatLockdown() then return "in combat, it waits until after" end
    if C_InstanceEncounter.IsEncounterInProgress() then return "the game is hiding buffs during this encounter" end
    if C_Secrets.ShouldAurasBeSecret() then return "the game is hiding buffs here" end
    if UnitIsDeadOrGhost("player") then return "you're dead" end
    if UnitOnTaxi("player") then return "you're on a flight" end
    if #(BuffBot.classBuffList or {}) == 0 then return "no buffs on your list (/bb status)" end
    if outOfRange then return "everything in range is up" end
    return "everything is up"
end

-- Which checks say auras can't be read right now. All of them are shown, so a
-- status screenshot tells whether ShouldAurasBeSecret covers the other two.
local function AuraStatus()
    local hiddenBy = {}
    if InCombatLockdown() then table.insert(hiddenBy, "combat") end
    if C_InstanceEncounter.IsEncounterInProgress() then table.insert(hiddenBy, "encounter") end
    if C_Secrets.ShouldAurasBeSecret() then table.insert(hiddenBy, "game") end
    if #hiddenBy == 0 then return "readable" end
    return "hidden (" .. table.concat(hiddenBy, ", ") .. ")"
end

-- The party's roles that were set, from the group's roles or /bb role, with
-- where each came from. Everyone else follows their class.
local function PartyRoles()
    local roles = {}
    local units = { "player" }
    for i = 1, GetNumSubgroupMembers() do table.insert(units, "party" .. i) end
    for _, unit in ipairs(units) do
        local role, source = BuffBot.RoleOf(unit)
        -- The player's talents only say something for a hybrid
        local own = unit == "player" and source == "talents" and not BuffBot.HasSignatures()
        if role and source ~= "class" and not own then
            table.insert(roles, BuffBot.NameOf(unit) .. " " .. role .. " (" .. source .. ")")
        end
    end
    if #roles == 0 then return "none found, everyone follows their class" end
    return table.concat(roles, ", ")
end

-- The most suggestions /bb status names before "and N more"
local STATUS_SHOWN = 5

-- /bb status: what BuffBot sees and why the button shows what it does, in one
-- screenshot for a bug report
function BuffBot.StatusCommand()
    local lines = {}
    local function add(text) table.insert(lines, text) end

    local version = C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"
    add("BuffBot " .. version .. " status" .. (BuffBot.config.DEBUG_MODE and " (debug on)" or ""))
    local group = "solo"
    if IsInRaid() then
        group = "raid of " .. GetNumGroupMembers()
    elseif IsInGroup() then
        group = "party of " .. GetNumGroupMembers()
    end
    local _, instanceType = IsInInstance()
    add("You: level " .. UnitLevel("player") .. " " .. UnitClass("player") .. ", " .. group .. ", "
        .. (instanceType == "none" and "open world" or instanceType)
        .. "; buff your group " .. (BuffBot.config.GROUP_BUFFING and "on" or "off"))
    add("Auras: " .. AuraStatus())

    local list = BuffBot.classBuffList or {}
    add("List: " .. (#list > 0 and table.concat(list, ", ") or "empty"))
    if #BuffBot.leftOff > 0 then add("Left off: " .. table.concat(BuffBot.leftOff, ", ")) end

    local missing, outOfRange, skipped = BuffBot.MissingBuffs()
    if #missing > 0 then
        local shown = {}
        for i = 1, math.min(#missing, STATUS_SHOWN) do
            shown[i] = missing[i].buff .. " on " .. BuffBot.NameOf(missing[i].unit)
        end
        local more = #missing - #shown
        add("Next: " .. table.concat(shown, ", ") .. (more > 0 and (" and " .. more .. " more") or ""))
        if outOfRange then add("Someone else missing a buff is out of range.") end
    else
        add("Nothing to cast: " .. QuietReason(outOfRange))
    end
    if skipped and #skipped > 0 then add("Skipped: " .. table.concat(skipped, ", ")) end

    local slot = BuffBot.SlotStatus()
    if slot then add("Blessing slot: " .. slot) end
    if BuffBot.IndexOf("Oath of Light", list) then add("Oath of Light: " .. OathStatus()) end
    if IsInRaid() then
        add("Roles: /bb raid")
    elseif IsInGroup() then
        add("Roles: " .. PartyRoles())
    end

    for _, text in ipairs(lines) do print(text) end
end

-- The last lines logged, so UNIT_AURA and the range poll only log changes
local lastLogged, lastSkipped

local function LogChanges(entry, outOfRange, skipped)
    local line = entry and ("next: " .. entry.buff .. " on " .. BuffBot.NameOf(entry.unit))
        or ("nothing to cast: " .. QuietReason(outOfRange))
    if line ~= lastLogged then
        lastLogged = line
        BuffBot.debug(line)
    end
    local skips = table.concat(skipped or {}, ", ")
    if skips ~= (lastSkipped or "") then
        lastSkipped = skips
        BuffBot.debug("skipped: " .. (skips ~= "" and skips or "nothing"))
    end
end

function BuffBot.CheckPlayerBuffs()
    BuffBot.UpdateThornsSharing()
    local missing, outOfRange, skipped = BuffBot.MissingBuffs()
    if outOfRange then StartRangePoll() end
    local entry = missing[1]
    -- In combat the list is always empty; leave the log as it was
    if not InCombatLockdown() then LogChanges(entry, outOfRange, skipped) end
    if not entry then
        if InCombatLockdown() then return end
        BuffBot.macroButton:Hide()
        return
    end
    local buff = entry.buff
    local poison = BuffBot.WeaponPoisons[buff]
    if entry.reminder then
        BuffBot.UpdateReminder(buff)
    elseif entry.item then
        BuffBot.UpdateItemMacro(entry.item)
    elseif poison then
        BuffBot.UpdateItemMacro(BuffBot.PoisonItem(buff), poison.invSlot)
    else
        BuffBot.UpdateMacro(buff, entry.unit, ShouldBloodrageFirst(buff) and "Bloodrage" or nil)
    end

    BuffBot.UpdateSuggestionList(missing)
end

local WEAPON_MAINHAND = 0                     --0,1,2 are mh,oh,ranged
local ENCHANT_IMBUE = 3 --enchantType: Temporary (2) is an oil or stone
local LOW_CHARGES = 10

-- Whether the weapon has an enchant of this type that isn't running low.
-- Oils and stones are Temporary and stack with weapon buffs on Forever.
-- Shaman imbues and Rogue poisons are both Imbue, so an oil or stone
-- never counts as either.
function BuffBot.HasWeaponEnchant(weaponSlot, enchantType)
    for _, enchant in ipairs(C_Item.GetWeaponEnchantInfo(weaponSlot or WEAPON_MAINHAND) or {}) do
        -- Expiring like a buff: under 5 minutes left (timeLeft is in ms), or
        -- low on charges. Enchants without charges report 0.
        local expiring = enchant.timeLeft < 300000 or (enchant.charges > 0 and enchant.charges < LOW_CHARGES)
        if enchant.hasEnchant and enchant.enchantType == enchantType and not expiring then
            return true
        end
    end
    return false
end

function BuffBot.UnitHasAssignedBuff(unit, buffString)
    if buffString == "" then return end
    if BuffBot.WeaponImbues[buffString] then
        return unit == "player" and BuffBot.HasWeaponEnchant(WEAPON_MAINHAND, ENCHANT_IMBUE)
    end
    local poison = BuffBot.WeaponPoisons[buffString]
    if poison then
        return unit == "player" and BuffBot.HasWeaponEnchant(poison.weaponSlot, ENCHANT_IMBUE)
    end

    local filter = BuffBot.OwnOnlyBuffs[buffString] and "HELPFUL|PLAYER" or nil
    local aura = C_UnitAuras.GetAuraDataBySpellName(unit, BuffBot.SpellName(buffString), filter)
    if aura ~= nil then
        -- Only the player's own buffs are refreshed early. Someone else's
        -- counts until it drops off, since refreshing it is their job.
        if aura.sourceUnit == "player" and (aura.duration > 0) and (aura.expirationTime > 0) then
            local timeLeft = aura.expirationTime - GetTime()
            if (timeLeft < aura.duration * REMINDER_DURA_MULTIPLIER) and (timeLeft < 300) then
                return false
            end
        end
        return true
    else
        return false
    end
end
