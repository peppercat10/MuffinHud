local _, hud = ...

-- The game lets a character read only its own saved state, so each one also leaves a copy of its
-- settings in an account-wide table for the others to import.

-- What counts as a setting. Item locks stay behind, as they belong to one character's items, and so
-- does whether the sidebar is hidden.
local keys = {
    "side", "colorScheme", "titleSize", "headerHeight",
    "disabled", "widgets", "resizeOffsets", "sidebarWidth", "sidebarReferenceWidth",
    "questTitleSize", "questTextSize", "bagSlotSize", "bagCountSize", "bagGroups", "bagOrder",
    "chatTabSize", "chatFontSize", "guideSize",
}

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = copy(item) end
    return result
end

local function ownName()
    return UnitName("player") .. " - " .. GetRealmName()
end

function hud:SaveProfile()
    local state = self.state
    if not state then return end
    local profile = {}
    for _, key in ipairs(keys) do profile[key] = copy(state[key]) end
    -- At a vendor or mailbox sections are closed for the visit. Save how they were before it.
    if state.beforeWindow then
        for id, collapsed in pairs(state.beforeWindow.sections) do profile.widgets[id] = collapsed end
    end
    MuffinHudProfiles = type(MuffinHudProfiles) == "table" and MuffinHudProfiles or {}
    MuffinHudProfiles[ownName()] = profile
end

-- The other characters that have settings to offer, by name.
function hud:OtherProfiles()
    local names, own = {}, ownName()
    for name in pairs(type(MuffinHudProfiles) == "table" and MuffinHudProfiles or {}) do
        if name ~= own then names[#names + 1] = name end
    end
    table.sort(names)
    return names
end

-- Replaces this character's settings with another's. Takes a reload to show.
function hud:ImportProfile(name)
    local state = self.state
    local profile = type(MuffinHudProfiles) == "table" and MuffinHudProfiles[name]
    if not (state and profile) then return false end
    for _, key in ipairs(keys) do state[key] = copy(profile[key]) end
    state.widgets = state.widgets or {}
    state.resizeOffsets = state.resizeOffsets or {}
    state.disabled = state.disabled or {}
    state.beforeWindow = nil
    return true
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGOUT") -- Also fires before a reload.
events:SetScript("OnEvent", function() hud:SaveProfile() end)
