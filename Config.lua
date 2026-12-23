local _, BuffBot = ...

local category

-- The chat commands, for /bb help: command, what it does
local COMMANDS = {
    { "/bb", "Opens the settings page (also /buffbot)." },
    { "/bb status", "Prints what BuffBot sees and why the button shows what it does. Send a screenshot of it with a bug report." },
    { "/bb debug", "Turns a log in chat on or off: the next cast or why there's none, buffs left off or skipped, blessing slots, roles, add-on messages. Stays on until turned off." },
    { "/bb debug talents", "Prints your signature talents and the role they give. With another player targeted, inspects them and prints theirs too." },
    { "/bb debug messaging", "Prints the channel role messages go on, the role you announce, and the roles heard from the group, and for Druids the Thorns strength shared." },
    { "/bb buffs", "Prints your current buff list." },
    { "/bb raid", "Shows which blessing each BuffBot Paladin gives, the Paladins not on BuffBot, and every raid member's role." },
    { "/bb role <name> <role>", "Sets a party or raid member's role for blessings: tank, melee, ranged, caster or healer. Part of the name will do; /bb role <name> clears it." },
}

local function PrintHelp()
    print("BuffBot commands:")
    for _, command in ipairs(COMMANDS) do print(command[1] .. " - " .. command[2]) end
end

-- Add-ons can't open the Settings window in combat, so it opens after
local openAfterCombat = false

function BuffBot.OpenSettings()
    if InCombatLockdown() then
        openAfterCombat = true
        print("BuffBot: the settings will open after combat.")
        return
    end
    openAfterCombat = false
    Settings.OpenToCategory(category:GetID())
end

function BuffBot.OpenSettingsAfterCombat()
    if openAfterCombat then BuffBot.OpenSettings() end
end

SLASH_BUFFBOTSETTINGS1 = "/bb";
SLASH_BUFFBOTSETTINGS2 = "/buffbot";
SlashCmdList.BUFFBOTSETTINGS = function(arg)
    if arg == "" then
        BuffBot.OpenSettings()
        return
    end

    if arg == "raid" then
        BuffBot.RaidCommand()
        return
    end

    if arg == "status" then
        BuffBot.StatusCommand()
        return
    end

    if arg == "buffs" then
        local buffs = BuffBot.classBuffList or {}
        if #buffs == 0 then
            print("BuffBot buffs: none")
        else
            print("BuffBot buffs: " .. table.concat(buffs, ", "))
        end
        return
    end

    local roleArgs = arg:match("^role%s*(.*)$")
    if roleArgs then
        BuffBot.RoleCommand(roleArgs)
        return
    end

    if arg == "debug talents" then
        BuffBot.TalentsReport()
        return
    end

    if arg == "debug messaging" then
        BuffBot.MessagingReport()
        return
    end

    if arg == "debug" then
        BuffBot.config.DEBUG_MODE = not BuffBot.config.DEBUG_MODE
        print("BuffBot Debug Mode -", BuffBot.config.DEBUG_MODE)
        return
    end

    PrintHelp()
end

function BuffBot.GetDefaultConfig()
    local defaultConfig = {}
    defaultConfig.HIDE_ICON = false
    defaultConfig.HIDE_TEXT = false
    defaultConfig.BORDERLESS_ICON = false
    defaultConfig.ICON_SIZE = 48
    defaultConfig.TEXT_SIZE = 12
    defaultConfig.EAT_REMINDER = false
    defaultConfig.ARCANE_CENSER = false
    defaultConfig.DEBUG_MODE = false

    defaultConfig.BLOODRAGE = false
    defaultConfig.PALADIN_BLESSING = "Blessing of Might"
    defaultConfig.PALADIN_AURA = "Devotion Aura"
    defaultConfig.MAGE_ARMOR = "Ice Armor"
    defaultConfig.MAGE_ARMOR_RAID = "Mage Armor"
    defaultConfig.CHEETAH_REMINDER = true
    defaultConfig.SHAMAN_IMBUE = "Rockbiter Weapon"
    defaultConfig.ROGUE_POISON_MAINHAND = "Instant Poison"
    defaultConfig.ROGUE_POISON_OFFHAND = "Instant Poison"
    defaultConfig.TRACK_TREASURE = true
    defaultConfig.GROUP_BUFFING = true
    defaultConfig.ROLES = {} -- full name -> role, set with /bb role
    -- Edited lists from the Class Buff Order and Paladin Blessings pages (Lists.lua)
    defaultConfig.CAST_ORDER = {}
    defaultConfig.BLESSING_ORDER = {}
    defaultConfig.ROLE_ORDER = {}

    return defaultConfig
