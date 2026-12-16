local _, hud = ...

-- Shows RestedXP's current step bars in the sidebar and hides the rest of its guide window.
-- RestedXP offers no interface for this, so it relies on the frames of its classic window.
-- Without RestedXP this file registers nothing.
local window = RXPFrame
local steps = window and window.CurrentStepFrame
if not (steps and window.GuideName and window.BottomFrame and window.Footer) then return end

local smallestSize, largestSize = 70, 200
local topPad = 8 -- Room for the step number tab above the first bar.
-- The real methods. Once the bars are in the sidebar, only we anchor them.
local setPoint, clearPoints = steps.SetPoint, steps.ClearAllPoints

local function stockSize()
    return math.max(smallestSize, math.min(largestSize, math.floor(window:GetScale() * 100 + 0.5)))
end

-- The size of the bars in percent. Until one is picked they match RestedXP's window scale.
local function barSize()
    local size = hud.state and hud.state.guideSize
    if type(size) ~= "number" then return stockSize() end
    return math.max(smallestSize, math.min(largestSize, size))
end

-- Anchors the bars inside the section, scrolled by card.offset.
local function place(card)
    if card.placing then return end
    card.placing = true
    local scale = barSize() / 100
    steps:SetScale(scale)
    local height = steps:GetHeight()
    local empty = not steps:IsShown() or height <= 1
    local range = empty and 0 or math.max(0, height * scale + topPad - card.view:GetHeight())
    card.offset = math.max(0, math.min(range, card.offset))
    local y = (card.offset - topPad) / scale
    clearPoints(steps)
    setPoint(steps, "TOPLEFT", card.view, "TOPLEFT", 0, y)
    setPoint(steps, "TOPRIGHT", card.view, "TOPRIGHT", 0, y)
    local open = window:IsShown()
    card.view:SetShown(open)
    card.empty:SetShown(not open or empty)
    card.empty:SetText(open and "No current steps" or "RestedXP's window is hidden")
    card.placing = false
end

-- Draws a box in the chosen color scheme, with the scheme's art if it has any.
local function paintBox(box)
    local theme = hud.config.theme
    local art, edge = theme.panelArt, theme.edgeArt
    box:SetBackdrop({
        bgFile = art or "Interface\\Buttons\\WHITE8X8", tile = art ~= nil, tileSize = 256,
        edgeFile = edge or "Interface\\Buttons\\WHITE8X8", edgeSize = edge and 12 or 1,
        insets = edge and { left = 3, right = 3, top = 3, bottom = 3 } or { left = 1, right = 1, top = 1, bottom = 1 },
    })
    if art then
        box:SetBackdropColor(0.7, 0.7, 0.7, 1)
    else
        box:SetBackdropColor(unpack(theme.header))
    end
    box:SetBackdropBorderColor(unpack(theme.border))
end

-- RestedXP's checkbox art is colored, so it is grayed first and then tinted.
local function tint(texture, color)
    if not texture then return end
    texture:SetDesaturated(true)
    texture:SetVertexColor(color[1], color[2], color[3])
end

-- Puts our colors on one of RestedXP's bars. Colored words inside its text keep their own colors.
local function paintBar(bar)
    local theme = hud.config.theme
    -- RestedXP redraws a bar's background only when its own theme changes, so ours is redone only then.
    if bar.muffinPainted ~= bar.theme then
        bar.muffinPainted = bar.theme
        paintBox(bar)
        if bar.number then paintBox(bar.number) end
    end
    if bar.number and bar.number.text then bar.number.text:SetTextColor(unpack(theme.accent)) end
    for _, element in pairs(bar.elements or {}) do
        if element.text then element.text:SetTextColor(unpack(theme.text)) end
        local box = element.button
        if box then
            tint(box:GetNormalTexture(), theme.muted)
            tint(box:GetCheckedTexture(), theme.accent)
            tint(box:GetDisabledCheckedTexture(), theme.accent)
        end
    end
end

