local test = ...
local mod, addon, fire = test.mod, test.addon, test.fire
local function Settings(text, enabled) return { expression = text, enabled = enabled ~= false } end
local function Evaluate(text, id, group)
    return mod:EvaluateConditions(id or 21562, group, nil, Settings(text))
end

assert(not mod.enabled)
assert(mod:GetConditionSettings(21562).expression == "")
assert(not mod:GetConditionSettings(21562).enabled)
assert(not mod:GetConditionSettings(nil, { ids = { 1459 } }).enabled)
test.setKnown(false)
assert(mod:EvaluateConditions(21562), "Default conditions required a learned spell")
assert(mod:SaveConditionSettings(21562, nil, Settings("", false)))
assert(not Evaluate("KnowsTrackedSpell()"), "Has skill did not require a learned spell")
test.setKnown({ [687] = true })
assert(Evaluate("KnowsTrackedSpell()", nil, { ids = { 706, 687 } }), "Group skill check did not accept any member")
test.setKnown(false)
GetNumSpellTabs = function() return 1 end
GetSpellTabInfo = function() return "Spells", nil, 0, 1 end
GetSpellBookItemInfo = function() return "SPELL", 11735 end
assert(Evaluate("KnowsTrackedSpell()", nil, { ids = { 706 } }), "Known higher rank did not satisfy group skill check")
GetNumSpellTabs, GetSpellTabInfo, GetSpellBookItemInfo = nil, nil, nil
local oldEnum = Enum
Enum = { SpellBookSpellBank = { Player = 0 }, SpellBookItemType = { Spell = 1, FutureSpell = 2 } }
local future = true
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 1 } end,
    GetSpellBookItemInfo = function() return { spellID = 11735, itemType = future and 2 or 1 } end,
}
assert(not Evaluate("KnowsTrackedSpell()", nil, { ids = { 706 } }), "An unlearned future spell counted as known")
future = false
assert(Evaluate("KnowsTrackedSpell()", nil, { ids = { 706 } }))
C_SpellBook, Enum = nil, oldEnum
test.setKnown(true)

-- Pet checks use living pets and locale-independent demon IDs, not pet names.
do
    local oldExists, oldDead, oldClass, oldGUID = UnitExists, UnitIsDeadOrGhost, UnitClass, UnitGUID
    local exists, dead, class, creatureID = false, false, "WARLOCK", 416
    UnitExists = function(unit) if unit == "pet" then return exists end; return oldExists(unit) end
    UnitIsDeadOrGhost = function(unit) assert(unit == "pet"); return dead end
    UnitClass = function(unit) assert(unit == "player"); return "Localized class", class end
    UnitGUID = function(unit)
        assert(unit == "pet")
        return creatureID and ("Pet-0-123-0-1-" .. creatureID .. "-0000123456")
    end
    local demons = {
        { "IfWarlockImpActive", 416 }, { "IfWarlockVoidWalkerActive", 1860 },
        { "IfWarlockSuccubusActive", 1863 }, { "IfWarlockFelhunterActive", 417 },
    }
    assert(not Evaluate("IfPetActive()"))
    for _, demon in ipairs(demons) do assert(not Evaluate(demon[1] .. "()")) end
    exists = true
    assert(Evaluate("IfPetActive()"))
    for _, active in ipairs(demons) do
        creatureID = active[2]
        for _, demon in ipairs(demons) do
            assert(Evaluate(demon[1] .. "()") == (demon == active), "Wrong demon matched")
            assert(not addon.BuffConditions.Validate(demon[1] .. "(1)"))
        end
    end
    dead = true
    assert(not Evaluate("IfPetActive()") and not Evaluate("IfWarlockFelhunterActive()"))
    dead, class, creatureID = false, "HUNTER", 416
    assert(Evaluate("IfPetActive()") and not Evaluate("IfWarlockImpActive()"))
    class, creatureID = "WARLOCK", nil
    assert(not Evaluate("IfWarlockImpActive()"), "Unknown pet identity matched a demon")
    creatureID = 416
    local savedBuffAPI = UnitBuff
    UnitBuff = function() end
    local saved, groups = mod.db.buffConditions[21562], mod:GetGroups()
    local tracked = {}
    for i, group in ipairs(groups) do tracked[i], group.tracked = group.tracked, false end
    assert(mod:SaveConditionSettings(21562, nil, Settings("IfWarlockImpActive()")))
    assert(addon:EnableModule("m_buffs"))
    assert(mod.display:IsShown())
    exists = false
    fire("UNIT_PET", "target")
    assert(mod.display:IsShown(), "Another unit's pet refreshed reminders")
    fire("UNIT_PET", "player")
    assert(not mod.display:IsShown(), "Dismissed pet did not suppress reminder")
    exists = true
    fire("PET_BAR_UPDATE")
    assert(mod.display:IsShown())
    dead = true
    fire("UNIT_HEALTH", "pet")
    assert(not mod.display:IsShown(), "Dead pet still matched")
    dead = false
    fire("UNIT_FLAGS", "pet")
    assert(mod.display:IsShown(), "Revived pet did not match")
    creatureID = 1860
    fire("UNIT_PET", "player")
    assert(not mod.display:IsShown(), "Switched demon still matched")
    assert(addon:DisableModule("m_buffs"))
    mod.db.buffConditions[21562] = saved
    for i, group in ipairs(groups) do group.tracked = tracked[i] end
    UnitExists, UnitIsDeadOrGhost, UnitClass, UnitGUID = oldExists, oldDead, oldClass, oldGUID
    UnitBuff = savedBuffAPI
