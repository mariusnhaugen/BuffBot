local _, BuffBot = ...

-- Roles shared over add-on messages (docs/plan/SPEC.md "Shared roles"), so
-- every BuffBot Paladin works from the same roles and only one of them
-- inspects each member.
--   BR:v1:<role>   a hybrid's own role, from its signature talents; "-" clears
--   BR?:v1         a Paladin in a party asks for roles. In a raid the
--                  coordination hello (BB?) asks instead.
--   BS:v1:<guid>=<role>/<a|i>/<age>,...   roles a Paladin saw on others, from
--                  an aura or Inspect, and how many seconds ago, in a raid
-- Clients before 2.8 only read BB messages, so they ignore these.

local VERSION = "1"
local ANSWER_DELAY = 2 -- answers go out at random within this many seconds
local RESEND_DELAY = 2
local ROSTER_WAIT = 2 -- seconds before a message from outside the roster is tried again
local TALENT_WAIT = 1 -- talent changes come in bursts; check once after
local MAX_LENGTH = 255
local SOURCES = { a = "aura", i = "inspect" }
local SOURCE_CODES = { aura = "a", inspect = "i" }

local grouped = false -- in a group, outside PvP, at the last check
local announced = nil -- the role last announced, nil for none
local lastAnnounceAt = -1
local announceUnsent, requestUnsent = false, false
local resendPending, talentCheckPending = false, false

local function Me()
    return GetUnitName("player", true)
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

local function ScheduleResend()
    -- A lockdown's end resends instead (BuffBot.WaitForMessaging)
    if resendPending or InCombatLockdown() or BuffBot.MessagingLocked() then return end
    resendPending = true
    C_Timer.After(RESEND_DELAY, function()
        resendPending = false
        BuffBot.ResendRoles()
    end)
end

-- Sends the player's role: always when forced (an answer), else only when it
-- changed. Nothing while there's no role and none was announced.
local function Announce(force)
    if not grouped or not BuffBot.HasSignatures() then return end
    local role = BuffBot.SelfRole()
    if role == nil and announced == nil then return end
    if role == announced and not force then return end
    announced = role
    lastAnnounceAt = GetTime()
    announceUnsent = not Send("BR:v" .. VERSION .. ":" .. (role or "-"))
    if announceUnsent then ScheduleResend() end
end

local function Request()
    requestUnsent = not Send("BR?:v" .. VERSION)
    if requestUnsent then ScheduleResend() end
end

-- A Paladin buffing the group wants everyone's roles
local function WantsRoles()
    return BuffBot.playerclass == "PALADIN" and BuffBot.config.GROUP_BUFFING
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

-- Joining a group announces the player's role, and in a party a Paladin
-- asks for everyone's (in a raid, its coordination hello asks). Members who
-- left lose their announced role. Runs on roster changes.
function BuffBot.UpdateRoleSharing()
    local inGroup = IsInGroup() and not BuffBot.InPvP()
    if not inGroup then
        grouped, announced = false, nil
        announceUnsent, requestUnsent = false, false
        BuffBot.ForgetAnnouncedRoles({})
        return
    end
    local present = {}
    for _, unit in ipairs(GroupUnits()) do
        local guid = UnitGUID(unit)
        if guid then present[guid] = true end
    end
    BuffBot.ForgetAnnouncedRoles(present)
    if grouped then return end
    grouped = true
    Announce(true)
    if WantsRoles() and not IsInRaid() then Request() end
end

-- Talents learned, reset or swapped: announce once the burst is over
function BuffBot.TalentsChanged()
    if talentCheckPending or not grouped then return end
    talentCheckPending = true
    C_Timer.After(TALENT_WAIT, function()
        talentCheckPending = false
        Announce(false)
    end)
end

-- Answers a request after a random delay, unless the role went out since
local function Answer()
    if not grouped or not BuffBot.HasSignatures() then return end
    local heardAt = GetTime()
    C_Timer.After(math.random() * ANSWER_DELAY, function()
        if lastAnnounceAt >= heardAt then return end
        Announce(true)
    end)
end

-- Sends one role the player saw, for the other BuffBot Paladins
function BuffBot.ShareSeenRole(guid, role, source)
    if not BuffBot.Coordinating() then return end
    Send("BS:v" .. VERSION .. ":" .. guid .. "=" .. role .. "/" .. SOURCE_CODES[source] .. "/0")
end

