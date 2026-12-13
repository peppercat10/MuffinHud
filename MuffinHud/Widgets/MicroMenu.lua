local _, hud = ...
local gripSize = 18
-- Left, right, top, and bottom of the visible artwork within each full texture.
local entries = {
    { "CharacterMicroButton", "Character", 0,    1,    0.15, 1    },
    { "ProfessionMicroButton", "Professions", 0.14, 0.87, 0.24, 0.75 },
    { "SpellbookMicroButton", "Spellbook", 0.17, 0.80, 0.18, 0.81 },
    { "TalentMicroButton", "Talents", 0.19, 0.80, 0.21, 0.77 },
    { "LegacyMicroButton", "Legacy", 0.21, 0.79, 0.17, 0.82 },
    { "QuestLogMicroButton", "Quest Log", 0.33, 0.66, 0.14, 0.84 },
    { "GuildMicroButton", "Guild", 0.20, 0.79, 0.18, 0.83 },
    { "LFDMicroButton", "Group Finder", 0.18, 0.80, 0.24, 0.75 },
    { "CollectionsMicroButton", "Collections", 0.16, 0.84, 0.20, 0.77 },
    { "MainMenuMicroButton", "Game Menu", 0.22, 0.76, 0.13, 0.85 },
    { "HelpMicroButton", "Help", 0.22, 0.76, 0.13, 0.85 },
}

local function setIcon(button)
    local icon, source = button.icon, button.source
    if source == CharacterMicroButton then
        SetPortraitTexture(icon, "player")
        icon:SetTexCoord(0, 1, 0, 1)
        return
    end

    local normal = source:GetNormalTexture()
    local atlas = normal and normal:GetAtlas()
    local info = atlas and C_Texture.GetAtlasInfo(atlas)
    if info then
        icon:SetTexture(info.file)
        icon:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord)
    elseif normal and normal:GetTexture() then
        icon:SetTexture(normal:GetTexture())
        icon:SetTexCoord(normal:GetTexCoord())
    else
        icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        icon:SetTexCoord(0, 1, 0, 1)
    end
end

local function makeButton(parent, source, entry)
    local button = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    button.source, button.menuLabel = source, entry[2]
    button.iconCenterX = (entry[3] + entry[4]) / 2
    button.iconCenterY = (entry[5] + entry[6]) / 2
    button.iconHeight = entry[6] - entry[5]
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetAttribute("type", "click")
    button:SetAttribute("clickbutton", source)
    button:SetAttribute("useOnKeyDown", false)
    if source == MainMenuMicroButton then
        -- The stock shortcut can consume a click without opening the menu when hidden.
        button:SetScript("PreClick", function(self)
            self.gameMenuWasShown = GameMenuFrame:IsShown()
        end)
        button:SetScript("PostClick", function(self)
            if InCombatLockdown() or GameMenuFrame:IsShown() ~= self.gameMenuWasShown then return end
            if self.gameMenuWasShown then
                HideUIPanel(GameMenuFrame)
            else
                ShowUIPanel(GameMenuFrame)
            end
        end)
    end
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local tooltip = self.source.tooltipText
        GameTooltip:SetText(type(tooltip) == "string" and tooltip or self.menuLabel)
    end)
    local function hideTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    button:SetScript("OnLeave", hideTooltip)
    button:SetScript("OnHide", hideTooltip)
    return button
end

local function makeResizeButton(parent)
    local button = CreateFrame("Button", nil, parent)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    button.icon:SetVertexColor(unpack(hud.config.theme.accent))
    button.icon:SetPoint("CENTER")
    button.icon:SetSize(16, 16)
    button:SetSize(gripSize, gripSize)
    -- Dragging needs a mouse, so controller focus passes it by.
    button.muffinNoFocus = true
    button:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
    -- The game's own drag starts late, so resizing begins as soon as the button goes down.
    button:SetScript("OnMouseDown", function(self, mouseButton)
        if mouseButton ~= "LeftButton" then return end
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        hud:StartSidebarWidthResize(GetCursorPosition())
    end)
    button:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == "LeftButton" then hud:StopSidebarWidthResize(true) end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Drag to resize the sidebar")
    end)
    local function hideTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    button:SetScript("OnLeave", hideTooltip)
    button:SetScript("OnHide", hideTooltip)
    return button
