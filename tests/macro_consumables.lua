local test = ...
local account, character = {}, {}
local level, combat, scans, edits, creates = 40, false, 0, 0, 0
local items = {
    [100] = { text = "Use: Restores 61.2 health over 18 sec." },
    [200] = { text = "Use: Restores 151.2 mana over 18 sec." },
    [300] = { text = "Use: Restores 552 health over 24 sec.", level = 25 },
    [400] = { text = "Use: Restores 1,344 mana over 27 sec.", level = 35 },
    [500] = { text = "Use: Restores 99999 health over 30 sec." },
    [600] = { text = "Use: Restores 99999 health over 30 sec.", subclass = 1 },
    [700] = { text = "Use: Restores 99999 health over 8 sec.", subclass = 7 },
    [800] = { text = "Use: Restores 99999 health over 30 sec.", class = 9 },
    [900] = { text = "Use: Restores 99999 health over 30 sec.", class = 7 },
    [1000] = { text = "Use: Restores 99999 health over 30 sec.", level = 60 },
    [1100] = { text = "Use: Restores 99999 health over 30 sec.", unusable = true },
    [1200] = { text = "Use: Restores 2,148 health and 4,410 mana over 30 sec.", level = 55 },
    [1300] = { text = "Use: Restores 5000 health over 30 sec.", unloaded = true },
    [1400] = { text = "Use: Restores 99999 health." },
    [1500] = { text = "Use: Increases your health by 99999 for 15 min." },
    [1600] = { text = "|cff00ff00Use: Restores 1392 health over 30 sec. Also grants Well Fed.|r", level = 35 },
    [1700] = { text = "Use: Restores 400 health over 30 sec.", buff = "You will become WELL FED." },
    [1800] = { text = "Use: Restores 900 health and 700 mana over 30 sec.", buff = "You will become well fed." },
    [1900] = { text = "Use: Restores 99999 health over 30 sec. Grants Well Fed.", level = 60 },
    [1950] = { text = "Use: Restores 99999 health over 30 sec. Grants Well Fed.", unusable = true },
    [1960] = { text = "Use: Restores 99999 health over 30 sec. Grants Well Fed." },
    [2000] = { text = "Use: Restores 1992 mana over 30 sec.", level = 40 },
}
local function Slot(id, locked)
    return { itemID = id, stackCount = 5, isLocked = locked }
