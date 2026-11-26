local test = ...
local saved = {}
for _, name in ipairs({ "C_Container", "C_Item", "C_TooltipInfo", "ItemLocation", "UnitLevel",
    "InCombatLockdown", "GetCursorInfo", "ClearCursor", "PickupInventoryItem", "EquipCursorItem",
    "GetMacroInfo", "GetNumMacros", "CreateMacro", "EditMacro", "PickupMacro" }) do
    saved[name] = _G[name]
end
local bags, inventory, macros = { [0] = {} }, {}, {}
local cursor, origin, combat, staffUsable, blockEquip, afterEquip
local scans, equips, edits, creates, picked = 0, 0, 0, 0
local level = 60
local serial = 0
local function Item(id, equipLoc, text, options)
    serial = serial + 1
    local item = {
        id = id, guid = "Item-" .. serial, bound = true, equipLoc = equipLoc,
        class = 2,
        level = 40, rarity = 2, minLevel = 1, text = text or {},
    }
    if equipLoc == "INVTYPE_SHIELD" or equipLoc == "INVTYPE_HOLDABLE" then item.class = 4 end
    for key, value in pairs(options or {}) do item[key] = value end
    return item
end
local function At(location)
    if location.bag then return (bags[location.bag] or {})[location.slot] end
    return inventory[location.slot]
end
local function Put(location, item)
    if location.bag then bags[location.bag][location.slot] = item
    else inventory[location.slot] = item end
end
ItemLocation = {
    CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end,
    CreateFromEquipmentSlot = function(_, slot) return { slot = slot } end,
}
local function Link(item) return "item:" .. item.id end
local function ByLink(link)
    for _, item in pairs(inventory) do if Link(item) == link then return item end end
    for _, bag in pairs(bags) do
        for _, item in pairs(bag) do if item and Link(item) == link then return item end end
    end
    error("Unknown instance " .. tostring(link))
