local Addon = require("helpers.load_addon")

describe("saved config", function()
    it("uses defaults on first load", function()
        local h = Addon.load()
        assert.same({
            HIDE_ICON = false,
            HIDE_TEXT = false,
            BORDERLESS_ICON = false,
            ICON_SIZE = 48,
            TEXT_SIZE = 12,
            DEBUG_MODE = false,
            BLOODRAGE = false,
            PALADIN_BLESSING = "Blessing of Might",
            PALADIN_AURA = "Devotion Aura",
            MAGE_ARMOR = "Ice Armor",
            MAGE_ARMOR_RAID = "Mage Armor",
            EAT_REMINDER = false,
            ARCANE_CENSER = false,
            CHEETAH_REMINDER = true,
            SHAMAN_IMBUE = "Rockbiter Weapon",
            ROGUE_POISON_MAINHAND = "Instant Poison",
            ROGUE_POISON_OFFHAND = "Instant Poison",
            TRACK_TREASURE = true,
            GROUP_BUFFING = true,
            ROLES = {},
            CAST_ORDER = {},
            BLESSING_ORDER = {},
            ROLE_ORDER = {},
            RIGHTEOUS_FURY_TALENT = true,
        }, h.ns.config)
        assert.equal(h.ns.config, h.env.BuffBotConfig)
    end)

    it("keeps the tracker per character, unpicked on first load", function()
        local h = Addon.load()
        assert.same({ TRACKER = "" }, h.ns.charConfig)
        assert.equal(h.ns.charConfig, h.env.BuffBotCharConfig)
    end)

    it("loads a saved tracker", function()
        local h = Addon.load({ charSaved = { TRACKER = "Find Herbs" } })
        assert.equal("Find Herbs", h:settingNamed("Auto tracking"):GetValue())
    end)

    it("prints the load message and the drag hint on first load", function()
        local h = Addon.load()
        assert.is_true(h:printed("Loaded. /bb"))
        assert.is_true(h:printed("v" .. h.env.C_AddOns.GetAddOnMetadata("BuffBot", "Version") .. "|r"))
        assert.is_true(h:printed("You can drag the BuffBot button by holding Alt."))
    end)

    it("uses the saved config when present", function()
        local saved = { HIDE_TEXT = true, DEBUG_MODE = false }
        local h = Addon.load({ saved = saved })
        assert.equal(saved, h.ns.config)
        assert.is_true(h.ns.config.HIDE_TEXT)
    end)

    it("turns an old SUGGESTION_LIST into HIDE_TEXT", function()
        local h = Addon.load({ saved = { SUGGESTION_LIST = false } })
        assert.is_true(h.ns.config.HIDE_TEXT)
        assert.is_nil(h.ns.config.SUGGESTION_LIST)
        h = Addon.load({ saved = { SUGGESTION_LIST = true } })
        assert.is_false(h.ns.config.HIDE_TEXT)
        assert.is_nil(h.ns.config.SUGGESTION_LIST)
    end)

    it("drops the old STRICT_ARMOR", function()
        local h = Addon.load({ saved = { STRICT_ARMOR = true } })
        assert.is_nil(h.ns.config.STRICT_ARMOR)
    end)

    it("drops the old RAID_BUFFING", function()
        local h = Addon.load({ saved = { RAID_BUFFING = true } })
        assert.is_nil(h.ns.config.RAID_BUFFING)
    end)

    it("turns an old WISDOM_SELF into PALADIN_BLESSING", function()
        local h = Addon.load({ saved = { WISDOM_SELF = true } })
        assert.equal("Blessing of Wisdom", h.ns.config.PALADIN_BLESSING)
        assert.is_nil(h.ns.config.WISDOM_SELF)
        h = Addon.load({ saved = { WISDOM_SELF = false } })
        assert.equal("Blessing of Might", h.ns.config.PALADIN_BLESSING)
        assert.is_nil(h.ns.config.WISDOM_SELF)
    end)

    it("fills in settings missing from an older saved config", function()
        local h = Addon.load({ saved = { HIDE_TEXT = true, CHEETAH_REMINDER = false } })
        assert.is_true(h.ns.config.HIDE_TEXT)
        assert.is_false(h.ns.config.CHEETAH_REMINDER)
        assert.is_true(h.ns.config.GROUP_BUFFING)
        assert.is_false(h.ns.config.BLOODRAGE)
    end)

    it("an older saved config without the Cheetah setting gets the default", function()
        local h = Addon.load({
            class = "HUNTER",
            known = { "Aspect of the Hawk" },
            saved = { HIDE_TEXT = false },
        })
        assert.is_true(h.ns.config.CHEETAH_REMINDER)
        h.state:giveAura("Aspect of the Cheetah")
        h:refresh()
        assert.equal("Aspect of the Hawk", h:shown())
    end)

    it("restores a saved button position", function()
        local h = Addon.load({ saved = { buttonPosition = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 10, y = -20 } } })
        assert.same({ "TOPLEFT", h.env.UIParent, "TOPLEFT", 10, -20 }, { h.button:GetPoint() })
        assert.is_false(h:printed("You can drag"))
    end)

    it("restores a position saved in the old list format", function()
        local h = Addon.load({ saved = { buttonPosition = { "TOPLEFT", {}, "TOPLEFT", 10, -20 } } })
        assert.same({ "TOPLEFT", h.env.UIParent, "TOPLEFT", 10, -20 }, { h.button:GetPoint() })
        assert.same({ point = "TOPLEFT", relativePoint = "TOPLEFT", x = 10, y = -20 }, h.ns.config.buttonPosition)
    end)

    it("restores an old-format position whose anchor frame was lost", function()
        local h = Addon.load({ saved = { buttonPosition = { [1] = "CENTER", [3] = "CENTER", [4] = 30, [5] = 40 } } })
        assert.same({ "CENTER", h.env.UIParent, "CENTER", 30, 40 }, { h.button:GetPoint() })
    end)

    it("falls back to the default position for an unreadable saved position", function()
        local h = Addon.load({ saved = { buttonPosition = {} } })
        assert.same({ "CENTER", h.env.UIParent, "CENTER", 100, 0 }, { h.button:GetPoint() })
        assert.is_nil(h.ns.config.buttonPosition)
    end)

    it("saves the dragged position without the anchor frame", function()
        local h = Addon.load()
        h.state.altDown, h.state.mouseDown, h.state.mouseOver = true, true, h.button
        h.button:GetScript("OnMouseDown")(h.button, "LeftButton")
        h.button:SetPoint("TOPLEFT", h.env.UIParent, "TOPLEFT", 50, -60)
        h.button:GetScript("OnMouseUp")(h.button, "LeftButton")
        assert.same({ point = "TOPLEFT", relativePoint = "TOPLEFT", x = 50, y = -60 }, h.ns.config.buttonPosition)
    end)

    it("doesn't move the button when the keybind is pressed with Alt held", function()
        local h = Addon.load()
        h.state.altDown = true
        local function press() h.button:GetScript("OnMouseDown")(h.button, "LeftButton") end
        press()
        h.state.mouseOver = h.button
        press()
        -- Turning the camera with the left button, the mouse off the button
        h.state.mouseOver, h.state.mouseDown = nil, true
        press()
        assert.is_nil(h.button.calls.StartMoving)
    end)
