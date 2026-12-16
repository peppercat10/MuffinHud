local _, hud = ...
local theme = hud.config.theme
local inputInset, lineSpacing = 24, 2
local smallestTab, largestTab, defaultTab = 8, 18, 10 -- 10 is the size of the tab labels' stock font.
local smallestFont, largestFont = 8, 24
local isSecret = issecretvalue or function() return false end
local tabs = {
    { key = "general", name = "General" },
    { key = "whispers", name = "Whispers" },
    { key = "guild", name = "Guild" },
    { key = "trade", name = "Trade/LFG" },
}
local whispers = {
    WHISPER = true, WHISPER_INFORM = true, BN_WHISPER = true, BN_WHISPER_INFORM = true,
    -- Replies the game sends in place of a whisper.
    AFK = true, DND = true, IGNORED = true, BN_WHISPER_PLAYER_OFFLINE = true,
}
local guild = { GUILD = true, OFFICER = true }

local function saved(key, default, smallest, largest)
    local size = hud.state and hud.state[key]
    if type(size) ~= "number" then return default end
    return math.max(smallest, math.min(largest, size))
end

-- The tab size sets the tab label's font, and the tab's height follows it.
local function tabSize()
    return saved("chatTabSize", defaultTab, smallestTab, largestTab)
end

local function tabHeight()
    return tabSize() + 12
end

local function defaultFontSize()
    local options = hud.config.widgets.chat
    return options and options.fontSize or hud.config.fontSize
end

local function fontSize()
    return saved("chatFontSize", defaultFontSize(), smallestFont, largestFont)
end

local function safeString(value)
    if not isSecret(value) and type(value) == "string" then return value end
end

local function messageType(id, event)
    event = safeString(event)
    if event and event:sub(1, 9) == "CHAT_MSG_" then return event:sub(10) end
    if isSecret(id) or not id then return end
    for key, info in pairs(ChatTypeInfo or {}) do
        if type(info) == "table" and info.id == id then return key end
    end
end

local function isTradeChannel(args)
    if not args then return false end
    local name = safeString(args[9]) or safeString(args[4]) or ""
    name = name:lower():gsub("^%d+%.%s*", "")
    return name:match("^trade") ~= nil or name:find("lookingforgroup", 1, true) ~= nil
        or name:find("looking for group", 1, true) ~= nil or name == "lfg"
end

local function setTabStyle(view, selected)
    view.strip:SetShown(selected or view.unread)
    view.strip:SetHeight(selected and 3 or 1) -- Unread tabs keep a thin line, so only the selected one is heavy.
    view.button.label:SetTextColor(unpack((selected or view.unread) and theme.accent or theme.muted))
    view.background:SetShown(selected)
end

local function selectTab(card, key)
    card.selected = key
    for tab, view in pairs(card.views) do
        local selected = tab == key
        if selected then view.unread = false end
        view.messages:SetShown(selected)
        setTabStyle(view, selected)
    end
end

local function hyperlinkTemplate()
    if not C_XMLUtil or not C_XMLUtil.GetTemplateInfo then return end
    local template = "InlineHyperlinkFrameTemplate"
    local ok, info = pcall(C_XMLUtil.GetTemplateInfo, template)
    if ok and info then return template end
end

local function makeLineView(card, tab, index, options)
    local template = hyperlinkTemplate()
    local messages = CreateFrame("ScrollingMessageFrame", nil, card.body, template)
    messages:SetPoint("BOTTOMRIGHT", -8, inputInset)
    messages:SetJustifyH("LEFT")
    messages:SetIndentedWordWrap(true)
    messages:SetSpacing(lineSpacing)
    messages:SetMaxLines(options.history)
    messages:SetFading(false)
    messages:SetHyperlinksEnabled(true)
    messages:EnableMouse(true)
    messages:EnableMouseWheel(true)
    messages:SetScript("OnMouseWheel", function(self, delta)
        if delta > 0 then self:ScrollUp() else self:ScrollDown() end
    end)
    if not template then
        messages:SetScript("OnHyperlinkClick", function(_, link, text, button)
            SetItemRef(link, text, button, ChatFrame1)
        end)
    end
    local button = hud:Button(card.body, tab.name, function() selectTab(card, tab.key) end)
    local strip = hud:Tint(button, theme.accent, "ARTWORK")
    strip:SetPoint("BOTTOMLEFT", 2, 0)
    strip:SetPoint("BOTTOMRIGHT", -2, 0)
    strip:SetHeight(1)
    local r, g, b = unpack(theme.accent)
    local background = hud:Tint(button, { r, g, b, 0.24 })
    background:SetAllPoints()
    card.views[tab.key] = { messages = messages, button = button, strip = strip, background = background, index = index }
end

