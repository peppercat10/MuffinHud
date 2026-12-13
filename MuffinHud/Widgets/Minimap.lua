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

local function create(card, options)
    createClock(card, options)
    createTracking(card)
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
    hud:PlaceHeaderItem(card.clock, card.header)
    if card.trackingSlot then hud:PlaceHeaderItem(card.trackingSlot, card.header, card.clock) end
    layoutTracking(card)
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
