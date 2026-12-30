local _, hud = ...
local theme = hud.config.theme
local containers = C_Container
local defaultColumns, visibleRows, maxGap = 7, 3, 4
local scrollbarGutter, verticalInset = 7, 5
local smallestSlot, largestSlot = 20, 64
-- The size that fits seven slots across the default width. Used until the player picks one.
local defaultSlot = 32
local smallestCount, largestCount = 8, 24
local reagentBag = Enum.BagIndex and Enum.BagIndex.ReagentBag
local titleHeight, groupGap = 16, 6
-- The groups of the grouped grid, top to bottom.
local groupOrder = { "consumables", "equipment", "tradegoods", "misc", "quest", "junk", "free" }
local groupNames = {
    consumables = "Consumables", equipment = "Equipment", tradegoods = "Trade Goods",
    misc = "Misc", quest = "Quest", junk = "Junk", free = "Free",
}
-- By the game's item class: consumable, weapon, gem, armor, trade goods, item enhancement. The rest is Misc.
local classGroups = {
    [0] = "consumables", [8] = "consumables", [2] = "equipment", [4] = "equipment",
    [7] = "tradegoods", [3] = "tradegoods",
}
local requestArrange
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

-- Other windows that take items are reported by the game's general interaction event, which names the
-- kind of window. The five above have their own events, so they are left out here. A name the client
-- does not know is skipped. These count as a window like the others.
local otherWindows = {}
for name, frame in pairs({
    GuildBanker = "GuildBankFrame", VoidStorageBanker = "VoidStorageFrame", ItemUpgrade = "ItemUpgradeFrame",
    ItemInteraction = "ItemInteractionFrame", ScrappingMachine = "ScrappingMachineFrame",
}) do
    local kind = Enum.PlayerInteractionType and Enum.PlayerInteractionType[name]
    if kind then otherWindows[kind] = frame end
end

-- The frames and interaction kind behind each of the five, for telling whether one is really open.
local windowFrames = {
    merchant = { "Merchant", "MerchantFrame" },
    bank = { "Banker", "BankFrame" },
    mail = { "MailInfo", "MailFrame" },
    auction = { "Auctioneer", "AuctionHouseFrame", "AuctionFrame" },
    trade = { "TradePartner", "TradeFrame" },
}

local function interacting(kind)
    local manager = C_PlayerInteractionManager
    return kind and manager and manager.IsInteractingWithNpcOfType
        and manager.IsInteractingWithNpcOfType(kind) or false
end

-- Either sign will do: another addon may show its own frame in place of the game's.
local function stillOpen(context)
    local window = windowFrames[context]
    if not window then return false end
    for index = 2, #window do
        local frame = _G[window[index]]
        if frame and frame:IsShown() then return true end
    end
    return interacting(Enum.PlayerInteractionType and Enum.PlayerInteractionType[window[1]])
end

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
local maxOrdered = 300

-- Dropping an item picked up from the grouped bags onto a different item of its own group swaps the two.
-- Nothing between them moves. The order is kept by item, not by slot, and lasts between sessions.
local function reorderOnto(card, target)
    local from = card.dragFrom
    local group = target.group
    if not (from and group and group == from.group and group ~= "free") then return false end
    local kind, cursorID = GetCursorInfo()
    if kind ~= "item" or cursorID ~= from.itemID then return false end
    local info = containers.GetContainerItemInfo(target.bag, target.slot)
    if not info or info.itemID == from.itemID then return false end
    local order, fromAt, toAt = {}, nil, nil
    for index, id in ipairs((card.shownOrder or {})[group] or {}) do
        order[index] = id
        if id == from.itemID then fromAt = index end
        if id == info.itemID then toAt = index end
    end
    if not (fromAt and toAt) then return false end
    order[fromAt], order[toAt] = order[toAt], order[fromAt]
    -- Items that are not in the bags right now keep their place at the end.
    local seen = {}
    for _, id in ipairs(order) do seen[id] = true end
    for _, id in ipairs(hud.state.bagOrder and hud.state.bagOrder[group] or {}) do
        if not seen[id] and #order < maxOrdered then order[#order + 1] = id end
    end
    hud.state.bagOrder = hud.state.bagOrder or {}
    hud.state.bagOrder[group] = order
    card.dragFrom = nil
    -- The item goes back to its slot, and the grid is drawn again in the new order.
    ClearCursor()
    requestArrange(card)
    return true