-- Sends every role seen, own and shared, in as few messages as fit. A send
-- the game refuses is dropped: the newcomer inspects for itself.
function BuffBot.SendSeenRoles()
    if not BuffBot.Coordinating() then return end
    local header = "BS:v" .. VERSION .. ":"
    local entries = {}
    local function Flush()
        if #entries > 0 then Send(header .. table.concat(entries, ",")) end
        entries = {}
    end
    for _, seen in ipairs(BuffBot.SeenRoles()) do
        local entry = seen.guid .. "=" .. seen.role .. "/" .. SOURCE_CODES[seen.source] .. "/"
            .. math.floor(seen.age)
        if #header + #table.concat(entries, ",") + #entry + 1 > MAX_LENGTH then Flush() end
        table.insert(entries, entry)
    end
    Flush()
end

local function StoreSeen(body)
    for guid, role, code, age in body:gmatch("([^,=]+)=(%a+)/(%a)/(%d+)") do
        if SOURCES[code] then BuffBot.StoreSeenRole(guid, role, SOURCES[code], tonumber(age)) end
    end
end

-- Handles the role messages, and answers the coordination hello for roles.
-- Says whether the message was a role message, which nothing else reads.
function BuffBot.OnRoleMessage(text, sender, retried)
    if sender == Me() then return text:match("^B[RS]") ~= nil end
    if text:match("^BB%?:") then
        Answer()
        return false
    end
    local kind, version, body = text:match("^(B[RS]%??):v(%d+):?(.*)$")
    if not kind then return false end
    if version ~= VERSION then return true end
    local unit = UnitNamed(sender)
    if not unit then
        -- The roster may not show someone who has just joined yet
        if not retried then
            C_Timer.After(ROSTER_WAIT, function() BuffBot.OnRoleMessage(text, sender, true) end)
        end
        return true
    end
    if kind == "BR?" then
        Answer()
    elseif kind == "BR" then
        local guid = UnitGUID(unit)
        if guid and (body == "-" or BuffBot.RoleLists[body]) then
            BuffBot.SetAnnouncedRole(guid, body ~= "-" and body or nil)
            BuffBot.CheckPlayerBuffs()
        end
    elseif kind == "BS" and IsInRaid() and select(2, UnitClass(unit)) == "PALADIN" then
        -- Roles for other members only count from a Paladin, who works them out
        StoreSeen(body)
        BuffBot.CheckPlayerBuffs()
    end
    return true
end

-- Sends what the game refused again, as it is now
function BuffBot.ResendRoles()
    if not grouped then return end
    if announceUnsent then Announce(true) end
    if requestUnsent then Request() end
end

-- /bb debug messaging: where role messages go, what the player last
-- announced, and what they've heard from the group
function BuffBot.MessagingReport()
    print("BuffBot messaging (prefix " .. BuffBot.MESSAGE_PREFIX .. "):")
    local channel = not IsInGroup() and "none, not in a group" or BuffBot.InPvP() and "none, in PvP"
        or IsInRaid() and "RAID" or "PARTY"
    print("  Channel: " .. channel .. (BuffBot.MessagingLocked() and ", messages held by a messaging lockdown" or ""))
    if not BuffBot.HasSignatures() then
        print("  Your role: not announced, your class has no signature talents")
    else
        local role = BuffBot.SelfRole()
        local sent = announced and ("sent " .. announced .. ", " .. math.floor(GetTime() - lastAnnounceAt) .. "s ago")
            or "nothing sent"
        print("  Your role: " .. (role or "none") .. " (" .. sent .. ")"
            .. (announceUnsent and ", waiting to resend" or ""))
    end
    print("  Asks for roles: " .. (WantsRoles() and (IsInRaid() and "with the raid hello" or "BR? on joining a party")
        or "no, only a Paladin buffing the group asks") .. (requestUnsent and ", waiting to resend" or ""))
    print("  Blessing slots: " .. (BuffBot.SlotStatus() or "not sharing"))
    local heard = {}
    for _, unit in ipairs(GroupUnits()) do
        local role = BuffBot.AnnouncedRole(unit)
        if role then table.insert(heard, BuffBot.NameOf(unit) .. " " .. role) end
    end
    print("  Roles announced to you: " .. (#heard > 0 and table.concat(heard, ", ") or "none"))
    local own, shared = 0, 0
    for _, unit in ipairs(GroupUnits()) do
        local _, source = BuffBot.RoleOf(unit)
        if source == "shared" then shared = shared + 1 elseif source == "aura" or source == "inspect" then own = own + 1 end
    end
    print("  Roles seen: " .. own .. " by you, " .. shared .. " shared by other Paladins")
    BuffBot.ThornsReport()
    print("  /bb debug logs every message sent and received while it's on.")
end
