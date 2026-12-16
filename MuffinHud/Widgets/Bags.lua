local _, hud = ...
local theme = hud.config.theme
local containers = C_Container
local defaultColumns, visibleRows, maxGap = 7, 3, 4
local scrollbarGutter, verticalInset = 7, 5
local smallestSlot, largestSlot = 20, 64
-- The size that fits seven slots across the default width. Used until the player picks one.
local defaultSlot = 32
local smallestCount, largestCount = 8, 24
local bagBindings = {
    "TOGGLEBACKPACK", "OPENALLBAGS", "TOGGLEALLBAGS",
    "TOGGLEBAG1", "TOGGLEBAG2", "TOGGLEBAG3", "TOGGLEBAG4", "TOGGLEBAG5", "TOGGLEKEYRING",
}
local interactionPanels = {
    MERCHANT_SHOW = "merchant", MERCHANT_CLOSED = true,
    BANKFRAME_OPENED = "bank", BANKFRAME_CLOSED = true,
    MAIL_SHOW = "mail", MAIL_CLOSED = true,
    AUCTION_HOUSE_SHOW = "auction", AUCTION_HOUSE_CLOSED = true,
    TRADE_SHOW = "trade", TRADE_CLOSED = true,
}

-- At a vendor, mailbox and the like, only Bags and Chat are left open. Afterwards the sections go back
-- to how they were, except any the player has changed in the meantime. What to restore is saved, so
-- that it survives a reload with the window open.
local function followWindow(open)
    local state = hud.state
    if open then
        if state.beforeWindow then return end
        local before = { sidebarHidden = hud:IsSidebarHidden() and true or false, sections = {} }
        state.beforeWindow = before
        if before.sidebarHidden then hud:ToggleSidebar() end
        for _, card in ipairs(hud:Sections()) do
            local collapsed = state.widgets[card.id] and true or false
            -- Bags opens, Chat stays as it is, and the rest close. The footer has no header.
            local wanted = card.id ~= "bags"
            if card.header and card.id ~= "chat" and collapsed ~= wanted then
                before.sections[card.id] = collapsed
                hud:ToggleWidget(card.id)
            end
        end
    elseif state.beforeWindow then
        local before = state.beforeWindow
        state.beforeWindow = nil
        for _, card in ipairs(hud:Sections()) do
            local was = before.sections[card.id]
            local untouched = (state.widgets[card.id] and true or false) == (card.id ~= "bags")
            if was ~= nil and untouched then hud:ToggleWidget(card.id) end
        end
        if before.sidebarHidden and not hud:IsSidebarHidden() then hud:ToggleSidebar() end
    end
end

local function toggleSection()
    -- A hidden sidebar or a collapsed section opens. An open section collapses.
    if hud:IsVisible("bags") then hud:ToggleWidget("bags") else hud:OpenWidget("bags") end
end

-- The stock bag buttons and the Bags entry on the controller's wheel call these rather than the key
-- commands. The game's own bags stay hidden, so the section answers instead.
local function watchBagToggles()
    local pending
    local function pressed()
        -- One press can go through several of these.
        if pending then return end
        pending = true
        -- A frame later, so the wheel has closed and given up the controller.
        C_Timer.After(0, function()
            pending = false
            if not hud:FocusSection("bags") then toggleSection() end
        end)
    end
    for _, name in ipairs({ "ToggleAllBags", "ToggleBackpack", "ToggleBackpack_Combined", "ToggleBag" }) do
        if type(_G[name]) == "function" then hooksecurefunc(name, pressed) end
    end
end

local function overrideBagBindings()
    -- Override the stock bag commands for this session without changing saved bindings.
    local sink = CreateFrame("Button", "MuffinHudBagBindingSink", UIParent)
    sink:SetScript("OnClick", toggleSection)
    local function refresh()
        hud:OutOfCombat("bagBindings", function()
            ClearOverrideBindings(sink)
            for _, command in ipairs(bagBindings) do
                for _, key in ipairs({ GetBindingKey(command) }) do
                    SetOverrideBindingClick(sink, true, key, sink:GetName())
                end
            end
        end)
    end
    sink:RegisterEvent("UPDATE_BINDINGS")
    sink:SetScript("OnEvent", refresh)
    refresh()