end)

describe("slash commands", function()
    it("registers /bb and /buffbot", function()
        local h = Addon.load()
        assert.equal("/bb", h.env.SLASH_BUFFBOTSETTINGS1)
        assert.equal("/buffbot", h.env.SLASH_BUFFBOTSETTINGS2)
    end)

    it("/bb opens the settings panel", function()
        local h = Addon.load()
        h:slash("")
        assert.equal("BuffBot", h.state.openedCategory)
    end)

    it("/bb in combat opens the settings once, after combat", function()
        local h = Addon.load()
        h:enterCombat()
        h:slash("")
        assert.is_nil(h.state.openedCategory)
        assert.is_true(h:printed("BuffBot: the settings will open after combat."))
        h:leaveCombat()
        assert.equal("BuffBot", h.state.openedCategory)
        h.state.openedCategory = nil
        h:enterCombat()
        h:leaveCombat()
        assert.is_nil(h.state.openedCategory)
    end)

    it("/bb buffs prints the current buff list", function()
        local h = Addon.load({ class = "MAGE", known = { "Arcane Intellect", "Dampen Magic" } })
        h:slash("buffs")
        assert.is_true(h:printed("BuffBot buffs: Arcane Intellect, Dampen Magic"))
    end)

    it("/bb buffs with an empty list says so", function()
        local h = Addon.load({ class = "WARRIOR" })
        h:slash("buffs")
        assert.is_true(h:printed("BuffBot buffs: none"))
    end)

    it("/bb debug toggles debug mode", function()
        local h = Addon.load()
        h:slash("debug")
        assert.is_true(h.ns.config.DEBUG_MODE)
        assert.is_true(h:printed("BuffBot Debug Mode - true"))
        h:slash("debug")
        assert.is_false(h.ns.config.DEBUG_MODE)
    end)
end)

