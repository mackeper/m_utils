local mod, addon = ...
assert(mod, "quickchat_keyboard test requires the m_gamepad module")
assert(addon, "quickchat_keyboard test requires the m_utils addon")

local wasEnabled, savedOptIn = mod.enabled, mod.db and mod.db.enabled
local saved = {
    C_ChatInfo = C_ChatInfo,
    InCombatLockdown = InCombatLockdown,
    IsInRaid = IsInRaid,
    IsInGroup = IsInGroup,
    UnitExists = UnitExists,
    presets = mod.db and mod.db.presets,
    hiddenMessages = mod.db and mod.db.hiddenMessages,
    displayShown = mod.display and mod.display:IsShown() or false,
    activeGrid = mod.activeGrid,
    selected = mod.selected,
    firstRow = mod.firstRow,
    channel = mod.channel,
    recipient = mod.recipient,
    channelChosen = mod.channelChosen,
    targetRecipient = mod.targetRecipient,
    stickSelection = mod.stickSelection,
    whisperSenders = mod.whisperSenders,
    lastTarget = mod.lastTarget,
    quests = mod.quests,
    questUnavailable = mod.questUnavailable,
    questNeedsSelection = mod.questNeedsSelection,
    questOffset = mod.questOffset,
    shownQuestID = mod.shownQuestID,
    questDataRequests = mod.questDataRequests,
    padInput = mod.padInput,
}

local chatInfo = saved.C_ChatInfo or {}
local savedSendChatMessage = chatInfo.SendChatMessage
local savedPerformEmote = chatInfo.PerformEmote
local sent, performed = {}, {}

