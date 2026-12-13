local _, hud = ...
local theme = hud.config.theme
local questLog = C_QuestLog
local isSecret = issecretvalue or function() return false end
local events = {
    "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "QUEST_LOG_UPDATE",
    "QUEST_WATCH_LIST_CHANGED", "QUEST_WATCH_UPDATE", "QUEST_DATA_LOAD_RESULT",
}

local function valueOfType(value, expected)
    if not isSecret(value) and type(value) == expected then return value end
end

local function questTitleColor(questID)
    if questLog.GetQuestDifficultyLevel and GetQuestDifficultyColor then
        local level = valueOfType(questLog.GetQuestDifficultyLevel(questID), "number")
        local color = level and level > 0 and valueOfType(GetQuestDifficultyColor(level), "table")
        if color then
            local r = valueOfType(color.r, "number")
            local g = valueOfType(color.g, "number")
            local b = valueOfType(color.b, "number")
            if r and g and b then return r, g, b, 1 end
        end
    end
    return unpack(theme.text)
end

local function questDetails(questID, accent)
    if (questLog.ReadyForTurnIn and valueOfType(questLog.ReadyForTurnIn(questID), "boolean"))
        or (questLog.IsComplete and valueOfType(questLog.IsComplete(questID), "boolean")) then
        return accent:WrapTextInColorCode("Ready to turn in")
    end
    local lines = {}
    local objectives = valueOfType(questLog.GetQuestObjectives(questID), "table") or {}
    for _, objective in ipairs(objectives) do
        local text = valueOfType(objective.text, "string")
        if text and text ~= "" then
            -- Right-justified lines carry their dash at the end.
            local line = hud:IsRight() and (text .. " -") or ("- " .. text)
            if valueOfType(objective.finished, "boolean") then line = accent:WrapTextInColorCode(line) end
            lines[#lines + 1] = line
        end
    end
    if #lines > 0 then return table.concat(lines, "\n") end

    -- Some quests supply a summary instead of individual objectives.
    if GetQuestLogQuestText and not (WorldMapFrame and WorldMapFrame:IsShown()) then
        local index = valueOfType(questLog.GetLogIndexForQuestID(questID), "number")
        if index then
            local _, summary = GetQuestLogQuestText(index)
            return valueOfType(summary, "string") or ""
        end
    end
    return ""
end

local function openQuest(row)
    if QuestMapFrame_OpenToQuestDetails then QuestMapFrame_OpenToQuestDetails(row.questID) end
end

local function makeRow(canvas, fontSize)
    local row = CreateFrame("Button", nil, canvas)
    row:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
    row:SetScript("OnClick", openQuest)

    row.title = hud:Label(row, "")
    row.title:SetPoint("TOPLEFT", 5, -5)
    row.details = hud:Label(row, "", true)
    row.details:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -2)
    for _, label in ipairs({ row.title, row.details }) do
        hud:UseBodyFont(label, fontSize)
        label:SetWordWrap(true)
        label:SetSpacing(2)
    end
    local divider = hud:Tint(row, theme.border, "BORDER")
    divider:SetPoint("BOTTOMLEFT", 5, 0)
    divider:SetPoint("BOTTOMRIGHT", -5, 0)
    divider:SetHeight(1)
    return row
end

local function setScroll(scroll, position)
    local range = scroll:GetVerticalScrollRange()
    scroll:SetVerticalScroll(math.max(0, math.min(range, position)))
end

local function refresh(card)
    local scroll, canvas = card.scroll, card.canvas
    local width = scroll:GetWidth()
    if width <= 12 then return end
    canvas:SetWidth(width)
    local onRight = hud:IsRight()
    local justify = onRight and "RIGHT" or "LEFT"
    card.empty:ClearAllPoints()
    card.empty:SetPoint(onRight and "TOPRIGHT" or "TOPLEFT", onRight and -9 or 9, -8)
    local count = valueOfType(questLog.GetNumQuestWatches(), "number") or 0
    local rowCount, y = 0, 0
    for index = 1, count do
        local questID = valueOfType(questLog.GetQuestIDForQuestWatchIndex(index), "number")
        local title = questID and valueOfType(questLog.GetTitleForQuestID(questID), "string")
        if title and title ~= "" then
            rowCount = rowCount + 1
            local row = card.rows[rowCount] or makeRow(canvas, card.fontSize)
            card.rows[rowCount] = row
            row.questID = questID
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", canvas, "TOPLEFT", 0, -y)
            row:SetWidth(width)
            row.title:SetWidth(width - 10)
            row.details:SetWidth(width - 10)
            row.title:SetJustifyH(justify)
            row.details:SetJustifyH(justify)
            -- Unchanged text can keep its old alignment after a side switch, so set it from empty.
            row.title:SetText("")
            row.details:SetText("")
            row.title:SetText(title)
            row.title:SetTextColor(questTitleColor(questID))
            local details = questDetails(questID, card.accent)
            row.details:SetText(details)
            row.details:SetShown(details ~= "")
            local height = 11 + row.title:GetStringHeight()
            if details ~= "" then height = height + 2 + row.details:GetStringHeight() end
            row:SetHeight(height)
            row:Show()
            y = y + height
        end
    end
    for index = rowCount + 1, #card.rows do card.rows[index]:Hide() end
    card.empty:SetShown(rowCount == 0)
    card.empty:SetText(count == 0 and "No tracked quests" or "Loading tracked quests")
    canvas:SetHeight(math.max(1, y))
    scroll:UpdateScrollChildRect()
    setScroll(scroll, scroll:GetVerticalScroll())
end

local function create(card, options)
    if not questLog or not questLog.GetQuestIDForQuestWatchIndex then
        hud:Hint(card.body, "Tracked quest data unavailable")
        return
    end

    local tracker = ObjectiveTrackerFrame
    if tracker then
        card.stock = tracker
        card.hidden = CreateFrame("Frame", nil, UIParent)
        card.hidden:Hide()
        tracker:SetParent(card.hidden)
        hud:WatchNativeParent(tracker, card.hidden)
    end

    local scroll = CreateFrame("ScrollFrame", nil, card.body)
    scroll:SetPoint("TOPLEFT", 4, -2)
    scroll:SetPoint("BOTTOMRIGHT", -4, 3)
    local canvas = CreateFrame("Frame", nil, scroll)
    canvas:SetSize(1, 1)
    scroll:SetScrollChild(canvas)
    scroll:EnableMouse(true)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        setScroll(self, self:GetVerticalScroll() - delta * 40)
    end)

    card.scroll, card.canvas, card.rows = scroll, canvas, {}
    card.fontSize = options.fontSize
    card.accent = CreateColor(unpack(theme.accent))
    card.empty = hud:Label(card.body, "", true)
    hud:UseBodyFont(card.empty, card.fontSize)
    local listener = CreateFrame("Frame")
    local scheduled
    for _, event in ipairs(events) do listener:RegisterEvent(event) end
    listener:SetScript("OnEvent", function()
        if scheduled then return end
        scheduled = true
        C_Timer.After(0, function()
            scheduled = false
            if card.body:IsVisible() then refresh(card) end
        end)
    end)
end

local function layout(card, visible)
    if card.stock and card.stock:GetParent() ~= card.hidden then card.stock:SetParent(card.hidden) end
    if visible and card.scroll then refresh(card) end
end

hud:Register("objectives", {
    title = "Objectives",
    minBodyHeight = function(_, options)
        -- Scroll insets (5), quest row padding (11), and title-to-objective gap (2).
        return 18 + 2 * (options.fontSize or hud.config.fontSize)
    end,
    create = create,
    layout = layout,
})