end

-- Saved per character, in BuffBotCharConfig
function BuffBot.GetDefaultCharConfig()
    -- "" until the player picks a tracker, so the default follows what the
    -- character knows
    return { TRACKER = "" }
end


-- The settings page: a canvas page of BuffBot's own frames, like the list
-- pages, not the Settings API's vertical layout (Settings.CreateCheckbox and
-- the rest). Settings search reads the rows of every vertical page, so
-- BuffBot's rows tainted the search, and on Forever a Social row in the
-- results then called the protected IsUserOAuthed() with BuffBot blamed.
-- Search skips canvas pages.

local Page = BuffBot.SettingsPage
local LEFT, CONTROL_X, CONTROL_WIDTH = Page.LEFT, 300, 220
local ROW_HEIGHT, HEADER_HEIGHT, TEXT_HEIGHT = 32, 40, 20
local SetTooltip = Page.SetTooltip

local CAST_BINDING = "CLICK BUFFBOT_MacroButton:LeftButton"

-- The cast button's key. Taking the key goes through BuffBot's own frame,
-- not Blizzard's binding code, which ran tainted when it was on this page.
-- Binding is blocked in combat, so the button greys out then.

local MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    UNKNOWN = true }
-- Mouse buttons that can be bound, by their click name
local MOUSE_KEYS = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local function KeyText(key)
    return GetBindingText and GetBindingText(key) or key
end

-- Binds key to the cast button in place of its keys before, or just clears
-- them without a key. Saved to the binding set Key Bindings uses.
function BuffBot.SetCastKey(key)
    if InCombatLockdown() then return end
    for _, old in ipairs({ GetBindingKey(CAST_BINDING) }) do SetBinding(old) end
    if key then
        local previous = GetBindingAction(key)
        SetBinding(key, CAST_BINDING)
        if previous and previous ~= "" and previous ~= CAST_BINDING then
            local name = GetBindingName and GetBindingName(previous) or previous
            print("BuffBot: " .. KeyText(key) .. " rebound. " .. name .. " unbound!")
        end
    end
    SaveBindings(GetCurrentBindingSet())
end

-- A setting: tbl[key], with its default. SetValue runs onChange when the
-- value changes, or with force set even when it doesn't.
local function NewSetting(key, label, tbl, default, onChange)
    if tbl[key] == nil then tbl[key] = default end
    local setting = { name = label, default = default }
    function setting:GetValue() return tbl[key] end
    function setting:SetValue(value, force)
        if tbl[key] == value and not force then return end
        tbl[key] = value
        BuffBot.debug(label, " changed - ", value)
        onChange()
    end
    return setting
end

-- A row with the control's label on the left, its tooltip shown anywhere on it
local function Row(parent, control)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(ROW_HEIGHT)
    row:EnableMouse(true)
    local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("LEFT", LEFT + 20, 0)
    label:SetPoint("RIGHT", row, "LEFT", CONTROL_X - 8, 0)
    label:SetJustifyH("LEFT")
    label:SetText(control.label)
    if control.tooltip then SetTooltip(row, control.label, control.tooltip) end
    control.frame = row
    return row
end

