local _, hud = ...
local theme = hud.config.theme
local squareMask = "Interface\\ChatFrame\\ChatFrameBackground"

local function createClock(card, options)
    local clock = hud:Label(card.header, "")
    card.clock = clock
    clock:SetTextColor(unpack(theme.accent))
    local function updateClock()
        if options.localTime then
            clock:SetText(date("%H:%M"))
        else
            local hour, minute = GetGameTime()
            clock:SetFormattedText("%02d:%02d", hour, minute)
        end
    end
    updateClock()
    C_Timer.NewTicker(5, updateClock)
end

local function createTracking(card)
    local tracking = MinimapCluster and MinimapCluster.Tracking
    if not tracking then return end

    local slot = CreateFrame("Frame", nil, card.header)
    slot:SetSize(26, hud.config.headerHeight - 2)
    card.tracking = tracking
    card.trackingSlot = slot
    tracking:SetParent(slot)
    hud:WatchNativeParent(tracking, slot)
end

local function createSettingsButton(card)
    local button = CreateFrame("Button", nil, card.header)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER")
    -- A thin gold rim like the one on the tracking button. The tracking art has its rim painted in.
    local rim = CreateFrame("Frame", nil, button, "BackdropTemplate")
    rim:SetAllPoints()
    rim:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8 })
    rim:SetBackdropBorderColor(0.85, 0.66, 0.30, 1)
    button.icon = icon
    icon:SetTexture("Interface\\Icons\\INV_Misc_Food_10")
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.18)
    button:SetScript("OnClick", function() hud:ToggleSettings() end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("MuffinHud settings")
    end)
    local function hideTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    button:SetScript("OnLeave", hideTooltip)
    button:SetScript("OnHide", hideTooltip)
    card.settingsButton = button
end

local function layoutTracking(card)
    local tracking = card.tracking
    if not tracking then return end
    local slot = card.trackingSlot
    if tracking:GetParent() ~= slot then tracking:SetParent(slot) end
    hud:FitNative(tracking, slot, "CENTER")
end

local function hideDecoration(map, hidden)
    if MinimapCluster then MinimapCluster:Hide() end
    for _, name in ipairs({
        "MinimapBackdrop", "MinimapBorder", "MinimapBorderTop", "MinimapNorthTag",
        "MinimapCompassTexture", "MinimapZoneTextButton", "MinimapToggleButton",
        "MiniMapWorldMapButton", "TimeManagerClockButton",
    }) do
        local decoration = _G[name]
        if decoration then decoration:Hide() end
    end

    -- Blizzard shows its zoom controls on hover. Park them outside the map.
    for _, key in ipairs({ "ZoomIn", "ZoomOut" }) do
        local button = map[key] or _G["Minimap" .. key]
        if button then button:SetParent(hidden) end
    end
end

local function hideLaunchers(card)
    for _, child in ipairs({ card.map:GetChildren() }) do
        if not child:IsForbidden() then
            local name = child:GetName()
            -- Launcher buttons conventionally use these names. Map pins stay on the map.
            if name and (name:match("^LibDBIcon10_") or name:match("MinimapButton$")) then
                child:SetParent(card.hidden)
            end
        end
    end
end

local function wheelZoom(map, delta)
    local zoom = map:GetZoom()
    local last = map:GetZoomLevels() - 1
    map:SetZoom(math.max(0, math.min(last, zoom + (delta > 0 and 1 or -1))))
end

-- Who holds the zone, in the game's own colors.
local territoryColors = {
    friendly = { 0.1, 1, 0.1 },
    contested = { 1, 0.7, 0 },
    hostile = { 1, 0.15, 0.15 },
    arena = { 1, 0.15, 0.15 },
    combat = { 1, 0.15, 0.15 },
    sanctuary = { 0.41, 0.8, 0.94 },
}

