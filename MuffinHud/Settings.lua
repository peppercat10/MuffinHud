local addonName, hud = ...

-- MuffinHud's page under Settings -> AddOns, built from the game's own settings rows.
local getMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
local category, layout

-- A title over the rows added after it.
local function addTitle(text)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
end

if Settings and Settings.RegisterVerticalLayoutCategory then
    category, layout = Settings.RegisterVerticalLayoutCategory("MuffinHud")
    addTitle("|TInterface\\Icons\\INV_Misc_Food_10:18|t  Version " .. (getMetadata(addonName, "Version") or "?"))
    Settings.RegisterAddOnCategory(category)
end

local function showingOurPage()
    if not (SettingsPanel and SettingsPanel:IsShown()) then return false end
    local current = SettingsPanel:GetCurrentCategory()
    return current ~= nil and current:GetID() == category:GetID()
end

-- Opens MuffinHud's settings, or closes the window if they are already up.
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
end

-- Puts Reload UI beside the Defaults button in the window's header, on MuffinHud's page only.
local function addReloadButton()
    local list = SettingsPanel and SettingsPanel.Container and SettingsPanel.Container.SettingsList
    local defaults = list and list.Header and list.Header.DefaultsButton
    if not defaults then return end
    -- A child of Defaults, so it also leaves while the window shows search results.
    local reload = CreateFrame("Button", nil, defaults, "UIPanelButtonTemplate")
    reload:SetSize(defaults:GetWidth(), defaults:GetHeight())
    reload:SetPoint("RIGHT", defaults, "LEFT", -8, 0)
    reload:SetText("Reload UI")
    reload:SetScript("OnClick", function() ReloadUI() end)
    reload:SetShown(showingOurPage())
    EventRegistry:RegisterCallback("Settings.CategoryChanged", function(_, shown)
        reload:SetShown(shown ~= nil and shown:GetID() == category:GetID())
    end, reload)
end

-- A setting whose value lives behind get and set, so the game never holds a stale copy.
local function register(page, key, name, default, varType, get, set)
    local proxy = setmetatable({}, {
        __index = function() return get() end,
        __newindex = function(_, _, value) set(value) end,
    })
    return Settings.RegisterAddOnSetting(page, "MuffinHud_" .. key, key, proxy, varType, name, default)
end

-- choices is a list of { value, text } pairs.
function hud:AddSettingDropdown(page, key, name, default, choices, get, set)
    local setting = register(page, key, name, default, Settings.VarType.String, get, set)
    Settings.CreateDropdown(page, setting, function()
        local options = Settings.CreateControlTextContainer()
        for _, choice in ipairs(choices) do options:Add(choice[1], choice[2]) end
        return options:GetData()
    end)
end

function hud:AddSettingCheckbox(page, key, name, default, get, set)
    Settings.CreateCheckbox(page, register(page, key, name, default, Settings.VarType.Boolean, get, set))
end

-- The game has no slider row with a box to type in, so this row is ours (Settings.xml).
-- It borrows the game's slider and input box, and no code of Blizzard's row templates.
MuffinHudSliderRowMixin = {}
local SliderRow = MuffinHudSliderRowMixin

local function showValue(row)
    local value = row.data.setting:GetValue()
    row.updating = true
    row.slider:SetValue(value)
    row.updating = false
    row.box:SetText(tostring(value))
    row.box:SetCursorPosition(0)
end

local function buildSliderRow(row)
    -- Label and control sit where the game's rows put theirs.
    row.Text:SetPoint("LEFT", row, "LEFT", 37, 0)
    row.Text:SetPoint("RIGHT", row, "CENTER", -85, 0)

    local slider = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
    slider:SetPoint("LEFT", row, "CENTER", -80, 0)
    slider:SetWidth(200)
    slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
        if row.updating then return end
        value = math.floor(value + 0.5)
        row.box:SetText(tostring(value))
        if value ~= row.data.setting:GetValue() then row.data.setting:SetValue(value) end
    end, row)

    local box = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    box:SetSize(40, 20)
    box:SetPoint("LEFT", slider, "RIGHT", 14, 0)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(3)
    box:SetJustifyH("CENTER")

    -- Typed numbers apply on Enter or on clicking away. Escape discards them.
    local discard
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnEscapePressed", function(self)
        discard = true
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        local data, text = row.data, self:GetText()
        local typed = tonumber(text)
        if not discard then
            if text == "" then
                data.clear()
            elseif typed then
                data.setting:SetValue(math.max(data.minimum, math.min(data.maximum, typed)))
            end
        end
        discard = false
        showValue(row)
    end)

    row.slider, row.box = slider, box
    row.callbacks = Settings.CreateCallbackHandleContainer()
