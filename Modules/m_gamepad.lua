local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_gamepad",
    description = "Quick Chat preset messages for gamepad and action bars",
    defaultEnabled = true,
    requiresOutOfCombat = true,
})

local defaultPresets = {
    "Hello!", "Thanks!", "OK!",
    "Ready!", "Great!", "Congratulations!",
    "Yes!", "No!", "I'm on a gamepad and can only use preset messages.",
    "On my way!", { text = "Out of mana!", emote = "OOM" }, "Goodbye!",
    "Please wait!", "Pulling now!", "Watch out!",
    "Can someone resurrect me?", "Sorry!", "Well played!",
    "Invite, please!", "Need help!", "One moment",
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
local wheelSlots = 8
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

function mod:GetWheelPosition(slot)
    local angle = (slot - 1) * 2 * math.pi / wheelSlots
    return 150 * math.sin(angle), 150 * math.cos(angle)
end

BINDING_HEADER_MUTILS_GAMEPAD = "m_utils Gamepad"
BINDING_NAME_MUTILS_QUICK_CHAT = "Open Quick Chat"

local function GetChannel()
    return IsInRaid() and "RAID" or IsInGroup() and "PARTY" or "SAY"
end

function mod:RefreshChannel()
    if self.activeGrid == "emotes" then
        self.channelLabel:SetText("Emotes use your current target")
        return
    elseif self.activeGrid == "macros" then
        local assigned = self.selected and self.db.macros[self.selected]
        self.channelLabel:SetText((self.macroCombat or InCombatLockdown()) and "Macros unavailable in combat"
            or assigned and not self:ResolveMacro(assigned) and "Macro changed or missing; reassign it in settings"
            or "Select a macro and press A or R3, or click a macro")
        return
    end
    local text = self.channel
    if self.recipient then
        text = "Whisper: " .. self.recipient .. (self.targetRecipient and " (target)" or "")
    end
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

function mod:RememberTarget()
    if type(UnitExists) ~= "function" or not UnitExists("target")
        or type(UnitIsPlayer) ~= "function" or not UnitIsPlayer("target")
        or type(GetUnitName) ~= "function" then return end
    local name = GetUnitName("target")
    if type(name) ~= "string" or not name:find("%S") or name == UNKNOWNOBJECT or name == UNKNOWN then return end
    self.lastTarget = name
end

function mod:CycleChannel()
    if not self.enabled or not self.display:IsShown()
        or self.activeGrid == "emotes" or self.activeGrid == "macros" then return end
    self:RememberTarget()
    local choices = {
        { channel = "SAY" }, { channel = "PARTY" }, { channel = "RAID" },
    }
    local seen = {}
    if self.lastTarget then
        choices[#choices + 1] = { channel = "WHISPER", recipient = self.lastTarget, isTarget = true }
        seen[self.lastTarget:lower()] = true
    end
    for _, sender in ipairs(self.whisperSenders) do
        if not seen[sender:lower()] then
            choices[#choices + 1] = { channel = "WHISPER", recipient = sender }
            seen[sender:lower()] = true
        end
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
    self.targetRecipient = nextChoice.isTarget == true
    self.channelChosen = true
    self:RefreshChannel()
end

function mod:InitPresets()
    if type(self.db.presets) ~= "table" then
        self.db.presets = {}
        for i, entry in ipairs(defaultPresets) do
            self.db.presets[i] = type(entry) == "table" and { text = entry.text, emote = entry.emote } or entry
        end
    end
    if type(self.db.emotes) ~= "table" then
        self.db.emotes = {}
        for i, emote in ipairs(defaultEmotes) do
            self.db.emotes[i] = { name = emote.name, token = emote.token }
        end
    end
end

function mod:ResetQuickChat()
    self.db.presets, self.db.emotes = nil, nil
    self:InitPresets()
    self.editIndex, self.editorSelections = nil, nil
    self:RefreshSelection()
    self:RefreshPresetEditor()
end

function mod:CancelQuickChatReset()
    self.resetQuickChatPending = false
    if self.resetQuickChatButton then self.resetQuickChatButton:SetText("Reset both grids") end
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

local function MessageText(entry)
    return type(entry) == "table" and entry.text or entry
end

local function MessageEmote(entry)
    return type(entry) == "table" and entry.emote or nil
end

local function MakeMessage(text, emote)
    if not ValidPreset(text) then return nil end
    if emote == nil or emote == "" then return text end
    local token = NormalizeEmoteToken(emote)
    if not token then return nil end
    return { text = text, emote = token }
end

function mod:GetEmoteOptions()
    local tokens = {}
    local function add(token, label)
        token = NormalizeEmoteToken(token)
        if token and token ~= "UNUSED" then tokens[token] = tokens[token] or label or token end
    end
    add("OOM")
    for _, emote in ipairs(defaultEmotes) do add(emote.token, emote.name .. " (" .. emote.token .. ")") end
    for _, emote in ipairs(self.db.emotes) do add(emote.token, emote.name .. " (" .. emote.token .. ")") end
    for _, entry in ipairs(self.db.presets) do add(MessageEmote(entry)) end
    if type(MAXEMOTEINDEX) == "number" then
        for i = 1, MAXEMOTEINDEX do
            local token, command = _G["EMOTE" .. i .. "_TOKEN"], _G["EMOTE" .. i .. "_CMD1"]
            if token then
                add(token, type(command) == "string" and (command .. " (" .. token .. ")") or token)
            end
        end
    end
    local options = {}
    for token, label in pairs(tokens) do options[#options + 1] = { token = token, label = label } end
    table.sort(options, function(a, b) return a.token < b.token end)
    return options
end

local function SetDropdownText(dropdown, text)
    if dropdown.OverrideText then dropdown:OverrideText(text) else dropdown:SetDefaultText(text) end
end

function mod:SetEmoteToken(token, custom)
    self.emoteTokenEdit:SetText(token or "")
    SetDropdownText(self.emoteTokenDropdown, token and token ~= "" and token or "No emote")
    if custom then
        self.emoteTokenEdit:Show()
        self.emoteTokenEdit:SetFocus()
    else
        self.emoteTokenEdit:Hide()
    end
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
        self.display:SetBackdropColor(0.06, 0.05, 0.04, 0.97)
        self.display:SetBackdropBorderColor(0.68, 0.53, 0.30)
        self.wheelBackground:Hide()
        self.wheelHeader:Hide()
        self.wheelFooter:Hide()
        self.wheelHighlight:Hide()
        self.wheelCenter:Hide()
        self.wheelDetail:Hide()
        self.hint:SetText("L1 / R1: tab   D-pad: select / scroll   A / R3: use   B: back   Y: chat")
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
        self:SyncMacroControls()
        return
    end
    self.display:SetSize(560, 650)
    self.display:SetBackdropColor(0, 0, 0, 0)
    self.display:SetBackdropBorderColor(0, 0, 0, 0)
    self.wheelBackground:Show()
    self.wheelHeader:Show()
    self.wheelFooter:Show()
    self.wheelCenter:Show()
    self.wheelDetail:Show()
    self.hint:SetText(self.db.sendOnRelease ~= false and self.activeGrid ~= "macros"
        and "L1 / R1: tab   Stick: select / release to send   D-pad: page   A / R3: use   B: back"
        or "L1 / R1: tab   Right stick: select   D-pad: page   A / R3: use   B: back   Y: chat")
    self.questObjectivesHeading:Hide()
    self.questObjectivesScroll:Hide()
    for _, button in ipairs(self.questButtons) do button:Hide(); button:UnlockHighlight() end
    local entries = self.activeGrid == "emotes" and self.db.emotes
        or self.activeGrid == "macros" and self.db.macros or self.db.presets
    local count = #entries
    if count == 0 then
        self.selected, self.firstRow = nil, 0
    else
        self.firstRow = math.max(0, math.min(self.firstRow or 0, math.floor((count - 1) / wheelSlots)))
        if self.selected then
            self.selected = math.max(1, math.min(count, self.selected))
            self.firstRow = math.floor((self.selected - 1) / wheelSlots)
        end
    end
    for i, button in ipairs(self.buttons) do
        local index = self.firstRow * wheelSlots + i
        button.presetIndex = index <= count and index or nil
        if button.presetIndex then
            local entry = entries[index]
            local label = (self.activeGrid == "emotes" or self.activeGrid == "macros") and entry.name or MessageText(entry)
            if self.activeGrid == "macros" and not self.macroCombat and not InCombatLockdown()
                and not self:ResolveMacro(entry) then label = label .. " (unavailable)" end
            button:SetText(label)
            if self.activeGrid == "macros" and entry.icon then
                button.icon:SetTexture(entry.icon)
                button.icon:Show()
                button.label:ClearAllPoints()
                button.label:SetPoint("TOP", button.icon, "BOTTOM", 0, -2)
            else
                button.icon:Hide()
                button.label:ClearAllPoints()
                button.label:SetPoint("CENTER")
            end
            button:Show()
        else
            button:Hide()
        end
        if index == self.selected then button:LockHighlight() else button:UnlockHighlight() end
    end
    local selected = self.selected and entries[self.selected]
    local selectedText = selected and ((self.activeGrid == "emotes" or self.activeGrid == "macros")
        and selected.name or MessageText(selected)) or ""
    self.wheelCenter:SetText(selectedText)
    self.wheelDetail:SetText(selectedText)
    if selected then
        local slot = self.selected - self.firstRow * wheelSlots
        local x, y = self:GetWheelPosition(slot)
        self.wheelHighlight:ClearAllPoints()
        self.wheelHighlight:SetPoint("CENTER", self.wheelBackground, "CENTER", x, y)
        self.wheelHighlight:SetRotation(-math.pi - (slot - 1) * 2 * math.pi / wheelSlots)
        self.wheelHighlight:Show()
    else
        self.wheelHighlight:Hide()
    end
    if self.emptyLabel then
        self.emptyLabel:SetText(self.activeGrid == "emotes" and "No emotes. Add one in m_gamepad settings."
            or self.activeGrid == "macros" and "No macros. Assign one in m_gamepad settings."
            or "No messages. Add one in m_gamepad settings.")
        if count == 0 then self.emptyLabel:Show() else self.emptyLabel:Hide() end
    end
    if self.positionLabel then
        self.positionLabel:SetText(count > wheelSlots
            and ("Page " .. (self.firstRow + 1) .. " / " .. math.ceil(count / wheelSlots)) or "")
    end
    if self.previousPage then
        if count > wheelSlots then self.previousPage:Show(); self.nextPage:Show()
        else self.previousPage:Hide(); self.nextPage:Hide() end
    end
    self:SyncMacroControls()
    if self.activeGrid == "macros" then self:RefreshChannel() end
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
    local isMacro = self.editorGrid == "macros"
    local entries = isEmote and self.db.emotes or isMacro and self.db.macros or self.db.presets
    local count = #entries
    self.editIndex = count > 0 and math.max(1, math.min(count, self.editIndex or 1)) or nil
    local entry = self.editIndex and entries[self.editIndex]
    local kind = isEmote and "Emote" or isMacro and "Macro" or "Message"
    self.presetPosition:SetText(self.editIndex and (kind .. " " .. self.editIndex .. " / " .. count)
        or (isEmote and "No emotes" or isMacro and "No macros" or "No messages"))
    if isMacro then
        self.presetEdit:Hide()
        self.emoteTokenLabel:Hide()
        self.emotePrivacy:Hide()
        self.emoteTokenDropdown:Hide()
        self.emoteTokenEdit:Hide()
        self.macroDropdown:Show()
        local index = entry and not InCombatLockdown() and self:ResolveMacro(entry)
        self.macroDraft = index and {
            index = index, scope = entry.scope, name = entry.name, icon = entry.icon, body = entry.body,
        } or nil
        SetDropdownText(self.macroDropdown, entry and (index and entry.name or (entry.name .. " (unavailable)"))
            or "Choose a macro")
        self.addPresetButton:SetText("Add macro")
        self.savePresetButton:SetText("Replace")
        self.resetQuickChatButton:Hide()
    else
        self.macroDropdown:Hide()
        self.presetEdit:Show()
        self.emoteTokenLabel:SetText(isEmote and "Emote token" or "Optional emote")
        self.emoteTokenLabel:Show()
        self.emotePrivacy:Show()
        self.emoteTokenDropdown:Show()
        self.presetEdit:SetText(entry and (isEmote and entry.name or MessageText(entry)) or "")
        self:SetEmoteToken(entry and (isEmote and entry.token or MessageEmote(entry)))
        self.addPresetButton:SetText(isEmote and "Add emote" or "Add message")
        self.savePresetButton:SetText("Save changes")
        self.resetQuickChatButton:Show()
    end
    if self.editorGrid == "messages" then self.messageEditorTab:LockHighlight() else self.messageEditorTab:UnlockHighlight() end
    if isEmote then self.emoteEditorTab:LockHighlight() else self.emoteEditorTab:UnlockHighlight() end
    if isMacro then self.macroEditorTab:LockHighlight() else self.macroEditorTab:UnlockHighlight() end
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
                self:CancelQuickChatReset()
                self.editIndex = clicked.presetIndex
                if self.presetStatus then self.presetStatus:SetText("") end
                self:RefreshPresetEditor()
            end)
            self.editorButtons[i] = button
        end
        button.presetIndex = i
        local label = (isEmote or isMacro) and item.name or MessageText(item)
        if isMacro and not InCombatLockdown() and not self:ResolveMacro(item) then label = label .. " (unavailable)" end
        button:SetText(label)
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
    if grid ~= "messages" and grid ~= "emotes" and grid ~= "macros" then return end
    if self.editorGrid == grid then return end
    self:CancelQuickChatReset()
    self.editorSelections = self.editorSelections or {}
    self.editorSelections[self.editorGrid or "messages"] = self.editIndex
    self.editorGrid = grid
    self.editIndex = self.editorSelections[grid]
    if self.presetStatus then self.presetStatus:SetText("") end
    self:RefreshPresetEditor()
end

function mod:AddPreset(text, emote)
    local entry = MakeMessage(text, emote)
    if not entry then return false end
    table.insert(self.db.presets, entry)
    if self.editorGrid == "messages" then self.editIndex = #self.db.presets end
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

function mod:UpdatePreset(index, text, emote)
    local entry = MakeMessage(text, emote)
    if type(index) ~= "number" or index % 1 ~= 0 or not self.db.presets[index] or not entry then
        return false
    end
    self.db.presets[index] = entry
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
    self.stickSelection = nil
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
    local count = self.activeGrid == "emotes" and #self.db.emotes
        or self.activeGrid == "macros" and #self.db.macros or #self.db.presets
    if count == 0 then return end
    if dx ~= 0 then
        local page = math.max(0, math.min(math.floor((count - 1) / wheelSlots), self.firstRow + dx))
        if page ~= self.firstRow then self.firstRow, self.selected = page, nil end
    elseif dy ~= 0 then
        local first = self.firstRow * wheelSlots + 1
        local last = math.min(count, first + wheelSlots - 1)
        self.selected = self.selected and math.max(first, math.min(last, self.selected + dy))
            or (dy > 0 and first or last)
    end
    self:RefreshSelection()
end

function mod:HandlePadStick(stick, x, y, len)
    if not self.enabled or not self.display:IsShown() or self.activeGrid == "quests" then return true end
    if stick == "Camera" then return false end
    if stick ~= "Right" and stick ~= "RightStick" then return true end
    local selected
    if len and len >= 0.3 then
        local angle = atan2(x, y)
        local slot = math.floor((angle / (2 * math.pi) * wheelSlots) + 0.5) % wheelSlots + 1
        local entries = self.activeGrid == "emotes" and self.db.emotes
            or self.activeGrid == "macros" and self.db.macros or self.db.presets
        local index = self.firstRow * wheelSlots + slot
        if index <= #entries then selected = index end
        self.stickSelection = selected
    else
        local armed = self.stickSelection
        self.stickSelection = nil
        if armed and armed == self.selected and self.db.sendOnRelease ~= false
            and (self.activeGrid == "messages" or self.activeGrid == "emotes") then
            self:SendSelected()
            return false
        end
    end
    if selected ~= self.selected then
        self.selected = selected
        self:RefreshSelection()
    end
    return false
end

function mod:SendSelected()
    if not self.enabled or not self.display:IsShown() or not self.selected then return end
    if self.activeGrid == "macros" then
        self:Print("Select a macro and press A or R3, or click a macro; macros work outside combat only.")
        return
    end
    if self.activeGrid == "emotes" then
        C_ChatInfo.PerformEmote(self.db.emotes[self.selected].token)
    else
        local channel = self.channelChosen and self.channel or GetChannel()
        local message, emote
        if self.activeGrid == "quests" then
            local quest = self.quests[self.selected]
            message = quest and type(GetQuestLink) == "function" and GetQuestLink(quest.id)
            if not message or message == "" then
                self:Print("Quest link is unavailable. Select a current quest and try again.")
                self:RefreshQuests(true)
                return
            end
        else
            local entry = self.db.presets[self.selected]
            message, emote = MessageText(entry), MessageEmote(entry)
        end
        C_ChatInfo.SendChatMessage(message, channel, nil, self.recipient)
        if emote then
            local ok = type(C_ChatInfo.PerformEmote) == "function" and pcall(C_ChatInfo.PerformEmote, emote)
            if not ok then self:Print("Message sent, but the emote could not be performed.") end
        end
    end
    self.display:Hide()
end

function mod:SwitchGrid(direction)
    if not self.enabled or not self.display:IsShown() then return end
    self.stickSelection = nil
    local grids = { "messages", "emotes", "quests", "macros" }
    local index = self.activeGrid == "emotes" and 2 or self.activeGrid == "quests" and 3
        or self.activeGrid == "macros" and 4 or 1
    self.activeGrid = grids[((index - 1 + (direction or 1)) % #grids) + 1]
    self.firstRow, self.selected = 0, nil
    self.gridLabel:SetText(self.activeGrid == "emotes" and "Messages | [ Emotes ] | Quests | Macros"
        or self.activeGrid == "quests" and "Messages | Emotes | [ Quests ] | Macros"
        or self.activeGrid == "macros" and "Messages | Emotes | Quests | [ Macros ]"
        or "[ Messages ] | Emotes | Quests | Macros")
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
    elseif (button == "PAD1" or button == "PADRSTICK") and self.activeGrid == "macros" then
        if self.macroReady and not self.macroCombat and not InCombatLockdown()
            and self:ResolveMacro(self.db.macros[self.selected]) == self.macroIndex then return true end
        self:SyncMacroControls()
        self:Print("Macro unavailable. Configure and run macros outside combat.")
    elseif button == "PAD1" or button == "PADRSTICK" then self:SendSelected()
    elseif button == "PAD2" then self.display:Hide()
    elseif button == "PAD4" then self:CycleChannel()
    elseif button == "PADLSHOULDER" then self:SwitchGrid(-1)
    elseif button == "PADRSHOULDER" then self:SwitchGrid(1)
    else return true end
    return false
end

function mod:CreateWheelStickReceiver(display, blocksCamera, onStick)
    local receiver = CreateFrame("Frame", nil, display)
    if not receiver.EnableGamePadStick or not receiver.SetPropagateKeyboardInput then return end
    receiver:SetFrameLevel(display:GetFrameLevel() + 1)
    receiver:SetPropagateKeyboardInput(true)
    receiver:EnableGamePadStick(true)

    local blocker = CreateFrame("Frame", nil, receiver)
    blocker:SetFrameStrata("TOOLTIP")
    blocker:SetPropagateKeyboardInput(false)
    blocker:EnableGamePadStick(true)
    blocker:Hide()
    local seenLeft, blockPending

    local function route(stick, x, y, len)
        if stick == "Left" or stick == "LeftStick" then
            seenLeft = true
        elseif stick == "Movement" and blockPending then
            blockPending = nil
            blocker:Show()
        elseif (stick == "Right" or stick == "RightStick") and len and len > 0
            and blocksCamera() then
            -- The client dispatches raw sticks before their Movement/Camera counterparts.
            -- Let Movement propagate before blocking the corresponding Camera event.
            if seenLeft then blockPending = true else blocker:Show() end
        end
        if onStick then return onStick(stick, x, y, len) end
        return true
    end
    receiver:SetScript("OnGamePadStick", function(_, ...) return route(...) end)
    blocker:SetScript("OnGamePadStick", function(_, stick, ...)
        if stick == "Camera" then
            blocker:Hide()
        elseif stick == "Left" or stick == "LeftStick" or stick == "Right" or stick == "RightStick" then
            route(stick, ...)
        end
    end)
    local function resetRouting()
        seenLeft, blockPending = nil, nil
        blocker:Hide()
    end
    receiver:SetScript("OnUpdate", resetRouting)
    display:HookScript("OnHide", resetRouting)
    return receiver, blocker
end

function mod:CreateStickControls()
    if self.stickReceiver or InCombatLockdown() then return end
    self.stickReceiver, self.stickBlocker = self:CreateWheelStickReceiver(self.display,
        function() return self.activeGrid ~= "quests" end,
        function(...) return self:HandlePadStick(...) end)
end

function mod:CreateDisplay()
    if self.display then return end
    local frame = self:TrackFrame(CreateFrame("Frame", "m_utilsQuickChatFrame", UIParent, "BackdropTemplate"))
    frame:SetSize(560, 650)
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
    frame:SetScript("OnHide", function()
        self.stickSelection = nil
        self:SyncMacroControls()
    end)
    if not InCombatLockdown() then
        if frame.EnableGamePadButton then frame:EnableGamePadButton(true); self.padEnabled = true end
    end
    frame:SetScript("OnGamePadButtonDown", function(_, button) return self:HandlePadButton(button) end)
    table.insert(UISpecialFrames, "m_utilsQuickChatFrame")

    self.wheelBackground = frame:CreateTexture(nil, "BACKGROUND")
    self.wheelBackground:SetAtlas("gamepad-radial-menu-wheelbg", true)
    self.wheelBackground:SetPoint("CENTER")
    self.wheelHeader = frame:CreateTexture(nil, "BACKGROUND")
    self.wheelHeader:SetAtlas("gamepad-radial-menu-toptext", true)
    self.wheelHeader:SetPoint("TOP", 0, -20)
    self.wheelFooter = frame:CreateTexture(nil, "BACKGROUND")
    self.wheelFooter:SetAtlas("gamepad-radial-menu-bottomtext", true)
    self.wheelFooter:SetPoint("TOP", frame, "CENTER", 0, -225)
    self.wheelHighlight = frame:CreateTexture(nil, "ARTWORK")
    self.wheelHighlight:SetAtlas("gamepad-radial-menu-selected", true)
    self.wheelHighlight:Hide()
    self.wheelCenter = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    self.wheelCenter:SetPoint("CENTER")
    self.wheelCenter:SetSize(125, 95)
    self.wheelCenter:SetJustifyH("CENTER")
    self.wheelCenter:SetWordWrap(true)
    if self.wheelCenter.SetMaxLines then self.wheelCenter:SetMaxLines(5) end
    self.wheelDetail = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.wheelDetail:SetPoint("TOP", frame, "CENTER", 0, -235)
    self.wheelDetail:SetSize(500, 48)
    self.wheelDetail:SetJustifyH("CENTER")
    self.wheelDetail:SetWordWrap(true)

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
    self.hint = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.hint:SetPoint("BOTTOM", 0, 16)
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
        if self.activeGrid == "quests" then self:MoveSelection(0, -3) else self:MoveSelection(-1, 0) end
    end)
    self.nextPage = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    self.nextPage:SetSize(42, 24)
    self.nextPage:SetPoint("BOTTOMRIGHT", -20, 12)
    self.nextPage:SetText(">")
    self.nextPage:SetScript("OnClick", function()
        if self.activeGrid == "quests" then self:MoveSelection(0, 3) else self:MoveSelection(1, 0) end
    end)
    self.buttons = {}
    for i = 1, wheelSlots do
        local button = CreateFrame("Button", nil, frame)
        button:SetSize(100, 54)
        local x, y = self:GetWheelPosition(i)
        button:SetPoint("CENTER", frame, "CENTER", x, y)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(30, 30)
        button.icon:SetPoint("CENTER", 0, 9)
        button.icon:Hide()
        button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        button.label:SetSize(96, 42)
        button.label:SetPoint("CENTER")
        button.label:SetJustifyH("CENTER")
        button.label:SetWordWrap(true)
        if button.label.SetMaxLines then button.label:SetMaxLines(2) end
        button:SetFontString(button.label)
        button:SetScript("OnClick", function(button)
            self.selected = button.presetIndex
            if self.activeGrid == "macros" then self:RefreshSelection() else self:SendSelected() end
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
    if self.bar8Display and self.bar8Display:IsShown() then return end
    if self.display:IsShown() then
        self.display:Hide()
    else
        self.selected, self.firstRow = nil, 0
        self.activeGrid = "messages"
        self.channel, self.recipient, self.channelChosen, self.targetRecipient = GetChannel(), nil, false, false
        self.gridLabel:SetText("[ Messages ] | Emotes | Quests | Macros")
        self:RefreshSelection()
        self:RefreshChannel()
        self.display:Show()
    end
end

function mod:PickupQuickChat()
    self:PickupWheelMacro(macroName, macroBody, icon, "Quick Chat")
end

function mod:PickupWheelMacro(macroName, macroBody, macroIcon, label, previousName)
    if not self.enabled then self:Print("Enable m_gamepad first."); return end
    if InCombatLockdown() then self:Print("Drag the " .. label .. " macro outside combat."); return end
    local accountCount, characterCount = GetNumMacros()
    local accountMax = MAX_ACCOUNT_MACROS or 120
    local found, foundBody, previous
    for i = 1, accountMax + characterCount do
        if i <= accountCount or i > accountMax then
            local name, _, body = GetMacroInfo(i)
            if name == macroName then
                if body == macroBody then
                    found, foundBody = i, body
                    break
                elseif not found then
                    found, foundBody = i, body
                end
            elseif previousName and name == previousName and body == macroBody and i > accountMax then
                previous = previous or i
            end
        end
    end
    if previous and foundBody ~= macroBody then
        if not found then
            local ok, index = pcall(EditMacro, previous, macroName)
            if ok and type(index) == "number" and index > 0 then previous = index end
        end
        PickupMacro(previous)
        return
    end
    if found and foundBody ~= macroBody then
        self:Print("Picking up the existing " .. macroName .. " macro unchanged; it may not open " .. label .. ".")
    end
    if not found then
        local ok, result = pcall(CreateMacro, macroName, macroIcon, macroBody, true)
        if not ok or type(result) ~= "number" or result <= 0 then
            self:Print("Could not create the " .. label .. " character macro. Check your macro slots.")
            return
        end
        found = result
    end
    PickupMacro(found)
end

function mod:OnEnable()
    self:InitPresets()
    self:InitMacroGrid()
    self:CreateDisplay()
    self:CreateStickControls()
    self:EnableBar8Prototype()
    self.macroActive = true
    self.macroCombat = InCombatLockdown()
    self.whisperSenders = self.whisperSenders or {}
    self:RememberTarget()
    self:RegisterSlashCommand("quickchat", function(self) self:ToggleQuickChat() end)
    self:RegisterEvent("PLAYER_TARGET_CHANGED", function(self) self:RememberTarget() end)
    self:RegisterEvent("UNIT_NAME_UPDATE", function(self, _, unit)
        if unit == "target" then self:RememberTarget() end
    end)
    self:RegisterEvent("GROUP_ROSTER_UPDATE", function(self)
        if self.display:IsShown() and not self.channelChosen then
            self.channel, self.recipient = GetChannel(), nil
            self:RefreshChannel()
        end
    end)
    self:RegisterEvent("CHAT_MSG_WHISPER", function(self, _, _, sender) self:RememberWhisper(sender) end)
    self:RegisterEvent("UPDATE_MACROS", function(self)
        if self.display:IsShown() then self:RefreshSelection() end
        if self.editorGrid == "macros" then self:RefreshPresetEditor() end
    end)
    self:RegisterEvent("PLAYER_REGEN_DISABLED", function(self)
        self.macroCombat = true
        self:SyncMacroControls()
        if self.display:IsShown() and self.activeGrid == "macros" then self:RefreshChannel() end
    end)
    self:RegisterEvent("PLAYER_REGEN_ENABLED", function(self)
        self.macroCombat = false
        if not self.padEnabled and self.display.EnableGamePadButton then
            self.display:EnableGamePadButton(true)
            self.padEnabled = true
        end
        self:CreateStickControls()
        if self.display:IsShown() then self:RefreshSelection() else self:SyncMacroControls() end
        if self.editorGrid == "macros" then self:RefreshPresetEditor() end
    end)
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
    self:DisableBar8Prototype()
    self.macroActive = false
    if self.display then self.display:Hide() end
    self:SyncMacroControls()
end

function mod:BuildConfigUI(parent, offset)
    self:InitPresets()
    self:InitMacroGrid()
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

    local sendOnRelease = CreateFrame("CheckButton", "m_utilsQuickChatSendOnRelease", parent, "UICheckButtonTemplate")
    sendOnRelease:SetPoint("TOPLEFT", 225, offset)
    sendOnRelease:SetSize(32, 32)
    _G.m_utilsQuickChatSendOnReleaseText:SetText("Send on release thumbstick")
    sendOnRelease:SetChecked(self.db.sendOnRelease ~= false)
    sendOnRelease:SetScript("OnClick", function(check)
        self.db.sendOnRelease = check:GetChecked() == true
        self.stickSelection = nil
        self:RefreshSelection()
    end)
    self.sendOnReleaseCheck = sendOnRelease

    self:CreateBar8Drag(parent, offset)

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
    self.macroEditorTab = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    self.macroEditorTab:SetSize(110, 26)
    self.macroEditorTab:SetPoint("TOPLEFT", 264, offset - 75)
    self.macroEditorTab:SetText("Macros")
    self.macroEditorTab:SetScript("OnClick", function() self:SelectEditorGrid("macros") end)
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
    self.emotePrivacy = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.emotePrivacy:SetPoint("TOPLEFT", 615, offset - 242)
    self.emotePrivacy:SetText("Emotes are visible nearby")
    self.emoteTokenDropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    self.emoteTokenDropdown:SetSize(170, 28)
    self.emoteTokenDropdown:SetPoint("TOPLEFT", 430, offset - 264)
    self.emoteTokenDropdown:SetDefaultText("No emote")
    self.emoteTokenDropdown:SetupMenu(function(_, root)
        root:SetScrollMode(260)
        root:CreateButton("No emote", function() self:SetEmoteToken(nil) end)
        root:CreateButton("Custom token...", function()
            self:SetEmoteToken(self.emoteTokenEdit:GetText(), true)
        end)
        for _, option in ipairs(self:GetEmoteOptions()) do
            local token = option.token
            root:CreateButton(option.label, function() self:SetEmoteToken(token) end)
        end
    end)
    self.emoteTokenEdit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    self.emoteTokenEdit:SetSize(150, 28)
    self.emoteTokenEdit:SetPoint("TOPLEFT", 615, offset - 264)
    self.emoteTokenEdit:SetAutoFocus(false)
    if self.emoteTokenEdit.SetMaxLetters then self.emoteTokenEdit:SetMaxLetters(64) end
    self.emoteTokenEdit:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    self.emoteTokenEdit:SetScript("OnHide", function(box) box:ClearFocus() end)
    self.emoteTokenEdit:SetScript("OnTextChanged", function(box)
        local token = box:GetText()
        SetDropdownText(self.emoteTokenDropdown, token and token ~= "" and token or "No emote")
    end)
    self.macroDropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    self.macroDropdown:SetSize(540, 28)
    self.macroDropdown:SetPoint("TOPLEFT", 24, offset - 264)
    self.macroDropdown:SetDefaultText("Choose a macro")
    self.macroDropdown:SetupMenu(function(_, root)
        root:SetScrollMode(260)
        if InCombatLockdown() then
            root:CreateButton("Choose macros outside combat.", function() end)
            return
        end
        local macros = self:ListAvailableMacros()
        for _, snapshot in ipairs(macros) do
            local choice = snapshot
            local scope = choice.scope == "account" and "Account" or "Character"
            local slot = choice.scope == "account" and choice.index or choice.index - (MAX_ACCOUNT_MACROS or 120)
            local label = "|T" .. tostring(choice.icon or 134400) .. ":16:16|t " .. scope .. " " .. slot .. ": " .. choice.name
            root:CreateButton(label, function()
                self.macroDraft = choice
                SetDropdownText(self.macroDropdown, scope .. " " .. slot .. ": " .. choice.name)
            end)
        end
        if #macros == 0 then root:CreateButton("No macros available.", function() end) end
    end)
    self.presetStatus = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.presetStatus:SetPoint("TOPLEFT", 24, offset - 338)
    local function action(label, x, callback)
        local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        button:SetSize(110, 28)
        button:SetPoint("TOPLEFT", x, offset - 301)
        button:SetText(label)
        button:SetScript("OnClick", function()
            self:CancelQuickChatReset()
            local ok = callback()
            self.presetStatus:SetText(ok and "" or (self.editorGrid == "macros"
                and "Choose a unique, unchanged macro outside combat."
                or self.editorGrid == "emotes"
                and "Enter a non-empty label and emote token (letters, numbers or underscores)."
                or "Enter a non-empty message and a valid optional emote token."))
        end)
        return button
    end
    self.savePresetButton = action("Save changes", 24, function()
        if self.editorGrid == "macros" then return self:UpdateMacro(self.editIndex, self.macroDraft) end
        if self.editorGrid == "emotes" then
            return self:UpdateEmote(self.editIndex, self.presetEdit:GetText(), self.emoteTokenEdit:GetText())
        end
        return self:UpdatePreset(self.editIndex, self.presetEdit:GetText(), self.emoteTokenEdit:GetText())
    end)
    self.addPresetButton = action("Add message", 144, function()
        if self.editorGrid == "macros" then return self:AddMacro(self.macroDraft) end
        if self.editorGrid == "emotes" then
            return self:AddEmote(self.presetEdit:GetText(), self.emoteTokenEdit:GetText())
        end
        return self:AddPreset(self.presetEdit:GetText(), self.emoteTokenEdit:GetText())
    end)
    self.removePresetButton = action("Remove", 264, function()
        if self.editorGrid == "macros" then return self:RemoveMacro(self.editIndex) end
        if self.editorGrid == "emotes" then return self:RemoveEmote(self.editIndex) end
        return self:RemovePreset(self.editIndex)
    end)
    self.resetQuickChatButton = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    self.resetQuickChatButton:SetSize(150, 28)
    self.resetQuickChatButton:SetPoint("TOPLEFT", 384, offset - 301)
    self.resetQuickChatButton:SetText("Reset both grids")
    self.resetQuickChatButton:SetScript("OnClick", function(button)
        if not self.resetQuickChatPending then
            self.resetQuickChatPending = true
            button:SetText("Confirm reset")
            self.presetStatus:SetText("Click Confirm reset to replace all messages and emotes.")
            return
        end
        self.resetQuickChatPending = false
        button:SetText("Reset both grids")
        self:ResetQuickChat()
        self.presetStatus:SetText("Messages and emotes restored to defaults.")
    end)
    self.resetQuickChatButton:SetScript("OnHide", function()
        self:CancelQuickChatReset()
        self.presetStatus:SetText("")
    end)
    self:RefreshPresetEditor()

    local help = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    help:SetPoint("TOPLEFT", 24, offset - 364)
    help:SetWidth(parent:GetWidth() - 48)
    help:SetJustifyH("LEFT")
    help:SetText("Select Messages, Emotes or Macros, then select an entry to edit, add or remove. "
        .. "Choose an emote from the dropdown or enter a custom token, such as WAVE, DANCE or BYE. "
        .. "A message's emote is optional and may be visible nearby even when you whisper; WoW may block it in combat. "
        .. "The grids are saved per character. Reset both grids replaces messages and emotes, not macros.\n\n"
        .. "Drag the chat icon to an action bar, or click it and then click an action slot. "
        .. "This creates a character macro when needed; existing same-name macros are picked up unchanged. "
        .. "Macro creation and pickup require being out of combat.\n\n"
        .. "For direct gamepad access, assign Open Quick Chat in WoW's key bindings under m_utils Gamepad. "
        .. "For Bar 8 actions, drag the Macro Wheel icon to a gamepad action slot or bind Open Macro Wheel. "
        .. "L1 and R1 switch between messages, emotes, quests and macros. Tilt the right stick to select. "
        .. "Release it to send messages and emotes when enabled; A or R3 also uses the selection. "
        .. "B cancels, and Y cycles chat destinations for messages and quest links. You can also click a choice.\n\n"
        .. "Assign and run macros outside combat. Click a macro or select it and press A or R3. "
        .. "Edited or ambiguous macros must be reassigned; the addon never changes them.\n\n"
        .. "Quick Chat defaults to raid, party, or say. Y cycles say, party, raid, the current or last "
        .. "targeted player, and the last three players who whispered you this session while the module was enabled.")
end
