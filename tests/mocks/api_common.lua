-- WoW API surface shared by every client flavor: units, auras, group state,
-- frames and the Settings API. api_forever adds the C_Spell functions and
-- frame templates.
local Spells = require("mocks.spells")

-- Frame methods that the addon calls but that have no observable effect in
-- tests. Calls are recorded in frame.calls so specs can still assert on them.
local NOOP_METHODS = {
    "SetSize", "SetWidth", "SetHeight", "SetClampedToScreen", "SetMovable",
    "StartMoving", "StopMovingOrSizing", "SetAllPoints", "SetColorTexture",
    "RegisterForClicks", "RegisterForDrag", "SetFrameStrata",
    "SetPushedTexture", "SetDisabledTexture", "SetHighlightTexture", "SetJustifyH", "SetWordWrap",
    "SetHighlightAtlas", "SetMotionScriptsWhileDisabled", "EnableKeyboard", "SetPropagateKeyboardInput", "SetNormalFontObject", "SetHighlightFontObject", "SetDisabledFontObject", "SetBlendMode", "LockHighlight", "UnlockHighlight", "SetTexCoord", "SetScrollChild",
}

local Region = {}
Region.__index = Region

for _, method in ipairs(NOOP_METHODS) do
    Region[method] = function(self, ...)
        self.calls[method] = { ... }
    end
end

function Region:GetName() return self.name end

function Region:GetParent() return self.parent end

function Region:SetAttribute(key, value) self.attributes[key] = value end

function Region:GetAttribute(key) return self.attributes[key] end

function Region:SetScript(event, fn) self.scripts[event] = fn end

function Region:GetScript(event) return self.scripts[event] end

function Region:HookScript(event, fn)
    local before = self.scripts[event]
    self.scripts[event] = function(...)
        if before then before(...) end
        fn(...)
    end
end

function Region:RegisterEvent(event) self.events[event] = true end

-- Unit events store the units they were registered for; fire() filters on them
function Region:RegisterUnitEvent(event, ...) self.events[event] = { ... } end

function Region:UnregisterEvent(event) self.events[event] = nil end

function Region:IsEventRegistered(event) return self.events[event] ~= nil end

function Region:Show() self.shown = true end

function Region:Hide() self.shown = false end

function Region:IsShown() return self.shown end

function Region:IsVisible()
    if not self.shown then return false end
    if self.parent and self.parent.IsVisible then return self.parent:IsVisible() end
    return true
end

function Region:SetPoint(...) self.points = { { ... } } end

function Region:GetPoint() return unpack(self.points[1] or {}) end

function Region:ClearAllPoints() self.points = {} end

function Region:SetNormalTexture(texture)
    self.normalTexture = self.normalTexture or setmetatable({ kind = "Texture", calls = {} }, Region)
    self.normalTexture.file = texture
end

function Region:GetNormalTexture() return self.normalTexture end

function Region:GetTexture() return self.file end

function Region:SetTexture(file) self.file, self.atlas = file, nil end

function Region:SetAtlas(atlas) self.atlas, self.file = atlas, nil end

function Region:SetVertexColor(r, g, b) self.vertexColor = { r, g, b } end

function Region:SetDesaturated(desaturated) self.desaturated = desaturated and true or false end

function Region:IsDesaturated() return self.desaturated == true end

function Region:EnableMouse(enabled) self.mouseDisabled = not enabled end

function Region:IsMouseEnabled() return not self.mouseDisabled end

function Region:SetAlpha(alpha) self.alpha = alpha end

function Region:GetAlpha() return self.alpha or 1 end

function Region:GetVertexColor() return unpack(self.vertexColor or { 1, 1, 1 }) end

-- state.mouseOver is the region under the mouse; a region counts as under
-- it when it or one of its children is
function Region:IsMouseOver()
    local region = self.env and self.env.__state and self.env.__state.mouseOver
    while region do
        if region == self then return true end
        region = region.parent
    end
    return false
end

function Region:SetShown(shown) self.shown = shown and true or false end

function Region:SetEnabled(enabled) self.disabled = not enabled end

function Region:IsEnabled() return not self.disabled end

