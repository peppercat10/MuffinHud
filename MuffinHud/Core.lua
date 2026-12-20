local addonName, hud = ...
local config = hud.config
local theme = config.theme
local registry, cards, order = {}, {}, {}
local sidebar, rail, state
local resizeDrag, widthDrag
local pendingLayout
local pending = {}
local smallestText, largestText = 8, 18 -- The largest that sits comfortably in a header.
local defaultText = 10
local dragThreshold = 2 -- Screen pixels a held header moves before it stops counting as a click.
local thinnestHeader, thickestHeader = 18, 40
local events = CreateFrame("Frame")

function hud:Register(id, definition)
    assert(not registry[id], "Duplicate MuffinHud widget: " .. id)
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

function hud:IsRight()
    return config.side == "RIGHT"
end

function hud:TextSizeRange()
    return smallestText, largestText, defaultText
end

-- The size of the text in the section headers.
function hud:TextSize()
    local size = state and state.titleSize
    if type(size) ~= "number" then return defaultText end
    return math.max(smallestText, math.min(largestText, size))
end

function hud:SetTextSize(size)
    state.titleSize = size
    self:Layout()
end

function hud:HeaderHeightRange()
    return thinnestHeader, thickestHeader, config.headerHeight
end

function hud:HeaderHeight()
    local height = state and state.headerHeight
    if type(height) ~= "number" then return config.headerHeight end
    return math.max(thinnestHeader, math.min(thickestHeader, height))
end

function hud:SetHeaderHeight(height)
    state.headerHeight = height
    self:Layout()
end

-- Headers center their title. Numbers sit at the end facing the game and clickable things at the screen
-- edge end, so the two column sides mirror.
function hud:PlaceHeaderNumber(item, header)
    local onRight = self:IsRight()
    local near = onRight and "LEFT" or "RIGHT"
    item:ClearAllPoints()
    item:SetPoint(near, header, near, onRight and config.inset or -config.inset, 0)
end

-- Clickable items start at the screen edge end and run inward.
function hud:PlaceHeaderItem(item, header, after)
    local onRight = self:IsRight()
    local near, far = onRight and "RIGHT" or "LEFT", onRight and "LEFT" or "RIGHT"
    local gap = after and 4 or config.inset
    item:ClearAllPoints()
    item:SetPoint(near, after or header, after and far or near, onRight and -gap or gap, 0)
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

-- A scheme may cover a flat background with tiled game art, darkened so that text stays readable.
local function paint(texture, art)
    texture:SetAllPoints()
    if not art then return end
    texture:SetTexture(art, "REPEAT", "REPEAT")
    texture:SetHorizTile(true)
    texture:SetVertTile(true)
    texture:SetVertexColor(0.7, 0.7, 0.7)
end

-- The frame a scheme may put around a section. It sits above the contents and takes no clicks.
local function addEdge(frame)
    if not theme.edgeArt then return end
    local edge = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    edge:SetAllPoints()
    edge:SetFrameLevel(frame:GetFrameLevel() + 10)
    edge:SetBackdrop({ edgeFile = theme.edgeArt, edgeSize = 12 })
    edge:SetBackdropBorderColor(unpack(theme.border))
end

local function makeCard(id, definition)
    local frame = CreateFrame("Frame", nil, sidebar)
    local body = CreateFrame("Frame", nil, frame)
    if definition.headerless then
        body:SetAllPoints(frame)
        return { frame = frame, body = body, def = definition, headerHeight = 0 }
    end
    paint(hud:Tint(frame, theme.panel), theme.panelArt)
    addEdge(frame)
    local header = CreateFrame("Button", nil, frame)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(config.headerHeight)
    hud:Tint(header, theme.header):SetAllPoints()
    local hover = hud:Tint(header, theme.accent, "ARTWORK")
    hover:SetAllPoints()
    hover:SetAlpha(0.20)
    hover:Hide()
    header:SetScript("OnEnter", function() hover:Show() end)
    header:SetScript("OnLeave", function() hover:Hide() end)
    header:SetScript("OnHide", function() hover:Hide() end)
    header:RegisterForClicks("LeftButtonUp")
    header:SetScript("OnClick", function(self)
        if not self.dragged then hud:ToggleWidget(id) end
    end)
    local border = hud:Tint(header, theme.border, "BORDER")
    border:SetPoint("BOTTOMLEFT")
    border:SetPoint("BOTTOMRIGHT")
    border:SetHeight(1)
    body:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
    body:SetPoint("BOTTOMRIGHT")
    local title = hud:Label(header, definition.title)
    title:SetPoint("CENTER")
    local card = { id = id, frame = frame, header = header, body = body, def = definition,
        headerHeight = config.headerHeight, title = title }
    return card
