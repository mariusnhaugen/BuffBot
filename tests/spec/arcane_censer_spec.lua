local Addon = require("helpers.load_addon")

describe("Arcane Censer", function()
    local function withCenser(opts)
        opts = opts or {}
        opts.config = opts.config or { ARCANE_CENSER = true }
        local h = Addon.load(opts)
        h:bag("Arcane Censer")
        h:refresh()
        return h
    end

    it("is off by default", function()
        local h = Addon.load()
        h:bag("Arcane Censer")
        h:refresh()
        assert.is_false(h.button:IsShown())
    end)

    it("uses the Censer when Magical Awareness is gone", function()
        local h = withCenser()
        assert.equal("Arcane Censer", h:shown())
        assert.same({ "Arcane Censer" }, h:suggestions())
    end)

    it("hides once the buff is up, and comes back when it drops", function()
        local h = withCenser()
        h:give("Magical Awareness")
        assert.is_false(h.button:IsShown())
        h:remove("Magical Awareness")
        assert.equal("Arcane Censer", h:shown())
    end)

    it("uses it again in the buff's last 5 minutes", function()
        local h = withCenser()
        h:give("Magical Awareness", { duration = 7200, remaining = 600 })
        assert.is_false(h.button:IsShown())
        h:give("Magical Awareness", { duration = 7200, remaining = 240 })
        assert.equal("Arcane Censer", h:shown())
    end)

    it("waits out the Censer's cooldown, then comes back on the next event", function()
        local h = withCenser()
        h.state.itemCooldowns[275730] = { start = h.state.time, duration = 30 }
        h:refresh()
        assert.is_false(h.button:IsShown())
        h.state:advance(31)
        h:refresh()
        assert.equal("Arcane Censer", h:shown())
    end)

    it("ignores a global cooldown on the Censer", function()
        local h = withCenser()
        h.state.itemCooldowns[275730] = { start = h.state.time, duration = 1.5 }
        h:refresh()
        assert.equal("Arcane Censer", h:shown())
    end)

    it("stays quiet without the Censer in the bags", function()
        local h = withCenser()
        h:bag("Arcane Censer", 0)
        assert.is_false(h.button:IsShown())
    end)

    it("comes after the player's own buffs", function()
        local h = withCenser({ class = "PRIEST", known = { "Power Word: Fortitude" } })
        assert.equal("Power Word: Fortitude", h:shown())
        assert.same({ "Power Word: Fortitude", "Arcane Censer" }, h:suggestions())
    end)

    it("hides in combat, and comes back after", function()
        local h = withCenser()
        h:enterCombat()
        assert.is_false(h.button:IsShown())
        h:leaveCombat()
        assert.equal("Arcane Censer", h:shown())
    end)

    it("shows in /bb status", function()
        local h = withCenser()
        h:slash("status")
        assert.is_true(h:printed("Next: Magical Awareness on you"))
    end)
end)