end

local inCombat, inParty, activeSpec = false, false, 1
UnitAffectingCombat = function(unit) assert(unit == "player"); return inCombat end
IsInGroup = function() return inParty end
GetActiveTalentGroup = function() return activeSpec end
assert(Evaluate("ActiveSpec(1)") and not Evaluate("ActiveSpec(2)"))
local primarySpecAPI = GetActiveTalentGroup
GetActiveTalentGroup = nil
GetActiveSpecGroup = function() return 2 end
assert(Evaluate("ActiveSpec(2)"), "Fallback active-spec API failed")
GetActiveSpecGroup = nil
assert(not Evaluate("ActiveSpec(1)"), "Missing spec API incorrectly assumed slot 1")
GetActiveTalentGroup = primarySpecAPI
local partyAPI = IsInGroup
IsInGroup = nil
GetNumPartyMembers = function() return 0 end
GetNumRaidMembers = function() return 10 end
assert(Evaluate("InParty()"), "Legacy raid membership did not satisfy InParty")
IsInGroup, GetNumPartyMembers, GetNumRaidMembers = partyAPI, nil, nil

local weapons = { [16] = "|Hitem:1|h[Quel'Serrar]|h" }
GetInventoryItemLink = function(unit, slot) assert(unit == "player"); return weapons[slot] end
GetItemInfoInstant = function(link)
    return 1, nil, nil, nil, nil, link:find("Shield", 1, true) and 4 or 2
end
assert(Evaluate('WeaponEquipped("quel\'serrar")'), "Weapon names should match case-insensitively")
weapons = { [17] = "|Hitem:2|h[Shield]|h" }
assert(not Evaluate('WeaponEquipped("Shield")'), "An offhand shield matched as a weapon")
weapons = { [18] = "|Hitem:3|h[Wand]|h" }
assert(Evaluate('WeaponEquipped("Wand")'), "Ranged weapon slot was ignored")
weapons = { [16] = "|Hitem:1|h[Quel'Serrar]|h" }

local oldUnitBuff = UnitBuff
local auras = { { name = "Arcane Intellect", id = 1459 } }
UnitBuff = function(unit, index)
    local aura = auras[index]
    if aura then return aura.name, 135932, 0, nil, 1800, 1800, "player", false, false, aura.id end
end
fire("UNIT_AURA", "player")
assert(Evaluate('HasBuff("arcane intellect")') and Evaluate("HasBuff(1459)"))
assert(not Evaluate("HasBuff(21562)"))

