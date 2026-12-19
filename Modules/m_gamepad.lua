local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_gamepad",
    description = "Quick Chat preset messages for gamepad and action bars",
    defaultEnabled = true,
})

local defaultPresets = {
    "Hello!", "Thanks!", "Invite, please!",
    "Ready!", "One moment", "Need help!",
    "On my way!", "Out of mana", "Goodbye!",
    "Please wait!", "Pulling now!", "Watch out!",
    "Can someone resurrect me?", "Sorry!", "Well played!",
}
local defaultEmotes = {
    { name = "Wave", token = "WAVE" },
    { name = "Cheer", token = "CHEER" },
    { name = "Thank", token = "THANK" },
    { name = "Dance", token = "DANCE" },
    { name = "Laugh", token = "LAUGH" },
    { name = "Bow", token = "BOW" },
    { name = "Point", token = "POINT" },
    { name = "Salute", token = "SALUTE" },
    { name = "Goodbye", token = "BYE" },
    { name = "Nod", token = "NOD" },
    { name = "No", token = "NO" },
    { name = "Apologize", token = "APOLOGIZE" },
    { name = "Congratulations", token = "CONGRATULATE" },
    { name = "Shrug", token = "SHRUG" },
    { name = "Kiss", token = "KISS" },
}
local macroName = "m Quick Chat"
local macroBody = "/quickchat"
local icon = "UI_Chat"
local gridColumns, gridRows = 3, 5

BINDING_HEADER_MUTILS_GAMEPAD = "m_utils Gamepad"
BINDING_NAME_MUTILS_QUICK_CHAT = "Open Quick Chat"

local function GetChannel()
    return IsInRaid() and "RAID" or IsInGroup() and "PARTY" or "SAY"
end

function mod:RefreshChannel()
    if self.activeGrid == "emotes" then
        self.channelLabel:SetText("Emotes use your current target")
        return
    end
    local text = self.channel
    if self.recipient then text = "Whisper: " .. self.recipient end
    self.channelLabel:SetText(text)
end

function mod:RememberWhisper(sender)
    if type(sender) ~= "string" or not sender:find("%S") then return end
    for i = #self.whisperSenders, 1, -1 do
        if self.whisperSenders[i]:lower() == sender:lower() then
            table.remove(self.whisperSenders, i)
        end
    end
    table.insert(self.whisperSenders, 1, sender)
    if #self.whisperSenders > 3 then table.remove(self.whisperSenders) end
end

