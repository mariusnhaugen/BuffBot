local addonName, BuffBot = ...
local events = CreateFrame("Frame")

-- The prefix for messages between BuffBot clients (docs/plan/SPEC.md)
BuffBot.MESSAGE_PREFIX = "BuffBot"

-- Members' auras change in bursts, so their events share one re-check
local RESCAN_DELAY = 0.2
local rescanPending = false
local function ScheduleRescan()
    if rescanPending then return end
    rescanPending = true
    C_Timer.After(RESCAN_DELAY, function()
        rescanPending = false
        BuffBot.CheckPlayerBuffs()
    end)
end

local function IsGroupUnit(unit)
    return unit:match("^party%d$") ~= nil or unit:match("^raid%d+$") ~= nil
end

-- In combat the payload can hold secrets, which add-on code can't test, so
-- check the unit before reading it. Other units' payloads are never read.
function events:UNIT_AURA(unit, info)
    if unit ~= "player" then
        if not InCombatLockdown() and IsGroupUnit(unit) then ScheduleRescan() end
        return
    end
    -- A full update triggers when people join party or player zones through instance
    local fullUpdate = info.isFullUpdate
    if not issecretvalue(fullUpdate) and fullUpdate and UnitInRaid("player") then
        BuffBot.UpdateClassBuffList()
    else
        BuffBot.CheckPlayerBuffs()
    end
end

function events:CHAT_MSG_ADDON(prefix, text, channel, sender)
    if prefix ~= BuffBot.MESSAGE_PREFIX then return end
    BuffBot.debug("message from", sender, "on", channel .. ":", text)
    BuffBot.OnAddonMessage(text, sender)
end

-- A member going offline or coming back, which the roster event doesn't cover
function events:UNIT_CONNECTION()
    BuffBot.UpdateCoordination()
    BuffBot.CheckPlayerBuffs()
end

function events:GROUP_ROSTER_UPDATE()
    BuffBot.UpdateClassBuffList()
end

-- A member's tank or healer role set or changed, which can change their blessing
function events:PLAYER_ROLES_ASSIGNED()
    BuffBot.UpdateClassBuffList()
end

-- A member's group role changed, which Forever does on a dual spec swap
function events:ROLE_CHANGED_INFORM(changedName)
    BuffBot.GroupRoleChanged(changedName)
end

function events:GROUP_LEFT()
    BuffBot.ForgetOathTarget()
    BuffBot.UpdateClassBuffList()
end

-- Also fires on learning, resetting or swapping talents
function events:SPELLS_CHANGED()
    BuffBot.ForgetOwnTalents()
    BuffBot.UpdateClassBuffList()
    BuffBot.TalentsChanged()
    BuffBot.CheckForLearnedTrackers()
end

-- A talent point spent in the player's own talent tree, which a talent
-- they already have may not tell through SPELLS_CHANGED
function events:TRAIT_CONFIG_UPDATED(configID)
    if not C_ClassTalents or configID ~= C_ClassTalents.GetActiveConfigID() then return end
    BuffBot.ForgetOwnTalents()
    BuffBot.TalentsChanged()
end

-- Fires on most power changes, so only re-tint while the button is up
function events:SPELL_UPDATE_USABLE()
    if not BuffBot.macroButton:IsShown() then return end
    BuffBot.UpdateTint()
end

-- Dying, releasing, resurrecting, and taking or leaving a flight path
function events:PLAYER_DEAD()
    BuffBot.CheckPlayerBuffs()
end

function events:PLAYER_ALIVE()
    BuffBot.CheckPlayerBuffs()
    BuffBot.CastMissingTrackers()
end

function events:PLAYER_UNGHOST()
    BuffBot.CheckPlayerBuffs()
    BuffBot.CastMissingTrackers()
end

-- CurseForge's copy and the dev build (deploy.sh) share globals and both
-- answer every event and message, so only one should be enabled
local OTHER_COPY = { BuffBot = "BuffBot_Dev", BuffBot_Dev = "BuffBot" }
local function WarnTwoCopies()
    local other = OTHER_COPY[addonName]
    if other and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(other) then
        print("|cffff3333BuffBot: both BuffBot and BuffBot (dev) are enabled. Turn one of them off in the AddOns list.|r")
    end
end

-- Zoning, which includes entering or leaving a battleground, where tracking
-- isn't cast and only the player is buffed. A login or /reload also checks
-- for a second copy of BuffBot.
function events:PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)
    if isInitialLogin or isReloadingUi then WarnTwoCopies() end
    BuffBot.EnteredWorld(isInitialLogin)
    BuffBot.ZonedForInspect()
    BuffBot.ZonedForThorns()
    BuffBot.CheckPlayerBuffs()
    BuffBot.CastMissingTrackers()
end

function events:READY_CHECK()
    BuffBot.ReadyCheckForThorns()
end

-- These fire before UnitOnTaxi changes, so re-check a moment later
function events:PLAYER_CONTROL_LOST()
    C_Timer.After(0.5, BuffBot.CheckPlayerBuffs)
end

function events:PLAYER_CONTROL_GAINED()
    C_Timer.After(0.5, BuffBot.CheckPlayerBuffs)
end

-- Weapon enchants landing or dropping, and weapon swaps
function events:UNIT_INVENTORY_CHANGED()
    BuffBot.CheckPlayerBuffs()
