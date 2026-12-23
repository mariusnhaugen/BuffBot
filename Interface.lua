local _, BuffBot = ...
local macroButton;

local LEFTBUTTON = 'LeftButton';
-- How much Borderless Icon crops off each edge: the border drawn into the game's icons
local ICON_CROP = 0.08
local REMINDER_ICON = "Interface\\Icons\\Spell_Misc_Food"

-- Define blizzard Keybind
_G["BINDING_NAME_" .. "CLICK BUFFBOT_MacroButton:LeftButton"] = "BuffBot Cast"

--################### Public Functions ##########################
-- Hide Icon wins over the dimming from the tint
local function UpdateIconAlpha(icon)
    if BuffBot.config.HIDE_ICON then
        icon:SetAlpha(0)
    else
        icon:SetAlpha(macroButton.noPower and 0.6 or 1)
    end
end

-- Blue and dimmed when out of mana or rage, like the action bars. Not for a
-- firstSpell macro, which makes its own rage.
function BuffBot.UpdateTint()
    local icon = macroButton:GetNormalTexture()
    if not icon then return end
    local noPower = false
    if macroButton.spell then
        noPower = select(2, C_Spell.IsSpellUsable(BuffBot.SpellName(macroButton.spell)))
    end
    macroButton.noPower = noPower and not macroButton.hasFirstSpell
    if macroButton.noPower then
        icon:SetVertexColor(0.5, 0.5, 1.0)
    else
        icon:SetVertexColor(1.0, 1.0, 1.0)
    end
    UpdateIconAlpha(icon)
end

-- Hide Icon leaves the suggestion list, which is attached to the button, and
-- the keybind. The mouse can't be toggled on a secure button in combat, so
-- that part waits for the next update out of combat.
function BuffBot.UpdateIconVisibility()
    local hidden = BuffBot.config.HIDE_ICON
    local icon = macroButton:GetNormalTexture()
    if icon then
        UpdateIconAlpha(icon)
    end
    if not InCombatLockdown() then
        macroButton:EnableMouse(not hidden)
    end
end

function BuffBot.UpdateIconBorder()
    local icon = macroButton:GetNormalTexture()
    if not icon then return end
    local crop = BuffBot.config.BORDERLESS_ICON and ICON_CROP or 0
    icon:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
end

-- A secure button can't be resized in combat, so a change made there waits for
-- the next time the button shows, which is only out of combat.
function BuffBot.UpdateIconSize()
    if InCombatLockdown() then return end
    macroButton:SetSize(BuffBot.config.ICON_SIZE, BuffBot.config.ICON_SIZE)
end

local function ShowMacro(texture, macro)
    if texture then
        macroButton:SetNormalTexture(texture)
    end
    BuffBot.UpdateTint()
    BuffBot.UpdateIconVisibility()
    BuffBot.UpdateIconBorder()
    BuffBot.UpdateIconSize()
    macroButton:SetAttribute("macrotext1", macro) -- text for macro on left click
    macroButton:Show()
end

-- firstSpell, if given, is tried first on each press out of combat
function BuffBot.UpdateMacro(spellName, unit, firstSpell)
    if InCombatLockdown() then return end
    macroButton.spell = spellName
    macroButton.hasFirstSpell = firstSpell ~= nil
    -- On the player's target only when it's friendly and alive, so a press
    -- without one casts nothing, not even on the player
    local conditions = unit == "target" and "target,help,nodead" or unit
    local macro = "/cast [target=" .. conditions .. "]" .. BuffBot.SpellName(spellName)
    if firstSpell then
        macro = "/cast [nocombat] " .. BuffBot.SpellName(firstSpell) .. "\n" .. macro
    end
    ShowMacro(C_Spell.GetSpellTexture(BuffBot.SpellName(spellName)), macro)
end

-- Uses an item, on the weapon in invSlot (16 main hand, 17 off hand) if
-- given. By item ID, so the macro works in any client language.
function BuffBot.UpdateItemMacro(itemID, invSlot)
    if InCombatLockdown() then return end
    macroButton.spell = nil
    macroButton.hasFirstSpell = false
    local macro = "/use item:" .. itemID
    if invSlot then macro = macro .. "\n/use " .. invSlot end
    ShowMacro(C_Item.GetItemIconByID(itemID), macro)
end

-- A reminder with nothing to cast. The text hangs off the button, so the button
-- has to show, with no macro: a press does nothing.
function BuffBot.UpdateReminder(spellName)
    if InCombatLockdown() then return end
    macroButton.spell = nil
    macroButton.hasFirstSpell = false
    ShowMacro(C_Spell.GetSpellTexture(BuffBot.SpellID(spellName)) or REMINDER_ICON, nil)
end

function BuffBot.SetMacroButtonDefaultPosition()
    macroButton:ClearAllPoints();
    macroButton:SetPoint("CENTER", UIParent, "CENTER", 100, 0);
end