-- What each kind of control looks like on the page. Each makes
-- control.frame, gives the control a Refresh when the page shows something
-- that can change, and returns the frame's height.
local BUILD = {
    text = function(parent, control)
        local row = CreateFrame("Frame", nil, parent)
        row:SetHeight(TEXT_HEIGHT)
        local line = Page.Text(row, "GameFontHighlightSmall", "", 0)
        control.frame, control.line = row, line
        function control:Refresh() line:SetText(self.text()) end
        return TEXT_HEIGHT
    end,
    header = function(parent, control)
        local row = CreateFrame("Frame", nil, parent)
        row:SetHeight(HEADER_HEIGHT)
        local title = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
        title:SetPoint("BOTTOMLEFT", LEFT, 8)
        title:SetText(control.label)
        control.frame = row
        return HEADER_HEIGHT
    end,
    checkbox = function(parent, control)
        local row = Row(parent, control)
        local box = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        box:SetPoint("LEFT", CONTROL_X, 0)
        box:SetScript("OnClick", function(self) control.setting:SetValue(self:GetChecked() and true or false) end)
        SetTooltip(box, control.label, control.tooltip)
        control.widget = box
        function control:Refresh() box:SetChecked(self.setting:GetValue()) end
        return ROW_HEIGHT
    end,
    dropdown = function(parent, control)
        local row = Row(parent, control)
        local dropdown = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
        dropdown:SetWidth(CONTROL_WIDTH)
        dropdown:SetPoint("LEFT", CONTROL_X, 0)
        -- The names come from the spellbook, so they're made when the
        -- page shows and when the menu opens. Picking the option that's
        -- already set still runs it: picking your aura swaps you back to it.
        dropdown:SetupMenu(function(_, root)
            for _, option in ipairs(control.options()) do
                root:CreateRadio(option.label,
                    function() return control.setting:GetValue() == option.value end,
                    function() control.setting:SetValue(option.value, true) end)
            end
        end)
        SetTooltip(dropdown, control.label, control.tooltip)
        control.widget = dropdown
        function control:Refresh() dropdown:GenerateMenu() end
        return ROW_HEIGHT
    end,
    -- control.min, max and step; the value shows to the right of the slider
    slider = function(parent, control)
        local row = Row(parent, control)
        local slider = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
        slider:SetWidth(CONTROL_WIDTH - 30)
        slider:SetPoint("LEFT", CONTROL_X, 0)
        local function Round(value) return math.floor(value + 0.5) end
        slider:Init(control.setting:GetValue(), control.min, control.max, (control.max - control.min) / control.step,
            { [MinimalSliderWithSteppersMixin.Label.Right] = Round })
        slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged,
            function(_, value) control.setting:SetValue(Round(value)) end, slider)
        control.widget = slider
        function control:Refresh() slider:SetValue(self.setting:GetValue()) end
        return ROW_HEIGHT
    end,
    keybind = function(parent, control)
        local row = Row(parent, control)
        -- Dark like the Key Bindings page's buttons: the same base template,
        -- without the binding code on top of it
        local button = CreateFrame("Button", nil, row, "UIMenuButtonStretchTemplate")
        button:SetSize(CONTROL_WIDTH, 22)
        button:SetPoint("LEFT", CONTROL_X, 0)
        button:SetNormalFontObject("GameFontHighlightSmall")
        button:SetHighlightFontObject("GameFontHighlightSmall")
        button:SetDisabledFontObject("GameFontDisableSmall")
        button:RegisterForClicks("AnyUp")
        -- The blue glow while it waits for a key
        local glow = button:CreateTexture(nil, "OVERLAY")
        glow:SetTexture("Interface\\Buttons\\UI-Silver-Button-Select")
        glow:SetBlendMode("ADD")
        glow:SetSize(CONTROL_WIDTH - 10, 20)
        glow:SetPoint("CENTER", 0, -3)
        glow:Hide()
        SetTooltip(button, control.label, control.tooltip)
        control.widget = button

        -- PLAYER_REGEN_DISABLED can come before the lockdown starts
        local function InCombat() return button.combat or InCombatLockdown() end

        local function Show()
            local key = GetBindingKey(CAST_BINDING)
            if button.listening then
                button:SetText("Press a key")
            elseif key then
                button:SetText(KeyText(key))
            else
                button:SetText("|cff808080" .. (NOT_BOUND or "Not Bound") .. "|r")
            end
            button:SetEnabled(not InCombat())
        end

        local function Listen(on)
            button.listening = on
            button:EnableKeyboard(on)
            glow:SetShown(on)
            Show()
        end
        control.Listen = Listen

        -- Shift, Ctrl and Alt on their own wait for the key they go with
        button:SetScript("OnKeyDown", function(_, key)
            if InCombat() or key == "ESCAPE" then
                Listen(false)
                return
            end
            if MODIFIER_KEYS[key] then return end
            local chord = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
                .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
            Listen(false)
            BuffBot.SetCastKey(chord)
            Show()
        end)
        button:SetScript("OnClick", function(_, mouse)
            if button.listening and MOUSE_KEYS[mouse] then
                button:GetScript("OnKeyDown")(button, MOUSE_KEYS[mouse])
            elseif mouse == "RightButton" then
                Listen(false)
                BuffBot.SetCastKey(nil)
                Show()
            else
                Listen(not button.listening)
            end
        end)
        button:SetScript("OnHide", function() Listen(false) end)

        -- Keys taken while listening don't reach the game. Set once, out of
        -- combat: it can't change in combat.
        button:SetPropagateKeyboardInput(false)
        button:EnableKeyboard(false)
        button:RegisterEvent("PLAYER_REGEN_DISABLED")
        button:RegisterEvent("PLAYER_REGEN_ENABLED")
        button:RegisterEvent("UPDATE_BINDINGS")
        button:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then
                button.combat = true
                Listen(false)
            elseif event == "PLAYER_REGEN_ENABLED" then
                button.combat = false
                Show()
            else
                Show()
            end
        end)
        control.Refresh = Show
        return ROW_HEIGHT
    end,
    button = function(parent, control)
        local row = Row(parent, control)
        local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        button:SetSize(CONTROL_WIDTH, 22)
        button:SetPoint("LEFT", CONTROL_X, 0)
        button:SetText(control.buttonText)
        button:SetScript("OnClick", function() control.onClick() end)
        SetTooltip(button, control.buttonText, control.tooltip)
        control.widget = button
        return ROW_HEIGHT
    end,
}

