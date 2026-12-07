local _, BuffBot = ...

-- Raid members get blessings by role rather than class (docs/plan/SPEC.md).
-- Parties keep the class lists in BuffBot.BlessingPriority, except for a
-- tank or healer set in the group's roles (BuffBot.GroupRole).
local MIGHT, WISDOM, KINGS = "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings"

-- Blessings by role, best first. These are the defaults, which the Paladin
-- Blessings page can change (Lists.lua).
BuffBot.RoleLists = {
    tank = { KINGS, MIGHT, WISDOM },
    melee = { MIGHT, KINGS, WISDOM },
    ranged = { KINGS, WISDOM, MIGHT },
    caster = { WISDOM, KINGS, MIGHT },
    healer = { WISDOM, KINGS, MIGHT },
}

-- The blessings each role's list starts with off
BuffBot.RoleListsOff = {
    tank = { [WISDOM] = true },
    melee = { [WISDOM] = true },
    caster = { [MIGHT] = true },
    healer = { [MIGHT] = true },
}

-- The role a class has until something says otherwise. Hybrids default to
-- healer.
BuffBot.ClassDefaultRole = {
    WARRIOR = "melee",
    ROGUE = "melee",
    HUNTER = "ranged",
    MAGE = "caster",
    WARLOCK = "caster",
    PRIEST = "healer",
    DRUID = "healer",
    SHAMAN = "healer",
    PALADIN = "healer",
}

-- Forever's talent trees in tab order, by the group ID C_Traits gives each,
-- with their name and role, for the classes whose trees differ. The IDs are
-- LibSpecialization's (PROBE_RESULTS.md "Points per talent tree").
local TREES = {
    DRUID = { { 11328, "Balance", "caster" }, { 11347, "Feral", "tank" }, { 11340, "Restoration", "healer" } },
    SHAMAN = { { 11326, "Elemental", "caster" }, { 11363, "Enhancement", "melee" }, { 11362, "Restoration", "healer" } },
    PALADIN = { { 11486, "Holy", "healer" }, { 11541, "Protection", "tank" }, { 11559, "Retribution", "melee" } },
    WARRIOR = { { 11650, "Arms", "melee" }, { 11657, "Fury", "melee" }, { 11670, "Protection", "tank" } },
}

-- Each tree's role by group ID, by class
local TREE_ROLES = {}
for class, trees in pairs(TREES) do
    TREE_ROLES[class] = {}
    for _, tree in ipairs(trees) do TREE_ROLES[class][tree[1]] = tree[3] end
end

-- The points spent in each of a class's talent trees in a trait config, by
-- group ID, or nil when they can't be read. A tree with no points may be
-- missing. Config -1 keeps the last inspect until the next, so it's only
-- read when the answer for the member asked about comes.
local function TreePointsIn(config, class)
    local trees = TREE_ROLES[class]
    if not trees or not config or not C_Traits or not C_Traits.GetGroupCurrencyInfo then return nil end
    local info = C_Traits.GetConfigInfo(config)
    local tree = type(info) == "table" and type(info.treeIDs) == "table" and info.treeIDs[1]
    local groups = type(tree) == "number" and C_Traits.GetGroupDisplayInfoByTreeID(tree)
    if type(groups) ~= "table" then return nil end
    local ids = {}
    for _, group in ipairs(groups) do
        if trees[group.groupID] then table.insert(ids, group.groupID) end
    end
    if #ids == 0 then return nil end
    local points = {}
    for _, currency in ipairs(C_Traits.GetGroupCurrencyInfo(config, ids) or {}) do
        local first = type(currency.currencyInfos) == "table" and currency.currencyInfos[1]
        local spent = type(first) == "table" and first.spent
        if trees[currency.traitNodeGroupID] and type(spent) == "number" then
            points[currency.traitNodeGroupID] = spent
        end
    end
    return points
end

-- The role of the tree with the most points, or nil without points or when
-- trees of different roles tie for the most (Arms and Fury tied is melee)
local function TreeRole(class, points)
    if not points then return nil end
    local most = 0
    for _, spent in pairs(points) do most = math.max(most, spent) end
    if most == 0 then return nil end
    local role
    for group, spent in pairs(points) do
        if spent == most then
            local groupRole = TREE_ROLES[class][group]
            if role and role ~= groupRole then return nil end
            role = groupRole
        end
    end
    return role