end

local function hideNativeBags()
    local function suppress(frame)
        if not frame then return end
        frame:Hide()
        frame:HookScript("OnShow", function(self) self:Hide() end)
    end
    suppress(ContainerFrameCombinedBags)
    suppress(KeyRingFrame)
    for index = 1, NUM_CONTAINER_FRAMES or 13 do
        suppress(_G["ContainerFrame" .. index])
    end
end

local function showTooltip(button)
    if not containers.GetContainerItemID(button.bag, button.slot) then return end
    GameTooltip:SetOwner(button, hud.config.side == "RIGHT" and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
    GameTooltip:SetBagItem(button.bag, button.slot)
    if hud.itemLock:IsLocked(button.bag, button.slot) then
        GameTooltip:AddLine("Locked. Alt+right-click unlocks it.", 1, 0.82, 0)
        GameTooltip:Show()
    end
end

local function hideTooltip(button)
    if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

-- Picking an item up is the way to drop, trade, mail, bank or auction it, so a locked one stays put.
-- That covers dropping onto it too, which would swap it onto the cursor.
local function pickup(button)
    if hud.itemLock:IsLocked(button.bag, button.slot) then
        hud.itemLock:Warn(button.bag, button.slot)
        return
    end
    containers.PickupContainerItem(button.bag, button.slot)
end

local function click(button, mouseButton)
    if mouseButton == "RightButton" then
        if IsAltKeyDown() and not IsControlKeyDown() and not IsShiftKeyDown() then
            hud.itemLock:Toggle(button.bag, button.slot)
        elseif button.card.context == "merchant" and not IsModifiedClick() and not CursorHasItem() then
            if hud.itemLock:IsLocked(button.bag, button.slot) then
                hud.itemLock:Warn(button.bag, button.slot)
            else
                containers.UseContainerItem(button.bag, button.slot)
            end
        end
        return
    end
    local item = containers.GetContainerItemInfo(button.bag, button.slot)
    if item and IsModifiedClick() then
        if item.hyperlink and HandleModifiedItemClick(item.hyperlink) then return end
        if IsModifiedClick("SPLITSTACK") and not hud.itemLock:IsLocked(button.bag, button.slot) and not CursorHasItem() and not item.isLocked and item.stackCount > 1 then
            if StackSplitFrame and StackSplitFrame.OpenStackSplitFrame then
                StackSplitFrame:OpenStackSplitFrame(item.stackCount, button, "BOTTOMLEFT", "TOPLEFT")
            elseif OpenStackSplitFrame then
                OpenStackSplitFrame(item.stackCount, button, "BOTTOMLEFT", "TOPLEFT")
            end
        end
    elseif CursorHasItem() or SpellIsTargeting() then
        pickup(button)
    end
end

local function updateAction(button)
    -- The secure action targets the underlying slot even when its visual position changes.
    local action = not button.card.context and "item" or nil
    -- Using a slot would also disenchant it with a waiting spell, or put it in an open guild bank.
    if action and (SpellIsTargeting() or (GuildBankFrame and GuildBankFrame:IsShown()))
        and hud.itemLock:IsLocked(button.bag, button.slot) then
        action = nil
    end
    if button:GetAttribute("type2") ~= action then button:SetAttribute("type2", action) end
end

local function makeSlot(card, bag, slot)
    local button = CreateFrame("Button", nil, card.canvas, "SecureActionButtonTemplate")
    button.card, button.bag, button.slot = card, bag, slot
    -- On a controller the confirm button uses the item, and the other face button picks it up.
    button.muffinConfirm = "RightButton"
    button:RegisterForClicks("AnyUp")
    button:RegisterForDrag("LeftButton")
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("item2", bag .. " " .. slot)
    for _, modifier in ipairs({ "alt-", "ctrl-", "shift-", "alt-ctrl-", "alt-shift-", "ctrl-shift-", "alt-ctrl-shift-" }) do
        button:SetAttribute(modifier .. "type2", "")
    end
    updateAction(button)
    -- Decided again at the click, for what has opened since.
    button:SetScript("PreClick", function(self)
        if not InCombatLockdown() then updateAction(self) end
    end)
    button:SetScript("PostClick", click)
    button:SetScript("OnDragStart", pickup)
    button:SetScript("OnReceiveDrag", function(self)
        -- Releasing another widget's drag over a slot also fires OnReceiveDrag.
        if CursorHasItem() then pickup(self) end
    end)
    button:SetScript("OnEnter", showTooltip)
    button:SetScript("OnLeave", hideTooltip)
    button:SetScript("OnHide", function(self)
        hideTooltip(self)
        if StackSplitFrame and StackSplitFrame.owner == self then StackSplitFrame:Hide() end
    end)
    button.SplitStack = function(self, count)
        containers.SplitContainerItem(self.bag, self.slot, count)
    end

    button.border = hud:Tint(button, theme.border)
    button.border:SetAllPoints()
    local background = hud:Tint(button, theme.column, "BORDER")
    background:SetPoint("TOPLEFT", 1, -1)
    background:SetPoint("BOTTOMRIGHT", -1, 1)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints(background)
    button.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    button.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    button.cooldown:SetAllPoints(button.icon)
    button.cooldown:SetDrawEdge(false)
    local overlay = CreateFrame("Frame", nil, button)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(button.cooldown:GetFrameLevel() + 1)
    -- The game's own gold frame for quest items, under the stack count.
    button.quest = overlay:CreateTexture(nil, "ARTWORK")
    button.quest:SetTexture(TEXTURE_ITEM_QUEST_BORDER or "Interface\\ContainerFrame\\UI-Icon-QuestBorder")
    button.quest:SetAllPoints()
    button.quest:Hide()
    button.count = hud:Label(overlay, "")
    button.count:SetPoint("BOTTOMRIGHT", -2, 1)
    button.lock = overlay:CreateTexture(nil, "OVERLAY")
    button.lock:SetTexture("Interface\\PetBattles\\PetBattle-LockIcon")
    button.lock:SetPoint("TOPRIGHT", -1, -1)
    button.lock:SetSize(14, 14)
    button.lock:Hide()
    button:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.13)
    return button
