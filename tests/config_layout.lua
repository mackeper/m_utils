local test = ...
local addon, frames = test.addon, test.frames

-- Main settings and their dialogs follow the page, not the previous 550x442
-- content area. Gameplay frames retain their own sizes (covered elsewhere).
for i = 1, #addon:GetModules() do
    local page = _G["m_utilsConfigPage" .. i]
    assert(page.width == 854 and page.height == 650)
    assert(_G["m_utilsConfigCheck" .. i].width == 36)
    assert(_G["m_utilsConfigTab" .. i].height == 34)
end

local buffsPage = m_utilsConfigPage1
local buffList
for _, frame in ipairs(frames) do
    if frame.parent == buffsPage and frame.template == "UIPanelScrollFrameTemplate" then
        buffList = frame
    end
end
assert(buffList and buffList.width == buffsPage.width - 70 and buffList.height == buffsPage.height - 278,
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
assert(group.width == buffsPage.width and group.height == buffsPage.height)
assert(m_utilsBuffGroupTabsScroll.height == group.height - 108)
assert(m_utilsBuffGroupName.width > 480 and m_utilsBuffGroupMembers.width > 460)
assert(m_utilsBuffGroupClose.point[3] + m_utilsBuffGroupClose.height > -group.height)
assert(m_utilsBuffGroupPicker.width == group.width - 40 and m_utilsBuffGroupPicker.height == group.height - 40)
assert(m_utilsBuffSpellSearch.width == group.width - 40 and m_utilsBuffSpellSearch.height == group.height - 40)
assert(m_utilsBuffConditionEditor.width == buffsPage.width and m_utilsBuffConditionEditor.height == buffsPage.height)
assert(m_utilsBuffConditionExpression.width == buffsPage.width - 70)
assert(m_utilsBuffConditionExpression.height > 90)
assert(m_utilsBuffConditionClose.point[2] + m_utilsBuffConditionClose.width <= buffsPage.width - 20 + 0.001)

local stats = addon:GetModule("m_stats")
assert(m_utilsStatsWindow1.width > 84 and m_utilsStatsWindow1.height == 28)
assert(m_utilsStatsWindow4.point[2] + m_utilsStatsWindow4.width == m_utilsConfigPage4.width - 18)
assert(stats.rowValues[1].width > 200 and stats.snapshotLabel.width == m_utilsConfigPage4.width - 36)

assert(m_utilsAggroIncludeSelf.width == 36 and m_utilsAggroShowPortraits.width == 36)
assert(m_utilsConfigPage3.fonts[4].width == m_utilsConfigPage3.width - 48)
assert(m_utilsFramesPlayer.width == 36 and m_utilsFramesTarget.width == 36)
assert(m_utilsConfigPage5.fonts[4].width == m_utilsConfigPage5.width - 48)
assert(m_utilsConfigPage6.fonts[4].width == m_utilsConfigPage6.width - 48)