-- The page: the controls in order down its scrolling area
local function BuildPage(controls)
    local page = Page.Create("BuffBot", nil, true)

    local y = 0
    for _, control in ipairs(controls) do
        local height = BUILD[control.kind](page.content, control)
        control.frame:SetPoint("TOPLEFT", 0, -y)
        control.frame:SetPoint("RIGHT")
        y = y + height
    end
    page.content:SetHeight(y + 8)

    function page:Refresh()
        for _, control in ipairs(controls) do
            if control.Refresh then control:Refresh() end
        end
    end
    function page:Reset()
        for _, control in ipairs(controls) do
            if control.setting then control.setting:SetValue(control.setting.default) end
        end
    end
    return page
end

-- Each setting reads and writes BuffBotConfig directly, so this runs on
-- ADDON_LOADED once the defaults are in. What the page shows is kept, in
-- order, in BuffBot.settingsControls.
function BuffBot.RegisterSettings()
    local defaults = BuffBot.GetDefaultConfig()
    local controls = {}
    BuffBot.settingsControls = controls

    local function add(control)
        table.insert(controls, control)
        return control
    end

    -- tbl and default are for settings outside BuffBot.config
    local function addSetting(kind, key, label, tooltip, onChange, tbl, default)
        if default == nil then default = defaults[key] end
        return add({ kind = kind, label = label, tooltip = tooltip,
            setting = NewSetting(key, label, tbl or BuffBot.config, default, onChange or BuffBot.UpdateClassBuffList) })
    end

    local function addCheckbox(key, label, tooltip, onChange)
        addSetting("checkbox", key, label, tooltip, onChange)
    end

    local function addSlider(key, label, tooltip, min, max, step, onChange)
        local control = addSetting("slider", key, label, tooltip, onChange)
        control.min, control.max, control.step = min, max, step
    end

    -- values: the English names; nameOf gives the client's name for each,
    -- when the dropdown opens
    local function addDropdown(key, label, tooltip, values, nameOf, onChange)
        addSetting("dropdown", key, label, tooltip, onChange).options = function()
            local options = {}
            for _, value in ipairs(values) do
                table.insert(options, { value = value, label = nameOf(value) })
            end
            return options
        end
    end

    local function addHeader(label) add({ kind = "header", label = label }) end

    add({ kind = "text", text = function()
        return "/bb or /buffbot for settings. Alt+drag to move button. /bb help for more commands."
    end })

    add({ kind = "keybind", label = "Cast key",
        tooltip = "Click, then press a key to cast BuffBot's button with it. Escape cancels, right-click clears it. It replaces whatever the key did before. Also under Key Bindings > BuffBot. Can't be changed in combat." })

    addHeader("Appearance")

    addCheckbox("HIDE_ICON", "Hide Icon",
        "Hides the button icon for text-only buffing. The keybind (Key Bindings > BuffBot) and the text still work.",
        BuffBot.UpdateIconVisibility)
    addCheckbox("HIDE_TEXT", "Hide Text", "Hides the list of upcoming buffs under the button.",
        BuffBot.UpdateSuggestionList)
    addCheckbox("BORDERLESS_ICON", "Borderless Icon", "Zooms in slightly, removing the border.",
        BuffBot.UpdateIconBorder)
    addSlider("ICON_SIZE", "Icon Size", "The size of the button. Changed in combat, it takes effect after.",
        24, 96, 4, BuffBot.UpdateIconSize)
    addSlider("TEXT_SIZE", "Text Size", "The size of the list of upcoming buffs under the button.",
        8, 24, 1, BuffBot.UpdateSuggestionList)
    add({ kind = "button", label = "Button Position", buttonText = "Reset Button Position",
        tooltip = "Moves the button back to the middle of the screen. You can move it by holding Alt and dragging.",
        onClick = function()
            -- Moving the secure button is blocked in combat
            if InCombatLockdown() then
                print("BuffBot: can't move the button in combat.")
                return
            end
            BuffBot.debug("Macro button position reset ")
            BuffBot.SetMacroButtonDefaultPosition()
        end })

    addHeader("Tracking")

    -- Picking a tracker, or Default, switches to it now; Off turns nothing off
    addSetting("dropdown", "TRACKER", "Auto tracking",
        "Turned back on after you die or log in. Default will pick up when you learn a profession. Prio list: Find Minerals > Herbs > Track Beasts. Saved per character. Triggers a global cooldown.",
        function()
            local value = BuffBot.charConfig.TRACKER
            if value == "Off" then return end
            BuffBot.CastMissingTrackers(value ~= "" and value or BuffBot.GetDefaultTracker())
        end, BuffBot.charConfig, BuffBot.GetDefaultCharConfig().TRACKER).options = function()
            local default = BuffBot.GetDefaultTracker()
            local options = { { value = "", label = "Default (" .. (default and BuffBot.SpellName(default) or "Off") .. ")" } }
            for _, key in ipairs(BuffBot.Trackers) do
                if BuffBot.IsTrackerKnown(key) then table.insert(options, { value = key, label = BuffBot.SpellName(key) }) end
            end
            table.insert(options, { value = "Off", label = "Off" })
            return options
        end
    addCheckbox("TRACK_TREASURE", "Auto Find Treasure",
        "For Dwarves: Automatically cast Find Treasure. Triggers a 2nd global cooldown.",
        function() BuffBot.CastMissingTrackers() end)

    addHeader("Consumables")

    addCheckbox("EAT_REMINDER", "Remind me to eat while leveling",
        "Below the level cap, reminds you when you aren't Well Fed. Cooked food gives more XP from kills. The button can't eat for you, so pressing it does nothing while the reminder shows.")
    addCheckbox("ARCANE_CENSER", "Use Arcane Censer",
        "When Magical Awareness is missing or has under 5 minutes left, and the Arcane Censer is in your bags, the button uses it.")

    addHeader("Group")

    addCheckbox("GROUP_BUFFING", "Buff your group",
        "Buff your whole party or raid. Automatically detects targets for blessings and thorns.\n\nAutomatically uses group buffs if you have reagents (or Reagent Economy).")

    addHeader("Class Settings")

    addCheckbox("BLOODRAGE", "Always try Bloodrage out of combat",
        "Cast Bloodrage before Battle Shout out of combat. \n\nCan cause error spam while Bloodrage is on cooldown.")
    addCheckbox("CHEETAH_REMINDER", "Reminder to leave Cheetah",
        "Shows Aspect of the Hawk if you are in Aspect of the Cheetah/Pack")

    -- The Frost line shows as Frost Armor until Ice Armor is learned
    local function mageArmorName(value)
        if value == "Ice Armor" and not BuffBot.CheckSpellAvailable("Ice Armor") then value = "Frost Armor" end
        return BuffBot.SpellName(value)
    end
    addDropdown("MAGE_ARMOR", "Mage armor",
        "The armor the button puts on you outside a raid. Only this armor counts. Ice Armor is Frost Armor until learned, and Mage Armor is the Frost one until learned.",
        BuffBot.MageArmors, mageArmorName)
    addDropdown("MAGE_ARMOR_RAID", "Mage armor in a raid",
        "The armor the button puts on you in a raid. Only this armor counts. Ice Armor is Frost Armor until learned, and Mage Armor is the Frost one until learned.",
        BuffBot.MageArmors, mageArmorName)
    addDropdown("PALADIN_AURA", "Paladin aura",
        "The aura the button puts up, or Devotion until it's learned. Changing this swaps you to it once; after that, any of your own auras counts as up, so you can swap by hand.",
        BuffBot.PaladinAuras, BuffBot.SpellName, BuffBot.PickedAura)
    addDropdown("PALADIN_BLESSING", "Paladin blessing on yourself",
        "The blessing the button puts on you, or Might until it's learned. If another Paladin has already put it on you, you get the next one on the Paladin list. Changing this swaps you to it once; after that, any of your own blessings counts as up. Party members get one by class, or by role if they're set as tank or healer in the group, and the next one when another Paladin's is already there. In a raid with other BuffBot Paladins, blessings follow the raid's assignment.",
        BuffBot.SelfBlessings, BuffBot.SpellName, BuffBot.PickedBlessing)
    addDropdown("SHAMAN_IMBUE", "Shaman weapon imbue", "The imbue the button puts on your main hand.",
        { "Rockbiter Weapon", "Flametongue Weapon", "Frostbrand Weapon", "Windfury Weapon" }, BuffBot.SpellName)
    addDropdown("ROGUE_POISON_MAINHAND", "Rogue main hand poison",
        "The poison for your main hand. Another poison is used if you run out.", BuffBot.PoisonTypes, BuffBot.PoisonName)
    addDropdown("ROGUE_POISON_OFFHAND", "Rogue off hand poison",
        "The poison for your off hand. Another poison is used if you run out.", BuffBot.PoisonTypes, BuffBot.PoisonName)

    category = Page.Register(BuildPage(controls), "BuffBot")
    BuffBot.RegisterListPages(category)
end
