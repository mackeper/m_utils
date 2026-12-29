local test = ...
local mod, addon = test.mod, test.addon
local fire = test.fire
local SelectPreset = test.selectPreset
local spellPresetNames = { "Spell", "Spell (no toggle)", "Mouseover (friendly)", "Interrupt spell", "Cancel aura",
    "Use item", "Pet attack spell", "Cursor spell", "Mouseover (hostile)", "Mouseover (any)",
    "Spell (pet attack)", "Spell (pet attack, mouseover)" }
local account = { { name = "Existing", body = "/sit" } }
local character = {}
local combat, failure, writes = false, nil, 0
-- SaveExistingMacro tests count edits separately and inject client failures:
-- error, nil, zero, wrongscope, mismatch, or managedswitch.
local edits, editFailure, reorderEdits, managedRefresh = 0, nil, false, false
local synchronousEvent = false
local lastEdit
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
for index = 1, 7 do
    icons["Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. index] = 100100 + index
end
GetFileIDFromPath = function(path) return assert(icons[path], "Unexpected icon path: " .. path) end
local function MacroList(index)
    if index <= MAX_ACCOUNT_MACROS then return account, index end
    return character, index - MAX_ACCOUNT_MACROS
end
EditMacro = function(index, name, icon, body)
    assert(not combat, "Edited a macro during combat")
    local list, slot = MacroList(index)
    local macro = assert(list[slot], "Edited a nonexistent macro")
    edits = edits + 1
    lastEdit = { index = index, name = name, icon = icon, body = body }
    if icon ~= nil then
        assert(name == nil and body == nil, "Icon upgrade changed macro content")
        macro.icon = icon
        return index
    end
    assert(name ~= nil or body ~= nil, "Empty macro edit")
    if editFailure == "error" then error("Client refused macro edit") end
    if editFailure == "nil" then return nil end
    if editFailure == "zero" then return 0 end
    if editFailure == "wrongscope" then
        return index <= MAX_ACCOUNT_MACROS and MAX_ACCOUNT_MACROS + 1 or 1
    end
    if name ~= nil then macro.name = name end
    if body ~= nil then macro.body = body end
    if managedRefresh then macro.body = (macro.body or "") .. "\n" end
    if editFailure == "managedswitch" then
        macro.body = "#showtooltip\n# m_utils:BestDrink\n/stopmacro"
    end
    if editFailure == "mismatch" then
        macro.body = (macro.body or "") .. " (unverified)"
    end
    -- The client can dispatch UPDATE_MACROS from inside EditMacro.
    if synchronousEvent then fire("UPDATE_MACROS") end
    if reorderEdits then
        table.sort(list, function(a, b) return a.name < b.name end)
        for position = 1, #list do
            if list[position] == macro then
                return position + (list == character and MAX_ACCOUNT_MACROS or 0)
            end
        end
    end
    return index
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
    and m_utilsMacroOpenWoW.point[4] == -16 and m_utilsMacroOpenWoW.point[5] == m_utilsMacroPredefinedTab.point[3],
    "WoW macro button is not right-aligned with the tabs")
m_utilsMacroOpenWoW.scripts.OnClick()
assert(opened == 1 and writes == 0 and pickups == 0, "Opening WoW macros changed addon macros")
ShowMacroFrame = oldShowMacroFrame
SelectPreset("Sit")
assert(not m_utilsMacroPresetCategory1List:IsShown(), "Selecting a preset did not close its list")
assert(m_utilsMacroPresetCategory1.choice:GetText() == "Sit" and m_utilsMacroPresetCategory2.choice:GetText() == "",
    "The dropdowns do not show the chosen macro")