end

local function grouped()
    return not (hud.state and hud.state.bagGroups == false)
end

-- The first empty slot, in bag order. Bags for one kind of item and the reagent bag come last.
local function firstFreeSlot(card)
    local fallback
    for _, bag in ipairs(card.bagIDs) do
        local free, family = containers.GetContainerNumFreeSlots(bag)
        if free and free > 0 then
            for slot = 1, containers.GetContainerNumSlots(bag) or 0 do
                if not containers.GetContainerItemInfo(bag, slot) then
                    if family == 0 or family == nil then return bag, slot end
                    fallback = fallback or { bag, slot }
                    break
                end
            end
        end
    end
    if fallback then return fallback[1], fallback[2] end
end

-- A split stack on the cursor goes into a free slot at once. With the grid grouped, the slot does not
-- matter: the new stack shows beside the one it came from.
local function placeSplit(card)
    local from = card.splitFrom
    card.splitFrom = nil
    if not (from and CursorHasItem()) then return end
    local kind, id = GetCursorInfo()
    if kind ~= "item" or id ~= from.itemID then return end
    local bag, slot = firstFreeSlot(card)
    if not bag then
        UIErrorsFrame:AddMessage(ERR_INV_FULL or "Your bags are full.", 1, 0.1, 0.1)
        return
    end
    containers.PickupContainerItem(bag, slot)
end

local function pickup(button)
    if hud.itemLock:IsLocked(button.bag, button.slot) then
        hud.itemLock:Warn(button.bag, button.slot)
        return
    end
    local card = button.card
    if CursorHasItem() then
        if reorderOnto(card, button) then return end
    end
    local carrying = CursorHasItem()
    local info = not carrying and containers.GetContainerItemInfo(button.bag, button.slot)
    containers.PickupContainerItem(button.bag, button.slot)
    -- Remember where it came from, for dropping it onto another item of its group.
    card.dragFrom = info and CursorHasItem()
        and { bag = button.bag, slot = button.slot, itemID = info.itemID, group = button.group } or nil
end

-- The auction house takes an item from the stock bags through Lua of its own, which these slots do not
-- run. So the item is handed over here, to whichever of the game's two auction windows is open.
local function auctionSellOpen()
    if AuctionHouseFrame and AuctionHouseFrame:IsShown() and AuctionHouseFrame.SetPostItem and ItemLocation then
        return "modern"
    end
    if AuctionFrame and AuctionFrame:IsShown() and AuctionFrameAuctions and AuctionFrameAuctions:IsVisible()
        and ClickAuctionSellItemButton then
        return "classic"
    end
end

local function sellAtAuctionHouse(button, kind)
    if kind == "modern" then
        local location = ItemLocation:CreateFromBagAndSlot(button.bag, button.slot)
        local valid = C_AuctionHouse and C_AuctionHouse.IsSellItemValid and C_AuctionHouse.IsSellItemValid(location, true)
        if C_AuctionHouse and C_AuctionHouse.IsSellItemValid and not valid then
            UIErrorsFrame:AddMessage(ERR_AUCTION_BOUND_ITEM or "That item cannot be auctioned.", 1, 0.1, 0.1)
            return
        end
        -- Asked first: the window needs to know whether the item is sold singly or as a commodity.
        if C_AuctionHouse and C_AuctionHouse.GetItemCommodityStatus then C_AuctionHouse.GetItemCommodityStatus(location) end
        AuctionHouseFrame:SetPostItem(location)
    else
        containers.PickupContainerItem(button.bag, button.slot)
        ClickAuctionSellItemButton()
        ClearCursor()
    end
end

