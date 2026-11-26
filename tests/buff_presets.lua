local test = ...
local mod, addon, spells = test.mod, test.addon, test.spells
local catalog = addon.BuffPresets
local savedGroups, savedParty = mod.db.groups, mod.db.party
local savedBuffs = mod.db.buffs
local oldViewer, oldEnum, oldCombat, oldSecret = C_CooldownViewer, Enum, InCombatLockdown, issecretvalue
local oldAuras, oldUnitBuff = C_UnitAuras, UnitBuff
local originalSpells = {}
local function Spell(id, name)
    originalSpells[id] = spells[id] or false
    spells[id] = { name = name, iconID = id }
end
for id, name in pairs({
    [168] = "Frost Armor", [7302] = "Ice Armor", [6117] = "Mage Armor",
    [324] = "Lightning Shield", [408510] = "Water Shield",
    [1459] = "Arcane Intellect", [23028] = "Arcane Brilliance",
    [1243] = "Power Word: Fortitude", [10938] = "Power Word: Fortitude",
    [14752] = "Divine Spirit", [27681] = "Prayer of Spirit",
    [976] = "Shadow Protection", [27683] = "Prayer of Shadow Protection",
    [1126] = "Mark of the Wild", [21849] = "Gift of the Wild",
    [20163] = "Seal of Fury",
}) do Spell(id, name) end

local function Named(entries, name)
    for _, entry in ipairs(entries) do
        if entry.name == name then return entry end
    end
    error("Entry missing: " .. name)