end

-- Talents only one role takes, by class, checked in order: the first a
-- member has taken decides their role. The player reads their own and
-- announces it to the group (RoleSharing.lua); a Paladin reads other members'
-- by Inspect. IsPlayerSpell sees talents on Forever (PROBE_RESULTS.md,
-- Righteous Fury talent), and every rank answers to rank 1's ID. The IDs are
-- still to check in game (TESTING.md "Signature talents"). Forever's own
-- talents (Eclipse, Shifting Power, Primal Bite, Elemental Alacrity, Mental
-- Dexterity) are from warcraft.wiki.gg and Wowhead.
local SIGNATURES = {
    DRUID = {
        { role = "caster", ids = { 408248 } },  -- Eclipse
        -- Only pure cats take Shredding Attacks in PvE, so any rank places
        -- them, before Primal Bite (LibSpecialization uses it too, at 3/3)
        { role = "melee", ids = { 16966 } },    -- Shredding Attacks
        -- Primal Bite first: pure bears are rare, so most tanking Druids
        -- also have Shifting Power, and Primal Bite is what tells them apart
        -- Primal Bite has an ID per rank: 407995 rank 1, 1238070 rank 3 (seen
        -- in game 2026-12-02); rank 2's is still unknown
        { role = "tank", ids = { 407995, 1238070 } }, -- Primal Bite, the bear's medal talent
        { role = "melee", ids = { 1322605 } },  -- Shifting Power, the cat's
        { role = "healer", ids = { 18562 } },   -- Swiftmend
    },
    SHAMAN = {
        -- Deep talents first, then shallower ones that place a Shaman while
        -- leveling, which a deep build may have picked up from another tree
        -- (Nature's Swiftness is common in Elemental PvP builds)
        { role = "caster", ids = { 16166 } },        -- Lightning Mastery, the apex Elemental talent
        { role = "melee", ids = { 17364 } },         -- Stormstrike
        { role = "healer", ids = { 16194, 16188 } }, -- Tidal Mastery (Tier 4), Nature's Swiftness
        { role = "caster", ids = { 16578 } },        -- Elemental Alacrity, Tier 2
        { role = "melee", ids = { 415140 } },        -- Mental Dexterity, Tier 2
    },
    PALADIN = {
        -- Repentance first: it's deep Retribution, so a Shockadin (21/0/30
        -- with Oath of Light, seen 2026-12-04) is melee; one who wants Wisdom
        -- can set it themselves
        { role = "melee", ids = { 20066 } },             -- Repentance
        -- Oath of Light next: it's deep Holy, so it wins over the shallow
        -- Protection and Retribution talents a healer may also have taken
        { role = "healer", ids = { 1328548 } },          -- Oath of Light
        -- Shield Specialization is Tier 3, so a tank is placed while leveling.
        -- Forever's tree gives it as 20150, not Classic's rank 1 ID 20148.
        { role = "tank", ids = { 20925, 20150 } }, -- Holy Shield, Shield Specialization
        { role = "melee", ids = { 20375 } },             -- Seal of Command
    },
    WARRIOR = {
        { role = "tank", ids = { 23922 } },     -- Shield Slam
    },
}

-- Whether the player's class announces a role
function BuffBot.HasSignatures()
    return SIGNATURES[BuffBot.playerclass] ~= nil
end

-- A class's role from the first signature talent that has(id) says was
-- taken, or nil
local function SignatureRole(class, has)
    for _, signature in ipairs(SIGNATURES[class] or {}) do
        for _, id in ipairs(signature.ids) do
            if has(id) then return signature.role end
        end
    end
end

-- The player's own role from their signature talents, or else from the
-- talent tree with the most points. nil when neither says. A talent counts when the talent tree has it, which gives one
-- ID whatever the rank, as Inspect sees it; or when IsPlayerSpell knows the
-- ID, for a client without the tree. IsPlayerSpell alone misses a castable
-- talent past rank 1: Primal Bite's ranks each have their own ID, and a
-- trained higher rank hides rank 1's (PROBE_RESULTS.md, Battle Shout).
function BuffBot.SelfRole()
    local own = BuffBot.OwnTalents()
    local has = function(id) return (own and own[id]) or IsPlayerSpell(id) end
    return SignatureRole(BuffBot.playerclass, has)
        or TreeRole(BuffBot.playerclass, BuffBot.OwnTreePoints())
