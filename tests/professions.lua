local test = ...
local saved = {}
local globals = { "C_Spell", "C_SpellBook", "IsSpellKnown", "C_Item", "C_CVar", "GetInventoryItemID",
    "GetCurrentKeyBoardFocus", "GetNumLootItems", "UnitChannelInfo", "InCombatLockdown",
    "SetOverrideBinding", "SetOverrideBindingClick", "ClearOverrideBindings", "RegisterStateDriver",
    "IsAltKeyDown", "IsControlKeyDown", "IsShiftKeyDown", "CreateFrame",
    "GetTime", "IsFishingLoot", "GetLootSlotInfo", "GetLootSlotLink", "Auctionator", "TSM_API",
    "GetCoinTextureString", "GameTooltip", "GetProfessions", "GetProfessionInfo",
    "C_Container", "ItemLocation", "GetLootSourceInfo", "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE" }
for _, name in ipairs(globals) do saved[name] = _G[name] end

local combat, focus, channel, pole, learned, loot = false, nil, nil, true, true, 0
local alt, ctrl, shift = false, false, false
local bindings, driver
bindings = {}
local cvars = { SoftTargetInteract = "0", SoftTargetInteractArc = "1", SoftTargetInteractRange = "10" }
local writes, casts, reels = 0, 0, 0
local now, fishingLoot, lootSlots = 0, false, {}
local vendorPrices = { [6291] = 253 }
local itemIcons = { [6291] = 133894 }
local bagItems = {}
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 8 or 0 end,
    GetContainerItemID = function(bag, slot) return bagItems[slot] and bagItems[slot].id end,
}
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
GetLootSourceInfo = function(slot)
    local item = lootSlots[slot]
    return item and item.source, item and item.quantity
end
local fishingRank, fishingMaximum, fishingBonus = 10, 75, 5
GetProfessions = function() return 1, nil, nil, 4 end
GetProfessionInfo = function(index)
    if index == 1 then return "Mining", nil, 50, 75, nil, nil, 186 end
    assert(index == 4)
    return "Fishing", nil, fishingRank, fishingMaximum, nil, nil, 356, nil, fishingBonus
