local _, BuffBot = ...

-- Thorns strength shared between BuffBot Druids (TODO 55), so only the one
-- with the strongest Thorns offers it on the group's tanks.
--   BT:v1:<strength>   a Druid's Thorns damage as it would be now, rounded;
--                      "?" while the Druid doesn't know its strength;
--                      "-" when the Druid stops offering Thorns on tanks
--   BT?:v1             a Druid who just joined or zoned asks for everyone's
-- Druids send these while they buff the group, in a group, outside PvP.
-- Clients before this version ignore them.

local VERSION = "1"
local UNKNOWN = "?" -- clients up to 2.8.5 read it as "-"
local ANSWER_DELAY = 2 -- answers go out at random within this many seconds
local ZONE_DELAY = 5 -- seconds after a loading screen before sharing again
local ROSTER_WAIT = 2 -- seconds before a message from outside the roster is tried again

local sharing = false -- sending, at the last check
local sent = nil -- the strength last sent, nil for none
local lastSentAt = -1
local unsent, requestUnsent = false, false
local strengthOf = {} -- other Druids' strengths or UNKNOWN, by full name

local function Me()
    return GetUnitName("player", true)
end

local function GroupUnits()
    local units = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do table.insert(units, "raid" .. i) end
    else
        for i = 1, GetNumSubgroupMembers() do table.insert(units, "party" .. i) end
    end
    return units
end

local function UnitNamed(name)
    for _, unit in ipairs(GroupUnits()) do
        if GetUnitName(unit, true) == name then return unit end
    end
end

local function Send(text)
    local channel = IsInRaid() and "RAID" or "PARTY"
    if BuffBot.MessagingLocked() then
        BuffBot.debug("held on " .. channel .. " until the messaging lockdown lifts:", text)
        BuffBot.WaitForMessaging()
        return false
    end
    local result = select(-1, C_ChatInfo.SendAddonMessage(BuffBot.MESSAGE_PREFIX, text, channel))
    BuffBot.debug("sent on " .. channel .. ":", text, result ~= 0 and ("(failed: " .. tostring(result) .. ")") or "")
    return result == 0
end

local function Rounded(strength)
    return strength and math.floor(strength + 0.5)
end

local function Shares()
    return BuffBot.playerclass == "DRUID" and BuffBot.ThornsOnTanks() and IsInGroup() and not BuffBot.InPvP()
end

-- Sends the player's strength: always when forced (an answer), else only
-- when it moved by a point. Without one, "?" takes back what others may have
-- heard before a /reload or respec, so they don't leave the tanks to this Druid.
local function Announce(force)
    local strength = Rounded(BuffBot.OwnStrength("Thorns", GroupUnits()))
    if not strength then
        if not force and not sent then return end
        sent, lastSentAt = nil, GetTime()
        unsent = not Send("BT:v" .. VERSION .. ":" .. UNKNOWN)
        return
    end
    if not force and sent and math.abs(strength - sent) < 1 then return end
    sent, lastSentAt = strength, GetTime()
    unsent = not Send("BT:v" .. VERSION .. ":" .. strength)
end

local function Request()
    requestUnsent = not Send("BT?:v" .. VERSION)
end

-- Answers a request after a random delay, unless the strength went out since
local function Answer()
    if not sharing then return end
    local heardAt = GetTime()
    C_Timer.After(math.random() * ANSWER_DELAY, function()
        if lastSentAt >= heardAt then return end
        Announce(true)
    end)
end

