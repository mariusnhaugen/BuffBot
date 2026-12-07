local Addon = require("helpers.load_addon")

describe("Fire Shield", function()
    local function druid()
        return Addon.load({ class = "DRUID", known = { "Thorns" } })
    end

    it("skips Thorns while it's up", function()
        local h = druid()
        h:give("Fire Shield")
        assert.is_nil(h:shown())
    end)

    it("brings Thorns back when it drops", function()
        local h = druid()
        h:give("Fire Shield")
        h:remove("Fire Shield")
        assert.equal("Thorns", h:shown())
    end)

    it("names the skip in /bb status", function()
        local h = druid()
        h:give("Fire Shield")
        h:slash("status")
        assert.is_true(h:printed("Skipped: Thorns (Fire Shield is up)"))
    end)

    it("leaves Mark of the Wild alone", function()
        local h = Addon.load({ class = "DRUID", known = { "Mark of the Wild", "Thorns" } })
        h:give("Fire Shield")
        assert.same({ "Mark of the Wild" }, h:buffUp())
    end)
end)
