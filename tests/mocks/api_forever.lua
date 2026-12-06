-- WoW Forever API surface: the C_Spell namespace that replaced the global
-- spell functions, and the Interface Options checkbox template. Behaviour
-- follows the client probe results in PROBE_RESULTS.md.
local Spells = require("mocks.spells")
local Items = require("mocks.items")

return function(state, env)
    local function info(name, id)
        return { name = name, iconID = Spells.iconOf(name), spellID = id, castTime = 0, minRange = 0, maxRange = 0 }
    end

    env.C_Spell = {
        -- By ID resolves any spell; by name only resolves spells in the
        -- player's spellbook.
        GetSpellInfo = function(spell)
            if spell == nil then return nil end
            if type(spell) == "number" then
                local name = Spells.nameOf(spell)
                return name and info(state:localName(name), spell)
            end
            local english = state:englishName(spell)
            if not english or not state:knows(english) then return nil end
            -- By name gives the learned rank's ID
            local rank = state.learnedRanks and state.learnedRanks[english]
            return info(spell, rank or Spells.idOf(english) or 0)
        end,

        IsSpellUsable = function(name)
            local english = state:englishName(name)
            if not english or not state:knows(english) then return false, false end
            -- unusable spells are out of mana or rage
            return state:isUsable(english), state.unusable[english] == true
        end,

        -- Plain true/false, as in the probe. Members are in range unless
        -- set otherwise.
        IsSpellInRange = function(_, unit)
            local member = state.members[unit]
            if member then return member.inRange ~= false end
            return state:resolve(unit) == "player"
        end,

        -- Only the global cooldown is modelled
        GetSpellCooldown = function()
            if state.gcdUntil > state.time then
                return { startTime = state.gcdUntil - 1.5, duration = 1.5, isEnabled = true, modRate = 1 }
            end
            return { startTime = 0, duration = 0, isEnabled = true, modRate = 1 }
        end,

        GetSpellTexture = function(spell)
            local name = type(spell) == "number" and Spells.nameOf(spell) or state:englishName(spell)
            if name and state:knows(name) then return Spells.iconOf(name) end
            return nil
        end,
    }

    -- Tracking that replaces any other: every tracker but Find Treasure
    local function exclusiveTracker(name)
        return name ~= "Find Treasure" and (name:find("^Find ") or name:find("^Track ")) ~= nil
    end

    -- Casts tracking without a key press, as in the probe. Fails during the
    -- global cooldown or another cast; otherwise the aura goes on and the
    -- global cooldown starts.
    function env.CastSpellByID(id)
        local name = Spells.nameOf(id)
        table.insert(state.casts, name)
        if state.gcdUntil > state.time or state.casting or not state:knows(name) then return end
        if exclusiveTracker(name) then
            for other in pairs(state.auras) do
                if exclusiveTracker(other) then state.auras[other] = nil end
            end
        end
        state:giveAura(name, { duration = 0 })
        state.gcdUntil = state.time + 1.5
    end

    env.C_Container = {
        GetItemCooldown = function(itemID)
            local cd = state.itemCooldowns[itemID]
            if not cd then return 0, 0, 1 end
            return cd.start, cd.duration, 1
        end,
    }

    env.C_Item = {
        -- Weapons only: class 2, subclass 20 for a fishing pole (Items.fishingPoles)
        GetItemInfoInstant = function(itemID)
            local subclass = Items.fishingPoles[itemID] and 20 or 4
            return itemID, "Weapon", nil, "INVTYPE_WEAPON", 0, 2, subclass
        end,

        -- Two entries, like the probe. In game an enchant can be in either
        -- (Rockbiter was second, a weightstone first); here it's in the entry
        -- Harness:enchantWeapon put it in.
        GetWeaponEnchantInfo = function(weaponSlot)
            local enchants = state.weaponEnchants[weaponSlot] or {}
            local entries = {}
            for i = 1, 2 do
                local enchant = enchants[i]
                entries[i] = enchant and {
                    hasEnchant = true,
                    enchantType = enchant.type,
                    timeLeft = enchant.timeLeft,
                    charges = enchant.charges or 0,
                    enchantID = 29,
                    enchantIconID = 136086,
                } or { hasEnchant = false, enchantType = 0, timeLeft = 0, charges = 0, enchantID = 0, enchantIconID = 0 }
            end
            return entries
        end,

        GetItemCount = function(itemID)
            return state.bags[itemID] or 0
        end,

        GetItemNameByID = function(itemID)
            local name = Items.nameOf(itemID)
            return name and state:localName(name)
        end,

        GetItemIconByID = function(itemID)
            local name = Items.nameOf(itemID)
            return name and Items.iconOf(name)
        end,
    }

    -- state.SECRET stands in for a secret value
    function env.issecretvalue(value)
        return value == state.SECRET
    end

    env.C_InstanceEncounter = {
        IsEncounterInProgress = function() return state.encounter end,
    }

    env.C_Secrets = {
        ShouldAurasBeSecret = function() return state.aurasSecret end,
    }

    env.C_Timer = {
        After = function(seconds, callback)
            table.insert(state.timers, { at = state.time + seconds, callback = callback })
        end,
    }

    -- Add-on messages. Each prefix has 10 sends, refilling at 1 a second;
    -- past that a send fails with 3 (AddonMessageThrottle) and is dropped.
    -- The result comes last, as from the deprecation wrapper, so the add-on
    -- has to read it with select(-1, ...). state.sendResult forces a result,
    -- e.g. 11 for AddOnMessageLockdown.
    local allowance = {}
    env.C_ChatInfo = {
        RegisterAddonMessagePrefix = function(prefix)
            state.prefixes[prefix] = true
            return nil, 0
        end,
        -- state.messagingLocked: messages held back, as during an encounter
        InChatMessagingLockdown = function() return state.messagingLocked == true end,
        SendAddonMessage = function(prefix, text, chatType)
            if not state.prefixes[prefix] then return nil, 1 end
            if state.messagingLocked then return nil, 11 end
            if state.sendResult then return nil, state.sendResult end
            local a = allowance[prefix] or { left = 10, at = state.time }
            a.left = math.min(10, a.left + (state.time - a.at))
            a.at = state.time
            allowance[prefix] = a
            if a.left < 1 then return nil, 3 end
            a.left = a.left - 1
            table.insert(state.sent, { prefix = prefix, text = text, chatType = chatType })
            return nil, 0
        end,
    }

    -- math.random returns state.random(...) when a spec sets it
    env.math = setmetatable({
        random = function(...)
            if state.random then return state.random(...) end
            return math.random(...)
        end,
    }, { __index = math })

    function env.GetInventoryItemID(unit, slot)
        if unit ~= "player" then return nil end
        if slot == 16 then return state.mainHand end
        if slot == 17 then return state.offHand end
        return nil
    end

    function env.GetLocale() return state.locale end

    env.TARGET = "Target"
    env.LOCALIZED_CLASS_NAMES_MALE = {}
    for _, class in ipairs({ "WARRIOR", "ROGUE", "HUNTER", "MAGE", "WARLOCK", "PRIEST", "DRUID", "SHAMAN", "PALADIN" }) do
        env.LOCALIZED_CLASS_NAMES_MALE[class] = "Class " .. class
    end

    -- Reads "## Field: value" lines from the addon's TOC. Other add-ons are
    -- loaded when state.loadedAddOns names them.
    env.C_AddOns = {
        IsAddOnLoaded = function(addon)
            return (state.loadedAddOns or {})[addon] == true
        end,
        GetAddOnMetadata = function(addon, field)
            for line in io.lines(addon .. ".toc") do
                local key, value = line:gsub("\r$", ""):match("^##%s*(.-):%s*(.-)%s*$")
                if key == field then return value end
            end
        end,
    }

    -- Talents through C_Traits, for Inspect only: config -1 holds the
    -- inspected member's talents (member.learned, by English name) once
    -- NotifyInspect has gone out, one node per talent on one tree, as in the
    -- probe. Definition and entry IDs are the node's index.
    -- Config 1 is the player's own, with state.ownTalents when a spec sets it
    local function inspectedTalents(config)
        if config == 1 then return state.ownTalents end
        if config ~= -1 or not state.inspecting then return nil end
        local m = state.inspected
        return m and m.learned or {}
    end
    -- Points per talent tree: state.talents (the player's) or the inspected
    -- member's member.talents, by tab, as group IDs in the class's tab
    -- order. A tree with no points is left out, as in the probe.
    local TREE_GROUPS = {
        DRUID = { 11328, 11347, 11340 },
        SHAMAN = { 11326, 11363, 11362 },
        PALADIN = { 11486, 11541, 11559 },
        WARRIOR = { 11650, 11657, 11670 },
        MAGE = { 11582, 11594, 11601 },
    }
    local function pointsOf(config)
        if config == 1 then return state.talents, state.class end
        if config ~= -1 or not state.inspecting then return nil end
        local m = state.inspected
        return m and m.talents or {}, m and m.class
    end
    local function hasConfig(config)
        return inspectedTalents(config) or (config == 1 and next(state.talents) ~= nil)
    end

    env.C_ClassTalents = { GetActiveConfigID = function() return 1 end }
    env.Constants = { TraitConsts = { INSPECT_TRAIT_CONFIG_ID = -1 } }
    env.C_Traits = {
        GetConfigInfo = function(config)
            if not hasConfig(config) then return nil end
            return { treeIDs = { 1091 } }
        end,
        -- One tree holds every class's groups here, unlike the game's tree
        -- per class; the add-on keeps only its class's
        GetGroupDisplayInfoByTreeID = function(tree)
            if tree ~= 1091 then return nil end
            local groups = {}
            for _, ids in pairs(TREE_GROUPS) do
                for _, id in ipairs(ids) do table.insert(groups, { groupID = id }) end
            end
            return groups
        end,
        GetGroupCurrencyInfo = function(config, groupIDs)
            local talents, class = pointsOf(config)
            if not talents then return nil end
            local result = {}
            for _, id in ipairs(groupIDs) do
                for tab, group in ipairs(TREE_GROUPS[class] or {}) do
                    if group == id and (talents[tab] or 0) > 0 then
                        table.insert(result, { traitNodeGroupID = id, currencyInfos = { { spent = talents[tab] } } })
                    end
                end
            end
            return result
        end,
        GetTreeNodes = function(tree)
            local talents = inspectedTalents(-1) or state.ownTalents
            if tree ~= 1091 or not talents then return {} end
            local nodes = {}
            for i = 1, #talents do table.insert(nodes, i) end
            return nodes
        end,
        -- Rank 1, or the rank in state.ownRanks or the inspected member's
        -- member.ranks, by English name
        GetNodeInfo = function(config, node)
            local talents = inspectedTalents(config)
            if not talents or not talents[node] then return nil end
            local ranks = config == 1 and state.ownRanks or config == -1 and state.inspected and state.inspected.ranks
            return { activeEntry = { entryID = node }, currentRank = (ranks or {})[talents[node]] or 1 }
        end,
        GetEntryInfo = function(config, entry)
            if not inspectedTalents(config) then return nil end
            return { definitionID = entry }
        end,
        GetDefinitionInfo = function(definition)
            local talents = inspectedTalents(-1) or state.ownTalents
            local name = talents and talents[definition]
            return name and { spellID = Spells.idOf(name) }
        end,
    }
end