m_utilsMacroPresetCategory1.scripts.OnClick()
m_utilsMacroPresetCategory1.mouseOver = true
m_utilsMacroPresetCategory1.list.scripts.OnEvent()
assert(m_utilsMacroPresetCategory1.list:IsShown(), "Clicking the dropdown itself counted as a click elsewhere")
m_utilsMacroPresetCategory1.mouseOver = nil
m_utilsMacroPresetCategory1.list.scripts.OnEvent()
assert(not m_utilsMacroPresetCategory1.list:IsShown(), "A click elsewhere did not close the list")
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
    [5] = "#showtooltip\n/cast !SPELL_NAME",
    [6] = "#showtooltip SPELL_NAME\n/cast [@mouseover,help,nodead][@target,help,nodead][@player] SPELL_NAME",
    [7] = "#showtooltip\n/stopcasting\n/cast [@mouseover,harm,nodead][@focus,harm,nodead][] SPELL_NAME",
    [8] = "#showtooltip\n/cancelaura SPELL_NAME",
    [9] = "#showtooltip\n/use ITEM_NAME",
    [10] = "#showtooltip\n/petattack\n/cast SPELL_NAME",
    [11] = "#showtooltip\n/cast [@cursor] SPELL_NAME",
    [12] = "#showtooltip SPELL_NAME\n/cast [@mouseover,harm,nodead][@target,harm,nodead] SPELL_NAME",
    [13] = "#showtooltip SPELL_NAME\n/cast [@mouseover,exists,nodead][] SPELL_NAME",
    [14] = "#showtooltip SPELL_NAME\n/petattack [@pettarget,noexists]\n/cast SPELL_NAME",
    [15] = "#showtooltip SPELL_NAME\n/petattack [@pettarget,noexists]\n/cast [@mouseover,harm,nodead][@target,harm,nodead] SPELL_NAME",
}
for _, value in ipairs({ "", "   " }) do
    SetArgument(value)
    for i = 4, 15 do
        m_utilsMacroSpell:ClearFocus()
        SelectPreset(spellPresetNames[i - 3])
        assert(m_utilsMacroBody:GetText() == placeholderBodies[i], "Empty input did not preview a placeholder")
        assert(m_utilsMacroName:GetText() == (i == 9 and "ITEM_NAME" or "SPELL_NAME"))
        assert(not m_utilsMacroSpell.focused, "Placeholder preview treated empty input as an error")
        assert(writes == spellWrites, "Placeholder preview created a macro before Add")
    end
end
local previewName, previewBody = m_utilsMacroName:GetText(), m_utilsMacroBody:GetText()
SetArgument("Holy Light\n/sit")
for i = 4, 15 do
    m_utilsMacroSpell:ClearFocus()
    SelectPreset(spellPresetNames[i - 3])
    test.lastMessageContains("Enter a spell or item name on a single line")
    assert(m_utilsMacroSpell.focused, "Invalid argument did not focus the input field")
    assert(m_utilsMacroName:GetText() == previewName and m_utilsMacroBody:GetText() == previewBody,
        "Invalid spell name replaced the current draft")