end

local function create(card)
    card.resize = makeResizeButton(card.body)
    -- Turned off, the footer holds only the width grip and leaves the stock micro menu alone.
    local off = hud.state.disabled.menu
    local menu = not off and MicroMenu
    card.buttons = {}
    for _, entry in ipairs(off and {} or entries) do
        local source = _G[entry[1]]
        if source then card.buttons[#card.buttons + 1] = makeButton(card.body, source, entry) end
    end
    card.dividers = {}
    for index = 1, #card.buttons - 1 do
        local divider = hud:Tint(card.body, hud.config.theme.border, "ARTWORK")
        divider:SetWidth(1)
        divider:Hide()
        card.dividers[index] = divider
    end
    if not menu then return end
    card.menu, card.originalParent = menu, menu:GetParent()
    card.hidden = CreateFrame("Frame", nil, UIParent)
    card.hidden:Hide()
    hud:WatchNativeParent(menu, card.hidden)
    if UpdateMicroButtons then
        -- The game calls this often, and it only changes which footer icons show and how they look.
        hooksecurefunc("UpdateMicroButtons", function() hud:RequestWidgetLayout("menu") end)
    end
end

local function layout(card, visible)
    local menu = card.menu
    local standard
    if menu then
        local parent = menu:GetParent()
        standard = parent == card.hidden or parent == card.originalParent
            or parent == UIParent or parent == MicroMenuContainer
        if standard and parent ~= card.hidden then menu:SetParent(card.hidden) end
    end

    local buttons = {}
    for _, button in ipairs(card.buttons) do
        local shown = visible and standard and button.source:IsShown()
        button:SetShown(shown)
        if shown then buttons[#buttons + 1] = button end
    end
    -- The grip sits in the corner facing the game world, with its artwork mirrored on the right side.
    local onRight = hud:IsRight()
    card.resize.icon:SetTexCoord(onRight and 1 or 0, onRight and 0 or 1, 0, 1)
    card.resize:ClearAllPoints()
    card.resize:SetPoint(onRight and "BOTTOMLEFT" or "BOTTOMRIGHT")
    card.resize:SetShown(visible)
    local count = #buttons
    local width, height = card.body:GetSize()
    -- The icons share the row beside the corner grip.
    local start = onRight and gripSize or 0
    width = math.max(0, width - gripSize)
    local gap = count > 0 and math.min(5, width / (2 * count)) or 0
    local buttonWidth = count > 0 and (width - gap * (count - 1)) / count or 0
    local buttonHeight = height - 3
    local fits = buttonWidth > 0 and buttonHeight > 0

    for index, divider in ipairs(card.dividers) do
        local shown = fits and index < count
        divider:SetShown(shown)
        if shown then
            divider:SetHeight(math.min(18, buttonHeight * 0.7))
            divider:SetPoint("LEFT", buttons[index], "RIGHT", (gap - divider:GetWidth()) / 2, 0)
        end
    end
    if not fits then return end
    -- Keep the widest artwork inside its button at narrow sidebar widths.
    local artworkHeight = math.min(buttonHeight * 0.75, buttonWidth * 0.68)
    for index, button in ipairs(buttons) do
        button:SetSize(buttonWidth, buttonHeight)
        button:ClearAllPoints()
        button:SetPoint("LEFT", card.body, "LEFT", start + (index - 1) * (buttonWidth + gap), 0)
        setIcon(button)
        local textureSize = artworkHeight / button.iconHeight
        button.icon:SetSize(textureSize, textureSize)
        button.icon:SetPoint("CENTER", button, "CENTER",
            (0.5 - button.iconCenterX) * textureSize, (button.iconCenterY - 0.5) * textureSize)
        button.icon:SetAlpha(button.source:IsEnabled() and 1 or 0.45)
    end
end

hud:Register("menu", {
    title = "Micro menu",
    headerless = true,
    loadsWhenDisabled = true, -- The width grip stays.
    create = create,
    layout = layout,
    settings = function() end, -- Just the Enabled checkbox.
})
