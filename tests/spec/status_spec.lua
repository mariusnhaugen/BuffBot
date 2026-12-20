local Addon = require("helpers.load_addon")

-- Lines printed after the call, so the load message doesn't count
local function printedBy(h, fn)
    local before = #h.state.printed
    fn()
    local lines = {}
    for i = before + 1, #h.state.printed do table.insert(lines, h.state.printed[i]) end
    return lines
end

local function has(lines, text)
    for _, line in ipairs(lines) do
        if line:find(text, 1, true) then return true end
    end
    return false
end

describe("/bb status", function()
    it("prints the version, the player and the list", function()
        local h = Addon.load({ class = "MAGE", known = { "Arcane Intellect" } })
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "BuffBot 2."))
        assert.is_true(has(lines, "You: level 60 Mage, solo, open world; buff your group on"))
        assert.is_true(has(lines, "List: Arcane Intellect"))
        assert.is_true(has(lines, "Next: Arcane Intellect on you"))
    end)

    it("says why a spell is left off the list", function()
        local h = Addon.load({ class = "PALADIN", known = { "Devotion Aura", "Blessing of Might", "Righteous Fury" } })
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "Left off: Righteous Fury (no Improved Righteous Fury talent), Oath of Light (not known, spell 1328548)"))
    end)

    it("names members, not unit tokens", function()
        local h = Addon.load({ class = "MAGE", known = { "Arcane Intellect" } })
        h:give("Arcane Intellect")
        h:joinParty({ { class = "PRIEST", name = "Ann Light" } })
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "party of 2"))
        assert.is_true(has(lines, "Next: Arcane Intellect on Ann Light"))
    end)

    it("says why the button is quiet", function()
        local h = Addon.load({ class = "MAGE", known = { "Arcane Intellect" } })
        h:give("Arcane Intellect")
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "Nothing to cast: everything is up"))
    end)

    it("says when an encounter keeps the button quiet", function()
        local h = Addon.load({ class = "MAGE", known = { "Arcane Intellect" } })
        h:startEncounter()
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "Nothing to cast: the game is hiding buffs during this encounter"))
    end)

    it("says when the game hides auras outside an encounter", function()
        local h = Addon.load({ class = "MAGE", known = { "Arcane Intellect" } })
        h.state.aurasSecret = true
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "Nothing to cast: the game is hiding buffs here"))
    end)

    it("says auras are readable", function()
        local h = Addon.load({ class = "MAGE", known = { "Arcane Intellect" } })
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "Auras: readable"))
    end)

    it("names every check that hides auras", function()
        local h = Addon.load({ class = "MAGE", known = { "Arcane Intellect" } })
        h:startEncounter()
        h:enterCombat()
        h.state.aurasSecret = true
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "Auras: hidden (combat, encounter, game)"))
    end)

    it("says why a buff of the player's own is skipped", function()
        local h = Addon.load({ class = "ROGUE" })
        h:equipOffHand(2092)
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "Skipped: Main Hand Poison (none in your bags), Off Hand Poison (none in your bags)"))
    end)

    it("says where Oath of Light goes", function()
        local h = Addon.load({ class = "PALADIN", known = { "Oath of Light" } })
        h.state.instanceType = "party"
        h:joinParty({ { class = "MAGE" } })
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "Oath of Light: for your target, no tank found"))
    end)

    describe("says why Oath of Light goes where it does", function()
        local function oathLine(h)
            for _, line in ipairs(printedBy(h, function() h:slash("status") end)) do
                if line:find("Oath of Light: ", 1, true) then return line end
            end
        end
        local function cast(h, unit) h:give("Oath of Light", { unit = unit, duration = 300 }) end
        local function paladin()
            return Addon.load({ class = "PALADIN", known = { "Oath of Light" } })
        end

        it("for the main tank", function()
            local h = paladin()
            h:joinRaid({ { class = "WARRIOR", name = "Tom Tank", mainTank = true } })
            assert.equal("Oath of Light: for Tom Tank (the main tank)", oathLine(h))
            cast(h, "raid2")
            assert.equal("Oath of Light: on Tom Tank (the main tank)", oathLine(h))
        end)

        it("for a tank by role, with where the role came from", function()
            local h = paladin()
            h:joinParty({ { class = "DRUID", name = "Bea Bear", combatRole = "TANK" } })
            assert.equal("Oath of Light: for Bea Bear (a tank (group))", oathLine(h))
        end)

        it("on someone the player picked by hand", function()
            local h = paladin()
            h:joinRaid({ { class = "PRIEST", name = "Pia Priest" }, { class = "WARRIOR", mainTank = true } })
            cast(h, "raid2")
            assert.equal("Oath of Light: on Pia Priest (you put it on them)", oathLine(h))
            h:remove("Oath of Light", "raid2")
            h:setMember("raid2", { dead = true })
            assert.equal("Oath of Light: for Pia Priest (you put it on them), where it was last;"
                .. " waiting, they're dead, offline or out of sight", oathLine(h))
        end)

        it("on the player's target while no tank is found", function()
            local h = paladin()
            h.state.instanceType = "raid"
            h:joinRaid({ { class = "ROGUE", name = "Rob Rogue" } })
            assert.equal("Oath of Light: for your target, no tank found", oathLine(h))
            cast(h, "raid2")
            assert.equal("Oath of Light: on Rob Rogue (your target, no tank found);"
                .. " moves to a tank once one is found", oathLine(h))
        end)
    end)

    it("shows the player's blessing slot", function()
        local h = Addon.load({ class = "PALADIN", known = { "Blessing of Might", "Blessing of Kings" } })
        h.state.random = function() return 0.5 end
        h:joinRaid({ { class = "PALADIN", name = "Zed Peer" }, { class = "WARRIOR" } })
        h:receive("Zed Peer", "BB:v1:MW")
        h:settle()
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "Blessing slot: Kings, with 1 other BuffBot Paladin"))
        assert.is_true(has(lines, "Roles: /bb raid"))
    end)

    it("prints the party's roles that were set", function()
        local h = Addon.load({ class = "MAGE", known = { "Arcane Intellect" } })
        h:joinParty({ { class = "WARRIOR", name = "Bob", combatRole = "TANK" }, { class = "PRIEST", name = "Ann" },
            { class = "SHAMAN", name = "Sal", combatRole = "DAMAGER" } })
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "Roles: Bob tank (group)"))
        assert.is_false(has(lines, "Sal healer"))
        assert.is_false(has(lines, "Ann healer"))
    end)

    it("says when no party roles are set", function()
        local h = Addon.load({ class = "MAGE", known = { "Arcane Intellect" } })
        h:joinParty({ { class = "WARRIOR" } })
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "Roles: none found, everyone follows their class"))
    end)

    it("prints party roles found by Inspect, and a hybrid player's own", function()
        local h = Addon.load({ class = "PALADIN", known = { "Blessing of Might", "Blessing of Kings" } })
        h.state.ownTalents = { "Oath of Light" }
        h:joinParty({ { class = "DRUID", name = "Dee", learned = { "Shifting Power" } } })
        h.state:advance(1.5)
        h:fire("INSPECT_READY", h.env.UnitGUID("party1"))
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "Dee melee (inspect)"))
        assert.is_true(has(lines, "you healer (talents)"))
    end)

    it("prints the party's roles on a client without the talent API", function()
        local h = Addon.load({ class = "PALADIN", known = { "Blessing of Might" } })
        h.env.GetTalentTabInfo = nil
        h:joinParty({ { class = "WARRIOR", name = "Bob", combatRole = "TANK" } })
        local lines = printedBy(h, function() h:slash("status") end)
        assert.is_true(has(lines, "Roles: Bob tank (group)"))
    end)
