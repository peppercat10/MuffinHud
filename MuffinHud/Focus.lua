local _, hud = ...

-- /FocusMuffinHud, the macro that runs it, and controller focus for the column. With Blizzard's
-- Gamepad UI on, the D-pad and face buttons are borrowed as override bindings while the column has
-- focus. The column is never handed to Blizzard's own focus code, which gets blocked once an addon
-- frame is in it.
local macroName, macroIcon, macroBody = "MuffinHud", "INV_Misc_Food_10", "/FocusMuffinHud"
-- A bumper press moves a header one step. Held past the delay, the header then travels at this speed.
local headerStep, headerDelay, headerSpeed = 10, 0.35, 260
local focused, current, highlight, proxy, keys, windowsHadFocus, holding
-- The section being moved around in, or nil while moving between headers.
local inside
-- The header a held bumper is waiting to set travelling.
local waiting
-- Watches for the game to finish with the controller, such as after typing, to take it up again.
local returner
-- Declared early, as resuming after the game is done takes focus again.
local focus
-- The box of shortcuts beside the column.
local hints
-- Set while a vendor, mailbox or trade window is open. windowKeys owns the trigger to the bags.
local windowOpen, windowKeys

local function column()
    return MuffinHudSidebar
end

local function gamepadEnabled()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
end

-- Whether one of Blizzard's own windows holds the controller. Only read.
local function windowFocused()
    local windows = GamepadMode and GamepadMode.FrameControlsManager
    return windows and windows.isUIFocused and true or false
end

local function navigable(frame)
    if frame.muffinNoFocus then return false end
    return frame:IsObjectType("Button") or frame:IsObjectType("EditBox")
        or (frame:HasScript("OnMouseUp") and frame:GetScript("OnMouseUp") ~= nil)
        or (frame:HasScript("OnMouseDown") and frame:GetScript("OnMouseDown") ~= nil)
end

local function item(frame)
    local left, bottom, width, height = frame:GetScaledRect()
    if left and width > 0 and height > 0 then
        return { frame = frame, x = left + width / 2, y = bottom + height / 2, height = height }
    end
end

