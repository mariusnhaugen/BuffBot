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

    it("doesn't block on a tie", function()
        local h = druidWithThorns(36)
        fireShield(h, 36)
        assert.equal("Thorns", h:shown())
    end)

    it("skips Thorns when its strength can't be read", function()
        local h = druidWithThorns(40)
        fireShield(h, nil)
        assert.is_nil(h:shown())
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