end

-- The group's roles that pick blessings; damage dealers fall through
local GROUP_ROLES = { TANK = "tank", HEALER = "healer" }

-- A unit's role from the group finder, or from the raid roster's combat role
-- where the client has no group finder API. Only tank and healer: members
-- are damage dealers until someone sets a role, so that one means nothing.
local function GroupRole(unit)
    if UnitGroupRolesAssigned then return GROUP_ROLES[UnitGroupRolesAssigned(unit)] end
    local index = tonumber(unit:match("^raid(%d+)$"))
    if index then return GROUP_ROLES[select(12, GetRaidRosterInfo(index)) or ""] end
    for i = 1, GetNumGroupMembers() do
        if UnitIsUnit("raid" .. i, unit) then
            return GROUP_ROLES[select(12, GetRaidRosterInfo(i)) or ""]
        end
    end
end

BuffBot.GroupRole = GroupRole

-- The group's units: raid1..N in a raid, the player among them, or
-- party1..N in a party, without the player
local function GroupUnits()
    local units = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do table.insert(units, "raid" .. i) end
    else
        for i = 1, GetNumSubgroupMembers() do table.insert(units, "party" .. i) end
    end
    return units
end

-- Roles seen from talent auras or Inspect, by GUID: { role, source, at,
-- shared }. An aura can drop (a Feral leaving cat form), but the talent behind
-- it stays. Shared ones came from another BuffBot Paladin. They expire after
-- SEEN_FOR, so a member who swapped spec is looked at again.
local roleByGUID = {}
local SEEN_FOR = 1800

-- When a member's group role last changed, by GUID. Roles seen before
-- that may belong to the build they swapped away from.
local roleChangedAt = {}

-- Roles members announced for themselves, by GUID (RoleSharing.lua)
local announcedByGUID = {}

local function See(guid, role, source, shared)
    roleByGUID[guid] = { role = role, source = source, at = GetTime(), shared = shared }
end

-- A member's seen role, or nil once it has expired. An expired member goes
-- back in the Inspect queue, started once the current step is done.
local function Seen(guid)
    local seen = roleByGUID[guid]
    if seen and GetTime() - seen.at >= SEEN_FOR then
        roleByGUID[guid] = nil
        seen = nil
        C_Timer.After(0, function() BuffBot.ResetInspectTries(guid) end)
    end
    return seen
end

-- A role another BuffBot Paladin saw age seconds ago, kept as if the player
-- had seen it then. A newer one already kept stands, and so does nothing that
-- has already expired.
function BuffBot.StoreSeenRole(guid, role, source, age)
    if not BuffBot.RoleLists[role] or age >= SEEN_FOR then return end
    local at = GetTime() - age
    local kept = roleByGUID[guid]
    if kept and kept.at > at then return end
    if roleChangedAt[guid] and roleChangedAt[guid] > at then return end
    roleByGUID[guid] = { role = role, source = source, at = at, shared = true }
end

-- The roles seen and not expired, own and shared: { guid, role, source, age }
function BuffBot.SeenRoles()
    local list = {}
    for guid in pairs(roleByGUID) do
        local seen = Seen(guid)
        if seen then
            table.insert(list, { guid = guid, role = seen.role, source = seen.source, age = GetTime() - seen.at })
        end
    end
    table.sort(list, function(a, b) return a.guid < b.guid end)
    return list
end

-- A member's announced role; nil clears it
function BuffBot.SetAnnouncedRole(guid, role)
    announcedByGUID[guid] = role
end

-- A unit's announced role, or nil
function BuffBot.AnnouncedRole(unit)
    local guid = UnitGUID(unit)
    return guid and announcedByGUID[guid]
end

-- Forgets announced roles of members no longer in the group (all of them
-- outside a group)
function BuffBot.ForgetAnnouncedRoles(present)
    for guid in pairs(announcedByGUID) do
        if not present[guid] then announcedByGUID[guid] = nil end
    end
end

-- Auras only a Druid's talents give: Moonkin for Balance, Leader of the Pack
-- for Feral. The auras also go on the Druid's party, so a Druid only counts
-- with their own.
local TALENT_AURAS = {
    { name = "Moonkin Form", role = "caster" },
    { name = "Moonkin Aura", role = "caster", own = true },
    { name = "Leader of the Pack", role = "melee", own = true },
}

