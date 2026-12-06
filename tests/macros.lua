local test = ...
local mod, addon = test.mod, test.addon
local SelectPreset = test.selectPreset
local spellPresetNames = { "Spell", "Mouseover (friendly)", "Interrupt spell", "Cancel aura",
    "Use item", "Pet attack spell", "Cursor spell", "Mouseover (hostile)", "Mouseover (any)" }
local account = { { name = "Existing", body = "/sit" } }
local character = {}
local combat, failure, writes = false, nil, 0
local oldCombat = InCombatLockdown
local oldPickup = PickupMacro
local oldFileID, oldEdit = GetFileIDFromPath, EditMacro
local icons = {
    ["Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"] = 100002,
    ["Interface\\Minimap\\UI-Minimap-Ping-Center"] = 100003,
    ["Interface\\Icons\\Spell_Nature_Sleep"] = 100004,
    ["Interface\\Icons\\Ability_GhoulFrenzy"] = 100005,
    ["Interface\\Icons\\Ability_Hunter_Pet_Assist"] = 100006,
    ["Interface\\Icons\\Ability_Seal"] = 100007,
    ["Interface\\Icons\\Ability_Hunter_Pet_Goto"] = 100008,
    ["Interface\\Icons\\Ability_Hunter_Pet_Follow"] = 100009,
    ["Interface\\Icons\\Spell_Nature_TimeStop"] = 100010,
    ["Interface\\Icons\\Ability_Defend"] = 100011,
    ["Interface\\Icons\\INV_Misc_Spyglass_01"] = 100012,
    ["Interface\\Buttons\\UI-PlusButton-Up"] = 100013,
    ["Interface\\Buttons\\UI-MinusButton-Up"] = 100014,
}
GetFileIDFromPath = function(path) return assert(icons[path], "Unexpected icon path: " .. path) end
EditMacro = function(index, name, icon, body)
    assert(not combat and name == nil and body == nil, "Icon upgrade changed macro content")
    local macro = index <= MAX_ACCOUNT_MACROS and account[index] or character[index - MAX_ACCOUNT_MACROS]
    macro.icon = icon
end
local picked, pickups = nil, 0
PickupMacro = function(index)
    assert(not combat, "Picked up a macro during combat")
    assert(GetMacroInfo(index), "Picked up a nonexistent macro")
    picked, pickups = index, pickups + 1
end
local oldAccountLimit, oldCharacterLimit = MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS
MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS = 4, 2
InCombatLockdown = function() return combat end
GetNumMacros = function() return #account, #character end
GetMacroInfo = function(index)
    local macro = index <= MAX_ACCOUNT_MACROS and account[index]
        or character[index - MAX_ACCOUNT_MACROS]
    if macro then return macro.name, macro.icon or 134400, macro.body end
