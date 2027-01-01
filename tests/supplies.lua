local test = ...
local fire, reload, messages = test.fire, test.reload, test.messages
local names = { "C_Item", "C_Container", "C_TooltipInfo", "C_MerchantFrame", "GetTime", "GetMoney", "GetMerchantNumItems",
    "GetMerchantItemID", "GetMerchantItemMaxStack", "BuyMerchantItem", "InCombatLockdown", "UnitIsDeadOrGhost",
    "UnitCastingInfo", "UnitChannelInfo", "GetCursorInfo", "ClearCursor", "SpellIsTargeting", "LOCKED", "NUM_BAG_SLOTS" }
local old = {}
for _, name in ipairs(names) do old[name] = _G[name] end

local ARROW, WATER, POLE, CLAM, BOX, TOKEN = 1, 2, 3, 4, 5, 6
local now, money, bags, vendor, calls, opened = 100, 100000, {}, {}, {}, {}
local combat, channel, free, cursor, delivering = false, false, 5, nil, true
local stacks = { [ARROW] = 200, [WATER] = 20, [POLE] = 1, [CLAM] = 20, [BOX] = 1, [TOKEN] = 20 }
local function count(id)
    local total = 0
    for _, item in pairs(bags) do if item.itemID == id then total = total + item.stackCount end end
    return total
end
local function setCount(id, amount, extra)
    for slot, item in pairs(bags) do if item.itemID == id then bags[slot] = nil end end
    if amount > 0 then
        bags[id] = { itemID = id, stackCount = amount }
        for key, value in pairs(extra or {}) do bags[id][key] = value end
    end