end
GetCoinTextureString = nil -- unavailable on the Forever client
local goldIcon = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12|t"
local silverIcon = "|TInterface\\MoneyFrame\\UI-SilverIcon:12:12|t"
local copperIcon = "|TInterface\\MoneyFrame\\UI-CopperIcon:12:12|t"
local coins = {
    [0] = "0" .. copperIcon,
    [506] = "5" .. silverIcon .. " 6" .. copperIcon,
    [1265] = "12" .. silverIcon .. " 65" .. copperIcon,
    [6250] = "62" .. silverIcon .. " 50" .. copperIcon,
    [56250] = "5" .. goldIcon .. " 62" .. silverIcon,
    [50000] = "5" .. goldIcon .. " 0" .. silverIcon,
}
GameTooltip = {
    SetOwner = function(self, owner, anchor) self.owner, self.anchor = owner, anchor end,
    IsOwned = function(self, owner) return self.owner == owner end,
    SetHyperlink = function(self, link) self.link = link end,
    SetText = function(self, text) self.lines = { text } end,
    AddLine = function(self, text) self.lines[#self.lines + 1] = text end,
    Show = function(self) self.shown = true end,
    Hide = function(self) self.shown, self.owner = false, nil end,
}
Auctionator, TSM_API = nil, nil
GetTime = function() return now end
IsFishingLoot = function() return fishingLoot end
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s.", "You receive loot: %sx%d."
GetLootSlotLink = function(slot) return lootSlots[slot] and lootSlots[slot].link end
GetLootSlotInfo = function(slot)
    local item = lootSlots[slot]
    if item then return nil, nil, item.quantity end
end
InCombatLockdown = function() return combat end
GetCurrentKeyBoardFocus = function() return focus end
GetInventoryItemID = function(_, slot)
    assert(not combat and slot == 16)
    return pole and 100 or 200
end
C_Item = {
    GetItemGUID = function(location) return bagItems[location.slot] and bagItems[location.slot].guid end,
    GetItemInfoInstant = function(id) return id, nil, nil, nil, itemIcons[id], 2, id == 100 and 20 or 1 end,
    GetItemInfo = function(link)
        local id = tonumber(link:match("item:(%d+)"))
        return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, vendorPrices[id]
    end,
}
C_Spell = { GetSpellInfo = function(id)
    if id == 7620 then return { name = "Fishing" } end
end }
C_SpellBook = { IsSpellKnown = function(id) return learned and id == 7620 end }
UnitChannelInfo = function()
    assert(not combat, "Read protected channel data in combat")
    return channel
end
GetNumLootItems = function() return loot end
IsAltKeyDown = function() return alt end
IsControlKeyDown = function() return ctrl end
IsShiftKeyDown = function() return shift end
C_CVar = {
    GetCVar = function(name) return cvars[name] end,
    SetCVar = function(name, value)
        assert(not combat, "Changed interact settings in combat")
        assert(cvars[name], "Changed an unrelated setting")
        cvars[name] = tostring(value)
        writes = writes + 1
    end,
}
ClearOverrideBindings = function(owner)
    assert(not combat, "Lua changed protected bindings in combat")
    bindings[owner] = nil
end
SetOverrideBindingClick = function(owner, priority, key, button, mouseButton)
    assert(not combat and priority and key and button == "m_utilsFishingAction" and mouseButton == "LeftButton")
    bindings[owner] = { key = key, action = "cast" }
end
SetOverrideBinding = function(owner, priority, key, action)
    assert(not combat and priority and key and action == "INTERACTTARGET")
    bindings[owner] = { key = key, action = "reel" }
end
RegisterStateDriver = function(owner, state, condition)
    assert(not combat and state == "combat" and condition == "[combat] combat; safe")
    assert(owner:GetAttribute("_onstate-combat"):find("self:ClearBindings()", 1, true))
    driver = owner
end
CreateFrame = function(kind, name, parent, template)
    local frame = saved.CreateFrame(kind, name, parent, template)
    if template == "SecureActionButtonTemplate" or template == "SecureHandlerStateTemplate" then
        local set = frame.SetAttribute
        frame.SetAttribute = function(self, key, value)
            assert(not combat, "Changed a secure attribute in combat")
            set(self, key, value)
        end
    end
    return frame
end

local mod, addon = test.reload(nil)
assert(mod:FormatProfessionMoney(9999) == "99" .. silverIcon .. " 99" .. copperIcon)
assert(mod:FormatProfessionMoney(10000) == "1" .. goldIcon .. " 0" .. silverIcon)
assert(mod:FormatProfessionMoney(12345) == "1" .. goldIcon .. " 23" .. silverIcon)
assert(mod:FormatProfessionMoney(19999, 1) == "1" .. goldIcon .. " 99" .. silverIcon .. "*")
assert(not mod.enabled and mod.db.fishingKey == nil and not mod.fishingOwner)
assert(writes == 0 and next(bindings) == nil, "Opted-out module changed keys or settings")
assert(next(mod._slashKeys) == nil, "Professions registered extra slash commands")
assert(m_utilsProfessionsFishingTab.text == "Fishing")
assert(m_utilsProfessionsFishing:IsShown() and m_utilsProfessionsFishingTab.highlighted)
assert(m_utilsProfessionsEnchantingTab == nil, "Removed disenchant estimate tab is still present")
assert(m_utilsFishingBind.parent == m_utilsProfessionsFishing)
m_utilsConfigFrame:Show()
addon:SelectConfigFeature("m_professions")
m_utilsFishingBind.scripts.OnClick()
assert(mod.capturing)
m_utilsProfessionsActivityTab.scripts.OnClick()
assert(not mod.capturing and not m_utilsFishingBind.keyboardEnabled)
assert(m_utilsProfessionsActivity:IsShown() and not m_utilsProfessionsFishing:IsShown())
assert(m_utilsProfessionsActivityTab.highlighted and not m_utilsProfessionsFishingTab.highlighted)
assert(not mod.enabled and mod.db.fishingKey == nil, "Switching profession pages changed settings")
m_utilsProfessionsFishingTab.scripts.OnClick()
assert(m_utilsProfessionsFishing:IsShown())
local function Bind(key)
    m_utilsFishingBind.scripts.OnClick()
    assert(m_utilsFishingBind.keyboardEnabled and not m_utilsFishingBind.propagateKeyboard)
    m_utilsFishingBind.scripts.OnKeyDown(m_utilsFishingBind, key)
end
local function Bound()
    return mod.fishingOwner and bindings[mod.fishingOwner]
end
local function Tick()
    if mod.updater and mod.updater.scripts.OnUpdate then mod.updater.scripts.OnUpdate(mod.updater, 0.1) end
end
local function Cast()
    assert(Bound().action == "cast")
    assert(mod.fishingButton.template == "SecureActionButtonTemplate")
    assert(mod.fishingButton:GetAttribute("useOnKeyDown") == true)
    assert(mod.fishingButton:GetAttribute("macrotext") == "/cast [nocombat] Fishing")
    casts = casts + 1 -- simulate the player's secure hardware press
    channel = "Fishing"
    test.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast", 7620)
end
local function StartCombat()
    combat = true
    -- Simulate the secure state driver's ClearBindings, not an insecure Lua API
    -- call. The addon callback must not touch protected bindings or attributes.
    bindings[driver] = nil
    test.fire("PLAYER_REGEN_DISABLED")
end
local function EndCombat()
    combat = false
    test.fire("PLAYER_REGEN_ENABLED")
end
local function Collect(slot)
    local item = lootSlots[slot]
    assert(item)
    local format = item.quantity == 1 and LOOT_ITEM_SELF or LOOT_ITEM_SELF_MULTIPLE
    test.fire("CHAT_MSG_LOOT", string.format(format, item.link, item.quantity))
    test.fire("LOOT_SLOT_CLEARED", slot)
end

-- Binding through the module UI does not change module state or take a key
-- until enabled. Escape/modifiers, clear, and focus loss behave normally.
Bind("F")
assert(mod.db.fishingKey == "F" and not mod.enabled and not Bound())
assert(addon:EnableModule(mod))
assert(Bound().key == "F" and Bound().action == "cast")
local priorWrites = writes
Tick()
Tick()
assert(casts == 0 and reels == 0 and writes == priorWrites, "Idle updates cast or changed settings")
m_utilsFishingBind.scripts.OnClick()
m_utilsFishingBind.scripts.OnKeyDown(m_utilsFishingBind, "LSHIFT")
assert(mod.capturing and not Bound())
m_utilsFishingBind.scripts.OnKeyDown(m_utilsFishingBind, "ESCAPE")
assert(not mod.capturing and mod.db.fishingKey == "F" and Bound().key == "F")
ctrl = true
Bind("G")
ctrl = false
assert(mod.db.fishingKey == "CTRL-G" and Bound().key == "CTRL-G")
assert(not m_utilsFishingBind.keyboardEnabled)
m_utilsFishingBind.scripts.OnClick()
m_utilsFishingBind.scripts.OnHide()
assert(not mod.capturing and Bound().key == "CTRL-G")
m_utilsFishingBind.scripts.OnClick()
assert(addon:DisableModule(mod))
assert(not mod.capturing and not m_utilsFishingBind.keyboardEnabled and not Bound())
assert(addon:EnableModule(mod))

-- A fishing channel repoints the same key to native interaction. No addon
-- callback casts, reels, equips, auto-loots, or changes unrelated settings.
Cast()
assert(Bound().key == "CTRL-G" and Bound().action == "reel")
assert(cvars.SoftTargetInteract == "3" and cvars.SoftTargetInteractArc == "2" and cvars.SoftTargetInteractRange == "60")
priorWrites = writes
Tick()
assert(casts == 1 and reels == 0 and writes == priorWrites)
reels = reels + 1 -- the player's second press, when the bobber splashes
loot = 1
test.fire("LOOT_OPENED")
channel = nil
test.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast", 7620)
assert(not Bound(), "Fishing key could recast over a loot window")
assert(cvars.SoftTargetInteract == "0" and cvars.SoftTargetInteractRange == "10")
loot = 0
test.fire("LOOT_CLOSED")
assert(Bound().action == "cast" and casts == 1 and reels == 1)
-- The opposite channel/loot ordering also restores the cast key only after loot.
Cast()
channel = nil
test.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast", 7620)
assert(Bound().action == "cast")
test.fire("LOOT_OPENED")
assert(not Bound())
test.fire("LOOT_CLOSED")
assert(Bound().action == "cast")

Cast()
focus = {}
Tick()
assert(not Bound() and cvars.SoftTargetInteract == "0", "Typing kept the fishing override")
focus = nil
Tick()
assert(Bound().action == "reel")
cvars.SoftTargetInteractRange = "42" -- player changed this setting while fishing
channel = nil
test.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
assert(cvars.SoftTargetInteractRange == "42", "Cleanup overwrote a player's newer setting")
pole = false
test.fire("PLAYER_EQUIPMENT_CHANGED", 16)
assert(not Bound() and mod.db.fishingKey == "CTRL-G")
pole, learned = true, false
test.fire("SPELLS_CHANGED")
assert(not Bound(), "Unlearned Fishing took the key")
learned = true
test.fire("SPELLS_CHANGED")
assert(Bound().action == "cast")

-- Secure combat release and deferred cleanup work even if the module is
-- disabled in combat (Core unregisters the module's normal event handlers).
Cast()
StartCombat()
assert(not Bound())
priorWrites = writes
Tick()
assert(writes == priorWrites)
m_utilsFishingBind.scripts.OnClick()
assert(not m_utilsFishingBind.keyboardEnabled)
assert(mod.db.fishingKey == "CTRL-G", "Key was changed during combat")
assert(addon:DisableModule(mod))
assert(writes == priorWrites and mod.db.fishingCVars)
channel = nil
EndCombat()
assert(not Bound() and mod.db.fishingCVars == nil)
assert(cvars.SoftTargetInteract == "0" and cvars.SoftTargetInteractRange == "42")
assert(not mod.enabled and not mod.updater.scripts.OnUpdate)
assert(addon:EnableModule(mod))
assert(Bound().action == "cast")
m_utilsFishingBind.scripts.OnClick()
StartCombat()
assert(not mod.capturing and not m_utilsFishingBind.keyboardEnabled)
EndCombat()
assert(Bound().action == "cast", "Secure combat release left the key unbound afterward")

-- Clearing a key restores normal input without changing the user's permanent
-- bindings. Saved CVar leftovers are restored even when reloading opted out.
Cast()
m_utilsFishingClear.scripts.OnClick()
assert(mod.db.fishingKey == nil and not Bound() and mod.db.fishingCVars == nil)
Bind("H")
assert(Bound().action == "reel", "Binding while a line is out did not select reel")
StartCombat()
assert(addon:DisableModule(mod))
local firstDB = m_utilsDB
assert(firstDB.modules.m_professions.fishingCVars)
combat, channel, bindings = false, nil, {}
mod, addon = test.reload(firstDB)
assert(not mod.enabled and mod.db.fishingKey == "H" and mod.db.fishingCVars == nil)
assert(cvars.SoftTargetInteract == "0" and cvars.SoftTargetInteractRange == "42")
assert(next(bindings) == nil)
assert(addon:EnableModule(mod))
assert(Bound().key == "H" and Bound().action == "cast")
assert(addon:DisableModule(mod))
bindings = {}
mod, addon = test.reload(nil)
assert(mod.db.fishingKey == nil and not mod.enabled and next(bindings) == nil, "Fishing key leaked between characters")
mod, addon = test.reload(firstDB)
assert(mod.db.fishingKey == "H" and not mod.enabled)
assert(addon:EnableModule(mod))
Cast()
channel = nil
test.fire("PLAYER_LOGOUT")
assert(not Bound() and not mod.db.fishingCVars)
assert(cvars.SoftTargetInteract == "0" and cvars.SoftTargetInteractRange == "42")

-- Opted-in Fishing auto-start also works from a normal action bar, without
-- assigning the module's fishing key.
channel, loot, fishingLoot, lootSlots, bindings = nil, 0, false, {}, {}
mod, addon = test.reload(nil)
mod:SetActivityAuctionProvider("auctionator")
assert(addon:EnableModule(mod))
mod.activityAutoChecks.fishing:SetChecked(true)
mod.activityAutoChecks.fishing.scripts.OnClick(mod.activityAutoChecks.fishing)
assert(not mod.activitySession and not mod.sessionFrame)
channel = "First Aid"
test.fire("UNIT_SPELLCAST_CHANNEL_START", "player")
assert(not mod.activitySession, "An unrelated channel started an activity session")
channel = "Fishing"
test.fire("UNIT_SPELLCAST_CHANNEL_START", "party1")
assert(not mod.activitySession, "Another player's cast started a session")
now = 100
test.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-session", 7620)
local session = mod.activitySession
assert(session.startedAt == 100 and session.total == 0 and mod.sessionFrame:IsShown())
assert(mod.sessionFrame:GetWidth() == 320 and mod.sessionScroll:GetWidth() == 282.2)
assert(mod.sessionFrame:GetEffectiveScale() == 1, "Activity session frame was scaled")
assert(mod.sessionSkill.text == "Fishing: 10/75 (+0)" and session.startSkills[356] == 10)
fishingRank, fishingMaximum = 16, 125
test.fire("SKILL_LINES_CHANGED")
assert(mod.sessionSkill.text == "Fishing: 16/125 (+6)", "Skill gains or training cap were not updated")
fishingBonus = 25
test.fire("SKILL_LINES_CHANGED")
assert(mod.sessionSkill.text == "Fishing: 16/125 (+6)", "Equipment bonuses counted as session skill gains")
assert(mod.sessionRows[1].name.text == "No items acquired yet.")
assert(not mod.sessionRows[1].icon:IsShown() and not mod.sessionRows[1].item)
mod.sessionRows[1].scripts.OnEnter(mod.sessionRows[1])
assert(not GameTooltip.shown, "An empty row opened an item tooltip")
assert(mod.sessionTimer.text == "Elapsed: 0:00")
assert(mod.sessionItemCount.text == "0")
assert(mod.sessionVendorValue.text == coins[0])
local itemHeader, vendorHeader = mod.sessionItemHeader, mod.sessionVendorHeader
assert(itemHeader.text == "Items" and vendorHeader.text == "Vendor" and mod.sessionAuctionHeader.text == "AH est.")
assert(mod.sessionItemCount.point[1] == "TOPLEFT" and mod.sessionVendorValue.point[1] == "TOPLEFT"
    and mod.sessionAuctionValue.point[1] == "TOPLEFT")
assert(mod.sessionItemCount.point[2] == 9.8 and mod.sessionVendorValue.point[2] == 84
    and mod.sessionAuctionValue.point[2] == 158 and mod.sessionGoldValue.point[2] == 232,
    "Summary values are not in four separate columns")
assert(mod.sessionItemCount.point[3] == -63 and mod.sessionVendorValue.point[3] == -63
    and mod.sessionAuctionValue.point[3] == -63
    and mod.sessionItemCount.point[3] > itemHeader.point[3],
    "Totals are not directly above the headers on the same row")
assert(not mod.sessionAuctionValue:IsShown(), "Auction total appeared without Auctionator")
assert(not mod.sessionAuctionLabel:IsShown() and mod.sessionGoldLabel:IsShown()
    and mod.sessionGoldValue:IsShown(), "Unavailable AH pricing hid the gold summary")
assert(not mod.sessionAuctionHover:IsShown() and not mod.sessionRates.auction,
    "AH/hour appeared without Auctionator")
mod.sessionRateToggle.scripts.OnClick()
assert(not mod.sessionAuctionValue:IsShown() and not mod.sessionAuctionHover:IsShown(),
    "Hourly display exposed unavailable AH values")
mod.sessionRateToggle.scripts.OnClick()
now = 225
Tick()
assert(mod.sessionTimer.text == "Auto-paused: 1:00")
mod.activityInput.scripts.OnKeyDown(mod.activityInput, "1")
test.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-next", 7620)
assert(mod.activitySession == session and session.startedAt == 225 and session.elapsed == 60,
    "A new cast failed to resume the idle session")
assert(session.startSkills[356] == 10 and mod.sessionSkill.text == "Fishing: 16/125 (+6)")
channel = nil
test.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
local fish = "|cffFFFFFF|Hitem:6291:0:0:0|h[Raw Brilliant Smallfish]|h|r"
local chest = "|cffFFFFFF|Hitem:6354:0:0:0|h[Small Locked Chest]|h|r"
fishingLoot, loot = true, 3
lootSlots = {
    { link = fish, quantity = 2 },
    { link = chest, quantity = 1 },
    { link = fish, quantity = 1 },
}
test.fire("LOOT_READY")
assert(session.total == 0, "Items were counted before being collected")
Collect(1) -- auto-loot before LOOT_OPENED
assert(session.total == 2 and session.byID[6291].quantity == 2)
assert(mod.sessionVendorValue.text == coins[506], "Vendor price did not use caught quantity")
assert(mod.sessionItemCount.text == "2")
local fishRow = mod.sessionRows[1]
assert(fishRow.name.text == fish and fishRow.quantity.text == "2")
assert(fishRow:GetWidth() == 282.2 and fishRow.auction.point[2] + fishRow.auction:GetWidth() <= fishRow:GetWidth())
assert(fishRow.icon.textureID == 133894 and fishRow.icon:IsShown())
assert(fishRow.vendor.text == coins[506] and not fishRow.auction:IsShown())
fishRow.scripts.OnEnter(fishRow)
assert(GameTooltip.shown and GameTooltip.owner == fishRow and GameTooltip.link == fish)
assert(GameTooltip.anchor == "ANCHOR_RIGHT")
fishRow.scripts.OnLeave(fishRow)
assert(not GameTooltip.shown)
lootSlots[1] = nil
test.fire("LOOT_OPENED")
test.fire("LOOT_SLOT_CLEARED", 1)
Collect(2)
assert(session.total == 3 and session.byID[6354].quantity == 1)
assert(mod.sessionVendorValue.text == coins[506] .. "*")
assert(#session.items == 2 and fishRow.name.text == fish and fishRow.quantity.text == "2")
local chestRow = mod.sessionRows[2]
assert(chestRow.icon.textureID == 134400 and chestRow.vendor.text == "Unpriced")
chestRow.scripts.OnEnter(chestRow)
fishRow.scripts.OnLeave(fishRow)
assert(GameTooltip.shown and GameTooltip.owner == chestRow, "Another row hid the active tooltip")
chestRow.scripts.OnLeave(chestRow)
test.fire("LOOT_CLOSED") -- leave slot 3 behind
assert(session.total == 3, "An uncollected item was counted")
test.fire("LOOT_SLOT_CLEARED", 3)
assert(session.total == 3, "Stale loot was counted after closing")

-- Repeated catches aggregate by item ID, while non-fishing loot is ignored.
loot = 1
lootSlots = { { link = "|Hitem:6291:0:1:0|h[Raw Brilliant Smallfish]|h", quantity = 3 } }
test.fire("LOOT_OPENED")
Collect(1)
assert(session.total == 6 and #session.items == 2 and session.byID[6291].quantity == 5)
assert(mod.sessionVendorValue.text == coins[1265] .. "*")
assert(mod.sessionItemCount.text == "6")
assert(fishRow.quantity.text == "5" and fishRow.vendor.text == coins[1265])
test.fire("LOOT_CLOSED")
fishingLoot = false
test.fire("LOOT_READY")
test.fire("LOOT_OPENED")
test.fire("LOOT_SLOT_CLEARED", 1)
assert(session.total == 6, "Unrelated loot was counted as fishing")
test.fire("LOOT_CLOSED")
loot = 0

-- Late item data and optional Auctionator prices refresh without new catches.
-- Zero vendor value is valid; missing auction prices remain explicitly partial.
vendorPrices[6354] = 0
itemIcons[6354] = 134241
local auctionPrices, priceCalls = { [6291] = 1250 }, 0
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
    assert(caller == "m_utils" and type(id) == "number", "Incorrect Auctionator API arguments")
    priceCalls = priceCalls + 1
    return auctionPrices[id]
end } } }
now = 230
Tick()
assert(mod.sessionVendorValue.text == coins[1265], "Uncached vendor data was not retried")
assert(chestRow.icon.textureID == 134241 and chestRow.vendor.text == coins[0])
assert(mod.sessionAuctionValue:IsShown())
assert(mod.sessionAuctionValue.text == coins[6250] .. "*")
assert(fishRow.auction.text == coins[6250] and fishRow.auction:IsShown())
assert(chestRow.auction.text == "Unpriced" and mod.sessionAuctionHeader:IsShown())
assert(vendorHeader.point[3] == mod.sessionAuctionHeader.point[3], "Total headers are not on the same row")
local callsBefore = priceCalls
Tick()
assert(priceCalls == callsBefore, "Auction prices were queried every timer tick")
local rateBefore = mod.sessionRates.auction
mod.sessionAuctionHover.scripts.OnEnter(mod.sessionAuctionHover)
now = 230.5
Tick()
assert(priceCalls == callsBefore and mod.sessionRates.auction ~= rateBefore,
    "Hourly rates did not update independently of cached item prices")
assert(GameTooltip.lines[#GameTooltip.lines] == mod.sessionRates.auction,
    "Hovered rates did not update while the tooltip stayed open")
auctionPrices[6354] = 50000
now = 231
Tick()
assert(mod.sessionAuctionValue.text == coins[56250], "Auction prices did not refresh")
assert(chestRow.auction.text == coins[50000], "Row prices did not refresh")
auctionPrices[6291], auctionPrices[6354] = nil, 0
vendorPrices[6291] = nil
now = 232
Tick()
assert(mod.sessionAuctionValue.text == coins[0] .. "*")
assert(mod.sessionVendorValue.text == coins[0] .. "*")
assert(mod.sessionRates.vendor == "Vendor/h: " .. mod:FormatProfessionMoney(0, 1)
    and mod.sessionRates.auction == "AH est./h: " .. mod:FormatProfessionMoney(0, 1),
    "Hourly valuations lost their partial-price marker")
local togglePriceCalls = priceCalls
mod.sessionRateToggle.scripts.OnClick()
assert(priceCalls == togglePriceCalls, "Changing display mode re-queried item prices")
assert(mod.sessionVendorValue.text == mod:FormatProfessionMoney(0, 1)
    and mod.sessionAuctionValue.text == mod:FormatProfessionMoney(0, 1))
mod.sessionRateToggle.scripts.OnClick()
assert(fishRow.vendor.text == "Unpriced" and fishRow.auction.text == "Unpriced")
Auctionator = { API = { v1 = {} } }
now = 233
Tick()
assert(not mod.sessionAuctionValue:IsShown(), "An unavailable Auctionator API caused a fake auction total")
assert(not mod.sessionAuctionHover:IsShown() and not mod.sessionRates.auction and not GameTooltip.shown,
    "An unavailable Auctionator API left a fake AH/hour tooltip")
assert(not fishRow.auction:IsShown() and not chestRow.auction:IsShown() and not mod.sessionAuctionHeader:IsShown())
Auctionator = nil
vendorPrices[6291] = 253

pole = false
test.fire("PLAYER_EQUIPMENT_CHANGED", 16)
now = 3700
Tick()
assert(mod.activitySession == session and mod.sessionTimer.text == "Auto-paused: 2:00")
assert(mod.sessionItemCount.text == "6")
assert(mod.sessionFrame:IsShown(), "Removing the pole ended a manual session")
combat = true
test.fire("PLAYER_REGEN_DISABLED")
now = 3710
Tick()
assert(mod.sessionTimer.text == "Auto-paused: 2:00", "Combat changed an idle session's elapsed time")
combat = false
test.fire("PLAYER_REGEN_ENABLED")
assert(addon:DisableModule(mod))
assert(not mod.sessionFrame:IsShown() and mod.activitySession == session)
assert(addon:EnableModule(mod))
assert(mod.sessionFrame:IsShown() and mod.activitySession == session)
assert(mod.sessionSkill.text == "Fishing: 16/125 (+6)", "Re-enabling reset session skill gains")

-- Scrollable rows retain every catch, then clear on a manual session end.
test.fire("GLOBAL_MOUSE_DOWN", "RightButton")
fishingLoot, loot, lootSlots = true, 14, {}
for i = 1, loot do lootSlots[i] = { link = "|Hitem:" .. (10000 + i) .. "|h[Catch " .. i .. "]|h", quantity = 1 } end
test.fire("LOOT_READY")
for i = 1, loot do Collect(i) end
assert(#session.items == 16 and session.total == 20 and #mod.sessionRows == 16)
assert(mod.sessionItemCount.text == "20", "The total count shows unique items instead of quantity")
assert(mod.sessionContent:GetHeight() > mod.sessionScroll:GetHeight())
fishRow.scripts.OnEnter(fishRow)
m_utilsActivityEndSession.scripts.OnClick()
assert(not mod.activitySession and not mod.sessionFrame:IsShown())
assert(not GameTooltip.shown, "Ending a session left its item tooltip visible")
test.fire("LOOT_SLOT_CLEARED", 1)
channel = "Fishing"
test.fire("UNIT_SPELLCAST_CHANNEL_UPDATE", "player")
Tick()
assert(not mod.activitySession, "Ending a session restarted it without a new cast")
test.fire("LOOT_CLOSED")
now = 3800
test.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-fresh", 7620)
assert(mod.activitySession.startedAt == 3800 and mod.activitySession.total == 0)
assert(mod.sessionSkill.text == "Fishing: 16/125 (+0)", "A new session retained old skill gains")
fishingRank = 17
now = 3801
Tick()
assert(mod.sessionSkill.text == "Fishing: 17/125 (+1)", "Polling missed a skill update")
GetProfessions = nil
test.fire("SKILL_LINES_CHANGED")
assert(mod.sessionSkill.text == "")
GetProfessions = function() return nil, nil, nil, 4 end
test.fire("SKILL_LINES_CHANGED")
assert(mod.sessionSkill.text == "Fishing: 17/125 (+1)", "Temporary unavailable data reset session skill gains")
assert(mod.sessionVendorValue.text == coins[0], "A new session retained the old value")
assert(mod.sessionItemCount.text == "0", "A new session retained the old count")
assert(mod.sessionRows[1].name.text == "No items acquired yet." and not mod.sessionRows[2]:IsShown())
assert(not mod.sessionRows[1].icon:IsShown() and mod.sessionRows[1].quantity.text == "")
mod.sessionRows[1].scripts.OnEnter(mod.sessionRows[1])
assert(not GameTooltip.shown, "A recycled empty row showed the previous catch's tooltip")
assert(mod.sessionScroll:GetVerticalScroll() == 0)
local sessionDB = m_utilsDB
assert(not sessionDB.modules.m_professions.activitySession, "Session history was saved unexpectedly")
mod, addon = test.reload(sessionDB)
assert(not mod.activitySession and not mod.sessionFrame, "Reload retained an old session")

-- Acquired trunks are followed by instance GUID. A loot window or slot-clear
-- without a self-receipt must not count contents or replace an acquired trunk.
bagItems = { [1] = { id = 20708, guid = "Item-OldTrunk" } }
channel, fishingLoot, loot, lootSlots = "Fishing", false, 0, {}
test.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-trunks", 7620)
session = mod.activitySession
local trunkLink = "|Hitem:20708|h[Tightly Sealed Trunk]|h"
local clothLink = "|Hitem:2996|h[Bolt of Linen Cloth]|h"
local gemLink = "|Hitem:818|h[Tigerseye]|h"
vendorPrices[20708], vendorPrices[2996], vendorPrices[818] = 2, 40, 100
local trunkPrices = { [20708] = 2000, [2996] = 100, [818] = 500 }
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
    assert(caller == "m_utils")
    return trunkPrices[id]
end } } }
local function Window(isFishing, entries)
    fishingLoot, lootSlots, loot = isFishing, entries, #entries
    test.fire("LOOT_READY")
    test.fire("LOOT_OPENED")
