local addon = _G.m_utils
local mod = addon and addon:GetModule("m_gamepad")
if not mod then return end

-- The Quests tab of Quick Chat: the quest log on the left, the selected quest on the right.
local listRows, rowHeight, listWidth, textWidth = 15, 26, 370, 365
local barWidth = 50
local maxMessage = 255
local sorts = { "Zone", "Progress", "Level", "Distance" }
local difficulties = {
    impossible = "Too hard", verydifficult = "Hard", difficult = "Right level", standard = "Easy", trivial = "Trivial",
}

local function LevelColor(level)
    return level and GetQuestDifficultyColor and GetQuestDifficultyColor(level)
end

local function LevelGroup(level)
    if not level then return "Unknown level" end
    local color = LevelColor(level)
    for key, name in pairs(difficulties) do
        local known = color and QuestDifficultyColors and QuestDifficultyColors[key]
        if known and known.r == color.r and known.g == color.g and known.b == color.b then return name end
    end
    return "By level"
end

local function QuestTitle(quest)
    local text = quest.level and ("[" .. quest.level .. "] " .. quest.title) or quest.title
    local color = LevelColor(quest.level)
    return color and string.format("|cff%02x%02x%02x%s|r",
        math.floor(color.r * 255), math.floor(color.g * 255), math.floor(color.b * 255), text) or text
end

local function GetObjectives(questID)
    local objectives = type(C_QuestLog.GetQuestObjectives) == "function" and C_QuestLog.GetQuestObjectives(questID)
    return type(objectives) == "table" and objectives or nil
end

-- How far along a quest is, from 0 to 1, and whether it can be handed in.
local function GetProgress(questID)
    local ready = type(C_QuestLog.IsComplete) == "function" and C_QuestLog.IsComplete(questID) or false
    local objectives = GetObjectives(questID) or {}
    local total, finished = 0, 0
    for _, objective in ipairs(objectives) do
        if objective.finished then
            total, finished = total + 1, finished + 1
        elseif type(objective.numRequired) == "number" and objective.numRequired > 0 then
            total = total + math.min(1, (objective.numFulfilled or 0) / objective.numRequired)
        end
    end
    if ready or #objectives > 0 and finished == #objectives then return 1, true end
    return #objectives > 0 and total / #objectives or 0, false
end

-- Yards to the quest's place on the map, or nil when the client has none or it is on another continent.
local function GetDistance(questID)
    if type(C_QuestLog.GetDistanceSqToQuest) ~= "function" then return end
    local ok, squared, onContinent = pcall(C_QuestLog.GetDistanceSqToQuest, questID)
    if not ok or issecretvalue and (issecretvalue(squared) or issecretvalue(onContinent)) then return end
    return type(squared) == "number" and squared >= 0 and onContinent ~= false and math.sqrt(squared) or nil
end

function mod:GetQuestDistance(questID)
    return GetDistance(questID)
end

local function ByLevel(a, b)
    if a.level ~= b.level then return (a.level or 999) < (b.level or 999) end
    if a.title ~= b.title then return a.title < b.title end
    return a.id < b.id
end

local order = {
    Zone = function(a, b)
        if a.zone ~= b.zone then
            if a.here ~= b.here then return a.here end
            return a.zone < b.zone
        end
        return ByLevel(a, b)
    end,
    Progress = function(a, b)
        if a.ready ~= b.ready then return a.ready end
        if a.progress ~= b.progress then return a.progress > b.progress end
        return ByLevel(a, b)
    end,
    Level = function(a, b)
        if a.level ~= b.level then return (a.level or 0) > (b.level or 0) end
        return ByLevel(a, b)
    end,
    Distance = function(a, b)
        if a.distance ~= b.distance then return (a.distance or math.huge) < (b.distance or math.huge) end
        return ByLevel(a, b)
    end,
}