-- A Druid's role from their talent auras. Party auras can't be read in
-- combat, so it waits until after.
local function AuraRole(unit, guid)
    if select(2, UnitClass(unit)) ~= "DRUID" or InCombatLockdown() then return nil end
    for _, talentAura in ipairs(TALENT_AURAS) do
        local aura = C_UnitAuras.GetAuraDataBySpellName(unit, BuffBot.SpellName(talentAura.name))
        if aura and (not talentAura.own or (aura.sourceUnit and UnitIsUnit(aura.sourceUnit, unit))) then
            See(guid, talentAura.role, "aura")
            BuffBot.ShareSeenRole(guid, talentAura.role, "aura")
            BuffBot.debug("role: " .. BuffBot.NameOf(unit) .. " is " .. talentAura.role .. " (" .. talentAura.name .. ")")
            return talentAura.role
        end
    end
end

--------------- INSPECT ----------------
-- The last layer, for hybrids nothing cheaper has placed: their talents, by
-- Inspect, one member at a time (docs/plan/SPEC.md "Inspect queue").

local INSPECT_INTERVAL = 1.5 -- seconds between inspects
local INSPECT_WAIT = 5 -- seconds to wait for INSPECT_READY before moving on
local INSPECT_TRIES = 3 -- inspects per member before giving up for the session
-- With other BuffBot Paladins, the queue starts up to this many seconds
-- later at random, so one of them usually inspects and shares the result
-- before the others start
local INSPECT_SPREAD = 3

-- The talent config Inspect fills in, read like the player's own
-- (TESTING.md "Talents through C_Traits")
local INSPECT_CONFIG = -1

-- The spell IDs of the talents taken in a trait config, as a set, and as a
-- list of { id, rank }; nil when they can't be read (no C_Traits, or the
-- config isn't filled in yet)
local function TalentsIn(config)
    if not C_Traits or not config then return nil end
    local info = C_Traits.GetConfigInfo(config)
    if not info or not info.treeIDs then return nil end
    local talents, list = {}, {}
    for _, tree in ipairs(info.treeIDs) do
        for _, node in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
            local nodeInfo = C_Traits.GetNodeInfo(config, node)
            local entry = nodeInfo and nodeInfo.activeEntry
            if entry and (nodeInfo.currentRank or 0) > 0 then
                local entryInfo = C_Traits.GetEntryInfo(config, entry.entryID)
                local definition = entryInfo and C_Traits.GetDefinitionInfo(entryInfo.definitionID)
                if definition and definition.spellID then
                    talents[definition.spellID] = true
                    table.insert(list, { id = definition.spellID, rank = nodeInfo.currentRank })
                end
            end
        end
    end
    if #list == 0 then return nil end
    return talents, list
end

-- The player's talents from their talent tree, as a set, read once until
-- their spells change (BuffBot.ForgetOwnTalents); nil when unreadable
local ownTalents, ownTalentsRead = nil, false
function BuffBot.OwnTalents()
    if not ownTalentsRead then
        ownTalents = TalentsIn(C_ClassTalents and C_ClassTalents.GetActiveConfigID())
        ownTalentsRead = true
    end
    return ownTalents
end

-- The points in the player's talent trees, as TreePointsIn, read once
-- until their spells change
local ownPoints, ownPointsRead = nil, false
function BuffBot.OwnTreePoints()
    if not ownPointsRead then
        ownPoints = TreePointsIn(C_ClassTalents and C_ClassTalents.GetActiveConfigID(), BuffBot.playerclass)
        ownPointsRead = true
    end
    return ownPoints
end

-- Talents learned, reset or swapped: read them again when next asked
function BuffBot.ForgetOwnTalents()
    ownTalentsRead = false
    ownPointsRead = false
end

local function InspectConfig()
    return Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID or INSPECT_CONFIG
end

-- The inspected member's talents, as TalentsIn
local function InspectedTalents()
    return TalentsIn(InspectConfig())
end

-- The inspected member's role: their signature talents, or else the talent
-- tree with the most points
local function InspectedRole(class, talents)
    return SignatureRole(class, function(id) return talents[id] end)
        or TreeRole(class, TreePointsIn(InspectConfig(), class))
end

local HYBRIDS = { DRUID = true, SHAMAN = true, PALADIN = true }