local function collect(frame, items)
    for _, child in ipairs({ frame:GetChildren() }) do
        if not child:IsForbidden() and child:IsVisible() then
            if navigable(child) then items[#items + 1] = item(child) end
            -- The map's own pins and buttons are left out.
            if child ~= Minimap then collect(child, items) end
        end
    end
end

local function byX(a, b) return a.x < b.x end

-- A section's contents as rows, top to bottom.
local function bodyRows(card)
    local rows = {}
    if not card.body:IsVisible() then return rows end
    local items, row = {}, nil
    collect(card.body, items)
    table.sort(items, function(a, b) return a.y > b.y end)
    for _, entry in ipairs(items) do
        if not row or row.y - entry.y > math.min(row.height, entry.height) / 2 then
            row = { y = entry.y, height = entry.height }
            rows[#rows + 1] = row
        end
        row[#row + 1] = entry
    end
    for _, filled in ipairs(rows) do table.sort(filled, byX) end
    return rows
end

-- The top level: each section's header with its buttons. The footer has no header, so its icons are
-- on this level themselves.
local function headerRows()
    local rows = {}
    for _, card in ipairs(hud:Sections()) do
        if not card.header then
            for _, row in ipairs(bodyRows(card)) do rows[#rows + 1] = row end
        elseif card.header:IsVisible() then
            local row = { item(card.header), header = card.header }
            collect(card.header, row)
            table.sort(row, byX)
            rows[#rows + 1] = row
        end
    end
    return rows
end

-- The section whose header this is.
local function sectionOf(button)
    for _, card in ipairs(hud:Sections()) do
        if button and card.header == button then return card end
    end
end

local function find(rows, button)
    for r, row in ipairs(rows) do
        for i, entry in ipairs(row) do
            if entry.frame == button then return r, i end
        end
    end
end

-- A header row is always entered on the header itself, and left downward to the first item. Between
-- other rows the nearest column is kept.
local function pick(row, from, fromHeader)
    if not row then return end
    if row.header then return row.header end
    if fromHeader or not from then return row[1].frame end
    local best
    for _, entry in ipairs(row) do
        if not best or math.abs(entry.x - from.x) < math.abs(best.x - from.x) then best = entry end
    end
    return best.frame
end

-- Scrolls a list so the selected item is in view. Lists provide muffinReveal(distance down).
local function reveal(button)
    local view = button:GetParent()
    while view and not view.muffinReveal do view = view:GetParent() end
    if not view then return end
    local _, bottom, _, height = button:GetScaledRect()
    local _, viewBottom, _, viewHeight = view:GetScaledRect()
    if not (bottom and viewBottom) then return end
    local above, below = bottom + height - (viewBottom + viewHeight), viewBottom - bottom
    local distance = above > 0.5 and -above or below > 0.5 and below
    if distance then view.muffinReveal(distance / view:GetEffectiveScale()) end
end

-- The bottom face button is the item's main action and the left one the other. That is a left and a
-- right click, unless the item sets muffinConfirm to "RightButton". While the cursor holds something,
-- confirm is a left click again, to put it down.
local function bindClicks(button)
    holding = CursorHasItem()
    -- On a section header, confirm goes into the section and the other button collapses it.
    local header = sectionOf(button) ~= nil
    -- The bumpers move a selected header. Elsewhere they keep their usual job.
    SetOverrideBinding(highlight, true, "PADLSHOULDER", header and "CLICK MuffinHudPadRaise:LeftButton" or nil)
    SetOverrideBinding(highlight, true, "PADRSHOULDER", header and "CLICK MuffinHudPadLower:LeftButton" or nil)
    if header then
        SetOverrideBindingClick(highlight, true, "PAD1", "MuffinHudPadEnter")
        SetOverrideBindingClick(highlight, true, "PAD3", "MuffinHudPadConfirm", "LeftButton")
        return
    end
    -- Some items stand for one of the game's own commands, which confirm then runs.
    if button and button.muffinBinding then
        SetOverrideBinding(highlight, true, "PAD1", button.muffinBinding)
        SetOverrideBinding(highlight, true, "PAD3", button.muffinBinding)
        return
    end
    local main = not holding and button and button.muffinConfirm or "LeftButton"
    SetOverrideBindingClick(highlight, true, "PAD1", "MuffinHudPadConfirm", main)
    SetOverrideBindingClick(highlight, true, "PAD3", "MuffinHudPadConfirm",
        main == "LeftButton" and "RightButton" or "LeftButton")
end

-- Runs a hover script, so tooltips follow the selection as they follow the mouse.
local function hover(button, script)
    local handler = button and button:HasScript(script) and button:GetScript(script)
    if handler then handler(button) end
end

-- The game's picture of a button for the connected controller, or its name where there is none.
local function glyph(pad, name)
    local lookup = InputIconTextureSetUtility and InputIconTextureSetUtility.GetNormalActiveInputIconButtonTexture
    if lookup then
        local found, atlas = pcall(lookup, pad)
        if found and type(atlas) == "string" then return "|A:" .. atlas .. ":22:22|a" end
    end
    return "[" .. name .. "]"
end

-- Says what the buttons do on the selected item, beside the top of the column.
local function showHints(button)
    local lines = {}
    local function line(icons, text) lines[#lines + 1] = icons .. "  " .. text end
    local confirm, other, back = glyph("PAD1", "A"), glyph("PAD3", "X"), glyph("PAD2", "B")
    local section = sectionOf(button)
    if section then
        line(confirm, "Enter section")
        line(other, hud.state.widgets[section.id] and "Expand" or "Collapse")
        -- Nothing sits above the first section for its header to move into.
        if section ~= hud:Sections()[1] then
            line(glyph("PADLSHOULDER", "LB") .. " " .. glyph("PADRSHOULDER", "RB"), "Move header")
        end
    elseif button.muffinBinding then
        line(confirm, "Type a message")
    elseif button.muffinConfirm and not CursorHasItem() then
        -- With a window open the item goes into it, see Widgets/Bags.lua.
        local context = button.card and button.card.context
        line(confirm, context == "merchant" and "Sell item" or context and "Send to window" or "Use item")
        line(other, "Pick up")
    elseif button.muffinConfirm then
        line(confirm, "Put down")
    elseif button.Click then
        line(confirm, "Select")
    end
    line(back, inside and "Back to header" or "Back to game")
    line(glyph("PAD4", "Y"), "Hide")
    if windowOpen then line(glyph("PADLTRIGGER", "LT"), "Back to window") end

    hints.text:SetText(table.concat(lines, "\n"))
    hints:SetSize(hints.text:GetStringWidth() + 32, hints.text:GetStringHeight() + 28)
    hints:ClearAllPoints()
    -- On the side of the column that faces the game.
    if hud:IsRight() then
        hints:SetPoint("TOPRIGHT", column(), "TOPLEFT", -6, -6)
    else
        hints:SetPoint("TOPLEFT", column(), "TOPRIGHT", 6, -6)
    end
    hints:Show()
end

local function selectButton(button)
    if current ~= button then
        hover(current, "OnLeave")
        -- The bumper's release may not arrive once its binding is gone.
        waiting = nil
        hud:StopHeaderMove()
    end
    current = button
    reveal(button)
    -- The confirm buttons click whatever is selected.
    proxy:SetAttribute("clickbutton", not button.muffinBinding and button.Click and button or nil)
    highlight:ClearAllPoints()
    highlight:SetAllPoints(button)
    bindClicks(button)
    showHints(button)
    hover(button, "OnEnter")
end

-- Lands on the first item of the level being moved around in.
local function selectFirst()
    if inside then
        local first = pick(bodyRows(inside)[1])
        if first then
            selectButton(first)
            return
        end
        -- Nothing left in the section, or it was collapsed: back to its header.
        local header = inside.header
        inside = nil
        if header:IsVisible() then
            selectButton(header)
            return
        end
    end
    local first = pick(headerRows()[1])
    if first then selectButton(first) end
end

-- Between headers, movement stops at the ends. Inside a section it wraps around and stays there.
local function move(direction)
    if InCombatLockdown() then return end
    local rows = inside and bodyRows(inside) or headerRows()
    local r, i = find(rows, current)
    if not r then
        selectFirst()
        return
    end
    local row, entry, target = rows[r], rows[r][i], nil
    if direction == "LEFT" or direction == "RIGHT" then
        local column = i + (direction == "LEFT" and -1 or 1)
        if inside then column = (column - 1) % #row + 1 end
        target = row[column] and row[column].frame
    else
        local line = r + (direction == "UP" and -1 or 1)
        if inside then line = (line - 1) % #rows + 1 end
        target = pick(rows[line], entry, row.header ~= nil)
    end
    if target then selectButton(target) end
end

-- Goes from the selected header into its section, opening it first if it is collapsed.
local function enter()
    if InCombatLockdown() then return end
    local card = sectionOf(current)
    if not card then return end
    if not card.body:IsVisible() then card.header:Click() end
    local first = pick(bodyRows(card)[1])
    if first then
        inside = card
        selectButton(first)
    end
end

-- Gives the controller back. Bindings cannot change in combat, so this must run before it starts.
local function release()
    if not focused or InCombatLockdown() then return end
    focused = false
    ClearOverrideBindings(highlight)
    highlight:Hide()
    hints:Hide()
    hover(current, "OnLeave")
    proxy:SetAttribute("clickbutton", nil)
    waiting = nil
    hud:StopHeaderMove()
    current, inside = nil, nil
end

-- Lets go of the controller for a command that needs it, then takes it up again at the item's return
-- point once the game is done: no window holding the controller and nothing being typed into.
local function suspend()
    local card, target = inside, current.muffinReturn
    local baseline = windowsHadFocus
    release()
    if not (card and target) then return end
    returner = returner or CreateFrame("Frame", nil, UIParent)
    local quiet = 0
    returner:SetScript("OnUpdate", function(self, elapsed)
        if InCombatLockdown() or hud:IsSidebarHidden() or focused or not gamepadEnabled() then
            self:Hide()
            return
        end
        local busy = GetCurrentKeyBoardFocus() ~= nil or (windowFocused() and not baseline)
        -- A short quiet spell, so that one window handing over to the next does not count.
        quiet = busy and 0 or quiet + elapsed
        if quiet < 0.2 then return end
        self:Hide()
        if not (card.header:IsVisible() and card.body:IsVisible()) then return end
        focus()
        selectButton(card.header)
        enter()
        local button = target()
        if inside == card and button and button:IsVisible() then selectButton(button) end
    end)
    returner:Show()
end

-- The back button steps out of a section, and from the headers returns to the game with the column
-- still on screen.
local function back()
    if not inside then
        release()
    elseif not InCombatLockdown() then
        local header = inside.header
        inside = nil
        if header:IsVisible() then selectButton(header) else selectFirst() end
    end
end

-- Runs for a bumper both on the press and on the release.
local function bumper(direction)
    return function(_, _, down)
        local card = down and sectionOf(current)
        if card then
            hud:BumpHeader(card.id, direction * headerStep)
            waiting = { id = card.id, speed = direction * headerSpeed, at = GetTime() + headerDelay }
        else
            waiting = nil
            hud:StopHeaderMove()
        end
    end
end

-- Returns to the game and puts the column away. The focus macro brings it back.
local function hide()
    if not focused or InCombatLockdown() then return end
    release()
    if not hud:IsSidebarHidden() then hud:ToggleSidebar() end
end

local function key(name, pad, onClick, clicks)
    local button = CreateFrame("Button", name, UIParent)
    button:RegisterForClicks(clicks or "AnyDown")
    button:SetScript("OnClick", onClick)
    return { pad = pad, name = name }
end

local function build()
    if highlight then return end
    highlight = CreateFrame("Frame", nil, UIParent)
    highlight:SetFrameStrata("TOOLTIP")
    highlight:Hide()
    local accent = hud.config.theme.accent
    for _, edge in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local line = highlight:CreateTexture(nil, "OVERLAY")
        line:SetColorTexture(accent[1], accent[2], accent[3], 1)
        line:SetPoint(edge[1])
        line:SetPoint(edge[2])
        line:SetSize(2, 2)
    end
    -- Only runs while the column has focus.
    highlight:SetScript("OnUpdate", function()
        local window = windowFocused()
        -- A window that takes the controller, say from the footer, gets the buttons back.
        local typing = GetCurrentKeyBoardFocus() ~= nil
        if (window and not windowsHadFocus) or not gamepadEnabled() or typing then
            if current and current.muffinBinding and not InCombatLockdown() then
                suspend()
            else
                release()
            end
            return
        end
        windowsHadFocus = window
        if CursorHasItem() ~= holding and not InCombatLockdown() then
            bindClicks(current)
            if current then showHints(current) end
        end
        if not (current and current:IsVisible()) and not InCombatLockdown() then selectFirst() end
        if waiting and GetTime() >= waiting.at then
            hud:StartHeaderMove(waiting.id, waiting.speed)
            waiting = nil
        end
    end)

    hints = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    hints:SetFrameStrata("HIGH")
    hints:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", tile = true, tileSize = 32,
        edgeSize = 24, insets = { left = 6, right = 6, top = 6, bottom = 6 } })
    hints.text = hints:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hints.text:SetPoint("TOPLEFT", 16, -14)
    hints.text:SetJustifyH("LEFT")
    hints.text:SetSpacing(6)
    hints:Hide()

    -- A secure button, so that using items and opening menus is not blocked as an addon's doing.
    proxy = CreateFrame("Button", "MuffinHudPadConfirm", UIParent, "SecureActionButtonTemplate")
    proxy:RegisterForClicks("AnyUp")
    proxy:SetAttribute("type", "click")
    proxy:SetAttribute("useOnKeyDown", false)

    keys = {
        key("MuffinHudPadUp", "PADDUP", function() move("UP") end),
        key("MuffinHudPadDown", "PADDDOWN", function() move("DOWN") end),
        key("MuffinHudPadLeft", "PADDLEFT", function() move("LEFT") end),
        key("MuffinHudPadRight", "PADDRIGHT", function() move("RIGHT") end),
        key("MuffinHudPadBack", "PAD2", back),
        -- On release, so that the button is let go before it returns to the game.
        key("MuffinHudPadHide", "PAD4", hide, "AnyUp"),
    }
    -- Bound only while a header is selected. It acts on release: entering rebinds the button, and
    -- acting on press would hand the release on to the first item and click it.
    key("MuffinHudPadEnter", "PAD1", enter, "AnyUp")
    key("MuffinHudPadRaise", "PADLSHOULDER", bumper(-1))
    key("MuffinHudPadLower", "PADRSHOULDER", bumper(1))
    MuffinHudPadRaise:RegisterForClicks("AnyDown", "AnyUp")
    MuffinHudPadLower:RegisterForClicks("AnyDown", "AnyUp")
    -- Collapsing or expanding changes what the header's button will do next.
    hooksecurefunc(hud, "ToggleWidget", function()
        if focused and current then showHints(current) end
    end)
    -- Hidden by the rail or /muffinhud while focused.
    column():HookScript("OnHide", release)
end

function focus()
    build()
    focused = true
    windowsHadFocus = windowFocused()
    for _, bound in ipairs(keys) do
        SetOverrideBindingClick(highlight, true, bound.pad, bound.name)
    end
    bindClicks()
    -- Over one of those windows, the left trigger goes back to it.
    if windowOpen then SetOverrideBindingClick(highlight, true, "PADLTRIGGER", "MuffinHudPadLeave") end
    highlight:Show()
    selectFirst()
end

-- Shows the column if it is hidden and gives it controller focus.
local function focusColumn()
    if not (hud.state and column()) or focused or not gamepadEnabled() then return end
    if hud:IsSidebarHidden() then hud:ToggleSidebar() end
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage("MuffinHud cannot take controller focus in combat.", 1, 0.3, 0.3)
        return
    end
    focus()
end

-- A game button for a section, such as Bags on the wheel: opens it with the controller inside, and
-- pressed again from inside closes it. False where there is no controller focus to give.
function hud:FocusSection(id)
    local card = self:Section(id)
    if not (card and gamepadEnabled()) or InCombatLockdown() then return false end
    if focused and inside == card then
        release()
        self:ToggleWidget(id)
        return true
    end
    if not self:IsVisible(id) then self:OpenWidget(id) end
    if not focused then focus() end
    inside = nil
    selectButton(card.header)
    enter()
    return true
end

-- The right trigger, over an open window: the controller moves into the bags.
local function jumpToBags()
    local card = hud:Section("bags")
    if focused or not (card and gamepadEnabled()) or InCombatLockdown() then return end
    -- Gives the trigger back instead, if the window turns out to be gone.
    if not (hud.CheckBagWindow and hud:CheckBagWindow()) then return end
    if not hud:IsVisible("bags") then hud:OpenWidget("bags") end
    focus()
    selectButton(card.header)
    enter()
end

-- Bindings cannot change in combat, so the trigger is handed back before it and restored after.
local function bindWindowKey()
    if not windowKeys or InCombatLockdown() then return end
    ClearOverrideBindings(windowKeys)
    if windowOpen and gamepadEnabled() then
        SetOverrideBindingClick(windowKeys, true, "PADRTRIGGER", "MuffinHudPadBags")
    end
end

-- Called as a vendor, mailbox or trade window opens and closes.
function hud:SetBagWindow(open)
    if not (self.state and column() and self:Section("bags")) then return end
    if not windowKeys then
        build()
        windowKeys = CreateFrame("Frame", nil, UIParent)
        key("MuffinHudPadBags", "PADRTRIGGER", jumpToBags, "AnyUp")
        key("MuffinHudPadLeave", "PADLTRIGGER", release, "AnyUp")
    end
    local wasOpen = windowOpen
    windowOpen = open
    -- Closing the window the controller was borrowed from gives it back to the game.
    if wasOpen and not open and windowsHadFocus then release() end
    -- A moment later, so that ours is set after the window's own bindings.
    C_Timer.After(0.1, bindWindowKey)
end

SLASH_FOCUSMUFFINHUD1 = "/focusmuffinhud"
SlashCmdList.FOCUSMUFFINHUD = focusColumn

-- Makes the macro for the player to drag onto a button. An existing one is left as the player has it,
-- apart from one still running the command's old name or still wearing the old rum icon.
local function createMacro()
    if not (CreateMacro and GetMacroIndexByName) then return end
    local index = GetMacroIndexByName(macroName)
    if index ~= 0 then
        local body = GetMacroBody and GetMacroBody(index)
        if body and body:match("^/ToggleMuffinHud%s*$") then EditMacro(index, nil, nil, macroBody) end
        local rum = GetFileIDFromPath and GetFileIDFromPath("Interface\\Icons\\INV_Drink_08")
        local _, icon = GetMacroInfo(index)
        if rum and icon == rum then EditMacro(index, nil, macroIcon) end
    elseif GetNumMacros() < (MAX_ACCOUNT_MACROS or 120) then
        CreateMacro(macroName, macroIcon, macroBody)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
-- Sent just before combat rules take effect: the last moment to give the controller back.
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent(event)
        -- A short wait, so the saved macros have arrived and a second copy is not made.
        C_Timer.After(2, function() hud:OutOfCombat("macro", createMacro) end)
    elseif event == "PLAYER_REGEN_DISABLED" then
        release()
        if windowKeys then ClearOverrideBindings(windowKeys) end
    else
        bindWindowKey()
    end
end)
