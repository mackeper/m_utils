local test = ...
local mod, addon = test.mod, test.addon
local builder = m_utilsMacroBuilder
local body, name = m_utilsMacroBuilderBody, m_utilsMacroBuilderName
local predefinedTab, builderTab = m_utilsMacroPredefinedTab, m_utilsMacroBuilderTab
local blocks, dropdowns = {}, {}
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
    "/startattack", "/petattack", "/equip", "/equipslot", "[@target]", "[@mouseover]", "[help]", "[combat]" }) do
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
