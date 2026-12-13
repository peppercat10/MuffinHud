local addonName, hud = ...
local config = hud.config
local theme = config.theme
local registry, cards, order = {}, {}, {}
local sidebar, rail, state
local pendingLayout
local pending = {}
local events = CreateFrame("Frame")

function hud:Register(id, definition)
    assert(not registry[id], "Duplicate PepperHud widget: " .. id)
    registry[id] = definition
end

function hud:Tint(parent, color, layer)
    local texture = parent:CreateTexture(nil, layer or "BACKGROUND")
    texture:SetColorTexture(unpack(color))
    return texture
end

function hud:Label(parent, text, muted)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetTextColor(unpack(muted and theme.muted or theme.text))
    label:SetText(text)
    return label
end

function hud:UseBodyFont(region, size)
    region:SetFontObject(ChatFontNormal)
    local font, _, flags = region:GetFont()
    if font then region:SetFont(font, size or config.fontSize, flags) end
end

function hud:Hint(parent, text)
    local label = self:Label(parent, text, true)
    label:SetPoint("TOPLEFT", 8, -8)
    label:SetPoint("BOTTOMRIGHT", -8, 8)
    return label
end

function hud:Button(parent, text, action)
    local button = CreateFrame("Button", nil, parent)
    button:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
    button.label = self:Label(button, text)
    button.label:SetPoint("CENTER")
    button:SetScript("OnClick", action)
    return button
end

function hud:OutOfCombat(key, action)
    if InCombatLockdown() then
        pending[key] = action
    else
        action()
    end
end

local function anchor(frame, host, scale, point)
    if frame:GetScale() ~= scale then frame:SetScale(scale) end
    local oldPoint, oldHost, oldRelativePoint, x, y = frame:GetPoint(1)
    if frame:GetNumPoints() == 1 and oldPoint == point and oldHost == host
        and oldRelativePoint == point and x == 0 and y == 0 then return end
    frame:ClearAllPoints()
    frame:SetPoint(point, host, point)
end

-- Recheck the stock frame's size when Blizzard repopulates it.
function hud:FitNative(frame, host, point, maxScale)
    local width, height = frame:GetSize()
    if width <= 0 or height <= 0 or host:GetWidth() <= 0 or host:GetHeight() <= 0 then return end
    local scale = math.min(maxScale or 1, host:GetWidth() / width, host:GetHeight() / height)
    anchor(frame, host, scale, point or "TOP")
end

function hud:WatchNativeParent(frame, host)
    hooksecurefunc(frame, "SetParent", function(_, parent)
        if parent ~= host then self:RequestLayout() end
    end)
end

local function makeCard(id, definition)
    local frame = CreateFrame("Frame", nil, sidebar)
    local body = CreateFrame("Frame", nil, frame)
    if definition.headerless then
        body:SetAllPoints(frame)
        return { frame = frame, body = body, def = definition, headerHeight = 0 }
    end
    hud:Tint(frame, theme.panel):SetAllPoints()
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(config.headerHeight)
    hud:Tint(header, theme.header):SetAllPoints()
    local border = hud:Tint(header, theme.border, "BORDER")
    border:SetPoint("BOTTOMLEFT")
    border:SetPoint("BOTTOMRIGHT")
    border:SetHeight(1)
    local title = hud:Label(header, definition.title)
    title:SetPoint("LEFT", config.inset, 0)
    body:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
    body:SetPoint("BOTTOMRIGHT")
    local card = { frame = frame, header = header, title = title, body = body, def = definition,
        headerHeight = config.headerHeight }
    card.toggle = hud:Button(header, "-", function() hud:ToggleWidget(id) end)
    card.toggle:SetPoint("RIGHT")
    card.toggle:SetSize(28, config.headerHeight)
    return card
end

local function getBodyHeights(available, bodyWidth)
    local heights, desired, minimum, filler = {}, 0, 0
    for _, id in ipairs(order) do
        local card = cards[id]
        local options = config.widgets[id] or {}
        if card.def.headerless or card.def.reserve or not state.widgets[id] then
            local fixedHeight = card.def.square and bodyWidth
                or (card.def.bodyHeight and card.def.bodyHeight(bodyWidth))
            local max = fixedHeight or options.height or 80
            local min = fixedHeight or math.min(options.minHeight or max, max)
            heights[id] = { max = max, min = min }
            desired = desired + max
            minimum = minimum + min
            if options.fill then filler = id end
        end
    end
    -- The fill widget (chat by default) gives up its flexible height first.
    if filler then
        local size = heights[filler]
        local reduction = math.min(math.max(0, desired - available), size.max - size.min)
        size.max = size.max - reduction
        desired = desired - reduction
    end
    local shrink = desired > minimum and math.min(1, math.max(0, (desired - available) / (desired - minimum))) or 0
    local minScale = minimum > 0 and math.min(1, available / minimum) or 1
    for id, size in pairs(heights) do
        heights[id] = (size.max - (size.max - size.min) * shrink) * minScale
    end
    if filler then heights[filler] = heights[filler] + math.max(0, available - desired) end
    return heights
end

