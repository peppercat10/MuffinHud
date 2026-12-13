local _, hud = ...
local theme = hud.config.theme
local inset = 6
-- A scheme with game art frames the bar like its sections, which needs a little more height. The
-- scheme is only known once the addon has loaded.
local function framed() return theme.edgeArt ~= nil end
local function barHeight() return framed() and 18 or 14 end
local function edgeWidth() return framed() and 3 or 1 end
-- The game's colors for earned and rested experience.
local earnedColor, restedColor = { 0.58, 0, 0.55, 1 }, { 0, 0.39, 0.88, 0.55 }
-- Faded out while this bar stands in for them. The reputation bar shares them.
local stockBars = { "StatusTrackingBarManager", "MainStatusTrackingBarContainer",
    "SecondaryStatusTrackingBarContainer", "MainMenuExpBar" }

-- Whether there is experience to show: not at the level cap, nor with experience turned off.
local function applies()
    if IsXPUserDisabled and IsXPUserDisabled() then return false end
    if IsPlayerAtEffectiveMaxLevel and IsPlayerAtEffectiveMaxLevel() then return false end
    return UnitXPMax("player") > 0
end

local function fadeStockBars(faded)
    for _, name in ipairs(stockBars) do
        local bar = _G[name]
        if bar then bar:SetAlpha(faded and 0 or 1) end
    end
end

local function update(card)
    local shown = applies()
    if shown ~= card.shown then
        -- Reaching the level cap hands the spot back to the game's bars.
        if card.shown then fadeStockBars(false) end
        card.shown = shown
        hud:RequestLayout()
    end
    if not shown then return end
    fadeStockBars(true)
    local current, total = UnitXP("player"), UnitXPMax("player")
    local rested = GetXPExhaustion() or 0
    for _, bar in ipairs({ card.earned, card.rested }) do bar:SetMinMaxValues(0, total) end
    card.earned:SetValue(current)
    -- Rested experience shows as a paler stretch ahead of what is earned.
    card.rested:SetValue(rested > 0 and math.min(total, current + rested) or 0)
    card.text:SetFormattedText("Level %d   %d%%", UnitLevel("player"), math.floor(current / total * 100))
end

local function showTooltip(bar)
    local current, total, rested = UnitXP("player"), UnitXPMax("player"), GetXPExhaustion()
    GameTooltip:SetOwner(bar, "ANCHOR_TOP")
    GameTooltip:SetText("Experience")
    GameTooltip:AddLine(current .. " / " .. total .. " (" .. (total - current) .. " to go)", 1, 1, 1)
    if rested then GameTooltip:AddLine("Rested: " .. rested, 0, 0.6, 1) end
    GameTooltip:Show()
end

local function makeBar(parent, color, level)
    local bar = CreateFrame("StatusBar", nil, parent)
    -- The game's own shaded bar, or a flat one for the flat schemes.
    bar:SetStatusBarTexture(framed() and "Interface\\TargetingFrame\\UI-StatusBar" or "Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(unpack(color))
    bar:SetPoint("TOPLEFT", edgeWidth(), -edgeWidth())
    bar:SetPoint("BOTTOMRIGHT", -edgeWidth(), edgeWidth())
    bar:SetFrameLevel(parent:GetFrameLevel() + level)
    return bar
end

local function create(card)
    local frame = CreateFrame("Frame", nil, card.body)
    frame:SetPoint("TOPLEFT", inset, 0)
    frame:SetPoint("BOTTOMRIGHT", -inset, 0)
    if framed() then
        local background = hud:Tint(frame, theme.column)
        background:SetPoint("TOPLEFT", 2, -2)
        background:SetPoint("BOTTOMRIGHT", -2, 2)
    else
        hud:Tint(frame, theme.border):SetAllPoints()
        local background = hud:Tint(frame, theme.panel, "BORDER")
        background:SetPoint("TOPLEFT", 1, -1)
        background:SetPoint("BOTTOMRIGHT", -1, 1)
    end
    card.rested = makeBar(frame, restedColor, 1)
    card.earned = makeBar(frame, earnedColor, 2)
    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(frame:GetFrameLevel() + 3)
    if framed() then
        -- The same stone and gold edge as the sections have.
        local edge = CreateFrame("Frame", nil, overlay, "BackdropTemplate")
        edge:SetAllPoints()
        edge:SetFrameLevel(overlay:GetFrameLevel())
        edge:SetBackdrop({ edgeFile = theme.edgeArt, edgeSize = 12 })
        edge:SetBackdropBorderColor(unpack(theme.border))
    end
    -- Above the edge.
    local words = CreateFrame("Frame", nil, overlay)
    words:SetAllPoints()
    words:SetFrameLevel(overlay:GetFrameLevel() + 1)
    card.text = hud:Label(words, "")
    card.text:SetPoint("CENTER")
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", showTooltip)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local events = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION",
        "ENABLE_XP_GAIN", "DISABLE_XP_GAIN", "UPDATE_FACTION" }) do
        events:RegisterEvent(event)
    end
    events:SetScript("OnEvent", function() update(card) end)
    update(card)
end

-- A second footer row, above the micro menu: no header of its own.
hud:Register("xp", {
    title = "Experience",
    headerless = true,
    bodyHeight = function() return applies() and barHeight() or 0 end,
    create = create,
    layout = function(card) update(card) end,
    -- Gives it an Enabled checkbox in the settings. Turned off, the stock bar is left alone.
    settings = function() end,
})
