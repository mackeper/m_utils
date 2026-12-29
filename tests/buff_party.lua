local test = ...
local mod, addon, fire, buffCheck, partyAuras = test.mod, test.addon, test.fire, test.buffCheck, test.partyAuras

local oldUnitBuff = UnitBuff
local savedIconSize = mod.db.iconSize
local savedBuffs, savedGroups, savedConditions = mod.db.buffs, mod.db.groups, mod.db.buffConditions
local savedTracked = {}
for i, group in ipairs(mod:GetGroups()) do
    savedTracked[i] = group.tracked
    group.tracked = false
end
mod.db.buffs = {}

local function aura(id, name)
    return { name = name or ("Spell " .. id), icon = id, spellId = id }
end
partyAuras.party1 = { aura(19740, "Blessing of Might") }
partyAuras.party2 = { aura(1459, "Arcane Intellect") }
UnitBuff = function(unit, index)
    local list = unit == "player" and {} or partyAuras[unit]
    local entry = list and list[index]
    if entry then
        return entry.name, entry.icon, 0, nil, 1800, 1800, "player", false, false, entry.spellId
    end
end

assert(not mod.enabled and not (mod.db.party and #(mod.db.party.buffs or {}) > 0),
    "Party rules existed before configuration")
mod:SetBuffTracked(19740, true, true)
assert(mod.db.party.buffs[1] == 19740, "Party tracking was not stored separately")
assert(#mod.db.buffs == 0, "Party tracking changed self rules")
for _, group in ipairs(mod:GetGroups(true)) do
    assert(not group.tracked, "Legacy migration auto-tracked a party group")
end

assert(addon:EnableModule("m_buffs"))
assert(mod.partyDisplay:IsShown(), "Missing party buff reminders were not shown")
assert(not mod.display:IsShown(), "Self reminders changed")
assert(#mod.partyIcons == 1 and mod.partyIcons[1].spellID == 19740)
assert(mod.partyIcons[1].unit == "party2" and mod.partyIcons[1].member == "Party Two")
assert(mod.partyIcons[1].label.text == "Party Two" and mod.partyIcons[1].parent == mod.partyDisplay)
mod.partyIcons[1].scripts.OnEnter(mod.partyIcons[1])
mod.partyIcons[1].scripts.OnLeave()

addon:SelectConfigFeature("m_buffs")
m_utilsBuffScopeParty.scripts.OnClick()
local partyRow = assert(buffCheck(19740), "Party subtab did not list the tracked buff")
assert(partyRow.label.text == "Blessing of Might (missing on 1)" and partyRow:GetChecked())
m_utilsBuffScopeSelf.scripts.OnClick()
assert(not buffCheck(19740), "Party tracking leaked into the self subtab")
assert(m_utilsBuffScopeSelf.highlighted and not m_utilsBuffScopeParty.highlighted)
m_utilsBuffScopeParty.scripts.OnClick()
assert(not m_utilsBuffScopeSelf.highlighted and m_utilsBuffScopeParty.highlighted)
assert(buffCheck(19740).label.text == "Blessing of Might (missing on 1)")
assert(mod.partyDisplay:IsShown() and mod.partyIcons[1].unit == "party2", "Switching subtabs changed reminders")

partyRow = assert(buffCheck(19740))
partyRow:SetChecked(false)
partyRow.scripts.OnClick(partyRow)
assert(#mod.db.party.buffs == 0 and not mod.partyDisplay:IsShown())
mod:SetBuffTracked(19740, true, true)
assert(mod.partyDisplay:IsShown())

mod:SetBuffTracked(19740, false, true)
local partyGroup = assert(mod:SaveGroup(nil, "Party blessings", "19740", true, true))
assert(mod:GetGroups()[partyGroup] == nil, "Party group leaked into self groups")
assert(mod:GetGroups(true)[partyGroup].name == "Party blessings")
assert(mod.partyDisplay:IsShown() and mod.partyIcons[1].groupName == "Party blessings")
mod:SetGroupTracked(partyGroup, false, true)
mod:SetBuffTracked(19740, true, true)

-- HasBuff is evaluated against the party member whose buff is being checked.
assert(mod:SaveConditionSettings(19740, nil, { enabled = true, expression = "HasBuff(1459)" }, true))
assert(mod.partyDisplay:IsShown() and mod.partyIcons[1].member == "Party Two",
    "HasBuff did not use the party member's auras")
assert(mod:GetConditionSettings(19740).expression == "", "Party condition leaked into self rules")
assert(mod:SaveConditionSettings(19740, nil, { enabled = true, expression = "not HasBuff(1459)" }, true))
assert(not mod.partyDisplay:IsShown(), "The party member's buff did not satisfy Not HasBuff")
buffCheck(19740).configureConditions.scripts.OnClick()
m_utilsBuffConditionExpression:SetText("HasBuff(19740)")
m_utilsBuffConditionTest.scripts.OnClick()
assert(m_utilsBuffConditionEditor.status.text == "Matches on 1 of 2 party members.",
    m_utilsBuffConditionEditor.status.text)
m_utilsBuffConditionExpression:SetText("HasBuff(21562)")
m_utilsBuffConditionTest.scripts.OnClick()
assert(m_utilsBuffConditionEditor.status.text == "Does not match on any party member.",
    m_utilsBuffConditionEditor.status.text)
m_utilsBuffConditionClose.scripts.OnClick()
assert(mod:SaveConditionSettings(19740, nil, { enabled = false, expression = "" }, true))
assert(mod.partyDisplay:IsShown())

-- Action bar page conditions also refresh party reminders on page changes.
do
    local oldGetActionBarPage = GetActionBarPage
    local page = 1
    GetActionBarPage = function() return page end
    assert(mod:SaveConditionSettings(19740, nil,
        { enabled = true, expression = "ActionBarPage(2)" }, true))
    assert(not mod.partyDisplay:IsShown(), "Nonmatching action bar page showed a party reminder")
    page = 2
    fire("ACTIONBAR_PAGE_CHANGED")
    assert(mod.partyDisplay:IsShown(), "Action bar page change did not refresh party reminders")
    page = 1
    fire("ACTIONBAR_PAGE_CHANGED")
    assert(not mod.partyDisplay:IsShown(), "Nonmatching action bar page refreshed party reminders")
    assert(mod:SaveConditionSettings(19740, nil, { enabled = false, expression = "" }, true))
    GetActionBarPage = oldGetActionBarPage
end
assert(mod.partyDisplay:IsShown())

partyAuras.party2[2] = aura(19740, "Blessing of Might")
fire("UNIT_AURA", "party2")
assert(not mod.partyDisplay:IsShown(), "A party aura update was ignored")
fire("UNIT_AURA", "target")
assert(not mod.partyDisplay:IsShown(), "A non-party unit refreshed reminders")
partyAuras.party2 = { aura(1459, "Arcane Intellect") }
fire("UNIT_AURA", "party2")
assert(mod.partyDisplay:IsShown())

partyAuras.party3 = {}
fire("GROUP_ROSTER_UPDATE")
assert(mod.partyIcons[1].member == "Party Two" and mod.partyIcons[2].member == "Party Three",
    "Roster changes were not reflected in party reminders")
assert(mod:SearchSpells("blessing", true)[1].id == 19740, "Party search skipped party auras")

local selfLockedBefore = mod.db.positionLocked
m_utilsBuffLockButton.scripts.OnClick()
assert(mod.db.partyPositionLocked and mod.db.positionLocked == selfLockedBefore,
    "The subtab changed the self lock state")
assert(not mod.partyDisplay.movable)
mod.partyIcons[1].scripts.OnDragStart(mod.partyIcons[1])
assert(not mod.partyDragging, "Locked party reminders were draggable")
m_utilsBuffLockButton.scripts.OnClick()
assert(not mod.db.partyPositionLocked and mod.partyDisplay.movable)
mod.partyIcons[1].scripts.OnDragStart(mod.partyIcons[1])
assert(mod.partyDragging)
mod.partyDisplay.centerX, mod.partyDisplay.centerY = 1100, 700
mod.partyIcons[1].scripts.OnDragStop(mod.partyIcons[1])
assert(mod.db.partyPosition.x == 140 and mod.db.partyPosition.y == 160)

m_utilsBuffSizeSlider:SetValue(44)
assert(mod.partyIcons[1].width == 44, "Size slider did not resize party reminders")
m_utilsBuffSizeSlider:SetValue(36)

assert(addon:DisableModule("m_buffs"))
assert(not mod.partyDisplay:IsShown(), "Disabling the module left party reminders visible")

UnitBuff = oldUnitBuff
partyAuras.party1, partyAuras.party2, partyAuras.party3 = nil, nil, nil
mod.db.buffs = savedBuffs
mod.db.buffConditions = savedConditions
mod.db.iconSize = savedIconSize
for i, flag in ipairs(savedTracked) do mod.db.groups[i].tracked = flag end
m_utilsBuffScopeSelf.scripts.OnClick()