-- Action bar page conditions accept positive pages and refresh reminders on page changes.
do
    local oldGetActionBarPage = GetActionBarPage
    local page = 1
    GetActionBarPage = function() return page end
    assert(addon.BuffConditions.Validate("ActionBarPage(1)"))
    assert(addon.BuffConditions.Validate("ActionBarPage(12)"))
    for _, invalid in ipairs({ "ActionBarPage()", "ActionBarPage(0)", 'ActionBarPage("1")',
        "ActionBarPage(-1)" }) do
        assert(not addon.BuffConditions.Validate(invalid), "Invalid action bar page accepted: " .. invalid)
    end
    assert(Evaluate("ActionBarPage(1)") and not Evaluate("ActionBarPage(2)"))
    page = 2
    assert(Evaluate("ActionBarPage(2)") and not Evaluate("ActionBarPage(1)"))
    GetActionBarPage = nil
    assert(not Evaluate("ActionBarPage(2)"), "Missing action bar API incorrectly matched a page")
    GetActionBarPage = function() return page end

    page = 1
    local saved = mod.db.buffConditions[21562]
    assert(mod:SaveConditionSettings(21562, nil, Settings("ActionBarPage(2)")))
    assert(addon:EnableModule("m_buffs"))
    assert(not mod.display:IsShown(), "Nonmatching action bar page showed a reminder")
    page = 2
    fire("ACTIONBAR_PAGE_CHANGED")
    assert(mod.display:IsShown() and mod.icons[1].spellID == 21562,
        "Action bar page change did not refresh the reminder")
    page = 1
    fire("ACTIONBAR_PAGE_CHANGED")
    assert(not mod.display:IsShown(), "Nonmatching action bar page refreshed a reminder")
    assert(addon:DisableModule("m_buffs"))
    mod.db.buffConditions[21562] = saved
    GetActionBarPage = oldGetActionBarPage
end

local text = 'KnowsTrackedSpell() and ActiveSpec(2) and InCombat() and InParty()'
    .. ' and HasBuff("Arcane Intellect") and WeaponEquipped("Quel\'Serrar")'
assert(mod:SaveConditionSettings(21562, nil, Settings(text)))
assert(not mod.enabled and not mod.display:IsShown(), "Saving conditions enabled a disabled module")
assert(test.buffCheck(21562).conditions:GetChecked())
assert(addon:EnableModule("m_buffs"))
assert(not mod.display:IsShown())
activeSpec = 2
fire("ACTIVE_TALENT_GROUP_CHANGED")
assert(not mod.display:IsShown(), "AND conditions passed before all clauses matched")
inCombat = true
fire("PLAYER_REGEN_DISABLED")
assert(not mod.display:IsShown())
inParty = true
fire("GROUP_ROSTER_UPDATE")
assert(mod.display:IsShown() and mod.icons[1].spellID == 21562)
weapons = {}
fire("PLAYER_EQUIPMENT_CHANGED", 16)
assert(not mod.display:IsShown())
weapons = { [16] = "|Hitem:1|h[Quel'Serrar]|h" }
fire("UNIT_INVENTORY_CHANGED", "target")
assert(not mod.display:IsShown(), "Another unit's equipment refreshed reminders")
fire("UNIT_INVENTORY_CHANGED", "player")
assert(mod.display:IsShown())
inCombat = false
fire("PLAYER_REGEN_ENABLED")
assert(not mod.display:IsShown())
inCombat = true
fire("PLAYER_REGEN_DISABLED")
test.setKnown(false)
fire("SPELLS_CHANGED")
assert(not mod.display:IsShown(), "Spell knowledge changes were not reevaluated")
test.setKnown(true)
fire("SPELLS_CHANGED")
assert(mod.display:IsShown())
auras = {}
fire("UNIT_AURA", "player")
assert(mod.icons[1].groupName == "Either caster buff" and not mod.icons[2]:IsShown(),
    "Required buff condition did not suppress the individual reminder")

local group = mod:GetGroups()[2]
assert(mod:SaveConditionSettings(nil, group, Settings("ActiveSpec(1)")))
assert(not mod.display:IsShown(), "Group conditions were not applied")
activeSpec = 1
fire("ACTIVE_TALENT_GROUP_CHANGED")
assert(mod.display:IsShown() and mod.icons[1].groupName == group.name)
assert(test.groupCheck(2).conditions:GetChecked())
assert(mod:SaveGroup(2, group.name, "1459 21562", true))
assert(mod:GetGroups()[2] == group and group.conditions.expression == "ActiveSpec(1)",
    "Editing group members lost its conditions or target identity")

-- Corrupt/old invalid settings fail closed and expose a configuration error.
mod.db.buffConditions[21562] = Settings("os.execute('x')")
fire("PLAYER_ENTERING_WORLD")
local row = test.buffCheck(21562)
assert(row.conditionError and row.label.text:find("(condition error)", 1, true))
assert(mod.icons[1].groupName == group.name, "Invalid conditions did not suppress the buff reminder")
row.conditions:SetChecked(false)
row.conditions.scripts.OnClick(row.conditions)
assert(not mod:GetConditionSettings(21562).enabled)
assert(mod.icons[1].spellID == 21562, "Disabling invalid conditions did not restore the reminder")
assert(mod:SaveConditionSettings(21562, nil, Settings("KnowsTrackedSpell()")))