end
local bags = { [0] = {}, [4] = { Slot(2000) }, [5] = { Slot(500) } }
for id = 100, 1600, 100 do bags[0][#bags[0] + 1] = Slot(id, id == 500) end
local requested = {}
local oldContainer, oldItem, oldTooltip = C_Container, C_Item, C_TooltipInfo
local oldLevel, oldCombat = UnitLevel, InCombatLockdown
local oldInfo, oldCount, oldCreate, oldEdit = GetMacroInfo, GetNumMacros, CreateMacro, EditMacro
local oldPickup, picked = PickupMacro, nil
local oldAccountLimit, oldCharacterLimit = MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS
MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS = 8, 6
UnitLevel = function() return level end
InCombatLockdown = function() return combat end
C_Container = {
    GetContainerNumSlots = function(bag)
        assert(not combat, "Scanned bags during combat")
        assert(bag >= 0 and bag <= 4, "Scanned bank instead of carried bags")
        scans = scans + 1
        return #(bags[bag] or {})
    end,
    GetContainerItemInfo = function(bag, slot) return bags[bag][slot] end,
    UseContainerItem = function() error("Addon consumed an item without a player macro press") end,
}
C_Item = {
    GetItemInfo = function(id)
        local item = items[id]
        if item.unloaded then return end
        return "Item " .. id, nil, 1, 1, item.level or 1, nil, nil, 20, nil, nil, 0,
            item.class or 0, item.subclass or 5
    end,
    IsUsableItem = function(id) return not items[id].unusable end,
    RequestLoadItemDataByID = function(id) requested[id] = true end,
}
C_TooltipInfo = {
    GetBagItem = function(bag, slot)
        local item = items[bags[bag][slot].itemID]
        return { lines = { { leftText = item.text }, { leftText = item.buff } } }
    end,
}
local function Macro(index)
    if index <= MAX_ACCOUNT_MACROS then return account[index] end
    return character[index - MAX_ACCOUNT_MACROS]
end
GetMacroInfo = function(index)
    local macro = Macro(index)
    if macro then return macro.name, 134400, macro.body end
end
GetNumMacros = function() return #account, #character end
CreateMacro = function(name, icon, body, perCharacter)
    assert(not combat)
    local list = perCharacter and character or account
    list[#list + 1] = { name = name, body = body }
    creates = creates + 1
    return #list + (perCharacter and MAX_ACCOUNT_MACROS or 0)
end
EditMacro = function(index, name, icon, body)
    assert(not combat, "Edited a macro during combat")
    assert(name == nil and icon == nil, "Refresh changed a macro name or icon")
    Macro(index).body = body
    edits = edits + 1
end
PickupMacro = function(index)
    assert(not combat and Macro(index), "Picked up an invalid macro")
    picked = index
end

local function Body(kind, id)
    return "#showtooltip\n# m_utils:" .. kind .. "\n" .. (id and ("/use item:" .. id) or "/stopmacro")
end
local mod, addon = test.reload(nil)
assert(scans == 0 and creates == 0, "Login scanned bags or created macros without opting in")
assert(next(mod._slashKeys) == nil, "Consumables added slash commands")
test.selectPreset("BestFood")
assert(m_utilsMacroName:GetText() == "BestFood" and m_utilsMacroBody:GetText() == Body("BestFood", 1600))
assert(requested[1300], "Uncached item data was not requested")
assert(creates == 0, "Preview created a macro")
m_utilsMacroAddAccount.scripts.OnClick()
assert(account[1].name == "BestFood" and account[1].body == Body("BestFood", 1600))
assert(picked == 1, "BestFood was not put on the cursor")
test.selectPreset("BestDrink")
m_utilsMacroAddCharacter.scripts.OnClick()
assert(character[1].name == "BestDrink" and character[1].body == Body("BestDrink", 2000))
assert(picked == MAX_ACCOUNT_MACROS + 1, "BestDrink was not put on the cursor")
assert(creates == 2 and edits == 0)

-- Do not adopt an unrelated macro just because its name matches a preset.
account[2] = { name = "BestDrink", body = "/say mine" }
m_utilsMacroAddAccount.scripts.OnClick()
test.lastMessageContains("nothing was overwritten")
assert(account[2].body == "/say mine" and creates == 2)
account[3] = { name = "Sit", body = "/sit" }
account[4] = { name = "Edited food", body = Body("BestFood", 100) .. "\n/say custom" }
test.fire("BAG_UPDATE_DELAYED")
assert(edits == 0 and account[4].body:find("/say custom", 1, true), "Refresh modified a custom macro")

-- Managed macros can be renamed; the marker, not the name or index, identifies them.
test.selectPreset("BestFood")
m_utilsMacroName:SetText("Lunch")
m_utilsMacroAddAccount.scripts.OnClick()
assert(account[5].name == "Lunch" and creates == 3)
bags[0][16] = false -- use the next best food when the strongest stack is depleted
test.fire("BAG_UPDATE_DELAYED")
assert(account[1].body == Body("BestFood", 300) and account[5].body == Body("BestFood", 300))
assert(account[5].name == "Lunch" and character[1].body == Body("BestDrink", 2000))
assert(account[3].body == "/sit")
local unchanged = edits
test.fire("BAG_UPDATE_DELAYED")
assert(edits == unchanged, "Unchanged inventory rewrote macros")
account[1].body = account[1].body .. "\n"
test.fire("BAG_UPDATE_DELAYED")
assert(edits == unchanged, "A trailing newline caused repeated updates")

-- Honor the level supplied by PLAYER_LEVEL_UP even if UnitLevel still lags.
test.fire("PLAYER_LEVEL_UP", 55)
assert(account[1].body == Body("BestFood", 1200))
assert(character[1].body == Body("BestDrink", 1200), "Combined food/drink was not eligible for both")
level = 55
items[1300].unloaded = false
test.fire("GET_ITEM_INFO_RECEIVED", 1300, true)
assert(account[1].body == Body("BestFood", 1300), "Loaded food data did not refresh macros")
assert(character[1].body == Body("BestDrink", 1200))

-- Inventory changes in combat must wait; even previewing must not scan bags.
combat = true
bags[0], bags[4] = { Slot(100), Slot(200) }, {}
unchanged = edits
local priorScans = scans
test.fire("BAG_UPDATE_DELAYED")
test.selectPreset("BestFood")
assert(edits == unchanged and scans == priorScans, "Combat changed macros or scanned bags")
combat = false
test.fire("PLAYER_REGEN_ENABLED")
assert(account[1].body == Body("BestFood", 100) and character[1].body == Body("BestDrink", 200))
assert(mod.bestConsumables.BestFood.amount == 61.2 and mod.bestConsumables.BestDrink.amount == 151.2,
    "Decimal restoration amounts were not parsed correctly")

assert(addon:DisableModule(mod))
bags[0] = {}
unchanged = edits
test.fire("BAG_UPDATE_DELAYED")
assert(edits == unchanged, "Disabled module updated macros")
assert(addon:EnableModule(mod))
assert(account[1].body == Body("BestFood") and character[1].body == Body("BestDrink"),
    "Empty bags left an unusable item selected")
assert(creates == 3, "Refresh automatically recreated macros")
assert(account[2].body == "/say mine" and account[3].body == "/sit")

-- Account macros follow the current character after reload/login; character
-- macros remain separate, and no addon SavedVariables grant ownership.
local firstCharacter = character
character = {}
bags[0] = { Slot(100), Slot(400) }
-- Macro data can arrive after both addon enable and entering the world.
local loadedMacroInfo = GetMacroInfo
GetMacroInfo = function() end
mod, addon = test.reload(nil)
test.fire("PLAYER_ENTERING_WORLD", true, false)
assert(account[1].body == Body("BestFood"), "Unavailable macros were refreshed before loading")
GetMacroInfo = loadedMacroInfo
test.fire("UPDATE_MACROS")
assert(account[1].body == Body("BestFood", 100) and account[5].body == Body("BestFood", 100))
unchanged = edits
test.fire("UPDATE_MACROS")
assert(edits == unchanged, "Macro updates repeatedly rewrote unchanged BestFood macros")
assert(#character == 0 and firstCharacter[1].body == Body("BestDrink"))
test.selectPreset("BestDrink")
assert(m_utilsMacroBody:GetText() == Body("BestDrink", 400))
m_utilsMacroAddCharacter.scripts.OnClick()
assert(character[1].body == Body("BestDrink", 400) and #firstCharacter == 1)
assert(creates == 4)

-- Prefer usable Well Fed food and drink even over stronger ordinary ones.
-- Within each group restoration still decides the selection.
bags[0] = { Slot(1300), Slot(1700), Slot(1800), Slot(1200), Slot(1900), Slot(1950), Slot(1960, true) }
test.fire("BAG_UPDATE_DELAYED")
assert(account[1].body == Body("BestFood", 1800), "Stronger plain food outranked usable Well Fed food")
assert(character[1].body == Body("BestDrink", 1800), "Stronger plain drink outranked usable Well Fed drink")
bags[0][8] = Slot(1600)
test.fire("BAG_UPDATE_DELAYED")
assert(account[1].body == Body("BestFood", 1600), "Did not select the strongest Well Fed food")
bags[0][8], bags[0][3] = false, false
test.fire("BAG_UPDATE_DELAYED")
assert(account[1].body == Body("BestFood", 1700), "Remaining Well Fed food lost its priority")
assert(character[1].body == Body("BestDrink", 1200), "Did not fall back to the strongest ordinary drink")
bags[0][2] = false
test.fire("BAG_UPDATE_DELAYED")
assert(account[1].body == Body("BestFood", 1300), "Did not fall back to the strongest ordinary food")
assert(character[1].body == Body("BestDrink", 1200))
assert(creates == 4, "Priority changes created macros automatically")

-- Deleted macros are not recreated, and removing the marker stops management.
account[1].body = "#showtooltip\n/use item:100"
table.remove(account, 5)
character = {}
unchanged = edits
priorScans = scans
test.fire("BAG_UPDATE_DELAYED")
assert(edits == unchanged and scans == priorScans and creates == 4)

-- Creation itself refreshes the selection, even if the preview became stale
-- and no bag event has fired between previewing and clicking Add.
account, character = {}, {}
bags[0] = { Slot(100), Slot(200) }
test.selectPreset("BestFood")
assert(m_utilsMacroBody:GetText() == Body("BestFood", 100))
bags[0] = { Slot(300), Slot(400) }
m_utilsMacroAddAccount.scripts.OnClick()
assert(account[1].body == Body("BestFood", 300), "Food creation waited for a bag update")
test.selectPreset("BestDrink")
assert(m_utilsMacroBody:GetText() == Body("BestDrink", 400))
bags[0] = { Slot(100), Slot(200) }
m_utilsMacroAddCharacter.scripts.OnClick()
assert(character[1].body == Body("BestDrink", 200), "Drink creation waited for a bag update")
assert(creates == 6)

-- Instant potions are separate from food/drink. Healthstones use known Classic
-- item IDs (including improved variants), not a loose item-name match.
items[2100] = { text = "Use: Restores 100 to 200 health.", subclass = 1 }
items[2200] = { text = "Use: Restores 1,050 to 1,750 health.", subclass = 1, level = 50 }
items[2300] = { text = "Use: Restores 1,350 to 2,250 mana.", subclass = 1, level = 49 }
items[2400] = { text = "Use: Restores 1440 to 1760 health and mana.", subclass = 1, level = 55 }
items[2500] = { text = "Use: Restores 100% health.", subclass = 1 }
items[2600] = { text = "Use: Restores 99999 mana.", subclass = 0 }
items[2700] = { text = "Use: Increases your health by 99999.", subclass = 1 }
items[2800] = { text = "Use: Restores 99999 health.", subclass = 1, level = 60 }
items[2900] = { text = "Use: Restores 99999 mana.", subclass = 1, unusable = true }
items[3000] = { text = "Use: Restores 99999 health.", subclass = 1 }
items[3100] = { text = "Use: Instantly restores 99999 life.", subclass = 0 }
items[3200] = { text = "Use: Restores 99999 health.", subclass = 7 }
items[3300] = { text = "Use: Restores 99999 health.", subclass = 5 }
items[3400] = { text = "Use: Restores 99999 health.", class = 9, subclass = 1 }
items[3500] = { text = "Use: Restores 9999 health.", subclass = 1, unloaded = true }
items[3600] = { text = "Use: Restores 900 to 1800 health.", subclass = 1 }
items[3700] = { text = "Use: Restores 1400 health.", subclass = 1 }
items[3800] = { text = "|cff00ff00Use: Restores 1,400-2,400 mana.|r", subclass = 1 }
items[3900] = { text = "Use: Restores 500.5 to 501.5 health.", subclass = 1 }
items[4000] = { text = "Use: Restores 99999 health over 10 sec.", subclass = 1 }
items[9421] = { text = "Use: Instantly restores 1200 life.", subclass = 0 }
items[19013] = { text = "Use: Instantly restores 1440 life.", subclass = 0 }
bags[0], bags[4] = { Slot(100), Slot(200), Slot(9421) }, { Slot(3800) }
for id = 2100, 4000, 100 do
    if id ~= 2400 then bags[0][#bags[0] + 1] = Slot(id, id == 3000) end
end
local best = mod:FindBestConsumables()
assert(best.BestHpPotion.id == 2200 and best.BestHpPotion.amount == 1400,
    "Healing potions were not ranked by average restoration")
assert(best.BestManaPotion.id == 3800 and best.BestManaPotion.amount == 1900)
assert(best.BestHealthstone.id == 9421, "Healthstone-only selection chose a stronger healing potion")
assert(best.BestFood.id == 100 and best.BestDrink.id == 200, "Potions contaminated food/drink selection")
assert(requested[3500], "Uncached potion data was not requested")
local potionCreates = creates
test.selectPreset("BestHpPotion")
assert(m_utilsMacroName:GetText() == "BestHpPotion" and m_utilsMacroBody:GetText() == Body("BestHpPotion", 2200))
assert(creates == potionCreates, "Potion preview created a macro")
-- Creation refreshes a stale preview; a strong Healthstone can outrank potions.
bags[0][#bags[0] + 1] = Slot(19013)
m_utilsMacroAddAccount.scripts.OnClick()
local hpIndex = #account
assert(account[hpIndex].name == "BestHpPotion" and account[hpIndex].body == Body("BestHpPotion", 19013))
assert(picked == hpIndex and creates == potionCreates + 1)
test.selectPreset("BestManaPotion")
assert(m_utilsMacroName:GetText() == "BestManaPotion"
    and m_utilsMacroBody:GetText() == Body("BestManaPotion", 3800))
m_utilsMacroAddCharacter.scripts.OnClick()
local manaIndex = #character
assert(character[manaIndex].body == Body("BestManaPotion", 3800))
assert(picked == MAX_ACCOUNT_MACROS + manaIndex and creates == potionCreates + 2)

-- Rejuvenation potions can qualify for both, but each macro uses its own
-- resource amount. Fixed amounts and decimal ranges are supported as well.
bags[0], bags[4] = { Slot(2400), Slot(9421) }, {}
account[hpIndex].name = "Survival"
account[#account + 1] = { name = "BestHpPotion", body = "/say mine" }
account[#account + 1] = { name = "Custom potion", body = Body("BestHpPotion", 2100) .. "\n/say custom" }
test.fire("BAG_UPDATE_DELAYED")
assert(account[hpIndex].body == Body("BestHpPotion", 2400) and account[hpIndex].name == "Survival")
assert(character[manaIndex].body == Body("BestManaPotion", 2400))
assert(account[#account - 1].body == "/say mine" and account[#account].body:find("/say custom", 1, true))
unchanged = edits
test.fire("BAG_UPDATE_DELAYED")
assert(edits == unchanged, "Unchanged potion selection rewrote macros")
bags[0] = { Slot(3900) }
best = mod:FindBestConsumables()
assert(best.BestHpPotion.amount == 501 and not best.BestManaPotion)

-- Both potion previews and inventory changes defer all scans/edits in combat.
combat = true
bags[0] = { Slot(2100) }
priorScans = scans
test.fire("BAG_UPDATE_DELAYED")
test.selectPreset("BestHpPotion")
test.selectPreset("BestManaPotion")
assert(scans == priorScans and edits == unchanged)
combat = false
test.fire("PLAYER_REGEN_ENABLED")
assert(account[hpIndex].body == Body("BestHpPotion", 2100))
assert(character[manaIndex].body == Body("BestManaPotion"), "Missing mana potions did not produce a no-op")
assert(creates == potionCreates + 2, "Refreshing potions created macros")

-- All Era Healthstone ranks and talent variants are recognized, including
-- tooltips that say "life" instead of "health".
for _, id in ipairs({ 5512, 5511, 5509, 5510, 9421,
    19004, 19005, 19006, 19007, 19008, 19009, 19010, 19011, 19012, 19013 }) do
    items[id] = { text = "Use: Instantly restores 100 life.", subclass = 0 }
    bags[0] = { Slot(id) }
    best = mod:FindBestConsumables()
    assert(best.BestHpPotion.id == id and not best.BestManaPotion, "Missed Healthstone " .. id)
    assert(best.BestHealthstone.id == id, "Healthstone-only selection missed rank " .. id)
end
items[3500].unloaded = false
bags[0] = { Slot(3500) }
test.fire("GET_ITEM_INFO_RECEIVED", 3500, true)
assert(account[hpIndex].body == Body("BestHpPotion", 3500), "Loaded potion data did not refresh")
bags[0] = { Slot(2800) }
test.fire("PLAYER_LEVEL_UP", 60)
assert(account[hpIndex].body == Body("BestHpPotion", 2800), "Potion level-up refresh used the old player level")
assert(addon:DisableModule(mod))
bags[0] = {}
unchanged = edits
test.fire("BAG_UPDATE_DELAYED")
assert(edits == unchanged, "Disabled module updated potion macros")
assert(addon:EnableModule(mod))
assert(account[hpIndex].body == Body("BestHpPotion") and character[manaIndex].body == Body("BestManaPotion"))
assert(creates == potionCreates + 2 and next(mod._slashKeys) == nil)

-- The separate Healthstone preset uses the same creation, ownership, and
-- outside-combat updates, but never falls back to a healing potion.
items[9421].text = "Use: Instantly restores 1200 life."
items[19013].text = "Use: Instantly restores 1440 life."
bags[0] = { Slot(2200), Slot(9421), Slot(3100) }
local stoneCreates = creates
test.selectPreset("BestHealthstone")
assert(m_utilsMacroName:GetText() == "BestHealthstone"
    and m_utilsMacroBody:GetText() == Body("BestHealthstone", 9421))
assert(creates == stoneCreates, "Healthstone preview created a macro")
bags[0][4] = Slot(19013)
m_utilsMacroAddAccount.scripts.OnClick()
local stoneIndex = #account
assert(account[stoneIndex].body == Body("BestHealthstone", 19013) and picked == stoneIndex,
    "Healthstone creation did not refresh the stale preview")
m_utilsMacroAddCharacter.scripts.OnClick()
local characterStoneIndex = #character
assert(character[characterStoneIndex].body == Body("BestHealthstone", 19013)
    and picked == MAX_ACCOUNT_MACROS + characterStoneIndex)
assert(creates == stoneCreates + 2)
account[stoneIndex].name = "Stone"
account[#account + 1] = { name = "Edited stone", body = Body("BestHealthstone", 9421) .. "\n/say custom" }
unchanged = edits
test.fire("BAG_UPDATE_DELAYED")
assert(edits == unchanged, "Unchanged Healthstone selection rewrote macros")
combat = true
bags[0] = { Slot(2200) }
priorScans = scans
test.fire("BAG_UPDATE_DELAYED")
test.selectPreset("BestHealthstone")
assert(scans == priorScans and edits == unchanged
    and m_utilsMacroBody:GetText() == Body("BestHealthstone", 19013))
combat = false
test.fire("PLAYER_REGEN_ENABLED")
assert(account[stoneIndex].body == Body("BestHealthstone")
    and character[characterStoneIndex].body == Body("BestHealthstone"),
    "Missing Healthstones fell back to a potion")
assert(account[stoneIndex].name == "Stone" and account[#account].body:find("/say custom", 1, true))
bags[0] = { Slot(9421), Slot(19013, true), Slot(2200) }
test.fire("BAG_UPDATE_DELAYED")
assert(account[stoneIndex].body == Body("BestHealthstone", 9421), "Locked Healthstone was selected")
bags[0][2].isLocked = false
test.fire("BAG_UPDATE_DELAYED")
assert(account[stoneIndex].body == Body("BestHealthstone", 19013))
assert(creates == stoneCreates + 2 and next(mod._slashKeys) == nil)

-- Active Well Fed chooses the highest healing food overall; without it, Well
-- Fed food is preferred. Player aura transitions refresh managed macros.
local localizedWellFedName = "Wohlgenährt"
local oldCSpell, oldGetSpellInfo = C_Spell, GetSpellInfo
local oldUnitAuras, oldUnitBuff = C_UnitAuras, UnitBuff
local oldSecrets = C_Secrets
local spellNames = { [19705] = localizedWellFedName }
C_Spell = setmetatable({
    GetSpellInfo = function(id)
        local name = spellNames[id]
        if name then return { name = name, iconID = id } end
        return oldCSpell and oldCSpell.GetSpellInfo and oldCSpell.GetSpellInfo(id)
    end,
}, { __index = oldCSpell })
GetSpellInfo = function(id)
    local name = spellNames[id]
    if name then return name, id end
    return oldGetSpellInfo and oldGetSpellInfo(id)
end
local auras = { player = {}, target = {}, party1 = {} }
C_UnitAuras = {
    GetBuffDataByIndex = function(unit, index)
        return auras[unit] and auras[unit][index]
    end,
}
UnitBuff = function(unit, index)
    local aura = auras[unit] and auras[unit][index]
    if aura then
        return aura.name, 1, 0, nil, 600, 600, "player", false, false, aura.spellId
    end
end
local localizedAura = { name = localizedWellFedName, spellId = 19706 }
local representativeAura = { name = "Aura display name", spellId = 19705 }

level, combat = 60, false
bags[0], bags[4] = { Slot(1600), Slot(1000) }, {}
account, character = {}, {}
test.selectPreset("BestFood")
m_utilsMacroAddAccount.scripts.OnClick()
local foodIndex = #account
assert(account[foodIndex].body == Body("BestFood", 1600),
    "Absent Well Fed did not prefer Well Fed food")

auras.player = { localizedAura }
test.fire("UNIT_AURA", "player")
assert(account[foodIndex].body == Body("BestFood", 1000),
    "Active Well Fed did not choose the highest healing food overall")

-- The English name is unrelated when the localized spell name differs.
auras.player = { { name = "Well Fed", spellId = 25694 } }
test.fire("UNIT_AURA", "player")
assert(account[foodIndex].body == Body("BestFood", 1600),
    "Well Fed detection ignored the localized spell name")

-- Classic/representative spell ID 19705 is accepted directly.
auras.player = { representativeAura }
test.fire("UNIT_AURA", "player")
assert(account[foodIndex].body == Body("BestFood", 1000),
    "Representative Well Fed spell ID was not recognized")

-- Other units' aura events are ignored.
auras.player, auras.target = {}, { localizedAura }
priorScans, unchanged = scans, edits
test.fire("UNIT_AURA", "target")
assert(scans == priorScans and edits == unchanged
    and account[foodIndex].body == Body("BestFood", 1000),
    "Target UNIT_AURA refreshed BestFood")
test.fire("UNIT_AURA", "player")
assert(account[foodIndex].body == Body("BestFood", 1600),
    "Losing player Well Fed did not refresh BestFood")
auras.party1 = { localizedAura }
priorScans = scans
test.fire("UNIT_AURA", "party1")
assert(scans == priorScans and account[foodIndex].body == Body("BestFood", 1600),
    "Party UNIT_AURA refreshed BestFood")

-- Combat defers player Well Fed refreshes until leaving combat.
auras.player = { localizedAura }
test.fire("UNIT_AURA", "player")
assert(account[foodIndex].body == Body("BestFood", 1000))
combat = true
auras.player = {}
priorScans, unchanged = scans, edits
test.fire("UNIT_AURA", "player")
assert(scans == priorScans and edits == unchanged
    and account[foodIndex].body == Body("BestFood", 1000),
    "Combat Well Fed loss scanned bags or edited macros")
combat = false
test.fire("PLAYER_REGEN_ENABLED")
assert(account[foodIndex].body == Body("BestFood", 1600),
    "Leaving combat did not apply the Well Fed loss")
combat = true
auras.player = { localizedAura }
priorScans, unchanged = scans, edits
test.fire("UNIT_AURA", "player")
assert(scans == priorScans and edits == unchanged
    and account[foodIndex].body == Body("BestFood", 1600),
    "Combat Well Fed gain scanned bags or edited macros")
combat = false
test.fire("PLAYER_REGEN_ENABLED")
assert(account[foodIndex].body == Body("BestFood", 1000),
    "Leaving combat did not apply the Well Fed gain")

-- Unreadable/secret auras fall back to the absent-Well-Fed preference.
C_Secrets = { ShouldAurasBeSecret = function() return true end }
test.fire("BAG_UPDATE_DELAYED")
assert(account[foodIndex].body == Body("BestFood", 1600),
    "Unreadable auras still treated Well Fed as active")
C_Secrets = nil
test.fire("BAG_UPDATE_DELAYED")
assert(account[foodIndex].body == Body("BestFood", 1000),
    "Readable auras did not restore active Well Fed selection")

-- BestDrink follows the same Well Fed preference as BestFood. Usable Well Fed
-- drinks outrank stronger ordinary drinks while the player lacks Well Fed;
-- with the buff active, all drinks are ranked by mana restoration.
items[4500] = { text = "Use: Restores 2,000 mana over 30 sec.", buff = "You will become well fed." }
items[4600] = { text = "Use: Restores 9,999 mana over 30 sec.", buff = "You will become well fed.", unusable = true }
level, combat = 60, false
auras.player = {}
bags[0], bags[4] = { Slot(1600), Slot(1000), Slot(1800), Slot(1200), Slot(400) }, {}
account, character = {}, {}
test.selectPreset("BestFood")
m_utilsMacroAddAccount.scripts.OnClick()
local wellFedFoodIndex = #account
test.selectPreset("BestDrink")
m_utilsMacroAddAccount.scripts.OnClick()
local wellFedDrinkIndex = #account
assert(account[wellFedFoodIndex].body == Body("BestFood", 1600),
    "Absent Well Fed did not prefer Well Fed food before BestDrink check")
assert(account[wellFedDrinkIndex].body == Body("BestDrink", 1800),
    "Absent Well Fed did not prefer Well Fed drink over stronger ordinary drink")

bags[0][#bags[0] + 1] = Slot(4500)
bags[0][#bags[0] + 1] = Slot(4600)
test.fire("BAG_UPDATE_DELAYED")
assert(account[wellFedDrinkIndex].body == Body("BestDrink", 4500),
    "Well Fed drinks were not ranked by mana restoration or unusable drink was chosen")
assert(account[wellFedFoodIndex].body == Body("BestFood", 1600),
    "BestDrink ranking changed BestFood selection")

auras.player = { localizedAura }
test.fire("UNIT_AURA", "player")
assert(account[wellFedDrinkIndex].body == Body("BestDrink", 1200),
    "Active Well Fed did not rank all drinks by mana restoration")
assert(account[wellFedFoodIndex].body == Body("BestFood", 1000),
    "BestDrink Well Fed gain changed BestFood selection")

auras.player = {}
test.fire("UNIT_AURA", "player")
assert(account[wellFedDrinkIndex].body == Body("BestDrink", 4500),
    "Losing Well Fed did not restore Well Fed drink preference")
assert(account[wellFedFoodIndex].body == Body("BestFood", 1600),
    "BestDrink Well Fed loss changed BestFood selection")

auras.player = { localizedAura }
test.fire("UNIT_AURA", "player")
assert(account[wellFedDrinkIndex].body == Body("BestDrink", 1200)
    and account[wellFedFoodIndex].body == Body("BestFood", 1000))
combat = true
auras.player = {}
priorScans, unchanged = scans, edits
test.fire("UNIT_AURA", "player")
assert(scans == priorScans and edits == unchanged
    and account[wellFedDrinkIndex].body == Body("BestDrink", 1200)
    and account[wellFedFoodIndex].body == Body("BestFood", 1000),
    "Combat Well Fed loss refreshed BestDrink or BestFood")
combat = false
test.fire("PLAYER_REGEN_ENABLED")
assert(account[wellFedDrinkIndex].body == Body("BestDrink", 4500)
    and account[wellFedFoodIndex].body == Body("BestFood", 1600),
    "Leaving combat did not apply Well Fed loss to BestDrink and BestFood")
combat = true
auras.player = { localizedAura }
priorScans, unchanged = scans, edits
test.fire("UNIT_AURA", "player")
assert(scans == priorScans and edits == unchanged
    and account[wellFedDrinkIndex].body == Body("BestDrink", 4500)
    and account[wellFedFoodIndex].body == Body("BestFood", 1600),
    "Combat Well Fed gain refreshed BestDrink or BestFood")
combat = false
test.fire("PLAYER_REGEN_ENABLED")
assert(account[wellFedDrinkIndex].body == Body("BestDrink", 1200)
    and account[wellFedFoodIndex].body == Body("BestFood", 1000),
    "Leaving combat did not apply Well Fed gain to BestDrink and BestFood")

C_Spell, GetSpellInfo = oldCSpell, oldGetSpellInfo
C_UnitAuras, UnitBuff = oldUnitAuras, oldUnitBuff
C_Secrets = oldSecrets

C_Container, C_Item, C_TooltipInfo = oldContainer, oldItem, oldTooltip
UnitLevel, InCombatLockdown = oldLevel, oldCombat
GetMacroInfo, GetNumMacros, CreateMacro, EditMacro = oldInfo, oldCount, oldCreate, oldEdit
PickupMacro = oldPickup
MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS = oldAccountLimit, oldCharacterLimit
