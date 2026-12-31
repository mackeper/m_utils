local addon = _G.m_utils
local mod = addon and addon:GetModule("m_gamepad")
if not mod then return end

-- The Chat tab of Quick Chat: recent lines on the left, the selected line, its links and its actions on the right.
-- Links are shown as text. The game's own tooltips and link handlers would be tainted by a call from here.
local listRows, rowHeight, listWidth, textWidth = 15, 26, 370, 365
local gold, green, gray = "|cffffd100", "|cff7fe07f", "|cff909090"
local slots = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 }, INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16, 17 }, INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 },
    INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 }, INVTYPE_TABARD = { 19 },
}

local function IsSecret(value)
    return issecretvalue and issecretvalue(value) or false
end

local function Colored(text, color)
    if IsSecret(color) or type(color) ~= "table" or IsSecret(color.r) or IsSecret(color.g) or IsSecret(color.b)
        or type(color.r) ~= "number" or type(color.g) ~= "number" or type(color.b) ~= "number" then return text end
    return string.format("|cff%02x%02x%02x%s|r", math.floor(color.r * 255), math.floor(color.g * 255),
        math.floor(color.b * 255), text)
end

-- The text of one of the game's tooltips, or nil when it has none that can be read.
local function TooltipText(method, ...)
    if not C_TooltipInfo or type(C_TooltipInfo[method]) ~= "function" then return nil end
    local ok, data = pcall(C_TooltipInfo[method], ...)
    if not ok or IsSecret(data) or type(data) ~= "table" or IsSecret(data.lines) or type(data.lines) ~= "table" then
        return nil
    end
    local lines = {}
    for _, line in ipairs(data.lines) do
        if not IsSecret(line) then
            local left, right = line.leftText, line.rightText
            if not IsSecret(left) and type(left) == "string" and left ~= "" then
                left = Colored(left, line.leftColor)
                if not IsSecret(right) and type(right) == "string" and right ~= "" then
                    left = left .. "   " .. Colored(right, line.rightColor)
                end
                lines[#lines + 1] = left
            end
        end
    end
    return #lines > 0 and table.concat(lines, "\n") or nil
end

local function QuestFlag(method, questID)
    if not C_QuestLog or type(C_QuestLog[method]) ~= "function" then return false end
    local ok, value = pcall(C_QuestLog[method], questID)
    return ok and not IsSecret(value) and value and true or false
end

function mod:GetChatItemText(link)
    if C_Item and C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(link.id) then
        if self.chatItemRequest == link.id then return gray .. "Item details unavailable.|r" end
        if C_Item.RequestLoadItemDataByID then
            self.chatItemPending = link.id
            C_Item.RequestLoadItemDataByID(link.id)
            return "Loading..."
        end
    end
    local text = TooltipText("GetHyperlink", link.data) or gray .. "Item details unavailable.|r"
    local equipLoc = C_Item and C_Item.GetItemInfoInstant and select(4, C_Item.GetItemInfoInstant(link.id))
    if not slots[equipLoc] then return text end
    local worn = {}
    for _, slot in ipairs(slots[equipLoc]) do worn[#worn + 1] = TooltipText("GetInventoryItem", "player", slot) end
    return text .. "\n\n" .. gold .. "Equipped|r\n"
        .. (#worn > 0 and table.concat(worn, "\n\n") or "Nothing in this slot.")
end

function mod:GetChatQuestText(link)
    local inLog = QuestFlag("IsOnQuest", link.id) or QuestFlag("GetLogIndexForQuestID", link.id)
    local status = inLog and green .. "In your log|r" or QuestFlag("IsQuestFlaggedCompleted", link.id)
        and green .. "Completed|r" or gray .. "Not in your log|r"
    local text = not inLog and TooltipText("GetHyperlink", link.data) or self:GetQuestObjectivesText({ id = link.id })
    return gold .. link.text .. "|r\n" .. status .. "\n\n" .. text
end

function mod:GetChatLinkText(link)
    if link.kind == "item" then return self:GetChatItemText(link) end
    if link.kind == "quest" then return self:GetChatQuestText(link) end
    return TooltipText("GetHyperlink", link.data) or gray .. "Details unavailable.|r"
end

function mod:ChatItemLoaded(itemID)
    if IsSecret(itemID) or not itemID or itemID ~= self.chatItemPending then return end
    self.chatItemPending, self.chatItemRequest = nil, itemID
    if self.display:IsShown() and self.activeGrid == "chat" then self:RefreshChatDetails() end
end

local function CanWhisper(line)
    return line and not line.own and line.reply ~= "WHISPER"
end

local function CanInvite(line)
    return line and not line.own and C_PartyInfo and type(C_PartyInfo.InviteUnit) == "function"
end

function mod:ScrollChatText(distance)
    local scroll = self.chatScroll
    local maximum = math.max(0, self.chatScrollContent:GetHeight() - scroll:GetHeight())
    scroll:SetVerticalScroll(math.max(0, math.min(maximum, scroll:GetVerticalScroll() + distance)))
end

local function TextHeight(font)
    local height = font.GetStringHeight and font:GetStringHeight()
    if type(height) == "number" and height > 0 then return height end
    local text = font:GetText() or ""
    return math.max(select(2, text:gsub("\n", "")) + 1, math.ceil(#text / 55)) * 16
end

function mod:RefreshChatDetails()
    local line = self.chatLine
    self.chatDetailLine = line
    local links = line and line.links or {}
    self.chatLinkIndex = math.max(1, math.min(#links, self.chatLinkIndex or 1))
    self.chatSender:SetText(line and (line.kind == "WHISPER_INFORM" and "To " or "") .. line.name or "")
    self.chatSource:SetText(line and line.source .. "  " .. date("%H:%M", line.time) or "")
    self.chatLinkCount:SetText(#links > 1 and "Link " .. self.chatLinkIndex .. " / " .. #links or "")
    local navigate = line and line.x and line.mapID and addon:GetModule("m_navigate")
    self.chatMessage:SetText((line and line.text or "") .. (navigate and "\n\n" .. gold .. "Waypoint:|r "
        .. navigate:GetPlaceText(line.mapID, line.x / 100, line.y / 100) or ""))
    local link = links[self.chatLinkIndex]
    self.chatLinkText:SetText(link and self:GetChatLinkText(link) or "")
    self.chatScrollContent:SetSize(textWidth, math.max(self.chatScroll:GetHeight(),
        TextHeight(self.chatMessage) + 14 + TextHeight(self.chatLinkText)))
    self:ScrollChatText(0)
    local function Show(button, shown) if shown then button:Show() else button:Hide() end end
    Show(self.chatReplyButton, line)
    Show(self.chatWhisperButton, CanWhisper(line))
    Show(self.chatInviteButton, CanInvite(line))
    Show(self.chatWaypointButton, line and line.x)
end

function mod:RefreshChatList()
    local lines = self.chatLines
    local last = math.max(0, #lines - listRows)
    self.chatOffset = math.max(0, math.min(last, self.chatOffset or 0))
    for i, button in ipairs(self.chatButtons) do
        local line = lines[self.chatOffset + i]
        button.line = line
        if line then
            button:SetText(Colored(line.name .. ": " .. line.text:gsub("\n", " "), line))
            button.status:SetText(date("%H:%M", line.time))
            if line == self.chatLine then button:LockHighlight() else button:UnlockHighlight() end
            button:Show()
        else
            button:UnlockHighlight()
            button:Hide()
        end
    end
    if last > 0 then
        local height = listRows * rowHeight
        self.chatThumb:SetHeight(height * listRows / #lines)
        self.chatThumb:SetPoint("TOPRIGHT", self.chatList, "TOPRIGHT", 7, -height * self.chatOffset / #lines)
        self.chatThumb:Show()
    else
        self.chatThumb:Hide()
    end
end

local function IndexOf(lines, wanted)
    for i, line in ipairs(lines) do
        if line == wanted then return i end
    end
end

-- Reads the recorded lines again. The selected line stays selected, and in the same row, when new chat arrives.
function mod:RefreshChatLog()
    local oldIndex = self.chatLines and IndexOf(self.chatLines, self.chatLine)
    local filter = self.chatFilter or "All"
    local lines = self:GetChatLines(filter)
    local index = IndexOf(lines, self.chatLine)
    if index and oldIndex and self.chatFollowed == self.chatLine then
        self.chatOffset = (self.chatOffset or 0) + index - oldIndex
    end
    index = index or math.min(#lines, oldIndex or 1)
    self.chatLines, self.chatLine = lines, lines[index]
    -- Follow the selection when it moves, but leave a list scrolled by mouse where it is.
    if self.chatLine and self.chatLine ~= self.chatFollowed then
        self.chatOffset = math.max(index - listRows, math.min(index - 1, self.chatOffset or 0))
    end
    self.chatFollowed = self.chatLine
    for name, button in pairs(self.chatFilterButtons) do
        if name == filter then button:LockHighlight() else button:UnlockHighlight() end
    end
    self.chatCount:SetText(#lines > 0 and index .. " / " .. #lines or "")
    self:RefreshChatList()
    if self.chatDetailLine ~= self.chatLine or not self.chatLine then
        self.chatLinkIndex, self.chatItemRequest = 1, nil
        self.chatScroll:SetVerticalScroll(0)
        self:RefreshChatDetails()
    end
    self.chatPane:Show()
    self.emptyLabel:SetText(filter == "All" and "No chat since you logged in or reloaded." or "No lines with this filter.")
    if #lines == 0 then self.emptyLabel:Show() else self.emptyLabel:Hide() end
end

function mod:OpenChatLog()
    self.chatLine, self.chatLines, self.chatDetailLine, self.chatFollowed, self.chatOffset = nil, nil, nil, nil, 0
    self:RefreshSelection()
end

function mod:SelectChatLine(line)
    if not line then return end
    self.chatLine = line
    self:RefreshChatLog()
end

function mod:MoveChatSelection(direction)
    local index = IndexOf(self.chatLines, self.chatLine)
    if index then self:SelectChatLine(self.chatLines[index + direction]) end
end

function mod:SetChatFilter(name)
    self.chatFilter, self.chatFollowed = name, nil
    self:RefreshChatLog()
end

function mod:CycleChatFilter(direction)
    local filters = self.chatLogFilters
    self:SetChatFilter(filters[(IndexOf(filters, self.chatFilter or "All") - 1 + direction) % #filters + 1])
end

function mod:CycleChatLink(direction)
    local count = self.chatLine and #self.chatLine.links or 0
    if count < 2 then return end
    self.chatLinkIndex = (self.chatLinkIndex - 1 + direction) % count + 1
    self.chatItemRequest = nil
    self.chatScroll:SetVerticalScroll(0)
    self:RefreshChatDetails()
end

-- Opens the Messages wheel with the destination already chosen.
function mod:ReplyToChatLine(whisper)
    local line = self.chatLine
    if not line or whisper and not CanWhisper(line) then return end
    self.channel = whisper and "WHISPER" or line.reply
    self.recipient = self.channel == "WHISPER" and line.sender or nil
    self.replyChannel = self.channel == "CHANNEL" and { name = line.channelName, number = line.channelNumber } or nil
    self.channelChosen, self.targetRecipient = true, false
    self:SelectGrid("messages")
end

function mod:InviteChatSender()
    local line = self.chatLine
    if not CanInvite(line) then return end
    if pcall(C_PartyInfo.InviteUnit, line.sender) then
        self:Print("Inviting " .. line.name .. ".")
    else
        self:Print("Could not invite " .. line.name .. ".")
    end
end

function mod:AddChatWaypoint()
    local line = self.chatLine
    if not line or not line.x then return end
    local navigate = addon:GetModule("m_navigate")
    if not navigate or not navigate:IsEnabled() then
        self:Print("Enable m_navigate to add waypoints.")
        return
    end
    navigate:AddWaypoint(line.mapID, line.x / 100, line.y / 100, not line.own and "From " .. line.name or nil)
end

local actions = {
    PADDUP = function(self) self:MoveChatSelection(-1) end,
    PADDDOWN = function(self) self:MoveChatSelection(1) end,
    PADDLEFT = function(self) self:CycleChatFilter(-1) end,
    PADDRIGHT = function(self) self:CycleChatFilter(1) end,
    PADLTRIGGER = function(self) self:CycleChatLink(-1) end,
    PADRTRIGGER = function(self) self:CycleChatLink(1) end,
    PAD1 = function(self) self:ReplyToChatLine() end,
    PAD4 = function(self) self:ReplyToChatLine(true) end,
    PAD3 = function(self) self:InviteChatSender() end,
    PADBACK = function(self) self:AddChatWaypoint() end,
}
actions.PADRSTICK = actions.PAD1
local keys = {
    UP = "PADDUP", DOWN = "PADDDOWN", LEFT = "PADDLEFT", RIGHT = "PADDRIGHT", PAGEUP = "PADLTRIGGER",
    PAGEDOWN = "PADRTRIGGER", ENTER = "PAD1", C = "PAD4", X = "PAD3", M = "PADBACK",
}

function mod:HandleChatPadButton(button)
    if not actions[button] then return false end
    actions[button](self)
    return true
end

function mod:HandleChatKey(key)
    return keys[key] ~= nil and self:HandleChatPadButton(keys[key])
end

function mod:CreateChatPane(frame)
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetAllPoints()
    pane:Hide()
    pane:SetScript("OnHide", function() self.chatStick = nil end)
    pane:SetScript("OnUpdate", function(_, elapsed)
        if self.chatStick then self:ScrollChatText(-self.chatStick * 400 * elapsed) end
    end)
    self.chatPane = pane

    local function Text(parent, fontObject, width)
        local font = parent:CreateFontString(nil, "ARTWORK", fontObject)
        self:EnlargeWheelText(font)
        if width then font:SetWidth(width) end
        font:SetJustifyH("LEFT")
        return font
    end

    local label = Text(pane, "GameFontNormal")
    label:SetPoint("TOPLEFT", 22, -95)
    label:SetText("Show")
    self.chatFilterButtons = {}
    for i, name in ipairs(self.chatLogFilters) do
        local button = addon:CreateButton("choice", nil, pane)
        button:SetSize(95, 26)
        button:SetPoint("TOPLEFT", 90 + (i - 1) * 100, -90)
        button:SetText(name)
        button:SetScript("OnClick", function() self:SetChatFilter(name) end)
        self.chatFilterButtons[name] = button
    end
    self.chatCount = Text(pane, "GameFontHighlightSmall")
    self.chatCount:SetPoint("TOPRIGHT", -22, -96)

    local list = CreateFrame("Frame", nil, pane)
    list:SetPoint("TOPLEFT", 20, -124)
    list:SetSize(listWidth, listRows * rowHeight)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        self.chatOffset = (self.chatOffset or 0) - delta * 3
        self:RefreshChatList()
    end)
    self.chatList = list
    self.chatThumb = list:CreateTexture(nil, "ARTWORK")
    self.chatThumb:SetWidth(3)
    self.chatThumb:SetColorTexture(0.68, 0.53, 0.30, 0.8)
    self.chatButtons = {}
    for i = 1, listRows do
        local button = addon:CreateButton("row", nil, list)
        button:SetSize(listWidth, rowHeight - 2)
        button:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
        local title = button.GetFontString and button:GetFontString()
        if title then title:SetPoint("RIGHT", -56, 0) end
        button.status = Text(button, "GameFontDisableSmall")
        button.status:SetPoint("RIGHT", -10, 0)
        button:SetScript("OnClick", function(clicked) self:SelectChatLine(clicked.line) end)
        button:Hide()
        self.chatButtons[i] = button
    end

    self.chatSender = Text(pane, "GameFontNormalLarge", 385)
    self.chatSender:SetPoint("TOPLEFT", 412, -126)
    self.chatSender:SetWordWrap(false)
    self.chatSource = Text(pane, "GameFontDisableSmall", 290)
    self.chatSource:SetPoint("TOPLEFT", 412, -148)
    self.chatSource:SetWordWrap(false)
    self.chatLinkCount = Text(pane, "GameFontHighlightSmall")
    self.chatLinkCount:SetPoint("TOPRIGHT", -22, -148)

    local scroll = CreateFrame("ScrollFrame", nil, pane, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 412, -172)
    scroll:SetSize(textWidth, 262)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(textWidth, 262)
    scroll:SetScrollChild(content)
    self.chatScroll, self.chatScrollContent = scroll, content
    self.chatMessage = Text(content, "GameFontHighlight", textWidth)
    self.chatMessage:SetPoint("TOPLEFT", 0, 0)
    self.chatMessage:SetWordWrap(true)
    self.chatLinkText = Text(content, "GameFontHighlightSmall", textWidth)
    self.chatLinkText:SetPoint("TOPLEFT", self.chatMessage, "BOTTOMLEFT", 0, -14)
    self.chatLinkText:SetWordWrap(true)

    local function ActionButton(column, row, onClick)
        local button = addon:CreateButton("action", nil, pane)
        button:SetSize(191, 32)
        button:SetPoint("TOPLEFT", 412 + column * 197, -442 - row * 37)
        button:SetScript("OnClick", onClick)
        return button
    end
    self.chatReplyButton = ActionButton(0, 0, function() self:ReplyToChatLine() end)
    self.chatWhisperButton = ActionButton(1, 0, function() self:ReplyToChatLine(true) end)
    self.chatInviteButton = ActionButton(0, 1, function() self:InviteChatSender() end)
    self.chatWaypointButton = ActionButton(1, 1, function() self:AddChatWaypoint() end)

    local line = pane:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", 20, 52)
    line:SetPoint("BOTTOMRIGHT", -20, 52)
    line:SetColorTexture(0.68, 0.53, 0.30, 0.4)
end