function BuffBot.RestoreMacroButtonPosition()
    local saved = BuffBot.config.buttonPosition
    -- Older versions saved the GetPoint() list, including the anchor frame
    local point = saved.point or saved[1]
    if not point then
        BuffBot.config.buttonPosition = nil
        return
    end
    local relativePoint = saved.relativePoint or saved[3] or point
    local x = saved.x or saved[4] or 0
    local y = saved.y or saved[5] or 0
    BuffBot.config.buttonPosition = { point = point, relativePoint = relativePoint, x = x, y = y }

    macroButton:ClearAllPoints()
    macroButton:SetPoint(point, UIParent, relativePoint, x, y)
end

--#################### UI Functions ##########################
local function stopMovingMacroButton()
    macroButton:SetScript('OnMouseUp', nil);
    macroButton:SetMovable(false);
    macroButton:StopMovingOrSizing();
    if (macroButton.draggableOverlay ~= nil) then
        macroButton.draggableOverlay:Hide()
    end
    -- Save plain values only; the anchor frame can't be stored in saved variables
    local point, _, relativePoint, x, y = macroButton:GetPoint()
    BuffBot.config.buttonPosition = { point = point, relativePoint = relativePoint, x = x, y = y }
end

local function moveMacroButton()
    macroButton:SetScript('OnMouseUp', stopMovingMacroButton);
    macroButton:SetMovable(true);
    macroButton:StartMoving();
end

macroButton = CreateFrame("Button", "BUFFBOT_MacroButton", UIParent, "SecureActionButtonTemplate")
-- The secure handler only acts on the down or the up click, depending on ActionButtonUseKeyDown
macroButton:RegisterForClicks("AnyUp", "AnyDown")
macroButton:SetAttribute("type1", "macro") -- left click triggers macro
macroButton:SetClampedToScreen(true);
BuffBot.SetMacroButtonDefaultPosition()

-- The keybind runs this script too, as a left click, so a drag also needs the
-- real mouse button held down over the button.
local function IsMousePress()
    return IsMouseButtonDown(LEFTBUTTON) and macroButton:IsMouseOver()
end

macroButton:SetScript('OnMouseDown', function(_, button)
    if (button == LEFTBUTTON and IsAltKeyDown() and IsMousePress()) then
        if (macroButton.draggableOverlay == nil) then
            macroButton.draggableOverlay = macroButton:CreateTexture(nil, "OVERLAY")
            macroButton.draggableOverlay:SetAllPoints()
            macroButton.draggableOverlay:SetColorTexture(0, 0.7, 0.7, 0.5)
        else
            macroButton.draggableOverlay:Show()
        end
        moveMacroButton()
    end
end)


-- English class names for a Greater Blessing's line. Other clients show the
-- game's class name.
local CLASS_PLURALS = {
    WARRIOR = "Warriors", ROGUE = "Rogues", HUNTER = "Hunters", MAGE = "Mages", WARLOCK = "Warlocks",
    PRIEST = "Priests", DRUID = "Druids", SHAMAN = "Shamans", PALADIN = "Paladins",
}

local function ClassLabel(class)
    if GetLocale():sub(1, 2) == "en" then return CLASS_PLURALS[class] end
    return LOCALIZED_CLASS_NAMES_MALE[class] or class
end

-- One line of the suggestion list, at the Text Size setting in the game's own
-- font. The lines hang under the button whatever its size.
local function PlaceLine(line, index)
    local size = BuffBot.config.TEXT_SIZE
    local font, _, flags = line:GetFont()
    line:SetFont(font, size, flags)
    line:SetPoint("TOPLEFT", macroButton, "BOTTOMLEFT", 0, -2 - (index - 1) * (size + 3))
end

BuffBot.suggestionList = {}
-- missing: the list the button just used; built here when called on its own
function BuffBot.UpdateSuggestionList(missing)
    for i = 1, #BuffBot.suggestionList, 1 do
        BuffBot.suggestionList[i]:SetText("")
        BuffBot.suggestionList[i]:Hide()
    end

    if BuffBot.config.HIDE_TEXT then return end
    -- Same list and skip rules as the button, so they always agree
    missing = missing or BuffBot.MissingBuffs()
    for i = 1, math.min(#missing, 5) do
        if not BuffBot.suggestionList[i] then
            BuffBot.suggestionList[i] = macroButton:CreateFontString(nil, "OVERLAY", "GameTooltipText")
        end
        PlaceLine(BuffBot.suggestionList[i], i)
        local text = BuffBot.DisplayName(missing[i].buff)
        if missing[i].reminder then text = "Eat food (" .. text .. ")" end
        if missing[i].item then text = C_Item.GetItemNameByID(missing[i].item) or text end
        -- "→" isn't in the game font
        if missing[i].class then
            text = text .. " > " .. ClassLabel(missing[i].class)
        elseif missing[i].unit == "target" then
            text = text .. " > " .. TARGET
        elseif missing[i].unit ~= "player" then
            -- UnitName splits Forever's "First Last" names in two
            text = text .. " > " .. (GetUnitName(missing[i].unit, true) or missing[i].unit)
        end
        BuffBot.suggestionList[i]:SetText(text)
        BuffBot.suggestionList[i]:Show()
    end
end

--- Namespacing  ---
BuffBot.macroButton = macroButton;