end

local questGold = { 1, 0.82, 0, 1 }
local questClass = Enum.ItemClass and Enum.ItemClass.Questitem or 12

local function isQuestItem(bag, slot, itemID)
    local info = containers.GetContainerItemQuestInfo and containers.GetContainerItemQuestInfo(bag, slot)
    if info and (info.isQuestItem or info.questID) then return true end
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    return itemID and instant and select(6, instant(itemID)) == questClass or false
end

local function countSize()
    local size = hud.state and hud.state.bagCountSize
    if type(size) ~= "number" then return hud.config.fontSize end
    return math.max(smallestCount, math.min(largestCount, size))
end

local function updateSlot(button)
    local size = countSize()
    if button.countSize ~= size then
        hud:UseBodyFont(button.count, size)
        button.countSize = size
    end
    local item = containers.GetContainerItemInfo(button.bag, button.slot)
    local quality = item and item.quality and ITEM_QUALITY_COLORS[item.quality]
    local quest = item and isQuestItem(button.bag, button.slot, item.itemID)
    if quest then
        button.border:SetColorTexture(unpack(questGold))
    elseif quality and item.quality > 1 then
        button.border:SetColorTexture(quality.r, quality.g, quality.b, 1)
    else
        button.border:SetColorTexture(unpack(theme.border))
    end
    button.quest:SetShown(quest or false)
    button.icon:SetTexture(item and item.iconFileID)
    button.lock:SetShown(hud.itemLock:IsLocked(button.bag, button.slot))
    button.icon:SetDesaturated(item and item.isLocked or false)
    button.count:SetText(item and item.stackCount > 1 and item.stackCount or "")
    local start, duration, enabled = containers.GetContainerItemCooldown(button.bag, button.slot)
    if item and (enabled == 1 or enabled == true) then
        button.cooldown:SetCooldown(start, duration)
    else
        button.cooldown:SetCooldown(0, 0)
    end
    if GameTooltip:IsOwned(button) then
        if item then showTooltip(button) else hideTooltip(button) end
    end