describe("settings panel", function()
    local function shown(h) return h:shown() end

    -- { label, key, load options, what ticking it changes, setup }
    local checkboxes = {
        { "Hide Icon", "HIDE_ICON", { class = "WARRIOR", known = { "Battle Shout" } },
            function(h) return h.button:GetNormalTexture():GetAlpha() end },
        { "Borderless Icon", "BORDERLESS_ICON", { class = "WARRIOR", known = { "Battle Shout" } },
            function(h) return h.button:GetNormalTexture().calls.SetTexCoord end },
        { "Hide Text", "HIDE_TEXT", { class = "PRIEST", known = { "Power Word: Fortitude" } },
            function(h) return h:suggestions() end },
        { "Always try Bloodrage out of combat", "BLOODRAGE", { class = "WARRIOR", known = { "Battle Shout", "Bloodrage" } },
            function(h) return h.button:GetAttribute("macrotext1") end,
            function(h) h:setOutOfPower("Battle Shout", true) end },
        { "Remind me to eat while leveling", "EAT_REMINDER", { level = 30 }, function(h) return h.button:IsShown() end },
        { "Use Arcane Censer", "ARCANE_CENSER", {}, function(h) return h.button:IsShown() end,
            function(h) h:bag("Arcane Censer") end },
        { "Reminder to leave Cheetah", "CHEETAH_REMINDER", { class = "HUNTER", known = { "Aspect of the Hawk" } },
            shown, function(h) h:give("Aspect of the Cheetah") end },
        { "Auto Find Treasure", "TRACK_TREASURE", { known = { "Find Treasure" }, saved = { TRACK_TREASURE = false } },
            function(h) return h.state.auras["Find Treasure"] ~= nil end,
            function(h) h.state:advance(11) end },
    }

    for _, row in ipairs(checkboxes) do
        local label, key, opts, observe, setup = unpack(row)
        it("'" .. label .. "' is a checkbox bound to " .. key .. " that takes effect", function()
            local h = Addon.load(opts)
            if setup then setup(h) end
            local control = h:control(label)
            assert.equal("checkbox", control.kind)
            assert.is_string(control.tooltip)
            assert.are_not.equal("", control.tooltip)
            local setting = control.setting
            local initial = h.ns.config[key]
            assert.equal(initial, setting:GetValue())
            local before = observe(h)
            setting:SetValue(not initial)
            assert.equal(not initial, h.ns.config[key])
            assert.are_not.same(before, observe(h))
        end)
    end

    it("registers the page once, after the saved config loads", function()
        local h = Addon.load({ saved = { HIDE_TEXT = true } })
        assert.is_true(h.state.categories.BuffBot.registered)
        assert.is_true(h:settingNamed("Hide Text"):GetValue())
    end)

    it("no longer has the checkboxes the Class Buff Order page replaced", function()
        local h = Addon.load()
        for _, label in ipairs({ "Skip Dampen Magic", "Recommend Righteous Fury", "Skip Thorns",
            "Skip Lightning Shield", "Skip Inner Fire" }) do
            assert.has_error(function() h:control(label) end)
        end
    end)

    it("'Hide Text' hides the suggestion list straight away", function()
        local h = Addon.load({ class = "PRIEST", known = { "Power Word: Fortitude", "Inner Fire" } })
        assert.are_not.same({}, h:suggestions())
        h:settingNamed("Hide Text"):SetValue(true)
        assert.same({}, h:suggestions())
    end)

    it("puts appearance, tracking, consumables, group, then the class settings under headers", function()
        local h = Addon.load()
        local order = {}
        for _, control in ipairs(h.ns.settingsControls) do
            if control.kind == "header" then
                table.insert(order, control.label)
            elseif control.kind == "text" or control.kind == "button" or control.kind == "keybind" then
                table.insert(order, control.kind)
            elseif control.label == "Auto tracking" or control.label == "Auto Find Treasure"
                or control.label == "Buff your group" then
                table.insert(order, control.label)
            end
        end
        assert.same({ "text", "keybind", "Appearance", "button", "Tracking", "Auto tracking", "Auto Find Treasure", "Consumables", "Group",
            "Buff your group", "Class Settings" }, order)
    end)

    -- The page as the Settings window shows it
    local function showPage(h)
        local page = h.state.categories.BuffBot.frame
        page:GetScript("OnShow")(page)
        return page
    end

    it("is a canvas page, which Settings search leaves out", function()
        local h = Addon.load()
        assert.is_true(h.state.categories.BuffBot.registered)
        assert.is_function(h.state.categories.BuffBot.frame.OnDefault)
    end)

    it("starts with the line on how to open the page and move the button", function()
        local h = Addon.load()
        showPage(h)
        assert.equal("/bb or /buffbot for settings. Alt+drag to move button. /bb help for more commands.",
            h.ns.settingsControls[1].line:GetText())
    end)

    local CAST = "CLICK BUFFBOT_MacroButton:LeftButton"

    -- The cast key button, with the page shown
    local function keyButton(h)
        showPage(h)
        for _, control in ipairs(h.ns.settingsControls) do
            if control.kind == "keybind" then return control.widget end
        end
        error("no cast key row")
    end

    local function press(button, key) button:GetScript("OnKeyDown")(button, key) end

    it("shows the cast key on its row, or that none is bound", function()
        local h = Addon.load({ keyBindings = { F = CAST } })
        assert.equal("F", keyButton(h):GetText())
        h = Addon.load()
        assert.is_truthy(keyButton(h):GetText():find("Not Bound", 1, true))
    end)

    it("click, then a key, binds it to the cast button in place of the old key", function()
        local h = Addon.load({ keyBindings = { F = CAST } })
        local button = keyButton(h)
        button:Click("LeftButton")
        assert.equal("Press a key", button:GetText())
        press(button, "G")
        assert.equal(CAST, h.state.keyBindings.G)
        assert.is_nil(h.state.keyBindings.F)
        assert.equal(2, h.state.savedBindingSet)
        assert.equal("G", button:GetText())
    end)

    it("takes Shift, Ctrl and Alt with the key, and waits past them on their own", function()
        local h = Addon.load()
        local button = keyButton(h)
        button:Click("LeftButton")
        h.state.shiftDown, h.state.ctrlDown = true, true
        press(button, "LSHIFT")
        assert.is_nil(next(h.state.keyBindings))
        press(button, "F")
        assert.equal(CAST, h.state.keyBindings["CTRL-SHIFT-F"])
    end)

    it("takes mouse buttons 3 to 5", function()
        local h = Addon.load()
        local button = keyButton(h)
        button:Click("LeftButton")
        button:Click("Button4")
        assert.equal(CAST, h.state.keyBindings.BUTTON4)
    end)

    it("Escape stops listening without binding", function()
        local h = Addon.load({ keyBindings = { F = CAST } })
        local button = keyButton(h)
        button:Click("LeftButton")
        press(button, "ESCAPE")
        assert.same({ F = CAST }, h.state.keyBindings)
        assert.equal("F", button:GetText())
    end)

    it("right-click clears the cast key", function()
        local h = Addon.load({ keyBindings = { F = CAST } })
        local button = keyButton(h)
        button:Click("RightButton")
        assert.is_nil(h.state.keyBindings.F)
        assert.is_truthy(button:GetText():find("Not Bound", 1, true))
    end)

    it("says what a key did before it took it", function()
        local h = Addon.load({ keyBindings = { G = "TOGGLEBACKPACK" } })
        local button = keyButton(h)
        button:Click("LeftButton")
        press(button, "G")
        assert.equal(CAST, h.state.keyBindings.G)
        assert.is_true(h:printed("BuffBot: G rebound. Name of TOGGLEBACKPACK unbound!"))
    end)

    it("greys out in combat and stops listening, then comes back after", function()
        local h = Addon.load({ keyBindings = { F = CAST } })
        local button = keyButton(h)
        button:Click("LeftButton")
        h:enterCombat()
        assert.is_false(button:IsEnabled())
        assert.equal("F", button:GetText())
        press(button, "G")
        assert.same({ F = CAST }, h.state.keyBindings)
        h:leaveCombat()
        assert.is_true(button:IsEnabled())
    end)

    it("shows each setting's saved value when the page opens", function()
        local h = Addon.load({ saved = { HIDE_TEXT = true, MAGE_ARMOR = "Mage Armor" } })
        showPage(h)
        assert.is_true(h:control("Hide Text").widget:GetChecked())
        assert.is_false(h:control("Hide Icon").widget:GetChecked())
        local selected
        for _, item in ipairs(h:control("Mage armor").widget.menu) do
            if item.isSelected() then selected = item.text end
        end
        assert.equal("Mage Armor", selected)
    end)

    it("clicking a checkbox changes its setting", function()
        local h = Addon.load()
        showPage(h)
        h:control("Hide Text").widget:Click()
        assert.is_true(h.ns.config.HIDE_TEXT)
    end)

    it("Icon Size resizes the button as the slider moves", function()
        local h = Addon.load({ class = "WARRIOR", known = { "Battle Shout" } })
        assert.same({ 48, 48 }, h.button.calls.SetSize)
        showPage(h)
        local slider = h:control("Icon Size").widget
        assert.equal(48, slider.value)
        slider:SetValue(64)
        assert.equal(64, h.ns.config.ICON_SIZE)
        assert.equal(64, slider.rightText)
        assert.same({ 64, 64 }, h.button.calls.SetSize)
    end)

    it("Icon Size waits until after combat", function()
        local h = Addon.load({ class = "WARRIOR", known = { "Battle Shout" } })
        h:enterCombat()
        h:control("Icon Size").widget:SetValue(64)
        assert.same({ 48, 48 }, h.button.calls.SetSize)
        h:leaveCombat()
        assert.same({ 64, 64 }, h.button.calls.SetSize)
    end)

    it("Text Size resizes the suggestion list and spaces its lines", function()
        local h = Addon.load({ class = "PRIEST", known = { "Power Word: Fortitude", "Inner Fire" } })
        h:control("Text Size").widget:SetValue(20)
        assert.equal(20, h.ns.config.TEXT_SIZE)
        for i, offset in ipairs({ -2, -25 }) do
            local line = h.ns.suggestionList[i]
            assert.equal(20, (select(2, line:GetFont())))
            assert.same({ "TOPLEFT", h.button, "BOTTOMLEFT", 0, offset }, { line:GetPoint() })
        end
    end)

    it("uses the saved sizes, and Defaults puts them back", function()
        local h = Addon.load({ class = "PRIEST", known = { "Inner Fire" }, saved = { ICON_SIZE = 32, TEXT_SIZE = 9 } })
        assert.same({ 32, 32 }, h.button.calls.SetSize)
        assert.equal(9, (select(2, h.ns.suggestionList[1]:GetFont())))
        local page = showPage(h)
        assert.equal(32, h:control("Icon Size").widget.value)
        page:OnDefault()
        assert.same({ 48, 48 }, h.button.calls.SetSize)
        assert.equal(12, (select(2, h.ns.suggestionList[1]:GetFont())))
        assert.equal(48, h:control("Icon Size").widget.value)
    end)

    it("picking from a dropdown changes its setting", function()
        local h = Addon.load()
        showPage(h)
        for _, item in ipairs(h:control("Shaman weapon imbue").widget.menu) do
            if item.text == "Windfury Weapon" then item.setSelected() end
        end
        assert.equal("Windfury Weapon", h.ns.config.SHAMAN_IMBUE)
    end)

    it("the Settings window's Defaults button puts every setting back", function()
        local h = Addon.load({ saved = { HIDE_TEXT = true, SHAMAN_IMBUE = "Windfury Weapon" } })
        local page = showPage(h)
        page:OnDefault()
        assert.is_false(h.ns.config.HIDE_TEXT)
        assert.equal("Rockbiter Weapon", h.ns.config.SHAMAN_IMBUE)
        assert.is_false(h:control("Hide Text").widget:GetChecked())
    end)

    it("/bb help and unknown commands list the commands", function()
        local h = Addon.load()
        h:slash("help")
        assert.is_true(h:printed("BuffBot commands:"))
        assert.is_true(h:printed("/bb status - Prints what BuffBot sees"))
        h.state.printed = {}
        h:slash("nonsense")
        assert.is_true(h:printed("BuffBot commands:"))
    end)

    local function resetButton(h)
        for _, control in ipairs(h.ns.settingsControls) do
            if control.kind == "button" and control.buttonText == "Reset Button Position" then return control end
        end
        error("no reset button")
    end

    it("reset button moves the cast button back to the default position", function()
        local h = Addon.load()
        h.button:SetPoint("TOPLEFT", h.env.UIParent, "TOPLEFT", 1, 1)
        resetButton(h).onClick()
        assert.same({ "CENTER", h.env.UIParent, "CENTER", 100, 0 }, { h.button:GetPoint() })
    end)

    it("reset button does nothing in combat", function()
        local h = Addon.load()
        h.button:SetPoint("TOPLEFT", h.env.UIParent, "TOPLEFT", 1, 1)
        h:enterCombat()
        resetButton(h).onClick()
        assert.same({ "TOPLEFT", h.env.UIParent, "TOPLEFT", 1, 1 }, { h.button:GetPoint() })
        assert.is_true(h:printed("can't move the button in combat"))
    end)
end)