end
local presets = mod:GetGroupPresets()
assert(#presets == 12 and #catalog.GetPresets() == 9)
assert(#Named(presets, "Mage armor").ids == 3)
assert(Named(presets, "Shaman elemental shield").ids[2] == 408510, "Used a non-Forever Water Shield")
local hasFury = false
for _, id in ipairs(Named(presets, "Paladin seals").ids) do if id == 20163 then hasFury = true end end
assert(hasFury, "Forever's Seal of Fury was omitted")
Named(presets, "Intellect").ids[1] = 999999
assert(Named(mod:GetGroupPresets(), "Intellect").ids[1] == 1459, "Preset members were shared mutable data")
Named(presets, "Paladin blessings").ids[1] = 999999
assert(Named(mod:GetGroupPresets(), "Paladin blessings").ids[1] == 19740)
mod.db.groups, mod.db.party = {}, { groups = {} }
assert(#mod:GetGroups() == 0 and #mod:GetGroups(true) == 0, "New presets restored deleted defaults")

-- Group discovery also works without the category API or modern spell lookup.
local modernSpells, legacySpellInfo = C_Spell, GetSpellInfo
C_Spell, Enum = nil, nil
GetSpellInfo = function(id) return spells[id] and spells[id].name end
C_CooldownViewer = { GetGroupBuffItems = function() return { { spellID = 1243 } } end }
assert(Named(catalog.GetBlizzardBuffs(), "Power Word: Fortitude").ids[1] == 1243)
C_Spell, GetSpellInfo = modernSpells, legacySpellInfo

-- Native discovery is optional, read-only, rank-deduplicated, and not an OR import.
C_CooldownViewer = nil
local entries, message = catalog.GetBlizzardBuffs()
assert(#entries == 0 and message:find("unavailable", 1, true))
local secretID, calls = {}, 0
issecretvalue = function(value) return value == secretID end
Enum = { CooldownViewerCategory = { TrackedBuff = 2, TrackedBar = 3, SpecAgnosticTracked = 6 } }
C_CooldownViewer = {
    GetGroupBuffItems = function()
        calls = calls + 1
        return {
            { spellID = 1243 }, { spellID = 10938 }, { spellID = secretID },
            { spellID = -1 }, { spellID = 900001, name = "Uncached buff" },
            false,
        }
    end,
    GetCooldownViewerCategorySet = function(category, unlearned)
        calls = calls + 1
        assert(unlearned == true)
        if category == 2 then return { 11, 12, 13, 14, 15, secretID } end
        if category == 3 then return { 11, 16 } end
        error("Expected unavailable category")
    end,
    GetCooldownViewerCooldownInfo = function(id)
        if id == 11 then
            return { spellID = 1459, overrideSpellID = 23028, linkedSpellIDs = { 27681, 1459, secretID },
                hasAura = true, selfAura = true }
        elseif id == 12 then
            return { spellID = 976, hasAura = true, selfAura = false }
        elseif id == 13 then
            error("Expected unreadable entry")
        elseif id == 14 then
            return { spellID = 324, hasAura = false, selfAura = true }
        elseif id == 16 then
            return { overrideSpellID = 6117, hasAura = true, selfAura = true }
        end
        return false
    end,
    SetLayoutData = function() error("Discovery modified Blizzard's layout") end,
}
entries = catalog.GetBlizzardBuffs()
assert(#entries == 6, "Unexpected native entries: " .. #entries)
assert(Named(entries, "Power Word: Fortitude").ids[1] == 1243)
assert(Named(entries, "Uncached buff").ids[1] == 900001)
assert(Named(entries, "Arcane Brilliance").ids[1] == 23028)
assert(Named(entries, "Prayer of Spirit").ids[1] == 27681)
for i, entry in ipairs(entries) do
    assert(#entry.ids == 1, "Linked spells or display categories became an equivalence group")
    if i > 1 then assert(entries[i - 1].name < entry.name, "Native list was not sorted") end
end
local beforeCombat = calls
InCombatLockdown = function() return true end
entries, message = catalog.GetBlizzardBuffs()
assert(#entries == 0 and calls == beforeCombat and message:find("out of combat", 1, true))
InCombatLockdown = function() return false end

-- Picker actions only change the draft. Saved/edited groups are never replaced.
local existing = { name = "Keep me", ids = { 1459 }, tracked = true,
    conditions = { enabled = true, expression = "not InCombat()" } }
mod.db.groups = { existing }
m_utilsConfigTab2.scripts.OnClick()
m_utilsBuffScopeSelf.scripts.OnClick()
m_utilsBuffGroupsButton.scripts.OnClick()
local function Pick(name)
    for _, frame in ipairs(test.frames()) do
        if frame.entry and frame.entry.name == name and frame:IsVisible()
            and frame.parent.parent.parent == m_utilsBuffGroupPicker then
            frame.scripts.OnEnter(frame)
            frame.scripts.OnLeave(frame)
            frame.scripts.OnClick(frame)
            return
        end
    end
    error("Picker row missing: " .. name)
end
local function Query(text)
    m_utilsBuffGroupPickerQuery:SetText(text)
    m_utilsBuffGroupPickerQuery.scripts.OnTextChanged()
end
m_utilsBuffGroupPreset.scripts.OnClick()
assert(m_utilsBuffGroupPicker:IsVisible())
Query("InTeLlEcT")
Pick("Intellect")
assert(not m_utilsBuffGroupPicker:IsShown())
assert(m_utilsBuffGroupName:GetText() == "Intellect" and not m_utilsBuffGroupTracked:GetChecked())
assert(#mod.db.groups == 1 and mod.db.groups[1] == existing and existing.name == "Keep me")
assert(existing.conditions.expression == "not InCombat()" and existing.tracked)
m_utilsBuffGroupSave.scripts.OnClick()
assert(#mod.db.groups == 2 and not mod.db.groups[2].tracked)
assert(mod.db.groups[2].ids[1] == 1459 and mod.db.groups[2].ids[2] == 23028)
assert(not mod.enabled, "Saving a preset enabled the reminder module")
assert(#mod:GetGroups(true) == 0, "Self preset leaked into party groups")

-- Both variants satisfy the preset; unrelated buff families remain independent.
local activeID = 23028
C_UnitAuras = nil
UnitBuff = function(unit, index)
    if unit == "player" and index == 1 and activeID then
        return spells[activeID].name, activeID, 0, nil, 1800, 1800, "player", false, false, activeID
    end
end
mod.db.groups[1].tracked = false
mod.db.buffs = {}
mod:SetGroupTracked(2, true)
assert(addon:EnableModule(mod))
assert(not mod.display:IsShown(), "The group-wide variant did not satisfy Intellect")
activeID = 1459
test.fire("UNIT_AURA", "player")
assert(not mod.display:IsShown(), "The single-target variant did not satisfy Intellect")
activeID = 1243
test.fire("UNIT_AURA", "player")
assert(mod.display:IsShown() and mod.icons[1].groupName == "Intellect",
    "An unrelated buff satisfied Intellect")
assert(addon:DisableModule(mod))
mod:SetGroupTracked(2, false)
mod.db.buffs = savedBuffs

-- Cancelling and reopening a picker never adds a group.
m_utilsBuffGroupPreset.scripts.OnClick()
Query("no such preset")
assert(m_utilsBuffGroupPicker.status.text == "No matching entries.")
m_utilsBuffGroupPickerClose.scripts.OnClick()
assert(#mod.db.groups == 2)
m_utilsBuffGroupPreset.scripts.OnClick()
Query("408510")
Pick("Shaman elemental shield")
assert(m_utilsBuffGroupName:GetText() == "Shaman elemental shield")
m_utilsBuffGroupNew.scripts.OnClick()
assert(#mod.db.groups == 2, "Discarding a preset draft saved it")

m_utilsBuffGroupBlizzard.scripts.OnClick()
Query("27681")
Pick("Prayer of Spirit")
assert(not m_utilsBuffGroupTracked:GetChecked() and #mod.db.groups == 2)
m_utilsBuffGroupSave.scripts.OnClick()
assert(#mod.db.groups == 3 and #mod.db.groups[3].ids == 1 and mod.db.groups[3].ids[1] == 27681)

InCombatLockdown = function() return true end
m_utilsBuffGroupBlizzard.scripts.OnClick()
assert(m_utilsBuffGroupPicker.status.text:find("out of combat", 1, true))
m_utilsBuffGroupPickerClose.scripts.OnClick()
InCombatLockdown = function() return false end
C_CooldownViewer.GetGroupBuffItems = function() error("Expected unavailable API") end
C_CooldownViewer.GetCooldownViewerCategorySet = function() return {} end
entries, message = catalog.GetBlizzardBuffs()
assert(#entries == 0 and message:find("no buff entries", 1, true))
C_CooldownViewer = {}
m_utilsBuffGroupBlizzard.scripts.OnClick()
assert(m_utilsBuffGroupPicker.status.text:find("unavailable", 1, true))

-- Changing scope closes the picker; its new drafts belong only to that scope.
m_utilsBuffScopeParty.scripts.OnClick()
assert(not m_utilsBuffGroupEditor:IsShown() and not m_utilsBuffGroupPicker:IsShown())
m_utilsBuffGroupsButton.scripts.OnClick()
m_utilsBuffGroupPreset.scripts.OnClick()
Pick("Fortitude")
m_utilsBuffGroupSave.scripts.OnClick()
assert(#mod:GetGroups(true) == 1 and not mod:GetGroups(true)[1].tracked)
assert(#mod:GetGroups() == 3)
mod:DeleteGroup(1, true)
assert(#mod:GetGroups(true) == 0, "Deleting an imported preset reseeded defaults")
m_utilsBuffGroupClose.scripts.OnClick()

mod.db.groups, mod.db.party = savedGroups, savedParty
C_CooldownViewer, Enum, InCombatLockdown, issecretvalue = oldViewer, oldEnum, oldCombat, oldSecret
C_UnitAuras, UnitBuff = oldAuras, oldUnitBuff
for id, spell in pairs(originalSpells) do spells[id] = spell or nil end
m_utilsBuffScopeSelf.scripts.OnClick()

-- Leave one explicit, untracked import in the real party DB for the reload check.
m_utilsBuffScopeParty.scripts.OnClick()
m_utilsBuffGroupsButton.scripts.OnClick()
m_utilsBuffGroupPreset.scripts.OnClick()
Pick("Intellect")
m_utilsBuffGroupName:SetText("Imported intellect")
m_utilsBuffGroupSave.scripts.OnClick()
m_utilsBuffGroupClose.scripts.OnClick()
m_utilsBuffScopeSelf.scripts.OnClick()