end

local function setScroll(card, offset)
    local scroll = card.scroll
    local range = scroll:GetVerticalScrollRange()
    offset = math.max(0, math.min(range, offset))
    scroll:SetVerticalScroll(offset)

    local height = scroll:GetHeight()
    local overflow = range > 0 and height > 0
    card.scrollTrack:SetShown(overflow)
    card.scrollThumb:SetShown(overflow)
    if overflow then
        local thumbHeight = height * height / (height + range)
        local thumbOffset = (height - thumbHeight) * offset / range
        card.scrollThumb:SetHeight(thumbHeight)
        card.scrollThumb:SetPoint("TOP", card.scrollTrack, "TOP", 0, -thumbOffset)
    end
end

local function chosenSlot()
    local size = hud.state and hud.state.bagSlotSize
    return type(size) == "number" and math.max(smallestSlot, math.min(largestSlot, size)) or nil
end

local function getSlotGeometry(width)
    local gap = math.min(maxGap, width / (2 * defaultColumns))
    local fitted = (width - (defaultColumns - 1) * gap) / defaultColumns
    if fitted > 0 then defaultSlot = fitted end
    return chosenSlot() or fitted, gap
end

local function getBodyHeight(bodyWidth, rows)
    local slotSize, gap = getSlotGeometry(math.max(0, bodyWidth - scrollbarGutter))
    return rows * slotSize + (rows - 1) * gap + 2 * verticalInset
end

local function arrange(card, counts, total)
    local scroll, canvas = card.scroll, card.canvas
    local width, height = scroll:GetSize()
    if width <= 0 or height <= 0 then return end
    local slotSize, gap = getSlotGeometry(math.max(0, card.referenceBodyWidth - scrollbarGutter))
    -- Resize the viewport through whole-sized slots unless even one row cannot fit.
    slotSize = math.min(slotSize, width, height)
    local step = slotSize + gap
    local columns = math.max(1, math.floor((width + gap + 0.001) / step))
    local firstSlot = card.step and math.floor(scroll:GetVerticalScroll() / card.step + 0.5) * card.columns or 0
    local gridHeight = math.max(0, math.ceil(total / columns) * step - gap)
    -- On the right the grid sits against the right edge. Slots still run left to right.
    local originX = hud:IsRight() and math.max(0, width - (columns * step - gap)) or 0
    local geometryChanged = card.slotSize ~= slotSize or card.step ~= step
        or card.columns ~= columns or card.originX ~= originX
    local index = 0
    -- Grid order follows the actual bag and slot order, including empty cells.
    for _, bag in ipairs(card.bagIDs) do
        local slots = card.slots[bag]
        local count = counts[bag]
        for slot = 1, count do
            local button = slots[slot] or makeSlot(card, bag, slot)
            slots[slot] = button
            if button.gridIndex ~= index or geometryChanged then
                local column = index % columns
                local row = math.floor(index / columns)
                button:SetSize(slotSize, slotSize)
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", canvas, "TOPLEFT", originX + column * step, -row * step)
                button.gridIndex = index
            end
            updateSlot(button)
            button:Show()
            index = index + 1
        end
        for slot = count + 1, #slots do slots[slot]:Hide() end
    end

    card.slotSize, card.step, card.columns, card.originX = slotSize, step, columns, originX
    canvas:SetWidth(width)
    canvas:SetHeight(math.max(1, gridHeight))
    scroll:UpdateScrollChildRect()
    setScroll(card, math.floor(firstSlot / columns) * step)
end

local function refresh(card)
    for _, slots in pairs(card.slots) do
        for _, button in ipairs(slots) do
            if button:IsShown() then updateSlot(button) end
        end
    end
end

-- The color of the used count: green, yellow from 33% full, orange from 66%, red with no free slot.
local function fillColor(used, total)
    if total > 0 and used >= total then return "ff4040" end
    local filled = total > 0 and used / total or 0
    if filled >= 0.66 then return "ff8c1a" end
    if filled >= 0.33 then return "ffd100" end
    return "40d040"