end
local function CloseWindow()
    test.fire("LOOT_CLOSED")
    loot = 0
end
Window(false, { { link = clothLink, quantity = 2, source = "Item-OldTrunk" } })
test.fire("LOOT_SLOT_CLEARED", 1)
assert(session.total == 0, "A slot-clear without a self-receipt counted contents")
CloseWindow()
Window(true, { { link = trunkLink, quantity = 1 }, { link = trunkLink, quantity = 1 } })
Collect(1)
Collect(2)
assert(session.total == 2 and session.byID[20708].quantity == 2 and session.pendingTrunks == 2)
CloseWindow()
bagItems[2] = { id = 20708, guid = "Item-FishedTrunk1" }
bagItems[3] = { id = 20708, guid = "Item-FishedTrunk2" }
test.fire("BAG_UPDATE_DELAYED")
assert(session.pendingTrunks == 0 and session.trunks["Item-FishedTrunk1"]
    and session.trunks["Item-FishedTrunk2"] and not session.trunks["Item-OldTrunk"])
assert(mod.sessionVendorValue.text == mod:FormatProfessionMoney(4))
assert(mod.sessionAuctionValue.text == mod:FormatProfessionMoney(4000))
bagItems[4] = { id = 20708, guid = "Item-MailedTrunk" }
test.fire("BAG_UPDATE_DELAYED")
assert(not session.trunks["Item-MailedTrunk"])
bagItems[6], bagItems[2] = bagItems[2], nil
test.fire("BAG_UPDATE_DELAYED") -- moving a trunk does not change its identity
for _, source in ipairs({ "Item-OldTrunk", "Item-MailedTrunk", "Item-OtherContainer" }) do
    Window(false, { { link = clothLink, quantity = 2, source = source } })
    test.fire("LOOT_SLOT_CLEARED", 1)
    assert(session.total == 2 and session.byID[20708].quantity == 2, "An unrelated container consumed a fished trunk")
    CloseWindow()