-- Font strings start in their template's font
function Region:GetFont() return unpack(self.font or { "Fonts\\FRIZQT__.TTF", 12, "" }) end

function Region:SetFont(file, size, flags) self.font = { file, size, flags } end

function Region:SetTextColor(r, g, b) self.textColor = { r, g, b } end

function Region:SetText(text) self.text_ = text end

function Region:GetText() return self.text_ end

function Region:SetChecked(checked) self.checked = checked and true or false end

function Region:GetChecked() return self.checked end

function Region:Click(button)
    if self.kind == "CheckButton" then
        self.checked = not self.checked
    end
    local onClick = self.scripts.OnClick
    if onClick then onClick(self, button or "LeftButton", false) end
end

local function newRegion(env, kind, name, parent)
    local region = setmetatable({
        env = env,
        kind = kind,
        name = name,
        parent = parent,
        attributes = {},
        scripts = {},
        events = {},
        points = {},
        calls = {},
        children = {},
        shown = true,
    }, Region)
    if parent then table.insert(parent.children, region) end
    return region
end

function Region:CreateFontString(name)
    local fs = newRegion(self.env, "FontString", name, self)
    if name then self.env[name] = fs end
    return fs
end

function Region:CreateTexture(name)
    local tex = newRegion(self.env, "Texture", name, self)
    if name then self.env[name] = tex end
    return tex
end