-- The secure item action equips anything equippable, whatever window is open. With a window that takes
-- items, gear is therefore passed to the game's container use by the click, as the stock bags do, and
-- the window gets it. A vendor gets everything that way.
local function clickSends(button)
    local context = button.card.context or (GuildBankFrame and GuildBankFrame:IsShown() and "window")
    if not context or SpellIsTargeting() then return false end
    if context == "merchant" then return true end
    local info = containers.GetContainerItemInfo(button.bag, button.slot)
    local equippable = C_Item and C_Item.IsEquippableItem or IsEquippableItem
    return info ~= nil and equippable ~= nil and equippable(info.hyperlink or info.itemID) and true or false
end

local function click(button, mouseButton)
    if mouseButton == "RightButton" then
        local auction = auctionSellOpen()
        if IsAltKeyDown() and not IsControlKeyDown() and not IsShiftKeyDown() then
            hud.itemLock:Toggle(button.bag, button.slot)
        elseif auction and not IsModifiedClick() and not CursorHasItem() then
            if hud.itemLock:IsLocked(button.bag, button.slot) then
                hud.itemLock:Warn(button.bag, button.slot)
            elseif containers.GetContainerItemInfo(button.bag, button.slot) then
                sellAtAuctionHouse(button, auction)
            end
        elseif clickSends(button) and not IsModifiedClick() and not CursorHasItem() then
            if hud.itemLock:IsLocked(button.bag, button.slot) then
                hud.itemLock:Warn(button.bag, button.slot)
            elseif not button:GetAttribute("type2") and containers.GetContainerItemInfo(button.bag, button.slot) then
                -- In combat the secure action may still be set, and has then already run.
                containers.UseContainerItem(button.bag, button.slot)
            end
        elseif button.card.context and not IsModifiedClick() and not CursorHasItem()
            and hud.itemLock:IsLocked(button.bag, button.slot) then
            -- The click did nothing (see updateAction). Say why.
            hud.itemLock:Warn(button.bag, button.slot)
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
    -- The secure action targets the underlying slot even when its visual position changes. It is the
    -- game's own item use, so an open trade, mail, bank or guild bank window takes the item. Gear is the
    -- exception, see clickSends.
    local action = "item"
    -- A locked item stays put. That also covers a waiting spell, which would disenchant it.
    if (button.card.context or SpellIsTargeting() or (GuildBankFrame and GuildBankFrame:IsShown()))
        and hud.itemLock:IsLocked(button.bag, button.slot) then
        action = nil
    end
    -- The click handles the item itself for the auction house's sell window, a vendor, and gear, see click.
    if auctionSellOpen() or clickSends(button) then action = nil end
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
        -- Holding Ctrl keeps the stack on the cursor, for dropping it somewhere particular. So does a
        -- window that takes items, as the split is probably meant for it.
        if not grouped() or card.context or IsControlKeyDown() then return end
        local info = containers.GetContainerItemInfo(self.bag, self.slot)
        if not info then return end
        local token = { itemID = info.itemID }
        card.splitFrom = token
        -- The cursor may not hold the stack yet. CURSOR_CHANGED places it then, and this gives up.
        C_Timer.After(1, function() if card.splitFrom == token then card.splitFrom = nil end end)
        if CursorHasItem() then placeSplit(card) end
    end

    button.border = hud:Tint(button, theme.border)
    button.border:SetAllPoints()
    local background = hud:Tint(button, theme.column, "BORDER")
    background:SetPoint("TOPLEFT", 1, -1)
    background:SetPoint("BOTTOMRIGHT", -1, 1)
    -- Slots of the reagent bag have a color of their own.
    button.reagent = reagentBag ~= nil and bag == reagentBag
    if button.reagent then background:SetColorTexture(unpack(theme.reagent or theme.column)) end
    if button.reagent then button.border:SetColorTexture(unpack(theme.reagentBorder or theme.border)) end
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

