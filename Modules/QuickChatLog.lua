local addon = _G.m_utils
local mod = addon and addon:GetModule("m_gamepad")
if not mod then return end

-- Recent player chat for the Chat tab of Quick Chat, kept in memory only. It listens to the chat events itself, so it
-- works with any chat addon.
local maxLines = 100 -- per group, so a busy channel cannot push out whispers
local types = {
    SAY = { group = "nearby", reply = "SAY", name = "Say" },
    YELL = { group = "nearby", reply = "YELL", name = "Yell" },
    PARTY = { group = "group", reply = "PARTY", name = "Party" },
    PARTY_LEADER = { group = "group", reply = "PARTY", name = "Party leader", color = "PARTY" },
    RAID = { group = "group", reply = "RAID", name = "Raid" },
    RAID_LEADER = { group = "group", reply = "RAID", name = "Raid leader" },
    RAID_WARNING = { group = "group", reply = "RAID", name = "Raid warning" },
    INSTANCE_CHAT = { group = "group", reply = "INSTANCE_CHAT", name = "Instance" },
    INSTANCE_CHAT_LEADER = { group = "group", reply = "INSTANCE_CHAT", name = "Instance leader" },
    GUILD = { group = "group", reply = "GUILD", name = "Guild" },
    OFFICER = { group = "group", reply = "OFFICER", name = "Officer" },
    WHISPER = { group = "whispers", reply = "WHISPER", name = "Whisper" },
    WHISPER_INFORM = { group = "whispers", reply = "WHISPER", name = "Whisper from you" },
    CHANNEL = { group = "channels", reply = "CHANNEL", name = "Channel" },
}
local linkKinds = { item = true, quest = true, questie = true, spell = true, enchant = true }

mod.chatLogFilters = { "All", "Links", "Whispers", "Group", "Channels" }
local filterGroups = { Whispers = "whispers", Group = "group", Channels = "channels" }