end
Window(false, {
    { link = clothLink, quantity = 2, source = "Item-FishedTrunk1" },
    { link = gemLink, quantity = 1, source = "Item-FishedTrunk1" },
})
CloseWindow() -- cancel without collecting: preserve the unopened trunk's value
assert(session.byID[20708].quantity == 2 and session.total == 2)
fishingLoot, loot = false, 2
lootSlots = {
    { link = clothLink, quantity = 2, source = "Item-FishedTrunk1" },
    { link = gemLink, quantity = 1, source = "Item-FishedTrunk1" },
}
test.fire("LOOT_READY")
Collect(1) -- auto-loot before LOOT_OPENED
lootSlots[1] = nil
test.fire("LOOT_OPENED")
test.fire("LOOT_SLOT_CLEARED", 1)
assert(session.byID[2996].quantity == 2 and session.byID[20708].quantity == 1 and session.total == 3)
assert(mod.sessionItemCount.text == "3")
assert(mod.sessionVendorValue.text == mod:FormatProfessionMoney(82), "Trunk and contents were both valued")
assert(mod.sessionAuctionValue.text == mod:FormatProfessionMoney(2200))
CloseWindow() -- gem left inside, then reopened in a newly numbered loot slot
Window(false, { { link = gemLink, quantity = 1, source = "Item-FishedTrunk1" } })
Collect(1)
assert(session.byID[20708].quantity == 1 and session.byID[818].quantity == 1 and session.total == 4,
    "Reopening a partially looted trunk removed a second trunk")
