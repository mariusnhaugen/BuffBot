local Addon = require("helpers.load_addon")

local ALL = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings" }

local function paladin(opts)
    opts = opts or {}
    opts.class = "PALADIN"
    opts.known = opts.known or ALL
    return Addon.load(opts)
end

describe("roles", function()
    it("defaults each class to its role", function()
        local h = paladin()
        local classes = {
            WARRIOR = "melee", ROGUE = "melee", HUNTER = "ranged", MAGE = "caster", WARLOCK = "caster",
            PRIEST = "healer", DRUID = "healer", SHAMAN = "healer", PALADIN = "healer",
        }
        local members = {}
        for class in pairs(classes) do table.insert(members, { class = class }) end
        h:joinRaid(members)
        h:settle()
        for unit, member in pairs(h.state.members) do
            local role, source = h.ns.RoleOf(unit)
            assert.equal(classes[member.class], role)
            assert.equal("class", source)
        end
    end)

    describe("blessings in a raid", function()
        it("follow the role's list", function()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinRaid({ { class = "WARRIOR" }, { class = "HUNTER" }, { class = "MAGE" }, { class = "DRUID" } })
            h:settle()
            assert.same({ "Blessing of Might > raid2", "Blessing of Kings > raid3", "Blessing of Wisdom > raid4",
                "Blessing of Wisdom > raid5" }, h:buffUp())
        end)

        it("give the next on the role's list when another Paladin's is there", function()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinRaid({ { class = "WARRIOR" }, { class = "DRUID" } })
            h:settle()
            h:give("Blessing of Might", { unit = "raid2", fromPlayer = false })
            h:give("Blessing of Wisdom", { unit = "raid3", fromPlayer = false })
            assert.same({ "Blessing of Kings > raid2", "Blessing of Kings > raid3" }, h:buffUp())
        end)

        it("give nothing once nothing on the role's list is left", function()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinRaid({ { class = "WARRIOR" }, { class = "PRIEST" } })
            h:settle()
            h:give("Blessing of Might", { unit = "raid2", fromPlayer = false })
            h:give("Blessing of Kings", { unit = "raid2", fromPlayer = false })
            h:give("Greater Blessing of Wisdom", { unit = "raid3", fromPlayer = false })
            h:give("Blessing of Kings", { unit = "raid3", fromPlayer = false })
            assert.is_nil(h:shown())
        end)

        it("skip a blessing the role picks but the class can't use", function()
            local h = paladin({ saved = { ROLES = { ["raid2"] = "melee" } } })
            h:give("Blessing of Might")
            h:joinRaid({ { class = "MAGE" } })
            h:settle()
            assert.same({ "Blessing of Kings > raid2" }, h:buffUp())
        end)

        it("keep the player's own blessing on the setting", function()
            local h = paladin({ config = { PALADIN_BLESSING = "Blessing of Kings" } })
            h:joinRaid({})
            h:settle()
            assert.same({ "Blessing of Kings" }, h:buffUp())
        end)
    end)

    describe("/bb role", function()
        local function raid()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinRaid({
                { class = "DRUID", name = "Bark Oakheart" },
                { class = "DRUID", name = "Barley Moss" },
                { class = "WARRIOR", name = "Tor Stone" },
            })
            h:settle()
            return h
        end

        it("sets a member's role by part of their name", function()
            local h = raid()
            h:slash("role oak melee")
            assert.same({ ["Bark Oakheart"] = "melee" }, h.ns.config.ROLES)
            assert.equal("melee", h.ns.RoleOf("raid2"))
            assert.equal("manual", select(2, h.ns.RoleOf("raid2")))
            assert.is_true(h:printed("Bark Oakheart is melee."))
        end)

        it("takes a full name with a space, in any case", function()
            local h = raid()
            h:slash("role barley moss CASTER")
            assert.equal("caster", h.ns.config.ROLES["Barley Moss"])
        end)

        it("changes what the member is given", function()
            local h = raid()
            h:slash("role oak melee")
            h:give("Blessing of Wisdom", { unit = "raid3" })
            h:give("Blessing of Might", { unit = "raid4" })
            assert.same({ "Blessing of Might > raid2" }, h:buffUp())
        end)

        it("lists the candidates when a name matches several", function()
            local h = raid()
            h:slash("role bar melee")
            assert.same({}, h.ns.config.ROLES)
            assert.is_true(h:printed("\"bar\" matches Bark Oakheart, Barley Moss."))
        end)

        it("says so when nobody matches", function()
            local h = raid()
            h:slash("role zed tank")
            assert.same({}, h.ns.config.ROLES)
            assert.is_true(h:printed("no group member matches \"zed\""))
        end)

        it("clears a role, even for someone who left", function()
            local h = paladin({ saved = { ROLES = { ["Bark Oakheart"] = "melee" } } })
            h:slash("role oak")
            assert.same({}, h.ns.config.ROLES)
            assert.is_true(h:printed("Bark Oakheart's role is back to automatic."))
        end)

        it("prints the usage without a name", function()
            local h = raid()
            h:slash("role")
            assert.is_true(h:printed("/bb role <name>"))
        end)

        it("keeps roles in the account-wide settings", function()
            local h = paladin({ saved = { ROLES = { ["Tor Stone"] = "tank" } } })
            h:joinRaid({ { class = "WARRIOR", name = "Tor Stone" } })
            h:settle()
            assert.equal("tank", h.ns.RoleOf("raid2"))
            assert.equal(h.ns.config, h.env.BuffBotConfig)
        end)
    end)

    describe("group markers", function()
        local function raidOf(members)
            local h = paladin()
            h:joinRaid(members)
            h:settle()
            return h
        end

        it("make a main-tank marked member a tank", function()
            local h = raidOf({ { class = "DRUID", mainTank = true } })
            assert.same({ "tank", "mark" }, { h.ns.RoleOf("raid2") })
        end)

        it("make the player a tank when marked", function()
            local h = raidOf({})
            h.state.mainTank = true
            h.state.talents = { 31, 0, 0 }
            assert.same({ "tank", "mark" }, { h.ns.RoleOf("player") })
        end)

        it("lose to the manual list", function()
            local h = paladin({ saved = { ROLES = { Warden = "melee" } } })
            h:joinRaid({ { class = "WARRIOR", name = "Warden", mainTank = true } })
            assert.same({ "melee", "manual" }, { h.ns.RoleOf("raid2") })
        end)

        it("take the raid roster's tank and healer roles", function()
            local h = raidOf({ { class = "WARRIOR", combatRole = "TANK" }, { class = "SHAMAN", combatRole = "HEALER" },
                { class = "SHAMAN", combatRole = "DAMAGER" } })
            assert.same({ "tank", "group" }, { h.ns.RoleOf("raid2") })
            assert.same({ "healer", "group" }, { h.ns.RoleOf("raid3") })
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid4") })
        end)

        it("prefer the group finder's role where the client has one", function()
            local h = raidOf({ { class = "DRUID", combatRole = "HEALER" } })
            h.env.UnitGroupRolesAssigned = function() return "TANK" end
            assert.same({ "tank", "group" }, { h.ns.RoleOf("raid2") })
        end)

        it("give a marked tank Kings", function()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinRaid({ { class = "WARRIOR", mainTank = true }, { class = "WARRIOR" } })
            h:settle()
            assert.same({ "Blessing of Kings > raid2", "Blessing of Might > raid3" }, h:buffUp())
        end)
    end)

    describe("talent auras", function()
        local function druids()
            local h = paladin()
            h:joinRaid({ { class = "DRUID", name = "Moon" }, { class = "DRUID", name = "Cat" },
                { class = "DRUID", name = "Tree" } })
            h:settle()
            return h
        end

        local function aura(h, name, unit, source)
            h.state:giveAura(name, { unit = unit, fromPlayer = false, source = source or unit })
        end

        it("make a Druid in Moonkin Form a caster", function()
            local h = druids()
            aura(h, "Moonkin Form", "raid2")
            assert.same({ "caster", "aura" }, { h.ns.RoleOf("raid2") })
        end)

        it("make a Druid with their own Leader of the Pack melee", function()
            local h = druids()
            aura(h, "Leader of the Pack", "raid3")
            assert.same({ "melee", "aura" }, { h.ns.RoleOf("raid3") })
        end)

        it("don't count another Druid's party aura", function()
            local h = druids()
            aura(h, "Leader of the Pack", "raid4", "raid3")
            aura(h, "Moonkin Aura", "raid4", "raid2")
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid4") })
        end)

        it("don't count Cat Form, which is also travel form", function()
            local h = druids()
            aura(h, "Cat Form", "raid3")
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid3") })
        end)

        it("are remembered after the aura drops", function()
            local h = druids()
            aura(h, "Leader of the Pack", "raid3")
            h.ns.RoleOf("raid3")
            h.state:removeAura("Leader of the Pack", "raid3")
            assert.same({ "melee", "aura" }, { h.ns.RoleOf("raid3") })
        end)

        it("wait until after combat to be read", function()
            local h = druids()
            aura(h, "Leader of the Pack", "raid3")
            h:enterCombat()
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid3") })
            h:leaveCombat()
            assert.same({ "melee", "aura" }, { h.ns.RoleOf("raid3") })
        end)

        it("are forgotten when the member leaves", function()
            local h = druids()
            aura(h, "Leader of the Pack", "raid3")
            h.ns.RoleOf("raid3")
            h:joinRaid({ { class = "DRUID", name = "Moon" } })
            h:joinRaid({ { class = "DRUID", name = "Moon" }, { class = "DRUID", name = "Cat" } })
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid3") })
        end)

        it("lose to the manual list", function()
            local h = paladin({ saved = { ROLES = { Cat = "healer" } } })
            h:joinRaid({ { class = "DRUID", name = "Cat" } })
            aura(h, "Leader of the Pack", "raid2")
            assert.same({ "healer", "manual" }, { h.ns.RoleOf("raid2") })
        end)

        it("give a Feral Might", function()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinRaid({ { class = "DRUID", name = "Cat" } })
            h:settle()
            h:give("Leader of the Pack", { unit = "raid2", fromPlayer = false, source = "raid2" })
            assert.same({ "Blessing of Might > raid2" }, h:buffUp())
        end)
    end)

    describe("Inspect", function()
        -- A lone BuffBot Paladin in a raid, so blessings depend on role. Its
        -- hello has settled: inspects wait for the answers, which can carry
        -- roles other Paladins have seen.
        local function raidOf(members, opts)
            local h = paladin(opts)
            h:joinRaid(members)
            h:settle()
            return h
        end

        local function ready(h, unit)
            h:fire("INSPECT_READY", h.env.UnitGUID(unit))
        end

        it("reads an unknown hybrid's talents", function()
            local h = raidOf({ { class = "DRUID", learned = { "Shifting Power" } } })
            assert.same({}, h.state.inspects)
            h.state:advance(1.5)
            assert.same({ "raid2" }, h.state.inspects)
            ready(h, "raid2")
            assert.same({ "melee", "inspect" }, { h.ns.RoleOf("raid2") })
            assert.is_nil(h.state.inspecting)
        end)

        it("keeps the class default on a client without C_Traits, and tries again", function()
            local h = raidOf({ { class = "DRUID", learned = { "Shifting Power" } } })
            h.env.C_Traits = nil
            h.state:advance(1.5)
            ready(h, "raid2")
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid2") })
            assert.equal(1, h.ns.InspectsWaiting())
        end)

        it("matches the signature talents in order, as for the player", function()
            local h = raidOf({ { class = "DRUID", learned = { "Shifting Power", "Primal Bite" } } })
            h.state:advance(1.5)
            ready(h, "raid2")
            assert.same({ "tank", "inspect" }, { h.ns.RoleOf("raid2") })
        end)

        it("places a member without a signature talent by their points per tree", function()
            local h = raidOf({ { class = "PALADIN", learned = { "Blessing of Might" }, talents = { 0, 31, 11 } } })
            h.state:advance(1.5)
            ready(h, "raid2")
            assert.same({ "tank", "inspect" }, { h.ns.RoleOf("raid2") })
        end)

        it("reads the inspected member's points, not the player's", function()
            local h = raidOf({ { class = "SHAMAN", learned = { "Thorns" }, talents = { 31, 0, 7 } } })
            h.state.talents = { 12, 8, 31 }
            h.state:advance(1.5)
            ready(h, "raid2")
            assert.same({ "caster", "inspect" }, { h.ns.RoleOf("raid2") })
        end)

        it("tells an inspected Feral cat from a bear by Shredding Attacks", function()
            local h = raidOf({
                { class = "DRUID", name = "Cat", learned = { "Shredding Attacks" }, talents = { 0, 31, 0 } },
                { class = "DRUID", name = "Bear", learned = { "Thorns" }, talents = { 0, 31, 0 } },
            })
            h.state:advance(1.5)
            ready(h, "raid2")
            h.state:advance(1.5)
            ready(h, "raid3")
            assert.same({ "melee", "inspect" }, { h.ns.RoleOf("raid2") })
            assert.same({ "tank", "inspect" }, { h.ns.RoleOf("raid3") })
        end)

        it("matches signature talents before the points", function()
            local h = raidOf({ { class = "PALADIN", learned = { "Repentance" }, talents = { 30, 0, 21 } } })
            h.state:advance(1.5)
            ready(h, "raid2")
            assert.same({ "melee", "inspect" }, { h.ns.RoleOf("raid2") })
        end)

        it("gives up on a member whose points tie", function()
            local h = raidOf({ { class = "DRUID", learned = { "Thorns" }, talents = { 20, 20, 0 } } })
            h.state:advance(1.5)
            ready(h, "raid2")
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid2") })
            assert.equal(0, h.ns.InspectsWaiting())
        end)

        it("gives up on a member whose talents match nothing", function()
            local h = raidOf({ { class = "DRUID", learned = { "Thorns" } } })
            h.state:advance(1.5)
            ready(h, "raid2")
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid2") })
            assert.equal(0, h.ns.InspectsWaiting())
            h.state:advance(10)
            assert.same({ "raid2" }, h.state.inspects)
        end)

        it("inspects one member at a time", function()
            local h = raidOf({ { class = "SHAMAN", learned = { "Stormstrike" } }, { class = "PALADIN", learned = { "Seal of Command" } } })
            h.state:advance(1.5)
            assert.same({ "raid2" }, h.state.inspects)
            h.state:advance(1.5)
            assert.same({ "raid2" }, h.state.inspects)
            ready(h, "raid2")
            h.state:advance(1.5)
            assert.same({ "raid2", "raid3" }, h.state.inspects)
            ready(h, "raid3")
            assert.equal("melee", h.ns.RoleOf("raid2"))
            assert.equal("melee", h.ns.RoleOf("raid3"))
            assert.equal(0, h.ns.InspectsWaiting())
        end)

        it("moves on when no answer comes, and gives up after 3 tries", function()
            local h = raidOf({ { class = "DRUID" } })
            h.state:advance(30)
            assert.same({ "raid2", "raid2", "raid2" }, h.state.inspects)
            assert.equal(0, h.ns.InspectsWaiting())
        end)

        it("ignores answers to other inspects", function()
            local h = raidOf({ { class = "DRUID", learned = { "Shifting Power" } }, { class = "DRUID", learned = { "Eclipse" } } })
            h.state:advance(1.5)
            ready(h, "raid3")
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid3") })
        end)

        it("counts nobody waiting when the player doesn't inspect", function()
            local druid = Addon.load({ class = "DRUID" })
            druid:joinRaid({ { class = "SHAMAN" } })
            druid:settle()
            druid.state:advance(5)
            assert.same({}, druid.state.inspects)
            assert.equal(0, druid.ns.InspectsWaiting())
        end)

        it("leaves classes with one role and members already placed alone", function()
            local h = raidOf({ { class = "MAGE" }, { class = "DRUID", mainTank = true }, { class = "DRUID", name = "Cat" } },
                { saved = { ROLES = { Cat = "melee" } } })
            h.state:advance(5)
            assert.same({}, h.state.inspects)
        end)

        it("inspects Warriors only when nobody is marked main tank", function()
            local h = raidOf({ { class = "WARRIOR", learned = { "Shield Slam" } } })
            h.state:advance(1.5)
            assert.same({ "raid2" }, h.state.inspects)
            ready(h, "raid2")
            assert.equal("tank", h.ns.RoleOf("raid2"))
            local marked = raidOf({ { class = "WARRIOR" }, { class = "WARRIOR", mainTank = true } })
            marked.state:advance(5)
            assert.same({}, marked.state.inspects)
        end)

        it("waits until after combat", function()
            local h = raidOf({ { class = "DRUID" } })
            h:enterCombat()
            h.state:advance(5)
            assert.same({}, h.state.inspects)
            h:leaveCombat()
            h.state:advance(1.5)
            assert.same({ "raid2" }, h.state.inspects)
        end)

        -- A window from a load-on-demand add-on: shown or not, inspecting
        -- (nil for a client without IsInspecting), and its OnHide hooks
        local function window(h, name, inspecting)
            local frame = { shown = true, hooks = {} }
            function frame:IsShown() return self.shown end
            if inspecting ~= nil then
                function frame:IsInspecting() return inspecting end
            end
            function frame:HookScript(_, fn) table.insert(self.hooks, fn) end
            function frame:Hide()
                self.shown = false
                for _, fn in ipairs(self.hooks) do fn(self) end
            end
            h.env[name] = frame
            h:fire("ADDON_LOADED", "Blizzard_" .. name)
            return frame
        end

        it("waits while someone's talents are open, and starts again when they close", function()
            local h = paladin()
            local talents = window(h, "PlayerSpellsFrame", true)
            h:joinRaid({ { class = "DRUID" } })
            h:settle()
            h.state:advance(5)
            assert.same({}, h.state.inspects)
            talents:Hide()
            h.state:advance(1.5)
            assert.same({ "raid2" }, h.state.inspects)
        end)

        it("doesn't wait on the player's own talents or spellbook", function()
            local h = paladin()
            window(h, "PlayerSpellsFrame", false)
            h:joinRaid({ { class = "DRUID" } })
            h:settle()
            h.state:advance(1.5)
            assert.same({ "raid2" }, h.state.inspects)
        end)

        it("waits on the talent window whatever it shows on a client that can't tell", function()
            local h = paladin()
            window(h, "PlayerSpellsFrame", nil)
            h:joinRaid({ { class = "DRUID" } })
            h:settle()
            h.state:advance(5)
            assert.same({}, h.state.inspects)
        end)

        it("starts again when the Inspect window closes", function()
            local h = paladin()
            local inspect = window(h, "InspectFrame")
            h:joinRaid({ { class = "DRUID" } })
            h:settle()
            h.state:advance(5)
            assert.same({}, h.state.inspects)
            inspect:Hide()
            h.state:advance(1.5)
            assert.same({ "raid2" }, h.state.inspects)
        end)

        it("never inspects while the player has the Inspect window open", function()
            local h = paladin()
            h.env.InspectFrame = { IsShown = function() return true end }
            h:joinRaid({ { class = "DRUID" } })
            h.state:advance(5)
            assert.same({}, h.state.inspects)
        end)

        it("skips members out of range and tries again on the next roster change", function()
            local h = raidOf({ { class = "DRUID", inRange = false } })
            h.state:advance(5)
            assert.same({}, h.state.inspects)
            h.state.members.raid2.inRange = true
            h:fire("GROUP_ROSTER_UPDATE")
            h.state:advance(1.5)
            assert.same({ "raid2" }, h.state.inspects)
        end)

        it("leaves roles alone for Kings' slot", function()
            local h = paladin()
            h.state.random = function() return 0.5 end
            h:joinRaid({ { class = "PALADIN", name = "Zed Peer" }, { class = "DRUID" } })
            h:receive("Zed Peer", "BB:v1:MW")
            h:settle()
            assert.equal("K", h.ns.MySlot())
            h.state.inspects = {}
            h.state:advance(5)
            assert.same({}, h.state.inspects)
        end)

        it("forgets results when the member leaves", function()
            local h = raidOf({ { class = "DRUID", learned = { "Shifting Power" } } })
            h.state:advance(1.5)
            ready(h, "raid2")
            h:joinRaid({})
            h:joinRaid({ { class = "DRUID", learned = { "Shifting Power" } } })
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid2") })
        end)

        it("drops an inspect cut short by combat, and inspects again after", function()
            local h = raidOf({ { class = "DRUID", learned = { "Shifting Power" } } })
            h.state:advance(1.5)
            h:enterCombat()
            h.state:advance(1.5)
            assert.is_nil(h.state.inspecting)
            ready(h, "raid2")
            h:leaveCombat()
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid2") })
            h.state:advance(1.5)
            assert.same({ "raid2", "raid2" }, h.state.inspects)
            ready(h, "raid2")
            assert.same({ "melee", "inspect" }, { h.ns.RoleOf("raid2") })
        end)

        it("inspects a member again when their group role changes, as on a dual spec swap", function()
            local h = raidOf({ { class = "DRUID", name = "Fay Nus", learned = { "Swiftmend" } } })
            h.state:advance(1.5)
            ready(h, "raid2")
            assert.same({ "healer", "inspect" }, { h.ns.RoleOf("raid2") })
            -- They swap to a Feral build, and Forever sets their group role
            h.state.members.raid2.learned = { "Shifting Power" }
            h:fire("ROLE_CHANGED_INFORM", "Fay Nus", "Fay Nus", "HEALER", "DAMAGER")
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid2") })
            h.state:advance(1.5)
            assert.same({ "raid2", "raid2" }, h.state.inspects)
            ready(h, "raid2")
            assert.same({ "melee", "inspect" }, { h.ns.RoleOf("raid2") })
        end)

        it("inspects again after a role change even a member whose talents matched nothing", function()
            local h = raidOf({ { class = "DRUID", name = "Fay Nus", learned = { "Thorns" } } })
            h.state:advance(1.5)
            ready(h, "raid2")
            assert.equal(0, h.ns.InspectsWaiting())
            h:fire("ROLE_CHANGED_INFORM", "Fay Nus", "Fay Nus", "DAMAGER", "HEALER")
            h.state.members.raid2.combatRole = "HEALER"
            -- The new group role places them, so there's nothing to inspect
            assert.same({ "healer", "group" }, { h.ns.RoleOf("raid2") })
            assert.equal(0, h.ns.InspectsWaiting())
            h.state.members.raid2.combatRole = "DAMAGER"
            assert.equal(1, h.ns.InspectsWaiting())
        end)

        it("refuses a shared role seen before the member's role changed", function()
            local h = raidOf({ { class = "DRUID", name = "Fay Nus", learned = { "Swiftmend" } } })
            h.state:advance(10)
            h:fire("ROLE_CHANGED_INFORM", "Fay Nus", "Fay Nus", "HEALER", "DAMAGER")
            local guid = h.env.UnitGUID("raid2")
            h.ns.StoreSeenRole(guid, "healer", "inspect", 5)
            assert.same({ "healer", "class" }, { h.ns.RoleOf("raid2") })
            h.state:advance(5)
            h.ns.StoreSeenRole(guid, "melee", "inspect", 1)
            assert.same({ "melee", "shared" }, { h.ns.RoleOf("raid2") })
        end)

        it("leaves the player and unknown names alone when a role changes", function()
            local h = raidOf({ { class = "DRUID", name = "Fay Nus", learned = { "Swiftmend" } } })
            h.state:advance(1.5)
            ready(h, "raid2")
            h:fire("ROLE_CHANGED_INFORM", "Someone Else", "Someone Else", "HEALER", "DAMAGER")
            h:fire("ROLE_CHANGED_INFORM", h.state.playerName, h.state.playerName, "DAMAGER", "TANK")
            assert.same({ "healer", "inspect" }, { h.ns.RoleOf("raid2") })
        end)

        it("reads the answer for the member inspected, even after the roster moves them", function()
            local cat = { class = "DRUID", name = "Cat", learned = { "Shifting Power" } }
            local shield = { class = "PALADIN", name = "Shield", learned = { "Holy Shield" } }
            local h = raidOf({ cat })
            h.state:advance(1.5)
            assert.same({ "raid2" }, h.state.inspects)
            -- Shield joins and takes raid2 before Cat's answer comes in
            h:joinRaid({ shield, cat })
            ready(h, "raid3")
            assert.same({ "melee", "inspect" }, { h.ns.RoleOf("raid3") })
            assert.are_not.equal("inspect", select(2, h.ns.RoleOf("raid2")))
        end)
    end)

    describe("the player's own role", function()
        local function own(class, known)
            return { Addon.load({ class = class, known = known }).ns.RoleOf("player") }
        end

        it("comes from signature talents, first match first", function()
            assert.same({ "caster", "talents" }, own("DRUID", { "Eclipse" }))
            assert.same({ "tank", "talents" }, own("DRUID", { "Primal Bite", "Shifting Power" }))
            assert.same({ "melee", "talents" }, own("DRUID", { "Shredding Attacks", "Primal Bite" }))
            assert.same({ "melee", "talents" }, own("DRUID", { "Shifting Power" }))
            assert.same({ "melee", "talents" }, own("SHAMAN", { "Stormstrike" }))
            assert.same({ "melee", "talents" }, own("SHAMAN", { "Mental Dexterity" }))
            assert.same({ "caster", "talents" }, own("SHAMAN", { "Elemental Alacrity" }))
            assert.same({ "melee", "talents" }, own("SHAMAN", { "Elemental Alacrity", "Stormstrike" }))
            assert.same({ "healer", "talents" }, own("SHAMAN", { "Elemental Alacrity", "Tidal Mastery" }))
            assert.same({ "caster", "talents" }, own("SHAMAN", { "Nature's Swiftness", "Lightning Mastery" }))
            assert.same({ "healer", "talents" },
                own("PALADIN", { "Shield Specialization", "Seal of Command", "Oath of Light" }))
            assert.same({ "tank", "talents" }, own("PALADIN", { "Shield Specialization", "Seal of Command" }))
            assert.same({ "healer", "talents" }, own("PALADIN", { "Oath of Light" }))
            assert.same({ "melee", "talents" }, own("PALADIN", { "Oath of Light", "Seal of Command", "Repentance" }))
            assert.same({ "tank", "talents" }, own("WARRIOR", { "Shield Slam" }))
        end)

        it("comes from the talent tree, whose ID stays the same at every rank", function()
            -- Known by a higher rank's ID, so IsPlayerSpell misses rank 1's
            local h = Addon.load({ class = "DRUID" })
            h.state.ownTalents = { "Primal Bite" }
            h:fire("SPELLS_CHANGED")
            assert.same({ "tank", "talents" }, { h.ns.RoleOf("player") })
        end)

        it("follows a talent change in the tree", function()
            local h = Addon.load({ class = "DRUID" })
            h.state.ownTalents = { "Primal Bite" }
            h:fire("SPELLS_CHANGED")
            assert.equal("tank", h.ns.RoleOf("player"))
            h.state.ownTalents = { "Eclipse" }
            assert.equal("tank", h.ns.RoleOf("player"))
            h:fire("SPELLS_CHANGED")
            assert.same({ "caster", "talents" }, { h.ns.RoleOf("player") })
        end)

        it("is the class default without a signature talent", function()
            assert.same({ "healer", "class" }, own("DRUID", {}))
            assert.same({ "healer", "class" }, own("SHAMAN", {}))
        end)

        it("comes from the talent tree with the most points", function()
            local h = paladin()
            h.state.talents = { 5, 31, 15 }
            assert.same({ "tank", "talents" }, { h.ns.RoleOf("player") })
        end)

        it("is the class default without the points per tree API", function()
            local h = paladin()
            h.state.talents = { 5, 31, 15 }
            h.env.C_Traits.GetGroupCurrencyInfo = nil
            assert.same({ "healer", "class" }, { h.ns.RoleOf("player") })
        end)

        it("is the class default without talents", function()
            local h = paladin()
            assert.same({ "healer", "class" }, { h.ns.RoleOf("player") })
        end)

        it("is the class default on a tie for the most points", function()
            local h = Addon.load({ class = "SHAMAN" })
            h.state.talents = { 20, 20, 5 }
            assert.same({ "healer", "class" }, { h.ns.RoleOf("player") })
        end)

        it("is a bear for a Feral Druid by points, without a signature talent", function()
            local h = Addon.load({ class = "DRUID" })
            h.state.talents = { 0, 31, 5 }
            assert.same({ "tank", "talents" }, { h.ns.RoleOf("player") })
        end)

        it("is melee for a Warrior with Arms and Fury tied, both melee", function()
            local h = Addon.load({ class = "WARRIOR" })
            h.state.talents = { 20, 20, 5 }
            assert.same({ "melee", "talents" }, { h.ns.RoleOf("player") })
        end)

        it("follows a point spent in the talent tree", function()
            local h = Addon.load({ class = "SHAMAN" })
            h.state.talents = { 10, 0, 9 }
            assert.equal("caster", h.ns.RoleOf("player"))
            h.state.talents = { 10, 0, 11 }
            h:fire("TRAIT_CONFIG_UPDATED", 2)
            assert.equal("caster", h.ns.RoleOf("player"))
            h:fire("TRAIT_CONFIG_UPDATED", 1)
            assert.same({ "healer", "talents" }, { h.ns.RoleOf("player") })
        end)

        it("comes from signature talents before the points", function()
            local h = Addon.load({ class = "SHAMAN", known = { "Stormstrike" } })
            h.state.talents = { 0, 21, 30 }
            assert.same({ "melee", "talents" }, { h.ns.RoleOf("player") })
        end)

        it("follows the points after a talent change", function()
            local h = Addon.load({ class = "SHAMAN" })
            h.state.talents = { 31, 0, 7 }
            assert.equal("caster", h.ns.RoleOf("player"))
            h.state.talents = { 0, 0, 38 }
            h:fire("SPELLS_CHANGED")
            assert.same({ "healer", "talents" }, { h.ns.RoleOf("player") })
        end)

        it("is overridden by the manual list", function()
            local h = paladin({ saved = { ROLES = { Tester = "melee" } } })
            h.state.talents = { 31, 0, 0 }
            assert.same({ "melee", "manual" }, { h.ns.RoleOf("player") })
        end)

        it("is the class default for classes with one role", function()
            local h = Addon.load({ class = "MAGE" })
            h.state.talents = { 31, 0, 0 }
            assert.equal("caster", h.ns.RoleOf("player"))
        end)
    end)

    describe("blessings in a party", function()
        it("give nothing once the class list is used up", function()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinParty({ { class = "WARRIOR" } })
            h:give("Blessing of Might", { unit = "party1", fromPlayer = false })
            h:give("Blessing of Kings", { unit = "party1", fromPlayer = false })
            assert.is_nil(h:shown())
        end)

        it("still follow the class lists", function()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinParty({ { class = "DRUID" } })
            h:give("Blessing of Wisdom", { unit = "party1", fromPlayer = false })
            h:give("Blessing of Kings", { unit = "party1", fromPlayer = false })
            assert.same({ "Blessing of Might > party1" }, h:buffUp())
        end)

        it("follow a tank's role list", function()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinParty({ { class = "WARRIOR", combatRole = "TANK" }, { class = "WARRIOR" } })
            assert.same({ "Blessing of Kings > party1", "Blessing of Might > party2" }, h:buffUp())
        end)

        it("follow a healer's role list", function()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinParty({ { class = "PALADIN", combatRole = "HEALER" }, { class = "PALADIN" } })
            assert.same({ "Blessing of Wisdom > party1", "Blessing of Kings > party2" }, h:buffUp())
        end)

        it("keep the class list for a damage dealer", function()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinParty({ { class = "DRUID", combatRole = "DAMAGER" } })
            assert.same({ "Blessing of Kings > party1" }, h:buffUp())
        end)

        it("change when a role is set", function()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinParty({ { class = "WARRIOR" } })
            assert.equal("Blessing of Might", h:shown())
            h.state.members.party1.combatRole = "TANK"
            h:fire("PLAYER_ROLES_ASSIGNED")
            assert.equal("Blessing of Kings", h:shown())
        end)

        it("follow a role set with /bb role", function()
            local h = paladin()
            h:give("Blessing of Might")
            h:joinParty({ { class = "WARRIOR", name = "Tom Tank" } })
            h:slash("role tom tank")
            assert.same({ "Blessing of Kings > party1" }, h:buffUp())
        end)
    end)

    describe("Inspect in a party", function()
        local function ready(h, unit)
            h:fire("INSPECT_READY", h.env.UnitGUID(unit))
        end

        -- A Paladin already wearing Might, in a party
        local function partyOf(members)
            local h = paladin()
            h:give("Blessing of Might")
            h:joinParty(members)
            return h
        end

        it("reads a hybrid's talents, and their role picks the blessing", function()
            local h = partyOf({ { class = "DRUID", learned = { "Shifting Power" } } })
            assert.equal("Blessing of Kings", h:shown())
            h.state:advance(1.5)
            assert.same({ "party1" }, h.state.inspects)
            ready(h, "party1")
            assert.same({ "melee", "inspect" }, { h.ns.RoleOf("party1") })
            assert.same({ "Blessing of Might > party1" }, h:buffUp())
        end)

        it("doesn't inspect a member the group role already places", function()
            local h = partyOf({ { class = "DRUID", combatRole = "TANK" } })
            h.state:advance(5)
            assert.same({}, h.state.inspects)
        end)

        it("doesn't inspect for a Paladin not buffing the group, or for other classes", function()
            local off = paladin()
            off:setting("GROUP_BUFFING", false)
            off:joinParty({ { class = "DRUID" } })
            off.state:advance(5)
            local druid = Addon.load({ class = "DRUID" })
            druid:joinParty({ { class = "SHAMAN" } })
            druid.state:advance(5)
            assert.same({}, off.state.inspects)
            assert.same({}, druid.state.inspects)
        end)

        it("gives tries back on zoning to members it couldn't place", function()
            local h = partyOf({ { class = "DRUID" }, { class = "SHAMAN", learned = { "Stormstrike" } } })
            h.state:advance(1.5)
            h.state:advance(1.5)
            -- party1 never answers, as from inside an instance; party2 does
            for _ = 1, 30 do
                if h.state.inspecting == "party2" then ready(h, "party2") end
                h.state:advance(1.5)
            end
            assert.equal(0, h.ns.InspectsWaiting())
            assert.equal("melee", h.ns.RoleOf("party2"))
            h:fire("PLAYER_ENTERING_WORLD", false, false)
            assert.equal(1, h.ns.InspectsWaiting())
        end)
    end)
end)