-- Keeps the game's edit box over the widget's input row. The game re-anchors it, so this runs again after that.
local function dockEditBox(card, box)
    if box.muffinDocking then return end
    box.muffinDocking = true
    box:ClearAllPoints()
    box:SetPoint("BOTTOMLEFT", card.body, "BOTTOMLEFT", 5, 1)
    box:SetPoint("BOTTOMRIGHT", card.body, "BOTTOMRIGHT", -5, 1)
    box:SetHeight(inputInset - 2)
    box.muffinDocking = false
end

local function skinEditBox(box)
    local name = box:GetName()
    for _, part in ipairs({ "Left", "Right", "Mid", "FocusLeft", "FocusRight", "FocusMid" }) do
        local texture = name and _G[name .. part]
        if texture then texture:SetAlpha(0) end
    end
    for _, key in ipairs({ "focusLeft", "focusRight", "focusMid" }) do
        if box[key] then box[key]:SetAlpha(0) end
    end
    hud:Tint(box, theme.border):SetAllPoints()
    local background = hud:Tint(box, theme.header, "BORDER")
    background:SetPoint("TOPLEFT", 1, -1)
    background:SetPoint("BOTTOMRIGHT", -1, 1)
end

local function adoptEditBox(card, box)
    card.editBoxes[box] = true
    -- The game still owns typing, channel selection, sending and slash commands.
    if box:GetParent() ~= UIParent then box:SetParent(UIParent) end
    skinEditBox(box)
    dockEditBox(card, box)
    -- A frame later, once the game has set all its points. Moving the box back between two of them
    -- would leave it anchored to both the sidebar and the chat frame, which the game refuses.
    local pending
    hooksecurefunc(box, "SetPoint", function()
        if box.muffinDocking or pending then return end
        pending = true
        C_Timer.After(0, function()
            pending = false
            dockEditBox(card, box)
        end)
    end)
    -- The "im" chat style leaves an idle box shown, so only show it while it has focus.
    box:HookScript("OnShow", function(self)
        if not self:HasFocus() then self:SetAlpha(0) end
    end)
    box:HookScript("OnEditFocusGained", function(self)
        hud:OpenWidget("chat")
        self:SetFrameStrata("DIALOG")
        self:SetAlpha(1)
        -- The prompt under the box would show through it. Faded, so that it stays where it is.
        card.input:SetAlpha(0)
    end)
    box:HookScript("OnEditFocusLost", function(self)
        self:SetAlpha(0)
        card.input:SetAlpha(1)
    end)
    if not box:HasFocus() then box:SetAlpha(0) end
end