function mod:CycleChannel()
    if not self.enabled or not self.display:IsShown() or self.activeGrid == "emotes" then return end
    local choices = {
        { channel = "SAY" }, { channel = "PARTY" }, { channel = "RAID" },
    }
    for _, sender in ipairs(self.whisperSenders) do
        choices[#choices + 1] = { channel = "WHISPER", recipient = sender }
    end
    local current = 0
    for i, choice in ipairs(choices) do
        if choice.channel == self.channel and
            ((not choice.recipient and not self.recipient) or
                (choice.recipient and self.recipient and choice.recipient:lower() == self.recipient:lower())) then
            current = i
            break
        end
    end
    local nextChoice = choices[current % #choices + 1]
    self.channel, self.recipient = nextChoice.channel, nextChoice.recipient
    self.channelChosen = true
    self:RefreshChannel()
end

function mod:InitPresets()
    if type(self.db.presets) ~= "table" then
        self.db.presets = {}
        for i, text in ipairs(defaultPresets) do self.db.presets[i] = text end
    end
    if type(self.db.emotes) ~= "table" then
        self.db.emotes = {}
        for i, emote in ipairs(defaultEmotes) do
            self.db.emotes[i] = { name = emote.name, token = emote.token }
        end
    end
end

local function ValidPreset(text)
    return type(text) == "string" and #text <= 255 and text:find("%S") ~= nil
end

local function NormalizeEmoteToken(token)
    if type(token) ~= "string" then return nil end
    local normalized = token:match("^%s*/?([A-Za-z0-9_]+)%s*$")
    if not normalized or #normalized > 64 then return nil end
    normalized = normalized:upper()
    return normalized == "GOODBYE" and "BYE" or normalized
end

function mod:RefreshQuestObjectives(quest)
    local text
    if not quest then
        text = self.questNeedsSelection and "Quest changed. Select a quest." or "Select a quest."
    elseif not C_QuestLog or type(C_QuestLog.GetQuestObjectives) ~= "function" then
        text = "Objectives unavailable."
    else
        local objectives = C_QuestLog.GetQuestObjectives(quest.id)
        if type(objectives) ~= "table" then
            self.questDataRequests = self.questDataRequests or {}
            local state = self.questDataRequests[quest.id]
            if not state and type(C_QuestLog.RequestLoadQuestByID) == "function" then
                self.questDataRequests[quest.id] = "pending"
                C_QuestLog.RequestLoadQuestByID(quest.id)
                state = "pending"
            end
            text = state == "pending" and "Loading objectives..." or "Objectives unavailable."
        elseif #objectives == 0 then
            text = "No objectives listed."
        else
            local lines = {}
            for _, objective in ipairs(objectives) do
                if type(objective) == "table" then
                    local label = type(objective.text) == "string" and objective.text ~= "" and objective.text
                        or "Objective"
                    lines[#lines + 1] = (objective.finished and "[x] " or "[ ] ") .. label
                end
            end
            text = #lines > 0 and table.concat(lines, "\n") or "Objectives unavailable."
        end
    end
    self.questObjectivesText:SetText(text)
    local textHeight = self.questObjectivesText.GetStringHeight and self.questObjectivesText:GetStringHeight()
    if type(textHeight) ~= "number" or textHeight <= 0 then
        textHeight = math.max(select(2, text:gsub("\n", "")) + 1, math.ceil(#text / 60)) * 16
    end
    local viewport = self.questObjectivesScroll:GetHeight()
    self.questObjectivesContent:SetSize(self.questObjectivesContent:GetWidth(), math.max(viewport, textHeight))
    local questID = quest and quest.id
    local scroll = self.questObjectivesScroll:GetVerticalScroll()
    if questID ~= self.objectiveQuestID then scroll = 0 end
    self.objectiveQuestID = questID
    self.questObjectivesScroll:SetVerticalScroll(math.max(0,
        math.min(scroll, self.questObjectivesContent:GetHeight() - viewport)))
end

function mod:RefreshSelection()
    if not self.buttons then return end
    if self.activeGrid == "quests" then
        self.display:SetSize(450, 410)
        self.questObjectivesHeading:Show()
        self.questObjectivesScroll:Show()
        local count = #self.quests
        for _, button in ipairs(self.buttons) do button:Hide(); button:UnlockHighlight() end
        if count == 0 then
            self.selected, self.questOffset = nil, 0
        elseif not self.questNeedsSelection then
            self.selected = math.max(1, math.min(count, self.selected or 1))
            self.questOffset = math.max(0, math.min(self.questOffset or 0, math.max(0, count - 3)))
            if self.selected <= self.questOffset then self.questOffset = self.selected - 1 end
            if self.selected > self.questOffset + 3 then self.questOffset = self.selected - 3 end
        else
            self.questOffset = math.max(0, math.min(self.questOffset or 0, math.max(0, count - 3)))
        end
        for i, button in ipairs(self.questButtons) do
            local index = self.questOffset + i
            button.questIndex = index <= count and index or nil
            if button.questIndex then
                local quest = self.quests[index]
                button:SetText(quest.level and ("[" .. quest.level .. "] " .. quest.title) or quest.title)
                button:Show()
            else
                button:Hide()
            end
            if index == self.selected then button:LockHighlight() else button:UnlockHighlight() end
        end
        self.emptyLabel:SetText(self.questUnavailable and "Quest log unavailable." or "No current quests.")
        if count == 0 then self.emptyLabel:Show() else self.emptyLabel:Hide() end
        local quest = self.selected and self.quests[self.selected]
        self:RefreshQuestObjectives(quest)
        self.positionLabel:SetText(count > 3 and ((self.selected or 0) .. " / " .. count) or "")
        if count > 3 then self.previousPage:Show(); self.nextPage:Show()
        else self.previousPage:Hide(); self.nextPage:Hide() end
        return
    end
    self.display:SetSize(450, 345)
    self.questObjectivesHeading:Hide()
    self.questObjectivesScroll:Hide()
    for _, button in ipairs(self.questButtons) do button:Hide(); button:UnlockHighlight() end
    local entries = self.activeGrid == "emotes" and self.db.emotes or self.db.presets
    local count = #entries
    if count == 0 then
        self.selected, self.firstRow = nil, 0
    else
        self.selected = math.max(1, math.min(count, self.selected or 1))
        local row = math.floor((self.selected - 1) / gridColumns)
        local maxFirstRow = math.max(0, math.ceil(count / gridColumns) - gridRows)
        self.firstRow = math.max(0, math.min(self.firstRow or 0, maxFirstRow))
        if row < self.firstRow then self.firstRow = row end
        if row >= self.firstRow + gridRows then self.firstRow = row - gridRows + 1 end
    end
    for i, button in ipairs(self.buttons) do
        local index = self.firstRow * gridColumns + i
        button.presetIndex = index <= count and index or nil
        if button.presetIndex then
            local entry = entries[index]
            button:SetText(self.activeGrid == "emotes" and entry.name or entry)
            button:Show()
        else
            button:Hide()
        end
        if index == self.selected then button:LockHighlight() else button:UnlockHighlight() end
    end
    if self.emptyLabel then
        self.emptyLabel:SetText(self.activeGrid == "emotes"
            and "No emotes. Add one in m_gamepad settings."
            or "No messages. Add one in m_gamepad settings.")
        if count == 0 then self.emptyLabel:Show() else self.emptyLabel:Hide() end
    end
    if self.positionLabel then
        self.positionLabel:SetText(count > gridColumns * gridRows and (self.selected .. " / " .. count) or "")
    end
    if self.previousPage then
        if count > gridColumns * gridRows then self.previousPage:Show(); self.nextPage:Show()
        else self.previousPage:Hide(); self.nextPage:Hide() end
    end
end

function mod:RefreshQuests(preserveSelection)
    local oldQuest = preserveSelection and self.selected and self.quests and self.quests[self.selected]
    local needsSelection = preserveSelection and self.questNeedsSelection
    local quests, seen = {}, {}
    self.questUnavailable = not (C_QuestLog and type(C_QuestLog.GetNumQuestLogEntries) == "function"
        and type(C_QuestLog.GetInfo) == "function")
    if not self.questUnavailable then
        local count = C_QuestLog.GetNumQuestLogEntries() or 0
        for i = 1, count do
            local info = C_QuestLog.GetInfo(i)
            if info and not info.isHeader and type(info.questID) == "number"
                and info.questID > 0 and not seen[info.questID] then
                seen[info.questID] = true
                quests[#quests + 1] = {
                    id = info.questID,
                    title = type(info.title) == "string" and info.title ~= "" and info.title
                        or ("Quest " .. info.questID),
                    level = type(info.level) == "number" and info.level > 0 and math.floor(info.level) or nil,
                }
            end
        end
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

function mod:RefreshPresetEditor()
    if not self.presetEdit then return end
    local isEmote = self.editorGrid == "emotes"
    local entries = isEmote and self.db.emotes or self.db.presets
    local count = #entries
    self.editIndex = count > 0 and math.max(1, math.min(count, self.editIndex or 1)) or nil
    local entry = self.editIndex and entries[self.editIndex]
    local kind = isEmote and "Emote" or "Message"
    self.presetPosition:SetText(self.editIndex and (kind .. " " .. self.editIndex .. " / " .. count)
        or (isEmote and "No emotes" or "No messages"))
    self.presetEdit:SetText(entry and (isEmote and entry.name or entry) or "")
    if isEmote then
        self.emoteTokenLabel:Show()
        self.emoteTokenEdit:Show()
        self.emoteTokenEdit:SetText(entry and entry.token or "")
        self.addPresetButton:SetText("Add emote")
        self.messageEditorTab:UnlockHighlight()
        self.emoteEditorTab:LockHighlight()
    else
        self.emoteTokenLabel:Hide()
        self.emoteTokenEdit:Hide()
        self.addPresetButton:SetText("Add message")
        self.messageEditorTab:LockHighlight()
        self.emoteEditorTab:UnlockHighlight()
    end
    local width = self.editorContent:GetWidth()
    local buttonWidth = math.floor((width - 16) / 3)
    for i, item in ipairs(entries) do
        local button = self.editorButtons[i]
        if not button then
            button = CreateFrame("Button", nil, self.editorContent, "UIPanelButtonTemplate")
            button:SetSize(buttonWidth, 34)
            button:SetPoint("TOPLEFT", ((i - 1) % 3) * (buttonWidth + 8), -math.floor((i - 1) / 3) * 40)
            if button.GetFontString then
                local label = button:GetFontString()
                if label then
                    label:SetWidth(buttonWidth - 12)
                    if label.SetMaxLines then label:SetMaxLines(2) end
                end
            end
            button:SetScript("OnClick", function(clicked)
                self.editIndex = clicked.presetIndex
                if self.presetStatus then self.presetStatus:SetText("") end
                self:RefreshPresetEditor()
            end)
            self.editorButtons[i] = button
        end
        button.presetIndex = i
        button:SetText(isEmote and item.name or item)
        if i == self.editIndex then button:LockHighlight() else button:UnlockHighlight() end
        button:Show()
    end
    for i = count + 1, #self.editorButtons do
        self.editorButtons[i].presetIndex = nil
        self.editorButtons[i]:UnlockHighlight()
        self.editorButtons[i]:Hide()
    end
    local height = math.max(1, math.ceil(count / 3) * 40)
    self.editorContent:SetSize(width, height)
    local scroll = self.editorScroll:GetVerticalScroll()
    local viewport = self.editorScroll:GetHeight()
    if self.editIndex then
        local top = math.floor((self.editIndex - 1) / 3) * 40
        if top < scroll then scroll = top
        elseif top + 34 > scroll + viewport then scroll = top + 34 - viewport end
    end
    self.editorScroll:SetVerticalScroll(math.max(0, math.min(scroll, math.max(0, height - viewport))))
end

function mod:SelectEditorGrid(grid)
    if grid ~= "messages" and grid ~= "emotes" then return end
    if self.editorGrid == grid then return end
    self.editorSelections = self.editorSelections or {}
    self.editorSelections[self.editorGrid or "messages"] = self.editIndex
    self.editorGrid = grid
    self.editIndex = self.editorSelections[grid]
    if self.presetStatus then self.presetStatus:SetText("") end
    self:RefreshPresetEditor()
end

function mod:AddPreset(text)
    if not ValidPreset(text) then return false end
    table.insert(self.db.presets, text)
    if self.editorGrid ~= "emotes" then self.editIndex = #self.db.presets end
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:AddEmote(name, token)
    token = NormalizeEmoteToken(token)
    if not ValidPreset(name) or not token then return false end
    table.insert(self.db.emotes, { name = name, token = token })
    if self.editorGrid == "emotes" then self.editIndex = #self.db.emotes end
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:UpdateEmote(index, name, token)
    token = NormalizeEmoteToken(token)
    if type(index) ~= "number" or index % 1 ~= 0 or not self.db.emotes[index]
        or not ValidPreset(name) or not token then return false end
    self.db.emotes[index] = { name = name, token = token }
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:RemoveEmote(index)
    if type(index) ~= "number" or index % 1 ~= 0 or not self.db.emotes[index] then return false end
    table.remove(self.db.emotes, index)
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:UpdatePreset(index, text)
    if type(index) ~= "number" or index % 1 ~= 0 or not self.db.presets[index] or not ValidPreset(text) then
        return false
    end
    self.db.presets[index] = text
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:RemovePreset(index)
    if type(index) ~= "number" or index % 1 ~= 0 or not self.db.presets[index] then return false end
    table.remove(self.db.presets, index)
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:MoveSelection(dx, dy)
    if not self.enabled or not self.display:IsShown() then return end
    if self.activeGrid == "quests" then
        if dx ~= 0 and self.selected then
            local scroll = self.questObjectivesScroll:GetVerticalScroll() + dx * 40
            local maximum = math.max(0, self.questObjectivesContent:GetHeight() - self.questObjectivesScroll:GetHeight())
            self.questObjectivesScroll:SetVerticalScroll(math.max(0, math.min(scroll, maximum)))
            return
        end
        if #self.quests == 0 or dy == 0 then return end
        if self.selected then
            self.selected = math.max(1, math.min(#self.quests, self.selected + dy))
        else
            self.selected = dy > 0 and 1 or #self.quests
        end
        self.questNeedsSelection = false
        self:RefreshSelection()
        return
    end
    if not self.selected then return end
    local count = self.activeGrid == "emotes" and #self.db.emotes or #self.db.presets
    local row = math.floor((self.selected - 1) / gridColumns)
    local col = (self.selected - 1) % gridColumns
    row = math.max(0, math.min(math.floor((count - 1) / gridColumns), row + dy))
    col = math.max(0, math.min(gridColumns - 1, col + dx))
    self.selected = math.min(count, row * gridColumns + col + 1)
    self:RefreshSelection()
end

function mod:SendSelected()
    if not self.enabled or not self.display:IsShown() or not self.selected then return end
    if self.activeGrid == "emotes" then
        C_ChatInfo.PerformEmote(self.db.emotes[self.selected].token)
    else
        local channel = self.channelChosen and self.channel or GetChannel()
        local message
        if self.activeGrid == "quests" then
            local quest = self.quests[self.selected]
            message = quest and type(GetQuestLink) == "function" and GetQuestLink(quest.id)
            if not message or message == "" then
                self:Print("Quest link is unavailable. Select a current quest and try again.")
                self:RefreshQuests(true)
                return
            end
        else
            message = self.db.presets[self.selected]
        end
        C_ChatInfo.SendChatMessage(message, channel, nil, self.recipient)
    end
    self.display:Hide()
end

function mod:SwitchGrid(direction)
    if not self.enabled or not self.display:IsShown() then return end
    local grids = { "messages", "emotes", "quests" }
    local index = self.activeGrid == "emotes" and 2 or self.activeGrid == "quests" and 3 or 1
    self.activeGrid = grids[((index - 1 + (direction or 1)) % #grids) + 1]
    self.firstRow = 0
    self.gridLabel:SetText(self.activeGrid == "emotes" and "Messages  |  [ Emotes ]  |  Quests"
        or self.activeGrid == "quests" and "Messages  |  Emotes  |  [ Quests ]"
        or "[ Messages ]  |  Emotes  |  Quests")
    if self.activeGrid == "quests" then
        self.questDataRequests = {}
        self:RefreshQuests(false)
    else
        self:RefreshSelection()
    end
    self:RefreshChannel()
end

function mod:HandlePadButton(button)
    if not self.enabled or not self.display:IsShown() then return true end
    if button == "PADDUP" then self:MoveSelection(0, -1)
    elseif button == "PADDDOWN" then self:MoveSelection(0, 1)
    elseif button == "PADDLEFT" then self:MoveSelection(-1, 0)
    elseif button == "PADDRIGHT" then self:MoveSelection(1, 0)
    elseif button == "PAD1" then self:SendSelected()
    elseif button == "PAD2" then self.display:Hide()
    elseif button == "PAD4" then self:CycleChannel()
    elseif button == "PADLSHOULDER" then self:SwitchGrid(-1)
    elseif button == "PADRSHOULDER" then self:SwitchGrid(1)
    else return true end
    return false
end

function mod:CreateDisplay()
    if self.display then return end
    local frame = self:TrackFrame(CreateFrame("Frame", "m_utilsQuickChatFrame", UIParent, "BackdropTemplate"))
    frame:SetSize(450, 345)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame:SetBackdropColor(0.06, 0.05, 0.04, 0.97)
    frame:SetBackdropBorderColor(0.68, 0.53, 0.30)
    frame:Hide()
    if frame.EnableGamePadButton then frame:EnableGamePadButton(true) end
    frame:SetScript("OnGamePadButtonDown", function(_, button) return self:HandlePadButton(button) end)
    table.insert(UISpecialFrames, "m_utilsQuickChatFrame")

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -18)
    title:SetText("Quick Chat")
    self.gridLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    self.gridLabel:SetPoint("TOP", 0, -38)
    local previousGrid = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    previousGrid:SetSize(42, 24)
    previousGrid:SetPoint("TOPLEFT", 20, -32)
    previousGrid:SetText("L1")
    previousGrid:SetScript("OnClick", function() self:SwitchGrid(-1) end)
    local nextGrid = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    nextGrid:SetSize(42, 24)
    nextGrid:SetPoint("TOPRIGHT", -20, -32)
    nextGrid:SetText("R1")
    nextGrid:SetScript("OnClick", function() self:SwitchGrid(1) end)
    self.channelLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.channelLabel:SetPoint("TOP", 0, -59)
    local hint = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOM", 0, 16)
    hint:SetText("L1 / R1: tab   D-pad: select   A: use   B: back   Y: chat")
    self.emptyLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.emptyLabel:SetPoint("TOP", 0, -140)
    self.emptyLabel:SetText("No messages. Add one in m_gamepad settings.")
    self.questObjectivesHeading = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    self.questObjectivesHeading:SetPoint("TOPLEFT", 25, -220)
    self.questObjectivesHeading:SetText("Objectives (D-pad left/right to scroll)")
    self.questObjectivesScroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    self.questObjectivesScroll:SetPoint("TOPLEFT", 25, -242)
    self.questObjectivesScroll:SetSize(385, 100)
    self.questObjectivesContent = CreateFrame("Frame", nil, self.questObjectivesScroll)
    self.questObjectivesContent:SetSize(385, 100)
    self.questObjectivesScroll:SetScrollChild(self.questObjectivesContent)
    self.questObjectivesText = self.questObjectivesContent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.questObjectivesText:SetPoint("TOPLEFT", 0, 0)
    self.questObjectivesText:SetWidth(385)
    self.questObjectivesText:SetJustifyH("LEFT")
    self.questObjectivesText:SetWordWrap(true)
    if self.questObjectivesText.SetNonSpaceWrap then self.questObjectivesText:SetNonSpaceWrap(true) end
    self.questObjectivesHeading:Hide()
    self.questObjectivesScroll:Hide()
    self.positionLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.positionLabel:SetPoint("BOTTOM", 0, 34)
    self.previousPage = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    self.previousPage:SetSize(42, 24)
    self.previousPage:SetPoint("BOTTOMLEFT", 20, 12)
    self.previousPage:SetText("<")
    self.previousPage:SetScript("OnClick", function()
        self:MoveSelection(0, self.activeGrid == "quests" and -3 or -gridRows)
    end)
    self.nextPage = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    self.nextPage:SetSize(42, 24)
    self.nextPage:SetPoint("BOTTOMRIGHT", -20, 12)
    self.nextPage:SetText(">")
    self.nextPage:SetScript("OnClick", function()
        self:MoveSelection(0, self.activeGrid == "quests" and 3 or gridRows)
    end)
    self.buttons = {}
    for i = 1, gridColumns * gridRows do
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(128, 36)
        button:SetPoint("TOPLEFT", 25 + ((i - 1) % gridColumns) * 136,
            -82 - math.floor((i - 1) / gridColumns) * 44)
        if button.GetFontString then
            local label = button:GetFontString()
            if label then
                label:SetWidth(116)
                if label.SetMaxLines then label:SetMaxLines(2) end
            end
        end
        button:SetScript("OnClick", function(button)
            self.selected = button.presetIndex
            self:SendSelected()
        end)
        self.buttons[i] = button
    end
    self.questButtons = {}
    for i = 1, 3 do
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(400, 36)
        button:SetPoint("TOPLEFT", 25, -82 - (i - 1) * 44)
        if button.GetFontString then
            local label = button:GetFontString()
            if label then
                label:SetWidth(388)
                if label.SetMaxLines then label:SetMaxLines(1) end
            end
        end
        button:SetScript("OnClick", function(clicked)
            if not clicked.questIndex then return end
            self.selected, self.questNeedsSelection = clicked.questIndex, false
            self:SendSelected()
        end)
        button:SetScript("OnEnter", function(hovered)
            if not hovered.questIndex or not self.enabled or not self.display:IsShown() then return end
            self.selected, self.questNeedsSelection = hovered.questIndex, false
            self:RefreshSelection()
        end)
        button:Hide()
        self.questButtons[i] = button
    end
    self.display = frame
end

function mod:ToggleQuickChat()
    if not self.enabled then return end
    if self.display:IsShown() then
        self.display:Hide()
    else
        self.selected, self.firstRow = 1, 0
        self.activeGrid = "messages"
        self.channel, self.recipient, self.channelChosen = GetChannel(), nil, false
        self.gridLabel:SetText("[ Messages ]  |  Emotes  |  Quests")
        self:RefreshSelection()
        self:RefreshChannel()
        self.display:Show()
    end
end

function mod:PickupQuickChat()
    if not self.enabled then self:Print("Enable m_gamepad first."); return end
    if InCombatLockdown() then self:Print("Drag the Quick Chat macro outside combat."); return end
    local accountCount, characterCount = GetNumMacros()
    local accountMax = MAX_ACCOUNT_MACROS or 120
    local found
    for i = 1, accountMax + characterCount do
        if i <= accountCount or i > accountMax then
            local name, _, body = GetMacroInfo(i)
            if name == macroName then
                if body ~= macroBody then
                    self:Print("A different macro named " .. macroName .. " already exists. Rename it first.")
                    return
                end
                found = i
            end
        end
    end
    if not found then
        local ok, result = pcall(CreateMacro, macroName, icon, macroBody, true)
        if not ok or type(result) ~= "number" or result <= 0 then
            self:Print("Could not create the Quick Chat character macro. Check your macro slots.")
            return
        end
        found = result
    end
    PickupMacro(found)
end

function mod:OnEnable()
    self:InitPresets()
    self:CreateDisplay()
    self.whisperSenders = self.whisperSenders or {}
    self:RegisterSlashCommand("quickchat", function(self) self:ToggleQuickChat() end)
    self:RegisterEvent("GROUP_ROSTER_UPDATE", function(self)
        if self.display:IsShown() and not self.channelChosen then
            self.channel, self.recipient = GetChannel(), nil
            self:RefreshChannel()
        end
    end)
    self:RegisterEvent("CHAT_MSG_WHISPER", function(self, _, _, sender) self:RememberWhisper(sender) end)
    self:RegisterEvent("QUEST_LOG_UPDATE", function(self)
        if self.display:IsShown() and self.activeGrid == "quests" then self:RefreshQuests(true) end
    end)
    self:RegisterEvent("QUEST_DATA_LOAD_RESULT", function(self, _, questID, success)
        if self.questDataRequests and self.questDataRequests[questID] == "pending" then
            self.questDataRequests[questID] = success and "loaded" or "failed"
            local quest = self.selected and self.quests and self.quests[self.selected]
            if self.display:IsShown() and self.activeGrid == "quests" and quest and quest.id == questID then
                self:RefreshQuestObjectives(quest)
            end
        end
    end)
end

function mod:OnDisable()
    if self.display then self.display:Hide() end
end

function mod:BuildConfigUI(parent, offset)
    self:InitPresets()
    local open = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    open:SetSize(140, 32)
    open:SetPoint("TOPLEFT", 24, offset)
    open:SetText("Quick Chat")
    open:SetScript("OnClick", function() self:ToggleQuickChat() end)

    local drag = CreateFrame("Button", nil, parent)
    drag:SetSize(32, 32)
    drag:SetPoint("LEFT", open, "RIGHT", 12, 0)
    local texture = drag:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints()
    texture:SetTexture("Interface\\Icons\\" .. icon)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() self:PickupQuickChat() end)
    drag:SetScript("OnClick", function() self:PickupQuickChat() end)

    local heading = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    heading:SetPoint("TOPLEFT", 24, offset - 52)
    heading:SetText("Quick Chat grid settings")
    self.editorGrid = "messages"
    self.messageEditorTab = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    self.messageEditorTab:SetSize(110, 26)
    self.messageEditorTab:SetPoint("TOPLEFT", 24, offset - 75)
    self.messageEditorTab:SetText("Messages")
    self.messageEditorTab:SetScript("OnClick", function() self:SelectEditorGrid("messages") end)
    self.emoteEditorTab = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    self.emoteEditorTab:SetSize(110, 26)
    self.emoteEditorTab:SetPoint("TOPLEFT", 144, offset - 75)
    self.emoteEditorTab:SetText("Emotes")
    self.emoteEditorTab:SetScript("OnClick", function() self:SelectEditorGrid("emotes") end)
    self.editorScroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    self.editorScroll:SetPoint("TOPLEFT", 24, offset - 108)
    self.editorScroll:SetSize(parent:GetWidth() - 80, 125)
    self.editorContent = CreateFrame("Frame", nil, self.editorScroll)
    self.editorContent:SetSize(self.editorScroll:GetWidth(), 1)
    self.editorScroll:SetScrollChild(self.editorContent)
    self.editorButtons = {}
    self.presetPosition = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.presetPosition:SetPoint("TOPLEFT", 24, offset - 242)

    self.presetEdit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    self.presetEdit:SetSize(370, 28)
    self.presetEdit:SetPoint("TOPLEFT", 30, offset - 264)
    self.presetEdit:SetAutoFocus(false)
    if self.presetEdit.SetMaxLetters then self.presetEdit:SetMaxLetters(255) end
    self.presetEdit:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    self.presetEdit:SetScript("OnHide", function(box) box:ClearFocus() end)
    self.emoteTokenLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.emoteTokenLabel:SetPoint("TOPLEFT", 430, offset - 242)
    self.emoteTokenLabel:SetText("Emote token")
    self.emoteTokenEdit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    self.emoteTokenEdit:SetSize(150, 28)
    self.emoteTokenEdit:SetPoint("TOPLEFT", 436, offset - 264)
    self.emoteTokenEdit:SetAutoFocus(false)
    if self.emoteTokenEdit.SetMaxLetters then self.emoteTokenEdit:SetMaxLetters(64) end
    self.emoteTokenEdit:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    self.emoteTokenEdit:SetScript("OnHide", function(box) box:ClearFocus() end)
    self.presetStatus = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.presetStatus:SetPoint("TOPLEFT", 24, offset - 338)
    local function action(label, x, callback)
        local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        button:SetSize(110, 28)
        button:SetPoint("TOPLEFT", x, offset - 301)
        button:SetText(label)
        button:SetScript("OnClick", function()
            local ok = callback()
            self.presetStatus:SetText(ok and "" or (self.editorGrid == "emotes"
                and "Enter a non-empty label and emote token (letters, numbers or underscores)."
                or "Select a message and enter non-empty text of at most 255 bytes."))
        end)
        return button
    end
    self.savePresetButton = action("Save changes", 24, function()
        if self.editorGrid == "emotes" then
            return self:UpdateEmote(self.editIndex, self.presetEdit:GetText(), self.emoteTokenEdit:GetText())
        end
        return self:UpdatePreset(self.editIndex, self.presetEdit:GetText())
    end)
    self.addPresetButton = action("Add message", 144, function()
        if self.editorGrid == "emotes" then
            return self:AddEmote(self.presetEdit:GetText(), self.emoteTokenEdit:GetText())
        end
        return self:AddPreset(self.presetEdit:GetText())
    end)
    self.removePresetButton = action("Remove", 264, function()
        if self.editorGrid == "emotes" then return self:RemoveEmote(self.editIndex) end
        return self:RemovePreset(self.editIndex)
    end)
    self:RefreshPresetEditor()

    local help = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    help:SetPoint("TOPLEFT", 24, offset - 364)
    help:SetWidth(parent:GetWidth() - 48)
    help:SetJustifyH("LEFT")
    help:SetText("Select Messages or Emotes, then select an entry to edit, add or remove. "
        .. "Emotes need a WoW token, such as WAVE, DANCE or BYE; not every slash alias is a token. "
        .. "Both grids are saved per character.\n\n"
        .. "Drag the chat icon to an action bar, or click it and then click an action slot. "
        .. "This creates a character macro when needed; macro creation and pickup require being out of combat.\n\n"
        .. "For direct gamepad access, assign Open Quick Chat in WoW's key bindings under m_utils Gamepad. "
        .. "L1 and R1 switch between messages, emotes and quests. D-pad selects, A uses the selection, "
        .. "B cancels, and Y cycles chat destinations for messages and quest links. You can also click a choice.\n\n"
        .. "Quick Chat defaults to raid, party, or say. Y cycles say, party, raid, and the last "
        .. "three players who whispered you this session while the module was enabled.")
end
