local _, hud = ...

-- MuffinHud's page under Settings -> AddOns. Options are registered on this category.
if Settings and Settings.RegisterVerticalLayoutCategory then
    local category = Settings.RegisterVerticalLayoutCategory("MuffinHud")
    Settings.RegisterAddOnCategory(category)
    hud.settingsCategory = category
end

-- Core calls this once the saved state has loaded, because each setting writes into that table.
function hud:SetupSettings(state)
    local category = self.settingsCategory
    if not category then return end

    local side = Settings.RegisterAddOnSetting(category, "MuffinHud_Side", "side", state,
        Settings.VarType.String, "Column side", self.defaultSide)
    Settings.CreateDropdown(category, side, function()
        local options = Settings.CreateControlTextContainer()
        options:Add("LEFT", "Left")
        options:Add("RIGHT", "Right")
        return options:GetData()
    end, "Which side of the screen the column sits on.")
    Settings.SetOnValueChangedCallback("MuffinHud_Side", function(_, _, value) self:SetSide(value) end)
end