local borderArt = TEXTURE_ITEM_QUEST_BORDER or "Interface\\ContainerFrame\\UI-Icon-QuestBorder"
local bangArt = TEXTURE_ITEM_QUEST_BANG or "Interface\\ContainerFrame\\UI-Icon-QuestBang"

-- "starts" for an item that begins a quest, "item" for one a quest needs, nil for the rest.
local function questKind(bag, slot, itemID)
    local info = containers.GetContainerItemQuestInfo and containers.GetContainerItemQuestInfo(bag, slot)
    if info and info.questID and not info.isActive then return "starts" end
    if info and (info.isQuestItem or info.questID) then return "item" end
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if itemID and instant and select(6, instant(itemID)) == questClass then return "item" end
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
    local quest = item and questKind(button.bag, button.slot, item.itemID)
    if quest then
        button.border:SetColorTexture(unpack(questGold))
    elseif quality and item.quality > 1 then
        button.border:SetColorTexture(quality.r, quality.g, quality.b, 1)
    elseif button.reagent then
        button.border:SetColorTexture(unpack(theme.reagentBorder or theme.border))
    else
        button.border:SetColorTexture(unpack(theme.border))
    end
    -- The game's art for an item that starts a quest is a gold frame with an exclamation mark.
    if quest then button.quest:SetTexture(quest == "starts" and bangArt or borderArt) end
    button.quest:SetShown(quest ~= nil)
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

local function categoryOf(bag, slot, item)
    if not item then return "free" end
    if questKind(bag, slot, item.itemID) then return "quest" end
    if item.quality == 0 then return "junk" end
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local class = instant and select(6, instant(item.itemID))
    return classGroups[class] or "misc"
end