end

-- Poisons bought or used up
function events:BAG_UPDATE_DELAYED()
    BuffBot.CheckPlayerBuffs()
end

-- Talents for the Inspect queue; other inspects are ignored
function events:INSPECT_READY(guid)
    BuffBot.InspectReady(guid)
end

-- Messages held back by a messaging lockdown go out once it lifts. Only
-- listened to while something waits, as LibSpecialization does.
function BuffBot.WaitForMessaging()
    events:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
end

function events:ADDON_RESTRICTION_STATE_CHANGED()
    if BuffBot.MessagingLocked() then return end
    self:UnregisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    BuffBot.ResendUnsent()
    BuffBot.ResendRoles()
    BuffBot.ResendThorns()
end

function events:PLAYER_REGEN_ENABLED()
    BuffBot.ResendUnsent()
    BuffBot.ResendRoles()
    BuffBot.ResendThorns()
    BuffBot.StartInspecting()
    BuffBot.CheckPlayerBuffs()
    BuffBot.ResumeTrackingAfterCombat()
    BuffBot.OpenSettingsAfterCombat()
end

function events:PLAYER_REGEN_DISABLED()
    BuffBot.macroButton:Hide()
end

-- A boss fight starting or ending, which can be while the player is out of
-- combat. Hides a button that's up, and picks up what waited for the end.
function events:ENCOUNTER_STATE_CHANGED()
    BuffBot.CheckPlayerBuffs()
    BuffBot.ResumeTrackingAfterCombat()
end

function events:ADDON_LOADED(arg1)
    -- The Inspect and talent windows load on demand
    BuffBot.HookInspectWindows()
    if (arg1 ~= addonName) then return end

    if BuffBotConfig == nil then
        BuffBotConfig = {}
    end
    -- Before 2.2.0, Hide Text was saved as its opposite
    if BuffBotConfig.SUGGESTION_LIST ~= nil then
        BuffBotConfig.HIDE_TEXT = not BuffBotConfig.SUGGESTION_LIST
        BuffBotConfig.SUGGESTION_LIST = nil
    end
    -- Before 2.3.0, the self blessing was a Wisdom checkbox
    if BuffBotConfig.WISDOM_SELF ~= nil then
        BuffBotConfig.PALADIN_BLESSING = BuffBotConfig.WISDOM_SELF and "Blessing of Wisdom" or "Blessing of Might"
        BuffBotConfig.WISDOM_SELF = nil
    end
    -- Before 2.5.0, buffing the rest of the raid was its own setting
    BuffBotConfig.RAID_BUFFING = nil
    -- Before 2.6.6, Strict Mage Armors was its own setting; the armor picks
    -- replaced it
    BuffBotConfig.STRICT_ARMOR = nil
    -- Fill in settings added since the config was saved
    for key, value in pairs(BuffBot.GetDefaultConfig()) do
        if BuffBotConfig[key] == nil then
            BuffBotConfig[key] = value
        end
    end
    BuffBot.config = BuffBotConfig
    -- Before 2.7.2, Righteous Fury had no talent button
    BuffBot.MigrateRighteousFuryTalent()
    -- Before 2.7.0, five checkboxes turned cast-order entries on or off
    BuffBot.MigrateListToggles()
    if BuffBotCharConfig == nil then
        BuffBotCharConfig = {}
    end
    for key, value in pairs(BuffBot.GetDefaultCharConfig()) do
        if BuffBotCharConfig[key] == nil then
            BuffBotCharConfig[key] = value
        end
    end
    BuffBot.charConfig = BuffBotCharConfig
    BuffBot.RegisterSettings()
    C_ChatInfo.RegisterAddonMessagePrefix(BuffBot.MESSAGE_PREFIX)


    local debugString = ""
    if BuffBot.config.DEBUG_MODE then
        debugString = "- DEBUG MODE ON"
    end
    local version = C_AddOns.GetAddOnMetadata(addonName, "Version")
    print("BuffBot|cff00ccff v" .. version .. "|r Loaded. /bb", debugString)

    if (BuffBot.config.buttonPosition == nil) then
        print("You can drag the BuffBot button by holding Alt.")
    else
        BuffBot.RestoreMacroButtonPosition()
    end
end

events:SetScript("OnEvent", function(self, event, ...)
    self[event](self, ...)
end)

events:RegisterEvent("UNIT_AURA")

events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("GROUP_LEFT")
events:RegisterEvent("PLAYER_ROLES_ASSIGNED")
events:RegisterEvent("ROLE_CHANGED_INFORM")
events:RegisterEvent("UNIT_CONNECTION")
events:RegisterEvent("INSPECT_READY")
events:RegisterEvent("READY_CHECK")

events:RegisterEvent("SPELL_UPDATE_USABLE")
events:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
events:RegisterEvent("BAG_UPDATE_DELAYED")

events:RegisterEvent("PLAYER_DEAD")
events:RegisterEvent("PLAYER_ALIVE")
events:RegisterEvent("PLAYER_UNGHOST")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_CONTROL_LOST")
events:RegisterEvent("PLAYER_CONTROL_GAINED")

events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("ENCOUNTER_STATE_CHANGED")

--Fired when Spellbook is populated. On login as well as when spells are learned
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterEvent("TRAIT_CONFIG_UPDATED")

events:RegisterEvent("ADDON_LOADED")