local tries = {} -- GUID -> inspects tried
local pending -- { guid, at } for the inspect waiting on INSPECT_READY
local inspecting = false -- the queue's timer is running
local debugInspect -- { guid, name, class } that /bb debug talents waits on

local function AnyMainTank()
    for _, unit in ipairs(GroupUnits()) do
        if GetPartyAssignment("MAINTANK", unit) then return true end
    end
    return false
end

-- Inspecting only matters to a Paladin buffing the group whose blessings
-- depend on role: in a party, or in a raid anything but Kings' slot, or alone
local function Inspects()
    if BuffBot.playerclass ~= "PALADIN" or not IsInGroup() or not BuffBot.config.GROUP_BUFFING
        or BuffBot.InPvP() then
        return false
    end
    return not (BuffBot.Coordinating() and BuffBot.MySlot() == "K")
end

-- Someone's talents, opened with "View Talents" from the Inspect window,
-- show in the player's own talent window, PlayerSpellsFrame, which follows
-- any new inspect (probe, 2026-11-25). Your own talents and spellbook in it
-- don't hold the queue up, on a client that can tell them apart.
local function InspectingTalents()
    local frame = PlayerSpellsFrame
    if not (frame and frame:IsShown()) then return false end
    if frame.IsInspecting then return frame:IsInspecting() == true end
    return true
end

-- The windows the queue waits on start it again when they close. Both come
-- from load-on-demand add-ons, so each is hooked once it exists.
local hookedWindows = {}
function BuffBot.HookInspectWindows()
    for _, name in ipairs({ "InspectFrame", "PlayerSpellsFrame" }) do
        local frame = _G[name]
        if frame and not hookedWindows[name] then
            hookedWindows[name] = true
            frame:HookScript("OnHide", function() BuffBot.StartInspecting() end)
        end
    end
end

-- Whether the queue may inspect now: Inspects, and not in combat, while a
-- hello settles or while the player has the Inspect window open. When not,
-- also the reason, for /bb debug.
local function MayInspect()
    -- Not a Paladin buffing the raid: nothing to report
    if not Inspects() then return false end
    if InCombatLockdown() then return false, "in combat" end
    -- A hello's answers bring the roles the other Paladins have seen
    if BuffBot.BlessingsOnHold() then return false, "waiting for the other Paladins' answers" end
    -- /bb debug talents is waiting on an inspect of its own
    if debugInspect then return false, "/bb debug talents is inspecting" end
    if InspectFrame and InspectFrame:IsShown() then return false, "the Inspect window is open" end
    if InspectingTalents() then return false, "someone's talents are open" end
    return true
end

-- Group members still waiting to be inspected: hybrids, and Warriors when
-- nobody is marked main tank, whose role only comes from their class
local function Waiting()
    local units, tanksMarked = {}, nil
    for _, unit in ipairs(GroupUnits()) do
        local class = select(2, UnitClass(unit))
        if class == "WARRIOR" and tanksMarked == nil then tanksMarked = AnyMainTank() end
        local guid = UnitGUID(unit)
        if guid and not UnitIsUnit(unit, "player") and (HYBRIDS[class] or (class == "WARRIOR" and not tanksMarked))
            and (tries[guid] or 0) < INSPECT_TRIES and select(2, BuffBot.RoleOf(unit)) == "class" then
            table.insert(units, unit)
        end
    end
    return units
end

local function StopInspect()
    if pending then ClearInspectPlayer() end
    pending = nil
end

-- One step of the queue: wait for an answer, or inspect the next member in
-- range. Stops when nobody in range is left; the next roster change or the
-- end of combat starts it again.
-- The names of units, for /bb debug
local function Names(units)
    local names = {}
    for _, unit in ipairs(units) do table.insert(names, BuffBot.NameOf(unit)) end
    return table.concat(names, ", ")
end

-- Why the queue stopped with members still waiting, for /bb debug
local function DebugStopped(reason)
    if not reason then return end
    local waiting = Waiting()
    if #waiting > 0 then
        BuffBot.debug("inspect: stopped, " .. reason .. "; waiting: " .. Names(waiting))
    end
end