end

local function getBodyHeights(available, bodyWidth)
    local heights, desired, minimum, filler, fallback = {}, 0, 0
    for _, id in ipairs(order) do
        local card = cards[id]
        local options = config.widgets[id] or {}
        local fixedHeight = card.def.square and bodyWidth
            or (card.def.bodyHeight and card.def.bodyHeight(bodyWidth))
        local max = fixedHeight or options.height or 80
        local contentMinimum = card.def.minBodyHeight and card.def.minBodyHeight(bodyWidth, options) or 0
        local min = fixedHeight or math.min(math.max(options.minHeight or max, contentMinimum), max)
        heights[id] = { max = max, min = min }
        desired = desired + max
        minimum = minimum + min
        if options.fill then filler = id end
        if not card.def.square and not card.def.headerless then fallback = id end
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
    -- With the fill widget turned off, the lowest section that can stretch takes the leftover height.
    local stretch = filler or fallback
    if stretch then heights[stretch] = heights[stretch] + math.max(0, available - desired) end
    return heights
end

local function redistributeCollapsedSpace(heights)
    -- Start from the all-expanded layout so each transfer preserves other section sizes.
    local remaining = 0
    for _, id in ipairs(order) do
        local definition = cards[id].def
        if not definition.headerless then
            if state.widgets[id] then
                if not definition.reserve then
                    remaining = remaining + heights[id]
                    heights[id] = 0
                end
            elseif not definition.square then
                heights[id] = heights[id] + remaining
                remaining = 0
            end
        end
    end
    return remaining
end

local function applyResizeOffsets(heights, referenceBodyWidth, bodyWidth, resizeOffsets)
    local remainingMinimum = 0
    for _, id in ipairs(order) do
        local card = cards[id]
        local definition = card.def
        local options = config.widgets[id] or {}
        local minimum = definition.minBodyHeight and definition.minBodyHeight(referenceBodyWidth, options)
            or options.minHeight or heights[id]
        if definition.square then minimum = math.min(options.minHeight or 1, referenceBodyWidth) end
        if definition.headerless then minimum = heights[id] end
        card.resizeMinimum = math.min(heights[id], minimum)
        -- A collapsed body takes no room, so its open neighbors may use its share.
        card.clampMinimum = state.widgets[id] and not definition.reserve and 0 or card.resizeMinimum
        remainingMinimum = remainingMinimum + card.clampMinimum
    end

    local total = 0
    for _, id in ipairs(order) do total = total + heights[id] end
    local defaultTop, top = 0, 0
    for index, id in ipairs(order) do
        local card = cards[id]
        local nextID = order[index + 1]
        local defaultBottom = defaultTop + heights[id]
        remainingMinimum = remainingMinimum - card.clampMinimum
        local maximum = total - remainingMinimum
        if card.def.square then maximum = math.min(maximum, top + math.max(referenceBodyWidth, bodyWidth)) end
        local target = defaultBottom
        local nextOffset = nextID and resizeOffsets[nextID]
        if type(nextOffset) == "number" then target = target + nextOffset end
        local bottom = math.max(top + card.clampMinimum, math.min(target, maximum))
        card.resizeOffset = top - defaultTop
        heights[id] = bottom - top
        defaultTop, top = defaultBottom, bottom
    end

    -- Narrowing the sidebar can reduce a square widget. Send that height to the fill widget.
    local remaining = 0
    for _, id in ipairs(order) do
        local card = cards[id]
        local options = config.widgets[id] or {}
        card.resizeOffset = card.resizeOffset - remaining
        if card.def.square then
            local fit = math.min(heights[id], bodyWidth)
            remaining = remaining + heights[id] - fit
            heights[id] = fit
        elseif options.fill then
            heights[id] = heights[id] + remaining
            remaining = 0
        end
        card.expandedHeight = heights[id]
        card.referenceBodyWidth = referenceBodyWidth
    end
    return remaining
