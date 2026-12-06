local _, BuffBot = ...

BuffBot.playerclass = (select(2, UnitClass("player")))
--- Helper Functions ---
function BuffBot.IndexOf(value, table)
    for i, v in ipairs(table) do
        if v == value then
            return i
        end
    end
    return nil
end

-- In a battleground or arena
function BuffBot.InPvP()
    local _, instanceType = IsInInstance()
    return instanceType == "pvp" or instanceType == "arena"
end

-- Whether the game holds add-on messages back, as during a boss encounter.
-- LibSpecialization checks it before every send on Forever.
function BuffBot.MessagingLocked()
    return C_ChatInfo.InChatMessagingLockdown ~= nil and C_ChatInfo.InChatMessagingLockdown() == true
end

-- Replaced by the saved config on ADDON_LOADED; empty until then so debug() works
BuffBot.config = {}
function BuffBot.debug(...)
    if BuffBot.config.DEBUG_MODE then
        print("|cff00ccffBuffBot:|r", ...)
    end
end