end)

describe("debug log", function()
    local function mage()
        return Addon.load({ class = "MAGE", known = { "Arcane Intellect" }, config = { DEBUG_MODE = true } })
    end

    it("starts each line with BuffBot", function()
        local h = mage()
        assert.is_true(h:printed("BuffBot:|r next: Arcane Intellect on you"))
    end)

    it("logs the next cast once, not on every check", function()
        local h = mage()
        local lines = printedBy(h, function()
            h.ns.CheckPlayerBuffs()
            h.ns.CheckPlayerBuffs()
        end)
        assert.same({}, lines)
    end)

    it("logs when the button goes quiet", function()
        local h = mage()
        local lines = printedBy(h, function() h:give("Arcane Intellect") end)
        assert.is_true(has(lines, "nothing to cast: everything is up"))
    end)

    it("logs the list and what's left off it when it changes", function()
        local h = Addon.load({ class = "PALADIN", known = { "Devotion Aura" }, config = { DEBUG_MODE = true } })
        assert.is_true(h:printed("list: Devotion Aura"))
        assert.is_true(h:printed("Oath of Light (not known, spell 1328548)"))
        local lines = printedBy(h, function() h:fire("SPELLS_CHANGED") end)
        assert.is_false(has(lines, "list:"))
    end)

    it("logs slot changes", function()
        local h = Addon.load({ class = "PALADIN", known = { "Blessing of Might", "Blessing of Kings" },
            config = { DEBUG_MODE = true } })
        h.state.random = function() return 0.5 end
        h:joinRaid({ { class = "PALADIN", name = "Zed Peer" } })
        h:receive("Zed Peer", "BB:v1:MW")
        h:settle()
        assert.is_true(h:printed("slot: reserve -> Kings"))
    end)
end)