function hud:Layout()
    if not sidebar then return end
    if InCombatLockdown() then
        pendingLayout = true
        return
    end
    pendingLayout = false
    local side = config.side == "RIGHT" and "RIGHT" or "LEFT"
    local top, bottom = "TOP" .. side, "BOTTOM" .. side
    local screenWidth, screenHeight = UIParent:GetSize()
    local width = math.min(math.max(config.minWidth, screenWidth * config.widthFraction), screenWidth * 0.45)
    local begin = config.inset + config.headerHeight
    local fixed = begin + config.inset
    for _, id in ipairs(order) do
        fixed = fixed + cards[id].headerHeight + config.gap
    end
    local heights = getBodyHeights(math.max(0, screenHeight - fixed), math.max(0, width - 2 * config.inset))
    for id, height in pairs(heights) do
        if cards[id].def.square then width = math.min(width, height + 2 * config.inset) end
    end
    sidebar:ClearAllPoints()
    sidebar:SetPoint(top, UIParent, top)
    sidebar:SetPoint(bottom, UIParent, bottom)
    sidebar:SetWidth(width)
    rail:ClearAllPoints()
    rail:SetPoint(top, UIParent, top)
    rail:SetPoint(bottom, UIParent, bottom)
    rail:SetWidth(config.railWidth)
    local offset = begin
    for _, id in ipairs(order) do
        local card = cards[id]
        local height = heights[id] or 0
        local visible = not state.collapsed and (card.def.headerless or not state.widgets[id]) and height > 0
        offset = offset + config.gap
        card.frame:ClearAllPoints()
        card.frame:SetPoint("TOPLEFT", sidebar, "TOPLEFT", config.inset, -offset)
        card.frame:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -config.inset, -offset)
        card.frame:SetHeight(card.headerHeight + height)
        card.body:SetShown(visible)
        if card.toggle then card.toggle.label:SetText(state.widgets[id] and "+" or "-") end
        if card.def.layout then card.def.layout(card, visible) end
        offset = offset + card.headerHeight + height
    end
    sidebar:SetShown(not state.collapsed)
    rail:SetShown(state.collapsed)
end

function hud:RequestLayout()
    if self.layoutScheduled then return end
    self.layoutScheduled = true
    C_Timer.After(0, function()
        self.layoutScheduled = false
        self:Layout()
    end)
end

function hud:IsVisible(id)
    return state and not state.collapsed and not state.widgets[id]
end

function hud:OpenWidget(id)
    if self:IsVisible(id) then return end
    state.collapsed = false
    state.widgets[id] = false
    self:Layout()
end

function hud:ToggleWidget(id)
    state.widgets[id] = not state.widgets[id]
    self:Layout()
    local card = cards[id]
    if card.def.onToggle then card.def.onToggle(card, not state.widgets[id]) end
end

local function toggleSidebar()
    state.collapsed = not state.collapsed
    hud:Layout()
end

local function setup()
    PepperHudState = type(PepperHudState) == "table" and PepperHudState or {}
    state = PepperHudState
    state.widgets = type(state.widgets) == "table" and state.widgets or {}
    if state.collapsed == nil then state.collapsed = false end
    sidebar = CreateFrame("Frame", "PepperHudSidebar", UIParent)
    hud:Tint(sidebar, theme.column):SetAllPoints()
    local spine = hud:Tint(sidebar, theme.accent, "BORDER")
    local edge = config.side == "RIGHT" and "RIGHT" or "LEFT"
    spine:SetPoint("TOP" .. edge)
    spine:SetPoint("BOTTOM" .. edge)
    spine:SetWidth(1)
    local title = hud:Label(sidebar, "PepperHud")
    title:SetPoint("TOPLEFT", config.inset, -11)
    local collapse = hud:Button(sidebar, config.side == "RIGHT" and ">" or "<", toggleSidebar)
    collapse:SetPoint("TOPRIGHT", -config.inset, -4)
    collapse:SetSize(28, config.headerHeight)
    rail = CreateFrame("Button", "PepperHudRail", UIParent)
    hud:Tint(rail, theme.accent):SetAllPoints()
    rail:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    rail:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.3)
    rail:SetScript("OnClick", toggleSidebar)
    for _, id in ipairs(config.order) do
        local definition = registry[id]
        if definition and not cards[id] then
            local card = makeCard(id, definition)
            cards[id] = card
            order[#order + 1] = id
            definition.create(card, config.widgets[id] or {})
        end
    end
    hud:Layout()
    UIParent:HookScript("OnSizeChanged", function() hud:RequestLayout() end)
    if EditModeManagerFrame and EditModeManagerFrame.ApplyLayouts then
        hooksecurefunc(EditModeManagerFrame, "ApplyLayouts", function() hud:RequestLayout() end)
    end
    SLASH_PEPPERHUD1 = "/pepperhud"
    SlashCmdList.PEPPERHUD = toggleSidebar
end

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:RegisterEvent("UI_SCALE_CHANGED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        setup()
    elseif event == "PLAYER_REGEN_ENABLED" then
        local jobs = pending
        pending = {}
        for _, job in pairs(jobs) do job() end
        if pendingLayout then hud:Layout() end
    else
        hud:RequestLayout()
    end
end)
