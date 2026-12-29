local addon = _G.m_utils
local mod = addon and addon:GetModule("m_gamepad")
if not mod then return end

-- "Show on map" for the Quests tab. Opening the quest log from addon code taints the world map and the Gamepad UI, so
-- one key press or click runs a secure macro that clicks the game's own buttons: Quest Log, then the quest itself.
-- Nothing here is parented or anchored to Quick Chat, which would otherwise be locked in combat too.
local openName, aimName = "m_utilsQuestMapOpen", "m_utilsQuestMapAim"
local keys = { "PADBACK", "M" }
local followTime = 8

local function IsVisible(frame)
    return type(frame) == "table" and type(frame.IsVisible) == "function" and frame:IsVisible() and true or false
end

-- The secure click calls the target's Click, which only buttons have.
local function IsClickable(frame)
    return IsVisible(frame) and type(frame.Click) == "function"
end

local function ListChildren()
    local contents = QuestScrollFrame and QuestScrollFrame.Contents
    return contents and contents.GetChildren and { contents:GetChildren() } or {}
end

-- The log index of the quest's zone heading while that heading is folded up.
local function FoldedHeading(questID)
    local index = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(questID)
    for i = (index or 0) - 1, 1, -1 do
        local info = C_QuestLog.GetInfo(i)
        if info and info.isHeader then return info.isCollapsed and i or nil end
    end
end

-- The game's own button that brings the quest log closer to this quest, and whether the quest is already open.
-- It only reads frames; calling the game's quest log functions from here would taint them.
function mod:GetQuestMapTarget(questID)
    local details = QuestMapFrame and QuestMapFrame.DetailsFrame
    local open = IsVisible(details)
    if open and details.questID == questID then return nil, true end
    for _, tracker in ipairs({ QuestObjectiveTracker or false, CampaignQuestObjectiveTracker or false }) do
        for _, blocks in pairs(tracker and tracker.usedBlocks or {}) do
            local header = type(blocks) == "table" and blocks[questID] and blocks[questID].HeaderButton
            if IsClickable(header) then return header, false end
        end
    end
    if open then
        local back = details.BackFrame and details.BackFrame.BackButton
        return IsClickable(back) and back or nil, false
    end
    local heading = FoldedHeading(questID)
    local folded
    for _, child in ipairs(ListChildren()) do
        if IsClickable(child) then
            -- Objective lines share the quest's ID; only its title has info.
            if child.questID == questID and child.info then return child, false end
            local info = type(child.info) == "table" and child.info
            if heading and (child.questLogIndex == heading or info and info.isHeader and info.questLogIndex == heading) then
                folded = child
            end
        end
    end
    return folded, false
end

function mod:CreateQuestMapAction()
    if self.questMapOpen or InCombatLockdown() or not QuestLogMicroButton then return end
    local aim = CreateFrame("Button", aimName, UIParent, "SecureActionButtonTemplate")
    aim:SetSize(1, 1)
    aim:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -20, 20)
    aim:RegisterForClicks("AnyUp") -- /click releases
    aim:SetAttribute("useOnKeyDown", false)
    aim:SetAttribute("type", "click")
    aim:SetScript("PreClick", function()
        if InCombatLockdown() then return end
        aim:SetAttribute("clickbutton", self.questMapID and (self:GetQuestMapTarget(self.questMapID)) or nil)
    end)
    aim:SetScript("PostClick", function()
        if not InCombatLockdown() then aim:SetAttribute("clickbutton", nil) end
    end)

    local open = CreateFrame("Button", openName, UIParent, "SecureActionButtonTemplate")
    open:SetFrameStrata("FULLSCREEN_DIALOG")
    open:RegisterForClicks("AnyDown")
    open:SetAttribute("useOnKeyDown", true)
    open:SetAttribute("type", "macro")
    open:SetScript("PreClick", function()
        if InCombatLockdown() then return end
        local quest = self.questPane:IsVisible() and self.selected and self.quests[self.selected]
        if quest then self.questMapID, self.questMapTitle = quest.id, quest.title end
        -- Three aims cover leaving another quest's page, unfolding a zone and picking the quest.
        local lines = { "/click " .. aimName, "/click " .. aimName, "/click " .. aimName }
        if not IsVisible(QuestMapFrame) then table.insert(lines, 1, "/click QuestLogMicroButton") end
        open:SetAttribute("macrotext", table.concat(lines, "\n"))
    end)
    open:SetScript("PostClick", function() self:FinishQuestMap() end)
    open:Hide()
    self.questMapAim, self.questMapOpen = aim, open
end

local function Bind(open)
    ClearOverrideBindings(open)
    for _, key in ipairs(keys) do SetOverrideBindingClick(open, true, key, openName, "LeftButton") end
end

function mod:ClearQuestMapAction()
    self.questMapFollow = nil
    if not self.questMapOpen or InCombatLockdown() then return end
    ClearOverrideBindings(self.questMapOpen)
    self.questMapOpen:Hide()
end

-- Lays the secure button over the visible one, while a quest is selected outside combat.
function mod:RefreshQuestMapAction()
    local button = self.questMapButton
    local quest = self.selected and self.quests[self.selected]
    if quest and QuestLogMicroButton then button:Show() else button:Hide() end
    local locked = InCombatLockdown()
    button.preview:SetText(locked and "Not available in combat" or "Opens the quest log and selects it on the map")
    if locked then return end
    self:CreateQuestMapAction()
    local open = self.questMapOpen
    if not open then return end
    local left, bottom = button:GetLeft(), button:GetBottom()
    if not quest or not self.questPane:IsVisible() then return self:ClearQuestMapAction() end
    self.questMapFollow = nil
    Bind(open)
    if left and bottom then
        open:ClearAllPoints()
        open:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
        open:SetSize(button:GetWidth(), button:GetHeight())
        open:Show()
    end
end

-- Lets this one press through Quick Chat's input capture, to the secure button's binding.
function mod:PassQuestMapKey()
    if InCombatLockdown() then
        self:Print("Show on map works only outside combat.")
    elseif self.questMapOpen and self.selected and self.quests[self.selected] then
        self.display:SetPropagateKeyboardInput(true)
        self.questMapPassing = true
    end
end

function mod:CaptureQuickChatKeys()
    if self.questMapPassing and not InCombatLockdown() then
        self.display:SetPropagateKeyboardInput(false)
        self.questMapPassing = nil
    end
end

function mod:FinishQuestMap()
    if InCombatLockdown() then return end
    local followed, questID = self.questMapFollow, self.questMapID
    self:CaptureQuickChatKeys()
    self.display:Hide()
    self:ClearQuestMapAction()
    -- Highlights the quest's map marker and area. The client answers this later with its own code, so it is safe from
    -- here, unlike adding the quest to the tracker (C_QuestLog.AddQuestWatch).
    if questID and C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
        pcall(C_SuperTrack.SetSuperTrackedQuestID, questID)
    end
    if followed or not questID then return end
    -- The game fills its quest list only after the log opens, so a quest that is not tracked can need a second press.
    C_Timer.After(0.3, function()
        if not self.enabled or InCombatLockdown() or self.display:IsShown() or not IsVisible(QuestMapFrame)
            or select(2, self:GetQuestMapTarget(questID)) then return end
        local follow = {}
        self.questMapFollow = follow
        Bind(self.questMapOpen)
        self:Print("Press " .. self:GetControlLabel("M", "PADBACK") .. " again to open " .. (self.questMapTitle or "the quest") .. ".")
        C_Timer.After(followTime, function()
            if self.questMapFollow == follow then self:ClearQuestMapAction() end
        end)
    end)
end