local function makeTitle(card, key)
    local title = CreateFrame("Button", nil, card.canvas)
    title:SetHeight(titleHeight)
    title.muffinNoFocus = true
    title.label = hud:Label(title, "", true)
    title.line = hud:Tint(title, theme.border, "ARTWORK")
    title.line:SetHeight(1)
    title:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    title:SetScript("OnClick", function(_, mouseButton)
        if CursorHasItem() then return end
        local state = hud.state
        if mouseButton == "RightButton" then
            -- Back to the usual order, best rarity first.
            if state.bagOrder then state.bagOrder[key] = nil end
        else
            state.bagCollapsed = state.bagCollapsed or {}
            state.bagCollapsed[key] = not state.bagCollapsed[key] or nil
        end
        requestArrange(card)
    end)
    title:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(groupNames[key])
        GameTooltip:AddLine("Click to collapse or expand.", 1, 1, 1)
        if key ~= "free" then GameTooltip:AddLine("Right-click to reset the order.", 1, 1, 1) end
        GameTooltip:Show()
    end)
    title:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    title:SetScript("OnHide", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    card.titles[key] = title
    return title
end

-- A title is a line of text with a rule running out from it, toward the screen edge on the right side.
local function placeTitle(title, y, width, text)
    title:SetWidth(width)
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", title:GetParent(), "TOPLEFT", 0, -y)
    title.label:SetText(text)
    title.label:ClearAllPoints()
    title.line:ClearAllPoints()
    if hud:IsRight() then
        title.label:SetPoint("RIGHT", title, "RIGHT", -2, 0)
        title.line:SetPoint("RIGHT", title.label, "LEFT", -5, 0)
        title.line:SetPoint("LEFT", title, "LEFT")
    else
        title.label:SetPoint("LEFT", title, "LEFT", 2, 0)
        title.line:SetPoint("LEFT", title.label, "RIGHT", 5, 0)
        title.line:SetPoint("RIGHT", title, "RIGHT")
    end
    title:Show()
end

-- The grid sorted into titled groups. Cells still stand for real slots, only where they are drawn changes.
local function arrangeGrouped(card, counts)
    local scroll, canvas = card.scroll, card.canvas
    local width, height = scroll:GetSize()
    if width <= 0 or height <= 0 then return end
    local slotSize, gap = getSlotGeometry(math.max(0, card.referenceBodyWidth - scrollbarGutter))
    slotSize = math.min(slotSize, width, height)
    local step = slotSize + gap
    local columns = math.max(1, math.floor((width + gap + 0.001) / step))
    local originX = hud:IsRight() and math.max(0, width - (columns * step - gap)) or 0
    local offset = scroll:GetVerticalScroll()

    local groups = {}
    card.shownOrder = {}
    for _, key in ipairs(groupOrder) do groups[key] = {} end
    for _, bag in ipairs(card.bagIDs) do
        local slots = card.slots[bag]
        for slot = 1, counts[bag] do
            local button = slots[slot] or makeSlot(card, bag, slot)
            slots[slot] = button
            local item = containers.GetContainerItemInfo(bag, slot)
            local list = groups[categoryOf(bag, slot, item)]
            list[#list + 1] = {
                button = button, bag = bag, slot = slot, itemID = item and item.itemID,
                quality = item and item.quality or 1,
                name = item and item.hyperlink and item.hyperlink:match("%[(.-)%]") or "",
            }
        end
        for slot = counts[bag] + 1, #slots do slots[slot]:Hide() end
    end

    local collapsed = hud.state.bagCollapsed or {}
    local y = 0
    for _, key in ipairs(groupOrder) do
        local list = groups[key]
        local title = card.titles[key]
        if #list == 0 then
            if title then title:Hide() end
        else
            -- Free cells stay in bag order, so the reagent bag's come last. The rest, best first.
            local rank = {}
            for index, id in ipairs(hud.state.bagOrder and hud.state.bagOrder[key] or {}) do rank[id] = index end
            if key ~= "free" then
                table.sort(list, function(a, b)
                    -- Items the player has put in order come first, in that order.
                    local ra, rb = rank[a.itemID] or math.huge, rank[b.itemID] or math.huge
                    if ra ~= rb then return ra < rb end
                    if a.quality ~= b.quality then return a.quality > b.quality end
                    if a.name ~= b.name then return a.name < b.name end
                    if a.bag ~= b.bag then return a.bag < b.bag end
                    return a.slot < b.slot
                end)
            end
            if y > 0 then y = y + groupGap end
            title = title or makeTitle(card, key)
            local shut = collapsed[key]
            -- The distinct items in the order shown, for dragging an item to a new place.
            local distinct, seen = {}, {}
            for _, entry in ipairs(list) do
                entry.button.group = key
                if entry.itemID and not seen[entry.itemID] then
                    seen[entry.itemID] = true
                    distinct[#distinct + 1] = entry.itemID
                end
            end
            card.shownOrder[key] = distinct
            placeTitle(title, y, width, string.format("%s  |cff8a8a8a%d%s|r", groupNames[key], #list, shut and "  (collapsed)" or ""))
            y = y + titleHeight + 2
            for index, entry in ipairs(list) do
                local button = entry.button
                if shut then
                    button:Hide()
                else
                    local column, row = (index - 1) % columns, math.floor((index - 1) / columns)
                    local x, top = originX + column * step, y + row * step
                    if button.gridSize ~= slotSize then
                        button:SetSize(slotSize, slotSize)
                        button.gridSize = slotSize
                    end
                    if button.gridX ~= x or button.gridY ~= top or button.gridIndex ~= -1 then
                        button:ClearAllPoints()
                        button:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, -top)
                        button.gridX, button.gridY, button.gridIndex = x, top, -1
                    end
                    updateSlot(button)
                    button:Show()
                end
            end
            if not shut then y = y + math.ceil(#list / columns) * step - gap end
        end
    end

    card.slotSize, card.step, card.columns, card.originX = slotSize, step, columns, originX
    card.groupedLast = true
    canvas:SetWidth(width)
    canvas:SetHeight(math.max(1, y))
    scroll:UpdateScrollChildRect()
    setScroll(card, offset)
end

local function arrange(card, counts, total)
    if grouped() then return arrangeGrouped(card, counts) end
    for _, title in pairs(card.titles) do title:Hide() end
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
    local geometryChanged = card.groupedLast or card.slotSize ~= slotSize or card.step ~= step
        or card.columns ~= columns or card.originX ~= originX
    card.groupedLast = false
    local index = 0
    -- Grid order follows the actual bag and slot order, including empty cells.
    for _, bag in ipairs(card.bagIDs) do
        local slots = card.slots[bag]
        local count = counts[bag]
        for slot = 1, count do
            local button = slots[slot] or makeSlot(card, bag, slot)
            slots[slot] = button
            button.group = nil
            if button.gridIndex ~= index or geometryChanged then
                local column = index % columns
                local row = math.floor(index / columns)
                button:SetSize(slotSize, slotSize)
                button.gridSize, button.gridX = slotSize, nil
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

function requestArrange(card)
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
        if grouped() then return setScroll(card, scroll:GetVerticalScroll() + distance) end
        local rows = (scroll:GetVerticalScroll() + distance) / card.step
        setScroll(card, (distance > 0 and math.ceil(rows - 0.01) or math.floor(rows + 0.01)) * card.step)
    end
    card.scroll, card.canvas, card.slots, card.bagIDs, card.titles = scroll, canvas, {}, {}, {}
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
        "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
    }) do
        events:RegisterEvent(event)
    end
    -- Which of the other windows are open.
    local openWindows = {}
    local function windowChanged()
        -- Walking off closes these windows, so a step is when a missed close is noticed.
        if card.context then events:RegisterEvent("PLAYER_STARTED_MOVING")
        else events:UnregisterEvent("PLAYER_STARTED_MOVING") end
        followWindow(card.context ~= nil)
        hud:SetBagWindow(card.context ~= nil)
        hud:OutOfCombat("bagItemActions", function()
            for _, slots in pairs(card.slots) do
                for _, button in ipairs(slots) do updateAction(button) end
            end
        end)
    end
    -- The game does not always say that a window closed. Believing it open would keep the controller's
    -- right trigger, the sections and the right-click in their window state for good.
    function hud:CheckBagWindow()
        if not card.context then return false end
        for kind in pairs(openWindows) do
            local frame = _G[otherWindows[kind]]
            if not (frame and frame:IsShown()) and not interacting(kind) then openWindows[kind] = nil end
        end
        local context = card.context
        if not stillOpen(context) then context = next(openWindows) and "window" or nil end
        if context ~= card.context then
            card.context = context
            windowChanged()
        end
        return context ~= nil
    end
    for event in pairs(interactionPanels) do events:RegisterEvent(event) end
    events:SetScript("OnEvent", function(_, event, kind)
        local context = interactionPanels[event]
        if event == "CURSOR_CHANGED" then
            if CursorHasItem() then
                if card.splitFrom then placeSplit(card) end
            else
                card.dragFrom = nil
            end
        end
        -- A reload or logout with a window open leaves the sections to be put back here.
        if event == "PLAYER_ENTERING_WORLD" then
            openWindows = {}
            local wasOpen = card.context
            card.context = nil
            -- Zoning closes the window too, and the trigger goes back with it.
            if wasOpen then windowChanged() else followWindow(false) end
        end
        if event == "PLAYER_STARTED_MOVING" then
            hud:CheckBagWindow()
            return
        end
        if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_MONEY" then updateMoney(card) end
        if event == "PLAYER_MONEY" then return end
        if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
            if not otherWindows[kind] then return end
            openWindows[kind] = event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or nil
            -- A vendor, mail, bank, auction or trade window that is also open keeps its own meaning.
            if card.context and card.context ~= "window" then return end
            card.context = next(openWindows) and "window" or nil
            windowChanged()
        elseif context then
            card.context = context ~= true and context or nil
            if not card.context and next(openWindows) then card.context = "window" end
            windowChanged()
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
        hud:AddSettingCheckbox(page, "bagGroups", "Group items by category", true,
            function() return state.bagGroups ~= false end,
            function(value)
                state.bagGroups = value
                hud:Layout()
            end)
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
            -- Sorting moves items between real slots, which only shows when the grid is not grouped.
            card.sort:SetShown(visible and not grouped())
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