local function create(card, options)
    if not ChatFrame1 then
        hud:Hint(card.body, "Chat unavailable")
        return
    end
    -- In "popout" mode the main chat frame drops whispers. The Whispers tab replaces the pop-up windows.
    local setCVar = (C_CVar and C_CVar.SetCVar) or SetCVar
    if setCVar then setCVar("whisperMode", "inline") end
    card.views, card.editBoxes = {}, {}
    -- A scheme whose sections are clear may still shade the chat.
    if theme.chat then hud:Tint(card.body, theme.chat):SetAllPoints() end
    for i, tab in ipairs(tabs) do makeLineView(card, tab, i, options) end
    selectTab(card, "general")
    local input = hud:Button(card.body, "Enter to chat", function()
        local open = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
        if open then open("", ChatFrame1) end
    end)
    input:SetPoint("BOTTOMLEFT", 5, 1)
    input:SetPoint("BOTTOMRIGHT", -5, 1)
    input:SetHeight(21)
    card.input = input
    -- A controller opens chat with the game's own command. Opening it from here would count as the
    -- addon's doing and be blocked. Afterwards the controller returns to the tab being read.
    input.muffinBinding = "OPENCHAT"
    input.muffinReturn = function() return card.views[card.selected].button end
    hud:Tint(input, theme.header):SetAllPoints()
    local seen, ring, cursor = {}, {}, 1
    local function firstCopy(source, args)
        local id = args and args[11]
        if not isSecret(id) and type(id) == "number" and id > 0 then
            if seen[id] then return false end
            if ring[cursor] then seen[ring[cursor]] = nil end
            ring[cursor], seen[id] = id, true
            cursor = cursor % 1024 + 1
            return true
        end
        return source == ChatFrame1
    end
    local function add(view, text, red, green, blue, id, access, kind, event, args, notify)
        local ok = pcall(view.messages.AddMessage, view.messages, text, red, green, blue, id, access, kind, event, args)
        if ok and notify then
            view.unread = true
            setTabStyle(view, false)
        end
    end
    local function capture(source, text, red, green, blue, id, access, kind, event, args)
        if source == COMBATLOG or (not isSecret(text) and type(text) ~= "string") then return end
        if isSecret(args) or type(args) ~= "table" or (canaccesstable and not canaccesstable(args)) then args = nil end
        if not firstCopy(source, args) then return end
        local chatType = messageType(id, event)
        local destination
        if whispers[chatType] then destination = "whispers"
        elseif guild[chatType] then destination = "guild"
        elseif chatType == "CHANNEL" and isTradeChannel(args) then destination = "trade" end
        if destination ~= "trade" then
            add(card.views.general, text, red, green, blue, id, access, kind, event, args, false)
        end
        if destination then
            add(card.views[destination], text, red, green, blue, id, access, kind, event, args,
                card.selected ~= destination and chatType ~= "WHISPER_INFORM" and chatType ~= "BN_WHISPER_INFORM")
        end
    end
    local hidden = CreateFrame("Frame", nil, UIParent)
    hidden:Hide()
    local adopted = {}
    local function tuckWindow(source)
        local name = source:GetName()
        local function tuck(frame)
            if frame then frame:SetParent(hidden) end
        end
        tuck(source)
        if name then
            tuck(_G[name .. "Tab"])
            tuck(_G[name .. "ButtonFrame"])
        end
    end
    local function adopt(source)
        if not source or not source.AddMessage then return end
        -- The game reuses whisper windows and can bring a hidden one back.
        if adopted[source] then return tuckWindow(source) end
        adopted[source] = true
        local name = source:GetName()
        local box = source.editBox or (name and _G[name .. "EditBox"])
        if box and not card.editBoxes[box] then adoptEditBox(card, box) end
        hooksecurefunc(source, "AddMessage", capture)
        for _, nameOfMethod in ipairs({ "TransformMessages", "RemoveMessagesByPredicate" }) do
            if source[nameOfMethod] then
                local method = nameOfMethod
                hooksecurefunc(source, method, function(_, ...)
                    for _, view in pairs(card.views) do
                        local update = view.messages[method]
                        if update then pcall(update, view.messages, ...) end
                    end
                end)
            end
        end
        tuckWindow(source)
    end
    local function adoptAll()
        -- Temporary whisper windows are numbered past NUM_CHAT_WINDOWS; CHAT_FRAMES lists them.
        for _, name in ipairs(CHAT_FRAMES or {}) do adopt(_G[name]) end
        for index = 1, NUM_CHAT_WINDOWS or 10 do adopt(_G["ChatFrame" .. index]) end
        hud:RequestLayout()
    end
    for _, name in ipairs({ "GeneralDockManager", "ChatFrameMenuButton", "ChatFrameChannelButton",
        "QuickJoinToastButton", "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton" }) do
        if _G[name] then _G[name]:SetParent(hidden) end
    end
    if ChatFrame1.GetNumMessages and ChatFrame1.GetMessageInfo then
        local count = ChatFrame1:GetNumMessages()
        for i = math.max(1, count - options.history + 1), count do
            local ok, text, red, green, blue, id, access, kind, event, args = pcall(ChatFrame1.GetMessageInfo, ChatFrame1, i)
            if ok then capture(ChatFrame1, text, red, green, blue, id, access, kind, event, args) end
        end
    end
    adoptAll()
    -- Adopt a new window at once: the game writes the whisper into it right after opening it.
    if ChatFrameUtil and ChatFrameUtil.OpenTemporaryWindow then
        hooksecurefunc(ChatFrameUtil, "OpenTemporaryWindow", adoptAll)
    end
    if FCF_OpenTemporaryWindow then hooksecurefunc("FCF_OpenTemporaryWindow", adoptAll) end
end

local function applySizes(card)
    local text, tab, height = fontSize(), tabSize(), tabHeight()
    for _, view in pairs(card.views) do
        if view.fontSize ~= text then
            hud:UseBodyFont(view.messages, text)
            view.fontSize = text
        end
        local font, _, flags = view.button.label:GetFont()
        if font then view.button.label:SetFont(font, tab, flags) end
        view.button:SetHeight(height)
        view.messages:SetPoint("TOPLEFT", 8, -(height + 4))
    end
end

local function layout(card, visible)
    if not card.views or not visible then return end
    applySizes(card)
    local width = (card.body:GetWidth() - 12) / #tabs
    for _, view in pairs(card.views) do
        view.button:ClearAllPoints()
        view.button:SetPoint("TOPLEFT", card.body, "TOPLEFT", 6 + (view.index - 1) * width, 0)
        view.button:SetWidth(width)
    end
    for box in pairs(card.editBoxes) do dockEditBox(card, box) end
end

hud:Register("chat", {
    title = "Chat",
    minBodyHeight = function()
        -- The tab row, the input row and three lines of messages.
        return tabHeight() + 4 + inputInset + 3 * (fontSize() + lineSpacing)
    end,
    settings = function(page, state)
        local function add(key, name, default, smallest, largest, get)
            hud:AddSettingSlider(page, key, name, default, smallest, largest, get, function(size)
                state[key] = size
                hud:Layout()
            end)
        end
        add("chatTabSize", "Tab size", defaultTab, smallestTab, largestTab, tabSize)
        add("chatFontSize", "Chat font size", defaultFontSize(), smallestFont, largestFont, fontSize)
    end,
    create = create,
    layout = layout,
})