end
UnitLevel = function() return level end
InCombatLockdown = function() return combat end
local requested = {}
C_Item = {
    DoesItemExist = function(location) return At(location) ~= nil and At(location) ~= false end,
    IsBound = function(location) return At(location) and At(location).bound end,
    IsLocked = function(location) return At(location) and At(location).locked end,
    GetItemID = function(location) return At(location) and At(location).id end,
    GetItemGUID = function(location) return At(location) and At(location).guid end,
    GetItemLink = function(location) return At(location) and Link(At(location)) end,
    GetItemInfo = function(link)
        local item = ByLink(link)
        if item.unloaded then return end
        return "Item " .. item.id, link, item.rarity, item.level, item.minLevel, nil, nil, 1,
            item.equipLoc, nil, nil, item.class, item.subclass or 0
    end,
    -- Ordinary equipped weapons/shields are equippable but have no "Use"
    -- action. This reproduces the values reported by the Forever client.
    IsUsableItem = function() return false end,
    IsEquippableItem = function(link) return not ByLink(link).notEquippable end,
    RequestLoadItemDataByID = function(id) requested[id] = true end,
}
C_Container = {
    GetContainerNumSlots = function(bag)
        assert(not combat and bag >= 0 and bag <= 4, "Scanned in combat or searched the bank")
        scans = scans + 1
        return #(bags[bag] or {})
    end,
    GetContainerItemInfo = function() error("Equipment scanned consumables without opting in") end,
    PickupContainerItem = function(bag, slot)
        assert(not cursor and not combat)
        origin = { bag = bag, slot = slot }
        cursor = At(origin)
        assert(cursor and cursor.bound == true, "Picked up an unbound item")
        Put(origin, nil)
    end,
}
C_TooltipInfo = {}
local function Tooltip(item)
    if item.noTooltip then return end
    local lines = {}
    for _, text in ipairs(item.text) do
        lines[#lines + 1] = type(text) == "table" and text or { leftText = text }
    end
    if item.unusable or (item.subclass == 10 and not staffUsable) then
        lines[#lines + 1] = {
            leftText = "Requires trained weapon proficiency", leftColor = { r = 1, g = 0.1, b = 0.1 },
        }
    end
    return { lines = lines }
end
C_TooltipInfo.GetBagItem = function(bag, slot) return Tooltip(bags[bag][slot]) end
C_TooltipInfo.GetInventoryItem = function(_, slot) return Tooltip(inventory[slot]) end
GetCursorInfo = function()
    if cursor == "macro" then return "macro", picked end
    if cursor then return "item", cursor.id, Link(cursor) end
end
ClearCursor = function()
    if cursor and cursor ~= "macro" then
        assert(origin and not At(origin), "Displaced item lost its source")
        Put(origin, cursor)
    end
    cursor, origin = nil, nil
end
PickupInventoryItem = function(slot)
    assert(not cursor and not combat)
    origin = { slot = slot }
    cursor, inventory[slot] = inventory[slot], nil
    assert(cursor.bound == true)
end
EquipCursorItem = function(slot)
    assert(not combat and cursor and cursor.bound == true, "Equipped without verified binding")
    equips = equips + 1
    if blockEquip then return end
    inventory[slot], cursor = cursor, inventory[slot]
    if afterEquip then afterEquip() end
end
GetMacroInfo = function(index)
    local macro = macros[index]
    if macro then return macro.name, 134400, macro.body end
end
GetNumMacros = function()
    local count = 0
    for index in pairs(macros) do if index <= 120 then count = count + 1 end end
    return count, macros[121] and 1 or 0
end
CreateMacro = function(name, _, body, perCharacter)
    assert(not combat)
    local index = perCharacter and 121 or #macros + 1
    macros[index] = { name = name, body = body }
    creates = creates + 1
    return index
end
EditMacro = function(index, name, icon, body)
    assert(not combat and name == nil and icon == nil)
    macros[index].body = body
    edits = edits + 1
end
PickupMacro = function(index) picked, cursor = index, "macro" end

local sword = Item(100, "INVTYPE_WEAPON", { "(20.0 damage per second)" })
local shield = Item(200, "INVTYPE_SHIELD", { "1,000 Armor" })
local twoHand = Item(300, "INVTYPE_2HWEAPON", { "(35.5 damage per second)" })
local healer = Item(400, "INVTYPE_WEAPONMAINHAND", {
    "(10.0 damage per second)", "+12 Intellect",
    "Equip: Increases healing done by spells and effects by up to 55.",
})
local offhand = Item(500, "INVTYPE_HOLDABLE", {
    "+7 Intellect", "Equip: Restores 4 mana per 5 sec.",
})
local staff = Item(600, "INVTYPE_2HWEAPON", {
    "(30.0 damage per second)", "Equip: Increases healing done by spells and effects by up to 70.",
}, { subclass = 10 })
local unbound = Item(100, "INVTYPE_WEAPON", { "(999.0 damage per second)" }, { bound = false })
local unknownBound = Item(700, "INVTYPE_2HWEAPON", { "(999.0 damage per second)" })
unknownBound.bound = nil
bags[0] = { sword, shield, twoHand, healer, offhand, staff, unbound, unknownBound }
local mod, addon = test.reload(nil)
assert(scans == 0 and equips == 0 and creates == 0, "Login scanned or equipped without opting in")
assert(next(mod._slashKeys) == nil)
local best = mod:FindBestEquipment()
assert(best.Best1HandShield and best.Best2Hand,
    "Bound equippable weapons/shields were rejected because IsUsableItem is false")
assert(best.Best1HandShield.main.guid == sword.guid and best.Best1HandShield.off.guid == shield.guid)
assert(best.Best2Hand.main.guid == twoHand.guid)
assert(best.Best1HandOffhand.main.guid == healer.guid and best.Best1HandOffhand.off.guid == offhand.guid)
assert(not best.BestStaff, "Paladin selected an unusable staff")
staffUsable = true
assert(mod:FindBestEquipment().BestStaff.main.guid == staff.guid)
staffUsable = false
bags[4], bags[5] = { twoHand }, { unknownBound }
bags[0] = { sword, shield }
assert(mod:FindBestEquipment().Best2Hand.main.guid == twoHand.guid, "Last carried bag was skipped")
bags[4], bags[5] = nil, nil
bags[0] = { sword, shield, twoHand, healer, offhand, staff, unbound, unknownBound }

-- The exact bound copy is picked up, not the unbound copy with the same item ID.
mod:EquipBest("Best1HandShield")
assert(inventory[16] == sword and inventory[17] == shield and not cursor)
assert(bags[0][7] == unbound and unbound.bound == false and equips == 2)
local before = equips
mod:EquipBest("Best1HandShield")
assert(equips == before, "Tied equipped gear was needlessly swapped")
mod:EquipBest("Best1HandOffhand")
assert(inventory[16] == healer and inventory[17] == offhand)
assert(bags[0][4] == sword and bags[0][5] == shield, "Displaced gear was not returned to bags")

-- Re-evaluate at the press, not just at preview/event time; no binding fallback.
inventory, bags[0] = {}, { unbound, unknownBound }
before = equips
mod:EquipBest("Best2Hand")
assert(equips == before and not cursor)
test.lastMessageContains("already-bound")
bags[0] = { sword } -- incomplete pairs must not partially equip
mod:EquipBest("Best1HandShield")
assert(equips == before)
local isBound = C_Item.IsBound
C_Item.IsBound = nil
assert(next(mod:FindBestEquipment()) == nil, "Missing binding API did not fail closed")
C_Item.IsBound = isBound

-- All usability gates apply to the actual item, and loaded data is retried.
local locked = Item(800, "INVTYPE_2HWEAPON", { "(999.0 damage per second)" }, { locked = true })
local tooHigh = Item(801, "INVTYPE_2HWEAPON", { "(999.0 damage per second)" }, { minLevel = 61 })
local unusable = Item(802, "INVTYPE_2HWEAPON", { "(999.0 damage per second)" }, { unusable = true })
local unloaded = Item(803, "INVTYPE_2HWEAPON", { "(999.0 damage per second)" }, { unloaded = true })
local noTooltip = Item(804, "INVTYPE_2HWEAPON", {}, { noTooltip = true })
local notEquippable = Item(805, "INVTYPE_2HWEAPON", { "(999.0 damage per second)" }, { notEquippable = true })
local wrongWeaponType = Item(806, "INVTYPE_2HWEAPON", {
    "(999.0 damage per second)",
    { leftText = "Two-Hand", rightText = "Staves", rightColor = { r = 1, g = 0.1, b = 0.1 } },
})
local wrongClass = Item(807, "INVTYPE_2HWEAPON", {
    "(999.0 damage per second)",
    { leftText = "Classes: Warrior", leftColor = { r = 1, g = 0.1, b = 0.1 } },
})
bags[0] = { twoHand, locked, tooHigh, unusable, unloaded, noTooltip, notEquippable, wrongWeaponType, wrongClass }
assert(mod:FindBestEquipment().Best2Hand.main.guid == twoHand.guid and requested[803])
local restrictedShield = Item(808, "INVTYPE_SHIELD", {
    "9,999 Armor", { leftText = "Requires Shields", leftColor = { r = 1, g = 0.1, b = 0.1 } },
})
bags[0] = { sword, shield, restrictedShield }
assert(mod:FindBestEquipment().Best1HandShield.off.guid == shield.guid,
    "Shield with an unmet requirement was selected")

-- Healing priority is lexicographic, not item level or a weighted score.
local function HealingWinner(a, b)
    bags[0], inventory = { a, b, offhand }, {}
    return mod:FindBestEquipment().Best1HandOffhand.main.guid
end
local combined = Item(900, "INVTYPE_WEAPON", {
    "Equip: Increases damage and healing done by magical spells and effects by up to 56.",
}, { level = 1, rarity = 1 })
assert(HealingWinner(healer, combined) == combined.guid, "+healing lost priority")
local intelligence = Item(901, "INVTYPE_WEAPON", { "+13 Intellect", "Healing Spells +55" })
assert(HealingWinner(healer, intelligence) == intelligence.guid, "Healing enchant or Intellect not counted")
local crit = Item(902, "INVTYPE_WEAPON", {
    "Healing Spells +55", "+13 Intellect", "Equip: Improves your chance to get a critical strike with spells by 1%.",
})
assert(HealingWinner(intelligence, crit) == crit.guid)
local regen = Item(903, "INVTYPE_WEAPON", {
    "Healing Spells +55", "+13 Intellect",
    "Equip: Improves your chance to get a critical strike with spells by 1%.", "Equip: Restores 5 mana per 5 sec.",
})
assert(HealingWinner(crit, regen) == regen.guid)
local higherLevel = Item(904, "INVTYPE_WEAPON", regen.text, { level = 41, rarity = 1 })
assert(HealingWinner(regen, higherLevel) == higherLevel.guid)
local rarer = Item(905, "INVTYPE_WEAPON", regen.text, { level = 41, rarity = 4 })
assert(HealingWinner(higherLevel, rarer) == rarer.guid)
local betterShield = Item(906, "INVTYPE_SHIELD", { "1,001 Armor", "+99 Intellect" }, { level = 1 })
bags[0] = { sword, shield, betterShield }
assert(mod:FindBestEquipment().Best1HandShield.off.guid == betterShield.guid, "Shield was not ranked by armor")
local weakerWeapon = Item(907, "INVTYPE_2HWEAPON", { "(35.4 damage per second)" }, { level = 99, rarity = 4 })
bags[0] = { twoHand, weakerWeapon }
assert(mod:FindBestEquipment().Best2Hand.main.guid == twoHand.guid, "DPS lost priority to item level")

-- Recheck binding/identity between the two swaps, not only during selection.
bags[0], inventory = { sword, shield }, {}
afterEquip = function() shield.bound = false end
before = equips
mod:EquipBest("Best1HandShield")
assert(equips == before + 1 and inventory[16] == sword and inventory[17] == nil)
assert(bags[0][2] == shield and not cursor)
afterEquip, shield.bound = nil, true
bags[0], inventory = { sword, shield }, {}
local replacement = Item(shield.id, "INVTYPE_SHIELD", { "1,000 Armor" }, { bound = false })
afterEquip = function() bags[0][2] = replacement end
before = equips
mod:EquipBest("Best1HandShield")
assert(equips == before + 1 and bags[0][2] == replacement and inventory[17] == nil)
afterEquip = nil

-- A refused swap leaves both the cursor and the inventory unchanged.
bags[0], inventory, blockEquip = { sword, shield }, {}, true
mod:EquipBest("Best1HandShield")
assert(not cursor and bags[0][1] == sword and inventory[16] == nil)
blockEquip = false

-- Managed bodies refresh outside combat only; refreshes never equip gear.
bags[0], inventory = { sword, shield, twoHand, healer, offhand, staff }, {}
for index, kind in ipairs({ "Best1HandShield", "Best2Hand", "Best1HandOffhand", "BestStaff" }) do
    test.selectPreset(kind)
    assert(m_utilsMacroName:GetText() == kind and #m_utilsMacroBody:GetText() <= 255)
    assert(m_utilsMacroBody:GetText():find(':EquipBest("' .. kind .. '")', 1, true))
    m_utilsMacroAddAccount.scripts.OnClick()
    assert(picked == index and macros[index].name == kind)
    ClearCursor()
end
assert(creates == 4)
macros[5] = { name = "Best2Hand", body = "/say mine" }
macros[6] = { name = "Custom gear", body = macros[2].body .. "\n/say custom" }
macros[7] = { name = "No marker", body = macros[2].body:gsub("# m_utils:Best2Hand\n", "") }
macros[2].name = "Renamed"
local bodyBefore = macros[2].body
before = equips
bags[0] = { sword, shield }
test.fire("BAG_UPDATE_DELAYED")
assert(macros[2].body ~= bodyBefore and not macros[2].body:find("item:", 1, true))
assert(macros[5].body == "/say mine" and macros[6].body:find("/say custom", 1, true))
assert(not macros[7].body:find("# m_utils:", 1, true) and equips == before)
local unchanged = edits
test.fire("BAG_UPDATE_DELAYED")
assert(edits == unchanged, "Unchanged equipment rewrote macros")
combat = true
bags[0] = { sword, shield, twoHand }
local priorScans = scans
test.fire("BAG_UPDATE_DELAYED")
test.selectPreset("Best2Hand")
mod:EquipBest("Best2Hand")
assert(scans == priorScans and edits == unchanged and equips == before)
combat = false
test.fire("PLAYER_REGEN_ENABLED")
assert(macros[2].body:find("item:300", 1, true) and equips == before)
staffUsable = true
bags[0][4] = staff
test.fire("PLAYER_EQUIPMENT_CHANGED", 16)
assert(macros[4].body:find("item:600", 1, true) and equips == before)
staffUsable = false
bags[0][4] = nil
test.fire("PLAYER_EQUIPMENT_CHANGED", 16)
assert(not macros[4].body:find("item:", 1, true))
bags[0][4] = tooHigh
test.fire("PLAYER_LEVEL_UP", 61)
assert(macros[2].body:find("item:801", 1, true), "Level-up event did not refresh equipment")
bags[0][4] = unloaded
unloaded.unloaded = false
test.fire("GET_ITEM_INFO_RECEIVED", unloaded.id, true)
assert(macros[2].body:find("item:803", 1, true), "Loaded equipment did not refresh")
bags[0][4] = nil

-- A stale macro never trusts its tooltip or cached bag position.
bags[0][3] = unbound
mod:EquipBest("Best2Hand")
assert(equips == before and unbound.bound == false)
bags[0][3] = twoHand
cursor = "macro"
mod:EquipBest("Best2Hand")
assert(equips == before and cursor == "macro")
ClearCursor()
assert(addon:DisableModule(mod))
mod:EquipBest("Best2Hand")
unchanged = edits
test.fire("BAG_UPDATE_DELAYED")
assert(equips == before and edits == unchanged)
assert(addon:EnableModule(mod))
mod:EquipBest("Best2Hand")
assert(inventory[16] == twoHand and not cursor)
bags[0][4] = staff
staffUsable = true
mod:EquipBest("BestStaff")
assert(inventory[16] == staff and not cursor)
staffUsable = false

-- Character creation also refreshes a stale preview immediately, and cursor
-- placement/management follow the same ownership rules as account macros.
bags[0], inventory = { twoHand }, {}
test.selectPreset("Best2Hand")
bags[0] = {}
m_utilsMacroAddCharacter.scripts.OnClick()
assert(picked == 121 and not macros[121].body:find("item:", 1, true))
ClearCursor()
assert(creates == 5)

-- Account macros follow the current character, while customized bodies survive.
bags[0], inventory = {}, {}
mod = test.reload(nil)
assert(not macros[2].body:find("item:", 1, true) and creates == 5)
assert(macros[5].body == "/say mine" and macros[6].body:find("/say custom", 1, true))
for _, name in ipairs({ "C_Container", "C_Item", "C_TooltipInfo", "ItemLocation", "UnitLevel",
    "InCombatLockdown", "GetCursorInfo", "ClearCursor", "PickupInventoryItem", "EquipCursorItem",
    "GetMacroInfo", "GetNumMacros", "CreateMacro", "EditMacro", "PickupMacro" }) do
    _G[name] = saved[name]
end