local function InspectStep()
    inspecting = false
    local may, reason = MayInspect()
    if not may then
        DebugStopped(reason)
        return StopInspect()
    end
    if pending and GetTime() - pending.at < INSPECT_WAIT then
        inspecting = true
        return C_Timer.After(INSPECT_INTERVAL, InspectStep)
    end
    if pending then BuffBot.debug("inspect: no answer in " .. INSPECT_WAIT .. " s") end
    StopInspect()
    local waiting = Waiting()
    for _, unit in ipairs(waiting) do
        if CanInspect(unit) then
            local guid = UnitGUID(unit)
            tries[guid] = (tries[guid] or 0) + 1
            pending = { guid = guid, at = GetTime() }
            NotifyInspect(unit)
            BuffBot.debug("inspect: asking " .. BuffBot.NameOf(unit) .. " (try " .. tries[guid] .. " of " .. INSPECT_TRIES .. ")")
            inspecting = true
            return C_Timer.After(INSPECT_INTERVAL, InspectStep)
        end
    end
    DebugStopped("CanInspect is false for everyone")
end

function BuffBot.StartInspecting()
    if inspecting then return end
    local may, reason = MayInspect()
    if not may then return DebugStopped(reason) end
    inspecting = true
    local spread = BuffBot.Coordinating() and math.random() * INSPECT_SPREAD or 0
    C_Timer.After(INSPECT_INTERVAL + spread, InspectStep)
end

-- The group unit with this GUID now, or nil once they've left
local function GroupUnitOf(guid)
    for _, unit in ipairs(GroupUnits()) do
        if UnitGUID(unit) == guid then return unit end
    end
end

-- The answer to the queue's inspect, not to anyone else's. The roster may
-- have moved the member to another unit since the inspect went out.
function BuffBot.InspectReady(guid)
    if debugInspect and guid == debugInspect.guid then return BuffBot.DebugInspectReady() end
    if not pending or guid ~= pending.guid then return end
    local unit = GroupUnitOf(guid)
    local talents = unit and InspectedTalents()
    if talents then
        local role = InspectedRole(select(2, UnitClass(unit)), talents)
        if role then
            See(guid, role, "inspect")
            BuffBot.ShareSeenRole(guid, role, "inspect")
        else
            -- Their talents were read and place them nowhere, not even by
            -- points (none spent, or a tie): asking again won't change
            -- that, so the class default stands
            tries[guid] = INSPECT_TRIES
        end
        BuffBot.debug("role: " .. BuffBot.NameOf(unit) .. " is " .. (role or "unknown") .. " (Inspect)")
    else
        BuffBot.debug("inspect: answer came, but no talents could be read")
    end
    StopInspect()
    BuffBot.CheckPlayerBuffs()
end

-- After zoning, members still unplaced get their tries back. A member inside
-- an instance doesn't answer an inspect from outside it (TESTING.md "Inspect
-- at any range"), so their tries may have run out while the player was
-- elsewhere.
function BuffBot.ZonedForInspect()
    for guid in pairs(tries) do
        if not roleByGUID[guid] then tries[guid] = nil end
    end
    BuffBot.StartInspecting()
end

-- A member whose seen role expired gets their tries back, and the queue
-- starts again
function BuffBot.ResetInspectTries(guid)
    tries[guid] = nil
    BuffBot.StartInspecting()
end

-- A member's group role changed (ROLE_CHANGED_INFORM gives their name).
-- Forever sets it from the build on a dual spec swap between healer or tank
-- and damage, so the role seen before may be stale: drop it, and inspect
-- them again unless the new group role places them. A swap between two
-- damage builds sends nothing; the seen role's expiry covers that.
function BuffBot.GroupRoleChanged(name)
    for _, unit in ipairs(GroupUnits()) do
        local guid = UnitGUID(unit)
        if guid and GetUnitName(unit, true) == name and not UnitIsUnit(unit, "player") then
            BuffBot.debug("role: " .. name .. "'s group role changed; inspecting them again")
            roleByGUID[guid] = nil
            roleChangedAt[guid] = GetTime()
            BuffBot.ResetInspectTries(guid)
            return
        end
    end
end

-- How many members are waiting to be inspected; none when the player
-- doesn't inspect at all (not a Paladin buffing the group, or in Kings' slot)
function BuffBot.InspectsWaiting()
    if not Inspects() then return 0 end
    return #Waiting()
end

