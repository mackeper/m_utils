local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_gamepad",
    description = "Quick Chat preset messages for gamepad and action bars",
    defaultEnabled = true,
})

local defaultPresets = {
    "Hello!", "Thanks!", "Well played!",
    "Ready!", "One moment", "Need help!",
    "On my way!", "Out of mana", "Goodbye!",
}
local macroName = "m Quick Chat"
local macroBody = "/quickchat"
local icon = "UI_Chat"

BINDING_HEADER_MUTILS_GAMEPAD = "m_utils Gamepad"
BINDING_NAME_MUTILS_QUICK_CHAT = "Open Quick Chat"

local function GetChannel()
    return IsInRaid() and "RAID" or IsInGroup() and "PARTY" or "SAY"
end

function mod:RefreshChannel()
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
    if not self.enabled or not self.display:IsShown() then return end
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
end

local function ValidPreset(text)
    return type(text) == "string" and #text <= 255 and text:find("%S") ~= nil
end

function mod:RefreshSelection()
    if not self.buttons then return end
    local count = #self.db.presets
    if count == 0 then
        self.selected, self.firstRow = nil, 0
    else
        self.selected = math.max(1, math.min(count, self.selected or 1))
        local row = math.floor((self.selected - 1) / 3)
        local maxFirstRow = math.max(0, math.ceil(count / 3) - 3)
        self.firstRow = math.max(0, math.min(self.firstRow or 0, maxFirstRow))
        if row < self.firstRow then self.firstRow = row end
        if row >= self.firstRow + 3 then self.firstRow = row - 2 end
    end
    for i, button in ipairs(self.buttons) do
        local index = self.firstRow * 3 + i
        button.presetIndex = index <= count and index or nil
        if button.presetIndex then
            button:SetText(self.db.presets[index])
            button:Show()
        else
            button:Hide()
        end
        if index == self.selected then button:LockHighlight() else button:UnlockHighlight() end
    end
    if self.emptyLabel then
        if count == 0 then self.emptyLabel:Show() else self.emptyLabel:Hide() end
    end
    if self.selectedText then
        self.selectedText:SetText(self.selected and self.db.presets[self.selected] or "")
    end
    if self.positionLabel then
        self.positionLabel:SetText(count > 9 and (self.selected .. " / " .. count) or "")
    end
    if self.previousPage then
        if count > 9 then self.previousPage:Show(); self.nextPage:Show()
        else self.previousPage:Hide(); self.nextPage:Hide() end
    end
end

function mod:RefreshPresetEditor()
    if not self.presetEdit then return end
    local count = #self.db.presets
    self.editIndex = count > 0 and math.max(1, math.min(count, self.editIndex or 1)) or nil
    self.presetPosition:SetText(self.editIndex and ("Message " .. self.editIndex .. " / " .. count) or "No messages")
    self.presetEdit:SetText(self.editIndex and self.db.presets[self.editIndex] or "")
    local width = self.editorContent:GetWidth()
    local buttonWidth = math.floor((width - 16) / 3)
    for i, text in ipairs(self.db.presets) do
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
        button:SetText(text)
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

function mod:AddPreset(text)
    if not ValidPreset(text) then return false end
    table.insert(self.db.presets, text)
    self.editIndex = #self.db.presets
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
    if not self.enabled or not self.display:IsShown() or not self.selected then return end
    local count = #self.db.presets
    local row = math.floor((self.selected - 1) / 3)
    local col = (self.selected - 1) % 3
    row = math.max(0, math.min(math.floor((count - 1) / 3), row + dy))
    col = math.max(0, math.min(2, col + dx))
    self.selected = math.min(count, row * 3 + col + 1)
    self:RefreshSelection()
end

function mod:SendSelected()
    if not self.enabled or not self.display:IsShown() or not self.selected then return end
    local channel = self.channelChosen and self.channel or GetChannel()
    C_ChatInfo.SendChatMessage(self.db.presets[self.selected], channel, nil, self.recipient)
    self.display:Hide()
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
    else return true end
    return false
end

