local test = ...
local saved = {}
local globals = { "C_Item", "C_Container", "C_TooltipInfo", "ItemLocation", "C_Spell", "C_SpellBook",
    "C_CVar", "InCombatLockdown", "UnitLevel", "GetInventoryItemID", "GetCursorInfo", "ClearCursor",
    "EquipCursorItem", "GetCurrentKeyBoardFocus", "UnitChannelInfo", "GetNumLootItems", "GetTime",
    "GetProfessions", "SetOverrideBindingClick", "SetOverrideBinding", "ClearOverrideBindings", "RegisterStateDriver" }
for _, name in ipairs(globals) do saved[name] = _G[name] end

local bags, inventory, all = { [0] = {}, [4] = {} }, {}, {}
local combat, channel, cursor, origin, blockEquip, invalidate = false, nil, nil, nil, false, nil
local scans, checks, pickups, equips, known = 0, 0, 0, 0, true
local bindings, driver = {}, nil
local function Rod(id, bonus, options)
    local item = { id = id, guid = "Item-Rod-" .. (#all + 1), bound = true, class = 2, subclass = 20,
        bindType = 2, minimumLevel = 1,
        lines = { { leftText = "Fishing Rod" }, { leftText = "Equip: Fishing +" .. bonus .. "." } } }
    for key, value in pairs(options or {}) do item[key] = value end
    all[#all + 1] = item
    return item
end
local function At(location)
    if location.bag then return bags[location.bag][location.slot] end
    return inventory[location.slot]
end
local function Put(location, item)
    if location.bag then bags[location.bag][location.slot] = item
    else inventory[location.slot] = item end
end
local function ByLink(link)
    local id = type(link) == "number" and link or tonumber(link:match("item:(%d+)"))
    for _, item in ipairs(all) do if item.id == id then return item end end
end
local requests = {}
ItemLocation = {
    CreateFromEquipmentSlot = function(_, slot) return { slot = slot } end,
    CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end,
}
C_Item = {
    DoesItemExist = function(location) checks = checks + 1; assert(not combat); return At(location) ~= nil end,
    IsBound = function(location) return At(location) and At(location).bound end,
    IsLocked = function(location) return At(location) and At(location).locked end,
    GetItemID = function(location) return At(location) and At(location).id end,
    GetItemGUID = function(location)
        local item = At(location)
        if item == invalidate then item.bound = false; invalidate = nil end
        return item and item.guid
    end,
    GetItemLink = function(location) local item = At(location); return item and ("item:" .. item.id) end,
    GetItemInfoInstant = function(link)
        local item = ByLink(link)
        if item then return item.id, nil, nil, nil, nil, item.class, item.subclass end
    end,
    GetItemInfo = function(link)
        local item = ByLink(link)
        if item and not item.uncached then
            return "Rod", link, 2, 40, item.minimumLevel, nil, nil, 1, "INVTYPE_2HWEAPON", nil, 0,
                item.class, item.subclass, item.bindType
        end
    end,
    IsEquippableItem = function(link) return not ByLink(link).notEquippable end,
    IsUsableItem = function() error("Fishing rods must not use the on-use usability filter") end,
    RequestLoadItemDataByID = function(id) requests[id] = true end,
}
C_Container = {
    GetContainerNumSlots = function(bag)
        assert(bag >= 0 and bag <= 4)
        scans = scans + 1
        return bags[bag] and 14 or 0
    end,
    GetContainerItemID = function(bag, slot) return bags[bag][slot] and bags[bag][slot].id end,
    PickupContainerItem = function(bag, slot)
        assert(not combat and not cursor and (bags[bag][slot].bound == true or bags[bag][slot].bindType == 0))
        pickups = pickups + 1
        origin = { bag = bag, slot = slot }
        cursor = At(origin)
        Put(origin, nil)
    end,
}
local function Tooltip(item)
    assert(not combat)
    if item and not item.noTooltip then return { lines = item.lines } end
end
C_TooltipInfo = {
    GetBagItem = function(bag, slot) return Tooltip(bags[bag][slot]) end,
    GetInventoryItem = function(_, slot) return Tooltip(inventory[slot]) end,
}
GetCursorInfo = function()
    if cursor == "spell" then return "spell" end
    if cursor then return "item", cursor.id end
end
ClearCursor = function()
    if cursor and cursor ~= "spell" then Put(origin, cursor) end
    cursor, origin = nil, nil
end
EquipCursorItem = function(slot)
    assert(not combat and slot == 16 and cursor and (cursor.bound == true or cursor.bindType == 0))
    equips = equips + 1
    if not blockEquip then inventory[slot], cursor = cursor, inventory[slot] end
end
InCombatLockdown = function() return combat end
UnitLevel = function() return 60 end
GetInventoryItemID = function(_, slot) assert(not combat); return inventory[slot] and inventory[slot].id end
GetCurrentKeyBoardFocus = function() end
UnitChannelInfo = function() assert(not combat); return channel end
GetNumLootItems = function() return 0 end
GetTime = function() return 100 end
GetProfessions = function() end
C_Spell = { GetSpellInfo = function(id) if id == 7620 then return { name = "Fishing" } end end }
C_SpellBook = { IsSpellKnown = function(id) return known and id == 7620 end }
local cvars = { SoftTargetInteract = "0", SoftTargetInteractArc = "1", SoftTargetInteractRange = "10" }
C_CVar = {
    GetCVar = function(name) return cvars[name] end,
    SetCVar = function(name, value) assert(not combat); cvars[name] = value end,
}
ClearOverrideBindings = function(owner) assert(not combat); bindings[owner] = nil end
SetOverrideBindingClick = function(owner, priority, key, button, mouse)
    assert(not combat and priority and button == "m_utilsFishingAction" and mouse == "LeftButton")
    bindings[owner] = { key = key, action = "click" }
end
SetOverrideBinding = function(owner, _, key, action)
    assert(not combat and action == "INTERACTTARGET")
    bindings[owner] = { key = key, action = action }
end
RegisterStateDriver = function(owner) driver = owner end

local sword = Rod(900, 0, { subclass = 7 })
local weak = Rod(901, 5)
local best = Rod(902, 20)
local unbound = Rod(902, 999, { bound = false })
local tooHigh = Rod(903, 100, { minimumLevel = 61 })
local requirement = Rod(904, 100, { lines = {
    { leftText = "Fishing Rod" }, { leftText = "Equip: Fishing +100." },
    { leftText = "Requires Fishing (300)", leftColor = { r = 1, g = 0.1, b = 0.1 } },
} })
local locked = Rod(905, 100, { locked = true })
local uncached = Rod(906, 100, { uncached = true })
local unknown = Rod(907, 100); unknown.bound = nil
local noTooltip = Rod(908, 100, { noTooltip = true })
local notEquippable = Rod(909, 100, { notEquippable = true })
inventory[16] = sword
bags[0] = { unbound, weak, best, tooHigh, requirement, locked, uncached, unknown, noTooltip, notEquippable }
local mod, addon = test.reload({ version = 1, modules = {
    m_professions = { enabled = false, fishingKey = "F" },
} })
assert(scans == 0 and pickups == 0, "Disabled professions scanned or equipped rods")
assert(addon:EnableModule(mod))
assert(mod.bestFishingRod.guid == best.guid and requests[906])
assert(mod.fishingAction == "equip" and bindings[mod.fishingOwner].key == "F")
assert(mod.fishingButton:GetAttribute("macrotext") == '/run m_utils:GetModule("m_professions"):EquipFishingRod()')
local before = scans
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(scans == before and equips == 0 and not mod.activitySession, "Idle polling scanned or equipped rods")
mod:EquipFishingRod()
assert(inventory[16] == best and bags[0][3] == sword and bags[0][1] == unbound and not cursor)
assert(equips == 1 and mod.fishingAction == "cast" and not mod.activitySession)
assert(mod.fishingButton:GetAttribute("macrotext") == "/cast [nocombat] Fishing")
local tie = Rod(910, 20)
bags[4][1] = tie
test.fire("BAG_UPDATE_DELAYED")
assert(mod.bestFishingRod.guid == best.guid and mod.fishingAction == "cast", "A tied rod replaced the equipped rod")
mod:StartActivitySession()
channel = "Fishing"
test.fire("UNIT_SPELLCAST_CHANNEL_START", "player")
local session = mod.activitySession
assert(session and mod.fishingAction == "reel" and bindings[mod.fishingOwner].action == "INTERACTTARGET")
local better = Rod(911, 30, { lines = {
    { leftText = "Fishing Rod" }, { leftText = "Equip: Increases fishing skill by 30." },
    { leftText = "Fishing +100 (10 min)" }, -- temporary lure must not affect ranking
} })
bags[4][2] = better
test.fire("BAG_UPDATE_DELAYED")
assert(mod.bestFishingRod.guid == better.guid and mod.bestFishingRod.bonus == 30)
assert(mod.fishingAction == "reel" and equips == 1, "An upgrade interrupted a fishing channel")
channel = nil
test.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
assert(mod.fishingAction == "equip")
mod:EquipFishingRod()
assert(inventory[16] == better and mod.fishingAction == "cast" and mod.activitySession == session)
assert(bags[4][2] == best and not cursor)

-- Every equip press reselects and verifies binding/GUID before pickup.
local changed = Rod(912, 40)
bags[0][11] = changed
test.fire("BAG_UPDATE_DELAYED")
before = pickups
invalidate = changed
mod:EquipFishingRod()
assert(pickups == before and inventory[16] == better, "A newly unbound instance was picked up")
test.fire("BAG_UPDATE_DELAYED")
assert(mod.fishingAction == "cast")
changed.bound = true
test.fire("BAG_UPDATE_DELAYED")
cursor = "spell"
mod:EquipFishingRod()
assert(cursor == "spell" and pickups == before, "The player's existing cursor was cleared")
cursor = nil
blockEquip = true
mod:EquipFishingRod()
assert(inventory[16] == better and bags[0][11] == changed and not cursor and mod.fishingAction == "equip")
blockEquip = false
combat = true
bindings[driver] = nil -- secure combat state driver
test.fire("PLAYER_REGEN_DISABLED")
before = checks
mod:EquipFishingRod()
test.fire("BAG_UPDATE_DELAYED")
assert(checks == before and not bindings[driver], "Equipment was scanned or equipped in combat")
combat = false
test.fire("PLAYER_REGEN_ENABLED")
assert(mod.fishingAction == "equip")
known = false
test.fire("SPELLS_CHANGED")
assert(not bindings[driver], "The rod equip key was borrowed without Fishing learned")
known = true
test.fire("SPELLS_CHANGED")
assert(mod.fishingAction == "equip")
assert(addon:DisableModule(mod))
before = pickups
mod:EquipFishingRod()
assert(pickups == before and inventory[16] == better and not bindings[driver], "Disabling restored gear or still equipped rods")
inventory[16] = unbound -- a manually equipped rod need not be bound to keep casting
assert(addon:EnableModule(mod))
assert(mod.bestFishingRod.guid == unbound.guid and mod.fishingAction == "cast")
local bindingAPI = C_Item.IsBound
C_Item.IsBound = nil
inventory[16] = sword
test.fire("PLAYER_EQUIPMENT_CHANGED", 16)
assert(not bindings[driver] and not mod.bestFishingRod, "Missing binding API did not fail closed")
before = pickups
mod:EquipFishingRod()
assert(pickups == before)
C_Item.IsBound = bindingAPI
assert(addon:DisableModule(mod))
-- Non-bindable rods are safe even though IsBound is false. Item quality is
-- deliberately not used to decide whether an unbound item can become bound.
local white = Rod(913, 0, { bound = false, bindType = 0, lines = { { leftText = "Fishing Pole" } } })
local unsafe = Rod(914, 100, { bound = false })
local unknownBinding = Rod(915, 100, { bound = false }); unknownBinding.bindType = nil
bags = { [0] = { white, unsafe, unknownBinding }, [4] = {} }
inventory[16] = sword
assert(addon:EnableModule(mod))
assert(mod.bestFishingRod and mod.bestFishingRod.guid == white.guid,
    "A non-bindable white fishing pole was rejected because IsBound is false")
assert(mod.fishingAction == "equip")
mod:EquipFishingRod()
assert(inventory[16] == white and not cursor and mod.fishingAction == "cast")
assert(bags[0][2] == unsafe and bags[0][3] == unknownBinding, "An unbound bindable/unknown rod was equipped")
assert(addon:DisableModule(mod))
for _, name in ipairs(globals) do _G[name] = saved[name] end
