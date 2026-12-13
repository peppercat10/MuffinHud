local _, hud = ...
local containers = C_Container

-- Alt+right-click locks an item so that it cannot be sold, dropped, traded, mailed or auctioned until
-- it is unlocked. A lock is on that one copy, known by its unique id wherever it moves.
-- Widgets/Bags.lua refuses to pick a locked item up or sell it, and this file holds locked items fast
-- while a vendor is open.
local lock = {}
hud.itemLock = lock

local held, merchantOpen = {}, false

local function items()
    local state = hud.state
    state.lockedCopies = state.lockedCopies or {}
    -- An earlier version locked by item type, which caught every copy.
    state.lockedItems, state.importedLocks = nil, nil
    return state.lockedCopies
end

-- The unique id of the item in a slot, or nil where the slot is empty.
local function copyIn(bag, slot)
    if not (C_Item and C_Item.GetItemGUID and ItemLocation) then return end
    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    if C_Item.DoesItemExist(location) then return C_Item.GetItemGUID(location) end
end

function lock:IsLocked(bag, slot)
    local id = copyIn(bag, slot)
    return id ~= nil and items()[id] == true
end

local function name(bag, slot)
    return containers.GetContainerItemLink(bag, slot) or "That item"
end

-- Says why nothing happened.
function lock:Warn(bag, slot)
    UIErrorsFrame:AddMessage(name(bag, slot) .. " is locked. Alt+right-click unlocks it.", 1, 0.3, 0.3)
end

local function release()
    for _, location in pairs(held) do
        pcall(C_Item.UnlockItem, location)
    end
    held = {}
end

-- At a vendor, locked items are locked in the game's own sense, as an item on the cursor is, so that
-- neither Sell All Junk nor another addon can sell them.
local function hold()
    if not (merchantOpen and C_Item and C_Item.LockItem and ItemLocation) then return end
    release()
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        for slot = 1, containers.GetContainerNumSlots(bag) do
            if lock:IsLocked(bag, slot) then
                local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
                if pcall(C_Item.LockItem, location) then held[#held + 1] = location end
            end
        end
    end
end

-- The game will not sort around a held item, so they go free until the bags have settled.
function lock:Sort(sort)
    release()
    sort()
    if merchantOpen then C_Timer.After(2, hold) end
end

function lock:Toggle(bag, slot)
    local id = copyIn(bag, slot)
    if not id then return end
    local locked = not items()[id]
    items()[id] = locked or nil
    print("MuffinHud: " .. name(bag, slot) .. (locked and " locked." or " unlocked."))
    hold()
    if self.onChange then self.onChange() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("MERCHANT_SHOW")
events:RegisterEvent("MERCHANT_CLOSED")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:SetScript("OnEvent", function(_, event)
    if not hud.state then return end
    if event == "MERCHANT_SHOW" then
        merchantOpen = true
        hold()
    elseif event == "MERCHANT_CLOSED" then
        merchantOpen = false
        release()
    elseif merchantOpen then
        hold()
    end
end)