return function(state, env)
    state.newRegion = function(kind, name, parent) return newRegion(env, kind, name, parent) end
    env.__state = state
    state.templates.SecureActionButtonTemplate = function() end
    state.templates.UIPanelButtonTemplate = function() end
    state.templates.UIMenuButtonStretchTemplate = function() end
    state.templates.UICheckButtonTemplate = function() end
    state.templates.InsetFrameTemplate = function() end
    state.templates.UIPanelScrollFrameTemplate = function() end
    -- The menu dropdown: SetupMenu keeps the generator, GenerateMenu runs it
    -- into frame.menu, a list of { text, isSelected, setSelected }
    state.templates.WowStyle1DropdownTemplate = function(frame)
        function frame:SetupMenu(generator) self.generator = generator end
        function frame:GenerateMenu()
            local menu = {}
            local root = {}
            function root:CreateRadio(text, isSelected, setSelected)
                table.insert(menu, { text = text, isSelected = isSelected, setSelected = setSelected })
            end
            self.generator(self, root)
            self.menu = menu
        end
    end

    -- The game's slider: SetValue snaps to a step and tells the callback
    env.MinimalSliderWithSteppersMixin = {
        Label = { Left = 1, Right = 2, Top = 3, Min = 4, Max = 5 },
        Event = { OnValueChanged = "OnValueChanged" },
    }
    state.templates.MinimalSliderWithSteppersTemplate = function(frame)
        function frame:Init(value, min, max, steps, formatters)
            self.min, self.max, self.step, self.formatters = min, max, (max - min) / steps, formatters
            self:SetValue(value)
        end
        function frame:RegisterCallback(event, fn, owner)
            assert(event == "OnValueChanged")
            self.callback, self.owner = fn, owner
        end
        function frame:SetValue(value)
            value = math.max(self.min, math.min(self.max, value))
            value = self.min + math.floor((value - self.min) / self.step + 0.5) * self.step
            if value == self.value then return end
            self.value = value
            self.rightText = self.formatters[env.MinimalSliderWithSteppersMixin.Label.Right](value)
            if self.callback then self.callback(self.owner, value) end
        end
    end

    function env.CreateFrame(kind, name, parent, template)
        local frame = newRegion(env, kind, name, parent)
        if template then
            local apply = state.templates[template]
            if not apply then
                error("CreateFrame: unknown template " .. template, 2)
            end
            apply(frame, env)
        end
        if name then env[name] = frame end
        table.insert(state.frames, frame)
        return frame
    end

    env.UIParent = newRegion(env, "Frame", "UIParent")

    -- Units, group and combat
    -- "target" is whichever unit state.target names
    local function member(unit)
        return state.members[state:resolve(unit)]
    end

    function env.GetSpellBonusDamage()
        return state.spellPower
    end

    function env.UnitClass(unit)
        local m = unit and member(unit)
        local class = m and m.class or state.class
        return class:sub(1, 1) .. class:sub(2):lower(), class, 1
    end

    function env.GetUnitName(unit)
        if state:resolve(unit) == "player" then return state.playerName end
        local m = member(unit)
        return m and m.name
    end

    -- Inspect: in range unless member.inRange is false. Specs fire
    -- INSPECT_READY themselves; state.inspects lists the units asked for.
    function env.CanInspect(unit)
        local m = member(unit)
        return m ~= nil and m.inRange ~= false and not m.offline
    end

    function env.NotifyInspect(unit)
        state.inspecting = unit
        state.inspected = member(unit)
        table.insert(state.inspects, unit)
    end

    function env.ClearInspectPlayer()
        state.inspecting, state.inspected = nil, nil
    end

    -- First name and surname as two values, in the realm's place, as in the
    -- probe; only GetUnitName(unit, true) gives the full name
    function env.UnitName(unit)
        local name = env.GetUnitName(unit)
        if not name then return nil end
        local first, last = name:match("^(%S+) (.+)$")
        if first then return first, last end
        return name
    end

    -- A member's guid field, or one made from their name
    function env.UnitGUID(unit)
        if state:resolve(unit) == "player" then return "Player-" .. state.playerName end
        local m = member(unit)
        return m and (m.guid or ("Player-" .. m.name))
    end

    -- Every unit in the fake game is a player
    function env.UnitIsPlayer(unit)
        return env.UnitExists(unit)
    end

    function env.UnitExists(unit)
        return state:resolve(unit) == "player" or member(unit) ~= nil
    end

    function env.UnitIsConnected(unit)
        local m = member(unit)
        if m then return not m.offline end
        return state:resolve(unit) == "player"
    end

    function env.UnitIsVisible(unit)
        local m = member(unit)
        if m then return m.visible ~= false end
        return state:resolve(unit) == "player"
    end

    function env.UnitIsUnit(a, b)
        return state:resolve(a) == state:resolve(b)
    end

    local function memberCount()
        local count = 0
        for _ in pairs(state.members) do count = count + 1 end
        return count
    end

    function env.GetNumGroupMembers()
        if not (state.group or state.raid) then return 0 end
        return 1 + memberCount()
    end

    function env.GetNumSubgroupMembers()
        if state.raid or not state.group then return 0 end
        return memberCount()
    end

    -- name, rank, subgroup, level, class, fileName, zone, online, isDead,
    -- role, isML, combatRole
    function env.GetRaidRosterInfo(index)
        if not state.raid then return nil end
        if index == 1 then
            return state.playerName, 0, state.playerSubgroup, 60, state.class, state.class, "Zone", true, false,
                nil, false, state.combatRole or "NONE"
        end
        local m = member("raid" .. index)
        if m then
            return m.name, 0, m.subgroup, 60, m.class, m.class, "Zone", not m.offline, m.dead == true,
                nil, false, m.combatRole or "NONE"
        end
    end

    -- The group's roles, like the raid roster's: member.combatRole, or
    -- state.combatRole for the player. Forever has this API.
    function env.UnitGroupRolesAssigned(unit)
        if not (state.group or state.raid) then return "NONE" end
        if state:resolve(unit) == "player" then return state.combatRole or "NONE" end
        local m = member(unit)
        return m and m.combatRole or "NONE"
    end

    -- The raid's main-tank marks: member.mainTank, or state.mainTank for the player
    function env.GetPartyAssignment(assignment, unit)
        if assignment ~= "MAINTANK" then return false end
        if state:resolve(unit) == "player" then return state.mainTank == true end
        local m = member(unit)
        return m and m.mainTank == true or false
    end

    function env.UnitLevel() return state.level or 60 end
    function env.GetMaxPlayerLevel() return 60 end

    function env.InCombatLockdown() return state.combat end

    function env.UnitIsDeadOrGhost(unit)
        local m = member(unit)
        if m then return m.dead == true end
        return state:resolve(unit) == "player" and (state.dead or state.ghost)
    end

    function env.UnitOnTaxi(unit) return unit == "player" and state.taxi end

    function env.IsInInstance()
        return state.instanceType ~= "none", state.instanceType
    end

    function env.UnitCastingInfo(unit)
        if unit == "player" and state.casting then return "Hearthstone" end
    end

    function env.UnitChannelInfo() return nil end

    function env.IsInGroup() return state.group or state.raid end

    function env.IsInRaid() return state.raid end

    function env.UnitInRaid(unit)
        if unit == "player" and state.raid then return 1 end
        return nil
    end

    -- The left mouse button itself; a keybind's click doesn't press it
    function env.IsMouseButtonDown(button) return button == "LeftButton" and state.mouseDown == true end

    function env.IsAltKeyDown() return state.altDown == true end

    function env.IsShiftKeyDown() return state.shiftDown == true end

    function env.IsControlKeyDown() return state.ctrlDown == true end

    -- Popups accept straight away, unless state.declinePopups is set
    env.StaticPopupDialogs = {}
    function env.StaticPopup_Show(name, _, _, data)
        state.popups = state.popups or {}
        table.insert(state.popups, name)
        local dialog = env.StaticPopupDialogs[name]
        if dialog and not state.declinePopups then dialog.OnAccept(nil, data) end
    end

    function env.GetTime() return state.time end

    env.LE_PARTY_CATEGORY_HOME = 1

    -- Auras, for the player and the group members
    env.C_UnitAuras = {
        GetAuraDataBySpellName = function(unit, name, filter)
            -- Nothing can be read during a boss fight, even out of combat
            if state.encounter then return nil end
            local auras = state:aurasOf(unit)
            if not auras then return nil end
            local english = state:englishName(name)
            local aura = english and auras[english]
            if not aura then return nil end
            -- The PLAYER filter only returns auras the player cast
            if filter and filter:find("PLAYER") and not aura.isFromPlayerOrPlayerPet then return nil end
            local copy = {}
            for k, v in pairs(aura) do copy[k] = v end
            copy.name = state:localName(english)
            return copy
        end,
    }

    -- Atlases: state.missingAtlases names the ones the client lacks
    env.C_Texture = {
        GetAtlasInfo = function(atlas)
            if state.missingAtlases and state.missingAtlases[atlas] then return nil end
            return { file = atlas }
        end,
    }

    -- Spellbook lookups that exist on every client
    function env.IsPlayerSpell(id)
        local name = Spells.nameOf(id)
        return name ~= nil and state:knows(name)
    end

    -- Settings API, canvas pages. Categories are kept by name in
    -- state.categories, their pages by name in state.canvasPages.
    env.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name)
            local category = { name = name, ID = name, frame = frame }
            function category:GetID() return self.ID end
            state.categories[name] = category
            return category
        end,
        RegisterAddOnCategory = function(category) category.registered = true end,
        RegisterCanvasLayoutSubcategory = function(parent, frame, name)
            state.canvasPages = state.canvasPages or {}
            state.canvasPages[name] = { parent = parent, frame = frame }
            return { name = name, ID = name }
        end,
        OpenToCategory = function(id) state.openedCategory = id end,
    }

    -- Key bindings: state.keyBindings is key -> action. SaveBindings keeps
    -- the set it saved to in state.savedBindingSet.
    function env.GetBindingKey(action)
        local keys = {}
        for key, bound in pairs(state.keyBindings) do
            if bound == action then table.insert(keys, key) end
        end
        table.sort(keys)
        return unpack(keys)
    end
    function env.GetBindingAction(key) return state.keyBindings[key] or "" end
    function env.SetBinding(key, action)
        if state.combat then error("SetBinding() is blocked in combat") end
        state.keyBindings[key] = action
    end
    function env.SaveBindings(set) state.savedBindingSet = set end
    function env.GetCurrentBindingSet() return 2 end
    function env.GetBindingText(key) return key end
    function env.GetBindingName(action) return "Name of " .. action end

    -- Misc
    env.SlashCmdList = {}

    function env.print(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
        table.insert(state.printed, table.concat(parts, " "))
    end
end
