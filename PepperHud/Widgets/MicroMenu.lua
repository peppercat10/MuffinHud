local _, hud = ...
local entries = {
    { "CharacterMicroButton", "Character" },
    { "ProfessionMicroButton", "Professions" },
    { "SpellbookMicroButton", "Spellbook" },
    { "TalentMicroButton", "Talents" },
    { "LegacyMicroButton", "Legacy" },
    { "QuestLogMicroButton", "Quest Log" },
    { "GuildMicroButton", "Guild" },
    { "LFDMicroButton", "Group Finder" },
    { "CollectionsMicroButton", "Collections" },
    { "MainMenuMicroButton", "Game Menu" },
    { "HelpMicroButton", "Help" },
    { "StoreMicroButton", "Shop" },
}

local function setIcon(button)
    local icon, source = button.icon, button.source
    if source == CharacterMicroButton then
        SetPortraitTexture(icon, "player")
        icon:SetTexCoord(0.10, 0.90, 0.10, 0.90)
        return
    end

    local normal = source:GetNormalTexture()
    local atlas = normal and normal:GetAtlas()
    local info = atlas and C_Texture.GetAtlasInfo(atlas)
    if info then
        -- Use the artwork within the stock button's gold frame.
        local left, right = info.leftTexCoord, info.rightTexCoord
        local top, bottom = info.topTexCoord, info.bottomTexCoord
        local insetX, insetY = (right - left) * 0.17, (bottom - top) * 0.19
        icon:SetTexture(info.file)
        icon:SetTexCoord(left + insetX, right - insetX, top + insetY, bottom - insetY)
    elseif normal and normal:GetTexture() then
        icon:SetTexture(normal:GetTexture())
        icon:SetTexCoord(normal:GetTexCoord())
    else
        icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end
end

local function makeButton(parent, source, label)
    local button = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    button.source, button.menuLabel = source, label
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
    button.icon:SetPoint("TOPLEFT", 1, -1)
    button.icon:SetPoint("BOTTOMRIGHT", -1, 1)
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

local function create(card)
    local bartender = _G.Bartender4
    local module = bartender and bartender.GetModule and bartender:GetModule("MicroMenu", true)
    if module and module:IsEnabled() then
        hud:Hint(card.body, "Turn off Micro Menu in Bartender4 to use this footer.")
        return
    end
    local menu = MicroMenu
    if not menu then return end
    card.menu, card.originalParent = menu, menu:GetParent()
    card.hidden = CreateFrame("Frame", nil, UIParent)
    card.hidden:Hide()
    card.buttons = {}
    for _, entry in ipairs(entries) do
        local source = _G[entry[1]]
        if source then card.buttons[#card.buttons + 1] = makeButton(card.body, source, entry[2]) end
    end
    hud:WatchNativeParent(menu, card.hidden)
    if UpdateMicroButtons then
        hooksecurefunc("UpdateMicroButtons", function() hud:RequestLayout() end)
    end
end

local function layout(card, visible)
    local menu = card.menu
    if not menu then return end
    local parent = menu:GetParent()
    local standard = parent == card.hidden or parent == card.originalParent
        or parent == UIParent or parent == MicroMenuContainer
    if standard and parent ~= card.hidden then menu:SetParent(card.hidden) end

    local buttons = {}
    for _, button in ipairs(card.buttons) do
        local shown = visible and standard and button.source:IsShown()
        button:SetShown(shown)
        if shown then buttons[#buttons + 1] = button end
    end
    if #buttons == 0 then return end

    local gap = math.min(5, card.body:GetWidth() / (2 * #buttons))
    local size = math.min(26, card.body:GetHeight() - 3, (card.body:GetWidth() - gap * (#buttons - 1)) / #buttons)
    if size <= 0 then return end
    local span = #buttons * size + (#buttons - 1) * gap
    for index, button in ipairs(buttons) do
        button:SetSize(size, size)
        button:ClearAllPoints()
        button:SetPoint("CENTER", card.body, "CENTER", -span / 2 + size / 2 + (index - 1) * (size + gap), 0)
        setIcon(button)
        button.icon:SetAlpha(button.source:IsEnabled() and 1 or 0.45)
    end
end

hud:Register("menu", { headerless = true, create = create, layout = layout })
