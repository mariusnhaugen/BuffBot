local Addon = require("helpers.load_addon")

-- A Druid already wearing Mark of the Wild and Thorns, not buffing the group,
-- so only Thorns on tanks is left
local function druid(on)
    local h = Addon.load({ class = "DRUID", known = { "Mark of the Wild", "Thorns" } })
    h:setting("GROUP_BUFFING", false)
    h:setting("THORNS_TANKS", on ~= false)
    h:give("Mark of the Wild")
    h:give("Thorns", { points = { 30 } })
    return h
end

describe("Thorns on tanks", function()
    it("is on by default", function()
        local h = Addon.load({ class = "DRUID", known = { "Thorns" } })
        assert.is_true(h.ns.ThornsOnTanks())
    end)

    it("isn't offered with the tank button greyed", function()
        local h = druid(false)
        h:joinParty({ { class = "WARRIOR", combatRole = "TANK" } })
        assert.is_nil(h:shown())
    end)

    it("goes on the party's tank", function()
        local h = druid()
        h:joinParty({ { class = "MAGE" }, { class = "WARRIOR", combatRole = "TANK" } })
        assert.same({ "Thorns > party2" }, h:buffUp())
    end)

    it("goes on the raid's main tanks", function()
        local h = druid()
        h:joinRaid({ { class = "WARRIOR", mainTank = true }, { class = "MAGE" }, { class = "PALADIN", mainTank = true } })
        h:settle()
        assert.same({ "Thorns > raid2", "Thorns > raid4" }, h:buffUp())
    end)

    it("goes on a tank set with /bb role", function()
        local h = Addon.load({ class = "DRUID", known = { "Thorns" }, saved = { ROLES = { ["party1"] = "tank" } } })
        h:give("Thorns")
        h:joinParty({ { class = "DRUID" } })
        assert.same({ "Thorns > party1" }, h:buffUp())
    end)

    it("leaves members who aren't tanks alone", function()
        local h = druid()
        h:joinParty({ { class = "WARRIOR" }, { class = "PRIEST", combatRole = "HEALER" } })
        assert.is_nil(h:shown())
    end)

    it("comes after the Druid's own Thorns", function()
        local h = druid()
        h:remove("Thorns")
        h:joinParty({ { class = "WARRIOR", combatRole = "TANK" } })
        assert.same({ "Thorns", "Thorns > party1" }, h:buffUp())
    end)

    it("counts another Druid's Thorns", function()
        local h = druid()
        h:joinParty({ { class = "WARRIOR", combatRole = "TANK" } })
        h:give("Thorns", { unit = "party1", fromPlayer = false })
        assert.is_nil(h:shown())
    end)

    it("isn't offered in PvP", function()
        local h = druid()
        h.state.instanceType = "pvp"
        h:joinParty({ { class = "WARRIOR", combatRole = "TANK" } })
        assert.is_nil(h:shown())
    end)

    it("isn't offered with Thorns turned off in the cast order", function()
        local h = Addon.load({
            class = "DRUID",
            known = { "Thorns" },
            lists = { { "cast", "DRUID", "Thorns", false } },
        })
        h:joinParty({ { class = "WARRIOR", combatRole = "TANK" } })
        assert.is_nil(h:shown())
    end)

    it("waits for a tank out of range, and picks them up once in range", function()
        local h = druid()
        h:joinParty({ { class = "WARRIOR", combatRole = "TANK", inRange = false } })
        assert.is_nil(h:shown())
        h:setMember("party1", { inRange = true })
        assert.equal("party1", h:target())
    end)

    describe("on the Druid", function()
        it("goes on the Druid and the tank in the open world", function()
            local h = druid()
            h:remove("Thorns")
            h:joinParty({ { class = "WARRIOR", combatRole = "TANK" } })
            assert.same({ "Thorns", "Thorns > party1" }, h:buffUp())
        end)

        it("goes only on the tank in a dungeon", function()
            local h = druid()
            h:remove("Thorns")
            h.state.instanceType = "party"
            h:joinParty({ { class = "WARRIOR", combatRole = "TANK" } })
            assert.same({ "Thorns > party1" }, h:buffUp())
            h:slash("status")
            assert.is_true(h:printed("Skipped: Thorns (only on tanks in instances)"))
        end)

        it("goes on the Druid in a raid when they tank", function()
            local h = druid()
            h:remove("Thorns")
            h.state.instanceType = "raid"
            h.state.combatRole = "TANK"
            h:joinRaid({ { class = "MAGE" } })
            h:settle()
            assert.same({ "Thorns" }, h:buffUp())
        end)

        it("goes on a Druid alone in a dungeon", function()
            local h = druid()
            h:remove("Thorns")
            h.state.instanceType = "party"
            assert.same({ "Thorns" }, h:buffUp())
        end)

        it("goes on the Druid in a dungeon with the tank button greyed", function()
            local h = druid(false)
            h:remove("Thorns")
            h.state.instanceType = "party"
            h:joinParty({ { class = "WARRIOR", combatRole = "TANK" } })
            assert.same({ "Thorns" }, h:buffUp())
        end)

        it("goes on the Druid in a battleground", function()
            local h = druid()
            h:remove("Thorns")
            h.state.instanceType = "pvp"
            h:joinParty({ { class = "WARRIOR", combatRole = "TANK" } })
            assert.same({ "Thorns" }, h:buffUp())
        end)
    end)

    describe("with Fire Shield on the tank", function()
        it("skips a tank whose Fire Shield is stronger", function()
            local h = druid()
            h:joinParty({ { class = "WARRIOR", combatRole = "TANK", name = "Tom Tank" } })
            h:give("Fire Shield", { unit = "party1", fromPlayer = false, points = { 36 } })
            assert.is_nil(h:shown())
            h:slash("status")
            assert.is_true(h:printed("Skipped: Thorns on Tom Tank (Fire Shield is stronger)"))
        end)

        it("still offers a stronger Thorns", function()
            local h = druid()
            h:joinParty({ { class = "WARRIOR", combatRole = "TANK" } })
            h:give("Fire Shield", { unit = "party1", fromPlayer = false, points = { 20 } })
            assert.same({ "Thorns > party1" }, h:buffUp())
        end)
    end)
end)
