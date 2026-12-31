local mod, addon = ...

local names = { "C_ChatInfo", "InCombatLockdown", "IsInRaid", "IsInGroup", "UnitExists", "UnitGUID", "UnitName", "issecretvalue",
    "C_TooltipInfo", "C_Item", "C_QuestLog", "C_PartyInfo", "GetChannelName", "C_Map", "Ambiguate", "time", "date", "ChatTypeInfo" }
local fields = { "chatLog", "chatFilter", "chatLine", "chatLines", "channel", "recipient", "channelChosen", "whisperSenders",
    "padInput", "GetStickWedge", "Print" }
local saved, savedFields = {}, {}
for _, name in ipairs(names) do saved[name] = _G[name] end
for _, name in ipairs(fields) do savedFields[name] = rawget(mod, name) end
local navigate = addon:GetModule("m_navigate")
local savedAdd, savedNavigate = rawget(navigate, "AddWaypoint"), navigate.enabled
local wasEnabled, savedOptIn, savedPresets = mod.enabled, mod.db.enabled, mod.db.presets
local savedHidden, savedRelease = mod.db.hiddenMessages, mod.db.sendOnRelease

local secret, sent, invited, printed, waypoints, requested = {}, {}, {}, {}, {}, {}
local channels, cached, onQuest, completed = { ["Trade - City"] = 2 }, true, {}, {}
C_ChatInfo = {
    SendChatMessage = function(message, channel, _, target)
        sent[#sent + 1] = { message = message, channel = channel, target = target }
    end,
    PerformEmote = function() end,
}
InCombatLockdown = function() return false end
IsInRaid, IsInGroup, UnitExists = InCombatLockdown, InCombatLockdown, InCombatLockdown
UnitGUID = function() return "Player-Me" end
UnitName = function() return "Me" end
issecretvalue = function(value) return value == secret end
Ambiguate = function(name) return (name:gsub("%-Home$", "")) end
time, date = os.time, os.date
ChatTypeInfo = { SAY = { r = 1, g = 1, b = 1 } }
C_TooltipInfo = {
    GetHyperlink = function(link)
        return link:find("^item") and { lines = { { leftText = "Sharp Axe", rightText = "Axe" }, { leftText = secret } } } or { lines = {} }
    end,
    GetInventoryItem = function(_, slot) return slot == 16 and { lines = { { leftText = "Old Axe" } } } or nil end,
}
C_Item = {
    IsItemDataCachedByID = function() return cached end,
    RequestLoadItemDataByID = function(id) requested[#requested + 1] = id end,
    GetItemInfoInstant = function(id) return id, "Weapon", "Axe", "INVTYPE_WEAPON" end,
}
C_QuestLog = {
    IsOnQuest = function(id) return onQuest[id] or false end,
    IsQuestFlaggedCompleted = function(id) return completed[id] or false end,
    GetQuestObjectives = function() return { { text = "Wolves: 1/5", finished = false } } end,
}
C_PartyInfo = { InviteUnit = function(name) invited[#invited + 1] = name end }
GetChannelName = function(key)
    for name, number in pairs(channels) do
        if key == name or key == number then return number, name end
    end
    return 0
end
local currentMap = 1
C_Map = {
    GetBestMapForUnit = function() return currentMap end,
    GetMapInfo = function(id) return { name = ({ "Westfall", "Duskwood", "The Barrens" })[id] or "World", parentMapID = id < 9 and 9 or 0 } end,
    GetMapChildrenInfo = function(id)
        assert(id == 9)
        return { { mapID = 1, name = "Westfall" }, { mapID = 2, name = "Duskwood" }, { mapID = 3, name = "The Barrens" } }
    end,
}
mod.GetStickWedge = function() end
mod.Print = function(_, text) printed[#printed + 1] = text end

local item = "|cffffffff|Hitem:100:0:0|h[Sharp Axe]|h|r"
local quest = "|cffffff00|Hquest:65:12|h[Brotherhood]|h|r"
local function Say(kind, message, sender, guid, channelTitle, number, channel)
    mod._eventFrame.scripts.OnEvent(mod._eventFrame, "CHAT_MSG_" .. kind, message, sender or "Ann Oak-Home", "",
        channelTitle, "", "", 0, number, channel, 0, 1, guid or "Player-Ann")
end
local function Trade(message, sender) Say("CHANNEL", message, sender, nil, "2. Trade - City", 2, "Trade - City") end
local function Open()
    if mod.display:IsShown() then mod.display:Hide() end
    mod:ToggleQuickChat()
    mod:HandlePadButton("PADLSHOULDER")
    assert(mod.activeGrid == "chat" and mod.chatPane:IsShown(), "L1 did not open Chat")
end
local function Stick(x, y, len) return mod:HandlePadStick("Right", x, y, len) end

local ok, err = xpcall(function()
    if not wasEnabled then assert(addon:EnableModule(mod, true)) end
    mod.db.presets, mod.db.hiddenMessages, mod.db.sendOnRelease = { "Hi" }, nil, nil
    mod.chatLog, mod.chatFilter, mod.whisperSenders = nil, nil, {}

    -- Coordinates, without mistaking prices, counts or links for them.
    local function Coordinates(text, x, y)
        local left, right = mod:FindChatCoordinates(text)
        assert(left == x and right == y, text .. " gave " .. tostring(left) .. ", " .. tostring(right))
    end
    Coordinates("he is at 46, 74.", 46, 74)
    Coordinates("(46.2,74.5)", 46.2, 74.5)
    Coordinates("go 46.2 74.5 now", 46.2, 74.5)
    for _, text in ipairs({ "1,000 gold", "10,000", "10,100", "3,500g", "1234,56", "need 2,3 more", "20 30", item, "" }) do
        Coordinates(text, nil, nil)
    end

    local pinX, pinY, pinMap = mod:FindChatCoordinates("here |cffffff00|Hworldmap:2:4650:7400|h[Map Pin Location]|h|r")
    assert(pinX == 46.5 and pinY == 74 and pinMap == 2)

    -- Links, including the text Questie sends.
    local links = mod:FindChatLinks(item .. " and " .. quest .. " [[12] The Wolf (Part 2) (77)] [not a quest]")
    assert(#links == 3 and links[1].kind == "item" and links[1].id == 100 and links[1].text == "[Sharp Axe]")
    assert(links[2].kind == "quest" and links[2].id == 65)
    assert(links[3].kind == "quest" and links[3].id == 77 and links[3].text == "[[12] The Wolf (Part 2)]")
    assert(#mod:FindChatLinks("|Hquestie:88:Player-1|h[Q]|h") == 1)

    -- An empty tab accepts every control.
    Open()
    assert(mod.emptyLabel:IsShown() and not mod.chatReplyButton:IsShown())
    for _, button in ipairs({ "PADDUP", "PADDDOWN", "PADLTRIGGER", "PADRTRIGGER", "PAD1", "PAD3", "PAD4", "PADBACK", "PADDLEFT",
        "PADDRIGHT" }) do
        assert(mod:HandlePadButton(button) == false and mod.activeGrid == "chat", button .. " failed without lines")
    end

    -- Hidden text is skipped, and each group has its own limit.
    Say("WHISPER", "psst")
    Say("SAY", secret)
    Say("SAY", "hello", secret)
    for i = 1, 120 do Trade("offer " .. i) end
    assert(#mod:GetChatLines("Channels") == 100 and #mod:GetChatLines("Whispers") == 1 and #mod:GetChatLines("All") == 101)
    assert(mod:GetChatLines("All")[1].text == "offer 120" and mod.db.chatLog == nil)

    -- New chat keeps the selected line selected.
    mod.chatLog = nil
    Say("SAY", "one"); Say("SAY", "two")
    Open()
    assert(mod.chatLine.text == "two" and mod.chatButtons[2]:GetText():find("Ann Oak: one", 1, true))
    mod:HandlePadButton("PADDDOWN")
    assert(mod.chatLine.text == "one")
    for i = 1, 30 do Say("SAY", "more " .. i) end
    assert(mod.chatLine.text == "one" and mod.chatMessage:GetText() == "one", "New chat moved the selection")
    local visible
    for _, button in ipairs(mod.chatButtons) do visible = visible or button.line == mod.chatLine end
    assert(visible, "New chat scrolled the selected line away")
    mod:HandlePadButton("PADDDOWN")
    assert(mod.chatLine.text == "one", "Down moved past the last line")

    -- Filters.
    mod.chatLog = nil
    Say("GUILD", "guild"); Say("WHISPER", "whisper"); Trade("trade " .. item); Say("SAY", "say")
    Open()
    local function Shown() local out = {}; for i, line in ipairs(mod.chatLines) do out[i] = line.text end; return table.concat(out, ",") end
    for _, expected in ipairs({ "trade [Sharp Axe]", "whisper", "guild", "trade [Sharp Axe]", "say,trade [Sharp Axe],whisper,guild" }) do
        mod:HandlePadButton("PADDRIGHT")
        assert(Shown() == expected, "Filter showed " .. Shown())
    end

    -- Item and quest details.
    mod.chatLog = nil
    onQuest[65] = true
    Say("SAY", item .. quest .. " at 46, 74")
    Open()
    local details = mod.chatLinkText:GetText()
    assert(details:find("Sharp Axe   Axe", 1, true) and details:find("Equipped", 1, true) and details:find("Old Axe", 1, true))
    assert(mod.chatLinkCount:GetText() == "Link 1 / 2")
    mod:HandlePadButton("PADRTRIGGER")
    details = mod.chatLinkText:GetText()
    assert(details:find("In your log", 1, true) and details:find("Wolves: 1/5", 1, true))
    onQuest[65], completed[65] = nil, true
    mod:RefreshChatDetails()
    assert(mod.chatLinkText:GetText():find("Completed", 1, true))
    completed[65] = nil
    mod:RefreshChatDetails()
    assert(mod.chatLinkText:GetText():find("Not in your log", 1, true))
    cached = false
    mod:HandlePadButton("PADRTRIGGER")
    assert(mod.chatLinkText:GetText() == "Loading..." and requested[1] == 100)
    cached = true
    mod._eventFrame.scripts.OnEvent(mod._eventFrame, "ITEM_DATA_LOAD_RESULT", 100, true)
    assert(mod.chatLinkText:GetText():find("Sharp Axe", 1, true), "Loaded item was not shown")
    cached = false
    mod:HandlePadButton("PADRTRIGGER"); mod:HandlePadButton("PADRTRIGGER")
    mod._eventFrame.scripts.OnEvent(mod._eventFrame, "ITEM_DATA_LOAD_RESULT", 100, false)
    assert(mod.chatLinkText:GetText():find("unavailable", 1, true) and #requested == 2, "A failed item was requested again")
    cached = true

    -- Invite and waypoint.
    mod:HandlePadButton("PAD3")
    assert(#invited == 1 and invited[1] == "Ann Oak-Home" and mod.display:IsShown())
    navigate.AddWaypoint = function(_, mapID, x, y, name)
        waypoints[#waypoints + 1] = string.format("%s %.2f %.2f %s", tostring(mapID), x, y, tostring(name))
    end
    navigate.enabled = false
    mod:HandlePadButton("PADBACK")
    assert(#waypoints == 0 and printed[#printed]:find("m_navigate", 1, true))
    navigate.enabled = true
    mod:HandleKeyboard("M")
    assert(waypoints[1] == "1 0.46 0.74 From Ann Oak" and mod.chatWaypointButton:IsShown())
    assert(mod.chatMessage:GetText():find("Westfall 46.0, 74.0", 1, true), "The waypoint's zone was not shown")
    -- The zone in the message wins; otherwise the zone you were in when it arrived, not where you read it.
    for text, mapID in pairs({ ["rare at 46, 74 in duskwood!"] = 2, ["Barrens 46, 74"] = 3, ["at 46, 74"] = 1,
        ["Duskwoods 46, 74"] = 1, ["Westfall |Hworldmap:2:4600:7400|h[Pin]|h"] = 2 }) do
        currentMap = 1
        Say("SAY", text)
        currentMap = 3
        Open()
        mod:HandlePadButton("PADBACK")
        assert(waypoints[#waypoints]:match("^%d") == tostring(mapID), text .. " gave " .. waypoints[#waypoints])
    end
    waypoints = { "one" }

    -- Your own lines offer only a reply.
    Say("SAY", "mine", "Me", "Player-Me")
    Open()
    assert(mod.chatLine.own and mod.chatReplyButton:IsShown() and not mod.chatInviteButton:IsShown()
        and not mod.chatWhisperButton:IsShown() and not mod.chatWaypointButton:IsShown())
    mod:HandlePadButton("PAD3"); mod:HandlePadButton("PAD4"); mod:HandlePadButton("PADBACK")
    assert(#invited == 1 and #waypoints == 1 and mod.activeGrid == "chat", "A hidden action still worked")

    -- Replies go where the line came from.
    for kind, channel in pairs({ SAY = "SAY", YELL = "YELL", PARTY_LEADER = "PARTY", RAID_WARNING = "RAID", GUILD = "GUILD",
        INSTANCE_CHAT_LEADER = "INSTANCE_CHAT", OFFICER = "OFFICER", WHISPER = "WHISPER", WHISPER_INFORM = "WHISPER" }) do
        Say(kind, "question")
        Open()
        mod:HandlePadButton("PAD1")
        assert(mod.activeGrid == "messages" and mod.display:IsShown() and not mod.chatPane:IsShown())
        sent = {}
        Stick(0, 1, 1); Stick(0, 0, 0)
        assert(#sent == 1 and sent[1].channel == channel and sent[1].message == "Hi", kind .. " reply went elsewhere")
        assert(sent[1].target == (channel == "WHISPER" and "Ann Oak-Home" or nil))
    end
    Say("GUILD", "question")
    Open()
    mod:HandlePadButton("PAD4")
    assert(mod.channelLabel:GetText() == "Whisper: Ann Oak-Home")

    -- A channel reply needs a button, and uses the channel's current number.
    Trade("wts")
    Open()
    mod:HandlePadButton("PAD1")
    assert(mod.channelLabel:GetText() == "Channel: Trade - City")
    sent = {}
    Stick(0, 1, 1); Stick(0, 0, 0)
    assert(#sent == 0 and mod.display:IsShown() and mod.selected == 1, "Stick release posted to a channel")
    channels = { ["Trade - City"] = 5, General = 2 }
    mod:HandlePadButton("PAD1")
    assert(#sent == 1 and sent[1].channel == "CHANNEL" and sent[1].target == 5)
    channels = { General = 2 }
    Open()
    mod:HandlePadButton("PAD1"); mod:MoveSelection(0, 1)
    mod:HandlePadButton("PAD1")
    assert(#sent == 1 and mod.display:IsShown(), "The reply went to another channel")
    mod:HandlePadButton("PAD4")
    assert(mod.channel == "SAY" and not mod.replyChannel, "Y did not leave the channel reply")

    -- A stick still tilted from scrolling must not send on the wheel.
    Say("SAY", "scroll")
    Open()
    Stick(0, 1, 1)
    assert(mod.chatStick == 1)
    mod.GetStickWedge = function() return 1 end
    mod:HandlePadButton("PADRSTICK")
    sent = {}
    Stick(0, 1, 1); Stick(0, 0, 0)
    assert(#sent == 0 and mod.chatStick == nil and mod.display:IsShown(), "A held stick sent a message")
end, debug.traceback)

if mod.display:IsShown() then mod.display:Hide() end
if not wasEnabled and mod.enabled then addon:DisableModule(mod, true) end
mod.db.presets, mod.db.enabled = savedPresets, savedOptIn
mod.db.hiddenMessages, mod.db.sendOnRelease = savedHidden, savedRelease
navigate.AddWaypoint, navigate.enabled = savedAdd, savedNavigate
for _, name in ipairs(names) do _G[name] = saved[name] end
for _, name in ipairs(fields) do mod[name] = savedFields[name] end
mod.activeGrid, mod.replyChannel = "messages", nil
if not ok then error(err, 0) end