function mod:CreateDisplay()
    if self.display then return end
    local frame = self:TrackFrame(CreateFrame("Frame", "m_utilsQuickChatFrame", UIParent, "BackdropTemplate"))
    frame:SetSize(450, 325)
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
    self.channelLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.channelLabel:SetPoint("TOP", 0, -38)
    local hint = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOM", 0, 16)
    hint:SetText("D-pad: select    A: send    B: cancel    Y: chat")
    self.emptyLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.emptyLabel:SetPoint("TOP", 0, -120)
    self.emptyLabel:SetText("No messages. Add one in m_gamepad settings.")
    self.selectedText = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.selectedText:SetPoint("TOP", 0, -202)
    self.selectedText:SetSize(400, 68)
    self.selectedText:SetJustifyH("CENTER")
    if self.selectedText.SetJustifyV then self.selectedText:SetJustifyV("TOP") end
    self.selectedText:SetWordWrap(true)
    if self.selectedText.SetNonSpaceWrap then self.selectedText:SetNonSpaceWrap(true) end
    self.positionLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.positionLabel:SetPoint("BOTTOM", 0, 34)
    self.previousPage = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    self.previousPage:SetSize(42, 24)
    self.previousPage:SetPoint("BOTTOMLEFT", 20, 12)
    self.previousPage:SetText("<")
    self.previousPage:SetScript("OnClick", function() self:MoveSelection(0, -3) end)
    self.nextPage = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    self.nextPage:SetSize(42, 24)
    self.nextPage:SetPoint("BOTTOMRIGHT", -20, 12)
    self.nextPage:SetText(">")
    self.nextPage:SetScript("OnClick", function() self:MoveSelection(0, 3) end)
    self.buttons = {}
    for i = 1, 9 do
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(128, 36)
        button:SetPoint("TOPLEFT", 25 + ((i - 1) % 3) * 136, -62 - math.floor((i - 1) / 3) * 44)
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
    self.display = frame
end

function mod:ToggleQuickChat()
    if not self.enabled then return end
    if self.display:IsShown() then
        self.display:Hide()
    else
        self.selected, self.firstRow = 1, 0
        self.channel, self.recipient, self.channelChosen = GetChannel(), nil, false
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
    heading:SetText("Quick Chat messages")
    self.editorScroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    self.editorScroll:SetPoint("TOPLEFT", 24, offset - 75)
    self.editorScroll:SetSize(parent:GetWidth() - 80, 125)
    self.editorContent = CreateFrame("Frame", nil, self.editorScroll)
    self.editorContent:SetSize(self.editorScroll:GetWidth(), 1)
    self.editorScroll:SetScrollChild(self.editorContent)
    self.editorButtons = {}
    self.presetPosition = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.presetPosition:SetPoint("TOPLEFT", 24, offset - 209)

    self.presetEdit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    self.presetEdit:SetSize(540, 28)
    self.presetEdit:SetPoint("TOPLEFT", 30, offset - 231)
    self.presetEdit:SetAutoFocus(false)
    if self.presetEdit.SetMaxLetters then self.presetEdit:SetMaxLetters(255) end
    self.presetEdit:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    self.presetEdit:SetScript("OnHide", function(box) box:ClearFocus() end)
    self.presetStatus = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.presetStatus:SetPoint("TOPLEFT", 24, offset - 305)
    local function action(label, x, callback)
        local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        button:SetSize(110, 28)
        button:SetPoint("TOPLEFT", x, offset - 268)
        button:SetText(label)
        button:SetScript("OnClick", function()
            local ok = callback()
            self.presetStatus:SetText(ok and "" or "Select a message and enter non-empty text of at most 255 bytes.")
        end)
        return button
    end
    self.savePresetButton = action("Save changes", 24, function()
        return self:UpdatePreset(self.editIndex, self.presetEdit:GetText())
    end)
    self.addPresetButton = action("Add message", 144, function()
        return self:AddPreset(self.presetEdit:GetText())
    end)
    self.removePresetButton = action("Remove", 264, function()
        return self:RemovePreset(self.editIndex)
    end)
    self:RefreshPresetEditor()

    local help = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    help:SetPoint("TOPLEFT", 24, offset - 331)
    help:SetWidth(parent:GetWidth() - 48)
    help:SetJustifyH("LEFT")
    help:SetText("Select a message in the grid. Edit its text and save, add the text as a new "
        .. "message, or remove the selected message. Messages are saved per character.\n\n"
        .. "Drag the chat icon to an action bar, or click it and then click an action slot. "
        .. "This creates a character macro when needed; macro creation and pickup require being out of combat.\n\n"
        .. "For direct gamepad access, assign Open Quick Chat in WoW's key bindings under m_utils Gamepad. "
        .. "D-pad selects a message, A sends it, B cancels, and Y cycles chat destinations. "
        .. "You can also click a message.\n\n"
        .. "Quick Chat defaults to raid, party, or say. Y cycles say, party, raid, and the last "
        .. "three players who whispered you this session while the module was enabled.")
end
