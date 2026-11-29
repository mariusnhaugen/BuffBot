local _, BuffBot = ...

-- The shell every BuffBot settings page is built in: a canvas page for the
-- Settings window, with a title (and an intro line) that stay put and an
-- area below them for the page's own frames. Canvas pages only: Settings
-- search reads the rows of vertical-layout pages, and BuffBot's rows tainted
-- it (see the note in Config.lua).
local Page = {}
BuffBot.SettingsPage = Page

-- The left margin of everything on a page
Page.LEFT = 16

-- Where the area starts: below the title, or below the title and intro
local TOP, TOP_WITH_INTRO = 44, 76

-- A tooltip on frame: title alone wraps, a title with text shows text
-- under it. Hooked, so the frame's own enter and leave scripts still run.
function Page.SetTooltip(frame, title, text)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if text then
            GameTooltip:SetText(title, 1, 1, 1)
            GameTooltip:AddLine(text, nil, nil, nil, true)
        else
            GameTooltip:SetText(title, 1, 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A line of text across parent, from y down
function Page.Text(parent, font, text, y)
    local line = parent:CreateFontString(nil, "ARTWORK", font)
    line:SetPoint("TOPLEFT", Page.LEFT, y)
    line:SetPoint("RIGHT", parent, "RIGHT", -Page.LEFT, 0)
    line:SetJustifyH("LEFT")
    line:SetText(text)
    return line
end

-- A page titled title, with intro under it when given. Its area is
-- page.content, in page.scroll when scrolls is set; the page sizes it.
-- The page calls its Refresh when it shows and when the Settings window asks,
-- and its Reset for the window's Defaults button, which asks first. Both are
-- for the page to set; Reset is followed by a Refresh.
function Page.Create(title, intro, scrolls)
    local page = CreateFrame("Frame")
    Page.Text(page, "GameFontHighlightHuge", title, -12)
    if intro then Page.Text(page, "GameFontHighlightSmall", intro, -42) end
    local top = intro and TOP_WITH_INTRO or TOP

    local content
    if scrolls then
        -- The template's scroll bar hangs off the right edge, so leave room
        local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 0, -top)
        scroll:SetPoint("BOTTOMRIGHT", -28, 8)
        content = CreateFrame("Frame", nil, scroll)
        scroll:SetScrollChild(content)
        scroll:SetScript("OnSizeChanged", function(_, width) content:SetWidth(width) end)
        page.scroll = scroll
    else
        content = CreateFrame("Frame", nil, page)
        content:SetPoint("TOPLEFT", 0, -top)
        content:SetPoint("RIGHT")
    end
    page.content = content

    function page:Refresh() end
    function page:Reset() end

    -- What the Settings window calls on a canvas page
    function page:OnRefresh() self:Refresh() end
    function page:OnDefault()
        self:Reset()
        self:Refresh()
    end
    function page:OnCommit() end
    page:SetScript("OnShow", function(self) self:Refresh() end)
    return page
end

-- Adds page to the Settings window as a category named name, or under
-- parent when given. Returns the category.
function Page.Register(page, name, parent)
    local category
    if parent then
        category = Settings.RegisterCanvasLayoutSubcategory(parent, page, name)
    else
        category = Settings.RegisterCanvasLayoutCategory(page, name)
        Settings.RegisterAddOnCategory(category)
    end
    return category
end