end

-- The header count stays up while the section is collapsed, so it is kept current separately from the grid.
local function updateCapacity(card)
    local counts, total, free = {}, 0, 0
    for _, bag in ipairs(card.bagIDs) do
        local count = containers.GetContainerNumSlots(bag) or 0
        counts[bag] = count
        total = total + count
        if count > 0 then free = free + containers.GetContainerNumFreeSlots(bag) end
    end
    local used = total - free
    card.capacity:SetFormattedText("|cff%s%d|r/%d", fillColor(used, total), used, total)
    return counts, total
end

local function coin(amount, kind)
    return amount .. "|TInterface\\MoneyFrame\\UI-" .. kind .. "Icon:10:10:1:0|t"
end

-- The two largest coins, as the header is narrow. From a thousand gold, gold alone.
local function moneyText(copper)
    local gold, silver = math.floor(copper / 10000), math.floor(copper / 100) % 100
    copper = copper % 100
    if gold >= 1000 then return coin(gold, "Gold") end
    if gold > 0 then return coin(gold, "Gold") .. " " .. coin(silver, "Silver") end
    if silver > 0 then return coin(silver, "Silver") .. " " .. coin(copper, "Copper") end
    return coin(copper, "Copper")
end

local function updateMoney(card)
    card.money:SetText(moneyText(GetMoney() or 0))
end

local function requestArrange(card)
    local counts, total = updateCapacity(card)
    card.needsArrange = true
    if not card.visible or InCombatLockdown() then return end
    card.needsArrange = false
    arrange(card, counts, total)
end

local function canSort()
    return not CursorHasItem() and not InCombatLockdown()
end

local function updateSortButton(card)
    if card.sort then
        local enabled = canSort()
        card.sort:SetEnabled(enabled)
        card.sort.label:SetTextColor(unpack(enabled and theme.text or theme.muted))
    end
end

local function createSortButton(card)
    if not containers.SortBags then return end
    local button = hud:Button(card.header, "Sort", function()
        if canSort() then hud.itemLock:Sort(containers.SortBags) end
    end)
    button:SetSize(42, hud.config.headerHeight)
    card.sort = button
end