-- Forgets the roles of members who left the group, and inspects newcomers
function BuffBot.UpdateRoles()
    local present = {}
    for _, unit in ipairs(GroupUnits()) do
        local guid = UnitGUID(unit)
        if guid then present[guid] = true end
    end
    for guid in pairs(roleByGUID) do
        if not present[guid] then roleByGUID[guid] = nil end
    end
    for guid in pairs(tries) do
        if not present[guid] then tries[guid] = nil end
    end
    for guid in pairs(roleChangedAt) do
        if not present[guid] then roleChangedAt[guid] = nil end
    end
    BuffBot.StartInspecting()
end

-- A unit's role and where it came from: the manual list, then the main-tank
-- mark and the group's role, then the role the member announced (or, for the
-- player, their own talents), then talent auras or Inspect (the player's own
-- or another Paladin's, "shared"), then the class default
function BuffBot.RoleOf(unit)
    local manual = BuffBot.config.ROLES and BuffBot.config.ROLES[GetUnitName(unit, true) or ""]
    if manual then return manual, "manual" end
    if GetPartyAssignment("MAINTANK", unit) then return "tank", "mark" end
    local groupRole = GroupRole(unit)
    if groupRole then return groupRole, "group" end
    local announced = BuffBot.AnnouncedRole(unit)
    if announced then return announced, "announced" end
    -- The player knows their own talents better than anyone who saw them
    local isPlayer = UnitIsUnit(unit, "player")
    if isPlayer then
        local role = BuffBot.SelfRole()
        if role then return role, "talents" end
    end
    if IsInGroup() and not isPlayer then
        local guid = UnitGUID(unit)
        local seen = guid and Seen(guid)
        if seen then return seen.role, seen.shared and "shared" or seen.source end
        local auraRole = guid and AuraRole(unit, guid)
        if auraRole then return auraRole, "aura" end
    end
    return BuffBot.ClassDefaultRole[select(2, UnitClass(unit))], "class"
end

-- The group members whose name contains text, ignoring case, as full names.
-- An exact match wins over partial ones.
local function MatchMembers(text, names)
    text = text:lower()
    local matches = {}
    for _, name in ipairs(names) do
        if name:lower() == text then return { name } end
        if name:lower():find(text, 1, true) then table.insert(matches, name) end
    end
    table.sort(matches)
    return matches
end

local function GroupNames()
    local names = {}
    if not IsInGroup() then return names end
    if not IsInRaid() then table.insert(names, GetUnitName("player", true)) end
    for _, unit in ipairs(GroupUnits()) do
        local name = GetUnitName(unit, true)
        if name then table.insert(names, name) end
    end
    return names
end

local USAGE = "BuffBot: /bb role <name> <tank|melee|ranged|caster|healer> sets a group member's role until you log out; /bb role <name> clears it."

-- /bb role <name> [role]. Names are matched against the group; clearing also
-- matches names saved earlier.
function BuffBot.RoleCommand(args)
    -- The last word is the role when it names one; the rest is the name
    local text, role = args:match("^(.-)%s+(%S+)$")
    role = role and role:lower()
    if not (role and BuffBot.RoleLists[role]) then text, role = args, "" end
    text = text:match("^%s*(.-)%s*$")
    if text == "" then return print(USAGE) end

    local names = GroupNames()
    if role == "" then
        for name in pairs(BuffBot.config.ROLES) do
            if not BuffBot.IndexOf(name, names) then table.insert(names, name) end
        end
    end
    local matches = MatchMembers(text, names)
    if #matches == 0 then
        return print("BuffBot: no group member matches \"" .. text .. "\".")
    end
    if #matches > 1 then
        return print("BuffBot: \"" .. text .. "\" matches " .. table.concat(matches, ", ") .. ".")
    end

    local name = matches[1]
    if role == "" then
        BuffBot.config.ROLES[name] = nil
        print("BuffBot: " .. name .. "'s role is back to automatic.")
    else
        BuffBot.config.ROLES[name] = role
        print("BuffBot: " .. name .. " is " .. role .. ".")
    end
    BuffBot.CheckPlayerBuffs()
end

--------------- DEBUG REPORT ----------------

local function TalentName(id)
    local info = C_Spell.GetSpellInfo(id)
    return info and info.name or "?"
end

-- One line per signature entry: its role, then each talent with whether
-- has(id) says it was taken
local function SignatureLines(class, has)
    local lines = {}
    for i, signature in ipairs(SIGNATURES[class] or {}) do
        local talents = {}
        for _, id in ipairs(signature.ids) do
            table.insert(talents, TalentName(id) .. " " .. id .. (has(id) and " TAKEN" or " no"))
        end
        table.insert(lines, "  " .. i .. ". " .. signature.role .. ": " .. table.concat(talents, ", "))
    end
    return lines
end

-- The points per talent tree and the role they give, in one line
local function TreeLine(class, points)
    if not TREES[class] then return "  Points per tree: not used for this class" end
    if not points then return "  Points per tree: couldn't be read" end
    local texts = {}
    for _, tree in ipairs(TREES[class]) do
        table.insert(texts, tree[2] .. " (" .. tree[3] .. ") " .. (points[tree[1]] or 0))
    end
    return "  Points per tree: " .. table.concat(texts, ", ") .. "; most gives "
        .. (TreeRole(class, points) or "none")
end

local DEBUG_INSPECT_WAIT = 5 -- seconds before /bb debug talents stops waiting

-- /bb debug talents: the player's signature talents and the role they give,
-- then, with another player targeted, the same for them once an inspect of
-- their talents comes back
function BuffBot.TalentsReport()
    local class = BuffBot.playerclass
    print("BuffBot talents (" .. class .. "), checked in order, first taken wins:")
    if not SIGNATURES[class] then print("  no signature talents for this class") end
    local tree = BuffBot.OwnTalents()
    local has = function(id) return (tree and tree[id]) or IsPlayerSpell(id) end
    for _, line in ipairs(SignatureLines(class, has)) do print(line) end
    print(TreeLine(class, BuffBot.OwnTreePoints()))
    local role, source = BuffBot.RoleOf("player")
    print("Your role: " .. (role or "none") .. " (" .. source .. ")"
        .. (BuffBot.SelfRole() and "" or "; no signature taken and no tree ahead, so nothing is announced"))
    -- Every talent taken, with the ID the talent tree gives it, to check the
    -- table's IDs against
    local _, own = TalentsIn(C_ClassTalents and C_ClassTalents.GetActiveConfigID())
    if own then
        local names = {}
        for _, talent in ipairs(own) do
            table.insert(names, TalentName(talent.id) .. " " .. talent.id .. " (rank " .. talent.rank .. ")"
                .. (IsPlayerSpell(talent.id) and "" or " not seen by IsPlayerSpell"))
        end
        table.sort(names)
        print("Your talents: " .. table.concat(names, ", "))
    else
        print("Your talents: couldn't be read from your talent tree")
    end

    if not UnitExists("target") or not UnitIsPlayer("target") or UnitIsUnit("target", "player") then
        print("Target another player and run this again to read their talents.")
        return
    end
    local name = GetUnitName("target", true)
    if InCombatLockdown() then return print("Can't inspect " .. name .. " in combat.") end
    if not CanInspect("target") then return print("Can't inspect " .. name .. ": out of range?") end
    local guid = UnitGUID("target")
    debugInspect = { guid = guid, name = name, class = select(2, UnitClass("target")) }
    if pending then StopInspect() end
    NotifyInspect("target")
    print("Inspecting " .. name .. "...")
    C_Timer.After(DEBUG_INSPECT_WAIT, function()
        if not debugInspect or debugInspect.guid ~= guid then return end
        debugInspect = nil
        print("No answer from inspecting " .. name .. ".")
        BuffBot.StartInspecting()
    end)
end

-- The answer to /bb debug talents' inspect: the target's signature talents
-- and the role they give
function BuffBot.DebugInspectReady()
    local target = debugInspect
    debugInspect = nil
    local talents = InspectedTalents()
    local points = TreePointsIn(InspectConfig(), target.class)
    ClearInspectPlayer()
    if not talents then
        print("Inspected " .. target.name .. ", but no talents could be read.")
    else
        local count = 0
        for _ in pairs(talents) do count = count + 1 end
        print(target.name .. " (" .. target.class .. "), " .. count .. " talents read:")
        if not SIGNATURES[target.class] then print("  no signature talents for this class") end
        local has = function(id) return talents[id] end
        for _, line in ipairs(SignatureLines(target.class, has)) do print(line) end
        print(TreeLine(target.class, points))
        print("Their role from talents: " .. (SignatureRole(target.class, has) or TreeRole(target.class, points)
            or "none"))
    end
    BuffBot.StartInspecting()
end