-- The header names the zone the player is in, in place of the section's title.
local function updateZone(card)
    local zone = GetZoneText and GetZoneText()
    card.title:SetText(zone and zone ~= "" and zone or card.def.title)
    local territory = (C_PvP and C_PvP.GetZonePVPInfo or GetZonePVPInfo)
    local color = territory and territoryColors[territory() or ""]
    card.title:SetTextColor(unpack(color or hud.config.theme.text))
end

local function createZone(card)
    card.title:SetWordWrap(false)
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS" }) do
        events:RegisterEvent(event)
    end
    events:SetScript("OnEvent", function() updateZone(card) end)
    updateZone(card)
end

local function create(card, options)
    createZone(card)
    createClock(card, options)
    createTracking(card)
    createSettingsButton(card)
    local map = Minimap
    if not map then
        hud:Hint(card.body, "Minimap unavailable")
        return
    end
    card.map = map
    card.hidden = CreateFrame("Frame", nil, UIParent)
    card.hidden:Hide()
    map:SetParent(card.body)
    map:SetScale(1)
    hud:WatchNativeParent(map, card.body)
    hideDecoration(map, card.hidden)
    map:SetMaskTexture(squareMask)
    map:EnableMouseWheel(true)
    map:SetScript("OnMouseWheel", wheelZoom)
    GetMinimapShape = function() return "SQUARE" end

    -- Addons can attach launchers after our PLAYER_LOGIN handler.
    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("ADDON_LOADED")
    eventFrame:SetScript("OnEvent", function() hud:RequestLayout() end)
    hud:RequestLayout()

    -- Changing rotation can restore Blizzard's circular mask.
    if CVarCallbackRegistry then
        CVarCallbackRegistry:RegisterCallback("rotateMinimap", function()
            C_Timer.After(0, function()
                hud:OutOfCombat("minimapMask", function() map:SetMaskTexture(squareMask) end)
            end)
        end)
    end
end

local function layout(card, visible)
    if card.trackingSlot then card.trackingSlot:SetHeight(card.headerHeight - 2) end
    layoutTracking(card)
    -- Take the tracking frame's size as displayed, which follows the header thickness.
    local button, tracking = card.settingsButton, card.tracking
    local size = math.min(18, card.headerHeight - 4)
    if tracking and tracking:GetHeight() > 0 then size = tracking:GetHeight() * tracking:GetScale() end
    -- The tracking art is drawn past the edges of its frame. These match what shows on screen.
    local width, height = size * 1.38, size * 1.24
    button:SetSize(width, height)
    -- The mug stays square inside the rim.
    button.icon:SetSize(height - 4, height - 4)
    hud:PlaceHeaderNumber(card.clock, card.header)
    hud:PlaceHeaderItem(button, card.header)
    if card.trackingSlot then hud:PlaceHeaderItem(card.trackingSlot, card.header, button) end
    -- A long zone name is cut off before it reaches the buttons. It stays centered.
    card.title:SetWidth(math.max(1, card.header:GetWidth() - 2 * (2 * width + 12)))
    local map = card.map
    if not map then return end
    if map:GetParent() ~= card.body then map:SetParent(card.body) end
    if MinimapCluster and MinimapCluster:IsShown() then MinimapCluster:Hide() end
    hideLaunchers(card)
    if not visible then return end

    local size = math.min(card.body:GetWidth(), card.body:GetHeight())
    if size < 1 then return end
    map:ClearAllPoints()
    map:SetPoint("CENTER", card.body, "CENTER")
    local width, height = map:GetSize()
    if math.abs(width - size) < 0.01 and math.abs(height - size) < 0.01 then return end

    map:SetSize(size, size)
    -- Redraw the terrain immediately after resizing and keep the player's zoom.
    local zoom = map:GetZoom()
    if map:GetZoomLevels() > 1 then
        map:SetZoom(zoom == 0 and 1 or zoom - 1)
        map:SetZoom(zoom)
    end
end

hud:Register("minimap", { title = "Map", square = true, create = create, layout = layout })