-- RestedXP's tip pop-ups are bars that float on the screen, so they stay out of the clipped section.
local function sortBars(card)
    for _, bar in pairs(steps.framePool or {}) do
        paintBar(bar)
        local _, anchor = bar:GetPoint(1)
        if anchor == UIParent then
            if bar:GetParent() ~= window then bar:SetParent(window) end
        else
            if bar:GetParent() ~= steps then bar:SetParent(steps) end
            -- RestedXP puts its bars on the background layer, which is behind the sidebar.
            bar:SetFrameStrata(card.view:GetFrameStrata())
            bar:SetFrameLevel(steps:GetFrameLevel() + 1)
        end
    end
end

-- Text wraps to the width it was drawn at, so RestedXP redraws after the width or size changes.
local function requestRedraw(card)
    local key = math.floor(card.view:GetWidth() + 0.5) .. "/" .. barSize()
    if key == card.drawn or card.redraw then return end
    card.redraw = true
    C_Timer.After(0.1, function()
        card.redraw = false
        card.drawn = math.floor(card.view:GetWidth() + 0.5) .. "/" .. barSize()
        if steps.UpdateText then steps.UpdateText() end
    end)
end

local function createMenuButton(card)
    local button = CreateFrame("Button", nil, card.header)
    button:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
    button:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.18)
    button:SetScript("OnClick", function()
        if window.DropDownMenu then window.DropDownMenu() end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("RestedXP guide menu")
    end)
    local function hideTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    button:SetScript("OnLeave", hideTooltip)
    button:SetScript("OnHide", hideTooltip)
    card.menuButton = button
end

local function create(card)
    createMenuButton(card)
    card.offset = 0
    local view = CreateFrame("Frame", nil, card.body)
    view:SetPoint("TOPLEFT", 4, -2)
    view:SetPoint("BOTTOMRIGHT", -4, 3)
    view:SetClipsChildren(true)
    view:EnableMouseWheel(true)
    view:SetScript("OnMouseWheel", function(_, delta)
        card.offset = card.offset - delta * 40
        place(card)
    end)
    view.muffinReveal = function(distance)
        card.offset = card.offset + distance
        place(card)
    end
    card.view = view
    card.empty = hud:Label(card.body, "", true)
    card.empty:SetPoint("TOPLEFT", 9, -8)
    card.empty:SetPoint("TOPRIGHT", -9, -8)

    -- The rest of RestedXP's window is kept hidden. Its guide menu moves to the section header.
    local hidden = CreateFrame("Frame", nil, UIParent)
    hidden:Hide()
    for _, part in ipairs({ window.GuideName, window.BottomFrame, window.Footer, window.Footer.cog }) do
        part:SetParent(hidden)
    end
    window:EnableMouse(false)

    steps:SetParent(view)
    -- These drag RestedXP's window around and save where it was left.
    steps:SetScript("OnMouseDown", nil)
    steps:SetScript("OnMouseUp", nil)

    -- RestedXP anchors the bars to its window again from time to time, one point after another.
    -- Those calls are ignored: moving the bars back between two of them would leave the frame
    -- anchored to both the sidebar and the window, which the game refuses with an error.
    steps.ClearAllPoints = function() end
    steps.SetPoint = function() place(card) end
    hooksecurefunc(steps, "SetHeight", function() place(card) end)
    hooksecurefunc(window, "SetScale", function() hud:RequestWidgetLayout("guide") end)
    hooksecurefunc(steps, "UpdateText", function()
        sortBars(card)
        place(card)
    end)
    window:HookScript("OnShow", function() place(card) end)
    window:HookScript("OnHide", function() place(card) end)
end

local function layout(card, visible)
    local size = math.min(18, card.headerHeight - 4)
    card.menuButton:SetSize(size, size)
    hud:PlaceHeaderItem(card.menuButton, card.header)
    if not visible then return end
    sortBars(card)
    place(card)
    requestRedraw(card)
end

hud:Register("guide", {
    title = "RestedXP",
    minBodyHeight = function() return 60 end,
    create = create,
    layout = layout,
    settings = function(page, state)
        hud:AddSettingSlider(page, "guideSize", "Bar size (%)", stockSize(), smallestSize, largestSize, barSize,
            function(size)
                state.guideSize = size
                hud:Layout()
            end)
    end,
})
