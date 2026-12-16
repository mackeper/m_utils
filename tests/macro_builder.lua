local test = ...
local mod, addon = test.mod, test.addon
local builder = m_utilsMacroBuilder
local body, name = m_utilsMacroBuilderBody, m_utilsMacroBuilderName
local predefinedTab, builderTab = m_utilsMacroPredefinedTab, m_utilsMacroBuilderTab
local blocks, dropdowns = {}, {}
-- The frame mock's RegisterForDrag is a no-op, so record the registrations on
-- the shared frame prototype. Grid buttons are created lazily later, after
-- this hook is installed.
local framePrototype = getmetatable(assert(m_utilsMacroBuilder, "Builder frame is missing"))
local baseRegisterForDrag = framePrototype.RegisterForDrag
framePrototype.RegisterForDrag = function(self, ...)
    local buttons = self.dragButtons or {}
    self.dragButtons = buttons
    for index = 1, select("#", ...) do buttons[#buttons + 1] = select(index, ...) end
    if baseRegisterForDrag then return baseRegisterForDrag(self, ...) end
end
local initialWrites, initialPickups = test.writes(), test.pickups()
for _, frame in ipairs(test.frames()) do
    if frame.parent == m_utilsMacroBuilderCategories then
        assert(frame.template == "WowStyle1DropdownTemplate", "Category still uses a button grid")
        dropdowns[#dropdowns + 1] = frame
        local root = { entries = {} }
        function root:SetScrollMode(extent) self.scrollExtent = extent end
        function root:CreateButton(text, callback)
            local entry = { text = text, callback = callback }
            function entry:SetTooltip(tooltip) self.tooltip = tooltip end
            self.entries[#self.entries + 1] = entry
            return entry
        end
        frame.menuGenerator(frame, root)
        assert(root.scrollExtent == 260, "Long dropdown menus are not scrollable")
        assert(#root.entries > 0 and frame.defaultText, "Empty category dropdown")
        for _, entry in ipairs(root.entries) do
            assert(not blocks[entry.text], "Duplicate building block")
            blocks[entry.text] = entry
        end
    end
end
assert(#dropdowns == 7, "Expected one dropdown for each category")
assert(test.writes() == initialWrites and test.pickups() == initialPickups, "Opening menus changed macros")
local count = 0
for _ in pairs(blocks) do count = count + 1 end
assert(count >= 90, "Gameplay building blocks are missing")
for _, block in ipairs({ "/cast", "/castsequence", "/use", "/stopcasting", "/cancelaura",
    "/startattack", "/petattack", "/petattack [@pettarget,noexists]", "/equip", "/equipslot",
    "[@target]", "[@mouseover]", "[help]", "[combat]" }) do
    assert(blocks[block], "Missing " .. block)
end
for _, block in ipairs({ "/run", "/script", "/console", "/say", "/yell", "/dance", "/equipset", "[flying]" }) do
    assert(not blocks[block], "Non-gameplay or non-Era building block " .. block)
end
assert(predefinedTab.highlighted and not builderTab.highlighted)
assert(m_utilsMacroSettingsScroll:IsShown() and not builder:IsShown())
assert(builder.point[3] == m_utilsMacroSettingsScroll.point[3], "Subtabs do not share the same content area")
assert(builder.height == m_utilsMacroSettingsScroll.height)
assert(predefinedTab.point[3] - predefinedTab.height > builder.point[3], "Subtabs overlap their content")
assert(m_utilsMacroBuilderCategories.point[3] - m_utilsMacroBuilderCategories.height
    > name.point[3], "Category dropdowns overlap the editor")
for index, dropdown in ipairs(dropdowns) do
    assert(dropdown.point[2] + dropdown.width <= m_utilsMacroBuilderCategories.width,
        "Category dropdown runs past the right edge")
    assert(dropdown.point[3] - dropdown.height >= -m_utilsMacroBuilderCategories.height,
        "Category dropdown runs past its content area")
    if index > 2 then
        assert(dropdown.point[3] < dropdowns[index - 2].point[3] - dropdowns[index - 2].height,
            "Category dropdown rows overlap")
    end
end
assert(m_utilsMacroBuilderAddAccount.point[3]
    < m_utilsMacroBuilderBodyScroll.point[3] - m_utilsMacroBuilderBodyScroll.height,
    "Add buttons overlap the body")
assert(m_utilsMacroBuilderAddAccount.point[3] - m_utilsMacroBuilderAddAccount.height > -builder.height)

local counter
for _, font in ipairs(builder.fonts) do
    if font.text == "0/255 bytes" then counter = font end
end
assert(counter, "Live byte counter is missing")
local function SetBody(text)
    body:SetText(text)
    body.scripts.OnTextChanged()
end
local function Click(block) blocks[block].callback() end

-- Edit Existing controls and their current status line.
local picker = m_utilsMacroBuilderExisting
local saveButton = m_utilsMacroBuilderSave
local cancelButton = m_utilsMacroBuilderCancel
local status
for _, font in ipairs(builder.fonts) do
    if font.text and font.text:find("Draft only.", 1, true) then status = font end
end
assert(status, "Builder status line is missing")
local function Status() return status.text or "" end
local function PickerEntries()
    local root = { entries = {} }
    function root:SetScrollMode(extent) self.scrollExtent = extent end
    function root:CreateButton(text, callback)
        local entry = { text = text, callback = callback }
        self.entries[#self.entries + 1] = entry
        return entry
    end
    picker.menuGenerator(picker, root)
    return root
end
local function RowLabel(icon, label)
    return "|T" .. (icon or 134400) .. ":16:16|t " .. label
end
local function UnprefixedLabel(text)
    return (text:gsub("^|T%d+:16:16|t ", ""))
end
local function PickerEntry(label)
    local root = PickerEntries()
    for _, entry in ipairs(root.entries) do
        if UnprefixedLabel(entry.text) == label then return entry, root end
    end
    error("Missing picker row: " .. label)
end
local function Slots(accountSlots, characterSlots)
    test.slots(accountSlots or {}, characterSlots or {})
end

-- Every menu entry retains its explanatory hover text. Blizzard's menu owns
-- showing/hiding the tooltip; our callback only supplies its contents.
local tooltip = {}
local tooltipFrame = {
    SetText = function(_, text) tooltip.title, tooltip.lines = text, {} end,
    AddLine = function(_, text, _, _, _, wrap)
        assert(type(text) == "string" and text ~= "" and wrap, "Missing or unwrapped block description")
        tooltip.lines[#tooltip.lines + 1] = text
    end,
}
local function Hover(block) blocks[block].tooltip(tooltipFrame) end
local hoverBody, hoverName = body:GetText(), name:GetText()
local hoverWrites, hoverPickups = test.writes(), test.pickups()
for block, entry in pairs(blocks) do
    assert(entry.tooltip, "Missing hover help for " .. block)
    Hover(block)
    assert(tooltip.title == block and #tooltip.lines == 2 and tooltip.lines[1] ~= block)
end
Hover("/cast")
assert(tooltip.lines[1]:find("/cast Holy Light", 1, true))
assert(tooltip.lines[2]:find("new line", 1, true))
Hover("/petattack [@pettarget,noexists]")
assert(tooltip.lines[1]:find("no target", 1, true), "Pet fallback condition was not explained")
assert(tooltip.lines[2]:find("new line", 1, true))
Hover("[help]")
assert(tooltip.lines[1]:find("friendly", 1, true) and tooltip.lines[2]:find("AND", 1, true))
Hover("reset=5")
assert(tooltip.lines[1]:find("inactivity", 1, true), "Sequence reset timer was not explained")
Hover("/equip")
assert(tooltip.lines[1]:find("unbound", 1, true), "Equipment hover omitted binding warning")
assert(body:GetText() == hoverBody and name:GetText() == hoverName)
assert(test.writes() == hoverWrites and test.pickups() == hoverPickups, "Hovering changed macros")

-- Switching hides the spell picker but preserves both drafts.
local presetName, presetBody = m_utilsMacroName:GetText(), m_utilsMacroBody:GetText()
m_utilsMacroFindSpells.scripts.OnClick()
assert(m_utilsMacroSpellSearch:IsShown())
builderTab.scripts.OnClick()
assert(builder:IsShown() and builderTab.highlighted and not predefinedTab.highlighted)
assert(not m_utilsMacroSettingsScroll:IsShown() and not m_utilsMacroSpellSearch:IsShown())
assert(body:GetText() == "" and name:GetText() == "")
name:SetText("Builder heal")
local beforeWrites, beforePickups = test.writes(), test.pickups()
Click("#showtooltip")
Click("/cast")
Click("[@mouseover]")
Click("[help]")
Click("[nodead]")
Click("[]")
SetBody(body:GetText() .. "Holy Light")
local heal = "#showtooltip\n/cast [@mouseover,help,nodead] [] Holy Light"
assert(body:GetText() == heal, "Conditions were not combined correctly")
assert(counter.text == #heal .. "/255 bytes")
predefinedTab.scripts.OnClick()
assert(not builder:IsShown() and m_utilsMacroSettingsScroll:IsShown())
assert(m_utilsMacroName:GetText() == presetName and m_utilsMacroBody:GetText() == presetBody)
builderTab.scripts.OnClick()
assert(body:GetText() == heal and name:GetText() == "Builder heal", "Switching tabs lost the builder draft")
assert(test.writes() == beforeWrites and test.pickups() == beforePickups,
    "Editing/swapping tabs created or executed a macro")

m_utilsMacroBuilderAddAccount.scripts.OnClick()
assert(test.account()[1].name == "Builder heal" and test.account()[1].body == heal)
assert(test.account()[1].icon == 134400 and test.picked() == 1)
m_utilsMacroBuilderAddAccount.scripts.OnClick()
assert(#test.account() == 1 and test.writes() == beforeWrites + 1, "Repeated builder addition consumed a slot")
m_utilsMacroBuilderAddCharacter.scripts.OnClick()
assert(test.character()[1].name == "Builder heal" and test.character()[1].body == heal)
assert(test.picked() == MAX_ACCOUNT_MACROS + 1)

-- Commands begin new lines; reset/sequence/fallback fragments stay inline.
SetBody("")
Click("/castsequence")
Click("[combat]")
Click("reset=target/combat")
SetBody(body:GetText() .. "Seal of Righteousness")
Click(",")
SetBody(body:GetText() .. "Judgement")
Click(";")
SetBody(body:GetText() .. "Holy Light")
Click("/startattack")
assert(body:GetText() ==
    "/castsequence [combat] reset=target/combat Seal of Righteousness, Judgement; Holy Light\n/startattack ")
assert(body.cursorPosition == #body:GetText() and body.focused, "Append did not focus the end of the draft")
SetBody("")
Click("/petattack")
Click("/petattack [@pettarget,noexists]")
assert(body:GetText() == "/petattack\n/petattack [@pettarget,noexists] ",
    "Pet fallback condition did not start a new command line")
assert(body.cursorPosition == #body:GetText() and body.focused, "Append did not focus the end of the draft")
SetBody("/cast")
Click("[@target]")
assert(body:GetText() == "/cast [@target] ", "Condition appended without command spacing")
SetBody("/cast [help]\n")
Click("[harm]")
assert(body:GetText() == "/cast [help]\n[harm] ", "Conditions were merged across a line break")
SetBody("/cast [@mouseover,help] ")
Click("[]")
Click("[@player]")
assert(body:GetText() == "/cast [@mouseover,help] [@player] ", "Fallback conditions did not form a new group")

-- Every button only edits text; neither gameplay nor macro creation runs.
beforeWrites, beforePickups = test.writes(), test.pickups()
for block in pairs(blocks) do
    SetBody("")
    Click(block)
    assert(body:GetText():find(block, 1, true), "Block did not append its text: " .. block)
end
assert(test.writes() == beforeWrites and test.pickups() == beforePickups)
SetBody("")
Click("/equip")
local warned = false
for _, font in ipairs(builder.fonts) do
    if font.text and font.text:find("can bind items", 1, true) then warned = true end
end
assert(warned, "Manual equipment commands did not explain binding behavior")

-- Buttons refuse overflow without truncating the draft. Manual pastes remain
-- editable and are rejected by the existing creation validation, in bytes.
SetBody(string.rep("x", 250))
Click("/cast")
assert(body:GetText() == string.rep("x", 250) and counter.text == "250/255 bytes")
SetBody(string.rep("é", 128))
assert(counter.text == "256/255 bytes")
m_utilsMacroBuilderAddAccount.scripts.OnClick()
test.lastMessageContains("255 bytes")
assert(test.writes() == beforeWrites and test.pickups() == beforePickups)
SetBody("/cast Holy Light")
name:SetText("")
m_utilsMacroBuilderAddAccount.scripts.OnClick()
test.lastMessageContains("1-16")
name:SetText("Combat draft")
test.combat(true)
m_utilsMacroBuilderAddAccount.scripts.OnClick()
test.lastMessageContains("in combat")
test.combat(false)
assert(test.writes() == beforeWrites and test.pickups() == beforePickups)
assert(addon:DisableModule(mod))
m_utilsMacroBuilderAddAccount.scripts.OnClick()
test.lastMessageContains("Enable m_macro")
assert(test.writes() == beforeWrites and test.pickups() == beforePickups)
assert(addon:EnableModule(mod))
assert(next(mod._slashKeys) == nil, "Builder added slash commands")
predefinedTab.scripts.OnClick()
builderTab.scripts.OnClick()

-- FR-01: list account then character slots, skip holes, keep duplicates separate.
Slots({
    { name = "Alpha", body = "/alpha" },
    nil,
    { name = "Dup", body = "/dup-account" },
}, {
    { name = "Dup", body = "/dup-character" },
    { name = "Beta", body = "/beta" },
})
local root = PickerEntries()
assert(root.scrollExtent == 260, "Existing-macro menu is not scrollable")
assert(#root.entries == 4, "Existing-macro list included a hole or lost a row")
assert(root.entries[1].text == RowLabel(134400, "Account 1: Alpha"))
assert(root.entries[2].text == RowLabel(134400, "Account 3: Dup"))
assert(root.entries[3].text == RowLabel(134400, "Character 1: Dup"))
assert(root.entries[4].text == RowLabel(134400, "Character 2: Beta"))
Slots({}, {})
root = PickerEntries()
assert(#root.entries == 1 and root.entries[1].text == "No existing macros.", "Empty state is missing")
Slots({ { name = "Fresh", body = "/fresh" } }, {})
root = PickerEntries()
assert(#root.entries == 1 and root.entries[1].text == RowLabel(134400, "Account 1: Fresh"),
    "Reopening did not reflect the current slots")

-- Rows prefix the unchanged label with the macro's 16x16 icon. A nil icon
-- falls back to the client's default macro icon.
Slots({ { name = "Iconed", body = "/iconed", icon = 100004 }, { name = "Plain", body = "/plain" } }, {})
root = PickerEntries()
assert(root.entries[1].text == RowLabel(100004, "Account 1: Iconed"),
    "Picker row did not use the macro icon")
assert(root.entries[2].text == RowLabel(134400, "Account 2: Plain"),
    "Picker row did not use the default icon")
local defaultIconInfo = GetMacroInfo
GetMacroInfo = function(index)
    local macroName, icon, macroBody = defaultIconInfo(index)
    if macroName == "Plain" then return macroName, nil, macroBody end
    return macroName, icon, macroBody
end
root = PickerEntries()
assert(root.entries[2].text == RowLabel(134400, "Account 2: Plain"),
    "A nil macro icon did not use the default icon")
GetMacroInfo = defaultIconInfo

-- FR-02: selecting loads the exact macro, keeps a creation draft, and cancel restores it.
Slots({ { name = "Alpha", body = "/alpha" }, nil, { name = "Dup", body = "/dup-account" } },
    { { name = "Dup", body = "/dup-character" } })
name:SetText("Draft name")
SetBody("/draft")
Click("/cast")
local draftName, draftBody, draftStatus = name:GetText(), body:GetText(), Status()
local selectWrites, selectEdits, selectPickups = test.writes(), test.edits(), test.pickups()
PickerEntry("Account 3: Dup").callback()
assert(name:GetText() == "Dup" and body:GetText() == "/dup-account",
    "Selected row did not load its exact name and body")
assert(counter.text == #"/dup-account" .. "/255 bytes", "Selection did not refresh the byte counter")
assert(saveButton.text == "Save Changes" and cancelButton.text == "Cancel")
assert(Status():find("Editing Account macro.", 1, true), "Edit mode did not show the selected scope")
assert(not picker:IsShown() and saveButton:IsShown() and cancelButton:IsShown()
    and saveButton:IsEnabled(), "Edit mode did not swap the controls")
assert(not m_utilsMacroBuilderAddAccount:IsShown() and not m_utilsMacroBuilderAddCharacter:IsShown(),
    "Creation buttons remained visible in edit mode")
SetBody("/edited")
Click("/startattack")
assert(body:GetText():find("/startattack", 1, true) and counter.text == #body:GetText() .. "/255 bytes",
    "Command menus or the live counter stopped working in edit mode")
local editedBody = body:GetText()
predefinedTab.scripts.OnClick()
builderTab.scripts.OnClick()
assert(name:GetText() == "Dup" and body:GetText() == editedBody, "Switching tabs lost the edit draft")
m_utilsConfigFrame:Hide()
m_utilsConfigFrame:Show()
assert(name:GetText() == "Dup" and body:GetText() == editedBody,
    "Reopening the settings window lost the edit draft")
cancelButton.scripts.OnClick()
assert(name:GetText() == draftName and body:GetText() == draftBody,
    "Cancel did not restore the creation draft")
assert(Status() == draftStatus, "Cancel did not restore the prior status")
assert(picker:IsShown() and not saveButton:IsShown() and not cancelButton:IsShown()
    and m_utilsMacroBuilderAddAccount:IsShown() and m_utilsMacroBuilderAddCharacter:IsShown(),
    "Cancel did not return to creation controls")
assert(test.writes() == selectWrites and test.edits() == selectEdits and test.pickups() == selectPickups,
    "Selecting or cancelling edited a macro")
PickerEntry("Character 1: Dup").callback()
assert(name:GetText() == "Dup" and body:GetText() == "/dup-character")
assert(Status():find("Editing Character macro.", 1, true), "Character scope was not shown")
cancelButton.scripts.OnClick()

-- FR-03: save in place, no-op, rename reorder, synchronous event, full lists.
Slots({ { name = "Body", body = "/old", icon = 100004 } }, {})
local saveDraftName, saveDraftBody = name:GetText(), body:GetText()
PickerEntry("Account 1: Body").callback()
SetBody("/new")
local bodyWrites, bodyPickups, bodyEdits = test.writes(), test.pickups(), test.edits()
saveButton.scripts.OnClick()
assert(test.edits() == bodyEdits + 1, "Body save did not write exactly once")
local edit = test.edit()
assert(edit.index == 1 and edit.name == nil and edit.icon == nil and edit.body == "/new",
    "Body save did not pass nil for unchanged fields")
assert(test.account()[1].body == "/new" and test.account()[1].icon == 100004,
    "Body save changed the icon or did not update the body")
assert(#test.account() == 1 and #test.character() == 0, "Body save changed the slot count")
assert(test.writes() == bodyWrites and test.pickups() == bodyPickups,
    "Body save created or picked up a macro")
assert(Status() == "Saved changes to Body.", "Body save did not report its result")
assert(name:GetText() == saveDraftName and body:GetText() == saveDraftBody,
    "A successful save did not restore the creation draft")
assert(picker:IsShown() and not saveButton:IsShown() and not cancelButton:IsShown(),
    "A successful save did not return to creation mode")
PickerEntry("Account 1: Body").callback()
local noopEdits = test.edits()
saveButton.scripts.OnClick()
assert(test.edits() == noopEdits, "No-op save called EditMacro")
assert(Status() == "No changes to save.")

Slots({
    { name = "Zulu", body = "/z", icon = 100004 },
    { name = "Alpha", body = "/a" },
    { name = "Bravo", body = "/b" },
}, {})
test.setReorderEdits(true)
PickerEntry("Account 3: Bravo").callback()
name:SetText("Aardvark")
saveButton.scripts.OnClick()
test.setReorderEdits(false)
assert(Status() == "Saved changes to Aardvark.", "Reorder rename was not verified")
edit = test.edit()
assert(edit.index == 3 and edit.name == "Aardvark" and edit.icon == nil and edit.body == nil,
    "Rename did not pass the old index and nil for unchanged fields")
assert(test.account()[1].name == "Aardvark" and test.account()[1].body == "/b")
assert(select(2, GetMacroInfo(1)) == 134400, "Rename changed the icon")
root = PickerEntries()
assert(root.entries[1].text == RowLabel(134400, "Account 1: Aardvark")
    and root.entries[2].text == RowLabel(134400, "Account 2: Alpha"),
    "Reopening the picker did not show the renamed ordering")

Slots({ { name = "Sync", body = "/sync" } }, {})
PickerEntry("Account 1: Sync").callback()
SetBody("/synced")
local syncEdits = test.edits()
test.setSynchronousEvent(true)
saveButton.scripts.OnClick()
test.setSynchronousEvent(false)
assert(test.edits() == syncEdits + 1)
assert(Status() == "Saved changes to Sync.", "A synchronous macro event invalidated its own save")
assert(test.account()[1].body == "/synced")

Slots({
    { name = "One", body = "/1" }, { name = "Two", body = "/2" },
    { name = "Three", body = "/3" }, { name = "Four", body = "/4" },
}, { { name = "Five", body = "/5" }, { name = "Six", body = "/6" } })
PickerEntry("Character 2: Six").callback()
SetBody("/six")
saveButton.scripts.OnClick()
assert(Status() == "Saved changes to Six." and test.character()[2].body == "/six")
assert(test.account()[1].body == "/1", "A full-list edit changed the other scope")
assert(#test.account() == 4 and #test.character() == 2, "An edit changed the slot count")

-- FR-04: validation and state blocks keep the draft and issue no write.
Slots({ { name = "State", body = "/state" } }, {})
PickerEntry("Account 1: State").callback()
SetBody("/blocked")
local stateEdits = test.edits()
assert(addon:DisableModule(mod))
saveButton.scripts.OnClick()
assert(Status():find("Enable m_macro first.", 1, true))
assert(saveButton:IsShown() and saveButton:IsEnabled(), "Blocked save left edit mode")
assert(body:GetText() == "/blocked" and test.edits() == stateEdits,
    "Disabled save lost the draft or wrote")
assert(addon:EnableModule(mod))
cancelButton.scripts.OnClick()

Slots({ { name = "Combat", body = "/combat" } }, {})
PickerEntry("Account 1: Combat").callback()
SetBody("/after")
test.combat(true)
saveButton.scripts.OnClick()
assert(Status():find("Cannot edit macros in combat. Try again afterward.", 1, true))
assert(body:GetText() == "/after" and saveButton:IsEnabled(), "Combat save lost the draft")
local combatEdits = test.edits()
test.combat(false)
saveButton.scripts.OnClick()
assert(Status() == "Saved changes to Combat." and test.edits() == combatEdits + 1,
    "Retry after combat did not save without an intervening event")

Slots({ { name = "Name", body = "/n" } }, {})
PickerEntry("Account 1: Name").callback()
name:SetText(string.rep("n", 16))
saveButton.scripts.OnClick()
assert(Status() == "Saved changes to " .. string.rep("n", 16) .. ".")

Slots({ { name = "Name", body = "/n" } }, {})
PickerEntry("Account 1: Name").callback()
name:SetText(string.rep("n", 17))
local longNameEdits = test.edits()
saveButton.scripts.OnClick()
assert(Status():find("Macro names must contain 1-16 characters and no line breaks.", 1, true))
assert(name:GetText() == string.rep("n", 17) and test.edits() == longNameEdits,
    "Long name lost the draft or wrote")
cancelButton.scripts.OnClick()

Slots({ { name = "Name", body = "/n" } }, {})
PickerEntry("Account 1: Name").callback()
name:SetText("Line\nBreak")
local controlEdits = test.edits()
saveButton.scripts.OnClick()
assert(Status():find("Macro names must contain 1-16 characters and no line breaks.", 1, true))
assert(name:GetText() == "Line\nBreak" and test.edits() == controlEdits)
cancelButton.scripts.OnClick()

Slots({ { name = "Body", body = "/b" } }, {})
PickerEntry("Account 1: Body").callback()
SetBody(string.rep("x", 255))
saveButton.scripts.OnClick()
assert(Status() == "Saved changes to Body.")
assert(test.account()[1].body == string.rep("x", 255))

Slots({ { name = "Body", body = "/b" } }, {})
PickerEntry("Account 1: Body").callback()
local utf8Max = string.rep("é", 127) .. "x"
assert(#utf8Max == 255)
SetBody(utf8Max)
saveButton.scripts.OnClick()
assert(Status() == "Saved changes to Body.")
assert(test.account()[1].body == utf8Max)

Slots({ { name = "Body", body = "/b" } }, {})
PickerEntry("Account 1: Body").callback()
SetBody(string.rep("x", 256))
local longBodyEdits = test.edits()
saveButton.scripts.OnClick()
assert(Status():find("Macro bodies cannot exceed 255 bytes.", 1, true))
assert(body:GetText() == string.rep("x", 256) and test.edits() == longBodyEdits,
    "Long body lost the draft or wrote")
cancelButton.scripts.OnClick()

Slots({ { name = "Body", body = "/b" } }, {})
PickerEntry("Account 1: Body").callback()
SetBody(string.rep("é", 128))
local utf8Edits = test.edits()
saveButton.scripts.OnClick()
assert(Status():find("Macro bodies cannot exceed 255 bytes.", 1, true))
assert(body:GetText() == string.rep("é", 128) and test.edits() == utf8Edits)
cancelButton.scripts.OnClick()

Slots({ { name = "Body", body = "/b" } }, {})
PickerEntry("Account 1: Body").callback()
SetBody(" \n ")
saveButton.scripts.OnClick()
assert(Status():find("Enter a macro body.", 1, true))
assert(body:GetText() == " \n ")
cancelButton.scripts.OnClick()

Slots({ { name = "Blank", body = "" } }, {})
PickerEntry("Account 1: Blank").callback()
name:SetText("Blank renamed")
saveButton.scripts.OnClick()
assert(Status() == "Saved changes to Blank renamed.")
edit = test.edit()
assert(edit.name == "Blank renamed" and edit.body == nil, "Unchanged blank body blocked a rename")
assert(test.account()[1].body == "")

Slots({ { name = "Alpha", body = "/a" }, { name = "Bravo", body = "/b" } }, {})
PickerEntry("Account 2: Bravo").callback()
name:SetText("Alpha")
local collisionEdits = test.edits()
saveButton.scripts.OnClick()
assert(Status():find("Alpha already exists in account macros.", 1, true))
assert(name:GetText() == "Alpha" and test.edits() == collisionEdits)
cancelButton.scripts.OnClick()

Slots({ { name = "Dup", body = "/one" }, { name = "Dup", body = "/two" } }, {})
PickerEntry("Account 2: Dup").callback()
SetBody("/three")
saveButton.scripts.OnClick()
assert(Status() == "Saved changes to Dup.")
assert(test.account()[1].body == "/one" and test.account()[2].body == "/three",
    "Body edit of preexisting duplicates changed the wrong slot")

Slots({ { name = "Sit", body = "/sit" } }, { { name = "Stand", body = "/stand" } })
PickerEntry("Character 1: Stand").callback()
name:SetText("Sit")
saveButton.scripts.OnClick()
assert(Status() == "Saved changes to Sit.")
assert(test.character()[1].name == "Sit" and test.account()[1].name == "Sit",
    "Cross-scope name reuse was rejected")

-- FR-05: an event invalidates open and selected lists; tuple mismatches are stale.
Slots({ { name = "Live", body = "/live" } }, {})
name:SetText("Keep draft")
SetBody("/keep")
local keepName, keepBody = name:GetText(), body:GetText()
local liveRoot = PickerEntries()
local liveEdits = test.edits()
test.fire("UPDATE_MACROS")
liveRoot.entries[1].callback()
assert(Status():find("Macro list changed. Reopen Edit Existing.", 1, true))
assert(name:GetText() == keepName and body:GetText() == keepBody,
    "Stale picker click changed the creation draft")
assert(picker:IsShown() and test.edits() == liveEdits)

PickerEntry("Account 1: Live").callback()
assert(saveButton:IsEnabled())
test.fire("UPDATE_MACROS")
assert(saveButton:IsShown() and not saveButton:IsEnabled() and cancelButton:IsShown(),
    "A macro event did not disable the selected edit")
assert(Status():find("Macro changed. Cancel and select it again.", 1, true))
assert(name:GetText() == "Live" and body:GetText() == "/live", "Stale edit lost its draft")
local staleEdits = test.edits()
saveButton.scripts.OnClick()
assert(test.edits() == staleEdits, "A stale save wrote a macro")
cancelButton.scripts.OnClick()
PickerEntry("Account 1: Live").callback()
SetBody("/fresh")
saveButton.scripts.OnClick()
assert(Status() == "Saved changes to Live." and test.account()[1].body == "/fresh",
    "A fresh selection after an event could not save")

for _, mismatch in ipairs({ "missing", "name", "icon", "body" }) do
    Slots({ { name = "Mut", body = "/m", icon = 100004 } }, {})
    PickerEntry("Account 1: Mut").callback()
    SetBody("/new")
    local mismatchEdits = test.edits()
    if mismatch == "missing" then
        test.account()[1] = nil
    elseif mismatch == "name" then
        test.account()[1].name = "Other"
    elseif mismatch == "icon" then
        test.account()[1].icon = 100005
    else
        test.account()[1].body = "/other"
    end
    saveButton.scripts.OnClick()
    assert(Status():find("Macro changed. Cancel and select it again.", 1, true),
        mismatch .. " mismatch was not stale")
    assert(not saveButton:IsEnabled() and body:GetText() == "/new"
        and test.edits() == mismatchEdits, mismatch .. " mismatch lost the draft or wrote")
    cancelButton.scripts.OnClick()
end
Slots({ { name = "Fresh", body = "/fresh" } }, {})
PickerEntry("Account 1: Fresh").callback()
SetBody("/fresh2")
saveButton.scripts.OnClick()
assert(Status() == "Saved changes to Fresh.", "Fresh selection after a stale edit could not save")

-- FR-06: managed notice, rename-only, same-kind refresh, and marker removal.
local managedConsumable = "#showtooltip\n# m_utils:BestFood\n/stopmacro"
local managedEquipment = '#showtooltip\n# m_utils:Best2Hand\n/run m_utils:GetModule("m_macro"):EquipBest("Best2Hand")'
Slots({ { name = "Gear", body = managedEquipment, icon = 100004 } }, {})
PickerEntry("Account 1: Gear").callback()
assert(Status():find("Editing Account macro. Managed macro: its body updates automatically.", 1, true),
    "Equipment managed notice is missing")
cancelButton.scripts.OnClick()

Slots({ { name = "Food", body = managedConsumable, icon = 100004 } }, {})
PickerEntry("Account 1: Food").callback()
assert(Status():find("Editing Account macro. Managed macro: its body updates automatically.", 1, true),
    "Managed macro notice is missing")
name:SetText("Food renamed")
saveButton.scripts.OnClick()
assert(Status() == "Saved changes to Food renamed.")
assert(test.account()[1].body == managedConsumable)

Slots({ { name = "Food", body = managedConsumable } }, {})
PickerEntry("Account 1: Food").callback()
name:SetText("Food refreshed")
test.setManagedRefresh(true)
saveButton.scripts.OnClick()
test.setManagedRefresh(false)
assert(Status() == "Saved changes to Food refreshed.", "A same-kind managed refresh was rejected")
assert(test.account()[1].body == managedConsumable .. "\n")

Slots({ { name = "Food", body = managedConsumable } }, {})
PickerEntry("Account 1: Food").callback()
SetBody("#showtooltip\n# m_utils:BestDrink\n/stopmacro")
local managedEdits = test.edits()
saveButton.scripts.OnClick()
local managedStatus = Status()
assert(managedStatus:find("Remove the # m_utils: marker before saving a custom body.", 1, true))
assert(managedStatus:find("Managed macro: its body updates automatically.", 1, true),
    "Validation status hid the managed notice")
assert(body:GetText():find("BestDrink", 1, true) and test.edits() == managedEdits,
    "Managed body rejection lost the draft or wrote")
cancelButton.scripts.OnClick()

Slots({ { name = "Plain", body = "/plain" } }, {})
PickerEntry("Account 1: Plain").callback()
SetBody(managedEquipment)
saveButton.scripts.OnClick()
assert(Status():find("Remove the # m_utils: marker before saving a custom body.", 1, true))
cancelButton.scripts.OnClick()

Slots({ { name = "Food", body = managedConsumable } }, {})
PickerEntry("Account 1: Food").callback()
SetBody("#showtooltip\n/stopmacro")
saveButton.scripts.OnClick()
assert(Status() == "Saved changes to Food.")
assert(test.account()[1].body == "#showtooltip\n/stopmacro")
PickerEntry("Account 1: Food").callback()
assert(not Status():find("Managed macro:", 1, true), "An unmanaged body was still labelled managed")
cancelButton.scripts.OnClick()

Slots({ { name = "Look", body = "#showtooltip\n# m_utils:BestFood\n/use item:notanumber" } }, {})
PickerEntry("Account 1: Look").callback()
assert(not Status():find("Managed macro:", 1, true), "An unmanaged lookalike was labelled managed")
cancelButton.scripts.OnClick()

-- FR-07: uncertain writes keep the draft, require reselection, and never retry.
for _, failure in ipairs({ "error", "nil", "zero", "wrongscope", "mismatch" }) do
    Slots({ { name = "Risk", body = "/risk", icon = 100004 } }, {})
    PickerEntry("Account 1: Risk").callback()
    SetBody("/risky")
    test.setEditFailure(failure)
    local riskEdits = test.edits()
    saveButton.scripts.OnClick()
    test.setEditFailure(nil)
    assert(test.edits() == riskEdits + 1, failure .. " did not attempt exactly one write")
    assert(Status():find(
        "Could not verify the save. Changes may have applied. Cancel and select the macro again.", 1, true),
        failure .. " did not report an uncertain save")
    assert(saveButton:IsShown() and not saveButton:IsEnabled() and cancelButton:IsShown(),
        failure .. " did not leave the selection stale")
    assert(body:GetText() == "/risky", failure .. " lost the draft")
    local retryEdits = test.edits()
    saveButton.scripts.OnClick()
    assert(test.edits() == retryEdits, failure .. " retried a stale write")
    cancelButton.scripts.OnClick()
end
Slots({ { name = "Risk", body = "/risk" } }, {})
PickerEntry("Account 1: Risk").callback()
SetBody("/risky")
saveButton.scripts.OnClick()
assert(Status() == "Saved changes to Risk.",
    "A fresh selection after an uncertain save could not write")

-- FR-08: the grid picker mirrors the menu, in occupied slot order, and shares
-- the same stale checks without writing macros.
local gridToggle = assert(_G.m_utilsMacroBuilderGridToggle, "Grid toggle is missing")
assert(type(gridToggle.scripts.OnClick) == "function", "Grid toggle has no click handler")
assert(not _G.m_utilsMacroBuilderGrid or not _G.m_utilsMacroBuilderGrid:IsShown(),
    "Macro grid was visible before it was opened")
gridToggle.scripts.OnClick(gridToggle)
local grid = assert(_G.m_utilsMacroBuilderGrid, "Grid frame is missing")
assert(grid:IsShown(), "Grid toggle did not open the grid")
gridToggle.scripts.OnClick(gridToggle)
assert(not grid:IsShown(), "Grid toggle did not close the grid")

local function GridSlot(index) return _G["m_utilsMacroBuilderGridSlot" .. index] end
local function GridAncestor(frame, ancestor)
    local parent = frame.parent
    while parent do
        if parent == ancestor then return true end
        parent = parent.parent
    end
    return false
end
local function GridScrollFrame(gridFrame)
    if gridFrame.template == "UIPanelScrollFrameTemplate" or gridFrame.child then return gridFrame end
    for _, frame in ipairs(test.frames()) do
        if (frame.template == "UIPanelScrollFrameTemplate" or frame.child) and GridAncestor(frame, gridFrame) then
            return frame
        end
    end
end
local function GridSlotActive(button)
    if not button:IsShown() then return false end
    if button.icon and button.icon.textureID ~= nil then return true end
    return button.macroLabel ~= nil or button.label ~= nil or button.text ~= nil
        or button.tooltipText ~= nil
end
local function ActiveGridSlots()
    local slots = {}
    for index = 1, 200 do
        local button = GridSlot(index)
        if not button then break end
        if GridSlotActive(button) then slots[#slots + 1] = button end
    end
    return slots
end
local function GridLabel(button)
    if type(button.macroLabel) == "string" then return button.macroLabel end
    if button.macroLabel and button.macroLabel.GetText then return button.macroLabel:GetText() end
    if type(button.label) == "string" then return button.label end
    if button.label and button.label.GetText then return button.label:GetText() end
    if type(button.text) == "string" then return button.text end
    if type(button.tooltipText) == "string" then return button.tooltipText end
    assert(button.scripts and button.scripts.OnEnter, "Grid slot has no tooltip label")
    local lines = {}
    local oldTooltip = GameTooltip or {}
    local fakeTooltip = {}
    for key, value in pairs(oldTooltip) do fakeTooltip[key] = value end
    fakeTooltip.SetOwner = function() end
    fakeTooltip.Show = function() end
    fakeTooltip.Hide = function() end
    fakeTooltip.ClearLines = function() end
    fakeTooltip.SetText = function(_, text) lines[#lines + 1] = text end
    fakeTooltip.AddLine = function(_, text) lines[#lines + 1] = text end
    GameTooltip = fakeTooltip
    local ok, err = pcall(button.scripts.OnEnter, button)
    GameTooltip = oldTooltip
    assert(ok, err)
    return lines[1]
end

Slots({
    { name = "Alpha", body = "/alpha", icon = 100004 },
    nil,
    { name = "Dup", body = "/dup-account", icon = 100005 },
}, {
    { name = "Dup", body = "/dup-character", icon = 100006 },
    { name = "Beta", body = "/beta" },
})
name:SetText("Grid draft")
SetBody("/grid draft")
local gridDraftName, gridDraftBody = name:GetText(), body:GetText()
local gridWrites, gridPickups, gridEdits = test.writes(), test.pickups(), test.edits()
gridToggle.scripts.OnClick(gridToggle)
assert(grid:IsShown(), "Grid toggle did not reopen the grid")
local gridScroll = assert(GridScrollFrame(grid), "Grid is not scrollable")
local gridSlots = ActiveGridSlots()
assert(#gridSlots == 4, "Grid did not list only occupied slots")
assert(gridSlots[1].icon and gridSlots[1].icon.textureID == 100004,
    "Grid slot 1 did not use the macro icon")
assert(gridSlots[2].icon and gridSlots[2].icon.textureID == 100005,
    "Grid slot 2 did not use the macro icon")
assert(gridSlots[3].icon and gridSlots[3].icon.textureID == 100006,
    "Grid slot 3 did not use the macro icon")
assert(gridSlots[4].icon and gridSlots[4].icon.textureID == 134400,
    "A nil grid icon did not use the default icon")
for index, expected in ipairs({ "Alpha", "Dup", "Dup", "Beta" }) do
    local label = gridSlots[index].nameLabel
    assert(label and label:GetText() == expected, "Grid icon name is missing or incorrect")
    assert(label:GetWidth() <= gridSlots[index]:GetWidth(), "Grid icon name exceeds its icon")
end
assert(GridLabel(gridSlots[1]) == "Account 1: Alpha", "Grid slot 1 lost its scope or name")
assert(GridLabel(gridSlots[2]) == "Account 3: Dup", "Grid slot 2 included a hole or lost its scope")
assert(GridLabel(gridSlots[3]) == "Character 1: Dup", "Grid slot 3 lost its scope or name")
assert(GridLabel(gridSlots[4]) == "Character 2: Beta", "Grid slot 4 lost its scope or name")
for _, slot in ipairs(gridSlots) do
    assert(GridAncestor(slot, gridScroll), "Grid slot is outside the scroll frame")
end
assert(test.writes() == gridWrites and test.pickups() == gridPickups and test.edits() == gridEdits,
    "Opening the grid changed macros")

-- The same name in both scopes stays two distinct grid entries.
local gridClick = gridSlots[3].scripts.OnClick
gridClick(gridSlots[3])
assert(not grid:IsShown(), "Grid stayed open after a selection")
assert(name:GetText() == "Dup" and body:GetText() == "/dup-character",
    "Grid selected the wrong duplicate")
assert(Status():find("Editing Character macro.", 1, true), "Grid selection lost its character scope")
assert(saveButton:IsShown() and not picker:IsShown(), "Grid selection did not enter edit mode")
assert(test.writes() == gridWrites and test.pickups() == gridPickups and test.edits() == gridEdits,
    "Grid selection changed macros")
gridToggle.scripts.OnClick(gridToggle)
assert(not grid:IsShown(), "Grid opened while editing a macro")
cancelButton.scripts.OnClick()
assert(name:GetText() == gridDraftName and body:GetText() == gridDraftBody,
    "Grid selection lost the creation draft")

gridToggle.scripts.OnClick(gridToggle)
gridSlots = ActiveGridSlots()
assert(#gridSlots == 4, "Reopening the grid lost its occupied slots")
local accountClick = gridSlots[2].scripts.OnClick
accountClick(gridSlots[2])
assert(name:GetText() == "Dup" and body:GetText() == "/dup-account",
    "Grid did not select the account duplicate")
assert(Status():find("Editing Account macro.", 1, true), "Grid selection lost its account scope")
cancelButton.scripts.OnClick()

-- An event after opening makes every grid callback stale, like the menu.
gridToggle.scripts.OnClick(gridToggle)
gridSlots = ActiveGridSlots()
local staleSlot = assert(gridSlots[1], "Grid slot disappeared")
local staleClick = staleSlot.scripts.OnClick
name:SetText("Keep grid draft")
SetBody("/keep grid")
local keepGridName, keepGridBody = name:GetText(), body:GetText()
local staleWrites, stalePickups, staleEdits = test.writes(), test.pickups(), test.edits()
test.fire("UPDATE_MACROS")
staleClick(staleSlot)
assert(Status():find("Macro list changed. Reopen Edit Existing.", 1, true),
    "A stale grid click did not report the changed list")
assert(name:GetText() == keepGridName and body:GetText() == keepGridBody,
    "A stale grid click changed the creation draft")
assert(test.writes() == staleWrites and test.pickups() == stalePickups and test.edits() == staleEdits,
    "A stale grid click changed macros")
assert(not saveButton:IsShown() and not cancelButton:IsShown(),
    "A stale grid click entered edit mode")
if grid:IsShown() then gridToggle.scripts.OnClick(gridToggle) end

-- A live tuple change without an event is stale for the grid too.
gridToggle.scripts.OnClick(gridToggle)
gridSlots = ActiveGridSlots()
local changedSlot = assert(gridSlots[1], "Grid slot disappeared")
local changedClick = changedSlot.scripts.OnClick
test.account()[1].body = "/changed"
changedClick(changedSlot)
assert(Status():find("Macro list changed. Reopen Edit Existing.", 1, true),
    "A changed grid slot did not report the changed list")
assert(name:GetText() == keepGridName and body:GetText() == keepGridBody,
    "A changed grid slot changed the creation draft")
assert(test.edits() == staleEdits, "A changed grid slot wrote a macro")
if grid:IsShown() then gridToggle.scripts.OnClick(gridToggle) end

Slots({ { name = "LongMacroName", body = "/new" } }, {})
gridToggle.scripts.OnClick(gridToggle)
assert(gridSlots[1].nameLabel:GetText() == "LongMacroName", "Reused grid icon retained its old name")
assert(gridSlots[1].nameLabel:GetWidth() < gridSlots[1]:GetWidth(), "Long name is not constrained")
gridToggle.scripts.OnClick(gridToggle)

-- Caret insertion: losing body focus to a hovered category dropdown saves the
-- caret, and selecting a block inserts there instead of appending. The mock
-- exposes focus and caret through HasFocus/GetCursorPosition, and ClearFocus
-- fires OnEditFocusLost before the menu is generated or an entry is clicked.
-- Insertion is the existing block formatting applied to the text before the
-- caret, followed by the untouched suffix; the formatting's trailing space
-- stays part of the inserted text and the caret sits right after it. The byte
-- limit still refuses rather than truncating.
local function MenuRoot()
    local root = { entries = {} }
    function root:SetScrollMode(extent) self.scrollExtent = extent end
    function root:CreateButton(text, callback)
        local entry = { text = text, callback = callback }
        function entry:SetTooltip(tooltip) self.tooltip = tooltip end
        self.entries[#self.entries + 1] = entry
        return entry
    end
    return root
end
local categoryOf = {}
body:ClearFocus()
for index, dropdown in ipairs(dropdowns) do
    local entries = MenuRoot()
    dropdown.menuGenerator(dropdown, entries)
    for _, entry in ipairs(entries.entries) do categoryOf[entry.text] = index end
end
local function OpenCategory(block, loseFocus)
    local index = assert(categoryOf[block], "Missing building block: " .. block)
    local dropdown = dropdowns[index]
    if loseFocus then
        dropdown.mouseOver = true -- The hovered dropdown captures the caret on focus loss.
        body:ClearFocus()
    end
    local root = MenuRoot()
    dropdown.menuGenerator(dropdown, root)
    dropdown.mouseOver = false
    for _, entry in ipairs(root.entries) do
        if entry.text == block then return entry.callback end
    end
    error("Missing building block: " .. block)
end
local function CaretAt(position)
    body.cursorPosition = position
    body:SetFocus()
end
local function InsertAt(block, position)
    CaretAt(position)
    OpenCategory(block, true)()
end

-- Regression: the caret is captured when focus is lost to the hovered
-- dropdown, not when the menu is generated or an entry is clicked. Generate
-- the menu while the body is unfocused and use the entry from that saved caret.
SetBody("/cast Holy Light")
CaretAt(6)
local savedDropdown = assert(dropdowns[assert(categoryOf["[help]"], "Missing condition category")])
savedDropdown.mouseOver = true
body:ClearFocus()
local savedMenu = MenuRoot()
savedDropdown.menuGenerator(savedDropdown, savedMenu)
savedDropdown.mouseOver = false
assert(not body.focused, "The simulated menu did not take focus away before generation")
assert(body:GetText() == "/cast Holy Light", "Generating the menu edited the body")
local savedEntry
for _, entry in ipairs(savedMenu.entries) do
    if entry.text == "[help]" then savedEntry = entry end
end
assert(savedEntry, "Condition entry is missing from the saved menu")
savedEntry.callback()
assert(body:GetText() == "/cast [help] Holy Light",
    "The caret saved when focus was lost was not used for insertion")
assert(body.cursorPosition == #"/cast [help] " and body.focused,
    "Insertion at the saved caret did not move focus after the inserted text")

-- Conditions still combine with the adjacent group, and the text after the
-- caret survives unchanged.
SetBody("/cast [help] Holy Light")
InsertAt("[harm]", 13)
assert(body:GetText() == "/cast [help,harm] Holy Light",
    "A condition selected at the caret did not combine with the existing group")
assert(body.cursorPosition == #"/cast [help,harm] " and body.focused,
    "The caret did not follow the inserted condition")
assert(counter.text == "28/255 bytes", "Caret insertion did not refresh the byte counter")

-- Commands still begin their own line even in the middle of a draft.
SetBody("/cast Seal of Righteousness\n/cast Judgement")
InsertAt("/startattack", 27)
assert(body:GetText() == "/cast Seal of Righteousness\n/startattack \n/cast Judgement",
    "A command selected at the caret did not start its own line")
assert(body.cursorPosition == #"/cast Seal of Righteousness\n/startattack " and body.focused)

-- Sequence syntax stays inline, and a caret at the end still behaves like append.
SetBody("/castsequence [combat] ")
InsertAt("reset=5", 23)
assert(body:GetText() == "/castsequence [combat] reset=5 ", "End-of-draft insertion did not append")
assert(body.cursorPosition == #"/castsequence [combat] reset=5 " and body.focused)

-- Inline syntax keeps the suffix byte-for-byte: "!" abuts the following spell
-- and "[]" forms a fallback group before it.
SetBody("/cast Holy Light")
InsertAt("!", 6)
assert(body:GetText() == "/cast !Holy Light", "The toggle prefix was not inserted inline")
assert(body.cursorPosition == #"/cast !" and body.focused)
SetBody("/cast [help] Holy Light")
InsertAt("[]", 13)
assert(body:GetText() == "/cast [help] [] Holy Light", "The fallback group was not inserted inline")
assert(body.cursorPosition == #"/cast [help] [] " and body.focused)

-- The caret is a byte offset, so it can fall after a multi-byte character.
SetBody("/cast é\n/cast Holy Light")
InsertAt("/use", 8)
assert(body:GetText() == "/cast é\n/use \n/cast Holy Light",
    "Caret slicing treated the cursor as characters instead of bytes")
assert(body.cursorPosition == #"/cast é\n/use " and body.focused)
assert(counter.text == #body:GetText() .. "/255 bytes", "UTF-8 insertion miscounted bytes")

-- Opening a category menu takes focus away before the menu is generated and
-- before an entry is clicked; the caret saved at menu opening still wins.
SetBody("/cast A\n/cast B")
CaretAt(7)
local lostFocus = OpenCategory("[help]", true)
assert(not body.focused, "The simulated menu did not take focus away")
assert(body:GetText() == "/cast A\n/cast B", "Opening a category menu edited the body")
lostFocus()
assert(body:GetText() == "/cast A [help] \n/cast B",
    "Losing focus while the menu opened lost the saved caret")
assert(body.cursorPosition == #"/cast A [help] " and body.focused, "Insertion did not focus the caret")

-- A menu opened without focus appends at the end, even if the body gains focus
-- before the entry is clicked.
SetBody("/cast A\n/cast B")
body.cursorPosition = 3
body:ClearFocus()
local noCaret = OpenCategory("[help]", false)
body:SetFocus()
noCaret()
assert(body:GetText() == "/cast A\n/cast B [help] ",
    "A menu opened without focus did not keep the append behavior")
assert(body.cursorPosition == #"/cast A\n/cast B [help] " and body.focused)

-- Regression: reproduce the client's real ordering. Hovering the "Attacking
-- and targeting" dropdown while the body has keyboard focus, then losing that
-- focus (ClearFocus fires OnEditFocusLost), happens BEFORE the menu generator
-- runs. The caret saved when focus was lost must win, so /startattack lands
-- where the caret was instead of appending at the end.
local function OpenCategoryInClientOrder(block, hovered, loseFocus)
    local index = assert(categoryOf[block], "Missing building block: " .. block)
    local dropdown = dropdowns[index]
    for _, other in ipairs(dropdowns) do other.mouseOver = (other == dropdown) and hovered == true end
    if loseFocus then body:ClearFocus() end -- ClearFocus fires OnEditFocusLost.
    local root = MenuRoot()
    dropdown.menuGenerator(dropdown, root)
    for _, other in ipairs(dropdowns) do other.mouseOver = false end
    for _, entry in ipairs(root.entries) do
        if entry.text == block then return entry.callback end
    end
    error("Missing building block: " .. block)
end

SetBody("/cast Seal of Righteousness\n/cast Judgement")
CaretAt(27)
local clientOrder = OpenCategoryInClientOrder("/startattack", true, true)
assert(not body.focused, "The hovered dropdown did not take focus away before generation")
clientOrder()
assert(body:GetText() == "/cast Seal of Righteousness\n/startattack \n/cast Judgement",
    "Losing focus to the hovered dropdown lost the saved caret")
assert(body.cursorPosition == #"/cast Seal of Righteousness\n/startattack " and body.focused,
    "Insertion at the focus-loss caret did not move focus")

-- Losing focus somewhere else first must not leave a stale caret: a category
-- menu opened afterwards still appends at the end.
SetBody("/cast A\n/cast B")
body.cursorPosition = 3
for _, dropdown in ipairs(dropdowns) do dropdown.mouseOver = false end
body:ClearFocus() -- Focus went elsewhere, not to a category dropdown.
local noStaleCaret = OpenCategoryInClientOrder("[help]", false, false)
body:SetFocus()
noStaleCaret()
assert(body:GetText() == "/cast A\n/cast B [help] ",
    "A menu opened after focus was lost elsewhere reused a stale caret")
assert(body.cursorPosition == #"/cast A\n/cast B [help] " and body.focused)

-- Edit mode inserts into the selected macro body without touching the draft.
name:SetText("Caret draft")
SetBody("/draft")
Slots({ { name = "Caret", body = "/cast [help] Holy Light" } }, {})
PickerEntry("Account 1: Caret").callback()
assert(body:GetText() == "/cast [help] Holy Light")
InsertAt("[harm]", 13)
assert(body:GetText() == "/cast [help,harm] Holy Light", "Edit mode did not insert at the caret")
assert(body.cursorPosition == #"/cast [help,harm] " and body.focused)
assert(counter.text == "28/255 bytes", "Edit-mode insertion did not refresh the byte counter")
cancelButton.scripts.OnClick()
assert(name:GetText() == "Caret draft" and body:GetText() == "/draft",
    "An edit-mode insertion leaked into the creation draft")
assert(counter.text == "6/255 bytes")

-- The 255-byte limit is measured on the whole result, not just the inserted
-- text, so an overflowing insertion leaves the draft and caret untouched.
SetBody(string.rep("x", 250))
CaretAt(125)
local tooLong = OpenCategory("[help]", true)
tooLong()
assert(body:GetText() == string.rep("x", 250), "An overflowing insertion truncated the draft")
assert(counter.text == "250/255 bytes")
assert(Status():find("255 bytes", 1, true), "An overflowing insertion did not explain the byte limit")
SetBody(string.rep("é", 127) .. "x")
CaretAt(2)
local tooLongUtf8 = OpenCategory(",", true)
tooLongUtf8()
assert(body:GetText() == string.rep("é", 127) .. "x",
    "An overflowing UTF-8 insertion truncated the draft")
assert(counter.text == "255/255 bytes")
assert(Status():find("255 bytes", 1, true), "An overflowing UTF-8 insertion did not explain the byte limit")
body:ClearFocus()

-- FR-09: dragging a grid icon puts the captured macro slot on the cursor.
-- Dragging is a pickup only: it must not enter edit mode, create, or edit, and
-- it must leave the creation draft untouched. The numeric slot captured when
-- the grid opened is used as-is, so account/character duplicates and holes stay
-- distinct. A drag is refused, with a status message, in combat, while the
-- module is disabled, or when the macro tuple or revision changed. A drag
-- delivered to a hidden grid or to an edit-mode callback is unreachable through
-- the normal UI and is ignored silently, so it never disturbs the active edit
-- status.
local function Drag(button) button.scripts.OnDragStart(button) end
local function Mentions(...)
    local text = Status():lower()
    for _, keyword in ipairs({ ... }) do
        if text:find(keyword:lower(), 1, true) then return true end
    end
    return false
end
local function DragsLeftButton(button)
    for _, value in ipairs(button.dragButtons or {}) do
        if value == "LeftButton" then return true end
    end
    return false
end
-- A failing drag must speak for itself, so give the status line a neutral
-- baseline first. Adding an unnamed draft is refused before any macro write.
local function ResetStatus()
    local currentName = name:GetText()
    name:SetText("")
    m_utilsMacroBuilderAddAccount.scripts.OnClick()
    name:SetText(currentName)
    assert(not Mentions("changed", "combat", "grid", "enable m_macro"),
        "Test setup did not reset the status line: " .. Status())
end
local function ReopenGrid()
    if grid:IsShown() then gridToggle.scripts.OnClick(gridToggle) end
    gridToggle.scripts.OnClick(gridToggle)
    assert(grid:IsShown(), "Grid toggle did not reopen the grid")
    return ActiveGridSlots()
end
local function AssertCreating()
    assert(picker:IsShown() and not saveButton:IsShown() and not cancelButton:IsShown()
        and m_utilsMacroBuilderAddAccount:IsShown() and m_utilsMacroBuilderAddCharacter:IsShown(),
        "Drag left the builder outside creation mode")
end
local function DragRefused(label, button, ...)
    local beforePickups, beforeWrites, beforeEdits = test.pickups(), test.writes(), test.edits()
    local draftName, draftBody = name:GetText(), body:GetText()
    Drag(button)
    assert(test.pickups() == beforePickups, label .. " picked up a macro")
    assert(test.writes() == beforeWrites and test.edits() == beforeEdits, label .. " changed macros")
    assert(name:GetText() == draftName and body:GetText() == draftBody, label .. " changed the draft")
    assert(Mentions(...), label .. " did not explain the refused pickup: " .. Status())
end
-- The normal UI cannot deliver these, so they are ignored without touching the
-- status line, which may be reporting an active edit.
local function DragIgnored(label, button)
    local beforePickups, beforeWrites, beforeEdits = test.pickups(), test.writes(), test.edits()
    local draftName, draftBody, beforeStatus = name:GetText(), body:GetText(), Status()
    Drag(button)
    assert(test.pickups() == beforePickups, label .. " picked up a macro")
    assert(test.writes() == beforeWrites and test.edits() == beforeEdits, label .. " changed macros")
    assert(name:GetText() == draftName and body:GetText() == draftBody, label .. " changed the draft")
    assert(Status() == beforeStatus, label .. " changed the status line: " .. Status())
end

Slots({
    { name = "Alpha", body = "/alpha", icon = 100004 },
    nil,
    { name = "Dup", body = "/dup-account", icon = 100005 },
}, {
    { name = "Dup", body = "/dup-character", icon = 100006 },
    { name = "Beta", body = "/beta" },
})
name:SetText("Drag draft")
SetBody("/drag draft")
local dragDraftName, dragDraftBody = name:GetText(), body:GetText()
local dragWrites, dragEdits = test.writes(), test.edits()
local dragSlots = ReopenGrid()
assert(#dragSlots == 4, "Drag grid did not list only the occupied slots")
for index, slot in ipairs(dragSlots) do
    assert(DragsLeftButton(slot), "Grid slot " .. index .. " does not accept a left-button drag")
    assert(type(slot.scripts.OnDragStart) == "function", "Grid slot " .. index .. " has no drag handler")
end
local dragPickups = test.pickups()
Drag(dragSlots[2])
assert(test.pickups() == dragPickups + 1, "Dragging a grid icon did not pick up a macro")
assert(test.picked() == 3, "Drag did not use the captured account slot: " .. tostring(test.picked()))
assert(grid:IsShown(), "Dragging closed the grid")
AssertCreating()
assert(name:GetText() == dragDraftName and body:GetText() == dragDraftBody,
    "Dragging changed the creation draft")
assert(test.writes() == dragWrites and test.edits() == dragEdits, "Dragging created or edited a macro")

Drag(dragSlots[3])
assert(test.pickups() == dragPickups + 2, "Dragging the character duplicate did not pick it up")
assert(test.picked() == MAX_ACCOUNT_MACROS + 1,
    "Drag did not use the captured character slot: " .. tostring(test.picked()))
AssertCreating()
assert(name:GetText() == dragDraftName and body:GetText() == dragDraftBody,
    "Dragging a character duplicate changed the creation draft")

-- Combat refuses the pickup, then a retry works without an intervening event.
test.combat(true)
DragRefused("A combat drag", dragSlots[1], "combat")
AssertCreating()
assert(grid:IsShown(), "A refused combat drag closed the grid")
test.combat(false)
Drag(dragSlots[1])
assert(test.pickups() == dragPickups + 3, "A retry after combat did not pick up a macro")
assert(test.picked() == 1, "A retry after combat picked up the wrong slot")
AssertCreating()

-- A disabled module refuses the pickup and reports how to enable it.
assert(addon:DisableModule(mod))
DragRefused("A disabled drag", dragSlots[4], "enable m_macro")
AssertCreating()
assert(addon:EnableModule(mod))
Drag(dragSlots[4])
assert(test.pickups() == dragPickups + 4, "A retry after enabling did not pick up a macro")
assert(test.picked() == MAX_ACCOUNT_MACROS + 2, "A retry after enabling picked up the wrong slot")
AssertCreating()

-- A macro event bumps the revision, so the captured grid is stale even though
-- it stays open in creation mode.
dragSlots = ReopenGrid()
local staleRevisionSlot = assert(dragSlots[1], "Grid slot disappeared")
local stalePickups = test.pickups()
ResetStatus()
test.fire("UPDATE_MACROS")
assert(grid:IsShown(), "A macro event closed the grid")
DragRefused("A stale drag after a macro event", staleRevisionSlot, "changed")
assert(test.pickups() == stalePickups)
AssertCreating()
assert(grid:IsShown(), "A stale drag closed the grid")

-- A live tuple change without an event is stale too, for every tuple field.
for _, mismatch in ipairs({ "missing", "name", "icon", "body" }) do
    Slots({ { name = "Drag", body = "/drag", icon = 100004 } }, {})
    local slots = ReopenGrid()
    local slot = assert(slots[1], "Grid slot disappeared")
    ResetStatus()
    if mismatch == "missing" then
        test.account()[1] = nil
    elseif mismatch == "name" then
        test.account()[1].name = "Other"
    elseif mismatch == "icon" then
        test.account()[1].icon = 100005
    else
        test.account()[1].body = "/other"
    end
    DragRefused(mismatch .. " drag", slot, "changed")
    AssertCreating()
    assert(grid:IsShown(), mismatch .. " drag closed the grid")
end

-- A drag delivered to a grid that is no longer open, or to a callback from an
-- edit-mode view, cannot happen through the normal UI, so it is ignored
-- silently and the edit status is left alone.
Slots({ { name = "Closed", body = "/closed" } }, {})
local closedSlots = ReopenGrid()
local closedSlot = assert(closedSlots[1], "Grid slot disappeared")
gridToggle.scripts.OnClick(gridToggle)
assert(not grid:IsShown(), "Grid toggle did not close the grid")
DragIgnored("A drag with the grid closed", closedSlot)
AssertCreating()

local editSlots = ReopenGrid()
local editSlot = assert(editSlots[1], "Grid slot disappeared")
editSlot.scripts.OnClick(editSlot)
assert(not grid:IsShown() and saveButton:IsShown(), "Grid selection did not enter edit mode")
local editName, editBody, editStatus = name:GetText(), body:GetText(), Status()
assert(editStatus:find("Slot 1.", 1, true), "Edit mode did not report the selected slot")
DragIgnored("A drag while editing", editSlot)
assert(Status() == editStatus, "A drag while editing disrupted the active edit status")
assert(saveButton:IsShown() and not picker:IsShown(), "A drag while editing left edit mode")
assert(name:GetText() == editName and body:GetText() == editBody,
    "A drag while editing changed the edit draft")
cancelButton.scripts.OnClick()
assert(name:GetText() == dragDraftName and body:GetText() == dragDraftBody,
    "Cancel after an ignored drag lost the creation draft")
AssertCreating()
assert(test.writes() == dragWrites and test.edits() == dragEdits,
    "Dragging created or edited a macro")
