local test = ...
local addon, frames = test.addon, test.frames

-- Every feature's settings fit the pane below the header without scrolling it.
for i, mod in ipairs(addon:GetModules()) do
    local page = _G["m_utilsConfigPage" .. i]
    assert(page.width == 748 and page.height + 76 <= m_utilsConfigScroll.height, mod.name .. " does not fit the pane")
end

local buffsPage = m_utilsConfigPage1
local buffList
for _, frame in ipairs(frames) do
    if frame.parent == buffsPage and frame.template == "UIPanelScrollFrameTemplate" then
        buffList = frame
    end
end
assert(buffList and buffList.width == buffsPage.width - 70 and buffList.height == buffsPage.height - 182,
    "Buff list retained its old dimensions")
assert(buffList.child.width == buffList.width)
assert(m_utilsBuffSizeSlider.point[2] + m_utilsBuffSizeSlider.width < m_utilsBuffWarningSlider.point[2]
    and m_utilsBuffWarningSlider.point[2] + m_utilsBuffWarningSlider.width < m_utilsBuffLockButton.point[2])
assert(m_utilsBuffLockButton.point[2] + m_utilsBuffLockButton.width == buffsPage.width - 24)
assert(m_utilsBuffGroupsButton.point[2] + m_utilsBuffGroupsButton.width == buffsPage.width - 24)
for _, frame in ipairs(frames) do
    if frame.parent == buffList.child and frame.label then
        assert(frame.label.width == buffList.width - 160)
        assert(frame.configureConditions.point[4] + frame.configureConditions.width < buffList.width)
    end
end

local group = m_utilsBuffGroupEditor
local host = addon.configDialogs
assert(group.parent == host and group.width == host.width and group.height == host.height)
assert(m_utilsBuffGroupTabsScroll.height == group.height - 108)
assert(m_utilsBuffGroupName.width > 480 and m_utilsBuffGroupMembers.width > 460)
assert(m_utilsBuffGroupClose.point[3] + m_utilsBuffGroupClose.height > -group.height)
assert(m_utilsBuffGroupPicker.width == group.width - 40 and m_utilsBuffGroupPicker.height == group.height - 40)
assert(m_utilsBuffSpellSearch.width == group.width - 40 and m_utilsBuffSpellSearch.height == group.height - 40)
assert(m_utilsBuffConditionEditor.width == host.width and m_utilsBuffConditionEditor.height == host.height)
assert(m_utilsBuffConditionExpression.width == host.width - 70)
assert(m_utilsBuffConditionExpression.height > 90)
assert(m_utilsBuffConditionClose.point[2] + m_utilsBuffConditionClose.width <= host.width - 20 + 0.001)

-- However many features there are, their list ends above the shortcut button, with room for the icons.
for index = 1, #addon:GetModules() do
    local tab = _G["m_utilsConfigTab" .. index]
    assert(tab.point[3] - tab.height >= -602 and tab.height >= 26, tab.configFeature .. " does not fit the feature list")
end

local stats = addon:GetModule("m_stats")
assert(m_utilsStatsWindow1.width > 84 and m_utilsStatsWindow1.height == 28)
assert(math.abs(m_utilsStatsWindow5.point[2] + m_utilsStatsWindow5.width - (m_utilsConfigPage4.width - 18)) < 0.001)
-- The day columns fit between the labels and the totals.
local firstDay = stats.dayValues[1][1]
assert(m_utilsConfigPage4.width + firstDay.point[2] - firstDay.width >= 18 + stats.dayLabelWidth, "Day columns cover the labels")
assert(stats.dayValues[1][7].point[2] <= -100 and stats.dayValues[1][2].point[2] - firstDay.point[2] > firstDay.width)
assert(stats.rowValues[1].width > 200 and stats.snapshotLabel.width == m_utilsConfigPage4.width - 36)

-- Settings rows: one below the other, all inside the page, with a help text.
for index, names in pairs({
    [2] = { "m_utilsMinimapRightClickActivity", "m_utilsMinimapShiftRightClickReload" },
    [3] = { "m_utilsAggroShowThreat", "m_utilsAggroHighlightOthers", "m_utilsAggroShowPortraits", "m_utilsAggroIncludeSelf" },
    [5] = { "m_utilsFramesPlayer", "m_utilsFramesTarget", "m_utilsLowManaEnabled", "m_utilsLowManaThreshold",
        "m_utilsLowManaIntensity", "m_utilsLowManaEmote" },
    [10] = { "m_utilsExtenderLayerSwapAutoAccept" },
}) do
    local page, last = _G["m_utilsConfigPage" .. index], 0
    for _, name in ipairs(names) do
        local control = _G[name]
        assert(control.parent == page and control.point[1] == "TOPRIGHT" and control.point[5] < last, name .. " is misplaced")
        assert(control.point[5] - control.height > -page.height, name .. " is below the page")
        assert(control.configHelp.text ~= "" and control.configHelp.title == _G[name .. "Text"]:GetText())
        last = control.point[5]
        -- Entering the intensity slider starts its preview, which has its own test.
        if name ~= "m_utilsLowManaIntensity" then
            control.scripts.OnEnter(control)
            assert(control.configRow:IsShown())
            control.scripts.OnLeave(control)
            assert(not control.configRow:IsShown())
        end
    end
end

-- The search finds features and settings by name or explanation, and opens the feature that has them.
local function Search(text)
    m_utilsConfigSearch:SetText(text)
    m_utilsConfigSearch.scripts.OnTextChanged(m_utilsConfigSearch)
    local found = {}
    for _, button in ipairs(m_utilsConfigResults.buttons) do
        if button:IsShown() then found[#found + 1] = button end
    end
    return found
end
addon:SelectConfigFeature("m_buffs")
local found = Search(" PORTRAIT panel")
assert(m_utilsConfigResults:IsShown() and not buffsPage:IsShown() and addon:GetConfigHome() == m_utilsConfigSearch)
assert(#found == 2 and found[1].label:GetText() == "Threat" and found[2].label:GetText() == "Show portrait panel"
    and found[2].feature:GetText() == "Threat")
assert(#Search("no such setting") == 0)
assert(#Search("a") == 16, "A long list of matches was not cut")
found = Search("30 seconds")
assert(#found == 1 and found[1].label:GetText() == "Say /oom when mana is low")
found[1].scripts.OnClick()
assert(m_utilsConfigPage5:IsShown() and not m_utilsConfigResults:IsShown() and m_utilsConfigSearch:GetText() == "")
Search("buff")
m_utilsConfigSearch.scripts.OnEscapePressed(m_utilsConfigSearch)
Search("")
assert(m_utilsConfigPage5:IsShown() and not m_utilsConfigResults:IsShown(), "Clearing the search lost the feature")

-- A dialog closes when another feature opens.
addon:SelectConfigFeature("m_buffs")
m_utilsBuffGroupsButton.scripts.OnClick()
assert(group:IsShown() and group.configDialog)
addon:SelectConfigFeature("m_aggro")
assert(not group:IsShown() and m_utilsConfigPage3:IsShown() and not buffsPage:IsShown())
addon:SelectConfigFeature("m_buffs")