end

local function captureResizeOffsets()
    local offsets = {}
    for _, id in ipairs(order) do
        if cards[id].resizeAbove then offsets[id] = cards[id].resizeOffset end
    end
    return offsets
end

-- The space on the screen edge side of a section: the dark border and the rail.
local function edgeInset()
    return config.margin + rail:GetWidth()
end

local function sizeText(frame, size)
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "FontString" then
            local font, _, flags = region:GetFont()
            if font then region:SetFont(font, size, flags) end
        end
    end
end

-- Anything a widget adds to the header, and the labels of its header buttons.
local function sizeHeaderText(header)
    local size = hud:TextSize()
    sizeText(header, size)
    for _, child in ipairs({ header:GetChildren() }) do sizeText(child, size) end
end

local function positionCard(card, y, height)
    local left, right = edgeInset(), config.inset
    -- The footer reaches the column's edges, stopping only at the rail.
    if card.def.headerless then left, right = rail:GetWidth(), 0 end
    if hud:IsRight() then left, right = right, left end
    card.frame:ClearAllPoints()
    card.frame:SetPoint("TOPLEFT", sidebar, "TOPLEFT", left, y)
    card.frame:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -right, y)
    card.frame:SetHeight(height)
end

local function isExpanded(id)
    return not cards[id].def.headerless and not state.widgets[id]
end

-- Whether the fill widget (chat by default) is loaded.
local function hasFiller()
    for _, id in ipairs(order) do
        local options = config.widgets[id]
        if options and options.fill then return true end
    end
    return false
end

-- With no fill widget, the lowest open section also takes the room that minimized sections below it leave.
local function absorbSpace(heights, remaining)
    for _, id in ipairs(order) do cards[id].absorbed = 0 end
    if hasFiller() then return remaining end
    for i = #order, 1, -1 do
        local card = cards[order[i]]
        if isExpanded(order[i]) and not card.def.square then
            heights[order[i]] = heights[order[i]] + remaining
            card.absorbed = remaining
            return 0
        end
    end
    return remaining
end

-- Dragging a header moves the boundary between the nearest open section above it (a) and the
-- nearest open section at or below it (b, if there is one). "last" is the last section with a header.
local function planResize(id)
    local index, last
    for i, other in ipairs(order) do
        if other == id then index = i end
        if not cards[other].def.headerless then last = i end
    end
    local a = index - 1
    while a > 0 and not isExpanded(order[a]) do a = a - 1 end
    if a == 0 then return end
    local b = index
    while b <= last and not isExpanded(order[b]) do b = b + 1 end
    -- With no fill widget, a header with nothing open below it is held against the footer.
    if b > last and not hasFiller() then return end
    return { id = id, a = a, b = b <= last and b or nil, last = last, changes = {} }
end

-- How much an open section can still give up.
local function spareHeight(index)
    if not isExpanded(order[index]) then return 0 end
    local card = cards[order[index]]
    -- Room taken over from minimized sections is theirs, so it is not there to give.
    return math.max(0, card.height - card.absorbed - card.resizeMinimum)
end

-- Each section's change in height once the header has travelled delta (positive is down). The
-- section being pushed into shrinks to its minimum, then the next one along gives up space.
local function heightChanges(drag, delta)
    local changes = {}
    local function take(from, to, step, amount)
        for i = from, to, step do
            local taken = math.min(amount, spareHeight(i))
            if taken > 0 then changes[i] = -taken end
            amount = amount - taken
        end
    end
    if delta >= 0 then
        changes[drag.a] = delta
        -- Anything the open sections cannot give comes out of the free space above the footer.
        if drag.b then take(drag.b, drag.last, 1, delta) end
    else
        if drag.b then changes[drag.b] = -delta end
        take(drag.a, 1, -1, -delta)
    end
    return changes
