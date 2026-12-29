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
    [19705] = "Well Fed", [19706] = "Well Fed", [25694] = "Well Fed",
}) do Spell(id, name) end

local function Named(entries, name)
    for _, entry in ipairs(entries) do
        if entry.name == name then return entry end
    end
    error("Entry missing: " .. name)
end
local presets = mod:GetGroupPresets()
assert(#presets == 13 and #catalog.GetPresets() == 10)
assert(#Named(presets, "Well Fed").ids == 1 and Named(presets, "Well Fed").ids[1] == 19705)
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

-- All curated presets are available in the sidebar without being saved rules.
-- Selecting a preset only changes the draft; saved/edited groups stay intact.
local existing = { name = "Keep me", ids = { 1459 }, tracked = true,
    conditions = { enabled = true, expression = "not InCombat()" } }
mod.db.groups = { existing }
addon:SelectConfigFeature("m_buffs")
m_utilsBuffScopeSelf.scripts.OnClick()
m_utilsBuffGroupsButton.scripts.OnClick()
local function Sidebar(name)
    for _, frame in ipairs(test.frames()) do
        if frame.parent == m_utilsBuffGroupTabs and frame.text == name and frame:IsShown() then return frame end
    end
    error("Sidebar group missing: " .. name)
end
local function Select(name)
    local tab = Sidebar(name)
    tab.scripts.OnClick(tab)
    assert(tab.highlighted and m_utilsBuffGroupName:GetText() == name)
end
local function Members()
    local icons = {}
    for _, frame in ipairs(test.frames()) do
        if frame.parent == m_utilsBuffGroupMembers and frame.memberIndex and frame:IsShown() then
            icons[frame.memberIndex] = frame
        end
    end
    return icons
end
local reset = m_utilsBuffGroupReset
assert(reset.point[2] > m_utilsBuffGroupDelete.point[2] + m_utilsBuffGroupDelete.width
    and reset.point[3] == m_utilsBuffGroupNew.point[3])
assert(reset.point[2] + reset.width < m_utilsBuffGroupBlizzard.point[2])
assert(not m_utilsBuffGroupPreset, "Redundant Add preset workflow is still present")
for _, preset in ipairs(mod:GetGroupPresets()) do
    assert(Sidebar(preset.name).preset and not Sidebar(preset.name).groupIndex)
    Select(preset.name)
    assert(not m_utilsBuffGroupTracked:GetChecked() and #mod.db.groups == 1,
        "Browsing presets saved or tracked one automatically")
end
assert(mod.db.groups[1] == existing and existing.name == "Keep me")
assert(existing.conditions.expression == "not InCombat()" and existing.tracked)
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
Select("Intellect")
assert(m_utilsBuffGroupName:GetText() == "Intellect" and not m_utilsBuffGroupTracked:GetChecked())
assert(#mod.db.groups == 1 and mod.db.groups[1] == existing and existing.name == "Keep me")
assert(existing.conditions.expression == "not InCombat()" and existing.tracked)
m_utilsBuffGroupSave.scripts.OnClick()
assert(#mod.db.groups == 2 and not mod.db.groups[2].tracked)
assert(mod.db.groups[2].ids[1] == 1459 and mod.db.groups[2].ids[2] == 23028)
assert(not mod.enabled, "Saving a preset enabled the reminder module")
assert(#mod:GetGroups(true) == 0, "Self preset leaked into party groups")
assert(Sidebar("Intellect").groupIndex == 2 and not Sidebar("Intellect").preset,
    "Saved preset did not replace its unsaved sidebar entry")
local intellectRows = 0
for _, frame in ipairs(test.frames()) do
    if frame.parent == m_utilsBuffGroupTabs and frame.text == "Intellect" and frame:IsShown() then
        intellectRows = intellectRows + 1
    end
end
assert(intellectRows == 1, "Saving duplicated the preset in the sidebar")
mod.db.groups[2].conditions = { enabled = false, expression = "not InCombat()" }
mod.db.groups[2].ids[3] = 19705
m_utilsBuffGroupClose.scripts.OnClick()
m_utilsBuffGroupsButton.scripts.OnClick()
Select("Intellect")
assert(mod.db.groups[2].conditions.expression == "not InCombat()" and not m_utilsBuffGroupTracked:GetChecked(),
    "Opening the editor reset a saved preset")
assert(mod.db.groups[2].ids[3] == 19705 and #Named(mod:GetGroupPresets(), "Intellect").ids == 2,
    "Saved member edits were reset or mutated the built-in preset")

-- Reset changes only the name/member draft, preserving tracking and conditions
-- until Save. Closing without saving retains the customized saved preset.
assert(reset:IsEnabled())
m_utilsBuffGroupName:SetText("Draft name")
m_utilsBuffGroupTracked:SetChecked(true)
Members()[1].scripts.OnClick(Members()[1])
reset.scripts.OnClick()
assert(m_utilsBuffGroupName:GetText() == "Intellect" and #Members() == 2)
assert(m_utilsBuffGroupTracked:GetChecked() and not mod.db.groups[2].tracked)
assert(#mod.db.groups[2].ids == 3 and mod.db.groups[2].conditions.expression == "not InCombat()")
m_utilsBuffGroupClose.scripts.OnClick()
m_utilsBuffGroupsButton.scripts.OnClick()
Select("Intellect")
assert(#Members() == 3, "Reset was saved without clicking Save")
reset.scripts.OnClick()
m_utilsBuffGroupSave.scripts.OnClick()
assert(#mod.db.groups[2].ids == 2 and mod.db.groups[2].preset == "Intellect")
assert(not mod.db.groups[2].tracked and mod.db.groups[2].conditions.expression == "not InCombat()")

-- Preset identity survives renaming/reopening, without duplicating its stock
-- sidebar entry. Reset can then restore the original name as well.
m_utilsBuffGroupName:SetText("My intellect")
m_utilsBuffGroupSave.scripts.OnClick()
m_utilsBuffGroupClose.scripts.OnClick()
m_utilsBuffGroupsButton.scripts.OnClick()
Select("My intellect")
assert(reset:IsEnabled() and mod.db.groups[2].preset == "Intellect")
for _, frame in ipairs(test.frames()) do
    assert(not (frame.parent == m_utilsBuffGroupTabs and frame.text == "Intellect" and frame:IsShown()),
        "Renaming a preset duplicated its stock entry")
end
reset.scripts.OnClick()
assert(m_utilsBuffGroupName:GetText() == "Intellect" and mod.db.groups[2].name == "My intellect")
m_utilsBuffGroupSave.scripts.OnClick()
assert(mod.db.groups[2].name == "Intellect")
Select("Keep me")
assert(not reset:IsEnabled(), "Reset was enabled for a custom group")
reset.scripts.OnClick()
assert(m_utilsBuffGroupName:GetText() == "Keep me" and mod.db.groups[1] == existing)
Select("Intellect")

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

-- Canceling Blizzard discovery or discarding a sidebar preset adds no group.
m_utilsBuffGroupBlizzard.scripts.OnClick()
Query("no such preset")
assert(m_utilsBuffGroupPicker.status.text == "No matching entries.")
m_utilsBuffGroupPickerClose.scripts.OnClick()
assert(#mod.db.groups == 2)
Select("Shaman elemental shield")
assert(m_utilsBuffGroupName:GetText() == "Shaman elemental shield")
assert(reset:IsEnabled())
m_utilsBuffGroupName:SetText("Draft shield")
Members()[1].scripts.OnClick(Members()[1])
reset.scripts.OnClick()
assert(m_utilsBuffGroupName:GetText() == "Shaman elemental shield" and #Members() == 2)
assert(#mod.db.groups == 2 and not m_utilsBuffGroupTracked:GetChecked(), "Reset saved an unsaved preset")
m_utilsBuffGroupNew.scripts.OnClick()
assert(#mod.db.groups == 2, "Discarding a preset draft saved it")
assert(not reset:IsEnabled(), "Reset was enabled for a new custom draft")

m_utilsBuffGroupBlizzard.scripts.OnClick()
Query("27681")
Pick("Prayer of Spirit")
assert(not m_utilsBuffGroupTracked:GetChecked() and #mod.db.groups == 2)
assert(not reset:IsEnabled(), "Reset was enabled for a Blizzard discovery draft")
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

-- Changing scope closes the picker; sidebar preset drafts belong only to that scope.
m_utilsBuffScopeParty.scripts.OnClick()
assert(not m_utilsBuffGroupEditor:IsShown() and not m_utilsBuffGroupPicker:IsShown())
m_utilsBuffGroupsButton.scripts.OnClick()
Select("Fortitude")
m_utilsBuffGroupSave.scripts.OnClick()
assert(#mod:GetGroups(true) == 1 and not mod:GetGroups(true)[1].tracked)
assert(#mod:GetGroups() == 3)
mod:GetGroups(true)[1].ids = { 1459 }
m_utilsBuffGroupClose.scripts.OnClick()
m_utilsBuffGroupsButton.scripts.OnClick()
Select("Fortitude")
assert(reset:IsEnabled())
reset.scripts.OnClick()
m_utilsBuffGroupSave.scripts.OnClick()
assert(mod:GetGroups(true)[1].ids[1] == 1243 and #mod:GetGroups() == 3,
    "Reset modified the wrong scope")
m_utilsBuffGroupDelete.scripts.OnClick()
assert(#mod:GetGroups(true) == 0, "Deleting an imported preset reseeded defaults")
Select("Fortitude")
assert(not m_utilsBuffGroupTracked:GetChecked() and #mod:GetGroups(true) == 0,
    "Deleted preset was restored as a saved/tracked rule")
m_utilsBuffGroupClose.scripts.OnClick()

-- Well Fed is selectable directly in the sidebar and uses one representative ID.
-- Different ranks and a different stat bonus satisfy it by localized aura name.
m_utilsBuffScopeSelf.scripts.OnClick()
m_utilsBuffGroupsButton.scripts.OnClick()
Select("Well Fed")
assert(m_utilsBuffGroupName:GetText() == "Well Fed" and not m_utilsBuffGroupTracked:GetChecked())
assert(#mod:GetGroups() == 3, "Selecting Well Fed saved or tracked it automatically")
m_utilsBuffGroupTracked:SetChecked(true)
m_utilsBuffGroupSave.scripts.OnClick()
assert(#mod:GetGroups() == 4 and mod:GetGroups()[4].tracked and mod:GetGroups()[4].ids[1] == 19705)
mod.db.buffs, activeID = {}, nil
assert(addon:EnableModule(mod))
assert(mod.display:IsShown() and mod.icons[1].groupName == "Well Fed", "Missing Well Fed did not show a reminder")
for _, id in ipairs({ 19705, 19706, 25694 }) do
    activeID = id
    test.fire("UNIT_AURA", "player")
    assert(not mod.display:IsShown(), "Well Fed variant did not satisfy the group: " .. id)
end
activeID = 1459
test.fire("UNIT_AURA", "player")
assert(mod.display:IsShown() and mod.icons[1].groupName == "Well Fed", "An unrelated buff satisfied Well Fed")
activeID = nil
test.fire("UNIT_AURA", "player")
assert(mod.display:IsShown(), "Well Fed expiration did not restore the reminder")
assert(addon:DisableModule(mod))
mod.db.buffs = savedBuffs
mod:DeleteGroup(4)
m_utilsBuffGroupClose.scripts.OnClick()

mod.db.groups, mod.db.party = savedGroups, savedParty
C_CooldownViewer, Enum, InCombatLockdown, issecretvalue = oldViewer, oldEnum, oldCombat, oldSecret
C_UnitAuras, UnitBuff = oldAuras, oldUnitBuff
for id, spell in pairs(originalSpells) do spells[id] = spell or nil end
m_utilsBuffScopeSelf.scripts.OnClick()

-- Leave one explicit, untracked import in the real party DB for the reload check.
m_utilsBuffScopeParty.scripts.OnClick()
m_utilsBuffGroupsButton.scripts.OnClick()
Select("Intellect")
m_utilsBuffGroupName:SetText("Imported intellect")
m_utilsBuffGroupSave.scripts.OnClick()
m_utilsBuffGroupClose.scripts.OnClick()
m_utilsBuffScopeSelf.scripts.OnClick()