end
local newPresets = {
    { index = 5, argument = "Auto Shot", name = "Auto Shot", body = "#showtooltip\n/cast !Auto Shot" },
    { index = 8, argument = "Divine Shield", name = "Divine Shield",
        body = "#showtooltip\n/cancelaura Divine Shield" },
    { index = 9, argument = "Heavy Runecloth Bandage", name = "Heavy Runecloth ",
        body = "#showtooltip\n/use Heavy Runecloth Bandage" },
    { index = 10, argument = "Hunter's Mark", name = "Hunter's Mark",
        body = "#showtooltip\n/petattack\n/cast Hunter's Mark" },
    { index = 11, argument = "Blizzard", name = "Blizzard",
        body = "#showtooltip\n/cast [@cursor] Blizzard" },
    { index = 12, argument = "Frostbolt", name = "Frostbolt",
        body = "#showtooltip Frostbolt\n/cast [@mouseover,harm,nodead][@target,harm,nodead] Frostbolt" },
    { index = 13, argument = "Dispel Magic", name = "Dispel Magic",
        body = "#showtooltip Dispel Magic\n/cast [@mouseover,exists,nodead][] Dispel Magic" },
    { index = 14, argument = "Serpent Sting", name = "Serpent Sting",
        body = "#showtooltip Serpent Sting\n/petattack [@pettarget,noexists]\n/cast Serpent Sting" },
    { index = 15, argument = "Serpent Sting", name = "Serpent Sting",
        body = "#showtooltip Serpent Sting\n/petattack [@pettarget,noexists]\n/cast [@mouseover,harm,nodead][@target,harm,nodead] Serpent Sting" },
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
    if case.index == 12 or case.index == 13 or case.index == 14 or case.index == 15 then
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
assert(m_utilsMacroSettingsScroll.height == m_utilsMacroSettingsScroll.parent.height - 58,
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
    { "Util", { "Sit", "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull", "Ping",
        "Campfire", "Sleeping Bag" } },
    { "Spell", { "Spell", "Spell (no toggle)", "Mouseover (friendly)", "Mouseover (hostile)", "Mouseover (any)",
        "Interrupt spell", "Cancel aura", "Pet attack spell", "Cursor spell", "Spell (pet attack)",
        "Spell (pet attack, mouseover)" } },
    { "Consumables", { "Use item", "BestFood", "BestDrink", "BestHpPotion", "BestManaPotion", "BestHealthstone" } },
    { "Equipment", { "Best1HandShield", "Best2Hand", "Best1HandOffhand", "BestStaff" } },
    { "Pet", { "petattack", "petassist", "petpassive", "petmoveto",
        "petfollow", "petstay", "petdefensive", "petmouseover", "Spell (pet attack)",
        "Spell (pet attack, mouseover)" } },
    { "Camera", { "View 1", "View 2", "View 3", "View 4", "View 5", "Zoom in", "Zoom out" } },
    { "AddOns", { "Layer Swap", "Activity Start", "Activity Stop", "Activity Pause", "Enable m_utils" } },
}
local menuWrites, menuPickups = writes, pickups
local menuName, menuBody = m_utilsMacroName:GetText(), m_utilsMacroBody:GetText()
local categories = m_utilsMacroPresetCategories
assert(categories.point[3] - categories.height > m_utilsMacroSpell.point[3],
    "Preset categories overlap the argument field")
local firstMenu, firstCategory = test.presetMenu(1)
local secondMenu, secondCategory = test.presetMenu(2)
firstCategory.scripts.OnClick()
assert(firstMenu.entries[1].button.parent:IsShown() and not secondMenu.entries[1].button.parent:IsShown())
secondCategory.scripts.OnClick()
assert(not firstMenu.entries[1].button.parent:IsShown() and secondMenu.entries[1].button.parent:IsShown(),
    "Switching categories did not hide the previous presets")
secondCategory.scripts.OnClick()
assert(not secondMenu.entries[1].button.parent:IsShown(), "Clicking an open category did not close it")
for index, group in ipairs(expectedGroups) do
    local menu, dropdown = test.presetMenu(index)
    assert(dropdown.parent == categories and dropdown.template == "BackdropTemplate",
        "Category uses Blizzard's menu system")
    assert(dropdown:GetText() == group[1] and #menu.entries == #group[2])
    assert(dropdown.width == (categories.width - 12) / 2)
    assert(dropdown.point[2] + dropdown.width <= categories.width)
    assert(dropdown.point[3] - dropdown.height >= -categories.height)
    for position, entry in ipairs(menu.entries) do
        assert(entry.text ~= "Autorun", "Protected autorun action is offered as a macro preset")
        assert(entry.text == group[2][position], "Preset order or category changed")
        assert(entry.button.parent.template == "BackdropTemplate", "Preset list is not a custom frame")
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
assert(m_utilsMacroBody.height >= 120, "Macro body is too small")
do
    local originalAccount, originalCharacter = account, character
    local originalWrites, originalPickups, originalPicked = writes, pickups, picked
    for index, marker in ipairs({ "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross" }) do
        account, character = {}, {}
        SelectPreset(marker)
        local expectedBody = "/tm [@mouseover,exists][@target,exists] " .. index
        assert(m_utilsMacroName:GetText() == marker and m_utilsMacroBody:GetText() == expectedBody,
            marker .. " preset preview is incorrect")
        m_utilsMacroAddAccount.scripts.OnClick()
        assert(account[1].name == marker and account[1].body == expectedBody
            and account[1].icon == 100100 + index, marker .. " preset creation is incorrect")
    end
    account, character = originalAccount, originalCharacter
    writes, pickups, picked = originalWrites, originalPickups, originalPicked
end
do
    local originalAccount, originalCharacter = account, character
    local originalWrites, originalPickups, originalPicked = writes, pickups, picked
    local previousSwap, previousAnarchy = LayerSwap_SwapKey, LayerAnarchy_Swap
    local function UnexpectedSwap() error("Preview or creation executed the Layer Swap macro") end
    LayerSwap_SwapKey, LayerAnarchy_Swap = UnexpectedSwap, UnexpectedSwap
    local layerSwapBody = "/run local swap = LayerSwap_SwapKey or LayerAnarchy_Swap; if swap then swap() end"
    local cases = {
        { "Layer Swap", layerSwapBody },
        { "Activity Start", '/run m_utils:GetModule("m_professions"):StartActivitySession()' },
        { "Activity Stop", '/run m_utils:GetModule("m_professions"):EndActivitySession()' },
        { "Activity Pause", '/run m_utils:GetModule("m_professions"):ToggleActivityPause()' },
        { "Enable m_utils", '/run C_AddOns.EnableAddOn("m_utils")\n/reload' },
    }
    for _, case in ipairs(cases) do
        account, character = {}, {}
        local beforeWrites, beforePickups = writes, pickups
        SelectPreset(case[1])
        assert(m_utilsMacroName:GetText() == case[1] and m_utilsMacroBody:GetText() == case[2],
            case[1] .. " preset preview is incorrect")
        assert(writes == beforeWrites and pickups == beforePickups, "Preview created or picked up a macro")
        m_utilsMacroAddAccount.scripts.OnClick()
        assert(account[1].name == case[1] and account[1].body == case[2]
            and picked == 1 and pickups == beforePickups + 1, case[1] .. " preset creation is incorrect")
    end
    local swapChunk = assert(load(layerSwapBody:match("^/run (.*)$")))
    local calls
    local function Dispatch(layerSwap, layerAnarchy)
        calls = {}
        LayerSwap_SwapKey = layerSwap or nil
        LayerAnarchy_Swap = layerAnarchy or nil
        assert(swapChunk)()
        return table.concat(calls, ",")
    end
    local function SwapCall(name)
        return function() calls[#calls + 1] = name end
    end
    assert(Dispatch(SwapCall("LayerSwap"), nil) == "LayerSwap",
        "LayerSwap-only macro did not call LayerSwap_SwapKey")
    assert(Dispatch(nil, SwapCall("LayerAnarchy")) == "LayerAnarchy",
        "LayerAnarchy-only macro did not call LayerAnarchy_Swap")
    assert(Dispatch(nil, nil) == "", "Layer Swap macro failed without either swap addon")
    assert(Dispatch(SwapCall("LayerSwap"), SwapCall("LayerAnarchy")) == "LayerSwap",
        "Layer Swap macro did not prioritize LayerSwap_SwapKey")
    LayerSwap_SwapKey, LayerAnarchy_Swap = previousSwap, previousAnarchy
    account, character = originalAccount, originalCharacter
    writes, pickups, picked = originalWrites, originalPickups, originalPicked
end
local spellCases = {
    { index = 4, spell = "Seal of the Crusader", name = "Seal of the Crus",
        body = "#showtooltip\n/cast Seal of the Crusader" },
    { index = 6, spell = "Holy Light", name = "Holy Light",
        body = "#showtooltip Holy Light\n/cast [@mouseover,help,nodead][@target,help,nodead][@player] Holy Light" },
    { index = 7, spell = "Hammer of Justice", name = "Hammer of Justic",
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
addon:SelectConfigFeature("m_macro")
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

-- Camping presets store fixed item macros and keep the automatic item icon.
for _, case in ipairs({
    { "Campfire", "#showtooltip Basic Campfire Kit\n/use [@cursor] Basic Campfire Kit" },
    { "Sleeping Bag", "#showtooltip Cozy Sleeping Bag\n/use [@player] Cozy Sleeping Bag" },
}) do
    SelectPreset(case[1])
    assert(m_utilsMacroName:GetText() == case[1] and m_utilsMacroBody:GetText() == case[2],
        case[1] .. " preset preview is wrong")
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

-- SaveExistingMacro edits a captured live slot in place, never by name.
local function Snapshot(index)
    local name, icon, body = GetMacroInfo(index)
    assert(name, "Snapshot requires an occupied macro slot")
    return { index = index, name = name, icon = icon, body = body or "" }
end
local function Save(snapshot, name, body)
    local before = edits
    local index, message, outcome = mod:SaveExistingMacro(snapshot, name, body)
    return index, message, outcome, edits - before
end
local function Blocked(snapshot, name, body, expected, label)
    local index, message, outcome, delta = Save(snapshot, name, body)
    assert(not index and outcome == "blocked", label .. ": " .. tostring(outcome))
    assert(message == expected, label .. ": " .. tostring(message))
    assert(delta == 0, label .. " changed a macro")
end
local function Stale(snapshot, label)
    local index, message, outcome, delta = Save(snapshot, "Changed", "/changed")
    assert(not index and outcome == "stale", label .. ": " .. tostring(outcome))
    assert(message == "Macro changed. Cancel and select it again.", label .. ": " .. tostring(message))
    assert(delta == 0, label .. " changed a macro")
end
local unverifiedMessage = "Could not verify the save. Changes may have applied. Cancel and select the macro again."
local function Unverified(snapshot, name, body, label)
    local index, message, outcome, delta = Save(snapshot, name, body)
    assert(not index and outcome == "unverified", label .. ": " .. tostring(outcome))
    assert(message == unverifiedMessage, label .. ": " .. tostring(message))
    assert(delta == 1, label .. " did not attempt exactly one write")
end

-- FR-03: body-only saves update in place and preserve icon and scope.
account = { { name = "Existing", body = "/sit", icon = 100004 } }
character = {}
local saveWrites, savePickups, savePicked = writes, pickups, picked
local index, message, outcome, delta = Save(Snapshot(1), "Existing", "/stand")
assert(index == 1 and outcome == "saved", tostring(message))
assert(message == "Saved changes to Existing.")
assert(delta == 1, "Body save did not write exactly once")
assert(lastEdit.index == 1 and lastEdit.name == nil and lastEdit.icon == nil and lastEdit.body == "/stand",
    "Body save did not pass nil for unchanged fields")
assert(account[1].name == "Existing" and account[1].body == "/stand")
assert(select(2, GetMacroInfo(1)) == 100004, "Body save changed the icon")
assert(#character == 0 and writes == saveWrites and pickups == savePickups and picked == savePicked,
    "Body save created, deleted, or picked up a macro")

local noopIndex, noopMessage, noopOutcome, noopDelta = Save(Snapshot(1), "Existing", "/stand")
assert(noopIndex == 1 and noopMessage == "No changes to save." and noopOutcome == "unchanged")
assert(noopDelta == 0, "No-op save called EditMacro")

-- A rename may move the macro; the returned index must be verified.
account = {
    { name = "Zulu", body = "/z", icon = 100004 },
    { name = "Alpha", body = "/a" },
    { name = "Bravo", body = "/b", icon = 100005 },
}
character = {}
reorderEdits = true
index, message, outcome, delta = Save(Snapshot(3), "Aardvark", "/b")
reorderEdits = false
assert(index == 1 and outcome == "saved", tostring(message))
assert(message == "Saved changes to Aardvark." and delta == 1)
assert(lastEdit.index == 3 and lastEdit.name == "Aardvark" and lastEdit.icon == nil and lastEdit.body == nil,
    "Rename did not pass the old index and nil for unchanged icon and body")
assert(account[1].name == "Aardvark" and account[1].body == "/b" and account[1].icon == 100005)
assert(account[2].name == "Alpha" and account[3].name == "Zulu")

-- Character saves keep their scope and default/custom icon.
account = {}
character = { { name = "CharMacro", body = "/c", icon = 100004 } }
index, message, outcome, delta = Save(Snapshot(MAX_ACCOUNT_MACROS + 1), "CharMacro", "/c2")
assert(index == MAX_ACCOUNT_MACROS + 1 and outcome == "saved" and delta == 1)
assert(character[1].body == "/c2" and character[1].icon == 100004 and #account == 0)
assert(lastEdit.index == MAX_ACCOUNT_MACROS + 1 and lastEdit.body == "/c2")

-- Full account and character lists still permit edits.
account = {
    { name = "One", body = "/1" }, { name = "Two", body = "/2" },
    { name = "Three", body = "/3" }, { name = "Four", body = "/4" },
}
character = { { name = "Five", body = "/5" }, { name = "Six", body = "/6" } }
index, message, outcome = Save(Snapshot(4), "Four", "/four")
assert(index == 4 and outcome == "saved", tostring(message))
index, message, outcome = Save(Snapshot(MAX_ACCOUNT_MACROS + 2), "Six", "/six")
assert(index == MAX_ACCOUNT_MACROS + 2 and outcome == "saved", tostring(message))
assert(account[4].body == "/four" and character[2].body == "/six")

-- Draft names are trimmed only for changed names; raw equality keeps legacy names intact.
account = { { name = "Trim", body = "/trim" } }
index, message, outcome = Save(Snapshot(1), "  Trimmed  ", "/trim")
assert(index == 1 and outcome == "saved" and account[1].name == "Trimmed")
assert(lastEdit.name == "Trimmed" and lastEdit.body == nil)
account = { { name = "Keep", body = "/keep" } }
index, message, outcome = Save(Snapshot(1), " Keep ", "/kept")
assert(index == 1 and outcome == "saved" and account[1].name == "Keep")
assert(lastEdit.name == nil and lastEdit.body == "/kept")
account = { { name = "Legacy ", body = "/legacy" } }
index, message, outcome = Save(Snapshot(1), "Legacy ", "/legacy2")
assert(index == 1 and outcome == "saved" and account[1].name == "Legacy ")
assert(lastEdit.name == nil and lastEdit.body == "/legacy2")

-- FR-04: validation and state checks block without writing.
account = { { name = "Disabled", body = "/d" } }
local disabledSnapshot = Snapshot(1)
assert(addon:DisableModule(mod))
Blocked(disabledSnapshot, "Disabled", "/new", "Enable m_macro first.", "disabled save")
assert(account[1].body == "/d")
assert(addon:EnableModule(mod))

combat = true
Blocked(Snapshot(1), "Disabled", "/new",
    "Cannot edit macros in combat. Try again afterward.", "combat save")
combat = false
index, message, outcome = Save(Snapshot(1), "Disabled", "/new")
assert(index == 1 and outcome == "saved", "Retry after combat failed: " .. tostring(message))

account = { { name = "Name", body = "/n" } }
Blocked(Snapshot(1), string.rep("n", 17), "/n",
    "Macro names must contain 1-16 characters and no line breaks.", "17-character name")
Blocked(Snapshot(1), "   ", "/n",
    "Macro names must contain 1-16 characters and no line breaks.", "blank trimmed name")
Blocked(Snapshot(1), "Line\nBreak", "/n",
    "Macro names must contain 1-16 characters and no line breaks.", "control character name")
index, message, outcome = Save(Snapshot(1), string.rep("n", 16), "/n")
assert(index == 1 and outcome == "saved" and account[1].name == string.rep("n", 16))

account = { { name = "Body", body = "/b" } }
local maxBody = string.rep("x", 255)
index, message, outcome = Save(Snapshot(1), "Body", maxBody)
assert(index == 1 and outcome == "saved" and account[1].body == maxBody)
Blocked(Snapshot(1), "Body", string.rep("x", 256),
    "Macro bodies cannot exceed 255 bytes.", "256-byte body")
Blocked(Snapshot(1), "Body", string.rep("é", 128),
    "Macro bodies cannot exceed 255 bytes.", "256-byte UTF-8 body")
local utf8Body = string.rep("é", 127) .. "x"
assert(#utf8Body == 255)
index, message, outcome = Save(Snapshot(1), "Body", utf8Body)
assert(index == 1 and outcome == "saved" and account[1].body == utf8Body)
Blocked(Snapshot(1), "Body", " \n ", "Enter a macro body.", "whitespace-only body")
Blocked(Snapshot(1), "Body", "", "Enter a macro body.", "cleared body")

-- Unchanged blank bodies do not block a rename; clearing a nonempty body does.
account = { { name = "Blank", body = "" } }
index, message, outcome = Save(Snapshot(1), "Blank renamed", "")
assert(index == 1 and outcome == "saved" and account[1].name == "Blank renamed" and account[1].body == "")
assert(lastEdit.name == "Blank renamed" and lastEdit.body == nil)
account = { { name = "NilBody" } }
index, message, outcome = Save(Snapshot(1), "NilBody renamed", "")
assert(index == 1 and outcome == "saved" and account[1].name == "NilBody renamed" and account[1].body == nil)
assert(lastEdit.name == "NilBody renamed" and lastEdit.body == nil)

account = { { name = "Alpha", body = "/a" }, { name = "Bravo", body = "/b" } }
Blocked(Snapshot(2), "Alpha", "/b",
    "Alpha already exists in account macros.", "account rename collision")
account = { { name = "Dup", body = "/one" }, { name = "Dup", body = "/two" } }
index, message, outcome = Save(Snapshot(2), "Dup", "/three")
assert(index == 2 and outcome == "saved" and account[2].body == "/three" and account[1].body == "/one")

account = { { name = "Sit", body = "/sit" } }
character = { { name = "Stand", body = "/stand" } }
index, message, outcome = Save(Snapshot(MAX_ACCOUNT_MACROS + 1), "Sit", "/stand")
assert(index == MAX_ACCOUNT_MACROS + 1 and outcome == "saved")
assert(character[1].name == "Sit" and character[1].body == "/stand")
assert(account[1].name == "Sit" and account[1].body == "/sit")

-- FR-05: stale snapshots are rejected by index or live tuple mismatch.
account = { { name = "Live", body = "/live", icon = 100004 } }
character = {}
local live = Snapshot(1)
Stale({}, "missing index")
Stale({ index = 0, name = live.name, icon = live.icon, body = live.body }, "zero index")
Stale({ index = -1, name = live.name, icon = live.icon, body = live.body }, "negative index")
Stale({ index = 1.5, name = live.name, icon = live.icon, body = live.body }, "fractional index")
Stale({ index = MAX_ACCOUNT_MACROS + MAX_CHARACTER_MACROS + 1, name = live.name,
    icon = live.icon, body = live.body }, "out-of-bounds index")
Stale({ index = 2, name = "Ghost", icon = 134400, body = "/ghost" }, "missing slot")
Stale({ index = 1, name = "Other", icon = live.icon, body = live.body }, "name mismatch")
Stale({ index = 1, name = live.name, icon = 100005, body = live.body }, "icon mismatch")
Stale({ index = 1, name = live.name, icon = live.icon, body = "/other" }, "body mismatch")
index, message, outcome = Save(Snapshot(1), "Live", "/fresh")
assert(index == 1 and outcome == "saved", "Fresh selection after stale failed: " .. tostring(message))

-- FR-06: managed recognizers and managed-body save rules.
local managedConsumable = "#showtooltip\n# m_utils:BestFood\n/stopmacro"
local managedEquipment = '#showtooltip\n# m_utils:Best2Hand\n/run m_utils:GetModule("m_macro"):EquipBest("Best2Hand")'
local lookalikeConsumable = "#showtooltip\n# m_utils:BestFood\n/use item:notanumber"
local lookalikeEquipment = '#showtooltip\n# m_utils:BestWeapon\n/run m_utils:GetModule("m_macro"):EquipBest("BestWeapon")'
local recognizerWrites, recognizerEdits = writes, edits
assert(mod:GetManagedConsumableMacroKind(managedConsumable) == "BestFood")
assert(mod:GetManagedEquipmentMacroKind(managedEquipment) == "Best2Hand")
assert(not mod:GetManagedConsumableMacroKind(lookalikeConsumable), "Mislabeled a consumable lookalike")
assert(not mod:GetManagedEquipmentMacroKind(lookalikeEquipment), "Mislabeled an equipment lookalike")
assert(not mod:GetManagedConsumableMacroKind(managedEquipment))
assert(not mod:GetManagedEquipmentMacroKind(managedConsumable))
assert(not mod:GetManagedConsumableMacroKind(nil))
assert(not mod:GetManagedEquipmentMacroKind(nil))
assert(writes == recognizerWrites and edits == recognizerEdits,
    "Managed recognizers wrote or picked up a macro")

account = { { name = "Food", body = managedConsumable, icon = 100004 } }
character = {}
index, message, outcome = Save(Snapshot(1), "Food macro", managedConsumable)
assert(index == 1 and outcome == "saved", tostring(message))
assert(account[1].body == managedConsumable and account[1].icon == 100004)
assert(lastEdit.name == "Food macro" and lastEdit.body == nil)
assert(mod:GetManagedConsumableMacroKind(account[1].body) == "BestFood")

account = { { name = "Food", body = managedConsumable } }
managedRefresh = true
index, message, outcome = Save(Snapshot(1), "Food refreshed", managedConsumable)
managedRefresh = false
assert(index == 1 and outcome == "saved", "Same-kind managed refresh was rejected: " .. tostring(message))
assert(account[1].body == managedConsumable .. "\n")
assert(mod:GetManagedConsumableMacroKind(account[1].body) == "BestFood")

account = { { name = "Gear", body = managedEquipment } }
managedRefresh = true
index, message, outcome = Save(Snapshot(1), "Gear refreshed", managedEquipment)
managedRefresh = false
assert(index == 1 and outcome == "saved", "Equipment rewrite during rename was rejected: " .. tostring(message))
assert(mod:GetManagedEquipmentMacroKind(account[1].body) == "Best2Hand")

account = { { name = "Food", body = managedConsumable } }
editFailure = "managedswitch"
local switchIndex, switchMessage, switchOutcome, switchDelta =
    Save(Snapshot(1), "Food switched", managedConsumable)
editFailure = nil
assert(not switchIndex and switchOutcome == "unverified" and switchMessage == unverifiedMessage)
assert(switchDelta == 1 and mod:GetManagedConsumableMacroKind(account[1].body) == "BestDrink")

account = { { name = "Food", body = managedConsumable } }
Blocked(Snapshot(1), "Food", "#showtooltip\n# m_utils:BestDrink\n/stopmacro",
    "Remove the # m_utils: marker before saving a custom body.", "managed body change")
Blocked(Snapshot(1), "Food", managedEquipment,
    "Remove the # m_utils: marker before saving a custom body.", "conversion to equipment-managed body")

local unmanagedBody = "#showtooltip\n/stopmacro"
index, message, outcome = Save(Snapshot(1), "Food", unmanagedBody)
assert(index == 1 and outcome == "saved" and account[1].body == unmanagedBody)
assert(not mod:GetManagedConsumableMacroKind(account[1].body))

account = { { name = "Custom", body = "/say custom" } }
index, message, outcome = Save(Snapshot(1), "Custom", lookalikeConsumable)
assert(index == 1 and outcome == "saved" and account[1].body == lookalikeConsumable)
assert(not mod:GetManagedConsumableMacroKind(account[1].body))

-- FR-07: uncertain writes report the outcome and never retry or fall back.
for _, mode in ipairs({ "error", "nil", "zero", "wrongscope", "mismatch" }) do
    account = { { name = "Risk", body = "/risk", icon = 100004 } }
    character = {}
    editFailure = mode
    Unverified(Snapshot(1), "Risk", "/risky", "save failure " .. mode)
    editFailure = nil
    if mode == "mismatch" then
        assert(account[1].body == "/risky (unverified)", "Mismatched readback was not simulated")
    else
        assert(account[1].name == "Risk" and account[1].body == "/risk",
            mode .. " changed the macro before failing")
    end
end

-- FR-08: same-scope creation conflicts still refuse overwrites.
account, character = {}, {}
local editsBeforeCreate = edits
assert(mod:AddMacro("account", "Guard", "/one") == 1)
assert(edits == editsBeforeCreate, "Macro creation incremented the edit counter")
local conflictIndex, conflictMessage = mod:AddMacro("account", "Guard", "/two")
assert(not conflictIndex and conflictMessage:find("nothing was overwritten", 1, true))
assert(account[1].body == "/one")

editFailure, reorderEdits, managedRefresh, synchronousEvent = nil, false, false, false

account, character = {}, {}
assert(loadfile("tests/macro_builder.lua"))({
    mod = mod, addon = addon, frames = test.frames, lastMessageContains = test.lastMessageContains,
    account = function() return account end, character = function() return character end,
    writes = function() return writes end, pickups = function() return pickups end,
    picked = function() return picked end, combat = function(value) combat = value end,
    fire = fire, slots = function(a, c) account, character = a, c end,
    edit = function() return lastEdit end, edits = function() return edits end,
    setEditFailure = function(value) editFailure = value end,
    setReorderEdits = function(value) reorderEdits = value end,
    setManagedRefresh = function(value) managedRefresh = value end,
    setSynchronousEvent = function(value) synchronousEvent = value end,
})

InCombatLockdown = oldCombat
PickupMacro = oldPickup
GetFileIDFromPath, EditMacro = oldFileID, oldEdit
MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS = oldAccountLimit, oldCharacterLimit
GetNumMacros, GetMacroInfo, CreateMacro = nil, nil, nil