end

function SliderRow:Init(initializer)
    if not self.slider then buildSliderRow(self) end
    local data = initializer.data
    self.data = data
    self.Text:SetText(data.name)
    self.updating = true
    self.slider:Init(data.setting:GetValue(), data.minimum, data.maximum, data.maximum - data.minimum, {})
    self.updating = false
    showValue(self)
    -- Follow changes made elsewhere, such as the Defaults button.
    self.callbacks:SetOnValueChangedCallback(data.setting:GetVariable(), showValue, self)
end

-- The list is done with this row and may hand it to another setting.
function SliderRow:Release()
    self.box:ClearFocus()
    self.callbacks:Unregister()
end

-- A whole-number setting: drag the slider or type in the box. get returns the number in use.
-- set receives nil when the box is left empty, which means "go back to the default".
function hud:AddSettingSlider(page, key, name, default, minimum, maximum, get, set)
    local setting = register(page, key, name, default, Settings.VarType.Number, get, set)
    layout:AddInitializer(Settings.CreateElementInitializer("MuffinHudSliderRowTemplate", {
        name = name, setting = setting, minimum = minimum, maximum = maximum,
        clear = function() set(nil) end,
    }))
end

-- Gives a section its own title and rows. They are there even while the section is off, to turn it on again.
function hud:AddWidgetSettings(id, definition, state)
    if not category then return end
    addTitle(definition.title)
    -- Sections take over parts of the game's interface when they load, so this applies on reload.
    self:AddSettingCheckbox(category, "enabled_" .. id, "Enabled", true,
        function() return not state.disabled[id] end,
        function(enabled) state.disabled[id] = not enabled or nil end)
    definition.settings(category, state)
end

-- Core calls this once the saved state has loaded, because each control reads and writes that table.
function hud:SetupSettings(state)
    if not category then return end
    addReloadButton()
    addTitle("General")
    self:AddSettingDropdown(category, "side", "Column side", self.defaultSide,
        { { "LEFT", "Left" }, { "RIGHT", "Right" } },
        function() return state.side or self.defaultSide end,
        -- Applies on reload. Moving the whole column while the game's settings window holds the
        -- controller got MuffinHud blocked as soon as the player clicked the world.
        function(side) state.side = side end)
    -- Colors are read as things are built, so a new scheme applies on reload.
    local defaultScheme = self.config.defaultScheme
    self:AddSettingDropdown(category, "colorScheme", "Color scheme", defaultScheme,
        { { "default", "Default" }, { "modern", "Modern" }, { "oled", "OLED" },
            { "transparent", "Transparent" } },
        function() return self.config.schemes[state.colorScheme] and state.colorScheme or defaultScheme end,
        function(scheme) state.colorScheme = scheme end)
    local smallest, largest, textSize = self:TextSizeRange()
    self:AddSettingSlider(category, "textSize", "Category font size", textSize, smallest, largest,
        function() return self:TextSize() end,
        function(size) self:SetTextSize(size) end)
    local thinnest, thickest, headerHeight = self:HeaderHeightRange()
    self:AddSettingSlider(category, "headerHeight", "Category thickness", headerHeight, thinnest, thickest,
        function() return self:HeaderHeight() end,
        function(height) self:SetHeaderHeight(height) end)
    -- Picking a character copies its settings and reloads at once, as much of them apply at load.
    local others = self:OtherProfiles()
    local choices = { { "", #others > 0 and "Choose a character" or "No other characters yet" } }
    for _, name in ipairs(others) do choices[#choices + 1] = { name, name } end
    self:AddSettingDropdown(category, "importFrom", "Import settings from", "", choices,
        function() return "" end,
        function(name)
            if self:ImportProfile(name) then ReloadUI() end
        end)
end