local function create(card)
    if not containers or not containers.GetContainerItemInfo then
        hud:Hint(card.body, "Inventory unavailable")
        return
    end
    local scroll = CreateFrame("ScrollFrame", nil, card.body)
    local canvas = CreateFrame("Frame", nil, scroll)
    canvas:SetSize(1, 1)
    scroll:SetScrollChild(canvas)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        if card.step then setScroll(card, self:GetVerticalScroll() - delta * card.step) end
    end)
    scroll.muffinReveal = function(distance)
        if not card.step then return end
        -- Whole rows, as with the mouse wheel.
        local rows = (scroll:GetVerticalScroll() + distance) / card.step
        setScroll(card, (distance > 0 and math.ceil(rows - 0.01) or math.floor(rows + 0.01)) * card.step)
    end
    card.scroll, card.canvas, card.slots, card.bagIDs = scroll, canvas, {}, {}
    createSortButton(card)
    card.capacity = hud:Label(card.header, "", true)
    -- The money takes the title's place.
    card.title:Hide()
    card.money = hud:Label(card.header, "")
    card.money:SetPoint("CENTER", card.header)
    card.scrollTrack = hud:Tint(card.body, theme.border, "ARTWORK")
    card.scrollTrack:SetWidth(3)
    card.scrollThumb = hud:Tint(card.body, theme.accent, "OVERLAY")
    card.scrollThumb:SetWidth(3)
    local bagIndex = Enum.BagIndex
    for _, name in ipairs({ "Backpack", "Bag_1", "Bag_2", "Bag_3", "Bag_4", "ReagentBag" }) do
        local bag = bagIndex[name]
        if bag and not card.slots[bag] then
            card.bagIDs[#card.bagIDs + 1] = bag
            card.slots[bag] = {}
        end
    end

    hud.itemLock.onChange = function() refresh(card) end
    hideNativeBags()
    overrideBagBindings()
    watchBagToggles()
    local events = CreateFrame("Frame")
    for _, event in ipairs({
        "PLAYER_ENTERING_WORLD", "BAG_CONTAINER_UPDATE", "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN",
        "CURSOR_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_MONEY",
    }) do
        events:RegisterEvent(event)
    end
    for event in pairs(interactionPanels) do events:RegisterEvent(event) end
    events:SetScript("OnEvent", function(_, event)
        local context = interactionPanels[event]
        -- A reload or logout with a window open leaves the sections to be put back here.
        if event == "PLAYER_ENTERING_WORLD" then followWindow(false) end
        if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_MONEY" then updateMoney(card) end
        if event == "PLAYER_MONEY" then return end
        if context then
            card.context = context ~= true and context or nil
            followWindow(card.context ~= nil)
            hud:SetBagWindow(card.context ~= nil)
            hud:OutOfCombat("bagItemActions", function()
                for _, slots in pairs(card.slots) do
                    for _, button in ipairs(slots) do updateAction(button) end
                end
            end)
        elseif event == "PLAYER_REGEN_ENABLED" then
            updateSortButton(card)
            if card.needsArrange then requestArrange(card) end
        elseif event == "CURSOR_CHANGED" or event == "PLAYER_REGEN_DISABLED" then
            updateSortButton(card)
        elseif not card.visible then
            if event == "PLAYER_ENTERING_WORLD" or event == "BAG_CONTAINER_UPDATE" or event == "BAG_UPDATE_DELAYED" then
                updateCapacity(card)
            end
        else
            if event == "PLAYER_ENTERING_WORLD" or event == "BAG_CONTAINER_UPDATE" or event == "BAG_UPDATE_DELAYED" then
                requestArrange(card)
            end
            if card.needsArrange or event == "ITEM_LOCK_CHANGED" or event == "BAG_UPDATE_COOLDOWN" then
                refresh(card)
            end
        end
    end)
end

-- The scrollbar sits on the side facing the game, so the grid stays flush with the screen edge side.
local function placeViewport(card)
    local scroll, track = card.scroll, card.scrollTrack
    local onRight = hud:IsRight()
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", onRight and scrollbarGutter or 0, -verticalInset)
    scroll:SetPoint("BOTTOMRIGHT", onRight and 0 or -scrollbarGutter, verticalInset)
    local near, far = onRight and "RIGHT" or "LEFT", onRight and "LEFT" or "RIGHT"
    local offset = onRight and -2 or 2
    track:ClearAllPoints()
    track:SetPoint("TOP" .. near, scroll, "TOP" .. far, offset, 0)
    track:SetPoint("BOTTOM" .. near, scroll, "BOTTOM" .. far, offset, 0)
end

hud:Register("bags", {
    title = "Bags",
    bodyHeight = function(width) return getBodyHeight(width, visibleRows) end,
    minBodyHeight = function(width) return getBodyHeight(width, 1) end,
    create = create,
    settings = function(page, state)
        local function shownSize()
            return chosenSlot() or math.floor(defaultSlot + 0.5)
        end
        local fitted = math.max(smallestSlot, math.min(largestSlot, math.floor(defaultSlot + 0.5)))
        hud:AddSettingSlider(page, "slotSize", "Slot size", fitted, smallestSlot, largestSlot, shownSize,
            function(size)
                state.bagSlotSize = size
                hud:Layout()
            end)
        hud:AddSettingSlider(page, "countSize", "Count font size", hud.config.fontSize, smallestCount, largestCount,
            countSize, function(size)
                state.bagCountSize = size
                hud:Layout()
            end)
    end,
    layout = function(card, visible)
        card.visible = visible
        if card.sort then
            card.sort:SetHeight(card.headerHeight)
            card.sort:SetShown(visible)
            updateSortButton(card)
        end
        if card.sort then hud:PlaceHeaderItem(card.sort, card.header) end
        if card.capacity then
            hud:PlaceHeaderNumber(card.capacity, card.header)
            updateCapacity(card)
            updateMoney(card)
        end
        if card.scroll then
            placeViewport(card)
            if visible then requestArrange(card) end
        end
    end,
})