C_ChatInfo = chatInfo
C_ChatInfo.SendChatMessage = function(message, channel, language, target)
    sent[#sent + 1] = { message = message, channel = channel, language = language, target = target }
end
C_ChatInfo.PerformEmote = function(token)
    performed[#performed + 1] = token
end
InCombatLockdown = function() return false end
IsInRaid = function() return false end
IsInGroup = function() return false end
UnitExists = function() return false end

local testPresets = {}
for i = 1, 17 do testPresets[i] = "Keyboard message " .. i end

local ok, err = pcall(function()
    if not wasEnabled then assert(addon:EnableModule(mod, true), "m_gamepad failed to enable") end
    assert(mod.enabled and mod.display, "m_gamepad is not ready")
    assert(mod.display.keyboardEnabled == true,
        "Quick Chat frame was not created with keyboard input enabled in the regular mocked client")
    assert(mod.display.propagateKeyboard == false,
        "Quick Chat frame was not created consuming keyboard input")

    local function HintLines(hint)
        local text = hint:GetText()
        if type(text) ~= "string" or text == "" then return 1 end
        text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|A.-|a", "XXX")
        local charsPerLine = math.max(1, math.floor(hint:GetWidth() / 6))
        local lines = 0
        for line in (text .. "\n"):gmatch("(.-)\n") do
            lines = lines + math.max(1, math.ceil(#line / charsPerLine))
        end
        return lines
    end
    local function AssertHint(context, width)
        width = width or 420
        assert(mod.hint:GetWidth() == width,
            "Quick Chat " .. context .. " hint width is " .. tostring(mod.hint:GetWidth())
                .. ", expected " .. width)
        local lines = HintLines(mod.hint)
        assert(lines <= 2,
            "Quick Chat " .. context .. " hint wraps to " .. tostring(lines) .. " lines, expected at most 2")
    end

    mod.db.presets = testPresets
    mod.db.hiddenMessages = nil

    if mod.display:IsShown() then mod.display:Hide() end
    InCombatLockdown = function() return true end
    mod:ToggleQuickChat()
    assert(mod.display:IsShown(), "ToggleQuickChat did not open Quick Chat")

    local frame = mod.display
    assert(frame.EnableKeyboard and frame.SetPropagateKeyboardInput,
        "Quick Chat frame lacks keyboard frame APIs")
    assert(frame.keyboardEnabled == true, "Quick Chat frame did not enable keyboard input")
    assert(frame.propagateKeyboard == false, "Quick Chat frame did not consume keyboard input")
    assert(type(frame.scripts.OnKeyDown) == "function", "Quick Chat frame has no OnKeyDown handler")
    assert(type(frame.scripts.OnKeyUp) == "function", "Quick Chat frame has no OnKeyUp handler")
    assert(type(mod.channelButton) == "table" and type(mod.channelButton.scripts.OnClick) == "function",
        "Quick Chat channel button is missing its click handler")
    assert(mod.activeGrid == "messages", "Quick Chat did not open on Messages")
    AssertHint("normal wheel")

    -- Hints follow the last input, with the client's icons for the controller in use.
    local savedPad, savedTexture = C_GamePad, C_Texture
    local style, known = "Shapes", true
    local ok, problem = pcall(function()
        C_GamePad = { GetDeviceMappedState = function() return { labelStyle = style } end }
        C_Texture = { GetAtlasInfo = function() return known and {} or nil end }
        KEY_PAD1_SHP, KEY_PAD1_LTR = "|A:Shp_Cross:14:14|a", "|A:Ltr_A:14:14|a"
        mod:SetPadInput(false)
        mod:RefreshHints()
        assert(mod.hint:GetText():find("Enter|r Use", 1, true) and not mod.hint:GetText():find("RB", 1, true))
        frame.scripts.OnGamePadButtonDown(frame, "PADLSTICK")
        assert(mod.hint:GetText():find("|A:Shp_Cross:18:18|a Use", 1, true), mod.hint:GetText())
        assert(mod.hint:GetText():find("LB", 1, true), "A button without an icon lost its name")
        AssertHint("controller wheel")
        style = "Generic"
        mod:RefreshHints()
        assert(mod.hint:GetText():find("|A:Ltr_A:18:18|a Use", 1, true), "Unknown controller has no lettered icons")
        known = false
        mod:RefreshHints()
        assert(mod.hint:GetText():find("|cffffd100A|r Use", 1, true), "A missing icon was shown")
        frame.scripts.OnKeyDown(frame, "F")
        assert(mod.hint:GetText():find("Enter|r Use", 1, true), "Hints did not return to the keyboard")
    end)
    C_GamePad, C_Texture, KEY_PAD1_SHP, KEY_PAD1_LTR = savedPad, savedTexture, nil, nil
    assert(ok, problem)
    assert(mod.channelButton:IsShown(), "Channel button is hidden on the normal wheel")

    local function KeyDown(key)
        frame.scripts.OnKeyDown(frame, key)
    end
    local function KeyUp(key)
        frame.scripts.OnKeyUp(frame, key)
    end

    -- Up/Down select within the page; Left/Right page and clear selection.
    assert(mod.selected == nil and mod.firstRow == 0, "Quick Chat did not open without a selection")
    KeyDown("DOWN")
    assert(mod.selected == 1 and mod.firstRow == 0, "Down did not select the first message")
    KeyUp("DOWN")
    assert(mod.selected == 1, "Navigation key-up repeated the selection")
    KeyDown("DOWN")
    assert(mod.selected == 2, "Down did not move to the second message")
    KeyDown("UP")
    assert(mod.selected == 1, "Up did not move back to the first message")
    KeyDown("UP")
    assert(mod.selected == 1, "Up moved past the top of the page")
    KeyDown("RIGHT")
    assert(mod.firstRow == 1 and mod.selected == nil, "Right did not page forward and clear selection")
    KeyDown("DOWN")
    assert(mod.selected == 13 and mod.firstRow == 1, "Down on page 2 did not select message 13")
    KeyDown("UP")
    assert(mod.selected == 13, "Up moved past the top of page 2")
    KeyDown("RIGHT")
    assert(mod.firstRow == 1 and mod.selected == 13, "Right moved past the final page")
    KeyDown("LEFT")
    assert(mod.firstRow == 0 and mod.selected == nil, "Left did not return to page 1")
    KeyDown("LEFT")
    assert(mod.firstRow == 0 and mod.selected == nil, "Left moved past the first page")

    -- Q/E switch grids in both directions and clear selection.
    KeyDown("DOWN")
    assert(mod.selected == 1)
    KeyDown("E")
    assert(mod.activeGrid == "emotes" and mod.selected == nil and mod.firstRow == 0,
        "E did not switch to Emotes and clear selection")
    assert(not mod.channelButton:IsShown(), "Channel button stayed visible on Emotes")
    KeyDown("E")
    assert(mod.activeGrid == "quests" and mod.selected == nil, "E did not switch to Quests")
    AssertHint("Quests", 780)
    assert(mod.channelButton:IsShown(), "Channel button is hidden on Quests")
    KeyDown("E")
    assert(mod.activeGrid == "console" and mod.selected == nil, "E did not switch to Console")
    assert(not mod.channelButton:IsShown(), "Channel button stayed visible on Console")
    KeyDown("E")
    assert(mod.activeGrid == "chat", "E did not switch to Chat")
    AssertHint("Chat", 780)
    assert(not mod.channelButton:IsShown(), "Channel button stayed visible on Chat")
    KeyDown("Q")
    assert(mod.activeGrid == "console", "Q did not switch back to Console")
    KeyDown("Q")
    assert(mod.activeGrid == "quests" and mod.selected == nil, "Q did not switch back to Quests")
    assert(mod.channelButton:IsShown(), "Channel button stayed hidden on Quests")
    KeyDown("Q")
    assert(mod.activeGrid == "emotes" and mod.selected == nil, "Q did not switch back to Emotes")
    KeyDown("Q")
    assert(mod.activeGrid == "messages" and mod.selected == nil and mod.firstRow == 0,
        "Q did not switch back to Messages")
    assert(mod.channelButton:IsShown(), "Channel button was hidden on Messages")

    -- C and the mouse channel button cycle the selected channel without sending.
    sent, performed = {}, {}
    assert(mod.channel == "SAY", "Quick Chat did not open on SAY")
    KeyDown("C")
    assert(mod.channel == "PARTY" and mod.channelLabel:GetText() == "PARTY",
        "C did not cycle to PARTY")
    mod.channelButton.scripts.OnClick(mod.channelButton)
    assert(mod.channel == "RAID" and mod.channelLabel:GetText() == "RAID",
        "Channel button did not cycle to RAID")
    assert(#sent == 0 and #performed == 0, "Cycling channels sent an action")

    -- Stick selection is cleared by keyboard navigation, and releasing the
    -- stick afterward must not send or discard the keyboard selection.
    local receiver = assert(mod.stickReceiver, "Quick Chat stick receiver is missing")
    assert(type(receiver.scripts.OnGamePadStick) == "function",
        "Quick Chat stick receiver has no OnGamePadStick handler")
    local function Stick(x, y, len)
        return receiver.scripts.OnGamePadStick(receiver, "Right", x, y, len)
    end
    Stick(0, 1, 1)
    assert(mod.selected == 1 and mod.stickSelection == 1,
        "Stick did not select and arm the first message")
    KeyDown("DOWN")
    assert(mod.selected == 2, "Keyboard Down did not move the stick-selected entry")
    assert(mod.stickSelection == nil, "Keyboard selection did not clear stickSelection")
    KeyDown("UP")
    assert(mod.selected == 1 and mod.stickSelection == nil,
        "Keyboard Up did not reselect the first message")
    sent = {}
    Stick(0, 0, 0)
    assert(#sent == 0, "Releasing the stick after keyboard selection sent a message")
    assert(mod.display:IsShown(), "Releasing the stick closed Quick Chat")
    assert(mod.selected == 1, "Releasing the stick cleared the keyboard selection")

    -- Enter sends only on key up and closes Quick Chat.
    sent = {}
    KeyDown("ENTER")
    assert(#sent == 0, "Enter key-down sent a message before key-up")
    assert(mod.display:IsShown(), "Enter key-down closed Quick Chat before key-up")
    assert(mod.selected == 1, "Enter key-down cleared the selection")
    KeyUp("ENTER")
    assert(#sent == 1, "Enter key-up did not send exactly one message, got " .. tostring(#sent))
    assert(sent[1].message == "Keyboard message 1",
        "Enter sent " .. tostring(sent[1].message) .. " instead of the selected message")
    assert(sent[1].channel == "RAID" and sent[1].target == nil,
        "Enter did not use the cycled RAID channel")
    assert(not mod.display:IsShown(), "Enter key-up did not close Quick Chat after sending")

    -- Escape closes only on key up and never sends.
    sent = {}
    mod:ToggleQuickChat()
    assert(mod.display:IsShown(), "Quick Chat did not reopen for the Escape test")
    KeyDown("DOWN")
    assert(mod.selected == 1)
    KeyDown("ESCAPE")
    assert(mod.display:IsShown(), "Escape key-down closed Quick Chat before key-up")
    KeyUp("ESCAPE")
    assert(not mod.display:IsShown(), "Escape key-up did not close Quick Chat")
    assert(#sent == 0, "Escape sent a message")
end)

if mod.display and mod.display:IsShown() then mod.display:Hide() end
if mod.db then
    mod.db.presets = saved.presets
    mod.db.hiddenMessages = saved.hiddenMessages
end
mod.activeGrid = saved.activeGrid
mod.selected = saved.selected
mod.firstRow = saved.firstRow
mod.channel = saved.channel
mod.recipient = saved.recipient
mod.channelChosen = saved.channelChosen
mod.targetRecipient = saved.targetRecipient
mod.stickSelection = saved.stickSelection
mod.whisperSenders = saved.whisperSenders
mod.lastTarget = saved.lastTarget
mod.quests = saved.quests
mod.questUnavailable = saved.questUnavailable
mod.questNeedsSelection = saved.questNeedsSelection
mod.questOffset = saved.questOffset
mod.shownQuestID = saved.shownQuestID
mod.questDataRequests = saved.questDataRequests
mod.padInput = saved.padInput
IsInRaid, IsInGroup = saved.IsInRaid, saved.IsInGroup
UnitExists = saved.UnitExists
InCombatLockdown = saved.InCombatLockdown
if saved.C_ChatInfo then
    chatInfo.SendChatMessage = savedSendChatMessage
    chatInfo.PerformEmote = savedPerformEmote
end
C_ChatInfo = saved.C_ChatInfo
if mod.enabled then
    if mod.RefreshSelection then pcall(mod.RefreshSelection, mod) end
    if mod.RefreshChannel then pcall(mod.RefreshChannel, mod) end
    if saved.displayShown and mod.display then mod.display:Show() end
end
if not wasEnabled and mod.enabled then
    assert(addon:DisableModule(mod, true))
end
if mod.db then mod.db.enabled = savedOptIn end
if not ok then error(err, 0) end
