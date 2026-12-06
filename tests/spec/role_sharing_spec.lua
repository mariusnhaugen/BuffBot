local Addon = require("helpers.load_addon")

local BLESSINGS = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings" }

-- A client whose answers go out after 1 second
local function client(class, known, opts)
    opts = opts or {}
    opts.class = class
    opts.known = known
    local h = Addon.load(opts)
    h.state.random = function() return 0.5 end
    return h
end

local function paladin(opts)
    return client("PALADIN", BLESSINGS, opts)
end

local function sentLike(h, pattern)
    local texts = {}
    for _, text in ipairs(h:sent()) do
        if text:match(pattern) then table.insert(texts, text) end
    end
    return texts
end

describe("shared roles", function()
    describe("announcing", function()
        it("sends the role on joining a raid or a party", function()
            local h = client("DRUID", { "Shifting Power" })
            h:joinRaid({ { class = "PALADIN", name = "Ann Peer" } })
            assert.same({ "BR:v1:melee" }, h:sent())
            assert.equal("RAID", h.state.sent[1].chatType)
            local p = client("SHAMAN", { "Stormstrike" })
            p:joinParty({ { class = "PALADIN", name = "Ann Peer" } })
            assert.same({ "BR:v1:melee" }, p:sent())
            assert.equal("PARTY", p.state.sent[1].chatType)
        end)

        it("sends nothing without a role, or for classes with one role, or in a battleground", function()
            local h = client("DRUID", {})
            h:joinRaid({ { class = "PALADIN", name = "Ann Peer" } })
            local mage = client("MAGE", {})
            mage:joinRaid({ { class = "PALADIN", name = "Ann Peer" } })
            local pvp = client("DRUID", { "Eclipse" })
            pvp.state.instanceType = "pvp"
            pvp:joinRaid({ { class = "PALADIN", name = "Ann Peer" } })
            assert.same({}, h:sent())
            assert.same({}, mage:sent())
            assert.same({}, pvp:sent())
        end)

        it("sends once per group, not on every roster change", function()
            local h = client("DRUID", { "Eclipse" })
            h:joinRaid({ { class = "PALADIN", name = "Ann Peer" } })
            h:joinRaid({ { class = "PALADIN", name = "Ann Peer" }, { class = "MAGE" } })
            assert.same({ "BR:v1:caster" }, h:sent())
            h:leaveGroup()
            h:joinRaid({ { class = "PALADIN", name = "Ann Peer" } })
            assert.same({ "BR:v1:caster", "BR:v1:caster" }, h:sent())
        end)

        it("sends again after a spec swap, and clears when no signature is left", function()
            local h = client("DRUID", { "Eclipse" })
            h:joinRaid({ { class = "PALADIN", name = "Ann Peer" } })
            h.state:unlearn("Eclipse")
            h:learn("Shifting Power")
            h:fire("SPELLS_CHANGED")
            h.state:advance(1)
            assert.same({ "BR:v1:caster", "BR:v1:melee" }, h:sent())
            h.state:unlearn("Shifting Power")
            h:fire("SPELLS_CHANGED")
            h.state:advance(1)
            assert.same({ "BR:v1:caster", "BR:v1:melee", "BR:v1:-" }, h:sent())
        end)

        it("answers a raid hello or a party request once, after a delay", function()
            local h = client("DRUID", { "Eclipse" })
            h:joinRaid({ { class = "PALADIN", name = "Ann Peer" } })
            h.state:advance(5)
            h:receive("Ann Peer", "BB?:v1:-")
            assert.same({ "BR:v1:caster" }, h:sent())
            h.state:advance(1)
            assert.same({ "BR:v1:caster", "BR:v1:caster" }, h:sent())

            local p = client("DRUID", { "Eclipse" })
            p:joinParty({ { class = "PALADIN", name = "Ann Peer" } })
            p.state:advance(5)
            p:receive("Ann Peer", "BR?:v1", { channel = "PARTY" })
            p.state:advance(1)
            assert.same({ "BR:v1:caster", "BR:v1:caster" }, p:sent())
        end)

        it("skips the answer when the role went out since the request", function()
            local h = client("DRUID", { "Eclipse" })
            h:joinRaid({ { class = "PALADIN", name = "Ann Peer" } })
            h.state:advance(5)
            h.state.random = function() return 0.9 end
            h:receive("Ann Peer", "BB?:v1:-")
            h.state:unlearn("Eclipse")
            h:learn("Shifting Power")
            h.state:advance(2)
            assert.same({ "BR:v1:caster", "BR:v1:melee" }, h:sent())
        end)

        it("sends again after combat when the game refused it", function()
            local h = client("DRUID", { "Eclipse" })
            h.state.sendResult = 11
            h:joinRaid({ { class = "PALADIN", name = "Ann Peer" } })
            assert.same({}, h:sent())
            h.state.sendResult = nil
            h:leaveCombat()
            assert.same({ "BR:v1:caster" }, h:sent())
        end)
    end)

    describe("in a messaging lockdown", function()
        it("hold the role until it lifts", function()
            local h = client("DRUID", { "Eclipse" })
            h.state.messagingLocked = true
            h:joinParty({ { class = "PALADIN", name = "Ann Peer" } })
            h.state:advance(10)
            assert.same({}, h:sent())
            h.state.messagingLocked = false
            h:fire("ADDON_RESTRICTION_STATE_CHANGED")
            assert.same({ "BR:v1:caster" }, h:sent())
        end)

        it("show in /bb debug messaging", function()
            local h = client("DRUID", { "Eclipse" })
            h:joinParty({ { class = "PALADIN", name = "Ann Peer" } })
            h.state.messagingLocked = true
            h:slash("debug messaging")
            assert.is_true(h:printed("Channel: PARTY, messages held by a messaging lockdown"))
        end)
    end)

    describe("announced roles", function()
        it("place the member, after the group's role", function()
            local h = paladin()
            h:joinRaid({ { class = "DRUID", name = "Cat" }, { class = "DRUID", name = "Bear", combatRole = "TANK" } })
            h:receive("Cat", "BR:v1:melee")
            h:receive("Bear", "BR:v1:melee")
            assert.same({ "melee", "announced" }, { h.ns.RoleOf("raid2") })
            assert.same({ "tank", "group" }, { h.ns.RoleOf("raid3") })
        end)

        it("spare the member an Inspect", function()
            local h = paladin()
            h:joinRaid({ { class = "DRUID", name = "Cat" } })
            h:receive("Cat", "BR:v1:melee")
            h.state:advance(5)
            assert.same({}, h.state.inspects)
        end)

        it("clear with a dash, and when the member leaves", function()
            local h = paladin()
            h:joinRaid({ { class = "DRUID", name = "Cat" } })
            h:receive("Cat", "BR:v1:melee")
            h:receive("Cat", "BR:v1:-")
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid2") })
            h:receive("Cat", "BR:v1:melee")
            h:joinRaid({})
            h:joinRaid({ { class = "DRUID", name = "Cat" } })
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid2") })
        end)

        it("ignore unknown roles and other versions", function()
            local h = paladin()
            h:joinRaid({ { class = "DRUID", name = "Cat" } })
            h:receive("Cat", "BR:v1:bard")
            h:receive("Cat", "BR:v2:melee")
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid2") })
        end)

        it("wait for the roster to show a member who has just joined", function()
            local h = paladin()
            h:joinRaid({})
            h:receive("Cat", "BR:v1:melee")
            h:joinRaid({ { class = "DRUID", name = "Cat" } })
            h.state:advance(2)
            assert.same({ "melee", "announced" }, { h.ns.RoleOf("raid2") })
        end)

        it("pick a party member's blessing", function()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinParty({ { class = "DRUID", name = "Cat" } })
            h:receive("Cat", "BR:v1:melee", { channel = "PARTY" })
            assert.same({ "Blessing of Might > party1" }, h:buffUp())
        end)

        it("are asked for by a Paladin joining a party, not by others", function()
            local h = paladin()
            h:joinParty({ { class = "DRUID", name = "Cat" } })
            assert.same({ "BR?:v1" }, h:sent())
            local off = paladin({ config = { GROUP_BUFFING = false } })
            off:joinParty({ { class = "DRUID", name = "Cat" } })
            assert.same({}, off:sent())
        end)
    end)

    describe("seen roles", function()
        -- The player holds Might/Wisdom next to Ann Peer's Kings, with an
        -- unknown Druid to inspect. random, when given, is what math.random
        -- gives: it picks the answer delays and when the queue starts.
        local function slotted(names, random)
            local h = paladin()
            if random then h.state.random = function() return random end end
            local members = {}
            for _, name in ipairs(names or { "Ann Peer" }) do table.insert(members, { class = "PALADIN", name = name }) end
            table.insert(members, { class = "DRUID", name = "Cat", learned = { "Shifting Power" } })
            h:joinRaid(members)
            h:receive("Ann Peer", "BB:v1:K")
            -- The other Paladins announce their own roles, so only Cat is left
            for _, name in ipairs(names or { "Ann Peer" }) do h:receive(name, "BR:v1:healer") end
            h:settle()
            assert.equal("MW", h.ns.MySlot())
            return h
        end

        local function inspectCat(h)
            h.state:advance(1.5)
            h:fire("INSPECT_READY", h.env.UnitGUID(h.state.inspecting))
        end

        it("go out to the other Paladins after an Inspect", function()
            local h = slotted(nil, 0)
            inspectCat(h)
            assert.same({ "melee", "inspect" }, { h.ns.RoleOf("raid3") })
            assert.same({ "BS:v1:Player-Cat=melee/i/0" }, sentLike(h, "^BS"))
        end)

        it("wait a random delay before the first Inspect, so another Paladin's result can come first", function()
            local h = slotted(nil, 0.5)
            h.state:advance(2.9)
            assert.same({}, h.state.inspects)
            h:receive("Ann Peer", "BS:v1:Player-Cat=melee/i/0")
            h.state:advance(5)
            assert.same({}, h.state.inspects)
            assert.same({ "melee", "shared" }, { h.ns.RoleOf("raid3") })
        end)

        it("are inspected after the random delay when nobody shares one", function()
            local h = slotted(nil, 0.5)
            h.state:advance(2.9)
            assert.same({}, h.state.inspects)
            h.state:advance(0.2)
            assert.same({ "raid3" }, h.state.inspects)
        end)

        it("from another Paladin place the member and spare the Inspect", function()
            local h = slotted()
            h:receive("Ann Peer", "BS:v1:Player-Cat=melee/i/0")
            assert.same({ "melee", "shared" }, { h.ns.RoleOf("raid3") })
            h.state:advance(5)
            assert.same({}, h.state.inspects)
        end)

        it("go out in one batch to a newcomer, from the first Paladin by name only", function()
            local h = slotted()
            h:receive("Ann Peer", "BS:v1:Player-Cat=melee/i/0")
            h:receive("Zed Peer", "BB?:v1:-")
            h.state:advance(2)
            assert.same({}, sentLike(h, "^BS"))

            local first = slotted({ "Ann Peer", "Zed Peer" })
            first.state.playerName = "Aaron Tester"
            first:receive("Ann Peer", "BS:v1:Player-Cat=melee/i/0")
            first:receive("Zed Peer", "BB?:v1:-")
            first.state:advance(2)
            -- Seen 1 second before the newcomer's hello, so a second old
            assert.same({ "BS:v1:Player-Cat=melee/i/1" }, sentLike(first, "^BS"))
        end)

        it("only count from a Paladin", function()
            local h = slotted()
            h:joinRaid({ { class = "PALADIN", name = "Ann Peer" }, { class = "DRUID", name = "Cat" },
                { class = "MAGE", name = "Mallory" } })
            h:receive("Mallory", "BS:v1:Player-Cat=melee/i/0")
            assert.are_not.equal("shared", select(2, h.ns.RoleOf("raid3")))
        end)

        it("keep their age, so a relayed one still expires on time", function()
            local h = slotted()
            h:receive("Ann Peer", "BS:v1:Player-Cat=melee/i/1790")
            assert.same({ "melee", "shared" }, { h.ns.RoleOf("raid3") })
            h.state:advance(10)
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid3") })
            h:receive("Ann Peer", "BS:v1:Player-Cat=melee/i/1800")
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid3") })
        end)

        it("leave a newer one in place", function()
            local h = slotted()
            h:receive("Ann Peer", "BS:v1:Player-Cat=caster/a/0")
            h:receive("Ann Peer", "BS:v1:Player-Cat=melee/i/600")
            assert.same({ "caster", "shared" }, { h.ns.RoleOf("raid3") })
        end)

        it("never override the player's own talents", function()
            local h = client("PALADIN", { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings", "Seal of Command" })
            h:joinRaid({ { class = "PALADIN", name = "Ann Peer" } })
            h:receive("Ann Peer", "BS:v1:Player-Tester=healer/i/0")
            assert.same({ "melee", "talents" }, { h.ns.RoleOf("player") })
        end)

        it("split into messages the game takes", function()
            local h = slotted()
            local entries = {}
            for i = 1, 20 do table.insert(entries, ("Player-%04d-ABCDEF%02d=melee/i/0"):format(i, i)) end
            h:receive("Ann Peer", "BS:v1:" .. table.concat(entries, ","))
            h.ns.SendSeenRoles()
            local batches = sentLike(h, "^BS")
            assert.is_true(#batches > 1)
            local count = 0
            for _, text in ipairs(batches) do
                assert.is_true(#text <= 255)
                for _ in text:gmatch("=melee/i") do count = count + 1 end
            end
            assert.equal(20, count)
        end)

        it("expire after 30 minutes, and the member is inspected again", function()
            local h = slotted(nil, 0)
            inspectCat(h)
            h.state.inspects = {}
            h.state:advance(1799)
            assert.same({ "melee", "inspect" }, { h.ns.RoleOf("raid3") })
            assert.same({}, h.state.inspects)
            h.state:advance(1)
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid3") })
            h.state:advance(1.5)
            assert.same({ "raid3" }, h.state.inspects)
        end)
    end)

    describe("the manual list", function()
        it("is cleared on logging in and kept on a reload", function()
            local h = paladin({ saved = { ROLES = { Cat = "melee" } } })
            h:fire("PLAYER_ENTERING_WORLD", false, true)
            assert.same({ Cat = "melee" }, h.ns.config.ROLES)
            h:fire("PLAYER_ENTERING_WORLD", true, false)
            assert.same({}, h.ns.config.ROLES)
        end)
    end)

    describe("debug reports", function()
        it("/bb debug talents shows each signature talent and the role", function()
            local h = client("DRUID", { "Shifting Power" })
            h:slash("debug talents")
            assert.is_true(h:printed("Shifting Power 1322605 TAKEN"))
            assert.is_true(h:printed("Primal Bite 407995 no"))
            assert.is_true(h:printed("Your role: melee (talents)"))
            assert.is_true(h:printed("Target another player and run this again"))
            assert.is_true(h:printed("Your talents: couldn't be read"))
        end)

        it("/bb debug talents shows the points per tree and the role they give", function()
            local h = client("DRUID", {})
            h:slash("debug talents")
            assert.is_true(h:printed("Points per tree: couldn't be read"))
            h = client("DRUID", {})
            h.state.talents = { 5, 0, 31 }
            h:slash("debug talents")
            assert.is_true(h:printed(
                "Points per tree: Balance (caster) 5, Feral (tank) 0, Restoration (healer) 31; most gives healer"
                .. ", Feral is melee with Shredding Attacks at 0/3"))
            assert.is_true(h:printed("Your role: healer (talents)"))
        end)

        it("/bb debug talents shows a cat by Shredding Attacks", function()
            local h = client("DRUID", {})
            h.state.talents = { 0, 31, 5 }
            h.state.ownTalents = { "Shredding Attacks" }
            h.state.ownRanks = { ["Shredding Attacks"] = 3 }
            h:slash("debug talents")
            assert.is_true(h:printed("Feral (melee) 31, Restoration (healer) 5; most gives melee"
                .. ", Feral is melee with Shredding Attacks at 3/3"))
        end)

        it("/bb debug talents lists every talent taken with its ID", function()
            local h = client("DRUID", { "Shifting Power" })
            h.state.ownTalents = { "Shifting Power", "Thorns" }
            h:slash("debug talents")
            assert.is_true(h:printed("Your talents: Shifting Power 1322605 (rank 1), Thorns 467 (rank 1) not seen by IsPlayerSpell"))
        end)

        it("/bb debug talents says when nothing is announced", function()
            local h = client("DRUID", {})
            h:slash("debug talents")
            assert.is_true(h:printed("Your role: healer (class); no signature taken and no tree ahead, so nothing is announced"))
            local mage = client("MAGE", {})
            mage:slash("debug talents")
            assert.is_true(mage:printed("no signature talents for this class"))
        end)

        describe("with a target", function()
            local function targeting(member)
                local h = paladin()
                h:joinRaid({ member })
                h:settle()
                h.state.inspects = {}
                h.state.target = "raid2"
                return h
            end

            it("inspects them and prints their talents when the answer comes", function()
                local h = targeting({ class = "SHAMAN", name = "Storm", learned = { "Stormstrike" } })
                h:slash("debug talents")
                assert.is_true(h:printed("Inspecting Storm..."))
                assert.same({ "target" }, h.state.inspects)
                h:fire("INSPECT_READY", h.env.UnitGUID("raid2"))
                assert.is_true(h:printed("Storm (SHAMAN), 1 talents read:"))
                assert.is_true(h:printed("Stormstrike 17364 TAKEN"))
                assert.is_true(h:printed("Their role from talents: melee"))
            end)

            it("prints their points per tree, which place them without a signature", function()
                local h = targeting({ class = "PALADIN", name = "Shield", learned = { "Blessing of Might" },
                    talents = { 0, 31, 11 } })
                h:slash("debug talents")
                h:fire("INSPECT_READY", h.env.UnitGUID("raid2"))
                assert.is_true(h:printed("Holy (healer) 0, Protection (tank) 31, Retribution (melee) 11; most gives tank"))
                assert.is_true(h:printed("Their role from talents: tank"))
            end)

            it("holds the Inspect queue while it waits, and says when no answer comes", function()
                local h = targeting({ class = "DRUID", name = "Cat", learned = { "Shifting Power" } })
                h:slash("debug talents")
                h.state:advance(4)
                assert.same({ "target" }, h.state.inspects)
                h.state:advance(1)
                assert.is_true(h:printed("No answer from inspecting Cat."))
                h.state:advance(1.5)
                assert.same({ "target", "raid2" }, h.state.inspects)
            end)

            it("says why it can't inspect", function()
                local h = targeting({ class = "DRUID", name = "Cat", inRange = false })
                h:slash("debug talents")
                assert.is_true(h:printed("Can't inspect Cat: out of range?"))
                h.state.members.raid2.inRange = true
                h:enterCombat()
                h:slash("debug talents")
                assert.is_true(h:printed("Can't inspect Cat in combat."))
                assert.same({}, h.state.inspects)
            end)
        end)

        it("/bb debug messaging shows the channel and the roles heard", function()
            local h = paladin()
            h:slash("debug messaging")
            assert.is_true(h:printed("Channel: none, not in a group"))
            h:joinParty({ { class = "DRUID", name = "Cat" } })
            h:receive("Cat", "BR:v1:melee", { channel = "PARTY" })
            h:slash("debug messaging")
            assert.is_true(h:printed("Channel: PARTY"))
            assert.is_true(h:printed("Roles announced to you: Cat melee"))
            assert.is_true(h:printed("Asks for roles: BR? on joining a party"))
        end)

        it("/bb debug messaging shows what the player announced", function()
            local h = client("SHAMAN", { "Stormstrike" })
            h:joinRaid({ { class = "PALADIN", name = "Ann Peer" } })
            h.state:advance(5)
            h:slash("debug messaging")
            assert.is_true(h:printed("Channel: RAID"))
            assert.is_true(h:printed("Your role: melee (sent melee, 5s ago)"))
        end)
    end)
end)