end

-- Saved offsets describe the all-expanded layout. Rebuild that layout around the new open heights,
-- so collapsed sections keep their own height where there is room for it.
local function resizedOffsets(drag, delta)
    local offsets = captureResizeOffsets()
    local changes = heightChanges(drag, delta)
    local heights, collapsed, total, used = {}, {}, 0, 0
    for i = 1, drag.last do
        local card = cards[order[i]]
        total = total + card.expandedHeight
        if isExpanded(order[i]) then
            local height = card.height - card.absorbed + (changes[i] or 0)
            local room, own = math.max(0, height - card.resizeMinimum), height
            for _, j in ipairs(collapsed) do
                heights[j] = math.min(cards[order[j]].expandedHeight, room)
                room, own = room - heights[j], own - heights[j]
            end
            heights[i] = own
            used, collapsed = used + height, {}
        else
            collapsed[#collapsed + 1] = i
        end
    end
    -- Trailing collapsed sections share what is left above the footer.
    local left = total - used
    for n, j in ipairs(collapsed) do
        heights[j] = n == #collapsed and left or math.min(cards[order[j]].expandedHeight, left)
        left = left - heights[j]
    end
    local shift = 0
    for i = 1, drag.last - 1 do
        shift = shift + heights[i] - cards[order[i]].expandedHeight
        local nextID = order[i + 1]
        if offsets[nextID] then offsets[nextID] = offsets[nextID] + shift end
    end
    return offsets
end

-- The header follows the cursor, or travels at the drag's own speed when a controller moves it.
local function updateResize(_, elapsed)
    local drag = resizeDrag
    local wanted
    if drag.speed then
        wanted = drag.travel + drag.speed * (elapsed or 0)
    else
        local _, cursorY = GetCursorPosition()
        wanted = (drag.cursorY - cursorY) / drag.scale
    end
    local delta = math.max(drag.minimum, math.min(drag.maximum, wanted))
    drag.travel = delta
    if delta == drag.appliedDelta then return delta end
    drag.appliedDelta = delta
    local changes = heightChanges(drag, delta)
    local shift = 0
    for i = 1, drag.last do
        local card = cards[order[i]]
        local change = changes[i] or 0
        positionCard(card, card.y - shift, card.headerHeight + card.height + change)
        shift = shift + change
        if change ~= (drag.changes[i] or 0) and card.def.layout then card.def.layout(card, true) end
    end
    drag.changes = changes
    return delta
end

local function stopResize(commit)
    local drag = resizeDrag
    if not drag then return end
    local delta = commit and not InCombatLockdown() and updateResize()
    resizeDrag = nil
    sidebar:SetScript("OnUpdate", nil)
    if delta and math.abs(delta) >= 1 then state.resizeOffsets = resizedOffsets(drag, delta) end
    if commit and (drag.appliedDelta ~= 0 or pendingLayout) then hud:Layout() end
    return drag.appliedDelta ~= 0
end

-- How far the header can travel: negative is up, positive is down.
local function resizeBounds(drag)
    local minimum, maximum = 0, 0
    for i = 1, drag.a do minimum = minimum - spareHeight(i) end
    if drag.b then
        for i = drag.b, drag.last do maximum = maximum + spareHeight(i) end
    end
    -- Free space above the footer can be pushed into as well. Without a fill widget there is none.
    for i = hasFiller() and drag.last or 0, 1, -1 do
        if isExpanded(order[i]) then break end
        maximum = maximum + cards[order[i]].expandedHeight
    end
    local above = cards[order[drag.a]]
    if above.def.square then
        maximum = math.max(0, math.min(maximum, cards[drag.id].body:GetWidth() - above.height))
    end
    if maximum - minimum >= 1 then return minimum, maximum end
end

local function startResize(id, speed)
    if widthDrag or InCombatLockdown() or state.collapsed then return end
    local drag = planResize(id)
    if not drag then return end
    drag.minimum, drag.maximum = resizeBounds(drag)
    if not drag.minimum then return end
    local card = cards[id]
    local _, cursorY = GetCursorPosition()
    drag.cursorY = card.header.resizeCursorY or cursorY
    drag.scale = sidebar:GetEffectiveScale()
    drag.appliedDelta = 0
    drag.speed, drag.travel = speed, 0
    resizeDrag = drag
    sidebar:SetScript("OnUpdate", updateResize)
    updateResize()
end

-- The controller's way of resizing, positive being down: one step, or travelling until stopped.
function hud:BumpHeader(id, distance)
    if resizeDrag then return end
    startResize(id, 0)
    if resizeDrag then
        resizeDrag.travel = distance
        stopResize(true)
    end
end

function hud:StartHeaderMove(id, speed)
    if not resizeDrag then startResize(id, speed) end
end

function hud:StopHeaderMove()
    if resizeDrag and resizeDrag.speed then stopResize(true) end
end

local function sidebarSpace()
    local screenWidth, screenHeight = UIParent:GetSize()
    -- A trailing footer sits flush with the bottom of the screen.
    local last = cards[order[#order]]
    local bottomInset = last and last.def.headerless and 0 or config.inset
    local fixed = config.margin + bottomInset + config.gap * math.max(0, #order - 1)
    for _, id in ipairs(order) do
        fixed = fixed + cards[id].headerHeight
    end
    return screenWidth, math.max(0, screenHeight - fixed), edgeInset() + config.inset
end

local function measureSidebar(width, available, horizontalInset)
    local heights = getBodyHeights(available, math.max(0, width - horizontalInset))
    for id, height in pairs(heights) do
        if cards[id].def.square then width = math.min(width, height + horizontalInset) end
    end
    return width, heights
end

local function defaultSidebarWidth(screenWidth)
    return math.min(math.max(config.minWidth, screenWidth * config.widthFraction), screenWidth * 0.45)
end

local function updateWidthResize()
    local drag = widthDrag
    local cursorX = GetCursorPosition()
    local desired = drag.startWidth + drag.direction * (cursorX - drag.cursorX) / drag.scale
    local width = math.max(drag.minimum, math.min(drag.maximum, desired))
    if width == drag.width then return end
    drag.width = width
    hud:Layout()
end

function hud:StartSidebarWidthResize(cursorX)
    if resizeDrag or widthDrag or state.collapsed or InCombatLockdown() then return end
    local screenWidth = UIParent:GetWidth()
    local maximum = screenWidth * 0.45
    local width = sidebar:GetWidth()
    widthDrag = { cursorX = cursorX or GetCursorPosition(), scale = sidebar:GetEffectiveScale(),
        direction = config.side == "RIGHT" and -1 or 1, startWidth = width, width = width,
        minimum = math.min(config.minWidth, maximum, width), maximum = maximum,
        referenceWidth = state.sidebarReferenceWidth or defaultSidebarWidth(screenWidth),
        offsets = captureResizeOffsets() }
    sidebar:SetScript("OnUpdate", updateWidthResize)
    updateWidthResize()
end

function hud:StopSidebarWidthResize(commit)
    local drag = widthDrag
    if not drag then return end
    if commit and not InCombatLockdown() then
        updateWidthResize()
        if drag.width ~= drag.startWidth then
            state.sidebarWidth = drag.width
            state.sidebarReferenceWidth = drag.referenceWidth
            state.resizeOffsets = captureResizeOffsets()
        end
    end
    widthDrag = nil
    sidebar:SetScript("OnUpdate", nil)
    if drag.width ~= drag.startWidth then self:Layout() end
end

function hud:Layout()
    if not sidebar then return end
    stopResize(false)
    if InCombatLockdown() then
        pendingLayout = true
        return
    end
    pendingLayout = false
    local side = config.side == "RIGHT" and "RIGHT" or "LEFT"
    local top, bottom = "TOP" .. side, "BOTTOM" .. side
    rail:ClearAllPoints()
    rail:SetPoint(top, UIParent, top)
    rail:SetPoint(bottom, UIParent, bottom)
    rail:SetWidth(config.railWidth / rail:GetEffectiveScale())
    -- Before measuring: the headers take their height out of the space the sections share.
    for _, id in ipairs(order) do
        local card = cards[id]
        if card.header then
            card.headerHeight = hud:HeaderHeight()
            card.header:SetHeight(card.headerHeight)
        end
    end
    local screenWidth, available, horizontalInset = sidebarSpace()
    local preferredWidth = math.min(state.sidebarReferenceWidth or defaultSidebarWidth(screenWidth), screenWidth * 0.45)
    local referenceWidth, heights = measureSidebar(preferredWidth, available, horizontalInset)
    local savedWidth = type(state.sidebarWidth) == "number" and state.sidebarWidth
    local width = widthDrag and widthDrag.width
        or math.min(math.max(math.min(config.minWidth, referenceWidth), savedWidth or referenceWidth), screenWidth * 0.45)
    local resizeOffsets = widthDrag and widthDrag.offsets or state.resizeOffsets
    local remaining = applyResizeOffsets(heights, math.max(0, referenceWidth - horizontalInset),
        math.max(0, width - horizontalInset), resizeOffsets)
    remaining = absorbSpace(heights, remaining + redistributeCollapsedSpace(heights))
    sidebar:ClearAllPoints()
    sidebar:SetPoint(top, UIParent, top)
    sidebar:SetPoint(bottom, UIParent, bottom)
    sidebar:SetWidth(width)
    local offset = config.margin
    -- The footer is the run of headerless rows at the end.
    local first, footerHeight = #order + 1, 0
    while first > 1 and cards[order[first - 1]].def.headerless do
        first = first - 1
        footerHeight = footerHeight + (heights[order[first]] or 0) + (first < #order and config.gap or 0)
    end
    for index, id in ipairs(order) do
        local card = cards[id]
        local height = heights[id] or 0
        local visible = not state.collapsed and (card.def.headerless or not state.widgets[id]) and height > 0
        -- The footer stays on the bottom of the screen, even when the sections above leave room.
        if index == first then
            offset = math.max(offset + remaining, UIParent:GetHeight() - footerHeight)
        end
        card.y, card.height = -offset, height
        positionCard(card, card.y, card.headerHeight + height)
        card.body:SetShown(visible)
        if card.header then sizeHeaderText(card.header) end
        if card.def.layout then card.def.layout(card, visible) end
        offset = offset + card.headerHeight + height + config.gap
    end
    sidebar:SetShown(not state.collapsed)
end

function hud:RequestLayout()
    if self.layoutScheduled then return end
    self.layoutScheduled = true
    C_Timer.After(0, function()
        self.layoutScheduled = false
        self:Layout()
    end)
end

-- Redraws one section where it sits, for changes that cannot move or resize anything else.
function hud:RequestWidgetLayout(id)
    local card = cards[id]
    if not card or card.layoutScheduled then return end
    card.layoutScheduled = true
    C_Timer.After(0, function()
        card.layoutScheduled = false
        self:OutOfCombat("widget:" .. id, function() card.def.layout(card, card.body:IsShown()) end)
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
    hud:StopSidebarWidthResize(false)
    hud:Layout()
end

-- The loaded sections, top to bottom.
function hud:Sections()
    local list = {}
    for _, id in ipairs(order) do list[#list + 1] = cards[id] end
    return list
end

function hud:Section(id)
    return cards[id]
end

function hud:ToggleSidebar()
    toggleSidebar()
end

function hud:IsSidebarHidden()
    return state.collapsed
end

local function setup()
    MuffinHudState = type(MuffinHudState) == "table" and MuffinHudState or {}
    state = MuffinHudState
    state.widgets = type(state.widgets) == "table" and state.widgets or {}
    state.resizeOffsets = type(state.resizeOffsets) == "table" and state.resizeOffsets or {}
    state.disabled = type(state.disabled) == "table" and state.disabled or {}
    hud.state = state
    if type(state.sidebarReferenceWidth) ~= "number" then
        state.sidebarReferenceWidth = type(state.sidebarWidth) == "number" and state.sidebarWidth or nil
    end
    if state.collapsed == nil then state.collapsed = false end
    hud.defaultSide = config.side
    if state.side == "LEFT" or state.side == "RIGHT" then config.side = state.side end
    -- Widgets hold on to config.theme, so the scheme is copied into it before anything is drawn.
    for name, color in pairs(config.schemes[state.colorScheme] or config.schemes[config.defaultScheme]) do
        theme[name] = color
    end
    sidebar = CreateFrame("Frame", "MuffinHudSidebar", UIParent)
    -- Takes every click on the column, so one between two controls does not reach the game world. With
    -- an item on the cursor that would drop, or destroy, the item.
    sidebar:EnableMouse(true)
    paint(hud:Tint(sidebar, theme.column), theme.columnArt)
    rail = CreateFrame("Button", "MuffinHudRail", UIParent)
    rail:SetFrameLevel(sidebar:GetFrameLevel() + 1)
    hud:Tint(rail, theme.rail):SetAllPoints()
    rail:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    rail:GetHighlightTexture():SetVertexColor(unpack(theme.accent))
    rail:SetScript("OnClick", toggleSidebar)
    for _, id in ipairs(config.order) do
        local definition = registry[id]
        if definition and not cards[id] and (not state.disabled[id] or definition.loadsWhenDisabled) then
            local card = makeCard(id, definition)
            cards[id] = card
            local aboveID = order[#order]
            if card.header then
                if not definition.square and aboveID and cards[aboveID].header then
                    card.resizeAbove = aboveID
                end
                -- The game's own drag starts late, so watch the cursor from the moment the button goes down.
                local function watchDrag(header)
                    local _, cursorY = GetCursorPosition()
                    if math.abs(cursorY - header.resizeCursorY) < dragThreshold then return end
                    header.dragged = true
                    header:SetScript("OnUpdate", nil)
                    startResize(id)
                end
                card.header:SetScript("OnMouseDown", function(header, button)
                    if button ~= "LeftButton" then return end
                    local _, cursorY = GetCursorPosition()
                    header.dragged = false
                    header.resizeCursorY = cursorY
                    if card.resizeAbove then header:SetScript("OnUpdate", watchDrag) end
                end)
                card.header:SetScript("OnMouseUp", function(header, button)
                    if button ~= "LeftButton" then return end
                    header:SetScript("OnUpdate", nil)
                    header.resizeCursorY = nil
                    stopResize(true)
                end)
            end
            order[#order + 1] = id
            definition.create(card, config.widgets[id] or {})
        end
    end
    hud:Layout()
    UIParent:HookScript("OnSizeChanged", function()
        hud:StopSidebarWidthResize(false)
        hud:RequestLayout()
    end)
    if EditModeManagerFrame and EditModeManagerFrame.ApplyLayouts then
        hooksecurefunc(EditModeManagerFrame, "ApplyLayouts", function() hud:RequestLayout() end)
    end
    SLASH_MUFFINHUD1 = "/muffinhud"
    SlashCmdList.MUFFINHUD = toggleSidebar
    hud:SaveProfile()
    -- Last, so a problem with the settings page cannot stop the sidebar from loading.
    hud:SetupSettings(state)
    for _, id in ipairs(config.order) do
        local definition = registry[id]
        if definition and definition.settings then hud:AddWidgetSettings(id, definition, state) end
    end
end

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:RegisterEvent("UI_SCALE_CHANGED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        setup()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if stopResize(false) then pendingLayout = true end
        hud:StopSidebarWidthResize(false)
    elseif event == "PLAYER_REGEN_ENABLED" then
        local jobs = pending
        pending = {}
        for _, job in pairs(jobs) do job() end
        if pendingLayout then hud:Layout() end
    else
        hud:StopSidebarWidthResize(false)
        hud:RequestLayout()
    end
end)
