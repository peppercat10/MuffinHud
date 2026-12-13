local addonName, hud = ...

-- MuffinHud's pages under Settings -> AddOns. They are canvas pages, so the titles and controls are ours to draw.
local getMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
local category, general, generalCategory
local panels = {}

local function makePanel()
    local panel = CreateFrame("Frame")
    panel:Hide()
    panels[#panels + 1] = panel

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 10, -15)
    title:SetText("MuffinHud - v" .. (getMetadata(addonName, "Version") or "?"))

    local icon = panel:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\INV_Drink_08")
    icon:SetSize(40, 40)
    icon:SetPoint("TOPRIGHT", -5, -5)
    return panel
end

-- Adds a category under MuffinHud and returns its page. Controls go below the title.
function hud:AddSettingsPage(name)
    if not category then return end
    local panel = makePanel()
    local subcategory = Settings.RegisterCanvasLayoutSubcategory(category, panel, name)
    return panel, subcategory
end

if Settings and Settings.RegisterCanvasLayoutCategory then
    local root = makePanel()
    local hint = root:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    hint:SetPoint("TOPLEFT", 10, -68)
    hint:SetText("Choose a category under MuffinHud in the list on the left.")

    category = Settings.RegisterCanvasLayoutCategory(root, "MuffinHud")
    Settings.RegisterAddOnCategory(category)
    -- Registered here so that General stays first in the list.
    general, generalCategory = hud:AddSettingsPage("General")
end

local function showingOurPage()
    for _, panel in ipairs(panels) do
        if panel:IsVisible() then return true end
    end
    return false
end

-- Opens MuffinHud's settings, or closes the window if one of its pages is already up.
function hud:ToggleSettings()
    if not category then return end
    -- The game does not let addons open or close this window during combat.
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage("MuffinHud settings cannot be toggled in combat.", 1, 0.3, 0.3)
        return
    end
    if showingOurPage() then
        HideUIPanel(SettingsPanel)
        return
    end
    Settings.OpenToCategory(category:GetID())
    -- Then on to General, leaving the main page up if the client cannot select a subcategory.
    if generalCategory then Settings.OpenToCategory(generalCategory:GetID()) end
end

-- Settings sit in numbered rows below the title: the name on the left, the control beside it.
local controlX = 150 -- Just past the longest setting name.
local function rowCenter(row)
    return -74 - (row - 1) * 36
end

local function addLabel(page, row, text)
    local label = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("LEFT", page, "TOPLEFT", 10, rowCenter(row))
    label:SetText(text)
end

-- choices is a list of { value, text } pairs.
function hud:AddSettingDropdown(page, row, name, choices, get, set)
    addLabel(page, row, name)
    local dropdown = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    dropdown:SetPoint("LEFT", page, "TOPLEFT", controlX, rowCenter(row))
    dropdown:SetWidth(160)
    local function isSelected(value)
        return get() == value
    end
    dropdown:SetupMenu(function(_, menu)
        for _, choice in ipairs(choices) do
            menu:CreateRadio(choice[2], isSelected, set, choice[1])
        end
    end)
end

function hud:AddSettingCheckbox(page, row, name, get, set)
    addLabel(page, row, name)
    local box = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    box:SetSize(26, 26)
    box:SetPoint("LEFT", page, "TOPLEFT", controlX - 2, rowCenter(row))
    box:SetScript("OnShow", function(self) self:SetChecked(get()) end)
    box:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    box:SetChecked(get())
    return box
end

-- A whole-number setting: drag the slider or type in the box. get returns the number in use.
-- set receives nil when the box is left empty, which means "go back to the default".
function hud:AddSettingSlider(page, row, name, minimum, maximum, get, set)
    addLabel(page, row, name)
    local slider = CreateFrame("Slider", nil, page, "BackdropTemplate")
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(160, 17)
    slider:SetPoint("LEFT", page, "TOPLEFT", controlX, rowCenter(row))
    slider:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    slider:SetMinMaxValues(minimum, maximum)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)

    local box = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    box:SetSize(40, 20)
    box:SetPoint("LEFT", slider, "RIGHT", 16, 0)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(3)
    box:SetJustifyH("CENTER")

    local function refresh()
        local value = get()
        slider:SetValue(value)
        box:SetText(tostring(value))
        box:SetCursorPosition(0)
    end
    slider:SetScript("OnValueChanged", function(_, value, userInput)
        if not userInput then return end
        value = math.floor(value + 0.5)
        box:SetText(tostring(value))
        if value ~= get() then set(value) end
    end)
    -- Typed numbers apply on Enter or on clicking away. Escape discards them.
    local discard
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnEscapePressed", function(self)
        discard = true
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        local text = self:GetText()
        local typed = tonumber(text)
        if not discard then
            if text == "" then
                set(nil)
            elseif typed and typed ~= get() then
                set(math.max(minimum, math.min(maximum, typed)))
            end
        end
        discard = false
        refresh()
    end)
    page:HookScript("OnShow", refresh)
    refresh()
end

-- Gives a section its own page. The page exists even while the section is off, so it can be turned on again.
function hud:AddWidgetSettings(id, definition, state)
    local page = self:AddSettingsPage(definition.title)
    if not page then return end

    local loaded = not state.disabled[id]
    local reload = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    reload:SetSize(100, 22)
    reload:SetPoint("LEFT", page, "TOPLEFT", controlX + 34, rowCenter(1))
    reload:SetText("Reload UI")
    reload:SetScript("OnClick", function() ReloadUI() end)
    reload:Hide()
    -- Sections take over parts of the game's interface when they load, so this applies on reload.
    self:AddSettingCheckbox(page, 1, "Enabled", function() return not state.disabled[id] end, function(enabled)
        state.disabled[id] = not enabled or nil
        reload:SetShown(enabled ~= loaded)
    end)
    definition.settings(page, state, 2)
end

-- Core calls this once the saved state has loaded, because each control reads and writes that table.
function hud:SetupSettings(state)
    if not general then return end
    self:AddSettingDropdown(general, 1, "Column side", { { "LEFT", "Left" }, { "RIGHT", "Right" } },
        function() return state.side or self.defaultSide end,
        function(side)
            state.side = side
            self:SetSide(side)
        end)
    local smallest, largest = self:TextSizeRange()
    self:AddSettingSlider(general, 2, "Category font size", smallest, largest,
        function() return self:TextSize() end,
        function(size) self:SetTextSize(size) end)
    local thinnest, thickest = self:HeaderHeightRange()
    self:AddSettingSlider(general, 3, "Category thickness", thinnest, thickest,
        function() return self:HeaderHeight() end,
        function(height) self:SetHeaderHeight(height) end)
end