-- Starts or stops sharing as the group and settings change, forgets Druids
-- who left, and sends the strength once it moves. Sends only out of combat,
-- where buffs come and go too often; leaving combat checks again. Runs on
-- every buff check, so a flask or a gear swap goes out.
function BuffBot.UpdateThornsSharing()
    if not IsInGroup() then
        strengthOf = {}
    else
        for name in pairs(strengthOf) do
            if not UnitNamed(name) then strengthOf[name] = nil end
        end
    end
    local shares = Shares()
    if not shares then
        -- Still in the group: tell the others to stop waiting on this Druid
        if sharing and IsInGroup() and not BuffBot.InPvP() then Send("BT:v" .. VERSION .. ":-") end
        sharing, sent, unsent, requestUnsent = false, nil, false, false
        return
    end
    if InCombatLockdown() then return end
    if not sharing then
        sharing = true
        Request()
        Announce(true)
        return
    end
    Announce(false)
end

-- Sends what the game refused again, as it is now
function BuffBot.ResendThorns()
    if not sharing then return end
    if unsent then Announce(true) end
    if requestUnsent then Request() end
end

-- Asks for the others' strengths and sends the player's again, in case a
-- message was lost to someone's loading screen. In combat it waits for the end.
local function ShareAgain()
    if not sharing then return end
    unsent, requestUnsent = true, true
    if not InCombatLockdown() then BuffBot.ResendThorns() end
end

-- After a loading screen, once the others have had time to finish theirs
function BuffBot.ZonedForThorns()
    C_Timer.After(ZONE_DELAY, ShareAgain)
end

-- On a ready check every Druid sends its strength, so nobody has to ask
function BuffBot.ReadyCheckForThorns()
    Answer()
end

local function Beats(name, theirs, me, mine)
    if theirs == UNKNOWN then return not mine and name < me end
    return not mine or theirs > mine or (theirs == mine and name < me)
end

-- Whether the player offers Thorns on the tanks: no BuffBot Druid in view
-- has a stronger Thorns, and on a tie the first by name takes them. A Druid
-- who's dead, offline or out of view doesn't count, so the next one takes
-- over. A known strength beats an unknown one, and two unknown ones tie.
function BuffBot.TakesTankThorns()
    local mine = Rounded(BuffBot.OwnStrength("Thorns"))
    local me = Me()
    for name, theirs in pairs(strengthOf) do
        local unit = UnitNamed(name)
        if unit and UnitIsConnected(unit) and UnitIsVisible(unit) and not UnitIsDeadOrGhost(unit)
                and Beats(name, theirs, me, mine) then
            return false, name
        end
    end
    return true
end

-- Handles the Thorns messages. Says whether the message was one, which
-- nothing else reads.
function BuffBot.OnThornsMessage(text, sender, retried)
    local kind, version, body = text:match("^(BT%??):v(%d+):?(.*)$")
    if not kind then return false end
    if sender == Me() or version ~= VERSION then return true end
    local unit = UnitNamed(sender)
    if not unit then
        -- The roster may not show someone who has just joined yet
        if not retried then
            C_Timer.After(ROSTER_WAIT, function() BuffBot.OnThornsMessage(text, sender, true) end)
        end
        return true
    end
    if kind == "BT?" then
        Answer()
    elseif select(2, UnitClass(unit)) == "DRUID" then
        strengthOf[sender] = body == UNKNOWN and UNKNOWN or tonumber(body)
        BuffBot.CheckPlayerBuffs()
    end
    return true
end

-- For /bb debug messaging
function BuffBot.ThornsReport()
    if BuffBot.playerclass ~= "DRUID" and not next(strengthOf) then return end
    local mine = sharing and (sent and ("sent " .. sent) or "sent as unknown, your Thorns not seen yet")
        or "not sharing, only while buffing the group"
    print("  Thorns strength: " .. mine .. ((unsent or requestUnsent) and ", waiting to resend" or ""))
    local heard = {}
    for name, strength in pairs(strengthOf) do table.insert(heard, name .. " " .. (strength == UNKNOWN and "unknown" or strength)) end
    table.sort(heard)
    print("  Thorns heard: " .. (#heard > 0 and table.concat(heard, ", ") or "none"))
    local takes, by = BuffBot.TakesTankThorns()
    print("  Thorns on tanks: " .. (takes and "you" or (by .. " has the stronger Thorns")))
end