end
CreateMacro = function(name, icon, body, perCharacter)
    assert(not combat, "Attempted macro creation in combat")
    assert(perCharacter == nil or perCharacter == true, "Account scope must pass nil, not false")
    if failure == "error" then error("Client refused macro creation") end
    if failure == "nil" then return nil end
    if failure == "zero" then return 0 end
    local list = perCharacter and character or account
    assert(#list < (perCharacter and MAX_CHARACTER_MACROS or MAX_ACCOUNT_MACROS))
    list[#list + 1] = { name = name, icon = icon, body = body }
    writes = writes + 1
    return #list + (perCharacter and MAX_ACCOUNT_MACROS or 0)
end

assert(mod.enabled and writes == 0, "Enabling created macros automatically")
assert(next(mod._slashKeys) == nil, "Macro module registered a slash command")
local existing = account[1]
assert(m_utilsMacroName:GetText() == "" and m_utilsMacroBody:GetText() == "")
assert(m_utilsMacroBody.parent.child == m_utilsMacroBody)
local oldShowMacroFrame, opened = ShowMacroFrame, 0
ShowMacroFrame = function() opened = opened + 1 end
assert(m_utilsMacroOpenWoW.parent == m_utilsMacroSettingsScroll.parent)
assert(m_utilsMacroOpenWoW.point[1] == "TOPRIGHT"
    and m_utilsMacroOpenWoW.point[3] == "TOPRIGHT"
    and m_utilsMacroOpenWoW.point[4] == -16 and m_utilsMacroOpenWoW.point[5] == 0,
    "WoW macro button is not right-aligned with the module heading")
m_utilsMacroOpenWoW.scripts.OnClick()
assert(opened == 1 and writes == 0 and pickups == 0, "Opening WoW macros changed addon macros")
ShowMacroFrame = oldShowMacroFrame
SelectPreset("Sit")
assert(m_utilsMacroName:GetText() == "Sit")
assert(m_utilsMacroBody:GetText() == "/sit")
assert(writes == 0, "Preview created a macro")
assert(pickups == 0, "Preview put a macro on the cursor")
m_utilsMacroAddAccount.scripts.OnClick()
assert(account[2].name == "Sit" and account[2].body == "/sit")
assert(account[2].icon == 100004, "Sit did not receive its resting icon")
assert(#character == 0 and writes == 1)
assert(picked == 2 and pickups == 1, "Account macro was not put on the cursor")
account[2].icon = 134400 -- upgrade existing macros that still have the default icon
m_utilsMacroAddAccount.scripts.OnClick()
assert(writes == 1, "Repeated addition consumed a slot")
assert(picked == 2 and pickups == 2, "Existing identical macro was not put on the cursor")
assert(account[2].icon == 100004 and account[2].body == "/sit")
test.lastMessageContains("already exists")
account[2].icon = 135432
m_utilsMacroAddAccount.scripts.OnClick()
assert(account[2].icon == 135432, "Re-adding a macro overwrote its custom icon")

SelectPreset("Skull")
assert(m_utilsMacroBody:GetText() == "/tm [@mouseover,exists][@target,exists] 8",
    "Skull must use secure marking instead of calling SetRaidTarget through /run")
m_utilsMacroAddCharacter.scripts.OnClick()
assert(character[1].name == "Skull" and #account == 2)
assert(character[1].icon == 100002, "Skull did not receive the raid marker icon")
assert(picked == MAX_ACCOUNT_MACROS + 1, "Character macro used the wrong pickup index")
assert(mod:AddMacro("account", "Skull", character[1].body) == 3, "Same name in another scope was rejected")
assert(mod:AddMacro("character", "Skull", character[1].body) == MAX_ACCOUNT_MACROS + 1)
local _, conflict = mod:AddMacro("character", "Skull", "/sit")
assert(conflict:find("nothing was overwritten", 1, true))
assert(character[1].body ~= "/sit")

-- Custom text is copied verbatim, never evaluated.
m_utilsMacroName:SetText(" Custom ")
m_utilsMacroBody:SetText("/say first\n/say second")
m_utilsMacroAddCharacter.scripts.OnClick()
assert(character[2].name == "Custom" and character[2].body == "/say first\n/say second")
assert(character[2].icon == 134400, "Custom text inherited the selected utility preset's icon")
local before = writes
local function Reject(scope, name, body, expected)
    local index, message = mod:AddMacro(scope, name, body)
    assert(not index and message:find(expected, 1, true), tostring(message))
    assert(writes == before, "Rejected request changed macros")
end
Reject("character", "Extra", "/sit", "No free character")
Reject("other", "Macro", "/sit", "Choose account or character")
Reject("account", "", "/sit", "1-16")
Reject("account", " \t ", "/sit", "1-16")
Reject("account", string.rep("n", 17), "/sit", "1-16")
Reject("account", "Line\nBreak", "/sit", "1-16")
Reject("account", "Macro", "", "Enter a macro body")
Reject("account", "Macro", " \n ", "Enter a macro body")
Reject("account", "Macro", nil, "Enter a macro body")
Reject("account", "Macro", string.rep("x", 256), "255 bytes")
combat = true
Reject("account", "Macro", "/sit", "in combat")
combat = false
for _, mode in ipairs({ "error", "nil", "zero" }) do
    failure = mode
    Reject("account", "Macro", "/sit", "Unable to create")
end
failure = nil

SelectPreset("Ping")
local pingBody = m_utilsMacroBody:GetText()
assert(pingBody == "/ping [@mouseover,exists][@target,exists] Ping\n/stopmacro [@mouseover,exists][@target,exists]\n/ping")
assert(writes == before)
m_utilsMacroAddAccount.scripts.OnClick()
assert(account[4].name == "Ping" and account[4].body == pingBody)
assert(account[4].icon == 100003, "Ping did not receive the ping marker icon")
before = writes
Reject("account", "Extra", "/sit", "No free account")
assert(account[1] == existing and existing.body == "/sit", "Existing macro changed")

assert(addon:DisableModule(mod))
local priorPickups = pickups
Reject("account", "Macro", "/sit", "Enable m_macro")
m_utilsMacroAddAccount.scripts.OnClick()
test.lastMessageContains("Enable m_macro")
assert(writes == before and #account == 4 and #character == 2)
assert(pickups == priorPickups, "Failed addition changed the cursor")
assert(addon:EnableModule(mod))
assert(next(mod._slashKeys) == nil, "Re-enable registered a slash command")
assert(writes == before)

-- The client owns persistence: reloads do not recreate/edit/delete macros.
local firstDB, firstCharacter = m_utilsDB, character
mod, addon = test.reload(firstDB)
assert(mod.enabled and writes == before and #character == 2)
assert(mod:AddMacro("account", "Sit", account[2].body) == 2 and writes == before)
character = {}
mod, addon = test.reload(nil)
assert(mod.enabled and #account == 4 and #character == 0 and writes == before)
assert(mod:AddMacro("account", "Ping", pingBody) == 4 and writes == before)
assert(mod:AddMacro("character", "Skull", firstCharacter[1].body) == MAX_ACCOUNT_MACROS + 1)
assert(#firstCharacter == 2 and #character == 1, "Character macros leaked between characters")

-- The maximum accepted lengths reach the client unchanged.
account = {}
local body = string.rep("x", 255)
assert(mod:AddMacro("account", string.rep("n", 16), body) == 1)
assert(account[1].body == body)

-- Spell presets take plain text and only update the editable preview.
account, character = {}, {}
local spellWrites = writes
local function SetArgument(text)
    m_utilsMacroSpell:SetText(text)
    -- The client fires this event from SetText; the frame mock does not.
    m_utilsMacroSpell.scripts.OnTextChanged()
end
local placeholderBodies = {
    [4] = "#showtooltip\n/cast SPELL_NAME",
    [5] = "#showtooltip SPELL_NAME\n/cast [@mouseover,help,nodead][@target,help,nodead][@player] SPELL_NAME",
    [6] = "#showtooltip\n/stopcasting\n/cast [@mouseover,harm,nodead][@focus,harm,nodead][] SPELL_NAME",
    [7] = "#showtooltip\n/cancelaura SPELL_NAME",
    [8] = "#showtooltip\n/use ITEM_NAME",
    [9] = "#showtooltip\n/petattack\n/cast SPELL_NAME",
    [10] = "#showtooltip\n/cast [@cursor] SPELL_NAME",
    [11] = "#showtooltip SPELL_NAME\n/cast [@mouseover,harm,nodead][@target,harm,nodead] SPELL_NAME",
    [12] = "#showtooltip SPELL_NAME\n/cast [@mouseover,exists,nodead][] SPELL_NAME",
}
for _, value in ipairs({ "", "   " }) do
    SetArgument(value)
    for i = 4, 12 do
        m_utilsMacroSpell:ClearFocus()
        SelectPreset(spellPresetNames[i - 3])
        assert(m_utilsMacroBody:GetText() == placeholderBodies[i], "Empty input did not preview a placeholder")
        assert(m_utilsMacroName:GetText() == (i == 8 and "ITEM_NAME" or "SPELL_NAME"))
        assert(not m_utilsMacroSpell.focused, "Placeholder preview treated empty input as an error")
        assert(writes == spellWrites, "Placeholder preview created a macro before Add")
    end
end
local previewName, previewBody = m_utilsMacroName:GetText(), m_utilsMacroBody:GetText()
SetArgument("Holy Light\n/sit")
for i = 4, 12 do
    m_utilsMacroSpell:ClearFocus()
    SelectPreset(spellPresetNames[i - 3])
    test.lastMessageContains("Enter a spell or item name on a single line")
    assert(m_utilsMacroSpell.focused, "Invalid argument did not focus the input field")
    assert(m_utilsMacroName:GetText() == previewName and m_utilsMacroBody:GetText() == previewBody,
        "Invalid spell name replaced the current draft")
end
local newPresets = {
    { index = 7, argument = "Divine Shield", name = "Divine Shield",
        body = "#showtooltip\n/cancelaura Divine Shield" },
    { index = 8, argument = "Heavy Runecloth Bandage", name = "Heavy Runecloth ",
        body = "#showtooltip\n/use Heavy Runecloth Bandage" },
    { index = 9, argument = "Hunter's Mark", name = "Hunter's Mark",
        body = "#showtooltip\n/petattack\n/cast Hunter's Mark" },
    { index = 10, argument = "Blizzard", name = "Blizzard",
        body = "#showtooltip\n/cast [@cursor] Blizzard" },
    { index = 11, argument = "Frostbolt", name = "Frostbolt",
        body = "#showtooltip Frostbolt\n/cast [@mouseover,harm,nodead][@target,harm,nodead] Frostbolt" },
    { index = 12, argument = "Dispel Magic", name = "Dispel Magic",
        body = "#showtooltip Dispel Magic\n/cast [@mouseover,exists,nodead][] Dispel Magic" },
}
for _, case in ipairs(newPresets) do
    SetArgument("  " .. case.argument .. "  ")
    SelectPreset(spellPresetNames[case.index - 3])
    assert(m_utilsMacroName:GetText() == case.name)
    assert(m_utilsMacroBody:GetText() == case.body)
    assert(writes == spellWrites, "New preset created a macro before Add")
    SetArgument("Updated Name")
    assert(m_utilsMacroName:GetText() == "Updated Name", "Typing did not update the default name")
    local updatedBody = case.body:sub(1, #case.body - #case.argument) .. "Updated Name"
    if case.index == 11 or case.index == 12 then
        updatedBody = updatedBody:gsub("^#showtooltip [^\n]+", "#showtooltip Updated Name")
    end
    assert(m_utilsMacroBody:GetText() == updatedBody,
        "Typing did not update the selected preset")
    SetArgument("")
    assert(m_utilsMacroBody:GetText() == placeholderBodies[case.index],
        "Clearing the input did not restore the selected preset's placeholder")
    assert(writes == spellWrites, "Live preview created a macro")
end
SelectPreset("Sit")
SetArgument("Unrelated name")
assert(m_utilsMacroName:GetText() == "Sit" and m_utilsMacroBody:GetText() == "/sit",
    "Argument edits changed a preset without an argument")
assert(m_utilsMacroSettingsScroll.child == m_utilsMacroSettings)
assert(m_utilsMacroSettingsScroll.height == m_utilsMacroSettingsScroll.parent.height - 154,
    "Macro settings did not use the enlarged page height")
assert(m_utilsMacroSettingsScroll.width == m_utilsMacroSettingsScroll.parent.width - 30)
local settingsWidth = m_utilsMacroSettingsScroll.width
assert(m_utilsMacroName.width == settingsWidth - 52, "Macro name field retained its old fixed width")
assert(m_utilsMacroBody.width == settingsWidth - 72 and m_utilsMacroBody.height > 60,
    "Macro body editor did not expand")
assert(m_utilsMacroSpell.width + 140 == m_utilsMacroName.width)
assert(m_utilsMacroFindSpells.point[2] + m_utilsMacroFindSpells.width == settingsWidth - 24)
assert(m_utilsMacroAddCharacter.point[2] + m_utilsMacroAddCharacter.width == settingsWidth - 24)
assert(m_utilsMacroAddAccount.point[3] <= m_utilsMacroBody.parent.point[3] - m_utilsMacroBody.height - 8,
    "Macro add buttons overlap the editor")
local expectedGroups = {
    { "Util", { "Sit", "Skull", "Ping" } },
    { "Spell", { "Spell", "Mouseover (friendly)", "Mouseover (hostile)", "Mouseover (any)",
        "Interrupt spell", "Cancel aura", "Pet attack spell", "Cursor spell" } },
    { "Consumables", { "Use item", "BestFood", "BestDrink", "BestHpPotion", "BestManaPotion", "BestHealthstone" } },
    { "Equipment", { "Best1HandShield", "Best2Hand", "Best1HandOffhand", "BestStaff" } },
    { "Pet", { "petattack", "petassist", "petpassive", "petmoveto",
        "petfollow", "petstay", "petdefensive", "petmouseover" } },
    { "Camera", { "View 1", "View 2", "View 3", "View 4", "View 5", "Zoom in", "Zoom out" } },
}
local menuWrites, menuPickups = writes, pickups
local menuName, menuBody = m_utilsMacroName:GetText(), m_utilsMacroBody:GetText()
local categories = m_utilsMacroPresetCategories
assert(categories.point[3] - categories.height > m_utilsMacroSpell.point[3],
    "Preset categories overlap the argument field")
local dropdownCount = 0
for _, frame in ipairs(test.frames()) do
    if frame.parent == categories then
        assert(frame.template == "WowStyle1DropdownTemplate", "Presets still use a button grid")
        dropdownCount = dropdownCount + 1
    end
end
assert(dropdownCount == #expectedGroups, "Expected one dropdown per predefined category")
for index, group in ipairs(expectedGroups) do
    local menu, dropdown = test.presetMenu(index)
    assert(dropdown.defaultText == group[1] and #menu.entries == #group[2])
    assert(menu.scrollExtent == 260 and dropdown.width == (categories.width - 12) / 2)
    assert(dropdown.point[2] + dropdown.width <= categories.width)
    assert(dropdown.point[3] - dropdown.height >= -categories.height)
    for position, entry in ipairs(menu.entries) do
        assert(entry.text ~= "Autorun", "Protected autorun action is offered as a macro preset")
        assert(entry.text == group[2][position], "Preset order or category changed")
        local tooltip = { lines = {} }
        function tooltip:SetText(text) self.title = text end
        function tooltip:AddLine(text, _, _, _, wrap)
            assert(type(text) == "string" and text ~= "" and wrap, "Missing preset hover description")
            self.lines[#self.lines + 1] = text
        end
        entry.tooltip(tooltip)
        assert(tooltip.title == entry.text and #tooltip.lines == 2)
        assert(tooltip.lines[2]:find("preview only", 1, true))
        if entry.text:match("^Best[12]") or entry.text == "BestStaff" then
            assert(tooltip.lines[1]:find("Confirmed-bound", 1, true))
        end
    end
end
assert(writes == menuWrites and pickups == menuPickups
    and m_utilsMacroName:GetText() == menuName and m_utilsMacroBody:GetText() == menuBody,
    "Opening or hovering preset menus modified the draft or created a macro")
assert(m_utilsMacroBody.height > 100, "Compact categories did not leave more room for the body")
local spellCases = {
    { index = 4, spell = "Seal of the Crusader", name = "Seal of the Crus",
        body = "#showtooltip\n/cast Seal of the Crusader" },
    { index = 5, spell = "Holy Light", name = "Holy Light",
        body = "#showtooltip Holy Light\n/cast [@mouseover,help,nodead][@target,help,nodead][@player] Holy Light" },
    { index = 6, spell = "Hammer of Justice", name = "Hammer of Justic",
        body = "#showtooltip\n/stopcasting\n/cast [@mouseover,harm,nodead][@focus,harm,nodead][] Hammer of Justice" },
}
for _, case in ipairs(spellCases) do
    SetArgument("  " .. case.spell .. "  ")
    SelectPreset(spellPresetNames[case.index - 3])
    assert(m_utilsMacroName:GetText() == case.name)
    assert(m_utilsMacroBody:GetText() == case.body)
    assert(writes == spellWrites, "Spell preset created a macro before Add")
end
m_utilsMacroAddCharacter.scripts.OnClick()
assert(character[1].name == "Hammer of Justic" and character[1].body == spellCases[3].body)
SelectPreset("Mouseover (friendly)")
m_utilsMacroName:SetText("Heal")
m_utilsMacroAddAccount.scripts.OnClick()
assert(account[1].name == "Heal")
assert(account[1].body == "#showtooltip Hammer of Justice\n/cast [@mouseover,help,nodead][@target,help,nodead][@player] Hammer of Justice",
    "Spell input was not used verbatim across presets")
assert(next(mod._slashKeys) == nil, "Spell presets added a slash command")
local localizedSpell = string.rep("é", 17)
SetArgument(localizedSpell)
SelectPreset("Spell")
assert(m_utilsMacroName:GetText() == string.rep("é", 16), "Default name split a UTF-8 character")
assert(m_utilsMacroBody:GetText() == "#showtooltip\n/cast " .. localizedSpell,
    "Shortening the macro name changed the cast spell")

-- The same picker works without loading or enabling the buff module.
assert(not addon:GetModule("m_buffs"), "Macro search test depends on m_buffs")
local oldSpells, oldSpellbook = C_Spell, C_SpellBook
local oldTabs, oldTabInfo, oldBookInfo = GetNumSpellTabs, GetSpellTabInfo, GetSpellBookItemInfo
local searchSpells = {
    [635] = { spellID = 635, name = "Holy Light", iconID = 635 },
    [639] = { spellID = 639, name = "Holy Light", iconID = 639 },
    [853] = { spellID = 853, name = "Hammer of Justice", iconID = 853 },
    [21082] = { spellID = 21082, name = "Seal of the Crusader", iconID = 21082 },
    [999] = { spellID = 999, name = "Borrowed Ward", iconID = 999 },
}
C_Spell = { GetSpellInfo = function(query)
    if searchSpells[query] then return searchSpells[query] end
    for _, info in pairs(searchSpells) do
        if info.name == query then return info end
    end
end }
C_SpellBook = nil
local book = { 639, 635, 853, 21082 }
GetNumSpellTabs = function() return 1 end
GetSpellTabInfo = function() return "Spells", nil, 0, #book end
GetSpellBookItemInfo = function(slot) return "SPELL", book[slot] end
assert(#addon.SpellSearch.Search("") == 0)
assert(#addon.SpellSearch.Search("holy.*") == 0, "Search interpreted patterns")
assert(#addon.SpellSearch.Search("ward") == 0, "Search scanned spells outside its sources")
assert(addon.SpellSearch.Search("Borrowed Ward")[1].id == 999, "Exact name lookup failed")
assert(addon.SpellSearch.Search("999")[1].name == "Borrowed Ward", "Exact ID lookup failed")

local searchWrites = writes
m_utilsConfigFrame:Show()
m_utilsMacroFindSpells.scripts.OnClick()
assert(m_utilsMacroSpellSearch:IsVisible())
assert(m_utilsMacroSpellSearch.width == m_utilsMacroSpellSearch.parent.width - 40
    and m_utilsMacroSpellSearch.height == m_utilsMacroSpellSearch.parent.height - 40,
    "Spell picker did not use the larger module page")
local function Query(text)
    m_utilsMacroSpellQuery:SetText(text)
    m_utilsMacroSpellQuery.scripts.OnTextChanged()
end
local function Result(id)
    for _, frame in ipairs(test.frames()) do
        if frame.spellID == id and frame.spellName and frame:IsVisible()
            and frame.parent.parent.parent == m_utilsMacroSpellSearch then return frame end
    end
end
Query("  hOlY  ")
local holy = assert(Result(635), "Partial, case-insensitive search did not find Holy Light")
assert(not Result(639), "Search did not collapse spell ranks")
holy.scripts.OnEnter(holy)
holy.scripts.OnLeave()
Query("does not exist")
assert(not Result(635), "Empty results left an old row visible")
Query("hammer")
local hammer = assert(Result(853), "Search did not refresh a reused row")
assert(hammer == holy and hammer.spellName == "Hammer of Justice")
hammer.scripts.OnClick(hammer)
m_utilsMacroSpell.scripts.OnTextChanged()
assert(m_utilsMacroSpell:GetText() == "Hammer of Justice")
assert(not m_utilsMacroSpellSearch:IsShown(), "Selecting a macro spell did not close the picker")
assert(m_utilsMacroName:GetText() == "Hammer of Justic"
    and m_utilsMacroBody:GetText() == "#showtooltip\n/cast Hammer of Justice",
    "Picking a spell did not update the selected preset")
assert(writes == searchWrites, "Picking a spell created a macro")

m_utilsMacroFindSpells.scripts.OnClick()
assert(m_utilsMacroSpellQuery:GetText() == "", "Reopening retained the old query")
Query("holy")
Result(635).scripts.OnClick(Result(635))
m_utilsMacroSpell.scripts.OnTextChanged()
assert(m_utilsMacroName:GetText() == "Holy Light" and m_utilsMacroBody:GetText() == "#showtooltip\n/cast Holy Light",
    "Selecting another spell required clicking the preset again")
SelectPreset("Mouseover (friendly)")
assert(m_utilsMacroName:GetText() == "Holy Light", "Selected spell did not supply the default macro name")
assert(m_utilsMacroBody:GetText() == spellCases[2].body, "Spell preset did not use the selected name")
assert(writes == searchWrites)
m_utilsMacroFindSpells.scripts.OnClick()
m_utilsMacroSpellQuery.scripts.OnEscapePressed()
assert(not m_utilsMacroSpellSearch:IsShown())
m_utilsMacroFindSpells.scripts.OnClick()
m_utilsMacroSpellSearchClose.scripts.OnClick()
assert(not m_utilsMacroSpellSearch:IsShown() and writes == searchWrites)
C_Spell, C_SpellBook = oldSpells, oldSpellbook
GetNumSpellTabs, GetSpellTabInfo, GetSpellBookItemInfo = oldTabs, oldTabInfo, oldBookInfo

-- Sit can reuse an existing /sit macro and upgrade its default icon.
account, character = { { name = "Sit", body = "/sit" } }, {}
local sitWrites = writes
SelectPreset("Sit")
assert(m_utilsMacroName:GetText() == "Sit" and m_utilsMacroBody:GetText() == "/sit")
assert(writes == sitWrites, "Sit preview created a macro")
m_utilsMacroAddAccount.scripts.OnClick()
assert(#account == 1 and account[1].icon == 100004 and account[1].body == "/sit")
assert(writes == sitWrites and picked == 1, "Existing Sit macro was duplicated or not picked up")
m_utilsMacroAddCharacter.scripts.OnClick()
assert(character[1].name == "Sit" and character[1].icon == 100004 and character[1].body == "/sit")
assert(picked == MAX_ACCOUNT_MACROS + 1)

-- Pet presets preview exact commands and use the default pet-action icons.
account, character = {}, {}
for _, case in ipairs({
    { name = "petattack", body = "/petattack", icon = 100005 },
    { name = "petassist", body = "/petassist", icon = 100006 },
    { name = "petpassive", body = "/petpassive\n/petfollow", icon = 100007 },
    { name = "petmoveto", body = "/petmoveto", icon = 100008 },
    { name = "petfollow", body = "/petfollow", icon = 100009 },
    { name = "petstay", body = "/petstay", icon = 100010 },
    { name = "petdefensive", body = "/petdefensive", icon = 100011 },
    { name = "petmouseover", body = "/petattack [@mouseover,harm,nodead][@target,harm,nodead]", icon = 100005 },
}) do
    account = {}
    local priorWrites, priorPickups = writes, pickups
    SelectPreset(case.name)
    assert(m_utilsMacroName:GetText() == case.name and m_utilsMacroBody:GetText() == case.body)
    assert(writes == priorWrites and pickups == priorPickups, "Pet preview created or picked up a macro")
    m_utilsMacroAddAccount.scripts.OnClick()
    assert(account[1].name == case.name and account[1].body == case.body)
    assert(account[1].icon == case.icon, "Pet macro did not receive its default pet-action icon")
    assert(picked == 1 and pickups == priorPickups + 1)
end

-- Camera presets only store commands; previewing and creating do not execute them.
local oldSetView, oldZoomIn, oldZoomOut = SetView, CameraZoomIn, CameraZoomOut
local function UnexpectedCameraChange() error("Camera preset executed during preview or creation") end
SetView, CameraZoomIn, CameraZoomOut = UnexpectedCameraChange, UnexpectedCameraChange, UnexpectedCameraChange
for _, case in ipairs({
    { name = "View 1", body = "/run SetView(1)", icon = 100012 },
    { name = "View 2", body = "/run SetView(2)", icon = 100012 },
    { name = "View 3", body = "/run SetView(3)", icon = 100012 },
    { name = "View 4", body = "/run SetView(4)", icon = 100012 },
    { name = "View 5", body = "/run SetView(5)", icon = 100012 },
    { name = "Zoom in", body = "/run CameraZoomIn(5)", icon = 100013 },
    { name = "Zoom out", body = "/run CameraZoomOut(5)", icon = 100014 },
}) do
    account, character = {}, {}
    local priorWrites, priorPickups = writes, pickups
    SelectPreset(case.name)
    assert(m_utilsMacroName:GetText() == case.name and m_utilsMacroBody:GetText() == case.body)
    assert(writes == priorWrites and pickups == priorPickups, "Camera preview created or picked up a macro")
    m_utilsMacroAddAccount.scripts.OnClick()
    assert(account[1].name == case.name and account[1].body == case.body)
    assert(account[1].icon == case.icon, "Camera macro did not receive its icon")
    assert(picked == 1 and pickups == priorPickups + 1)
end
SetView, CameraZoomIn, CameraZoomOut = oldSetView, oldZoomIn, oldZoomOut

account, character = {}, {}
assert(loadfile("tests/macro_builder.lua"))({
    mod = mod, addon = addon, frames = test.frames, lastMessageContains = test.lastMessageContains,
    account = function() return account end, character = function() return character end,
    writes = function() return writes end, pickups = function() return pickups end,
    picked = function() return picked end, combat = function(value) combat = value end,
})

InCombatLockdown = oldCombat
PickupMacro = oldPickup
GetFileIDFromPath, EditMacro = oldFileID, oldEdit
MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS = oldAccountLimit, oldCharacterLimit
GetNumMacros, GetMacroInfo, CreateMacro = nil, nil, nil