assert(mod.sessionVendorValue.text == mod:FormatProfessionMoney(182))
assert(mod.sessionAuctionValue.text == mod:FormatProfessionMoney(2700))
CloseWindow()
bagItems[6] = nil -- the first trunk is now empty and gone
Window(false, { { link = clothLink, quantity = 1, source = "Item-FishedTrunk2" } })
Collect(1)
test.fire("LOOT_SLOT_CLEARED", 1)
assert(not session.byID[20708] and session.byID[2996].quantity == 3 and session.total == 4)
assert(#session.items == 2 and not mod.sessionRows[3]:IsShown(), "The empty trunk row remained in the list")
assert(mod.sessionVendorValue.text == mod:FormatProfessionMoney(220))
assert(mod.sessionAuctionValue.text == mod:FormatProfessionMoney(800))
CloseWindow()
bagItems[3] = nil
Window(false, {})
CloseWindow()
assert(session.total == 4, "An empty loot window changed catch totals")
m_utilsActivityEndSession.scripts.OnClick()
test.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-trunk-next", 7620)
assert(mod.activitySession.total == 0 and not next(mod.activitySession.trunks))
Window(false, { { link = clothLink, quantity = 2, source = "Item-FishedTrunk1" } })
test.fire("LOOT_SLOT_CLEARED", 1)
assert(mod.activitySession.total == 0, "Trunk contents leaked into a later session")
CloseWindow()
Window(true, { { link = trunkLink, quantity = 1 } })
Collect(1)
CloseWindow()
assert(mod.activitySession.pendingTrunks == 1)
bagItems[2] = { id = 20708, guid = "Item-FishedTrunk3" }
-- Opening can beat BAG_UPDATE_DELAYED; the loot snapshot must resolve the
-- newly arrived GUID before attributing the contents.
Window(false, { { link = gemLink, quantity = 1, source = "Item-FishedTrunk3" } })
Collect(1)
assert(not mod.activitySession.byID[20708] and mod.activitySession.byID[818].quantity == 1)
assert(mod.activitySession.total == 1 and mod.activitySession.pendingTrunks == 0)
CloseWindow()
for _, name in ipairs(globals) do _G[name] = saved[name] end
