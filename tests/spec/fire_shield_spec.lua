local Addon = require("helpers.load_addon")

describe("Fire Shield", function()
    local function druid()
        return Addon.load({ class = "DRUID", known = { "Thorns" } })
    end

    -- A Druid whose own Thorns was last seen at this strength, now gone
    local function druidWithThorns(points)
        local h = druid()
        h:give("Thorns", { points = { points } })
        h:remove("Thorns")
        return h
    end

    local function fireShield(h, points)
        h:give("Fire Shield", { fromPlayer = false, points = points and { points } })
    end

    it("skips Thorns before the Druid's own Thorns has been seen", function()
        local h = druid()
        fireShield(h, 30)
        assert.is_nil(h:shown())
    end)

    it("skips Thorns when stronger", function()
        local h = druidWithThorns(18)
        fireShield(h, 36)
        assert.is_nil(h:shown())
    end)

    it("doesn't block a stronger Thorns", function()
        local h = druidWithThorns(40)
        fireShield(h, 36)
        assert.equal("Thorns", h:shown())
    end)

    it("needs to win by a point, since its own strength is an estimate", function()
        local h = druidWithThorns(36)
        fireShield(h, 36)
        assert.is_nil(h:shown())
        h:give("Fire Shield", { fromPlayer = false, points = { 35 } })
        assert.equal("Thorns", h:shown())
    end)

    it("skips Thorns when its strength can't be read", function()
        local h = druidWithThorns(40)
        fireShield(h, nil)
        assert.is_nil(h:shown())
    end)

    describe("with spell power", function()
        -- Probed: 18 at 0 spell power, 22 with 64 (18 + 0.06 * 64 = 21.84)
        local function druidAt(power, points)
            local h = druid()
            h.state.spellPower = power
            h:give("Thorns", { points = { points } })
            h:remove("Thorns")
            return h
        end

        it("counts spell power put on since Thorns was seen", function()
            local h = druidAt(0, 18)
            h.state.spellPower = 64
            fireShield(h, 20)
            assert.equal("Thorns", h:shown())
        end)

        it("counts spell power taken off since Thorns was seen", function()
            local h = druidAt(64, 22)
            h.state.spellPower = 0
            fireShield(h, 20)
            assert.is_nil(h:shown())
        end)
    end)

    it("brings Thorns back when it drops", function()
        local h = druid()
        fireShield(h, 30)
        h:remove("Fire Shield")
        assert.equal("Thorns", h:shown())
    end)

    it("names the skip in /bb status", function()
        local h = druid()
        fireShield(h, 30)
        h:slash("status")
        assert.is_true(h:printed("Skipped: Thorns (Fire Shield is stronger)"))
    end)

    it("leaves Mark of the Wild alone", function()
        local h = Addon.load({ class = "DRUID", known = { "Mark of the Wild", "Thorns" } })
        fireShield(h, 30)
        assert.same({ "Mark of the Wild" }, h:buffUp())
    end)
end)
