local Addon = require("helpers.load_addon")

-- A Druid with only Thorns, buffing the group, whose answers go out after
-- 1 second. strength: its own Thorns, already on it; nil for not seen yet.
local function druid(strength)
    local h = Addon.load({ class = "DRUID", known = { "Thorns" } })
    h.state.random = function() return 0.5 end
    if strength then h:give("Thorns", { points = { strength } }) end
    return h
end

local function thornsSent(h)
    local texts = {}
    for _, text in ipairs(h:sent()) do
        if text:match("^BT") then table.insert(texts, text) end
    end
    return texts
end

-- A party with a tank and another Druid, Dee Druid
local function partyWithDruid(h, druidFields)
    local other = { class = "DRUID", name = "Dee Druid" }
    for k, v in pairs(druidFields or {}) do other[k] = v end
    h:joinParty({ { class = "WARRIOR", combatRole = "TANK", name = "Tom Tank" }, other })
end

describe("Thorns sharing", function()
    describe("sending", function()
        it("asks and sends its strength on joining a group", function()
            local h = druid(30)
            h:joinParty({ { class = "WARRIOR" } })
            assert.same({ "BT?:v1", "BT:v1:30" }, thornsSent(h))
            assert.equal("PARTY", h.state.sent[1].chatType)
        end)

        it("only asks before its own Thorns has been seen, and sends once it has", function()
            local h = druid()
            h:joinParty({ { class = "WARRIOR" } })
            assert.same({ "BT?:v1" }, thornsSent(h))
            h:give("Thorns", { points = { 18 } })
            assert.same({ "BT?:v1", "BT:v1:18" }, thornsSent(h))
        end)

        it("sends again when spell power moves it by a point, not less", function()
            local h = druid(18)
            h:joinParty({ { class = "WARRIOR" } })
            h:remove("Thorns")
            h.state.spellPower = 10 -- 18.6, rounds to 19
            h:refresh()
            assert.same({ "BT?:v1", "BT:v1:18", "BT:v1:19" }, thornsSent(h))
            h.state.spellPower = 15 -- 18.9, still 19
            h:refresh()
            assert.same({ "BT?:v1", "BT:v1:18", "BT:v1:19" }, thornsSent(h))
            h.state.spellPower = 64 -- 21.84
            h:refresh()
            assert.same({ "BT?:v1", "BT:v1:18", "BT:v1:19", "BT:v1:22" }, thornsSent(h))
        end)

        it("keeps the last readable spell power while the game hides it", function()
            local h = druid(18)
            h:joinParty({ { class = "WARRIOR" } })
            h:remove("Thorns")
            h.state.spellPower = 64
            h:refresh()
            h.state.spellPower = h.state.SECRET
            h:refresh()
            assert.same({ "BT?:v1", "BT:v1:18", "BT:v1:22" }, thornsSent(h))
        end)

        it("sends nothing while spell power has never been readable", function()
            local h = Addon.load({ class = "DRUID", known = { "Thorns" }, secretSpellPower = true })
            h:give("Thorns", { points = { 18 } })
            h:joinParty({ { class = "WARRIOR" } })
            assert.same({ "BT?:v1" }, thornsSent(h))
        end)

        it("waits until out of combat", function()
            local h = druid(18)
            h:joinParty({ { class = "WARRIOR" } })
            h:remove("Thorns")
            h:enterCombat()
            h.state.spellPower = 64
            h:refresh()
            assert.same({ "BT?:v1", "BT:v1:18" }, thornsSent(h))
            h:leaveCombat()
            assert.same({ "BT?:v1", "BT:v1:18", "BT:v1:22" }, thornsSent(h))
        end)

        it("sends nothing in a battleground, without Buff your group, or for other classes", function()
            local pvp = druid(30)
            pvp.state.instanceType = "pvp"
            pvp:joinParty({ { class = "WARRIOR" } })
            local off = druid(30)
            off:setting("GROUP_BUFFING", false)
            off:joinParty({ { class = "WARRIOR" } })
            local mage = Addon.load({ class = "MAGE", known = { "Arcane Intellect" } })
            mage:joinParty({ { class = "WARRIOR" } })
            assert.same({}, thornsSent(pvp))
            assert.same({}, thornsSent(off))
            assert.same({}, thornsSent(mage))
        end)

        it("says goodbye when Buff your group is turned off", function()
            local h = druid(30)
            h:joinParty({ { class = "WARRIOR" } })
            h:setting("GROUP_BUFFING", false)
            assert.same({ "BT?:v1", "BT:v1:30", "BT:v1:-" }, thornsSent(h))
        end)

        it("answers a request after a moment", function()
            local h = druid(30)
            partyWithDruid(h)
            h.state:advance(10)
            h:receive("Dee Druid", "BT?:v1", { channel = "PARTY" })
            assert.same({ "BT?:v1", "BT:v1:30" }, thornsSent(h))
            h.state:advance(1)
            assert.same({ "BT?:v1", "BT:v1:30", "BT:v1:30" }, thornsSent(h))
        end)

        it("doesn't answer when its strength just went out", function()
            local h = druid(30)
            partyWithDruid(h)
            h:receive("Dee Druid", "BT?:v1", { channel = "PARTY" })
            h.state:advance(1)
            assert.same({ "BT?:v1", "BT:v1:30" }, thornsSent(h))
        end)
    end)

    describe("who takes the tanks", function()
        it("leaves them to a Druid with a stronger Thorns", function()
            local h = druid(30)
            partyWithDruid(h)
            assert.same({ "Thorns > party1" }, h:buffUp())
            h:receive("Dee Druid", "BT:v1:35", { channel = "PARTY" })
            assert.is_nil(h:shown())
        end)

        it("keeps them over a weaker Thorns", function()
            local h = druid(30)
            partyWithDruid(h)
            h:receive("Dee Druid", "BT:v1:25", { channel = "PARTY" })
            assert.same({ "Thorns > party1" }, h:buffUp())
        end)

        it("gives them to the first by name on a tie", function()
            local h = druid(30)
            partyWithDruid(h)
            h:receive("Dee Druid", "BT:v1:30", { channel = "PARTY" })
            assert.is_nil(h:shown()) -- Dee Druid comes before Tester
            local z = druid(30)
            partyWithDruid(z, { name = "Zed Druid" })
            z:receive("Zed Druid", "BT:v1:30", { channel = "PARTY" })
            assert.same({ "Thorns > party1" }, z:buffUp())
        end)

        it("leaves them to any Druid that shared, before its own Thorns has been seen", function()
            local h = druid()
            h.state.instanceType = "party"
            partyWithDruid(h)
            h:receive("Dee Druid", "BT:v1:10", { channel = "PARTY" })
            assert.is_nil(h:shown())
        end)

        it("takes over when the stronger Druid is dead, offline or out of view", function()
            for _, fields in ipairs({ { dead = true }, { offline = true }, { visible = false } }) do
                local h = druid(30)
                partyWithDruid(h)
                h:receive("Dee Druid", "BT:v1:35", { channel = "PARTY" })
                assert.is_nil(h:shown())
                h:setMember("party2", fields)
                h:refresh()
                assert.same({ "Thorns > party1" }, h:buffUp())
            end
        end)

        it("takes over when the stronger Druid says goodbye or leaves", function()
            local h = druid(30)
            partyWithDruid(h)
            h:receive("Dee Druid", "BT:v1:35", { channel = "PARTY" })
            h:receive("Dee Druid", "BT:v1:-", { channel = "PARTY" })
            assert.same({ "Thorns > party1" }, h:buffUp())
            h:receive("Dee Druid", "BT:v1:35", { channel = "PARTY" })
            h:joinParty({ { class = "WARRIOR", combatRole = "TANK", name = "Tom Tank" } })
            assert.same({ "Thorns > party1" }, h:buffUp())
        end)

        it("ignores strengths from other classes and other versions", function()
            local h = druid(30)
            h:joinParty({ { class = "WARRIOR", combatRole = "TANK", name = "Tom Tank" }, { class = "MAGE", name = "Mo Mage" } })
            h:receive("Mo Mage", "BT:v1:99", { channel = "PARTY" })
            h:receive("Tom Tank", "BT:v2:99", { channel = "PARTY" })
            assert.same({ "Thorns > party1" }, h:buffUp())
        end)

        describe("on a tanking Druid", function()
            -- The player tanks, wearing no Thorns, its strength seen earlier
            local function tankingDruid(instanceType)
                local h = druid(30)
                h:remove("Thorns")
                h.state.combatRole = "TANK"
                h.state.instanceType = instanceType
                partyWithDruid(h)
                return h
            end

            it("leaves Thorns on the player to a Druid with a stronger Thorns", function()
                local h = tankingDruid("raid")
                assert.same({ "Thorns", "Thorns > party1" }, h:buffUp())
                h:receive("Dee Druid", "BT:v1:35", { channel = "PARTY" })
                assert.is_nil(h:shown())
                h:slash("status")
                assert.is_true(h:printed("Thorns (Dee Druid has the stronger Thorns)"))
            end)

            it("keeps Thorns on the player over a weaker Thorns", function()
                local h = tankingDruid("raid")
                h:receive("Dee Druid", "BT:v1:25", { channel = "PARTY" })
                assert.same({ "Thorns", "Thorns > party1" }, h:buffUp())
            end)

            it("takes Thorns on the player back when the stronger Druid is out of view", function()
                local h = tankingDruid("raid")
                h:receive("Dee Druid", "BT:v1:35", { channel = "PARTY" })
                h:setMember("party2", { visible = false })
                h:refresh()
                assert.same({ "Thorns", "Thorns > party1" }, h:buffUp())
            end)

            it("leaves it to the stronger Druid in the open world too", function()
                local h = tankingDruid("none")
                h:receive("Dee Druid", "BT:v1:35", { channel = "PARTY" })
                assert.is_nil(h:shown())
            end)
        end)

        it("keeps Thorns on a Druid who isn't tanking in the open world", function()
            local h = druid(30)
            h:remove("Thorns")
            partyWithDruid(h)
            h:receive("Dee Druid", "BT:v1:35", { channel = "PARTY" })
            assert.same({ "Thorns" }, h:buffUp())
        end)

        it("names who takes them in /bb debug messaging", function()
            local h = druid(30)
            partyWithDruid(h)
            h:receive("Dee Druid", "BT:v1:35", { channel = "PARTY" })
            h:slash("debug messaging")
            assert.is_true(h:printed("Thorns strength: sent 30"))
            assert.is_true(h:printed("Thorns heard: Dee Druid 35"))
            assert.is_true(h:printed("Thorns on tanks: Dee Druid has the stronger Thorns"))
        end)
    end)
end)