end
NUM_BAG_SLOTS, LOCKED = 0, "Locked"
GetTime = function() return now end
GetMoney = function() return money end
InCombatLockdown = function() return combat end
UnitIsDeadOrGhost = function() return false end
UnitCastingInfo = function() end
UnitChannelInfo = function() return channel and "Fishing" or nil end
SpellIsTargeting = function() return false end
GetCursorInfo = function() if cursor then return table.unpack(cursor) end end
ClearCursor = function() cursor = nil end
C_Item = {
    GetItemCount = count,
    GetItemNameByID = function(id) return "Item" .. id end,
    GetItemIconByID = function(id) return 1000 + id end,
    GetItemInfo = function(id) return "Item" .. id, nil, 1, 1, 1, "", "", stacks[id] end,
    RequestLoadItemDataByID = function() end,
}
C_Container = {
    GetContainerNumSlots = function() return 10 end,
    GetContainerItemID = function(_, slot) return bags[slot] and bags[slot].itemID end,
    GetContainerItemInfo = function(_, slot) return bags[slot] end,
    GetContainerNumFreeSlots = function() return free, 0 end,
    UseContainerItem = function(_, slot) opened[#opened + 1] = bags[slot].itemID end,
}
C_TooltipInfo = { GetBagItem = function(_, slot)
    return { lines = { { leftText = "Name" }, { leftText = bags[slot].boxLocked and LOCKED or "Open" } } }
end }
GetMerchantNumItems = function() return #vendor end
GetMerchantItemID = function(i) return vendor[i] and vendor[i].id end
GetMerchantItemMaxStack = function(i) return stacks[vendor[i].id] end
C_MerchantFrame = { GetItemInfo = function(i)
    local item = vendor[i]
    if item.unloaded then return end
    return { price = item.price, stackCount = item.count or 1, numAvailable = item.available or -1,
        isPurchasable = true, hasExtendedCost = item.extended or false }
end }
BuyMerchantItem = function(i, quantity)
    local item = vendor[i]
    calls[#calls + 1] = { id = item.id, quantity = quantity }
    assert(not quantity or (item.count or 1) == 1, "Bundles must be bought without a quantity")
    money = money - item.price * (quantity or 1)
    if delivering then setCount(item.id, count(item.id) + (quantity or item.count or 1)) end
end

local mod, addon = reload()
assert(mod.enabled and #mod.db.items == 0)
local function tick(seconds)
    for _ = 1, math.ceil(seconds / 0.1) do
        now = now + 0.1
        if mod.updater:IsShown() then mod.updater.scripts.OnUpdate(mod.updater, 0.1) end
    end
end
local function said(text)
    for _, message in ipairs(messages) do if message:find(text, 1, true) then return true end end
    return false
end
local function clear() for i = #messages, 1, -1 do messages[i] = nil end; calls = {} end
local function visit(items, seconds)
    clear()
    vendor = items
    fire("MERCHANT_SHOW")
    tick(seconds or 8)
    fire("MERCHANT_CLOSED")
    tick(6)
end
tick(3)
assert(not mod.updater:IsShown(), "The updater runs without work")

-- Adding items, and the settings page.
mod:AddItem(ARROW); mod:AddItem(ARROW)
assert(#mod.db.items == 1 and mod.db.items[1].keep == 200 and mod.db.items[1].warn == 50)
mod:AddItem(WATER)
local row = mod.rows[2]
assert(row:IsShown() and row.item.id == WATER and row.keep:GetText() == "20")
row.keepMore.scripts.OnClick()
assert(row.item.keep == 25)
row.keep:SetFocus(); row.keep:SetText("23"); row.keep:ClearFocus()
assert(row.item.keep == 23)
row.keepLess.scripts.OnClick()
assert(row.item.keep == 20, "Steps do not land on round amounts")
row.keep:SetFocus(); row.keep:SetText("junk"); row.keep:ClearFocus()
assert(row.item.keep == 20 and row.keep:GetText() == "20")
cursor = { "item", POLE }
mod.dropBox.scripts.OnReceiveDrag()
assert(mod.db.items[3].id == POLE and mod.db.items[3].keep == 1 and mod.db.items[3].warn == 1 and not cursor)
mod.rows[2].keep:SetFocus(); mod.rows[2].keep:SetText("40")
mod.rows[1].remove.scripts.OnClick()
assert(#mod.db.items == 2 and mod.db.items[1].id == WATER and mod.db.items[1].keep == 40 and mod.db.items[2].keep == 1)
assert(not mod.rows[3]:IsShown())
mod:RemoveItem(POLE); mod:RemoveItem(WATER)

-- Bundles are bought whole, one call each.
mod:AddItem(ARROW)
mod.db.items[1].keep = 500
setCount(ARROW, 50)
visit({ { id = POLE, price = 5 }, { id = ARROW, price = 10, count = 200 } })
assert(#calls == 3 and calls[1].quantity == nil and count(ARROW) == 650)
assert(said("Bought 600 Item1 for 30c."), messages[#messages])
visit({ { id = ARROW, price = 10, count = 200 } })
assert(#calls == 0 and #messages == 0, "Bought an item that was already stocked")

-- Singles use at most one stack per call.
mod:RemoveItem(ARROW); mod:AddItem(WATER)
mod.db.items[1].keep = 45
visit({ { id = WATER, price = 100 } })
assert(#calls == 3 and calls[1].quantity == 20 and calls[3].quantity == 5 and count(WATER) == 45)

-- Money, limited stock, other currencies.
setCount(WATER, 0)
money = 1050
visit({ { id = WATER, price = 100 } })
assert(count(WATER) == 10 and said("Not enough money"))
money = 100000
visit({ { id = WATER, price = 100, available = 3 } })
assert(count(WATER) == 13)
visit({ { id = WATER, price = 0, extended = true } })
assert(#calls == 0)

-- Late deliveries and vendor updates never buy twice; what did not arrive is reported.
setCount(WATER, 25)
delivering = false
clear()
vendor = { { id = WATER, price = 100 } }
fire("MERCHANT_SHOW")
for _ = 1, 10 do tick(1); fire("MERCHANT_UPDATE") end
assert(#calls == 1 and calls[1].quantity == 20 and said("20 of 20 Item2 did not arrive"))
fire("MERCHANT_CLOSED"); tick(1)
delivering = true

-- Items the vendor loads late are bought on its update.
clear()
vendor = { { id = WATER, price = 100, unloaded = true } }
fire("MERCHANT_SHOW"); tick(1)
assert(#calls == 0)
vendor[1].unloaded = false
fire("MERCHANT_UPDATE"); tick(1)
assert(#calls == 1 and count(WATER) == 45)
fire("MERCHANT_CLOSED"); tick(1)
assert(not mod.updater:IsShown())

-- Also after another purchase has already been reported.
mod:AddItem(POLE); setCount(WATER, 25); clear()
vendor = { { id = WATER, price = 100 }, { id = POLE, price = 5, unloaded = true } }
fire("MERCHANT_SHOW"); tick(2)
assert(#calls == 1 and said("Bought 20 Item2"))
vendor[2].unloaded = false
fire("MERCHANT_UPDATE"); tick(2)
assert(#calls == 2 and count(POLE) == 1 and said("Bought 1 Item3"))
fire("MERCHANT_CLOSED"); tick(1)
assert(not mod.updater:IsShown())
mod:RemoveItem(POLE)

-- Leaving, disabling or switching it off stops the rest.
setCount(WATER, 0)
visit({ { id = WATER, price = 100 } }, 0.2)
assert(#calls == 1 and count(WATER) == 20 and said("Bought 20 Item2 for 20s."), "Buying went on after leaving")
clear(); setCount(WATER, 0)
fire("MERCHANT_SHOW"); tick(0.2)
assert(addon:DisableModule("m_supplies", true))
tick(3)
assert(#calls == 1 and not mod.display:IsShown())
assert(addon:EnableModule("m_supplies", true))
fire("MERCHANT_CLOSED"); tick(3)

-- Buy is set for each item, and unchecking it stops what is still queued.
local buy = mod.rows[1].buy
assert(buy:GetChecked() == true, "New items are not bought by default")
buy:SetChecked(false); buy.scripts.OnClick(buy)
mod:AddItem(POLE); setCount(POLE, 0)
visit({ { id = WATER, price = 100 }, { id = POLE, price = 5 } })
assert(#calls == 1 and calls[1].id == POLE, "Buy did not apply to its own item")
mod:RemoveItem(POLE)
assert(buy:GetChecked() == false)
buy:SetChecked(true); buy.scripts.OnClick(buy)
clear(); fire("MERCHANT_SHOW"); tick(0.2)
buy:SetChecked(false); buy.scripts.OnClick(buy)
tick(3)
assert(#calls == 1, "Buying went on after unchecking the item")
fire("MERCHANT_CLOSED"); tick(1)

-- One warning until restocked; the icon follows the count.
setCount(WATER, 20); fire("BAG_UPDATE_DELAYED"); clear()
assert(not mod.display:IsShown())
setCount(WATER, 4); fire("BAG_UPDATE_DELAYED")
assert(#messages == 1 and said("Item2, 4 left") and mod.display:IsShown() and mod.icons[1].count:GetText() == "4")
setCount(WATER, 3); fire("BAG_UPDATE_DELAYED")
assert(#messages == 1 and mod.icons[1].count:GetText() == "3")
m_utilsSuppliesWarnIcons:SetChecked(false); m_utilsSuppliesWarnIcons.scripts.OnClick(m_utilsSuppliesWarnIcons)
assert(not mod.display:IsShown())
m_utilsSuppliesWarnIcons:SetChecked(true); m_utilsSuppliesWarnIcons.scripts.OnClick(m_utilsSuppliesWarnIcons)
mod.icons[1].scripts.OnDragStart()
mod.display.centerX, mod.display.centerY = 1000, 500
mod.icons[1].scripts.OnDragStop()
assert(mod.db.position.x == 40 and mod.db.position.y == -40)
mod.db.lockIcons = true
mod.icons[1].scripts.OnDragStart()
assert(not mod.display.moving)
setCount(WATER, 20); fire("BAG_UPDATE_DELAYED")
assert(not mod.display:IsShown())
setCount(WATER, 1); fire("BAG_UPDATE_DELAYED")
assert(#messages == 2, "No new warning after restocking")

-- Containers: only looted ones, one at a time.
local function loot(id, amount, extra)
    fire("LOOT_READY"); fire("LOOT_OPENED")
    extra = extra or {}; extra.hasLoot = true
    setCount(id, amount, extra)
    fire("LOOT_CLOSED"); fire("BAG_UPDATE_DELAYED")
end
local function finishOpening(id, left)
    fire("LOOT_OPENED"); setCount(id, left, { hasLoot = true })
    fire("LOOT_CLOSED"); fire("BAG_UPDATE_DELAYED")
end
now = now + 10
setCount(CLAM, 2, { hasLoot = true }); fire("BAG_UPDATE_DELAYED"); tick(2)
assert(#opened == 0, "Opened a container that was not looted")
loot(CLAM, 4)
tick(0.3); assert(#opened == 0)
tick(0.5); assert(#opened == 1)
finishOpening(CLAM, 3); tick(1); assert(#opened == 2)
finishOpening(CLAM, 2); tick(10)
assert(#opened == 2 and not mod.updater:IsShown(), "Opened clams that were there before")

local function blocked(start, stop, reason)
    opened = {}
    start(); loot(CLAM, count(CLAM) + 1); tick(4)
    assert(#opened == 0, "Opened a container " .. reason)
    stop(); tick(1)
    assert(#opened == 1, "Did not open a container after waiting: " .. reason)
    finishOpening(CLAM, count(CLAM) - 1); tick(1)
end
blocked(function() combat = true end, function() combat = false end, "in combat")
blocked(function() channel = true end, function() channel = false end, "while fishing")
blocked(function() free = 0 end, function() free = 5 end, "with full bags")

opened = {}
combat = true; loot(CLAM, 3); vendor = {}; fire("MERCHANT_SHOW"); combat = false; tick(4)
assert(#opened == 0, "Sold a container at a vendor")
fire("MERCHANT_CLOSED"); tick(1)
assert(#opened == 1)
finishOpening(CLAM, 0); tick(1)

-- The game can learn only later that a new item is a container, also while you fight. Other loot is soon forgotten.
opened = {}
combat = true; loot(CLAM, 1); bags[CLAM].hasLoot = false; tick(2)
bags[CLAM].hasLoot = true; tick(4); combat = false; tick(1)
assert(#opened == 1, "Missed a container whose details came late")
finishOpening(CLAM, 0); tick(1)
loot(TOKEN, 1); bags[TOKEN].hasLoot = false; tick(8)
assert(#opened == 1 and not mod.updater:IsShown(), "Kept watching an item that is not a container")
setCount(TOKEN, 0); fire("BAG_UPDATE_DELAYED")

-- A refused opening is tried again, but not for ever.
opened = {}
loot(CLAM, 1); tick(1); assert(#opened == 1)
tick(3.5); assert(#opened == 2, "A refused opening was not tried again")
for _ = 1, 6 do tick(3.5) end
assert(#opened == 3 and not mod.updater:IsShown(), "Kept opening a container that does not open")
setCount(CLAM, 0); fire("BAG_UPDATE_DELAYED")
now = now + 10

opened = {}
loot(BOX, 1, { boxLocked = true }); tick(4)
assert(#opened == 0 and not mod.updater:IsShown(), "Tried to open a locked box")
fire("BAG_UPDATE_DELAYED")
now = now + 10
mod.db.openContainers = false
loot(CLAM, 1); tick(4)
assert(#opened == 0)
mod.db.openContainers = nil

assert(mod.addDropdown.configRow.width == 740, "A controller cannot reach Add item")

-- The add menu offers the last vendor's items and stackable bag items, without listed ones.
vendor = { { id = POLE, price = 5 }, { id = WATER, price = 1 } }
setCount(WATER, 20)
fire("MERCHANT_SHOW"); fire("MERCHANT_CLOSED")
local entries = {}
mod.addDropdown.configMenu(nil, { CreateButton = function(_, text, run) entries[#entries + 1] = { text = text, run = run } end })
assert(entries[1].text:find("Item3", 1, true) and entries[1].text:find("Vendor", 1, true))
for _, entry in ipairs(entries) do assert(not entry.text:find("Item2", 1, true)) end
entries[1].run()
assert(mod.db.items[2].id == POLE)

-- Reload keeps the settings, and does not warn before the bags have loaded.
clear(); setCount(WATER, 0)
assert(mod.db.items[1].buy == false)
mod = reload(m_utilsDB)
assert(#mod.db.items == 2 and mod.db.items[1].keep == 45 and mod.db.items[1].buy == false
    and mod.rows[1].buy:GetChecked() == false and mod.db.position.x == 40 and mod.db.lockIcons)
assert(mod.display.point[4] == 40)
fire("BAG_UPDATE_DELAYED")
assert(not said("left."))
setCount(WATER, 45); setCount(POLE, 1)
tick(3)
assert(not said("left.") and not mod.display:IsShown())

for _, name in ipairs(names) do _G[name] = old[name] end
