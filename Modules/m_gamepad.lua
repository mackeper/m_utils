local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_gamepad",
    description = "Quick Chat and utility controls for gamepad and action bars",
    defaultEnabled = true,
    requiresOutOfCombat = true,
})

local defaultPresets = {
    "Hello :)", "Thanks :)", "Okay",
    "Ready!", "Great!", "gz :D",
    "Yes", "No", "I'm on a gamepad and can only use preset messages.",
    "On my way!", { text = "Out of mana!", emote = "OOM" }, "Goodbye!",
    "Please wait a moment.", "Pulling now!", "Watch out!",
    "Can someone resurrect me?", "Sorry!", "Well played :)",
    "Could I get an invite, please?", "Need help!", "One moment",
    "No problem", "Haha :D", "My kid is waking up",
    "Follow me", "Incoming!", "Alliance!",
    "Horde!", "Could I get a buff, please? :)",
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
local pullSeconds = 10
-- "confirm" actions need a button press or click; letting go of the stick does not use them.
local consoleActions = {
    { id = "readyCheck", name = "Ready check", method = "StartReadyCheck" },
    { id = "roleCheck", name = "Role check", method = "StartRoleCheck" },
    { id = "pullCountdown", name = "Pull countdown", method = "StartPullCountdown", confirm = "start" },
    { id = "roll", name = "Roll 1-100", method = "RollDice", confirm = "roll" },
    { id = "resetInstances", name = "Reset instances", method = "ResetGroupInstances", confirm = "reset" },
    { id = "leaveParty", name = "Leave party", method = "LeaveGroup", confirm = "leave" },
    { id = "toggleHidden", name = "Toggle hidden", method = "ToggleHidden" },
    { id = "view1", name = "View 1", api = "SetView", value = 1 },
    { id = "view2", name = "View 2", api = "SetView", value = 2, startHidden = true },
    { id = "view3", name = "View 3", api = "SetView", value = 3, startHidden = true },
    { id = "view4", name = "View 4", api = "SetView", value = 4, startHidden = true },
    { id = "view5", name = "View 5", api = "SetView", value = 5, startHidden = true },
    { id = "zoomIn", name = "Zoom in", api = "CameraZoomIn", value = 5 },
    { id = "zoomOut", name = "Zoom out", api = "CameraZoomOut", value = 5 },
    { id = "saveView2", name = "Save view 2", api = "SaveView", value = 2, confirm = "save", startHidden = true },
    { id = "saveView3", name = "Save view 3", api = "SaveView", value = 3, confirm = "save", startHidden = true },
    { id = "saveView4", name = "Save view 4", api = "SaveView", value = 4, confirm = "save", startHidden = true },
    { id = "saveView5", name = "Save view 5", api = "SaveView", value = 5, confirm = "save", startHidden = true },
    { id = "cameraMaxOut", name = "Camera max out", api = "CameraZoomOut", value = 50 },
    { id = "minimapMaxOut", name = "Minimap max out", target = "Minimap", api = "SetZoom", value = 0 },
    { id = "activityStart", name = "Start activity", activity = "StartActivitySession" },
    { id = "activityStop", name = "Stop activity", activity = "EndActivitySession" },
    { id = "activityPause", name = "Pause / resume", activity = "ToggleActivityPause" },
}
local macroName = "m Quick Chat"
local macroBody = "/quickchat"
local icon = "UI_Chat"
local maxSlots = 12
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

-- Wheels have 4, 6, 8, 10 or 12 slots; each number has its own artwork.
function mod:NormalizeWheelSlots(value)
    if type(value) ~= "number" or value ~= value then return maxSlots end
    return math.max(4, math.min(maxSlots, math.floor(value / 2 + 0.5) * 2))
end

function mod:GetWheelTexture(name, slots)
    return "Interface\\AddOns\\m_utils\\Textures\\Wheel" .. name .. (slots == maxSlots and "" or slots)
end

function mod:SetWheelHighlight(texture, slots)
    texture:SetTexture(self:GetWheelTexture("Highlight", slots), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
end

function mod:GetWheelPosition(slot, slots)
    local angle = (slot - 1) * 2 * math.pi / slots
    return 150 * math.sin(angle), 150 * math.cos(angle)
end

-- Shared by messages, emotes and Console; more entries than slots go on further pages.
function mod:GetChatWheelSlots()
    return self:NormalizeWheelSlots(self.db.chatWheelSlots)
end

function mod:SetChatWheelSlots(slots)
    slots = self:NormalizeWheelSlots(slots)
    if slots == self:GetChatWheelSlots() then return end
    self.db.chatWheelSlots = slots
    self.selected, self.firstRow, self.stickSelection = nil, 0, nil
    if self.display and self.display:IsShown() then self:RefreshSelection() end
end

function mod:CreateWheelSizeSlider(name, parent, callback)
    local slider = CreateFrame("Slider", name, parent, "OptionsSliderTemplate")
    slider:SetMinMaxValues(4, maxSlots)
    slider:SetValueStep(2)
    slider:SetObeyStepOnDrag(true)
    _G[name .. "Low"]:SetText("")
    _G[name .. "High"]:SetText("")
    slider:SetScript("OnValueChanged", function(_, value)
        value = self:NormalizeWheelSlots(value)
        _G[name .. "Text"]:SetText("Slots: " .. value)
        callback(value)
    end)
    return slider
end

function mod:EnlargeWheelText(font)
    if not font or not font.GetFont or not font.SetFont then return end
    local path, size, flags = font:GetFont()
    if path and size then font:SetFont(path, size + 2, flags or "") end
end

local tabs = {
    { grid = "messages", name = "Messages" }, { grid = "emotes", name = "Emotes" }, { grid = "quests", name = "Quests" },
    { grid = "console", name = "Console" }, { grid = "chat", name = "Chat" },
}

function mod:RefreshTabs()
    local names = {}
    for i, tab in ipairs(tabs) do
        names[i] = tab.grid == self.activeGrid and "[ " .. tab.name .. " ]" or tab.name
    end
    self.gridLabel:SetText(table.concat(names, " | "))
end

BINDING_HEADER_MUTILS_GAMEPAD = "m_utils Gamepad"
BINDING_NAME_MUTILS_QUICK_CHAT = "Open Quick Chat"

local function GetChannel()
    return IsInRaid() and "RAID" or IsInGroup() and "PARTY" or "SAY"
end

function mod:RefreshChannel()
    if self.activeGrid == "emotes" then
        self.channelLabel:SetText("Emotes use your current target")
        if self.channelButton then self.channelButton:Hide() end
        return
    elseif self.activeGrid == "console" then
        self.channelLabel:SetText("Local actions")
        if self.channelButton then self.channelButton:Hide() end
        return
    elseif self.activeGrid == "chat" then
        self.channelLabel:SetText("Recent chat")
        if self.channelButton then self.channelButton:Hide() end
        return
    end
    if self.channelButton then self.channelButton:Show() end
    local text = self.channel
    if self.recipient then
        text = "Whisper: " .. self.recipient .. (self.targetRecipient and " (target)" or "")
    elseif self.replyChannel then
        text = "Channel: " .. self.replyChannel.name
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
        or self.activeGrid == "emotes" or self.activeGrid == "console" or self.activeGrid == "chat" then return end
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
    self.channel, self.recipient, self.replyChannel = nextChoice.channel, nextChoice.recipient, nil
    self.targetRecipient = nextChoice.isTarget == true
    self.channelChosen = true
    self:RefreshChannel()
    self:RefreshHints()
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
    -- Once per character, so that an action shown again in settings stays shown.
    if not self.db.consoleStartHidden then
        self.db.consoleStartHidden = true
        if type(self.db.hiddenConsole) ~= "table" then self.db.hiddenConsole = {} end
        for _, action in ipairs(consoleActions) do
            if action.startHidden then self.db.hiddenConsole[action.id] = true end
        end
    end
end

function mod:ResetQuickChat()
    self.db.presets, self.db.emotes = nil, nil
    self.db.hiddenMessages, self.db.hiddenEmotes = nil, nil
    self.db.messageUses, self.db.emoteUses = nil, nil
    self:InitPresets()
    self.editIndex, self.editorSelections = nil, nil
    self.stickSelection = nil
    if self.activeGrid == "messages" or self.activeGrid == "emotes" then
        self.selected, self.firstRow = nil, 0
    end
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

local hiddenFields = {
    messages = "hiddenMessages",
    emotes = "hiddenEmotes",
    console = "hiddenConsole",
}

local function GridEntries(self, grid)
    if grid == "messages" then return self.db.presets end
    if grid == "emotes" then return self.db.emotes end
    if grid == "console" then return consoleActions end
end

local function HiddenEntries(self, grid)
    local field = hiddenFields[grid]
    local hidden = field and self.db[field]
    return type(hidden) == "table" and hidden or nil
end

local function EntryKey(grid, entry, index)
    return grid == "console" and entry.id or index
end

local function IsEntryHidden(self, grid, entry, index)
    local hidden = HiddenEntries(self, grid)
    return hidden and hidden[EntryKey(grid, entry, index)] == true
end

local function WheelEntries(self)
    local grid = self.activeGrid == "emotes" and "emotes"
        or self.activeGrid == "console" and "console" or "messages"
    local entries = GridEntries(self, grid)
    local hidden = HiddenEntries(self, grid)
    if self.showHidden or not hidden or not next(hidden) then return entries end
    local visible = {}
    for i, entry in ipairs(entries) do
        if hidden[EntryKey(grid, entry, i)] ~= true then visible[#visible + 1] = entry end
    end
    return visible
end

function mod:HasHiddenEntries(grid)
    local hidden = HiddenEntries(self, grid)
    return hidden ~= nil and next(hidden) ~= nil
end

-- Shows hidden entries on every wheel that can hide them, until Quick Chat is opened again.
function mod:ToggleHidden()
    if not self.showHidden and not (self:HasHiddenEntries("messages") or self:HasHiddenEntries("emotes")
        or self:HasHiddenEntries("console")) then
        self:Print("Nothing is hidden. Clear Show on wheel in m_gamepad settings to hide an entry.")
        return
    end
    self.showHidden = not self.showHidden
    self.selected, self.firstRow, self.stickSelection = nil, 0, nil
    -- Entries move, so a stick that is still held must not choose another one.
    self.staleWedge = self:GetStickWedge(self:GetChatWheelSlots())
    self:RefreshSelection()
end

function mod:SetEntryVisible(grid, index, visible)
    local entries = GridEntries(self, grid)
    if not entries or type(index) ~= "number" or index % 1 ~= 0
        or not entries[index] or type(visible) ~= "boolean" then return false end
    local hidden = HiddenEntries(self, grid)
    if not hidden and not visible then
        hidden = {}
        self.db[hiddenFields[grid]] = hidden
    end
    if hidden then hidden[EntryKey(grid, entries[index], index)] = not visible and true or nil end
    if self.activeGrid == grid then
        self.selected, self.firstRow, self.stickSelection = nil, 0, nil
        self:RefreshSelection()
    end
    if self.editorGrid == grid then self:RefreshPresetEditor(true) end
    return true
end

local function RemoveHiddenEntry(self, grid, index, count)
    local hidden = HiddenEntries(self, grid)
    if not hidden then return end
    for i = index, count - 1 do hidden[i] = hidden[i + 1] end
    hidden[count] = nil
end

-- Uses are counted by message text or emote token, so they stay with an entry when the list changes order.
local useFields = { messages = "messageUses", emotes = "emoteUses" }

local function UseKey(grid, entry)
    return grid == "emotes" and entry.token or MessageText(entry)
end

local function UseCount(self, grid, entry)
    local uses = self.db[useFields[grid]]
    return type(uses) == "table" and uses[UseKey(grid, entry)] or 0
end

local function CountUse(self, grid, entry)
    if self.db.countUses == false then return end
    local field = useFields[grid]
    if type(self.db[field]) ~= "table" then self.db[field] = {} end
    self.db[field][UseKey(grid, entry)] = UseCount(self, grid, entry) + 1
end

-- After an entry is changed or removed: moves its count to the new entry, if any.
-- Another entry with the same text or token keeps the count.
local function MoveUses(self, grid, old, new)
    local uses, key = self.db[useFields[grid]], UseKey(grid, old)
    if type(uses) ~= "table" or not uses[key] then return end
    for _, entry in ipairs(GridEntries(self, grid)) do
        if UseKey(grid, entry) == key then return end
    end
    if new then
        local newKey = UseKey(grid, new)
        uses[newKey] = (uses[newKey] or 0) + uses[key]
    end
    uses[key] = nil
end

-- Reorders the saved list once. Entries used equally often keep their order.
function mod:SortByMostUsed(grid)
    if not useFields[grid] then return false end
    local entries, hidden = GridEntries(self, grid), HiddenEntries(self, grid)
    local order, used = {}, false
    for i, entry in ipairs(entries) do
        local count = UseCount(self, grid, entry)
        used = used or count > 0
        order[i] = { entry = entry, count = count, index = i, hidden = hidden and hidden[i] }
    end
    if not used then return false end
    table.sort(order, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.index < b.index
    end)
    local editIndex
    for i, item in ipairs(order) do
        entries[i] = item.entry
        if hidden then hidden[i] = item.hidden end
        if item.index == self.editIndex then editIndex = i end
    end
    if self.activeGrid == grid then
        self.selected, self.firstRow, self.stickSelection = nil, 0, nil
        self:RefreshSelection()
    end
    if self.editorGrid == grid then
        self.editIndex = editIndex
        self:RefreshPresetEditor(true)
    end
    return true
end

local function WheelEntryText(grid, entry)
    return (grid == "emotes" or grid == "console") and entry.name or MessageText(entry)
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

function mod:SetEmoteToken(token, custom)
    self.emoteTokenEdit:SetText(token or "")
    self.emoteTokenDropdown:SetText(token and token ~= "" and token or "No emote")
    if custom then
        self.emoteTokenEdit:Show()
        self.emoteTokenEdit:SetFocus()
    else
        self.emoteTokenEdit:Hide()
    end
end

function mod:RefreshSelection()
    if not self.buttons then return end
    if self.activeGrid == "quests" or self.activeGrid == "chat" then
        self.display:SetSize(820, 570)
        self.display:SetBackdropColor(0.06, 0.05, 0.04, 0.97)
        self.display:SetBackdropBorderColor(0.68, 0.53, 0.30)
        self.wheelBackground:Hide()
        self.wheelHeader:Hide()
        self.wheelFooter:Hide()
        self.wheelHighlight:Hide()
        self.wheelCenter:Hide()
        self.wheelDetail:Hide()
        self:RefreshHints()
        for _, button in ipairs(self.buttons) do button:Hide(); button:UnlockHighlight() end
        self.positionLabel:SetText("")
        self.previousPage:Hide()
        self.nextPage:Hide()
        if self.activeGrid == "chat" then
            self.questPane:Hide()
            self:RefreshChatLog()
        else
            self.chatPane:Hide()
            self:RefreshQuestPane()
        end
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
    self.questPane:Hide()
    self.chatPane:Hide()
    self:RefreshHints()
    local entries = WheelEntries(self)
    local count, wheelSlots = #entries, self:GetChatWheelSlots()
    if self.shownSlots ~= wheelSlots then
        self.shownSlots = wheelSlots
        self.wheelBackground:SetTexture(self:GetWheelTexture("Background", wheelSlots))
        self:SetWheelHighlight(self.wheelHighlight, wheelSlots)
        -- Fewer slots leave wider wedges, so labels get more room.
        local width = math.min(96, math.floor(300 * math.sin(math.pi / wheelSlots)) - 9)
        local lines = wheelSlots <= 8 and 3 or 2
        for i, button in ipairs(self.buttons) do
            local x, y = self:GetWheelPosition(i, wheelSlots)
            button:SetPoint("CENTER", self.display, "CENTER", x, y)
            button:SetSize(width, lines * 18 + 2)
            button.label:SetSize(width - 2, lines * 18)
            if button.label.SetMaxLines then button.label:SetMaxLines(lines) end
        end
    end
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
        button.presetIndex = i <= wheelSlots and index <= count and index or nil
        if button.presetIndex then
            local entry = entries[index]
            local label = WheelEntryText(self.activeGrid, entry)
            if self.showHidden and IsEntryHidden(self, self.activeGrid, entry, index) then
                label = "|cff808080" .. label .. "|r"
            end
            button:SetText(label)
            button:Show()
        else
            button:Hide()
        end
        if button.presetIndex and index == self.selected then button:LockHighlight() else button:UnlockHighlight() end
    end
    local selected = self.selected and entries[self.selected]
    local selectedText = selected and WheelEntryText(self.activeGrid, selected) or ""
    self.wheelCenter:SetText(selectedText)
    local detail = selectedText
    if selected and self.showHidden and IsEntryHidden(self, self.activeGrid, selected, self.selected) then
        detail = detail .. " (hidden)"
    end
    if self.activeGrid == "console" and selected and selected.confirm then
        detail = detail .. " — press A / R3 / Enter or click to " .. selected.confirm
    end
    self.wheelDetail:SetText(detail)
    if selected then
        local slot = self.selected - self.firstRow * wheelSlots
        self.wheelHighlight:SetRotation(-(slot - 1) * 2 * math.pi / wheelSlots)
        self.wheelHighlight:Show()
    else
        self.wheelHighlight:Hide()
    end
    if self.emptyLabel then
        self.emptyLabel:SetText(self.activeGrid == "console" and "No Console actions enabled. Check m_gamepad settings."
            or self.activeGrid == "emotes" and (#self.db.emotes > 0
                and "No emotes enabled. Check m_gamepad settings."
                or "No emotes. Add one in m_gamepad settings.")
            or (#self.db.presets > 0 and "No messages enabled. Check m_gamepad settings."
                or "No messages. Add one in m_gamepad settings."))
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
end

function mod:RefreshPresetEditor(preserveEdit)
    if not self.presetEdit then return end
    local isActions = self.editorGrid == "actions"
    if isActions then
        self.messageEditorTab:UnlockHighlight()
        self.emoteEditorTab:UnlockHighlight()
        self.consoleEditorTab:UnlockHighlight()
        self.bar8EditorTab:LockHighlight()
        for _, widget in ipairs({ self.editorScroll, self.presetPosition, self.presetEdit, self.emoteTokenLabel,
            self.emotePrivacy, self.emoteTokenDropdown, self.emoteTokenEdit,
            self.savePresetButton, self.addPresetButton, self.removePresetButton, self.resetQuickChatButton,
            self.showOnWheelCheck, self.chatSlotsSlider, self.countUsesCheck, self.sortByUseButton }) do
            widget:Hide()
        end
        self.presetStatus:SetText("")
        self.bar8Settings:Show()
        self:RefreshBar8Settings()
        return
    end
    self.bar8Settings:Hide()
    self.bar8EditorTab:UnlockHighlight()
    self.chatSlotsSlider:Show()
    self.editorScroll:Show()
    self.presetPosition:Show()
    local isEmote = self.editorGrid == "emotes"
    local isConsole = self.editorGrid == "console"
    local grid = self.editorGrid or "messages"
    local entries = GridEntries(self, grid)
    local count = #entries
    self.editIndex = count > 0 and math.max(1, math.min(count, self.editIndex or 1)) or nil
    local entry = self.editIndex and entries[self.editIndex]
    local kind = isConsole and "Console action" or isEmote and "Emote" or "Message"
    self.presetPosition:SetText(self.editIndex and (kind .. " " .. self.editIndex .. " / " .. count)
        or (isConsole and "No Console actions" or isEmote and "No emotes" or "No messages"))
    if entry and not isConsole and self.db.countUses ~= false then
        self.presetPosition:SetText(self.presetPosition:GetText() .. ", used " .. UseCount(self, grid, entry) .. "x")
    end
    self.showOnWheelCheck:Show()
    self.showOnWheelCheck:SetEnabled(entry ~= nil)
    self.showOnWheelCheck:SetChecked(entry ~= nil and not IsEntryHidden(self, grid, entry, self.editIndex))
    if isConsole then
        for _, widget in ipairs({ self.presetEdit, self.emoteTokenLabel, self.emotePrivacy,
            self.emoteTokenDropdown, self.emoteTokenEdit, self.savePresetButton,
            self.addPresetButton, self.removePresetButton, self.resetQuickChatButton,
            self.countUsesCheck, self.sortByUseButton }) do
            widget:Hide()
        end
    else
        self.presetEdit:Show()
        self.emoteTokenLabel:SetText(isEmote and "Emote token" or "Optional emote")
        self.emoteTokenLabel:Show()
        self.emotePrivacy:Show()
        self.emoteTokenDropdown:Show()
        if not preserveEdit then
            self.presetEdit:SetText(entry and (isEmote and entry.name or MessageText(entry)) or "")
            self:SetEmoteToken(entry and (isEmote and entry.token or MessageEmote(entry)))
        end
        self.addPresetButton:SetText(isEmote and "Add emote" or "Add message")
        self.savePresetButton:SetText("Save changes")
        self.savePresetButton:Show()
        self.addPresetButton:Show()
        self.removePresetButton:Show()
        self.resetQuickChatButton:Show()
        self.countUsesCheck:Show()
        self.sortByUseButton:Show()
    end
    if self.editorGrid == "messages" then self.messageEditorTab:LockHighlight() else self.messageEditorTab:UnlockHighlight() end
    if isEmote then self.emoteEditorTab:LockHighlight() else self.emoteEditorTab:UnlockHighlight() end
    if isConsole then self.consoleEditorTab:LockHighlight() else self.consoleEditorTab:UnlockHighlight() end
    local width = self.editorContent:GetWidth()
    local buttonWidth = math.floor((width - 16) / 3)
    for i, item in ipairs(entries) do
        local button = self.editorButtons[i]
        if not button then
            button = addon:CreateButton("choice", nil, self.editorContent)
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
        local label = WheelEntryText(grid, item)
        if IsEntryHidden(self, grid, item, i) then label = label .. " (hidden)" end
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
    if grid ~= "messages" and grid ~= "emotes" and grid ~= "console" and grid ~= "actions" then return end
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
    local hidden = HiddenEntries(self, "messages")
    if hidden then hidden[#self.db.presets] = nil end
    if self.editorGrid == "messages" then self.editIndex = #self.db.presets end
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:AddEmote(name, token)
    token = NormalizeEmoteToken(token)
    if not ValidPreset(name) or not token then return false end
    table.insert(self.db.emotes, { name = name, token = token })
    local hidden = HiddenEntries(self, "emotes")
    if hidden then hidden[#self.db.emotes] = nil end
    if self.editorGrid == "emotes" then self.editIndex = #self.db.emotes end
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:UpdateEmote(index, name, token)
    token = NormalizeEmoteToken(token)
    if type(index) ~= "number" or index % 1 ~= 0 or not self.db.emotes[index]
        or not ValidPreset(name) or not token then return false end
    local old = self.db.emotes[index]
    self.db.emotes[index] = { name = name, token = token }
    MoveUses(self, "emotes", old, self.db.emotes[index])
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:RemoveEmote(index)
    if type(index) ~= "number" or index % 1 ~= 0 or not self.db.emotes[index] then return false end
    RemoveHiddenEntry(self, "emotes", index, #self.db.emotes)
    MoveUses(self, "emotes", table.remove(self.db.emotes, index))
    self.stickSelection = nil
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:UpdatePreset(index, text, emote)
    local entry = MakeMessage(text, emote)
    if type(index) ~= "number" or index % 1 ~= 0 or not self.db.presets[index] or not entry then
        return false
    end
    local old = self.db.presets[index]
    self.db.presets[index] = entry
    MoveUses(self, "messages", old, entry)
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:RemovePreset(index)
    if type(index) ~= "number" or index % 1 ~= 0 or not self.db.presets[index] then return false end
    RemoveHiddenEntry(self, "messages", index, #self.db.presets)
    MoveUses(self, "messages", table.remove(self.db.presets, index))
    self.stickSelection = nil
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:MoveSelection(dx, dy)
    if not self.enabled or not self.display:IsShown() then return end
    self.stickSelection = nil
    if self.activeGrid == "quests" then
        if dy ~= 0 then self:MoveQuestSelection(dy) end
        return
    end
    local count, wheelSlots = #WheelEntries(self), self:GetChatWheelSlots()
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
    if not self.enabled or not self.display:IsShown() then return true end
    if stick == "Camera" then return false end
    if stick ~= "Right" and stick ~= "RightStick" then return true end
    if len and len >= 0.3 then self:SetPadInput(true) end
    if self.activeGrid == "quests" then
        self.questStick = len and len >= 0.3 and y or nil
        return false
    elseif self.activeGrid == "chat" then
        self.chatStick = len and len >= 0.3 and y or nil
        return false
    end
    local selected
    if len and len >= 0.3 then
        local angle, wheelSlots = atan2(x, y), self:GetChatWheelSlots()
        local slot = math.floor((angle / (2 * math.pi) * wheelSlots) + 0.5) % wheelSlots + 1
        -- Already pointed at when Quick Chat opened: letting go must not send it.
        if slot == self.staleWedge then return false end
        self.staleWedge = nil
        local entries = WheelEntries(self)
        local index = self.firstRow * wheelSlots + slot
        if index <= #entries then selected = index end
        self.stickSelection = selected
    else
        self.staleWedge = nil
        local armed = self.stickSelection
        self.stickSelection = nil
        if not armed then return false end
        -- A public channel needs a button press, so that a slip of the stick cannot post there.
        if self.activeGrid == "messages" and self.channel == "CHANNEL" then return false end
        local action = self.activeGrid == "console" and self.selected and WheelEntries(self)[self.selected]
        if action and (action.confirm or self.db.sendOnRelease == false)
            and (not armed or armed == self.selected) then
            return false
        end
        if armed and armed == self.selected and self.db.sendOnRelease ~= false
            and (self.activeGrid == "messages" or self.activeGrid == "emotes" or self.activeGrid == "console") then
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

local function RunActivityAction(self, method)
    local professions = addon:GetModule("m_professions")
    if not professions or not professions:IsEnabled() or not professions.active then
        self:Print("Enable m_professions to use activity controls.")
        return false
    end
    if method == "StartActivitySession" then
        if professions.activitySession then
            self:Print("An activity session is already running or paused.")
            return false
        end
    elseif not professions.activitySession then
        self:Print("No activity session is running or paused.")
        return false
    end
    local api = professions[method]
    if type(api) ~= "function" then
        self:Print("Activity control is unavailable.")
        return false
    end
    if not pcall(api, professions) then
        self:Print("Activity control could not be performed.")
        return false
    end
    return true
end

function mod:LeaveGroup()
    if not IsInGroup() then
        self:Print("You are not in a group.")
        return false
    end
    local leave = C_PartyInfo and C_PartyInfo.LeaveParty or LeaveParty
    if type(leave) ~= "function" or not pcall(leave) then
        self:Print("Could not leave the group.")
        return false
    end
    return true
end

local function StartGroupCheck(self, name, api, value)
    if not IsInGroup() then
        self:Print("You are not in a group.")
        return false
    end
    if not UnitIsGroupLeader("player") and not (IsInRaid() and UnitIsGroupAssistant("player")) then
        self:Print("Only the group leader or a raid assistant can start a " .. name .. ".")
        return false
    end
    local ok, started
    if type(api) == "function" then ok, started = pcall(api, value) end
    if not ok or started == false then
        self:Print("Could not start a " .. name .. ".")
        return false
    end
    return true
end

function mod:StartReadyCheck()
    return StartGroupCheck(self, "ready check", DoReadyCheck)
end

function mod:StartRoleCheck()
    return StartGroupCheck(self, "role check", InitiateRolePoll)
end

function mod:StartPullCountdown()
    return StartGroupCheck(self, "pull countdown", C_PartyInfo and C_PartyInfo.DoCountdown, pullSeconds)
end

function mod:RollDice()
    if type(RandomRoll) ~= "function" or not pcall(RandomRoll, 1, 100) then
        self:Print("Could not roll.")
        return false
    end
    return true
end

function mod:ResetGroupInstances()
    if IsInInstance() then
        self:Print("Leave the instance before resetting it.")
        return false
    end
    if IsInGroup() and not UnitIsGroupLeader("player") then
        self:Print("Only the group leader can reset instances.")
        return false
    end
    -- The game reports in chat which instances were reset.
    if type(ResetInstances) ~= "function" or not pcall(ResetInstances) then
        self:Print("Could not reset instances.")
        return false
    end
    return true
end

function mod:SendSelected(withProgress)
    if not self.enabled or not self.display:IsShown() or not self.selected then return end
    if self.activeGrid == "emotes" then
        local entry = WheelEntries(self)[self.selected]
        if not entry then return end
        C_ChatInfo.PerformEmote(entry.token)
        CountUse(self, "emotes", entry)
    elseif self.activeGrid == "console" then
        local action = WheelEntries(self)[self.selected]
        if not action then return end
        if action.method then
            -- Toggle hidden returns nothing, which keeps Quick Chat open to use what it shows.
            if not self[action.method](self) then return end
        elseif action.activity then
            if not RunActivityAction(self, action.activity) then return end
        else
            local target = action and action.target and _G[action.target]
            local api = action and (action.target and target and target[action.api]
                or not action.target and _G[action.api])
            if type(api) ~= "function" then
                self:Print("Camera or minimap action is unavailable.")
                return
            end
            local ok
            if action.target then
                ok = pcall(api, target, action.value)
            else
                ok = pcall(api, action.value)
            end
            if not ok then
                self:Print("Camera or minimap action could not be performed.")
                return
            end
        end
    else
        local channel = self.channelChosen and self.channel or GetChannel()
        local message, emote, preset
        if self.activeGrid == "quests" then
            local problem
            message, problem = self:GetQuestMessage(self.quests[self.selected], withProgress)
            if not message then
                self:Print(problem)
                self:RefreshQuests(true)
                return
            end
        else
            preset = WheelEntries(self)[self.selected]
            if not preset then return end
            message, emote = MessageText(preset), MessageEmote(preset)
        end
        local target = self.recipient
        if channel == "CHANNEL" then
            target = self:GetReplyChannelNumber()
            if not target then
                self:Print("You are no longer in that channel.")
                return
            end
        end
        C_ChatInfo.SendChatMessage(message, channel, nil, target)
        if preset then CountUse(self, "messages", preset) end
        if emote then
            local ok = type(C_ChatInfo.PerformEmote) == "function" and pcall(C_ChatInfo.PerformEmote, emote)
            if not ok then self:Print("Message sent, but the emote could not be performed.") end
        end
    end
    self.display:Hide()
end

function mod:SelectGrid(grid)
    self.stickSelection = nil
    -- A stick held to scroll text must not choose and send an entry on the next wheel.
    if self.activeGrid == "quests" or self.activeGrid == "chat" then
        self.staleWedge = self:GetStickWedge(self:GetChatWheelSlots())
    end
    self.activeGrid = grid
    self.firstRow, self.selected = 0, nil
    self:RefreshTabs()
    if grid == "quests" then
        self.questDataRequests = {}
        self:RefreshQuests(false)
    elseif grid == "chat" then
        self.questDataRequests = {}
        self:OpenChatLog()
    else
        self:RefreshSelection()
    end
    self:RefreshChannel()
end

function mod:SwitchGrid(direction)
    if not self.enabled or not self.display:IsShown() then return end
    local index = 1
    for i, tab in ipairs(tabs) do
        if tab.grid == self.activeGrid then index = i end
    end
    self:SelectGrid(tabs[(index - 1 + (direction or 1)) % #tabs + 1].grid)
end

function mod:HandlePadButton(button)
    if not self.enabled or not self.display:IsShown() then return true end
    if self.activeGrid == "quests" and self:HandleQuestPadButton(button) then return false end
    if self.activeGrid == "chat" and self:HandleChatPadButton(button) then return false end
    if button == "PADDUP" then self:MoveSelection(0, -1)
    elseif button == "PADDDOWN" then self:MoveSelection(0, 1)
    elseif button == "PADLTRIGGER" then self:MoveSelection(-1, 0)
    elseif button == "PADRTRIGGER" then self:MoveSelection(1, 0)
    elseif button == "PAD1" or button == "PADRSTICK" then self:SendSelected()
    elseif button == "PAD2" then self.display:Hide()
    elseif button == "PAD4" then self:CycleChannel()
    elseif button == "PAD3" and self:HasHiddenEntries(self.activeGrid) then self:ToggleHidden()
    elseif button == "PADLSHOULDER" then self:SwitchGrid(-1)
    elseif button == "PADRSHOULDER" then self:SwitchGrid(1)
    else return true end
    return false
end

function mod:HandleKeyboard(key)
    if not self.enabled or not self.display:IsShown() then return end
    if self.activeGrid == "quests" and self:HandleQuestKey(key) then return end
    if self.activeGrid == "chat" and self:HandleChatKey(key) then return end
    if key == "UP" then self:MoveSelection(0, -1)
    elseif key == "DOWN" then self:MoveSelection(0, 1)
    elseif key == "LEFT" then self:MoveSelection(-1, 0)
    elseif key == "RIGHT" then self:MoveSelection(1, 0)
    elseif key == "Q" then self:SwitchGrid(-1)
    elseif key == "E" then self:SwitchGrid(1)
    elseif key == "C" then self:CycleChannel()
    elseif key == "H" and self:HasHiddenEntries(self.activeGrid) then self:ToggleHidden()
    elseif key == "ENTER" then self:SendSelected()
    elseif key == "ESCAPE" then self.display:Hide() end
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
        function() return true end,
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
    end)
    if not InCombatLockdown() then
        if frame.EnableGamePadButton then frame:EnableGamePadButton(true); self.padEnabled = true end
        if frame.EnableKeyboard and frame.SetPropagateKeyboardInput then
            frame:EnableKeyboard(true)
            frame:SetPropagateKeyboardInput(false)
        end
    end
    frame:SetScript("OnGamePadButtonDown", function(_, button)
        self:CaptureQuickChatKeys()
        self:SetPadInput(true)
        return self:HandlePadButton(button)
    end)
    frame:SetScript("OnKeyDown", function(_, key)
        self:CaptureQuickChatKeys()
        self:SetPadInput(false)
        if key ~= "ENTER" and key ~= "ESCAPE" then self:HandleKeyboard(key) end
    end)
    frame:SetScript("OnKeyUp", function(_, key)
        if key == "ENTER" or key == "ESCAPE" then self:HandleKeyboard(key) end
    end)
    table.insert(UISpecialFrames, "m_utilsQuickChatFrame")

    self.wheelBackground = frame:CreateTexture(nil, "BACKGROUND")
    self.wheelBackground:SetSize(440, 440)
    self.wheelBackground:SetPoint("CENTER")
    self.wheelHeader = frame:CreateTexture(nil, "BACKGROUND")
    self.wheelHeader:SetAtlas("gamepad-radial-menu-toptext", true)
    self.wheelHeader:SetPoint("TOP", 0, -20)
    self.wheelFooter = frame:CreateTexture(nil, "BACKGROUND")
    self.wheelFooter:SetAtlas("gamepad-radial-menu-bottomtext", true)
    self.wheelFooter:SetPoint("TOP", frame, "CENTER", 0, -225)
    self.wheelHighlight = frame:CreateTexture(nil, "ARTWORK")
    self.wheelHighlight:SetSize(440, 440)
    self.wheelHighlight:SetPoint("CENTER", self.wheelBackground, "CENTER")
    self.wheelHighlight:SetVertexColor(1, 0.72, 0.18, 0.9)
    self.wheelHighlight:Hide()
    self.wheelCenter = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    self:EnlargeWheelText(self.wheelCenter)
    self.wheelCenter:SetPoint("CENTER")
    self.wheelCenter:SetSize(125, 95)
    self.wheelCenter:SetJustifyH("CENTER")
    self.wheelCenter:SetWordWrap(true)
    if self.wheelCenter.SetMaxLines then self.wheelCenter:SetMaxLines(5) end
    self.wheelDetail = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self:EnlargeWheelText(self.wheelDetail)
    self.wheelDetail:SetPoint("TOP", frame, "CENTER", 0, -235)
    self.wheelDetail:SetSize(500, 48)
    self.wheelDetail:SetJustifyH("CENTER")
    self.wheelDetail:SetWordWrap(true)

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    self:EnlargeWheelText(title)
    title:SetPoint("TOP", 0, -18)
    title:SetText("Quick Chat")
    self.gridLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    self:EnlargeWheelText(self.gridLabel)
    self.gridLabel:SetPoint("TOP", 0, -38)
    self.previousGrid = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    self.previousGrid:SetSize(42, 24)
    self.previousGrid:SetPoint("TOPLEFT", 20, -32)
    self.previousGrid:SetScript("OnClick", function() self:SwitchGrid(-1) end)
    self.nextGrid = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    self.nextGrid:SetSize(42, 24)
    self.nextGrid:SetPoint("TOPRIGHT", -20, -32)
    self.nextGrid:SetScript("OnClick", function() self:SwitchGrid(1) end)
    self.channelLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self:EnlargeWheelText(self.channelLabel)
    self.channelLabel:SetPoint("TOP", 0, -59)
    local channelButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    channelButton:SetSize(80, 22)
    channelButton:SetPoint("TOPRIGHT", -20, -60)
    channelButton:SetText("Channel")
    channelButton:SetScript("OnClick", function() self:CycleChannel() end)
    self.channelButton = channelButton
    self.hint = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self:EnlargeWheelText(self.hint)
    self.hint:SetPoint("BOTTOM", 0, 8)
    if self.hint.SetSpacing then self.hint:SetSpacing(3) end
    self.hint:SetJustifyH("CENTER")
    self.hint:SetWordWrap(true)
    self.emptyLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self:EnlargeWheelText(self.emptyLabel)
    self.emptyLabel:SetPoint("TOP", 0, -140)
    self.emptyLabel:SetText("No messages. Add one in m_gamepad settings.")
    self.positionLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self:EnlargeWheelText(self.positionLabel)
    self.positionLabel:SetPoint("BOTTOM", 0, 52)
    self.previousPage = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    self.previousPage:SetSize(42, 24)
    self.previousPage:SetPoint("BOTTOMLEFT", 20, 12)
    self.previousPage:SetText("<")
    self.previousPage:SetScript("OnClick", function()
        self:MoveSelection(-1, 0)
    end)
    self.nextPage = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    self.nextPage:SetSize(42, 24)
    self.nextPage:SetPoint("BOTTOMRIGHT", -20, 12)
    self.nextPage:SetText(">")
    self.nextPage:SetScript("OnClick", function()
        self:MoveSelection(1, 0)
    end)
    self.buttons = {}
    for i = 1, maxSlots do
        -- RefreshSelection places and sizes these for the chosen number of slots.
        local button = CreateFrame("Button", nil, frame)
        button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        self:EnlargeWheelText(button.label)
        button.label:SetPoint("CENTER")
        button.label:SetJustifyH("CENTER")
        button.label:SetWordWrap(true)
        button:SetFontString(button.label)
        button:SetScript("OnClick", function(button)
            self.selected = button.presetIndex
            self:SendSelected()
        end)
        self.buttons[i] = button
    end
    self:CreateQuestPane(frame)
    self:CreateChatPane(frame)
    self.display = frame
end

function mod:ToggleQuickChat()
    if not self.enabled then return end
    if self.bar8Display and self.bar8Display:IsShown() then return end
    if self.display:IsShown() then
        self.display:Hide()
    else
        self.selected, self.firstRow, self.showHidden = nil, 0, false
        self.staleWedge = self:GetStickWedge(self:GetChatWheelSlots())
        self.activeGrid, self.replyChannel = "messages", nil
        self:DetectPadInput()
        self.channel, self.recipient, self.channelChosen, self.targetRecipient = GetChannel(), nil, false, false
        self:RefreshTabs()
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
    self:CreateDisplay()
    self:CreateStickControls()
    self:EnableBar8Prototype()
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
    self:RegisterEvent("PLAYER_REGEN_ENABLED", function(self)
        if not self.padEnabled and self.display.EnableGamePadButton then
            self.display:EnableGamePadButton(true)
            self.padEnabled = true
        end
        self:CreateStickControls()
        if self.display:IsShown() then self:RefreshSelection() end
    end)
    -- This fires just before the client locks secure buttons and bindings.
    self:RegisterEvent("PLAYER_REGEN_DISABLED", function(self)
        self:CaptureQuickChatKeys()
        self:ClearQuestMapAction()
    end)
    self:RegisterEvent("QUEST_LOG_UPDATE", function(self)
        if self.display:IsShown() and self.activeGrid == "quests" then self:RefreshQuests(true) end
    end)
    for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "UNIT_QUEST_LOG_CHANGED" }) do
        self:RegisterEvent(event, function(self)
            if self.display:IsShown() and self.activeGrid == "quests" then self:RefreshQuests(true) end
        end)
    end
    self:RegisterEvent("QUEST_DATA_LOAD_RESULT", function(self, _, questID, success)
        if self.questDataRequests and self.questDataRequests[questID] == "pending" then
            self.questDataRequests[questID] = success and "loaded" or "failed"
            if self.display:IsShown() and self.activeGrid == "quests" then self:RefreshQuests(true) end
            if self.display:IsShown() and self.activeGrid == "chat" then self:RefreshChatDetails() end
        end
    end)
    self:RegisterChatLog()
    self:RegisterEvent("ITEM_DATA_LOAD_RESULT", function(self, _, itemID) self:ChatItemLoaded(itemID) end)
end

function mod:OnDisable()
    self:DisableBar8Prototype()
    if self.display then self.display:Hide() end
    self:ClearQuestMapAction()
end

function mod:GetConfigStatus()
    local used, total = 0, 4
    for wheel = 1, total do
        if next(self:GetMacroWheelActions(wheel)) then used = used + 1 end
    end
    return used .. " of " .. total .. " wheels in use"
end

function mod:BuildConfigUI(parent, offset)
    self:InitPresets()
    local open = addon:CreateButton("action", nil, parent)
    open:SetSize(140, 32)
    open:SetPoint("TOPLEFT", 24, offset)
    open:SetText("Open Quick Chat")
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
    drag.configHint = "Put it on a button"
    drag.configActivate = function()
        self:AssignWheel("Quick Chat", macroName, function() self:PickupQuickChat() end)
    end
    drag:SetScript("OnEnter", function()
        GameTooltip:SetOwner(drag, "ANCHOR_RIGHT")
        GameTooltip:SetText("Quick Chat")
        GameTooltip:AddLine("Drag it to an action bar. With a controller, press A to put it on a button.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    drag:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local sendOnRelease = CreateFrame("CheckButton", "m_utilsQuickChatSendOnRelease", parent, "UICheckButtonTemplate")
    sendOnRelease:SetPoint("TOPLEFT", 540, offset)
    sendOnRelease:SetSize(32, 32)
    _G.m_utilsQuickChatSendOnReleaseText:SetText("Use on stick release")
    sendOnRelease:SetChecked(self.db.sendOnRelease ~= false)
    sendOnRelease:SetScript("OnClick", function(check)
        self.db.sendOnRelease = check:GetChecked() == true
        self.stickSelection = nil
        self:RefreshSelection()
        self:ApplyMacroWheel()
    end)
    self.sendOnReleaseCheck = sendOnRelease

    self:CreateBar8Drag(parent, offset)

    self.editorGrid = "messages"
    self.messageEditorTab = addon:CreateTab(nil, parent)
    self.messageEditorTab:SetSize(110, 26)
    self.messageEditorTab:SetPoint("TOPLEFT", 24, offset - 42)
    self.messageEditorTab:SetText("Messages")
    self.messageEditorTab:SetScript("OnClick", function() self:SelectEditorGrid("messages") end)
    self.emoteEditorTab = addon:CreateTab(nil, parent)
    self.emoteEditorTab:SetSize(110, 26)
    self.emoteEditorTab:SetPoint("TOPLEFT", 144, offset - 42)
    self.emoteEditorTab:SetText("Emotes")
    self.emoteEditorTab:SetScript("OnClick", function() self:SelectEditorGrid("emotes") end)
    self.bar8EditorTab = addon:CreateTab(nil, parent)
    self.bar8EditorTab:SetSize(110, 26)
    self.bar8EditorTab:SetPoint("TOPLEFT", 264, offset - 42)
    self.bar8EditorTab:SetText("Macro Wheel")
    self.bar8EditorTab:SetScript("OnClick", function() self:SelectEditorGrid("actions") end)
    self.consoleEditorTab = addon:CreateTab(nil, parent)
    self.consoleEditorTab:SetSize(110, 26)
    self.consoleEditorTab:SetPoint("TOPLEFT", 384, offset - 42)
    self.consoleEditorTab:SetText("Console")
    self.consoleEditorTab:SetScript("OnClick", function() self:SelectEditorGrid("console") end)
    addon:PlaceTabLine(parent, offset - 68, 510)
    self.chatSlotsSlider = self:CreateWheelSizeSlider("m_utilsQuickChatSlots", parent,
        function(slots) self:SetChatWheelSlots(slots) end)
    self.chatSlotsSlider:SetPoint("TOPLEFT", 550, offset - 53)
    self.chatSlotsSlider:SetSize(150, 16)
    self.chatSlotsSlider:SetValue(self:GetChatWheelSlots())
    addon:SetConfigHelp(self.chatSlotsSlider, "Slots on the chat wheels",
        "How many messages, emotes or Console actions are on the wheel at a time. The rest go on further pages.")
    self.editorScroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    self.editorScroll:SetPoint("TOPLEFT", 24, offset - 78)
    self.editorScroll:SetSize(parent:GetWidth() - 70, 240)
    self.editorContent = CreateFrame("Frame", nil, self.editorScroll)
    self.editorContent:SetSize(self.editorScroll:GetWidth(), 1)
    self.editorScroll:SetScrollChild(self.editorContent)
    self.editorButtons = {}
    self.presetPosition = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.presetPosition:SetPoint("TOPLEFT", 24, offset - 332)
    self.showOnWheelCheck = CreateFrame("CheckButton", "m_utilsQuickChatShowOnWheel", parent, "UICheckButtonTemplate")
    self.showOnWheelCheck:SetSize(24, 24)
    self.showOnWheelCheck:SetPoint("TOPLEFT", 220, offset - 326)
    _G.m_utilsQuickChatShowOnWheelText:SetText("Show on wheel")
    self.showOnWheelCheck:SetScript("OnClick", function(check)
        self:CancelQuickChatReset()
        if self.presetStatus then self.presetStatus:SetText("") end
        if not self:SetEntryVisible(self.editorGrid, self.editIndex, check:GetChecked() == true) then
            self:RefreshPresetEditor()
        end
    end)

    self.presetEdit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    self.presetEdit:SetSize(340, 28)
    self.presetEdit:SetPoint("TOPLEFT", 30, offset - 354)
    self.presetEdit:SetAutoFocus(false)
    if self.presetEdit.SetMaxLetters then self.presetEdit:SetMaxLetters(255) end
    self.presetEdit:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    self.presetEdit:SetScript("OnHide", function(box) box:ClearFocus() end)
    self.emoteTokenLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.emoteTokenLabel:SetPoint("TOPLEFT", 390, offset - 332)
    self.emoteTokenLabel:SetText("Emote token")
    self.emotePrivacy = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.emotePrivacy:SetPoint("TOPLEFT", 580, offset - 332)
    self.emotePrivacy:SetText("Emotes are visible nearby")
    self.emoteTokenDropdown = addon:CreateMenuDropdown(nil, parent, {}, function(_, root)
        root:CreateButton("No emote", function() self:SetEmoteToken(nil) end)
        root:CreateButton("Custom token...", function()
            self:SetEmoteToken(self.emoteTokenEdit:GetText(), true)
        end)
        for _, option in ipairs(self:GetEmoteOptions()) do
            local token = option.token
            root:CreateButton(option.label, function() self:SetEmoteToken(token) end)
        end
    end)
    self.emoteTokenDropdown:SetSize(170, 28)
    self.emoteTokenDropdown:SetPoint("TOPLEFT", 390, offset - 354)
    self.emoteTokenDropdown:SetText("No emote")
    self.emoteTokenEdit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    self.emoteTokenEdit:SetSize(150, 28)
    self.emoteTokenEdit:SetPoint("TOPLEFT", 580, offset - 354)
    self.emoteTokenEdit:SetAutoFocus(false)
    if self.emoteTokenEdit.SetMaxLetters then self.emoteTokenEdit:SetMaxLetters(64) end
    self.emoteTokenEdit:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    self.emoteTokenEdit:SetScript("OnHide", function(box) box:ClearFocus() end)
    self.emoteTokenEdit:SetScript("OnTextChanged", function(box)
        local token = box:GetText()
        self.emoteTokenDropdown:SetText(token and token ~= "" and token or "No emote")
    end)
    self.presetStatus = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.presetStatus:SetPoint("TOPLEFT", 24, offset - 430)
    local function action(look, label, x, callback)
        local button = addon:CreateButton(look, nil, parent)
        button:SetSize(110, 28)
        button:SetPoint("TOPLEFT", x, offset - 392)
        button:SetText(label)
        button:SetScript("OnClick", function()
            if self.editorGrid ~= "messages" and self.editorGrid ~= "emotes" then return end
            self:CancelQuickChatReset()
            local ok = callback()
            self.presetStatus:SetText(ok and "" or (self.editorGrid == "emotes"
                and "Enter a non-empty label and emote token (letters, numbers or underscores)."
                or "Enter a non-empty message and a valid optional emote token."))
        end)
        return button
    end
    self.savePresetButton = action("primary", "Save changes", 24, function()
        if self.editorGrid == "emotes" then
            return self:UpdateEmote(self.editIndex, self.presetEdit:GetText(), self.emoteTokenEdit:GetText())
        end
        return self:UpdatePreset(self.editIndex, self.presetEdit:GetText(), self.emoteTokenEdit:GetText())
    end)
    self.addPresetButton = action("action", "Add message", 144, function()
        if self.editorGrid == "emotes" then
            return self:AddEmote(self.presetEdit:GetText(), self.emoteTokenEdit:GetText())
        end
        return self:AddPreset(self.presetEdit:GetText(), self.emoteTokenEdit:GetText())
    end)
    self.removePresetButton = action("danger", "Remove", 264, function()
        if self.editorGrid == "emotes" then return self:RemoveEmote(self.editIndex) end
        return self:RemovePreset(self.editIndex)
    end)
    self.resetQuickChatButton = addon:CreateButton("danger", nil, parent)
    self.resetQuickChatButton:SetSize(150, 28)
    self.resetQuickChatButton:SetPoint("TOPLEFT", 384, offset - 392)
    self.resetQuickChatButton:SetText("Reset both grids")
    self.resetQuickChatButton:SetScript("OnClick", function(button)
        if not self.resetQuickChatPending then
            self.resetQuickChatPending = true
            button:SetText("Confirm reset")
            self.presetStatus:SetText("Click Confirm reset to restore messages, emotes and their visibility, and clear use counts.")
            return
        end
        self.resetQuickChatPending = false
        button:SetText("Reset both grids")
        self:ResetQuickChat()
        self.presetStatus:SetText("Messages, emotes and their visibility restored to defaults. Use counts cleared.")
    end)
    self.resetQuickChatButton:SetScript("OnHide", function()
        self:CancelQuickChatReset()
        self.presetStatus:SetText("")
    end)
    self.sortByUseButton = addon:CreateButton("action", nil, parent)
    self.sortByUseButton:SetSize(150, 28)
    self.sortByUseButton:SetPoint("TOPLEFT", 544, offset - 392)
    self.sortByUseButton:SetText("Sort by most used")
    self.sortByUseButton:SetScript("OnClick", function()
        self:CancelQuickChatReset()
        local kind = self.editorGrid == "emotes" and "emotes" or "messages"
        if self:SortByMostUsed(self.editorGrid) then
            self.presetStatus:SetText("Sorted " .. kind .. " by most used.")
        else
            self.presetStatus:SetText(self.db.countUses ~= false and "No " .. kind .. " have been used yet."
                or "Turn on Count uses first, then use some " .. kind .. ".")
        end
    end)
    addon:SetConfigHelp(self.sortByUseButton, "Sort by most used",
        "Puts the messages or emotes you use most first. The order only changes when you press this.")
    self.countUsesCheck = CreateFrame("CheckButton", "m_utilsQuickChatCountUses", parent, "UICheckButtonTemplate")
    self.countUsesCheck:SetSize(24, 24)
    self.countUsesCheck:SetPoint("TOPLEFT", 544, offset - 424)
    _G.m_utilsQuickChatCountUsesText:SetText("Count uses")
    self.countUsesCheck:SetChecked(self.db.countUses ~= false)
    self.countUsesCheck:SetScript("OnClick", function(check)
        self:CancelQuickChatReset()
        self.presetStatus:SetText("")
        self.db.countUses = check:GetChecked() == true
        self:RefreshPresetEditor(true)
    end)
    addon:SetConfigHelp(self.countUsesCheck, "Count uses",
        "Counts how often you use each message and emote, for Sort by most used. On by default. Turning it off keeps the counts.")
    self:CreateBar8Settings(parent, offset)
    self:RefreshPresetEditor()

    self.configHelp = "Select Messages, Emotes or Console, then select an entry to show or hide on the wheel. "
        .. "Messages and emotes can also be edited, added or removed. "
        .. "Choose an emote from the dropdown or enter a custom token, such as WAVE, DANCE or BYE. "
        .. "A message's emote is optional and may be visible nearby even when you whisper; WoW may block it in combat. "
        .. "The grids and visibility are saved per character. Reset both grids restores messages and emotes. "
        .. "Count uses is on by default and counts what you send. Press Sort by most used to reorder the shown list. It is never reordered by itself.\n\n"
        .. "Drag the chat icon to an action bar, or click it and then click an action slot. "
        .. "This creates a character macro when needed; existing same-name macros are picked up unchanged. "
        .. "Macro creation and pickup require being out of combat.\n\n"
        .. "For direct gamepad access, assign Open Quick Chat in WoW's key bindings under m_utils Gamepad. "
        .. "To open a Macro Wheel, drag its icon to a gamepad action slot or bind Open Macro Wheel (2, 3 or 4). "
        .. "In a Macro Wheel, L1 and R1 (Left and Right on the keyboard) go to your other Macro Wheels that have actions. "
        .. "L1 and R1 switch between messages, emotes, quests, local actions and recent chat. LT and RT change wheel pages. "
        .. "In Quests, Left and Right change the sort, LT and RT jump between groups, the right stick scrolls the quest text, X sends the link with your progress, and View or M shows the quest on the map outside combat. "
        .. "Tilt the right stick to select. Release it to use messages, emotes, local actions and Macro Wheel actions when enabled; "
        .. "saving a view, a pull countdown, rolling, resetting instances and leaving the party always require A or R3. A or R3 also uses other selections. "
        .. "On a wheel with hidden entries, X or H shows or hides them; Toggle hidden in Console does the same. "
        .. "B cancels, and Y cycles chat destinations for messages and quest links. You can also click a choice.\n\n"
        .. "In the Macro Wheel tab, choose a slot and then an action, or drag a spell, item or macro onto the wheel. This works outside combat and uses no action bar slots.\n\n"
        .. "The Quest Item Wheel (the bag icon) fills itself with the usable quest items in your bags, nearest quest first. "
        .. "A, R3 or Enter without choosing uses the nearest item. Its items stay as they are in combat.\n\n"
        .. "The Chat tab shows the links in recent chat lines. There you can reply or whisper with a message, invite the "
        .. "player, or add a waypoint from coordinates. Replies to public channels are not sent on stick release.\n\n"
        .. "Quick Chat defaults to raid, party, or say. Y cycles say, party, raid, the current or last "
        .. "targeted player, and the last three players who whispered you this session while the module was enabled."
end