-- The value as text, or nil when it is empty or the client hides it from addons.
local function Text(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return type(value) == "string" and value ~= "" and value or nil
end

local function WithoutCodes(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn.-:", ""):gsub("|r", ""):gsub("|T.-|t", "")
        :gsub("|A.-|a", ""):gsub("|", ""))
end

function mod:GetChatPlainText(text)
    return WithoutCodes(text:gsub("|H.-|h(.-)|h", "%1"))
end

function mod:FindChatLinks(text)
    local links = {}
    for data, label in text:gmatch("|H(.-)|h(.-)|h") do
        local kind = data:match("^(%a+):")
        if linkKinds[kind] then
            local id = tonumber(data:match("^%a+:(%d+)"))
            if kind == "questie" then kind = "quest" end
            if id then links[#links + 1] = { kind = kind, id = id, data = data, text = WithoutCodes(label) } end
        end
    end
    -- Questie sends quests as text, such as [[12] The Defias Brotherhood (65)].
    for bracket in text:gsub("|H.-|h.-|h", ""):gmatch("%b[]") do
        local title, id = bracket:match("^%[(.+) %((%d+)%)%]$")
        if id then
            links[#links + 1] = { kind = "quest", id = tonumber(id), data = "quest:" .. id, text = "[" .. title .. "]" }
        end
    end
    return links
end

-- Two numbers below 100, such as "46, 74" or "46.2 74.5". Prices such as 1,000 and small counts such as 2,3 are not
-- coordinates. A map pin link has its own map, which is returned too.
function mod:FindChatCoordinates(text)
    local map, pinX, pinY = text:match("|Hworldmap:(%d+):(%d+):(%d+)")
    if map and tonumber(pinX) <= 10000 and tonumber(pinY) <= 10000 then
        return tonumber(pinX) / 100, tonumber(pinY) / 100, tonumber(map)
    end
    text = WithoutCodes(text:gsub("|H.-|h.-|h", " "))
    for _, pattern in ipairs({ "%f[%w%.](%d+%.?%d*)%s*,%s*(%d+%.?%d*)%f[^%w]", "%f[%w%.](%d+%.%d+)%s+(%d+%.%d+)%f[^%w]" }) do
        for x, y in text:gmatch(pattern) do
            local left, right = tonumber(x), tonumber(y)
            if left and right and left < 100 and right < 100 and not x:find("^0%d") and not y:find("^0%d")
                and (left >= 10 or right >= 10 or (x .. y):find(".", 1, true)) then
                return left, right
            end
        end
    end
end

function mod:RecordChatLine(event, ...)
    local kind = event:match("^CHAT_MSG_(.+)$")
    local info = types[kind]
    local message, sender, _, channelTitle, _, _, _, channelNumber, channelName, _, _, guid = ...
    message, sender = Text(message), Text(sender)
    if not info or not message or not sender then return end
    local line = {
        kind = kind, group = info.group, reply = info.reply, source = info.name, sender = sender, time = time(),
        name = Ambiguate and Ambiguate(sender, "none") or sender,
        text = self:GetChatPlainText(message), links = self:FindChatLinks(message),
    }
    if kind == "CHANNEL" then
        channelTitle = Text(channelTitle)
        line.channelName = Text(channelName) or channelTitle and channelTitle:gsub("^%d+%.%s*", "") or nil
        if not line.channelName then return end
        if not (issecretvalue and issecretvalue(channelNumber)) then line.channelNumber = channelNumber end
        line.source = line.channelName
    end
    line.x, line.y, line.mapID = self:FindChatCoordinates(message)
    local navigate = addon:GetModule("m_navigate")
    if line.x and not line.mapID and navigate then
        -- Without a zone in the text, use the zone you are in now; you may have left it when you read the line.
        line.mapID = navigate:FindZone(line.text) or navigate:GetCurrentMap()
    end
    if kind ~= "WHISPER_INFORM" then
        guid = Text(guid)
        local ownGUID = Text(UnitGUID and UnitGUID("player"))
        if guid and ownGUID then
            line.own = guid == ownGUID
        else
            line.own = line.name == Text(UnitName("player"))
        end
    end
    local color = ChatTypeInfo and (ChatTypeInfo[kind == "CHANNEL" and "CHANNEL" .. tostring(line.channelNumber) or kind]
        or ChatTypeInfo[info.reply])
    if color and color.r then line.r, line.g, line.b = color.r, color.g, color.b end

    self.chatLog = self.chatLog or {}
    local lines = self.chatLog[info.group] or {}
    self.chatLog[info.group] = lines
    self.chatLogCount = (self.chatLogCount or 0) + 1
    line.order = self.chatLogCount
    lines[#lines + 1] = line
    if #lines > maxLines then table.remove(lines, 1) end
    if self.display and self.display:IsShown() and self.activeGrid == "chat" then self:RefreshChatLog() end
end

-- The recorded lines that pass a filter, newest first.
function mod:GetChatLines(filter)
    local found = {}
    for group, lines in pairs(self.chatLog or {}) do
        if not filterGroups[filter] or filterGroups[filter] == group then
            for _, line in ipairs(lines) do
                if filter ~= "Links" or #line.links > 0 then found[#found + 1] = line end
            end
        end
    end
    table.sort(found, function(a, b) return a.order > b.order end)
    return found
end

function mod:RegisterChatLog()
    for kind in pairs(types) do
        self:RegisterEvent("CHAT_MSG_" .. kind, self.RecordChatLine)
    end
end

-- Channel numbers can change after a line was written, so the number is looked up by name when sending.
function mod:GetReplyChannelNumber()
    local reply = self.replyChannel
    if not reply or type(GetChannelName) ~= "function" then return nil end
    local number = GetChannelName(reply.name)
    if type(number) == "number" and number > 0 then return number end
    if type(reply.number) ~= "number" then return nil end
    local current, name = GetChannelName(reply.number)
    return type(current) == "number" and current > 0 and name == reply.name and current or nil
end
