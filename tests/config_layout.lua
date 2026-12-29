local test = ...
local addon, frames = test.addon, test.frames

-- Every feature's settings and its header fit the list without scrolling it.
for i, mod in ipairs(addon:GetModules()) do
    local page = _G["m_utilsConfigPage" .. i]
    assert(page.width == 748 and page.height + 44 <= m_utilsConfigScroll.height, mod.name .. " does not fit the list")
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
assert(m_utilsBuffSizeSlider.width == buffsPage.width - 298)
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

local stats = addon:GetModule("m_stats")
assert(m_utilsStatsWindow1.width > 84 and m_utilsStatsWindow1.height == 28)
assert(m_utilsStatsWindow4.point[2] + m_utilsStatsWindow4.width == m_utilsConfigPage4.width - 18)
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

-- A dialog closes when another feature opens.
addon:SelectConfigFeature("m_buffs")
m_utilsBuffGroupsButton.scripts.OnClick()
assert(group:IsShown() and group.configDialog)
addon:SelectConfigFeature("m_aggro")
assert(not group:IsShown() and m_utilsConfigPage3:IsShown() and not buffsPage:IsShown())
addon:SelectConfigFeature("m_buffs")