local group = {
    Zone = function(quest) return quest.zone end,
    Progress = function(quest)
        return quest.ready and "Ready to hand in" or quest.progress > 0 and "In progress" or "Not started"
    end,
    Level = function(quest) return LevelGroup(quest.level) end,
    Distance = function(quest)
        local yards = quest.distance
        return not yards and "Distance unknown" or yards <= 250 and "Within 250 yards"
            or yards <= 1000 and "Within 1000 yards" or "Farther away"
    end,
}

function mod:GetQuestSort()
    return order[self.db.questSort] and self.db.questSort or sorts[1]
end

function mod:SetQuestSort(name)
    if not order[name] then return end
    self.db.questSort = name
    self:RefreshQuests(false)
end

function mod:CycleQuestSort(direction)
    for i, name in ipairs(sorts) do
        if name == self:GetQuestSort() then
            return self:SetQuestSort(sorts[(i - 1 + direction) % #sorts + 1])
        end
    end
end

function mod:RefreshQuests(preserveSelection)
    local oldQuest = preserveSelection and self.selected and self.quests and self.quests[self.selected]
    local needsSelection = preserveSelection and self.questNeedsSelection
    local quests, seen = {}, {}
    self.questUnavailable = not (C_QuestLog and type(C_QuestLog.GetNumQuestLogEntries) == "function"
        and type(C_QuestLog.GetInfo) == "function")
    if not self.questUnavailable then
        local here = GetRealZoneText and GetRealZoneText()
        local zone
        for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
            local info = C_QuestLog.GetInfo(i)
            if info and info.isHeader then
                zone = info.title
            elseif info and type(info.questID) == "number" and info.questID > 0 and not seen[info.questID] then
                seen[info.questID] = true
                local quest = {
                    id = info.questID,
                    logIndex = i,
                    title = type(info.title) == "string" and info.title ~= "" and info.title
                        or ("Quest " .. info.questID),
                    level = type(info.level) == "number" and info.level > 0 and math.floor(info.level) or nil,
                    zone = zone or "Other",
                    here = zone ~= nil and zone == here,
                }
                quest.progress, quest.ready = GetProgress(quest.id)
                quest.distance = GetDistance(quest.id)
                quest.partyHaving, quest.partyMembers = self:GetQuestPartyCount(quest.id)
                quests[#quests + 1] = quest
            end
        end
    end
    local sort = self:GetQuestSort()
    table.sort(quests, order[sort])
    self.questItems = {}
    for i, quest in ipairs(quests) do
        quest.group = group[sort](quest)
        if i == 1 or quest.group ~= quests[i - 1].group then
            self.questItems[#self.questItems + 1] = { header = quest.group }
        end
        self.questItems[#self.questItems + 1] = { index = i }
    end
    self.quests = quests
    self.questNeedsSelection = needsSelection or false
    if oldQuest then
        self.selected = nil
        for i, quest in ipairs(quests) do
            if quest.id == oldQuest.id then self.selected = i; break end
        end
        if not self.selected then self.questNeedsSelection = true end
    elseif not preserveSelection then
        self.selected, self.questOffset = 1, 0
    end
    self:RefreshSelection()
end

-- Chat rejects raw escape codes, which objective text can hold.
local function PlainText(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|", ""))
end

-- The progress to send after a quest link, or nil while the objectives are not loaded.
-- Whole objectives are left out when they do not fit in one chat message.
function mod:GetQuestProgressText(quest, room)
    if quest.ready then return " Ready to hand in" end
    local objectives = GetObjectives(quest.id)
    if not objectives then return nil end
    local text = ""
    for _, objective in ipairs(objectives) do
        if type(objective.text) == "string" and objective.text ~= "" then
            local part = PlainText(objective.text)
            if not part:find("%d+/%d+") then part = part .. (objective.finished and ": done" or ": not done") end
            part = (text == "" and " " or ", ") .. part
            if #text + #part <= room then text = text .. part end
        end
    end
    return text ~= "" and text or " In progress"
end

function mod:GetQuestMessage(quest, withProgress)
    local link = quest and type(GetQuestLink) == "function" and GetQuestLink(quest.id)
    if not link or link == "" then
        return nil, "Quest link is unavailable. Select a current quest and try again."
    end
    if not withProgress then return link end
    local progress = self:GetQuestProgressText(quest, maxMessage - #link)
    if not progress then return nil, "Quest progress is not loaded yet. Try again in a moment." end
    return #link + #progress <= maxMessage and link .. progress or link
end

function mod:GetQuestObjectivesText(quest)
    if not quest then
        return self.questNeedsSelection and "Quest changed. Select a quest." or "Select a quest."
    elseif not C_QuestLog or type(C_QuestLog.GetQuestObjectives) ~= "function" then
        return "Objectives unavailable."
    end
    local objectives = GetObjectives(quest.id)
    if not objectives then
        self.questDataRequests = self.questDataRequests or {}
        local state = self.questDataRequests[quest.id]
        if not state and type(C_QuestLog.RequestLoadQuestByID) == "function" then
            self.questDataRequests[quest.id] = "pending"
            C_QuestLog.RequestLoadQuestByID(quest.id)
            state = "pending"
        end
        return state == "pending" and "Loading objectives..." or "Objectives unavailable."
    elseif #objectives == 0 then
        return "No objectives listed."
    end
    local lines = {}
    for _, objective in ipairs(objectives) do
        local label = type(objective.text) == "string" and objective.text ~= "" and objective.text or "Objective"
        lines[#lines + 1] = (objective.finished and "[x] " or "[ ] ") .. label
    end
    return table.concat(lines, "\n")
end

local function TextHeight(font)
    local height = font.GetStringHeight and font:GetStringHeight()
    if type(height) == "number" and height > 0 then return height end
    local text = font:GetText() or ""
    return math.max(select(2, text:gsub("\n", "")) + 1, math.ceil(#text / 55)) * 16
end

function mod:ScrollQuestText(distance)
    local scroll = self.questScroll
    local maximum = math.max(0, self.questScrollContent:GetHeight() - scroll:GetHeight())
    scroll:SetVerticalScroll(math.max(0, math.min(maximum, scroll:GetVerticalScroll() + distance)))
end

-- Fills in the party's progress and fits the scrolled text to what is shown.
function mod:RefreshQuestParty()
    local quest = self.selected and self.quests[self.selected]
    local party = quest and self:GetQuestPartyText(quest.id) or ""
    self.questPartyText:SetText(party)
    self.questText:SetPoint("TOPLEFT", party ~= "" and self.questPartyText or self.questObjectivesText,
        "BOTTOMLEFT", 0, -14)
    self.questScrollContent:SetSize(textWidth, math.max(self.questScroll:GetHeight(),
        TextHeight(self.questObjectivesText) + 14 + TextHeight(self.questText)
            + (party ~= "" and TextHeight(self.questPartyText) + 14 or 0)))
end

function mod:RefreshQuestDetails()
    local quest = self.selected and self.quests[self.selected]
    self.questTitle:SetText(quest and QuestTitle(quest) or "")
    self.questZone:SetText(quest and quest.zone or "")
    self.questObjectivesText:SetText(#self.quests > 0 and self:GetQuestObjectivesText(quest) or "")
    -- Passing the log index reads the text without changing the quest selected in the game's own log.
    local ok, text = false, nil
    if quest and type(GetQuestLogQuestText) == "function" then ok, text = pcall(GetQuestLogQuestText, quest.logIndex) end
    self.questText:SetText(ok and type(text) == "string" and text or quest and "Quest text unavailable." or "")
    self:RefreshQuestParty()
    local questID = quest and quest.id
    if questID ~= self.shownQuestID then self.questScroll:SetVerticalScroll(0) end
    self.shownQuestID = questID
    self:ScrollQuestText(0)

    for _, button in ipairs({ self.questSendLink, self.questSendProgress }) do
        if quest then button:Show() else button:Hide() end
    end
    if quest then
        local name = "[" .. quest.title .. "]"
        self.questSendLink.preview:SetText(name)
        self.questSendProgress.preview:SetText(name .. (self:GetQuestProgressText(quest, maxMessage) or " ..."))
    end
end

function mod:ScrollQuestList(rows)
    self.questOffset = (self.questOffset or 0) + rows
    self:RefreshQuestList()
end

function mod:RefreshQuestList()
    local items, last = self.questItems, math.max(0, #self.questItems - listRows)
    self.questOffset = math.max(0, math.min(last, self.questOffset or 0))
    local byDistance = self:GetQuestSort() == "Distance"
    for i, button in ipairs(self.questButtons) do
        local item = items[self.questOffset + i]
        local quest = item and item.index and self.quests[item.index]
        self.questHeaders[i]:SetText(item and item.header or "")
        button.questIndex = quest and item.index or nil
        if quest then
            button:SetText(QuestTitle(quest))
            -- Sorted by distance, a row shows that instead of its progress; green still means it can be handed in.
            local status = byDistance and (quest.distance and string.format("%d yd", math.floor(quest.distance + 0.5)) or "")
                or quest.ready and "Ready" or ""
            button.party:SetText(quest.partyHaving > 0 and quest.partyHaving .. "/" .. quest.partyMembers or "")
            button.status:SetText(quest.ready and status ~= "" and "|cff7fe07f" .. status .. "|r" or status)
            local showBar = not byDistance and not quest.ready
            if showBar then button.track:Show() else button.track:Hide() end
            if showBar and quest.progress > 0 then
                button.bar:SetWidth(barWidth * quest.progress)
                button.bar:Show()
            else
                button.bar:Hide()
            end
            if item.index == self.selected then button:LockHighlight() else button:UnlockHighlight() end
            button:Show()
        else
            button:UnlockHighlight()
            button:Hide()
        end
    end
    if last > 0 then
        local height = listRows * rowHeight
        self.questThumb:SetHeight(height * listRows / #items)
        self.questThumb:SetPoint("TOPRIGHT", self.questList, "TOPRIGHT", 7, -height * self.questOffset / #items)
        self.questThumb:Show()
    else
        self.questThumb:Hide()
    end
end

function mod:RefreshQuestPane()
    local count = #self.quests
    if count == 0 then
        self.selected = nil
    elseif not self.questNeedsSelection then
        self.selected = math.max(1, math.min(count, self.selected or 1))
    end
    -- Follow the selection when it moves, but leave a list scrolled by mouse where it is.
    if self.selected and self.selected ~= self.questFollowed then
        for i, item in ipairs(self.questItems) do
            if item.index == self.selected then
                local top = self.questItems[i - 1].header and i - 1 or i
                self.questOffset = math.max(i - listRows, math.min(top - 1, self.questOffset or 0))
                break
            end
        end
    end
    self.questFollowed = self.selected
    for name, button in pairs(self.questSortButtons) do
        if name == self:GetQuestSort() then button:LockHighlight() else button:UnlockHighlight() end
    end
    self.questCount:SetText(count > 0 and ((self.selected or 0) .. " / " .. count) or "")
    self:RefreshQuestList()
    self:RefreshQuestDetails()
    self.questPane:Show()
    self:RefreshQuestMapAction()
    self.emptyLabel:SetText(self.questUnavailable and "Quest log unavailable." or "No current quests.")
    if count == 0 then self.emptyLabel:Show() else self.emptyLabel:Hide() end
end

function mod:SelectQuest(index)
    if not self.quests[index] then return end
    self.selected, self.questNeedsSelection = index, false
    self:RefreshSelection()
end

function mod:MoveQuestSelection(direction)
    if #self.quests == 0 then return end
    self:SelectQuest(self.selected and math.max(1, math.min(#self.quests, self.selected + direction))
        or (direction > 0 and 1 or #self.quests))
end

-- Selects the first quest of the next or previous group.
function mod:JumpQuestGroup(direction)
    local first, current = {}, 0
    for i, item in ipairs(self.questItems) do
        if item.header then first[#first + 1] = self.questItems[i + 1].index end
        if item.index and item.index == self.selected then current = #first end
    end
    if #first > 0 then self:SelectQuest(first[math.max(1, math.min(#first, current + direction))]) end
end

function mod:HandleQuestPadButton(button)
    if button == "PADDLEFT" then self:CycleQuestSort(-1)
    elseif button == "PADDRIGHT" then self:CycleQuestSort(1)
    elseif button == "PADLTRIGGER" then self:JumpQuestGroup(-1)
    elseif button == "PADRTRIGGER" then self:JumpQuestGroup(1)
    elseif button == "PAD3" then self:SendSelected(true)
    elseif button == "PADBACK" then self:PassQuestMapKey()
    else return false end
    return true
end

function mod:HandleQuestKey(key)
    if key == "LEFT" then self:CycleQuestSort(-1)
    elseif key == "RIGHT" then self:CycleQuestSort(1)
    elseif key == "PAGEUP" then self:JumpQuestGroup(-1)
    elseif key == "PAGEDOWN" then self:JumpQuestGroup(1)
    elseif key == "X" then self:SendSelected(true)
    elseif key == "M" then self:PassQuestMapKey()
    else return false end
    return true
end

function mod:CreateQuestPane(frame)
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetAllPoints()
    pane:Hide()
    pane:SetScript("OnHide", function()
        self.questStick = nil
        self:ClearQuestMapAction()
    end)
    pane:SetScript("OnUpdate", function(_, elapsed)
        if self.questStick then self:ScrollQuestText(-self.questStick * 400 * elapsed) end
        -- The client sends no event for every change in a party member's progress.
        self.questPartyAge = (self.questPartyAge or 0) + elapsed
        if self.questPartyAge >= 1 then
            self.questPartyAge = 0
            if IsInGroup() then self:RefreshQuestParty() end
        end
    end)
    self.questPane = pane

    local function Text(parent, fontObject, width)
        local font = parent:CreateFontString(nil, "ARTWORK", fontObject)
        self:EnlargeWheelText(font)
        if width then font:SetWidth(width) end
        font:SetJustifyH("LEFT")
        return font
    end

    local label = Text(pane, "GameFontNormal")
    label:SetPoint("TOPLEFT", 22, -95)
    label:SetText("Sort by")
    self.questSortButtons = {}
    for i, name in ipairs(sorts) do
        local button = addon:CreateButton("choice", nil, pane)
        button:SetSize(95, 26)
        button:SetPoint("TOPLEFT", 90 + (i - 1) * 100, -90)
        button:SetText(name)
        button:SetScript("OnClick", function() self:SetQuestSort(name) end)
        self.questSortButtons[name] = button
    end
    self.questCount = Text(pane, "GameFontHighlightSmall")
    self.questCount:SetPoint("TOPRIGHT", -22, -96)

    local list = CreateFrame("Frame", nil, pane)
    list:SetPoint("TOPLEFT", 20, -124)
    list:SetSize(listWidth, listRows * rowHeight)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) self:ScrollQuestList(-delta * 3) end)
    self.questList = list
    self.questThumb = list:CreateTexture(nil, "ARTWORK")
    self.questThumb:SetWidth(3)
    self.questThumb:SetColorTexture(0.68, 0.53, 0.30, 0.8)
    self.questHeaders, self.questButtons = {}, {}
    for i = 1, listRows do
        local y = -(i - 1) * rowHeight
        local header = Text(list, "GameFontNormalSmall", listWidth - 10)
        header:SetPoint("BOTTOMLEFT", list, "TOPLEFT", 4, y - rowHeight + 5)
        self.questHeaders[i] = header

        local button = addon:CreateButton("row", nil, list)
        button:SetSize(listWidth, rowHeight - 2)
        button:SetPoint("TOPLEFT", 0, y)
        local title = button.GetFontString and button:GetFontString()
        if title then title:SetPoint("RIGHT", -barWidth - 48, 0) end
        button.party = Text(button, "GameFontHighlightSmall")
        button.party:SetPoint("RIGHT", -barWidth - 18, 0)
        button.party:SetTextColor(0.67, 0.67, 1)
        button.status = Text(button, "GameFontHighlightSmall")
        button.status:SetPoint("RIGHT", -10, 0)
        button.track = button:CreateTexture(nil, "ARTWORK")
        button.track:SetSize(barWidth, 6)
        button.track:SetPoint("RIGHT", -10, 0)
        button.track:SetColorTexture(1, 1, 1, 0.12)
        button.bar = button:CreateTexture(nil, "OVERLAY")
        button.bar:SetSize(barWidth, 6)
        button.bar:SetPoint("LEFT", button.track, "LEFT")
        button.bar:SetColorTexture(0.85, 0.65, 0.23)
        -- A click only selects: the way to the send buttons must not change or send the quest.
        button:SetScript("OnClick", function(clicked)
            if clicked.questIndex then self:SelectQuest(clicked.questIndex) end
        end)
        button:Hide()
        self.questButtons[i] = button
    end

    self.questTitle = Text(pane, "GameFontNormalLarge", 385)
    self.questTitle:SetPoint("TOPLEFT", 412, -126)
    self.questTitle:SetWordWrap(true)
    if self.questTitle.SetMaxLines then self.questTitle:SetMaxLines(2) end
    self.questZone = Text(pane, "GameFontDisableSmall", 385)
    self.questZone:SetPoint("TOPLEFT", self.questTitle, "BOTTOMLEFT", 0, -3)

    local scroll = CreateFrame("ScrollFrame", nil, pane, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 412, -190)
    scroll:SetSize(textWidth, 186)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(textWidth, 186)
    scroll:SetScrollChild(content)
    self.questScroll, self.questScrollContent = scroll, content
    self.questObjectivesText = Text(content, "GameFontHighlightSmall", textWidth)
    self.questObjectivesText:SetPoint("TOPLEFT", 0, 0)
    self.questObjectivesText:SetWordWrap(true)
    self.questText = Text(content, "GameFontHighlightSmall", textWidth)
    self.questPartyText = Text(content, "GameFontHighlightSmall", textWidth)
    self.questPartyText:SetPoint("TOPLEFT", self.questObjectivesText, "BOTTOMLEFT", 0, -14)
    self.questPartyText:SetWordWrap(true)
    self.questText:SetWordWrap(true)
    self.questText:SetTextColor(0.88, 0.82, 0.68)

    local function PaneButton(y, withProgress)
        local button = addon:CreateButton("action", nil, pane)
        button:SetSize(388, 42)
        button:SetPoint("TOPLEFT", 412, y)
        local title = button.GetFontString and button:GetFontString()
        if title then
            title:ClearAllPoints()
            title:SetPoint("TOPLEFT", 10, -7)
        end
        button.preview = Text(button, "GameFontDisableSmall", 368)
        button.preview:SetPoint("BOTTOMLEFT", 10, 7)
        button.preview:SetWordWrap(false)
        if withProgress ~= nil then
            button:SetScript("OnClick", function() self:SendSelected(withProgress) end)
        end
        return button
    end
    self.questSendLink = PaneButton(-384, false)
    self.questSendProgress = PaneButton(-428, true)
    self.questMapButton = PaneButton(-472)

    local line = pane:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", 20, 52)
    line:SetPoint("BOTTOMRIGHT", -20, 52)
    line:SetColorTexture(0.68, 0.53, 0.30, 0.4)
end