-- The editor tests drafts, inserts AND presets, rejects invalid saves, and persists valid edits.
row = test.buffCheck(21562)
row.configureConditions.scripts.OnClick()
assert(m_utilsBuffConditionEditor:IsVisible())
assert(m_utilsBuffConditionExpression:GetText() == "KnowsTrackedSpell()")
m_utilsBuffConditionExpression:SetText("ActiveSpec(2)")
m_utilsBuffConditionTest.scripts.OnClick()
assert(m_utilsBuffConditionEditor.status.text == "Does not match now.")
assert(mod:GetConditionSettings(21562).expression == "KnowsTrackedSpell()", "Testing saved a draft")
m_utilsBuffConditionExpression:SetText("while true do end")
m_utilsBuffConditionSave.scripts.OnClick()
assert(m_utilsBuffConditionEditor.status.text:find("Error:", 1, true))
assert(mod:GetConditionSettings(21562).expression == "KnowsTrackedSpell()")
m_utilsBuffConditionExpression:SetText("")
m_utilsBuffConditionKnown.scripts.OnClick()
m_utilsBuffConditionSpec1.scripts.OnClick()
assert(m_utilsBuffConditionExpression:GetText() == "(KnowsTrackedSpell())\nand ActiveSpec(1)")
m_utilsBuffConditionSave.scripts.OnClick()
assert(m_utilsBuffConditionEditor.status.text == "Conditions saved.")
assert(mod:GetConditionSettings(21562).expression:find("ActiveSpec(1)", 1, true))
m_utilsBuffConditionTest.scripts.OnClick()
assert(m_utilsBuffConditionEditor.status.text == "Matches now.")
m_utilsBuffConditionArgument:SetText("Quel'Serrar")
m_utilsBuffConditionWeapon.scripts.OnClick()
assert(addon.BuffConditions.Validate(m_utilsBuffConditionExpression:GetText()), "Preset did not quote a weapon name")
m_utilsBuffConditionArgument:SetText("1459")
m_utilsBuffConditionBuff.scripts.OnClick()
assert(m_utilsBuffConditionExpression:GetText():find("HasBuff(1459)", 1, true))
for _, preset in ipairs({
    { m_utilsBuffConditionPet, "IfPetActive()" },
    { m_utilsBuffConditionImp, "IfWarlockImpActive()" },
    { m_utilsBuffConditionVoidWalker, "IfWarlockVoidWalkerActive()" },
    { m_utilsBuffConditionSuccubus, "IfWarlockSuccubusActive()" },
    { m_utilsBuffConditionFelhunter, "IfWarlockFelhunterActive()" },
}) do
    m_utilsBuffConditionExpression:SetText("")
    preset[1].scripts.OnClick()
    assert(m_utilsBuffConditionExpression:GetText() == preset[2])
    assert(addon.BuffConditions.Validate(preset[2]))
end
m_utilsBuffConditionExpression:SetText("InCombat() or InParty()")
m_utilsBuffConditionSpec2.scripts.OnClick()
assert(m_utilsBuffConditionExpression:GetText() == "(InCombat() or InParty())\nand ActiveSpec(2)")
m_utilsBuffConditionClose.scripts.OnClick()
assert(not m_utilsBuffConditionEditor:IsShown())

local groupRow = test.groupCheck(2)
groupRow.configureConditions.scripts.OnClick()
assert(m_utilsBuffConditionEditor.targetGroup == group)
m_utilsBuffConditionClose.scripts.OnClick()
local temporary = assert(mod:SaveGroup(nil, "Temporary", "1459", false))
m_utilsBuffConditionEditor:Open(nil, mod:GetGroups()[temporary])
mod:DeleteGroup(temporary)
assert(not m_utilsBuffConditionEditor:IsShown(), "Deleting a group left its condition editor open")
assert(addon:DisableModule("m_buffs"))
UnitBuff = oldUnitBuff
fire("UNIT_AURA", "player")
assert(not mod.display:IsShown())
assert(mod:GetConditionSettings(21562).enabled and group.conditions.enabled)
