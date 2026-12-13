local _, hud = ...

-- MuffinHud's page under Settings -> AddOns. Options are registered on this category.
if Settings and Settings.RegisterVerticalLayoutCategory then
    local category = Settings.RegisterVerticalLayoutCategory("MuffinHud")
    Settings.RegisterAddOnCategory(category)
    hud.settingsCategory = category
end
