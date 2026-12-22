local test = ...
local mod, addon = test.mod, test.addon

local saved = {
    C_ChatInfo = C_ChatInfo,
    IsInRaid = IsInRaid,
    IsInGroup = IsInGroup,
    GetNumMacros = GetNumMacros,
    GetMacroInfo = GetMacroInfo,
    CreateMacro = CreateMacro,
    EditMacro = EditMacro,
    PickupMacro = PickupMacro,
    InCombatLockdown = InCombatLockdown,
}
local chatInfo = saved.C_ChatInfo or {}
local savedSend = chatInfo.SendChatMessage
local savedPerformEmote = chatInfo.PerformEmote
local sent = {}
local performed = {}
local inRaid, inGroup, inCombat = false, false, false
local accountMacros, characterMacros, created, picked = {}, {}, {}, {}
local createMode = "success"

C_ChatInfo = chatInfo
C_ChatInfo.SendChatMessage = function(message, channel, language, target)
    sent[#sent + 1] = { message = message, channel = channel, language = language, target = target }
end
C_ChatInfo.PerformEmote = function(token)
    performed[#performed + 1] = token
end
IsInRaid = function() return inRaid end
IsInGroup = function() return inGroup end

local function MaxAccountMacros()
    return MAX_ACCOUNT_MACROS or 120
end
GetNumMacros = function()
    return #accountMacros, #characterMacros
end
GetMacroInfo = function(index)
    local macro
    if index <= MaxAccountMacros() then
        macro = accountMacros[index]
    else
        macro = characterMacros[index - MaxAccountMacros()]
    end
    if macro then return macro.name, macro.icon, macro.body end
end
CreateMacro = function(name, icon, body, perCharacter)
    created[#created + 1] = { name = name, icon = icon, body = body, perCharacter = perCharacter }
    if createMode == "error" then error("Expected CreateMacro failure") end
    if createMode == "nil" then return nil end
    local macro = { name = name, icon = icon, body = body }
    if perCharacter then
        characterMacros[#characterMacros + 1] = macro
        return MaxAccountMacros() + #characterMacros
    end
    accountMacros[#accountMacros + 1] = macro
    return #accountMacros
end
PickupMacro = function(index)
    picked[#picked + 1] = index
end
InCombatLockdown = function() return inCombat end

local function ResetMacroMocks(account, character)
    accountMacros, characterMacros = account or {}, character or {}
    created, picked = {}, {}
    createMode = "success"
end

local function FireWhisper(message, sender)
    mod._eventFrame.scripts.OnEvent(mod._eventFrame, "CHAT_MSG_WHISPER", message, sender)
end

local function AssertWhisperTarget(sender, context)
    local label = mod.channelLabel.text
    local prefix = "Whisper: "
    assert(type(label) == "string", "Quick Chat channel label is missing")
    assert(label:sub(1, #prefix) == prefix,
        (context or "Quick Chat") .. " did not show a whisper target: " .. tostring(label))
    local name = label:sub(#prefix + 1)
    assert(name:lower() == sender:lower(),
        (context or "Quick Chat") .. " whisper target was " .. name .. ", expected " .. sender)
end

local function FireStick(stick, x, y, len)
    local frame = mod.stickReceiver
    assert(frame and type(frame.scripts.OnGamePadStick) == "function",
        "Quick Chat frame has no OnGamePadStick handler")
    return frame.scripts.OnGamePadStick(frame, stick, x, y, len)
end

local function SelectSlot(slot)
    local directions = {
        { 0, 1 }, { 1, 1 }, { 1, 0 }, { 1, -1 },
        { 0, -1 }, { -1, -1 }, { -1, 0 }, { -1, 1 },
    }
    local direction = directions[slot]
    assert(direction, "Invalid wheel slot: " .. tostring(slot))
    local x, y = direction[1], direction[2]
    FireStick("Right", x, y, math.sqrt(x * x + y * y))
end

local function SelectEntry(index)
    local page = math.floor((index - 1) / 8)
    local current = mod.firstRow or 0
    while current < page do
        assert(mod:HandlePadButton("PADRTRIGGER") == false, "RT must be handled")
        current = current + 1
    end
    while current > page do
        assert(mod:HandlePadButton("PADLTRIGGER") == false, "LT must be handled")
        current = current - 1
    end
    SelectSlot(((index - 1) % 8) + 1)
end

local function CycleTarget()
    local before = #sent
    assert(mod:HandlePadButton("PAD4") == false, "PAD4 must be handled while Quick Chat is open")
    assert(#sent == before, "PAD4 sent a message")
    return mod.channelLabel.text
end

local function Run()
    addon:DisableModule("m_gamepad", true)
    assert(not mod.enabled)
    assert(addon:EnableModule("m_gamepad", true), "m_gamepad failed to enable")
    assert(mod.display and not mod.display:IsShown(), "Quick Chat frame was not created hidden on enable")
    assert(mod._eventFrame.events.CHAT_MSG_WHISPER, "m_gamepad did not subscribe to incoming whispers")

    -- Y cycles SAY, PARTY, RAID and then the recent whisper senders while
    -- open. Unfilled whisper slots are skipped and Y never sends.
    inRaid, inGroup = false, false
    sent = {}
    mod:ToggleQuickChat()
    assert(mod.display:IsShown(), "ToggleQuickChat did not open Quick Chat")
    assert(mod.selected == nil, "Selection must start cleared when opened")
    assert(#mod.buttons == 8 and mod.selectedText == nil, "Wheel did not use 8 buttons without a preview")
    for i, button in ipairs(mod.buttons) do
        assert(button:IsShown(), "Wheel button " .. i .. " was hidden")
        local numbers = {}
        for _, value in ipairs(button.point or {}) do
            if type(value) == "number" then numbers[#numbers + 1] = value end
        end
        assert(#numbers >= 2, "Wheel button " .. i .. " has no layout position")
        assert(math.abs(numbers[1]) + button.width / 2 <= mod.display.width / 2
            and math.abs(numbers[2]) + button.height / 2 <= mod.display.height / 2,
            "Wheel button " .. i .. " did not fit inside Quick Chat")
    end
    assert(#mod.db.presets == 21, "Expected 21 default messages, got " .. tostring(#mod.db.presets))
    assert(mod.previousPage:IsShown() and mod.nextPage:IsShown(),
        "Default message paging controls were not shown for 21 messages")
    assert(mod.channelLabel and mod.channelLabel.text == "SAY", "Solo Quick Chat must open on SAY")
    assert(CycleTarget() == "PARTY", "First Y did not select PARTY")
    assert(CycleTarget() == "RAID", "Second Y did not select RAID")
    assert(CycleTarget() == "SAY", "Y did not skip unfilled whisper slots")
    assert(CycleTarget() == "PARTY", "Y did not wrap back to SAY")
    assert(mod:HandlePadButton("PAD2") == false, "PAD2 must be handled")
    assert(not mod.display:IsShown(), "PAD2 did not close Quick Chat")
    assert(#sent == 0, "Cycling targets or cancelling sent a message")

    -- Incoming whispers are recorded while the grid is closed, newest first.
    FireWhisper("one", "Alice")
    mod:ToggleQuickChat()
    assert(CycleTarget() == "PARTY" and CycleTarget() == "RAID", "Y did not reach the whisper targets")
    CycleTarget()
    AssertWhisperTarget("Alice")
    assert(CycleTarget() == "SAY", "Y did not skip the two unfilled whisper slots")
    mod:ToggleQuickChat()

    FireWhisper("two", "Bob")
    FireWhisper("three", "Carol")
    mod:ToggleQuickChat()
    assert(CycleTarget() == "PARTY" and CycleTarget() == "RAID")
    CycleTarget()
    AssertWhisperTarget("Carol", "Most recent whisper")
    CycleTarget(); AssertWhisperTarget("Bob", "Second whisper")
    CycleTarget(); AssertWhisperTarget("Alice", "Third whisper")
    assert(CycleTarget() == "SAY", "Three whisper targets must be followed by SAY")
    mod:ToggleQuickChat()

    -- Only the three most recent distinct senders are kept.
    FireWhisper("four", "Dave")
    mod:ToggleQuickChat()
    CycleTarget(); CycleTarget(); CycleTarget()
    AssertWhisperTarget("Dave", "Newest whisper")
    CycleTarget(); AssertWhisperTarget("Carol", "Second whisper")
    CycleTarget(); AssertWhisperTarget("Bob", "Third whisper")
    assert(CycleTarget() == "SAY", "The oldest whisper was not dropped")
    mod:ToggleQuickChat()

    -- An empty sender is ignored.
    FireWhisper("empty", "")
    mod:ToggleQuickChat()
    CycleTarget(); CycleTarget(); CycleTarget()
    AssertWhisperTarget("Dave", "Whisper after an empty sender")
    CycleTarget(); AssertWhisperTarget("Carol", "Whisper after an empty sender")
    CycleTarget(); AssertWhisperTarget("Bob", "Whisper after an empty sender")
    assert(CycleTarget() == "SAY", "An empty sender consumed a whisper slot")
    mod:ToggleQuickChat()

    -- Duplicate senders are matched case-insensitively and moved to the front.
    FireWhisper("five", "carol")
    mod:ToggleQuickChat()
    CycleTarget(); CycleTarget(); CycleTarget()
    AssertWhisperTarget("carol", "Deduplicated whisper")
    CycleTarget(); AssertWhisperTarget("Dave", "Whisper after deduplication")
    CycleTarget(); AssertWhisperTarget("Bob", "Whisper after deduplication")
    assert(CycleTarget() == "SAY", "A duplicate sender added a whisper slot")
    mod:ToggleQuickChat()

    -- Every open starts from the current group default.
    inRaid, inGroup = false, true
    mod:ToggleQuickChat()
    assert(mod.channelLabel.text == "PARTY", "Group Quick Chat must open on PARTY")
    mod:ToggleQuickChat()
    inRaid = true
    mod:ToggleQuickChat()
    assert(mod.channelLabel.text == "RAID", "Raid Quick Chat must open on RAID")
    mod:ToggleQuickChat()
    inRaid, inGroup = false, false
    mod:ToggleQuickChat()
    assert(mod.channelLabel.text == "SAY", "Solo Quick Chat must open on SAY")
    assert(CycleTarget() == "PARTY", "Y did not select PARTY while solo")
    mod:ToggleQuickChat()
    mod:ToggleQuickChat()
    assert(mod.channelLabel.text == "SAY", "Reopening did not reset the target to the group default")
    mod:ToggleQuickChat()

    -- Until Y is pressed the default follows group changes; after that the
    -- user's choice wins.
    inRaid, inGroup = false, false
    mod:ToggleQuickChat()
    assert(mod.channelLabel.text == "SAY")
    inGroup = true
    mod._eventFrame.scripts.OnEvent(mod._eventFrame, "GROUP_ROSTER_UPDATE")
    assert(mod.channelLabel.text == "PARTY", "Uncycled target did not follow the group default")
    inRaid = true
    mod._eventFrame.scripts.OnEvent(mod._eventFrame, "GROUP_ROSTER_UPDATE")
    assert(mod.channelLabel.text == "RAID", "Uncycled target did not follow a raid promotion")
    inGroup = false
    mod._eventFrame.scripts.OnEvent(mod._eventFrame, "GROUP_ROSTER_UPDATE")
    assert(mod.channelLabel.text == "RAID", "Uncycled target did not stay on RAID")
    CycleTarget()
    AssertWhisperTarget("carol", "First cycled target")
    local chosen = mod.channelLabel.text
    inRaid, inGroup = false, false
    mod._eventFrame.scripts.OnEvent(mod._eventFrame, "GROUP_ROSTER_UPDATE")
    assert(mod.channelLabel.text == chosen, "A group change overrode the cycled target")
    inGroup = true
    mod._eventFrame.scripts.OnEvent(mod._eventFrame, "GROUP_ROSTER_UPDATE")
    assert(mod.channelLabel.text == chosen, "A group change overrode the cycled target")
    CycleTarget()
    AssertWhisperTarget("Dave", "Second cycled target")
    mod:ToggleQuickChat()

    -- Sending uses the selected target, not the live group.
    inRaid, inGroup = false, false
    sent = {}
    mod:ToggleQuickChat()
    assert(mod.channelLabel.text == "SAY")
    SelectSlot(1)
    mod:SendSelected()
    assert(#sent == 1, "SendSelected must send exactly one message")
    assert(sent[1].message and #sent[1].message > 0, "SendSelected sent an empty message")
    assert(sent[1].channel == "SAY" and sent[1].target == nil and sent[1].language == nil,
        "Solo send did not use SAY")
    assert(not mod.display:IsShown(), "SendSelected did not close Quick Chat")

    sent = {}
    inRaid, inGroup = false, true
    mod:ToggleQuickChat()
    assert(mod.channelLabel.text == "PARTY")
    SelectSlot(1)
    mod:SendSelected()
    assert(#sent == 1 and sent[1].channel == "PARTY", "Party send did not use PARTY")
    assert(not mod.display:IsShown())

    sent = {}
    inRaid, inGroup = true, true
    mod:ToggleQuickChat()
    assert(mod.channelLabel.text == "RAID")
    SelectSlot(1)
    mod:SendSelected()
    assert(#sent == 1 and sent[1].channel == "RAID", "Raid send did not use RAID")
    assert(not mod.display:IsShown())

    sent = {}
    inRaid, inGroup = false, false
    mod:ToggleQuickChat()
    CycleTarget()
    inRaid = true
    mod._eventFrame.scripts.OnEvent(mod._eventFrame, "GROUP_ROSTER_UPDATE")
    assert(mod.channelLabel.text == "PARTY", "A group change overrode the chosen channel")
    SelectSlot(1)
    mod:SendSelected()
    assert(#sent == 1 and sent[1].channel == "PARTY",
        "Send used the live group instead of the chosen channel")
    assert(not mod.display:IsShown())

    sent = {}
    inRaid, inGroup = false, false
    mod:ToggleQuickChat()
    CycleTarget(); CycleTarget(); CycleTarget()
    AssertWhisperTarget("carol", "Whisper send target")
    SelectSlot(1)
    mod:SendSelected()
    assert(#sent == 1, "Whisper send must send exactly one message")
    assert(sent[1].channel == "WHISPER", "Whisper send did not use WHISPER")
    assert(sent[1].language == nil, "Whisper send passed a language")
    assert(type(sent[1].target) == "string" and sent[1].target:lower() == "carol",
        "Whisper send used the wrong target")
    assert(not mod.display:IsShown())

    sent = {}
    mod:ToggleQuickChat()
    CycleTarget(); CycleTarget(); CycleTarget(); CycleTarget()
    AssertWhisperTarget("Dave", "Second whisper send target")
    SelectSlot(1)
    mod:SendSelected()
    assert(#sent == 1 and sent[1].channel == "WHISPER" and sent[1].target
        and sent[1].target:lower() == "dave", "Second whisper target was not used")
    assert(not mod.display:IsShown())

    -- Vertical D-pad movement selects within the current wheel page and clamps.
    mod:ToggleQuickChat()
    assert(mod.display:IsShown())
    assert(mod.selected == nil, "Selection must start cleared when opened")
    mod:MoveSelection(0, 1)
    assert(mod.selected == 1, "Moving down from no selection did not select the first wedge")
    mod:MoveSelection(0, 1)
    assert(mod.selected == 2)
    mod:MoveSelection(0, -1)
    assert(mod.selected == 1)
    mod:MoveSelection(0, -1)
    assert(mod.selected == 1, "Selection moved past the top of the page")
    mod:MoveSelection(0, 7)
    assert(mod.selected == 8)
    mod:MoveSelection(0, 1)
    assert(mod.selected == 8, "Selection moved past the bottom of the page")
    -- Horizontal D-pad input changes wheel pages and clears the old selection.
    mod:MoveSelection(1, 0)
    assert(mod.firstRow == 1 and mod.selected == nil, "Right page change did not clear selection")
    assert(mod.buttons[1]:GetText() == "I'm on a gamepad and can only use preset messages."
        and mod.buttons[8]:GetText() == "Can someone resurrect me?")
    mod:MoveSelection(0, 1)
    assert(mod.selected == 9, "Moving down on page 2 did not select its first wedge")
    mod:MoveSelection(0, -1)
    assert(mod.selected == 9, "Selection moved past the top of page 2")
    mod:MoveSelection(0, 8)
    assert(mod.selected == 16, "Selection did not reach the bottom of page 2")
    mod:MoveSelection(0, 1)
    assert(mod.selected == 16, "Selection moved past the bottom of page 2")
    mod:MoveSelection(1, 0)
    assert(mod.firstRow == 2 and mod.selected == nil, "Right page change did not clear page 2 selection")
    assert(mod.buttons[1]:GetText() == "Sorry!" and mod.buttons[5]:GetText() == "One moment"
        and not mod.buttons[6]:IsShown(), "Last wheel page did not show only remaining entries")
    mod:MoveSelection(1, 0)
    assert(mod.firstRow == 2 and mod.selected == nil, "Paging moved past the last page")
    mod:MoveSelection(-1, 0)
    assert(mod.firstRow == 1 and mod.selected == nil)
    mod:MoveSelection(-1, 0)
    assert(mod.firstRow == 0 and mod.selected == nil)
    mod:MoveSelection(-1, 0)
    assert(mod.firstRow == 0 and mod.selected == nil, "Paging moved before the first page")

    -- Toggling opens and closes without sending.
    mod:ToggleQuickChat()
    assert(not mod.display:IsShown(), "ToggleQuickChat did not close Quick Chat")
    sent = {}
    mod:ToggleQuickChat()
    assert(mod.display:IsShown())
    mod:ToggleQuickChat()
    assert(not mod.display:IsShown() and #sent == 0, "Closing Quick Chat sent a message")

    -- D-pad and face buttons.
    mod:ToggleQuickChat()
    assert(mod.display:IsShown() and mod.selected == nil)
    assert(mod:HandlePadButton("PADDDOWN") == false, "PADDDOWN must be handled")
    assert(mod.selected == 1, "PADDDOWN from no selection did not select the first wedge")
    assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 2)
    assert(mod:HandlePadButton("PADDUP") == false and mod.selected == 1)
    assert(mod:HandlePadButton("PADDUP") == false and mod.selected == 1, "PADDUP did not clamp")
    assert(mod:HandlePadButton("PADDRIGHT") == true and mod.firstRow == 0,
        "D-pad right should not page the wheel")
    assert(mod:HandlePadButton("PADRTRIGGER") == false, "RT must be handled")
    assert(mod.firstRow == 1 and mod.selected == nil, "RT did not change page and clear selection")
    assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 2 and mod.selected == nil)
    assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 2 and mod.selected == nil,
        "RT did not clamp at the last page")
    assert(mod:HandlePadButton("PADLTRIGGER") == false and mod.firstRow == 1 and mod.selected == nil)
    assert(mod:HandlePadButton("PADLTRIGGER") == false and mod.firstRow == 0 and mod.selected == nil)
    assert(mod:HandlePadButton("PADLTRIGGER") == false and mod.firstRow == 0 and mod.selected == nil,
        "LT did not clamp at the first page")
    SelectSlot(1)
    assert(mod.selected == 1)
    sent = {}
    assert(mod:HandlePadButton("PAD3") == true, "Unhandled button must return true")
    assert(mod.display:IsShown() and mod.selected == 1 and #sent == 0,
        "Unhandled button changed Quick Chat state")

    inRaid, inGroup = false, false
    sent = {}
    assert(mod:HandlePadButton("PAD1") == false, "PAD1 must be handled")
    assert(#sent == 1 and sent[1].channel == "SAY" and sent[1].message,
        "PAD1 did not send the selected message")
    assert(not mod.display:IsShown(), "PAD1 did not close Quick Chat")

    mod:ToggleQuickChat()
    SelectSlot(1)
    sent = {}
    assert(mod:HandlePadButton("PADRSTICK") == false, "R3 must be handled")
    assert(#sent == 1 and sent[1].message == mod.db.presets[1] and not mod.display:IsShown(),
        "R3 did not send the selected message and close Quick Chat")

    mod:ToggleQuickChat()
    sent = {}
    assert(mod:HandlePadButton("PAD2") == false, "PAD2 must be handled")
    assert(not mod.display:IsShown(), "PAD2 did not close Quick Chat")
    assert(#sent == 0, "PAD2 cancel sent a message")

    -- PickupQuickChat creates a character macro when none exists.
    inCombat = false
    ResetMacroMocks()
    mod:PickupQuickChat()
    assert(#created == 1, "PickupQuickChat did not create a missing macro")
    local macroName, macroBody = created[1].name, created[1].body
    assert(type(macroName) == "string" and #macroName > 0)
    assert(type(macroBody) == "string" and #macroBody > 0)
    assert(created[1].icon and created[1].perCharacter == true, "Quick Chat macro must be a character macro")
    assert(#accountMacros == 0 and #characterMacros == 1)
    assert(#picked == 1 and picked[1] == MaxAccountMacros() + 1,
        "PickupQuickChat did not pick up the newly created macro")

    -- A matching existing macro is reused without creating or changing it.
    local matching = { name = macroName, icon = "existing-icon", body = macroBody }
    ResetMacroMocks({}, { matching })
    mod:PickupQuickChat()
    assert(#created == 0, "Matching macro should not be recreated")
    assert(#picked == 1 and picked[1] == MaxAccountMacros() + 1,
        "Matching existing macro was not picked up")
    assert(matching.name == macroName and matching.icon == "existing-icon"
        and matching.body == macroBody and #characterMacros == 1,
        "Matching existing macro was changed")

    -- Same name but a different body is picked up unchanged, with a warning.
    local different = { name = macroName, icon = "different-icon", body = macroBody .. " different" }
    ResetMacroMocks({}, { different })
    local previousPrint, warning = mod.Print
    mod.Print = function(_, message) warning = message end
    mod:PickupQuickChat()
    mod.Print = previousPrint
    assert(#created == 0, "Same-name different-body macro was overwritten")
    assert(#picked == 1 and picked[1] == MaxAccountMacros() + 1,
        "Same-name different-body macro was not picked up")
    assert(warning and warning:find("unchanged", 1, true) and warning:find("may not open", 1, true),
        "Different macro body did not produce a warning")
    assert(different.name == macroName and different.icon == "different-icon"
        and different.body == macroBody .. " different" and #characterMacros == 1,
         "Same-name different-body macro was modified")

    -- Prefer a matching macro when duplicate names exist; otherwise use the first.
    ResetMacroMocks({ different }, { matching })
    mod:PickupQuickChat()
    assert(#created == 0 and #picked == 1 and picked[1] == MaxAccountMacros() + 1,
        "Matching macro was not preferred over a same-name different-body macro")
    ResetMacroMocks({ different }, {})
    mod:PickupQuickChat()
    assert(#created == 0 and #picked == 1 and picked[1] == 1,
        "Account-wide same-name macro was not picked up")

    -- CreateMacro errors and failures do not throw or pick up anything.
    ResetMacroMocks()
    createMode = "error"
    local ok, err = pcall(mod.PickupQuickChat, mod)
    assert(ok, "PickupQuickChat propagated CreateMacro error: " .. tostring(err))
    assert(#created == 1 and #picked == 0 and #characterMacros == 0 and #accountMacros == 0,
        "CreateMacro error left a macro picked up or created")
    ResetMacroMocks()
    createMode = "nil"
    ok, err = pcall(mod.PickupQuickChat, mod)
    assert(ok, "PickupQuickChat failed when CreateMacro returned nil: " .. tostring(err))
    assert(#created == 1 and #picked == 0 and #characterMacros == 0 and #accountMacros == 0,
        "CreateMacro failure left a macro picked up or created")

    -- Combat blocks macro creation and pickup even while enabled.
    ResetMacroMocks()
    inCombat = true
    mod:PickupQuickChat()
    inCombat = false
    assert(#created == 0 and #picked == 0 and #characterMacros == 0,
        "PickupQuickChat created or picked up a macro in combat")

    local bar8Drag = assert(_G.m_utilsBar8WheelDrag, "Macro Wheel drag icon is missing")
    assert(bar8Drag.width == 32 and bar8Drag.height == 32 and not bar8Drag.template,
        "Macro Wheel should use an icon instead of a panel button")
    ResetMacroMocks()
    bar8Drag.scripts.OnDragStart(bar8Drag)
    assert(#created == 1 and created[1].perCharacter and created[1].name == "Macro Wheel"
        and created[1].body == "/click m_utilsBar8WheelOpen LeftButton 1",
        "Draggable macro did not target the secure Bar 8 opener on button down")
    assert(#picked == 1 and picked[1] == MaxAccountMacros() + 1,
        "Bar 8 drag did not pick up the macro")
    bar8Drag.scripts.OnClick(bar8Drag)
    assert(#created == 1 and #picked == 2 and picked[2] == picked[1],
        "Bar 8 click did not reuse the existing macro")
    inCombat = true
    bar8Drag.scripts.OnDragStart(bar8Drag)
    inCombat = false
    assert(#picked == 2, "Bar 8 drag picked up a macro in combat")

    local previousWheel = { name = "m Bar 8 Wheel", icon = characterMacros[1].icon, body = characterMacros[1].body }
    ResetMacroMocks({}, { previousWheel })
    EditMacro = function(index, name, icon, body)
        assert(index == MaxAccountMacros() + 1 and not icon and not body, "Rename should only change the macro name")
        previousWheel.name = name
        return index
    end
    bar8Drag.scripts.OnDragStart(bar8Drag)
    EditMacro = saved.EditMacro
    assert(previousWheel.name == "Macro Wheel" and #created == 0 and picked[1] == MaxAccountMacros() + 1,
        "Drag did not rename and reuse the original character macro")

    -- Disabling hides the frame and blocks opening, sending and macro pickup.
    mod:ToggleQuickChat()
    assert(mod.display:IsShown())
    assert(addon:DisableModule("m_gamepad", true))
    assert(not mod.enabled and not mod.display:IsShown(), "Disable did not hide Quick Chat")
    sent = {}
    mod:ToggleQuickChat()
    assert(not mod.display:IsShown(), "Disabled module opened Quick Chat")
    mod:SendSelected()
    assert(#sent == 0, "Disabled module sent a message")
    mod:HandlePadButton("PAD1")
    assert(#sent == 0, "Disabled module sent a message via PAD1")
    ResetMacroMocks()
    mod:PickupQuickChat()
    assert(#created == 0 and #picked == 0 and #characterMacros == 0,
        "Disabled module created or picked up a macro")
end

local function RunCustomPresets()
    local savedPresets = mod.db.presets
    local savedPresetValues = {}
    if type(savedPresets) == "table" then
        for i = 1, #savedPresets do savedPresetValues[i] = savedPresets[i] end
    end
    local saved = {
        enabled = mod.enabled,
        dbEnabled = mod.db.enabled,
        selected = mod.selected,
        channel = mod.channel,
        recipient = mod.recipient,
        channelChosen = mod.channelChosen,
        shown = mod.display and mod.display:IsShown() or false,
        inRaid = inRaid,
        inGroup = inGroup,
        sent = sent,
        editIndex = mod.editIndex,
        presetStatusText = mod.presetStatus and mod.presetStatus:GetText() or nil,
    }

    local function Restore()
        if savedPresets == nil then
            mod.db.presets = nil
        else
            mod.db.presets = savedPresets
            for i = #savedPresets, 1, -1 do savedPresets[i] = nil end
            for i = 1, #savedPresetValues do savedPresets[i] = savedPresetValues[i] end
        end
        if mod.display and mod.display:IsShown() then mod.display:Hide() end
        if saved.enabled then
            if not mod.enabled then addon:EnableModule("m_gamepad", true) end
        elseif mod.enabled then
            addon:DisableModule("m_gamepad", true)
        end
        mod.db.enabled = saved.dbEnabled
        mod.selected = saved.selected
        mod.channel = saved.channel
        mod.recipient = saved.recipient
        mod.channelChosen = saved.channelChosen
        inRaid, inGroup = saved.inRaid, saved.inGroup
        sent = saved.sent
        if mod.RefreshSelection then mod:RefreshSelection() end
        if mod.RefreshChannel then mod:RefreshChannel() end
        mod.editIndex = saved.editIndex
        if mod.RefreshPresetEditor then mod:RefreshPresetEditor() end
        if mod.presetStatus and mod.presetStatus.SetText then
            mod.presetStatus:SetText(saved.presetStatusText or "")
        end
        if saved.shown and mod.display and mod.enabled then mod.display:Show() end
    end

    local ok, err = pcall(function()
        local defaults = {
            "Hello :)", "Thanks :)", "Okay",
            "Ready!", "Great!", "gz :D",
            "Yes", "No", "I'm on a gamepad and can only use preset messages.",
            "On my way!", { text = "Out of mana!", emote = "OOM" }, "Goodbye!",
            "Please wait a moment.", "Pulling now!", "Watch out!",
            "Can someone resurrect me?", "Sorry!", "Well played :)",
            "Could I get an invite, please?", "Need help!", "One moment",
        }
        local function Snapshot()
            local copy = {}
            for i, value in ipairs(mod.db.presets) do copy[i] = value end
            return copy
        end
        local function AssertSame(expected, context)
            assert(type(mod.db.presets) == "table" and #mod.db.presets == #expected,
                context .. ": preset count changed")
            for i = 1, #expected do
                local actual, want = mod.db.presets[i], expected[i]
                local matches = type(want) == "table" and type(actual) == "table"
                    and actual.text == want.text and actual.emote == want.emote or actual == want
                assert(matches,
                    context .. ": preset " .. i .. " changed to " .. tostring(mod.db.presets[i]))
            end
        end
        local function AssertUnchanged(expected, action, context)
            local called, result = pcall(action)
            assert(called, context .. " raised: " .. tostring(result))
            assert(result == false, context .. " must return false")
            AssertSame(expected, context)
        end
        local function GridButtons()
            local buttons = {}
            for _, button in ipairs(mod.buttons or {}) do
                if button:IsShown() and button:IsVisible() then buttons[#buttons + 1] = button end
            end
            return buttons
        end
        local function HasLabel(text)
            for _, button in ipairs(GridButtons()) do
                if button:GetText() == text then return true end
            end
            return false
        end

        -- A missing per-character preset list is initialized from the defaults,
        -- while an explicit empty list stays empty.
        addon:DisableModule("m_gamepad", true)
        mod.db.presets = nil
        assert(addon:EnableModule("m_gamepad", true), "m_gamepad failed to enable")
        assert(type(mod.db.presets) == "table", "Nil preset list was not initialized")
        AssertSame(defaults, "Default presets")

        addon:DisableModule("m_gamepad", true)
        mod.db.presets = {}
        assert(addon:EnableModule("m_gamepad", true), "m_gamepad failed to enable")
        assert(type(mod.db.presets) == "table" and #mod.db.presets == 0,
            "Empty preset list was replaced with defaults")

        -- Add, update, and remove valid custom messages.
        assert(mod:AddPreset("Custom one") == true, "AddPreset rejected a valid message")
        assert(mod:AddPreset("Custom two") == true, "AddPreset rejected a valid message")
        assert(mod:AddPreset("Custom three") == true, "AddPreset rejected a valid message")
        AssertSame({ "Custom one", "Custom two", "Custom three" }, "AddPreset")

        local before = Snapshot()
        AssertUnchanged(before, function() return mod:AddPreset("") end, "Blank AddPreset")
        AssertUnchanged(before, function() return mod:AddPreset("   \t\n") end, "Whitespace AddPreset")
        AssertUnchanged(before, function() return mod:AddPreset(nil) end, "Nil AddPreset")
        AssertUnchanged(before, function() return mod:AddPreset(42) end, "Numeric AddPreset")
        AssertUnchanged(before, function() return mod:AddPreset(false) end, "Boolean AddPreset")
        AssertUnchanged(before, function() return mod:AddPreset({}) end, "Table AddPreset")
        AssertUnchanged(before, function() return mod:AddPreset(string.rep("x", 256)) end,
            "Oversized AddPreset")
        local maxText = string.rep("m", 255)
        assert(mod:AddPreset(maxText) == true, "255-byte preset must be accepted")
        assert(#mod.db.presets == 4 and mod.db.presets[4] == maxText)
        assert(mod:RemovePreset(4) == true, "RemovePreset rejected a valid index")
        AssertSame({ "Custom one", "Custom two", "Custom three" }, "255-byte preset cleanup")

        before = Snapshot()
        AssertUnchanged(before, function() return mod:UpdatePreset(0, "x") end, "UpdatePreset index 0")
        AssertUnchanged(before, function() return mod:UpdatePreset(4, "x") end, "UpdatePreset past end")
        AssertUnchanged(before, function() return mod:UpdatePreset(nil, "x") end, "UpdatePreset nil index")
        AssertUnchanged(before, function() return mod:UpdatePreset("1", "x") end, "UpdatePreset string index")
        AssertUnchanged(before, function() return mod:UpdatePreset(1.5, "x") end, "UpdatePreset fractional index")
        AssertUnchanged(before, function() return mod:UpdatePreset(2, "") end, "Blank UpdatePreset")
        AssertUnchanged(before, function() return mod:UpdatePreset(2, "   ") end, "Whitespace UpdatePreset")
        AssertUnchanged(before, function() return mod:UpdatePreset(2, nil) end, "Nil UpdatePreset text")
        AssertUnchanged(before, function() return mod:UpdatePreset(2, 42) end, "Numeric UpdatePreset text")
        AssertUnchanged(before, function() return mod:UpdatePreset(2, string.rep("u", 256)) end,
            "Oversized UpdatePreset")
        assert(mod:UpdatePreset(2, "Custom two edited") == true, "UpdatePreset rejected a valid edit")
        AssertSame({ "Custom one", "Custom two edited", "Custom three" }, "UpdatePreset")

        before = Snapshot()
        AssertUnchanged(before, function() return mod:RemovePreset(0) end, "RemovePreset index 0")
        AssertUnchanged(before, function() return mod:RemovePreset(4) end, "RemovePreset past end")
        AssertUnchanged(before, function() return mod:RemovePreset(nil) end, "RemovePreset nil index")
        AssertUnchanged(before, function() return mod:RemovePreset("1") end, "RemovePreset string index")
        AssertUnchanged(before, function() return mod:RemovePreset(1.5) end, "RemovePreset fractional index")

        -- Edits and removals refresh the visible grid labels.
        if mod.display and mod.display:IsShown() then mod:ToggleQuickChat() end
        mod:ToggleQuickChat()
        assert(mod.display:IsShown(), "Quick Chat did not open with custom presets")
        assert(mod.selected == nil, "Custom preset list must open with no selection")
        assert(#GridButtons() == 3, "Custom preset grid did not show all three messages")
        assert(HasLabel("Custom one") and HasLabel("Custom two edited") and HasLabel("Custom three"),
            "Custom messages were not shown in the grid")
        assert(mod:UpdatePreset(1, "Custom one edited") == true)
        assert(HasLabel("Custom one edited") and not HasLabel("Custom one"),
            "Grid label did not refresh after UpdatePreset")
        assert(mod:RemovePreset(2) == true)
        assert(#GridButtons() == 2, "Grid did not refresh after RemovePreset")
        assert(HasLabel("Custom one edited") and HasLabel("Custom three")
            and not HasLabel("Custom two edited"), "Grid labels did not refresh after removal")
        mod:ToggleQuickChat()
        assert(not mod.display:IsShown())

        -- The selected custom message is sent to the selected channel, and
        -- group events keep updating the channel until Y is pressed.
        inRaid, inGroup = false, false
        sent = {}
        mod:ToggleQuickChat()
        assert(mod.channelLabel.text == "SAY")
        inGroup = true
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "GROUP_ROSTER_UPDATE")
        assert(mod.channelLabel.text == "PARTY", "Group update did not select PARTY")
        SelectSlot(2)
        assert(mod.selected == 2, "Custom preset selection did not move")
        mod:SendSelected()
        assert(#sent == 1, "SendSelected did not send one custom message")
        assert(sent[1].message == "Custom three",
            "SendSelected sent " .. tostring(sent[1].message))
        assert(sent[1].channel == "PARTY" and sent[1].target == nil and sent[1].language == nil,
            "Custom message did not use PARTY")
        assert(not mod.display:IsShown(), "SendSelected did not close Quick Chat")
        inGroup = false

        -- Empty presets open with nil selection and send nothing.
        while #mod.db.presets > 0 do
            assert(mod:RemovePreset(#mod.db.presets) == true)
        end
        assert(#mod.db.presets == 0)
        addon:DisableModule("m_gamepad", true)
        assert(addon:EnableModule("m_gamepad", true), "m_gamepad failed to re-enable")
        assert(type(mod.db.presets) == "table" and #mod.db.presets == 0,
            "Empty presets were restored to defaults on disable/enable")
        sent = {}
        mod:ToggleQuickChat()
        assert(mod.display:IsShown(), "Empty Quick Chat did not open")
        assert(mod.selected == nil, "Empty Quick Chat selection must be nil, got "
            .. tostring(mod.selected))
        mod:HandlePadButton("PAD1")
        assert(#sent == 0, "PAD1 sent a message from an empty preset list")
        mod:SendSelected()
        assert(#sent == 0, "SendSelected sent a message from an empty preset list")
        mod:MoveSelection(1, 1)
        assert(mod.selected == nil, "Moving in an empty Quick Chat changed selection")
        if mod.display:IsShown() then mod:ToggleQuickChat() end
        assert(not mod.display:IsShown())

        -- Eleven messages use two wheel pages; navigation clamps within each page.
        for i = 1, 11 do
            assert(mod:AddPreset(string.format("Preset %02d", i)) == true)
        end
        assert(#mod.db.presets == 11)
        mod:ToggleQuickChat()
        assert(mod.selected == nil, "Eleven presets did not open with no selection")
        local grid = GridButtons()
        assert(#grid == 8, "Wheel did not show eight messages on page 1: " .. #grid)
        assert(mod.previousPage:IsShown() and mod.nextPage:IsShown())
        local xPositions, yPositions, xs, ys = {}, {}, 0, 0
        for _, button in ipairs(grid) do
            local numbers = {}
            if type(button.point) == "table" then
                for i = 1, #button.point do
                    if type(button.point[i]) == "number" then
                        numbers[#numbers + 1] = button.point[i]
                    end
                end
            end
            assert(#numbers >= 2, "Wheel button has no layout position")
            local x, y = math.floor(numbers[1] + 0.5), math.floor(numbers[2] + 0.5)
            if not xPositions[x] then xPositions[x] = true; xs = xs + 1 end
            if not yPositions[y] then yPositions[y] = true; ys = ys + 1 end
        end
        assert(xs == 5, "Wheel must use five distinct horizontal positions, got " .. xs)
        assert(ys == 5, "Wheel must use five distinct vertical positions, got " .. ys)
        assert(HasLabel("Preset 01") and HasLabel("Preset 08") and not HasLabel("Preset 09"),
            "First wheel page did not show the first eight messages")

        mod:MoveSelection(0, 1)
        assert(mod.selected == 1, "Down movement from no selection did not select the first preset")
        mod:MoveSelection(0, 1)
        assert(mod.selected == 2)
        mod:MoveSelection(0, -1)
        assert(mod.selected == 1)
        mod:MoveSelection(0, -1)
        assert(mod.selected == 1, "Up movement did not clamp at the first preset")
        mod:MoveSelection(1, 0)
        assert(mod.firstRow == 1 and mod.selected == nil, "Right page movement did not clear selection")
        assert(#GridButtons() == 3, "Second wheel page did not show the remaining three presets")
        assert(HasLabel("Preset 09") and HasLabel("Preset 11") and not HasLabel("Preset 08"),
            "Second wheel page did not show the remaining messages")
        mod:MoveSelection(0, 1)
        assert(mod.selected == 9, "Moving down on page 2 landed on " .. tostring(mod.selected))
        mod:MoveSelection(0, 1)
        assert(mod.selected == 10)
        mod:MoveSelection(0, 1)
        assert(mod.selected == 11)
        mod:MoveSelection(0, 1)
        assert(mod.selected == 11, "Moving down past the last message changed selection")
        mod:MoveSelection(0, -1)
        assert(mod.selected == 10)
        mod:MoveSelection(0, -1)
        assert(mod.selected == 9)
        mod:MoveSelection(0, -1)
        assert(mod.selected == 9, "Moving up past the first message of page 2 changed selection")
        mod:MoveSelection(-1, 0)
        assert(mod.firstRow == 0 and mod.selected == nil, "Left page movement did not clear selection")
        assert(#GridButtons() == 8, "First wheel page did not retain all eight messages")

        mod:ToggleQuickChat()
        assert(not mod.display:IsShown())
        mod:ToggleQuickChat()
        assert(mod.display:IsShown() and mod.selected == nil and mod.firstRow == 0,
            "Reopening did not clear selection and reset to the first page")
        sent = {}
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 1)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 2)
        assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 1 and mod.selected == nil)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 9,
            "D-pad down on page 2 did not select preset 9, selected " .. tostring(mod.selected))
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 10)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 11,
            "D-pad down did not reach preset 11, selected " .. tostring(mod.selected))
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 11,
            "D-pad down did not clamp at preset 11")
        assert(mod:HandlePadButton("PAD1") == false, "PAD1 must be handled")
        assert(#sent == 1, "PAD1 did not send the selected custom preset")
        assert(sent[1].message == "Preset 11", "PAD1 sent " .. tostring(sent[1].message))
        assert(sent[1].channel == "SAY" and sent[1].target == nil and sent[1].language == nil,
            "Custom preset send did not use SAY")
        assert(not mod.display:IsShown())

        -- More than eight messages use page buttons and preserve click mapping.
        for i = 12, 17 do
            assert(mod:AddPreset(string.format("Preset %02d", i)) == true)
        end
        local function HighlightedLabel()
            local label, count = nil, 0
            for _, button in ipairs(GridButtons()) do
                if button.highlighted then
                    count = count + 1
                    label = button:GetText()
                end
            end
            assert(count == 1, "Expected one visible highlighted wheel button, got " .. count)
            return label
        end
        local function FindVisibleButton(text)
            for _, button in ipairs(GridButtons()) do
                if button:GetText() == text then return button end
            end
        end
        mod:ToggleQuickChat()
        assert(mod.display:IsShown() and mod.selected == nil and mod.firstRow == 0)
        assert(#GridButtons() == 8 and mod.previousPage:IsShown() and mod.nextPage:IsShown())
        mod.nextPage.scripts.OnClick()
        assert(mod.firstRow == 1 and mod.selected == nil,
            "Next page did not move to page 2 and clear selection")
        assert(HasLabel("Preset 09") and HasLabel("Preset 16")
            and not HasLabel("Preset 08") and not HasLabel("Preset 17"),
            "Next page did not show the second wheel page")
        SelectSlot(8)
        assert(mod.selected == 16, "Selecting the last wedge on page 2 did not choose preset 16")
        assert(HighlightedLabel() == "Preset 16",
            "Selecting a wedge did not highlight the selected visible message")
        local visibleButton = FindVisibleButton("Preset 12")
        assert(visibleButton, "Preset 12 was not visible after paging")
        sent = {}
        visibleButton.scripts.OnClick(visibleButton)
        assert(#sent == 1, "Clicking a visible paged button did not send one message")
        assert(sent[1].message == "Preset 12",
            "Paged button click sent " .. tostring(sent[1].message))
        assert(sent[1].channel == "SAY" and sent[1].target == nil and sent[1].language == nil,
            "Paged button click did not use SAY")
        assert(not mod.display:IsShown(), "Paged button click did not close Quick Chat")

        mod:ToggleQuickChat()
        mod.nextPage.scripts.OnClick()
        SelectSlot(8)
        assert(mod.selected == 16 and HighlightedLabel() == "Preset 16")
        mod.previousPage.scripts.OnClick()
        assert(mod.firstRow == 0 and mod.selected == nil,
            "Previous page did not move to page 1 and clear selection")
        assert(HasLabel("Preset 01") and HasLabel("Preset 08")
            and not HasLabel("Preset 09") and not HasLabel("Preset 16"),
            "Previous page did not show the first wheel page")
        SelectSlot(1)
        assert(mod.selected == 1 and HighlightedLabel() == "Preset 01",
            "Selecting the first wedge did not highlight the first message")
        mod:ToggleQuickChat()
        assert(not mod.display:IsShown())

        -- Per-character custom presets survive disable/enable and a saved opt-out.
        while #mod.db.presets > 2 do
            assert(mod:RemovePreset(#mod.db.presets) == true)
        end
        assert(#mod.db.presets == 2 and mod.db.presets[1] == "Preset 01"
            and mod.db.presets[2] == "Preset 02")
        assert(m_utilsDB and m_utilsDB.modules and m_utilsDB.modules.m_gamepad == mod.db,
            "Quick Chat presets are not stored in per-character settings")
        addon:DisableModule("m_gamepad", true)
        assert(not mod.enabled and mod.db.enabled == false,
            "Disabling did not save the module opt-out")
        assert(#mod.db.presets == 2 and mod.db.presets[1] == "Preset 01"
            and mod.db.presets[2] == "Preset 02", "Disabling lost custom presets")
        assert(addon:EnableModule("m_gamepad", true), "m_gamepad failed to re-enable")
        assert(mod.enabled and mod.db.enabled == true)
        assert(#mod.db.presets == 2 and mod.db.presets[1] == "Preset 01"
            and mod.db.presets[2] == "Preset 02", "Re-enabling reset custom presets")
        mod:ToggleQuickChat()
        SelectSlot(2)
        assert(mod.selected == 2)
        sent = {}
        mod:SendSelected()
        assert(#sent == 1 and sent[1].message == "Preset 02",
            "Persisted custom preset was not sent")
        addon:DisableModule("m_gamepad", true)
        assert(mod.db.enabled == false and #mod.db.presets == 2
            and mod.db.presets[1] == "Preset 01", "Saved opt-out did not preserve custom presets")

        -- The real config widgets edit presets even while the module is disabled.
        assert(mod.presetEdit and mod.addPresetButton and mod.savePresetButton and mod.removePresetButton,
            "Quick Chat config preset widgets are missing")
        assert(type(mod.editorButtons) == "table", "Quick Chat config grid is missing")
        assert(mod.editorScroll and mod.editorContent, "Quick Chat config grid is not scrollable")
        assert(mod.editorScroll.child == mod.editorContent,
            "Quick Chat config grid content is not the scroll child")
        assert(not mod.enabled, "Config preset test must start disabled")

        local function EditorButtons()
            local buttons = {}
            for _, button in ipairs(mod.editorButtons) do
                if button:IsShown() then
                    assert(type(button.presetIndex) == "number",
                        "Shown config grid button has no presetIndex")
                    buttons[#buttons + 1] = button
                end
            end
            table.sort(buttons, function(a, b) return a.presetIndex < b.presetIndex end)
            return buttons
        end
        local function AssertEditorGrid(expected, context)
            local buttons = EditorButtons()
            assert(#buttons == #expected, context .. ": expected " .. #expected
                .. " config grid buttons, got " .. #buttons)
            for i, text in ipairs(expected) do
                assert(buttons[i].presetIndex == i, context .. ": button " .. i
                    .. " has presetIndex " .. tostring(buttons[i].presetIndex))
                assert(buttons[i]:GetText() == text, context .. ": button " .. i
                    .. " shows " .. tostring(buttons[i]:GetText()))
            end
        end
        local function FindEditorButton(index)
            for _, button in ipairs(EditorButtons()) do
                if button.presetIndex == index then return button end
            end
        end
        local function HighlightedEditorIndex()
            local index, count = nil, 0
            for _, button in ipairs(EditorButtons()) do
                if button.highlighted then
                    count = count + 1
                    index = button.presetIndex
                end
            end
            assert(count == 1, "Expected one highlighted config grid button, got " .. count)
            return index
        end
        local function ClickEditor(index, context)
            local button = FindEditorButton(index)
            assert(button, (context or "Config grid") .. ": no button for index " .. index)
            local before = #sent
            button.scripts.OnClick(button)
            assert(#sent == before, (context or "Config grid") .. " button click sent a message")
            assert(mod.editIndex == index, (context or "Config grid") .. " click selected index "
                .. tostring(mod.editIndex) .. ", expected " .. index)
            assert(mod.presetEdit:GetText() == mod.db.presets[index],
                (context or "Config grid") .. " click did not load the message text")
            assert(HighlightedEditorIndex() == index,
                (context or "Config grid") .. " click did not highlight the selected button")
        end

        AssertEditorGrid({ "Preset 01", "Preset 02" }, "Initial config grid")
        local compactEditorHeight = mod.editorContent:GetHeight()
        ClickEditor(2, "Disabled config grid")
        ClickEditor(1, "Disabled config grid")
        -- Even with the module enabled, editor grid clicks only select a
        -- message for editing and never send chat or open Quick Chat.
        assert(addon:EnableModule("m_gamepad", true),
            "m_gamepad failed to enable for config grid test")
        sent = {}
        ClickEditor(2, "Enabled config grid")
        assert(not mod.display:IsShown(), "Config grid click opened Quick Chat")
        assert(addon:DisableModule("m_gamepad", true),
            "m_gamepad failed to disable after config grid test")
        assert(not mod.enabled and mod.db.enabled == false,
            "Config grid test left the module enabled")

        mod.presetEdit:SetText("Config message")
        mod.addPresetButton.scripts.OnClick()
        AssertSame({ "Preset 01", "Preset 02", "Config message" }, "Config add while disabled")
        assert(not mod.enabled and mod.db.enabled == false,
            "Adding a preset from config changed the module's enabled state")
        assert(mod.presetStatus:GetText() == "", "Valid config add reported an error")
        AssertEditorGrid({ "Preset 01", "Preset 02", "Config message" }, "Config add grid")
        assert(mod.editIndex == 3, "Config add did not select the new message")
        assert(mod.presetEdit:GetText() == "Config message",
            "Config add did not load the new message for editing")
        assert(HighlightedEditorIndex() == 3, "Config add did not highlight the new message")

        ClickEditor(3, "Config update selection")
        mod.presetEdit:SetText("Config updated")
        mod.savePresetButton.scripts.OnClick()
        AssertSame({ "Preset 01", "Preset 02", "Config updated" }, "Config save while disabled")
        assert(not mod.enabled and mod.db.enabled == false,
            "Saving a preset from config changed the module's enabled state")
        assert(mod.editIndex == 3, "Config save changed the selected index")
        assert(mod.presetEdit:GetText() == "Config updated",
            "Config save did not keep the updated text selected")
        AssertEditorGrid({ "Preset 01", "Preset 02", "Config updated" }, "Config update grid")
        assert(HighlightedEditorIndex() == 3, "Config save lost the selected highlight")

        local beforeBlank = Snapshot()
        mod.presetEdit:SetText("   ")
        mod.addPresetButton.scripts.OnClick()
        AssertSame(beforeBlank, "Blank config add")
        assert(mod.presetStatus:GetText() ~= "", "Blank config add did not report validation")
        mod.presetEdit:SetText("")
        mod.savePresetButton.scripts.OnClick()
        AssertSame(beforeBlank, "Blank config save")
        assert(mod.presetStatus:GetText() ~= "", "Blank config save did not report validation")
        assert(not mod.enabled and mod.db.enabled == false,
            "Invalid config edits changed the module's enabled state")
        assert(mod.editIndex == 3, "Invalid config edits changed the selected index")

        -- Removing the selected middle message keeps its index and moves the
        -- selection to the following message.
        ClickEditor(2, "Config remove selection")
        mod.removePresetButton.scripts.OnClick()
        AssertSame({ "Preset 01", "Config updated" }, "Config remove while disabled")
        assert(not mod.enabled and mod.db.enabled == false,
            "Removing a preset from config changed the module's enabled state")
        assert(mod.editIndex == 2, "Config remove did not adjust the selected index")
        assert(mod.presetEdit:GetText() == "Config updated",
            "Config remove did not select the following message")
        AssertEditorGrid({ "Preset 01", "Config updated" }, "Config remove grid")
        assert(HighlightedEditorIndex() == 2, "Config remove did not move the highlight")

        -- Removing the selected last message clamps the selection to the new end.
        mod.removePresetButton.scripts.OnClick()
        AssertSame({ "Preset 01" }, "Config remove last")
        assert(mod.editIndex == 1, "Config remove last did not clamp the selection")
        assert(mod.presetEdit:GetText() == "Preset 01",
            "Config remove last did not load the remaining message")
        AssertEditorGrid({ "Preset 01" }, "Config remove last grid")
        assert(HighlightedEditorIndex() == 1, "Config remove last did not move the highlight")

        -- The scrollable grid shows every saved message, not just one page.
        local expected = { "Preset 01" }
        for i = 1, 59 do
            local text = string.format("Editor %02d", i)
            assert(mod:AddPreset(text) == true)
            expected[#expected + 1] = text
        end
        AssertSame(expected, "Config scroll grid")
        AssertEditorGrid(expected, "Config scroll grid")
        assert(mod.editorContent:GetHeight() > compactEditorHeight,
            "Config grid content did not grow with additional messages")
        assert(mod.editorContent:GetHeight() > mod.editorScroll:GetHeight(),
            "Config grid content is not tall enough to scroll")
        mod.editorScroll:SetVerticalScroll(48)
        assert(mod.editorScroll:GetVerticalScroll() == 48, "Config grid did not scroll")

        -- Selection persists across updates and disable/enable.
        ClickEditor(5, "Config selection persistence")
        mod.presetEdit:SetText("Editor 04 updated")
        mod.savePresetButton.scripts.OnClick()
        expected[5] = "Editor 04 updated"
        AssertSame(expected, "Config grid selected update")
        AssertEditorGrid(expected, "Config grid selected update")
        assert(mod.editIndex == 5, "Updating the selected message changed the index")
        assert(mod.presetEdit:GetText() == "Editor 04 updated",
            "Selected update did not keep the edit text")
        assert(HighlightedEditorIndex() == 5,
            "Selected update did not keep the highlight")
        assert(addon:EnableModule("m_gamepad", true),
            "m_gamepad failed to enable for selection persistence test")
        assert(addon:DisableModule("m_gamepad", true),
            "m_gamepad failed to disable after selection persistence test")
        assert(mod.editIndex == 5, "Disable/enable changed the editor selection")
        assert(mod.presetEdit:GetText() == "Editor 04 updated",
            "Disable/enable changed the selected edit text")
        assert(HighlightedEditorIndex() == 5,
            "Disable/enable changed the highlighted config button")
        assert(not mod.enabled and mod.db.enabled == false,
            "Selection persistence test left the module enabled")

        -- An empty list hides every pooled button and clears the editor.
        while #mod.db.presets > 0 do
            assert(mod:RemovePreset(#mod.db.presets) == true)
        end
        assert(#mod.db.presets == 0)
        assert(#EditorButtons() == 0, "Empty config list left visible buttons")
        assert(mod.editIndex == nil, "Empty config list kept a selection")
        assert(mod.presetEdit:GetText() == "", "Empty config list kept edit text")
        assert(mod.presetPosition:GetText() == "No messages",
            "Empty config list did not show the empty position")

        -- Restore the two-message list used by the preceding tests.
        mod.presetEdit:SetText("Preset 01")
        mod.addPresetButton.scripts.OnClick()
        mod.presetEdit:SetText("Preset 02")
        mod.addPresetButton.scripts.OnClick()
        AssertSame({ "Preset 01", "Preset 02" }, "Config grid restore")
        AssertEditorGrid({ "Preset 01", "Preset 02" }, "Config grid restore")
        assert(not mod.enabled and mod.db.enabled == false,
            "Restoring config grid changed the module's enabled state")
    end)

    Restore()
    if not ok then error(err, 0) end
end

local function RunEmoteGrid()
    local oldPresets = mod.db.presets
    local ok, err = pcall(function()
        mod.db.presets = { "One", "Two", "Three" }
        assert(addon:EnableModule("m_gamepad", true))
        inRaid, inGroup = false, false
        sent, performed = {}, {}
        mod:ToggleQuickChat()
        assert(mod.activeGrid == "messages" and mod.selected == nil)
        assert(mod:HandlePadButton("PAD4") == false and mod.channel == "PARTY")
        SelectSlot(2)
        assert(mod.selected == 2)
        assert(mod:HandlePadButton("PADRSHOULDER") == false)
        assert(mod.activeGrid == "emotes" and mod.selected == nil,
            "Switching to the emote wheel did not clear selection")
        assert(#mod.buttons == 8 and mod.buttons[1]:GetText() == "Wave"
            and mod.buttons[8]:GetText() == "Salute" and mod.buttons[8]:IsShown())
        assert(mod.previousPage:IsShown() and mod.nextPage:IsShown(),
            "Default emote wheel paging controls were not shown for 15 emotes")
        assert(mod.channelLabel:GetText() == "Emotes use your current target")
        assert(mod:HandlePadButton("PAD4") == false and mod.channel == "PARTY",
            "Y changed the chat destination on the emote grid")
        assert(#sent == 0 and #performed == 0, "Switching grids performed an action")
        assert(mod:HandlePadButton("PADLSHOULDER") == false)
        assert(mod.activeGrid == "messages" and mod.selected == nil and mod.channel == "PARTY",
            "Switching back to messages did not clear selection or keep the channel")
        assert(mod.buttons[1]:GetText() == "One")
        SelectSlot(2)
        assert(mod.selected == 2 and mod.buttons[2]:GetText() == "Two")
        mod:HandlePadButton("PAD1")
        assert(#sent == 1 and sent[1].message == "Two" and sent[1].channel == "PARTY",
            "Switching grids changed the selected message or chat destination")
        sent = {}
        mod:ToggleQuickChat()
        assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "emotes")
        assert(mod:HandlePadButton("PAD2") == false and not mod.display:IsShown())
        assert(#sent == 0 and #performed == 0, "Cancelling performed an emote")

        local names = { "Wave", "Cheer", "Thank", "Dance", "Laugh", "Bow", "Point", "Salute", "Goodbye",
            "Nod", "No", "Apologize", "Congratulations", "Shrug", "Kiss" }
        local tokens = { "WAVE", "CHEER", "THANK", "DANCE", "LAUGH", "BOW", "POINT", "SALUTE", "BYE",
            "NOD", "NO", "APOLOGIZE", "CONGRATULATE", "SHRUG", "KISS" }
        for i, token in ipairs(tokens) do
            mod:ToggleQuickChat()
            assert(mod.activeGrid == "messages", "Opening did not reset the message grid")
            mod:HandlePadButton("PADRSHOULDER")
            if i > 8 then
                assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 1)
            end
            local slot = ((i - 1) % 8) + 1
            SelectSlot(slot)
            local visibleButton = mod.buttons[slot]
            assert(mod.selected == i and visibleButton:GetText() == names[i])
            if i == 9 then
                visibleButton.scripts.OnClick(visibleButton)
            else
                assert(mod:HandlePadButton(i == 1 and "PADRSTICK" or "PAD1") == false)
            end
            assert(not mod.display:IsShown() and #performed == i and performed[i] == token)
            assert(#sent == 0, "Emote sent a chat preset")
        end

        mod.db.presets = {}
        mod:ToggleQuickChat()
        assert(mod.selected == nil)
        mod:HandlePadButton("PADRSHOULDER")
        assert(mod.activeGrid == "emotes" and mod.selected == nil)
        mod:HandlePadButton("PADLSHOULDER")
        assert(mod.activeGrid == "messages" and mod.selected == nil)
        mod:HandlePadButton("PAD2")

        mod.db.presets = {}
        for i = 1, 12 do mod.db.presets[i] = "Message " .. i end
        mod:ToggleQuickChat()
        assert(mod.selected == nil and mod.firstRow == 0)
        mod:MoveSelection(0, 3)
        assert(mod.selected == 1, "Down movement from no selection did not select the first message")
        SelectSlot(4)
        assert(mod.selected == 4)
        mod:HandlePadButton("PADRSHOULDER")
        assert(mod.activeGrid == "emotes" and mod.selected == nil,
            "Switching grids did not clear selection")
        mod:HandlePadButton("PADLSHOULDER")
        assert(mod.activeGrid == "messages" and mod.selected == nil and mod.firstRow == 0,
            "Switching back did not reset the wheel selection")
        mod:HandlePadButton("PADRTRIGGER")
        assert(mod.firstRow == 1 and mod.selected == nil)
        SelectSlot(4)
        assert(mod.selected == 12, "Last wedge on page 2 did not select message 12")
        SelectSlot(5)
        assert(mod.selected == nil, "Empty wedge beyond the last message kept a selection")
        SelectSlot(4)
        assert(mod.selected == 12)
        mod:HandlePadButton("PAD2")
    end)
    if mod.display and mod.display:IsShown() then mod.display:Hide() end
    mod.db.presets = oldPresets
    mod.activeGrid = "messages"
    addon:DisableModule("m_gamepad", true)
    if not ok then error(err, 0) end
end

local function RunEditableEmotes()
    local oldEmotes, oldPresets = mod.db.emotes, mod.db.presets
    local ok, err = pcall(function()
        mod.db.emotes = nil
        assert(addon:EnableModule("m_gamepad", true))
        assert(#mod.db.emotes == 15 and mod.db.emotes[1].token == "WAVE"
            and mod.db.emotes[9].token == "BYE" and mod.db.emotes[15].token == "KISS",
            "Default emotes were not initialized")
        mod.db.emotes = {}
        mod.db.presets = { "Message one", "Message two" }
        mod:SelectEditorGrid("messages")
        mod.editIndex = 2
        mod:RefreshPresetEditor()
        mod.emoteEditorTab.scripts.OnClick()
        assert(mod.editorGrid == "emotes" and mod.editIndex == nil)
        assert(mod.presetPosition:GetText() == "No emotes" and mod.emoteTokenDropdown:IsShown())
        assert(not mod:AddEmote("", "WAVE"))
        assert(not mod:AddEmote("Wave", ""))
        assert(not mod:AddEmote("Wave", "/wave now"))
        assert(not mod:AddEmote("Wave", string.rep("x", 65)))
        assert(#mod.db.emotes == 0, "Invalid emotes changed the list")

        mod.presetEdit:SetText("My wave")
        mod:SetEmoteToken(" /wave ", true)
        mod.addPresetButton.scripts.OnClick()
        assert(#mod.db.emotes == 1 and mod.db.emotes[1].name == "My wave"
            and mod.db.emotes[1].token == "WAVE")
        assert(mod.editorButtons[1]:GetText() == "My wave" and mod.editorButtons[1].highlighted)
        mod.presetEdit:SetText("Farewell")
        mod:SetEmoteToken("/goodbye", true)
        mod.savePresetButton.scripts.OnClick()
        assert(mod.db.emotes[1].name == "Farewell" and mod.db.emotes[1].token == "BYE")
        assert(mod.editorButtons[1]:GetText() == "Farewell")
        assert(not mod:UpdateEmote(0, "Invalid", "WAVE") and not mod:RemoveEmote(2))

        mod.messageEditorTab.scripts.OnClick()
        assert(mod.editorGrid == "messages" and mod.editIndex == 2
            and mod.presetEdit:GetText() == "Message two" and not mod.emoteTokenEdit:IsShown())
        mod.emoteEditorTab.scripts.OnClick()
        assert(mod.editIndex == 1 and mod.presetEdit:GetText() == "Farewell"
            and mod.emoteTokenEdit:GetText() == "BYE")
        mod.removePresetButton.scripts.OnClick()
        assert(#mod.db.emotes == 0 and mod.editIndex == nil)

        performed = {}
        mod:ToggleQuickChat()
        mod:HandlePadButton("PADRSHOULDER")
        assert(mod.activeGrid == "emotes" and mod.selected == nil)
        mod:HandlePadButton("PAD1")
        assert(#performed == 0 and mod.display:IsShown(), "Empty emote grid performed an action")
        mod:HandlePadButton("PAD2")
        for i = 1, 17 do
            assert(mod:AddEmote("Custom " .. i, "TOKEN_" .. i))
        end
        mod:ToggleQuickChat()
        mod:HandlePadButton("PADRSHOULDER")
        assert(mod.activeGrid == "emotes" and mod.selected == nil and mod.firstRow == 0)
        assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 1)
        assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 2)
        assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 2,
            "Paging moved past the last emote page")
        assert(mod.buttons[1]:GetText() == "Custom 17" and mod.buttons[1]:IsShown()
            and not mod.buttons[2]:IsShown(), "Last emote page did not show only Custom 17")
        SelectSlot(1)
        assert(mod.selected == 17 and mod.firstRow == 2 and mod.buttons[1]:GetText() == "Custom 17")
        mod:HandlePadButton("PAD1")
        assert(#performed == 1 and performed[1] == "TOKEN_17")
        assert(addon:DisableModule("m_gamepad", true))
        assert(addon:EnableModule("m_gamepad", true))
        assert(#mod.db.emotes == 17 and mod.db.emotes[17].token == "TOKEN_17",
            "Emotes did not survive disable and enable")
        assert(mod.db.presets[2] == "Message two", "Editing emotes changed message presets")
        mod.db.emotes = {}
        assert(addon:DisableModule("m_gamepad", true))
        assert(addon:EnableModule("m_gamepad", true))
        assert(#mod.db.emotes == 0, "Empty emote list was replaced by defaults")
    end)
    if mod.display and mod.display:IsShown() then mod.display:Hide() end
    addon:DisableModule("m_gamepad", true)
    mod.db.emotes, mod.db.presets = oldEmotes, oldPresets
    mod:SelectEditorGrid("messages")
    mod:RefreshPresetEditor()
    if not ok then error(err, 0) end
end

local function RunQuestList()
    local oldQuestLog, oldGetQuestLink = C_QuestLog, GetQuestLink
    local oldGetQuestDifficultyColor = GetQuestDifficultyColor
    local oldPresets = mod.db.presets
    local entries = {
        { isHeader = true, title = "Collapsed zone", isCollapsed = true },
        { questID = 101, title = "First quest", level = 12 },
        { questID = 202, title = "Hidden quest", isHidden = true, level = 17 },
        { questID = 303, title = "Third quest", level = 0 },
        { questID = 404, title = "Fourth quest" },
        { questID = 505, title = "Fifth quest" },
    }
    local links = {}
    local requested = {}
    local objectives = {
        [101] = {
            { text = "Wolves slain: 2/8", finished = false },
            { text = "Report to the captain", finished = true },
        },
        [303] = {},
        [404] = {},
    }
    for i = 1, 9 do
        objectives[404][i] = { text = "Objective " .. i .. ": 0/1", finished = false }
    end
    for _, info in ipairs(entries) do
        if info.questID then links[info.questID] = "|Hquest:" .. info.questID .. "|h[" .. info.title .. "]|h" end
    end
    C_QuestLog = {
        GetNumQuestLogEntries = function() return #entries, #entries - 1 end,
        GetInfo = function(index) return entries[index] end,
        GetQuestObjectives = function(questID) return objectives[questID] end,
    }
    GetQuestLink = function(questID) return links[questID] end
    GetQuestDifficultyColor = function(level)
        if level == 12 then return { r = 0.2, g = 0.4, b = 0.6 } end
        if level == 17 then return { r = 0.6, g = 0.2, b = 0.4 } end
    end
    local ok, err = pcall(function()
        mod.db.presets = { "One", "Two", "Three" }
        assert(addon:EnableModule("m_gamepad", true))
        inRaid, inGroup = false, false
        sent, performed = {}, {}
        mod:ToggleQuickChat()
        assert(mod.activeGrid == "messages")
        mod:HandlePadButton("PADRSHOULDER")
        assert(mod.activeGrid == "emotes")
        mod:HandlePadButton("PADRSHOULDER")
        assert(mod.activeGrid == "quests" and #mod.quests == 5 and mod.selected == 1)
        assert(mod.quests[1].id == 101 and mod.quests[2].id == 202,
            "Quest headers were included or a hidden quest was skipped")
        assert(mod.questButtons[1]:IsShown()
            and mod.questButtons[1]:GetText() == "|cff336699[12] First quest|r")
        assert(mod.questButtons[2]:GetText() == "|cff993366[17] Hidden quest|r")
        assert(mod.questButtons[3]:GetText() == "Third quest", "Unknown quest level was shown")
        assert(mod.questObjectivesScroll:IsShown() and mod.questObjectivesText:GetText()
            == "[ ] Wolves slain: 2/8\n[x] Report to the captain", "Quest objectives were not displayed")
        assert(not mod.buttons[1]:IsShown(), "Quest tab showed the message grid")
        assert(mod.previousPage:IsShown() and mod.nextPage:IsShown())
        assert(#sent == 0 and #performed == 0, "Opening quest list sent an action")
        FireStick("Right", 0, -1, 1)
        assert(mod.selected == 1 and mod.questObjectivesScroll:GetVerticalScroll() == 0,
            "Right stick changed the existing quest list")
        mod:HandlePadButton("PADDDOWN")
        assert(mod.selected == 2)
        assert(mod.questObjectivesText:GetText() == "Objectives unavailable.")
        C_QuestLog.RequestLoadQuestByID = function(questID) requested[#requested + 1] = questID end
        mod:RefreshSelection()
        mod:RefreshSelection()
        assert(#requested == 1 and requested[1] == 202
            and mod.questObjectivesText:GetText() == "Loading objectives...",
            "Missing objective data was not requested once")
        objectives[202] = { { text = "Items collected: 1/4", finished = false } }
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "QUEST_DATA_LOAD_RESULT", 202, true)
        assert(mod.questObjectivesText:GetText() == "[ ] Items collected: 1/4",
            "Loaded quest data did not refresh the objectives")
        mod:HandlePadButton("PADDDOWN")
        assert(mod.questObjectivesText:GetText() == "No objectives listed.")
        assert(#requested == 1, "An empty objective list caused an unnecessary data request")
        mod:HandlePadButton("PADDDOWN")
        assert(mod.selected == 4 and mod.questOffset == 1 and mod.questButtons[3].questIndex == 4)
        assert(mod.questButtons[1]:GetText() == "|cff993366[17] Hidden quest|r",
            "Scrolled quest row did not use its own difficulty color")
        assert(mod.questButtons[2]:GetText() == "Third quest",
            "Scrolling a reused quest row did not clear its difficulty color")
        mod:HandlePadButton("PADDRIGHT")
        assert(mod.selected == 4 and mod.questObjectivesScroll:GetVerticalScroll() > 0,
            "Horizontal input did not scroll objectives without moving the quest list")
        mod:HandlePadButton("PADDLEFT")
        assert(mod.questObjectivesScroll:GetVerticalScroll() == 0)
        assert(mod:HandlePadButton("PADLTRIGGER") == true and mod:HandlePadButton("PADRTRIGGER") == true
            and mod.selected == 4, "Triggers unexpectedly changed the quest list")
        mod:HandlePadButton("PADDUP")
        assert(mod.selected == 3 and mod.questObjectivesText:GetText() == "No objectives listed.")
        objectives[303] = { { text = "Supplies gathered: 3/3", finished = true } }
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "QUEST_LOG_UPDATE")
        assert(mod.questObjectivesText:GetText() == "[x] Supplies gathered: 3/3",
            "Quest update did not refresh objective progress")
        mod.questButtons[1].scripts.OnEnter(mod.questButtons[1])
        assert(mod.selected == mod.questButtons[1].questIndex and #sent == 0,
            "Hovering a quest did not select it without sending")
        mod:HandlePadButton("PADDDOWN")

        -- Reordering the log must keep the same quest selected, not the same index.
        local selected = mod.quests[mod.selected].id
        entries = {
            { questID = 505, title = "Fifth quest" },
            { questID = 101, title = "First quest" },
            { questID = 202, title = "Hidden quest", isHidden = true },
            { questID = 303, title = "Third quest" },
            { questID = 404, title = "Fourth quest" },
        }
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "QUEST_LOG_UPDATE")
        assert(mod.quests[mod.selected].id == selected and mod.selected == 4,
            "Quest update lost the selected quest identity")
        table.remove(entries, 4)
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "QUEST_LOG_UPDATE")
        assert(mod.selected == nil and mod.questNeedsSelection,
            "Removing a selected quest silently selected another")
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "QUEST_LOG_UPDATE")
        assert(mod.selected == nil and mod.questNeedsSelection,
            "A later quest update silently selected another quest")
        mod:HandlePadButton("PAD1")
        assert(#sent == 0 and mod.display:IsShown(), "Removed quest caused a send")
        mod:HandlePadButton("PADDDOWN")
        assert(mod.selected == 1 and mod.quests[1].id == 505)
        assert(mod.questObjectivesText:GetText() == "Loading objectives...")
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "QUEST_DATA_LOAD_RESULT", 505, false)
        assert(mod.questObjectivesText:GetText() == "Objectives unavailable.",
            "Failed quest data request did not report unavailable objectives")

        -- A missing link must never send a fallback or close the list.
        links[505] = nil
        mod:HandlePadButton("PAD1")
        assert(#sent == 0 and mod.display:IsShown(), "Missing link was sent or closed the list")
        links[505] = "|Hquest:505|h[Fifth quest]|h"
        mod:RememberWhisper("Alice")
        mod:HandlePadButton("PAD4")
        mod:HandlePadButton("PAD4")
        mod:HandlePadButton("PAD4")
        assert(mod.channel == "WHISPER" and mod.recipient == "Alice")
        mod:HandlePadButton("PADRSTICK")
        assert(#sent == 1 and sent[1].message == links[505] and sent[1].channel == "WHISPER"
            and sent[1].target == "Alice" and not mod.display:IsShown())
        assert(#performed == 0, "Quest selection performed an emote")

        -- Mouse clicks send the exact selected quest to the current group channel.
        sent = {}
        inRaid, inGroup = false, true
        mod:ToggleQuickChat()
        mod:HandlePadButton("PADLSHOULDER")
        assert(mod.activeGrid == "quests")
        mod.questButtons[2].scripts.OnClick(mod.questButtons[2])
        assert(#sent == 1 and sent[1].message == links[101] and sent[1].channel == "PARTY")
        assert(not mod.display:IsShown())

        sent = {}
        inRaid, inGroup = true, true
        mod:ToggleQuickChat()
        mod:HandlePadButton("PADLSHOULDER")
        mod:HandlePadButton("PAD1")
        assert(#sent == 1 and sent[1].message == links[505] and sent[1].channel == "RAID")
        sent = {}
        inRaid, inGroup = false, false
        mod:ToggleQuickChat()
        mod:HandlePadButton("PADLSHOULDER")
        mod:HandlePadButton("PAD1")
        assert(#sent == 1 and sent[1].message == links[505] and sent[1].channel == "SAY")

        entries = {}
        sent = {}
        mod:ToggleQuickChat()
        mod:HandlePadButton("PADLSHOULDER")
        assert(mod.activeGrid == "quests" and #mod.quests == 0 and mod.selected == nil)
        mod:HandlePadButton("PAD1")
        assert(#sent == 0 and mod.display:IsShown(), "Empty quest list sent or closed")
        entries = { { questID = 606, title = "New quest" } }
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "QUEST_LOG_UPDATE")
        assert(#mod.quests == 1 and mod.selected == 1 and mod.questButtons[1]:GetText() == "New quest",
            "Quest update did not refresh an empty list")
        local getDifficultyColor = GetQuestDifficultyColor
        GetQuestDifficultyColor = nil
        entries = { { questID = 707, title = "No color API quest", level = 12 } }
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "QUEST_LOG_UPDATE")
        assert(mod.quests[1].id == 707
            and mod.questButtons[1]:GetText() == "[12] No color API quest",
            "Missing difficulty color API colored a quest")
        GetQuestDifficultyColor = getDifficultyColor
        local getLink = GetQuestLink
        GetQuestLink = nil
        mod:HandlePadButton("PAD1")
        assert(#sent == 0 and mod.display:IsShown(), "Unavailable link API sent or closed")
        GetQuestLink = getLink
        mod:HandlePadButton("PADLSHOULDER")
        assert(mod.activeGrid == "emotes", "L1 did not move to emotes")
        assert(not mod.questObjectivesScroll:IsShown(), "Quest objectives remained visible on the emote grid")
        mod:HandlePadButton("PADRSHOULDER")
        assert(mod.activeGrid == "quests", "R1 did not move to quests")
        mod:HandlePadButton("PADRSHOULDER")
        assert(mod.activeGrid == "messages", "R1 did not wrap to messages")
        mod:HandlePadButton("PAD2")
    end)
    if mod.display and mod.display:IsShown() then mod.display:Hide() end
    addon:DisableModule("m_gamepad", true)
    C_QuestLog, GetQuestLink, GetQuestDifficultyColor = oldQuestLog, oldGetQuestLink, oldGetQuestDifficultyColor
    mod.db.presets = oldPresets
    mod.activeGrid = "messages"
    if not ok then error(err, 0) end
end

local function RunTargetWhisper()
    local oldExists, oldIsPlayer, oldGetUnitName = UnitExists, UnitIsPlayer, GetUnitName
    local oldUnknown, oldQuestLog, oldGetQuestLink = UNKNOWNOBJECT, C_QuestLog, GetQuestLink
    local oldTarget, oldSenders, oldPresets = mod.lastTarget, mod.whisperSenders, mod.db.presets
    local target
    UnitExists = function(unit) return unit == "target" and target ~= nil end
    UnitIsPlayer = function(unit) return unit == "target" and target and target.player end
    GetUnitName = function(unit)
        assert(unit == "target")
        return target and target.name
    end
    UNKNOWNOBJECT = "Unknown Entity"
    local function TargetChanged(value)
        target = value
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "PLAYER_TARGET_CHANGED")
    end
    local function CycleToTarget()
        assert(CycleTarget() == "PARTY")
        assert(CycleTarget() == "RAID")
        CycleTarget()
    end
    local ok, err = pcall(function()
        mod.lastTarget, mod.whisperSenders = nil, {}
        mod.db.presets = { "Hello!" }
        inRaid, inGroup = false, false
        sent = {}
        assert(addon:EnableModule("m_gamepad", true))
        assert(mod._eventFrame.events.PLAYER_TARGET_CHANGED and mod._eventFrame.events.UNIT_NAME_UPDATE)
        mod:ToggleQuickChat()
        assert(CycleTarget() == "PARTY" and CycleTarget() == "RAID" and CycleTarget() == "SAY",
            "A target entry appeared before targeting a player")
        mod:HandlePadButton("PAD2")

        TargetChanged({ player = true, name = "Alice Moonsong" })
        assert(mod.lastTarget == "Alice Moonsong", "Full Forever target name was not retained")
        mod:RememberWhisper("ALICE MOONSONG")
        mod:RememberWhisper("Bob Ironbeard")
        mod:RememberWhisper("Carol Wild")
        mod:ToggleQuickChat()
        CycleToTarget()
        assert(mod.channelLabel:GetText() == "Whisper: Alice Moonsong (target)")
        assert(mod.channel == "WHISPER" and mod.recipient == "Alice Moonsong")
        CycleTarget(); AssertWhisperTarget("Carol Wild", "Newest non-target whisper")
        CycleTarget(); AssertWhisperTarget("Bob Ironbeard", "Second non-target whisper")
        assert(CycleTarget() == "SAY", "Target duplicated a recent whisper destination")
        CycleToTarget()
        TargetChanged({ player = true, name = "Daria Stormwind" })
        assert(mod.lastTarget == "Daria Stormwind" and mod.recipient == "Alice Moonsong",
            "Target change silently changed the selected recipient")
        SelectSlot(1)
        mod:HandlePadButton("PAD1")
        assert(#sent == 1 and sent[1].channel == "WHISPER" and sent[1].target == "Alice Moonsong"
            and sent[1].message == "Hello!", "Selected target did not receive the message")

        TargetChanged(nil)
        assert(mod.lastTarget == "Daria Stormwind", "Clearing the target lost the last player")
        TargetChanged({ player = false, name = "Wolf" })
        assert(mod.lastTarget == "Daria Stormwind", "NPC replaced the last player")
        sent = {}
        mod:ToggleQuickChat()
        CycleToTarget()
        assert(mod.recipient == "Daria Stormwind" and mod.targetRecipient,
            "Cycle did not offer the last player when the current target was an NPC")
        mod:HandlePadButton("PAD2")

        TargetChanged({ player = true, name = UNKNOWNOBJECT })
        assert(mod.lastTarget == "Daria Stormwind", "Unknown target name replaced the last player")
        target.name = "Evelyn Dawn"
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "UNIT_NAME_UPDATE", "party1")
        assert(mod.lastTarget == "Daria Stormwind", "Another unit's name update changed the target")
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "UNIT_NAME_UPDATE", "target")
        assert(mod.lastTarget == "Evelyn Dawn", "Target name update was not captured")
        assert(mod.db.lastTarget == nil, "Target history was stored in character settings")

        C_QuestLog = {
            GetNumQuestLogEntries = function() return 1, 1 end,
            GetInfo = function() return { questID = 101, title = "Quest" } end,
            GetQuestObjectives = function() return {} end,
        }
        GetQuestLink = function(questID) return questID == 101 and "|Hquest:101|h[Quest]|h" end
        sent = {}
        mod:ToggleQuickChat()
        mod:HandlePadButton("PADLSHOULDER")
        assert(mod.activeGrid == "quests")
        CycleToTarget()
        assert(mod.recipient == "Evelyn Dawn")
        mod:HandlePadButton("PAD1")
        assert(#sent == 1 and sent[1].channel == "WHISPER" and sent[1].target == "Evelyn Dawn"
            and sent[1].message == "|Hquest:101|h[Quest]|h", "Quest link missed the targeted player")

        assert(addon:DisableModule("m_gamepad", true))
        assert(not mod._eventFrame.events.PLAYER_TARGET_CHANGED and not mod._eventFrame.events.UNIT_NAME_UPDATE)
        target = { player = true, name = "Felix Ash" }
        assert(addon:EnableModule("m_gamepad", true))
        assert(mod.lastTarget == "Felix Ash", "Enabling did not capture the current player target")
    end)
    if mod.display and mod.display:IsShown() then mod.display:Hide() end
    addon:DisableModule("m_gamepad", true)
    UnitExists, UnitIsPlayer, GetUnitName = oldExists, oldIsPlayer, oldGetUnitName
    UNKNOWNOBJECT, C_QuestLog, GetQuestLink = oldUnknown, oldQuestLog, oldGetQuestLink
    mod.lastTarget, mod.whisperSenders, mod.db.presets = oldTarget, oldSenders, oldPresets
    mod.targetRecipient = false
    if not ok then error(err, 0) end
end

local function RunMessageEmotes()
    local oldPresets, oldEmotes = mod.db.presets, mod.db.emotes
    local oldSend, oldPerform = C_ChatInfo.SendChatMessage, C_ChatInfo.PerformEmote
    local oldPrint = mod.Print
    local oldMax, oldToken, oldCommand = MAXEMOTEINDEX, EMOTE3_TOKEN, EMOTE3_CMD1
    local calls, warning = {}, nil
    local function Menu()
        local items = {}
        local root = {
            SetScrollMode = function(_, height) assert(height == 260) end,
            CreateButton = function(_, label, callback) items[#items + 1] = { label = label, click = callback } end,
        }
        mod.emoteTokenDropdown.menuGenerator(mod.emoteTokenDropdown, root)
        return items
    end
    local function Choose(label)
        for _, item in ipairs(Menu()) do
            if item.label == label then item.click(); return end
        end
        error("Missing dropdown option: " .. label)
    end
    local ok, err = pcall(function()
        MAXEMOTEINDEX, EMOTE3_TOKEN, EMOTE3_CMD1 = 3, "BOOP", "/boop"
        mod.db.presets = nil
        assert(addon:EnableModule("m_gamepad", true))
        assert(type(mod.db.presets[11]) == "table" and mod.db.presets[11].text == "Out of mana!"
            and mod.db.presets[11].emote == "OOM", "New defaults do not pair Out of mana with OOM")
        C_ChatInfo.SendChatMessage = function(message) calls[#calls + 1] = { action = "chat", text = message } end
        C_ChatInfo.PerformEmote = function(token) calls[#calls + 1] = { action = "emote", token = token } end
        inRaid, inGroup = false, false
        mod:ToggleQuickChat()
        SelectEntry(11)
        mod:HandlePadButton("PAD1")
        assert(#calls == 2 and calls[1].text == "Out of mana!" and calls[2].token == "OOM",
            "Default Out of mana did not send the message and OOM emote")
        calls = {}
        mod.db.presets = { "Out of mana", "Second" }
        mod.db.emotes = { { name = "Greeting", token = "WAVE" } }
        assert(addon:DisableModule("m_gamepad", true) and addon:EnableModule("m_gamepad", true))
        assert(mod.db.presets[1] == "Out of mana", "Existing messages were silently changed")
        mod:SelectEditorGrid("messages")
        mod.editIndex = 1
        mod:RefreshPresetEditor()
        assert(mod.emoteTokenDropdown:IsShown() and mod.emoteTokenEdit:GetText() == ""
            and mod.emoteTokenDropdown.defaultText == "No emote")
        mod.emoteTokenDropdown.OverrideText = function(dropdown, text) dropdown.overrideText = text end
        mod:SetEmoteToken("OOM")
        assert(mod.emoteTokenDropdown.overrideText == "OOM", "Dropdown selection text was not updated")
        mod.emoteTokenDropdown.OverrideText = nil
        mod:SetEmoteToken(nil)
        Choose("OOM")
        assert(mod.emoteTokenEdit:GetText() == "OOM" and mod.emoteTokenDropdown.defaultText == "OOM")
        mod.presetEdit:SetText("Out of mana!")
        mod.savePresetButton.scripts.OnClick()
        assert(type(mod.db.presets[1]) == "table" and mod.db.presets[1].text == "Out of mana!"
            and mod.db.presets[1].emote == "OOM", "Message emote was not saved")
        assert(mod.editorButtons[1]:GetText() == "Out of mana!", "Message grid did not show saved text")
        mod.editorButtons[2].scripts.OnClick(mod.editorButtons[2])
        assert(mod.emoteTokenEdit:GetText() == "" and mod.emoteTokenDropdown.defaultText == "No emote",
            "Message selection leaked the previous emote")
        Choose("/boop (BOOP)")
        mod.presetEdit:SetText("Boop!")
        mod.addPresetButton.scripts.OnClick()
        assert(mod.db.presets[3].text == "Boop!" and mod.db.presets[3].emote == "BOOP",
            "Client-provided emote token was not added")
        Choose("Custom token...")
        assert(mod.emoteTokenEdit:IsShown(), "Custom token field did not open")
        mod.emoteTokenEdit:SetText(" /goodbye ")
        mod.savePresetButton.scripts.OnClick()
        assert(mod.db.presets[3].emote == "BYE", "Custom token was not normalized")
        assert(not mod:UpdatePreset(3, "Unchanged", "bad token!")
            and mod.db.presets[3].text == "Boop!" and mod.db.presets[3].emote == "BYE")
        Choose("No emote")
        mod.savePresetButton.scripts.OnClick()
        assert(mod.db.presets[3] == "Boop!", "No emote did not clear the attachment")
        assert(mod:RemovePreset(2) and mod.db.presets[2] == "Boop!"
            and mod.db.presets[1].emote == "OOM", "Removing a message misaligned its emote")
        mod:SelectEditorGrid("emotes")
        assert(mod.presetEdit:GetText() == "Greeting" and mod.emoteTokenDropdown:IsShown())
        Choose("/boop (BOOP)")
        mod.savePresetButton.scripts.OnClick()
        assert(mod.db.emotes[1].token == "BOOP", "Emote editor did not save the dropdown choice")
        mod:SelectEditorGrid("messages")
        assert(mod.db.presets[1].emote == "OOM", "Editing an emote changed a message attachment")
        assert(addon:DisableModule("m_gamepad", true) and addon:EnableModule("m_gamepad", true))
        assert(mod.db.presets[1].emote == "OOM", "Message emote did not survive re-enabling")

        C_ChatInfo.SendChatMessage = function(message, channel, _, target)
            calls[#calls + 1] = { action = "chat", text = message, channel = channel, target = target }
        end
        C_ChatInfo.PerformEmote = function(token) calls[#calls + 1] = { action = "emote", token = token } end
        inRaid, inGroup = false, false
        mod:ToggleQuickChat()
        assert(mod.buttons[1]:GetText() == "Out of mana!")
        SelectSlot(1)
        mod:HandlePadButton("PAD1")
        assert(#calls == 2 and calls[1].action == "chat" and calls[1].text == "Out of mana!"
            and calls[2].action == "emote" and calls[2].token == "OOM" and not mod.display:IsShown(),
            "Message and emote were not performed once in order")
        calls = {}
        mod:ToggleQuickChat()
        mod.channel, mod.recipient, mod.channelChosen = "WHISPER", "Alice Moonsong", true
        SelectSlot(1)
        mod:HandlePadButton("PAD1")
        assert(#calls == 2 and calls[1].channel == "WHISPER" and calls[1].target == "Alice Moonsong"
            and calls[2].token == "OOM", "Attached emote changed the selected whisper destination")
        calls = {}
        mod:ToggleQuickChat()
        SelectSlot(2)
        mod:HandlePadButton("PAD1")
        assert(#calls == 1 and calls[1].action == "chat" and calls[1].text == "Boop!",
            "Message without an emote performed an extra action")

        calls = {}
        mod.Print = function(_, message) warning = message end
        C_ChatInfo.PerformEmote = function(token)
            calls[#calls + 1] = { action = "emote", token = token }
            error("blocked emote")
        end
        mod:ToggleQuickChat()
        SelectSlot(1)
        mod:HandlePadButton("PAD1")
        assert(#calls == 2 and calls[1].action == "chat" and calls[2].action == "emote"
            and not mod.display:IsShown() and warning and warning:find("Message sent", 1, true),
            "Blocked emote did not preserve the sent message and close the picker")
        calls = {}
        warning = nil
        C_ChatInfo.PerformEmote = nil
        mod:ToggleQuickChat()
        SelectSlot(1)
        mod:HandlePadButton("PAD1")
        assert(#calls == 1 and calls[1].action == "chat" and not mod.display:IsShown()
            and warning and warning:find("Message sent", 1, true),
            "Unavailable emote API did not preserve the sent message")
        calls = {}
        C_ChatInfo.SendChatMessage = function()
            calls[#calls + 1] = { action = "chat" }
            error("blocked chat")
        end
        C_ChatInfo.PerformEmote = function() calls[#calls + 1] = { action = "emote" } end
        mod:ToggleQuickChat()
        SelectSlot(1)
        local sentOK = pcall(mod.SendSelected, mod)
        assert(not sentOK and #calls == 1 and calls[1].action == "chat" and mod.display:IsShown(),
            "Failed chat performed an emote or closed the picker")
    end)
    if mod.display and mod.display:IsShown() then mod.display:Hide() end
    addon:DisableModule("m_gamepad", true)
    mod.db.presets, mod.db.emotes = oldPresets, oldEmotes
    C_ChatInfo.SendChatMessage, C_ChatInfo.PerformEmote = oldSend, oldPerform
    mod.Print = oldPrint
    MAXEMOTEINDEX, EMOTE3_TOKEN, EMOTE3_CMD1 = oldMax, oldToken, oldCommand
    mod:SelectEditorGrid("messages")
    mod:RefreshPresetEditor()
    if not ok then error(err, 0) end
end

local function RunResetQuickChat()
    local savedPresets, savedEmotes = mod.db.presets, mod.db.emotes
    local savedEnabled, savedModuleEnabled = mod.db.enabled, mod.enabled
    local savedEditIndex, savedEditorGrid = mod.editIndex, mod.editorGrid
    local savedSelections = mod.editorSelections
    local savedStatus = mod.presetStatus and mod.presetStatus:GetText() or nil
    local savedShown = mod.display and mod.display:IsShown() or false
    local unrelatedKey = "_resetQuickChatTest"
    local savedUnrelated = mod.db[unrelatedKey]
    local hadUnrelated = mod.db[unrelatedKey] ~= nil
    local expectedPresets = {
        "Hello :)", "Thanks :)", "Okay",
        "Ready!", "Great!", "gz :D",
        "Yes", "No", "I'm on a gamepad and can only use preset messages.",
        "On my way!", { text = "Out of mana!", emote = "OOM" }, "Goodbye!",
        "Please wait a moment.", "Pulling now!", "Watch out!",
        "Can someone resurrect me?", "Sorry!", "Well played :)",
        "Could I get an invite, please?", "Need help!", "One moment",
    }
    local expectedEmotes = {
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
    local function AssertDefaultPresets(context)
        assert(type(mod.db.presets) == "table" and #mod.db.presets == #expectedPresets,
            context .. ": expected " .. #expectedPresets .. " default messages, got "
            .. tostring(type(mod.db.presets) == "table" and #mod.db.presets or mod.db.presets))
        for i, want in ipairs(expectedPresets) do
            local actual = mod.db.presets[i]
            local matches = (type(want) == "table" and type(actual) == "table"
                and actual.text == want.text and actual.emote == want.emote) or actual == want
            assert(matches, context .. ": default message " .. i .. " was " .. tostring(actual))
        end
    end
    local function AssertDefaultEmotes(context)
        assert(type(mod.db.emotes) == "table" and #mod.db.emotes == #expectedEmotes,
            context .. ": expected " .. #expectedEmotes .. " default emotes, got "
            .. tostring(type(mod.db.emotes) == "table" and #mod.db.emotes or mod.db.emotes))
        for i, want in ipairs(expectedEmotes) do
            local actual = mod.db.emotes[i]
            assert(type(actual) == "table" and actual.name == want.name and actual.token == want.token,
                context .. ": default emote " .. i .. " was " .. tostring(actual))
        end
    end

    local ok, err = pcall(function()
        assert(mod.resetQuickChatButton, "Quick Chat config reset button is missing")
        assert(type(mod.resetQuickChatButton.scripts) == "table"
            and type(mod.resetQuickChatButton.scripts.OnClick) == "function",
            "Quick Chat config reset button has no click handler")

        -- ResetQuickChat restores both lists and leaves unrelated settings alone.
        local unrelated = { marker = "keep" }
        mod.db[unrelatedKey] = unrelated
        mod.db.enabled = false
        mod.db.presets = { "Custom message", { text = "Custom emote message", emote = "WAVE" } }
        mod.db.emotes = { { name = "Custom emote", token = "CUSTOM" } }
        local result = mod:ResetQuickChat()
        assert(result ~= false, "ResetQuickChat reported failure")
        AssertDefaultPresets("ResetQuickChat messages")
        AssertDefaultEmotes("ResetQuickChat emotes")
        assert(mod.db[unrelatedKey] == unrelated and mod.db[unrelatedKey].marker == "keep",
            "ResetQuickChat changed an unrelated db field")
        assert(mod.db.enabled == false, "ResetQuickChat changed the module opt-out")

        -- Every reset must create fresh copies, including nested entry tables.
        local firstPresets, firstEmotes = mod.db.presets, mod.db.emotes
        local firstPresetEmote, firstEmote = firstPresets[11], firstEmotes[1]
        firstPresets[1] = "Mutated message"
        firstPresets[11].text = "Mutated emote message"
        firstPresets[11].emote = "MUTATED"
        firstEmotes[1].name = "Mutated emote"
        firstEmotes[1].token = "MUTATED"
        result = mod:ResetQuickChat()
        assert(result ~= false, "Second ResetQuickChat reported failure")
        AssertDefaultPresets("Second ResetQuickChat messages")
        AssertDefaultEmotes("Second ResetQuickChat emotes")
        assert(mod.db.presets ~= firstPresets, "ResetQuickChat reused the previous message list")
        assert(mod.db.emotes ~= firstEmotes, "ResetQuickChat reused the previous emote list")
        assert(mod.db.presets[11] ~= firstPresetEmote,
            "ResetQuickChat shared a message entry across resets")
        assert(mod.db.emotes[1] ~= firstEmote,
            "ResetQuickChat shared an emote entry across resets")
        assert(mod.db[unrelatedKey] == unrelated and mod.db.enabled == false,
            "A second ResetQuickChat changed unrelated settings")

        -- The config button only resets on the second click after a warning.
        mod.db.presets = { "Button custom" }
        mod.db.emotes = { { name = "Button emote", token = "BUTTON" } }
        mod.presetStatus:SetText("")
        local button = mod.resetQuickChatButton
        button.scripts.OnClick(button)
        assert(#mod.db.presets == 1 and mod.db.presets[1] == "Button custom",
            "First reset click changed the message list")
        assert(#mod.db.emotes == 1 and mod.db.emotes[1].name == "Button emote"
            and mod.db.emotes[1].token == "BUTTON",
            "First reset click changed the emote list")
        local warning = mod.presetStatus:GetText()
        assert(type(warning) == "string" and warning ~= "",
            "First reset click did not show a confirmation warning")
        button.scripts.OnClick(button)
        AssertDefaultPresets("Reset button messages")
        AssertDefaultEmotes("Reset button emotes")
        assert(mod.db[unrelatedKey] == unrelated and mod.db.enabled == false,
            "Reset button changed unrelated settings")
    end)

    if mod.display and mod.display:IsShown() then mod.display:Hide() end
    if savedModuleEnabled then
        if not mod.enabled then addon:EnableModule("m_gamepad", true) end
    elseif mod.enabled then
        addon:DisableModule("m_gamepad", true)
    end
    mod.db.presets, mod.db.emotes = savedPresets, savedEmotes
    mod.db.enabled = savedEnabled
    if hadUnrelated then
        mod.db[unrelatedKey] = savedUnrelated
    else
        mod.db[unrelatedKey] = nil
    end
    mod.editorGrid, mod.editorSelections = savedEditorGrid, savedSelections
    mod.editIndex = savedEditIndex
    if mod.RefreshPresetEditor then mod:RefreshPresetEditor() end
    if mod.presetStatus and mod.presetStatus.SetText then
        mod.presetStatus:SetText(savedStatus or "")
    end
    if savedShown and mod.enabled and mod.display then mod.display:Show() end
    if not ok then error(err, 0) end
end

local function RunMacroGrid()
    local savedMacros = mod.db.macros
    local savedEnabled, savedDbEnabled = mod.enabled, mod.db.enabled
    local savedEditorGrid, savedEditorSelections = mod.editorGrid, mod.editorSelections
    local savedSelectionsCopy = {}
    if type(savedEditorSelections) == "table" then
        for key, value in pairs(savedEditorSelections) do savedSelectionsCopy[key] = value end
    end
    local savedEditIndex = mod.editIndex
    local savedStatus = mod.presetStatus and mod.presetStatus:GetText() or nil
    local savedActiveGrid, savedSelected, savedFirstRow = mod.activeGrid, mod.selected, mod.firstRow
    local savedChannel, savedRecipient = mod.channel, mod.recipient
    local savedChannelChosen, savedTargetRecipient = mod.channelChosen, mod.targetRecipient
    local savedShown = mod.display and mod.display:IsShown() or false
    local savedMacroOwner, savedMacroAction = mod.macroOwner, mod.macroAction
    local savedMacroActions = mod.macroActions
    local savedMacroReady, savedMacroIndex = mod.macroReady, mod.macroIndex
    local savedMacroCombat, savedMacroActive = mod.macroCombat, mod.macroActive
    local savedActionGlobal = _G.m_utilsQuickChatMacroAction
    local savedActionGlobals = {}
    for i = 1, 8 do savedActionGlobals[i] = _G["m_utilsQuickChatMacroAction" .. i] end
    local savedPrint = mod.Print
    local savedInCombat, savedInRaid, savedInGroup = inCombat, inRaid, inGroup
    local savedAccount, savedCharacter = accountMacros, characterMacros
    local savedCreated, savedPicked = created, picked
    local savedCreateMode = createMode
    local savedSent = sent

    local printed = {}
    local function MacroEntry(name, icon, body)
        return { name = name, icon = icon, body = body }
    end
    local function ResetLive(account, character)
        ResetMacroMocks(account, character)
        inCombat = false
    end
    local function PAD1Binding()
        return mod.macroOwner and mod.macroOwner.bindings and mod.macroOwner.bindings.PAD1
    end
    local function AssertOverlayControls(context)
        context = context or "Macro overlays"
        assert(type(mod.macroActions) == "table" and #mod.macroActions == 8,
            context .. ": expected 8 secure macro overlays")
        for i, action in ipairs(mod.macroActions) do
            assert(action.template == "SecureActionButtonTemplate",
                context .. ": macro overlay " .. i .. " used the wrong template")
            assert(action.parent == UIParent,
                context .. ": macro overlay " .. i .. " was not on UIParent")
            assert(mod.macroOwner:GetFrameRef("action" .. i) == action,
                context .. ": macro overlay " .. i .. " frame ref is wrong")
            assert(action:GetAttribute("useOnKeyDown") == false,
                context .. ": macro overlay " .. i .. " click behavior was not configured")
            assert(action.mouseEnabled == true,
                context .. ": macro overlay " .. i .. " did not enable mouse input")
            assert(type(action.scripts.PostClick) == "function",
                context .. ": macro overlay " .. i .. " PostClick hook missing")
        end
    end
    local function SelectedSlot(context)
        local slot = mod.selected and mod.selected - (mod.firstRow or 0) * 8
        assert(slot and slot >= 1 and slot <= #mod.macroActions,
            context .. ": selected macro slot is outside the wheel")
        return slot
    end
    local function AssertReady(index, context)
        context = context or "Macro ready"
        assert(mod.macroOwner, context .. ": secure macro owner missing")
        assert(mod.macroAction, context .. ": macro action missing")
        assert(mod.macroOwner.template == "SecureHandlerStateTemplate",
            context .. ": macro owner used the wrong template")
        assert(mod.macroAction.template == "SecureActionButtonTemplate",
            context .. ": macro action used the wrong template")
        AssertOverlayControls(context)
        local slot = SelectedSlot(context)
        assert(mod.macroAction == mod.macroActions[slot],
            context .. ": macro action does not point to the selected overlay")
        assert(mod.macroOwner:GetFrameRef("action" .. slot) == mod.macroAction,
            context .. ": macro owner selected action frame ref is wrong")
        for i, action in ipairs(mod.macroActions) do
            local entry = mod.db.macros[(mod.firstRow or 0) * 8 + i]
            local resolved = entry and mod:ResolveMacro(entry)
            if resolved then
                assert(action:IsShown() and action:GetAttribute("type") == "macro"
                    and action:GetAttribute("macro") == resolved,
                    context .. ": macro overlay " .. i .. " did not match its macro slot")
            else
                assert(not action:IsShown() and action:GetAttribute("type") == nil
                    and action:GetAttribute("macro") == nil,
                    context .. ": unused macro overlay " .. i .. " remained configured")
            end
        end
        assert(mod.macroAction:GetAttribute("type") == "macro",
            context .. ": macro action type is not macro")
        assert(mod.macroAction:GetAttribute("macro") == index,
            context .. ": macro action used index "
                .. tostring(mod.macroAction:GetAttribute("macro")) .. ", expected " .. tostring(index))
        assert(mod.macroAction:IsShown(), context .. ": macro action is hidden")
        assert(mod.macroReady and mod.macroIndex == index,
            context .. ": macro state was ready=" .. tostring(mod.macroReady)
                .. " index=" .. tostring(mod.macroIndex))
        local binding = PAD1Binding()
        assert(binding, context .. ": PAD1 override missing")
        assert(type(binding.target) == "string",
            context .. ": PAD1 override did not target an action name")
        assert(binding.target == "m_utilsQuickChatMacroAction" .. slot,
            context .. ": PAD1 override targeted " .. tostring(binding.target)
                .. ", expected m_utilsQuickChatMacroAction" .. slot)
        assert(_G[binding.target] == mod.macroAction,
            context .. ": PAD1 override action name did not resolve to the selected overlay")
        assert(binding.button == "LeftButton", context .. ": PAD1 override did not use LeftButton")
    end
    local function AssertNoOverride(context)
        context = context or "Macro inactive"
        assert(not PAD1Binding(), context .. ": stale PAD1 binding remains")
        assert(mod.macroAction, context .. ": macro action missing")
        AssertOverlayControls(context)
        assert(not mod.macroReady, context .. ": macro still marked ready")
        for i, action in ipairs(mod.macroActions) do
            assert(not action:IsShown(),
                context .. ": macro overlay " .. i .. " remained shown")
            assert(action:GetAttribute("type") == nil and action:GetAttribute("macro") == nil,
                context .. ": stale macro overlay " .. i .. " attributes remain")
        end
    end
    local function AssertSelectedUnavailable(context)
        context = context or "Unavailable macro selection"
        assert(not PAD1Binding(), context .. ": stale PAD1 binding remains")
        assert(mod.macroAction, context .. ": macro action missing")
        AssertOverlayControls(context)
        assert(not mod.macroReady, context .. ": macro still marked ready")
        local slot = SelectedSlot(context)
        assert(mod.macroAction == mod.macroActions[slot],
            context .. ": macro action does not point to the selected overlay")
        local selectedAction = mod.macroActions[slot]
        assert(not selectedAction:IsShown(),
            context .. ": selected macro overlay remained shown")
        assert(selectedAction:GetAttribute("type") == nil
            and selectedAction:GetAttribute("macro") == nil,
            context .. ": selected macro overlay remained configured")
        for i, action in ipairs(mod.macroActions) do
            if i ~= slot then
                local entry = mod.db.macros[(mod.firstRow or 0) * 8 + i]
                local resolved = entry and mod:ResolveMacro(entry)
                if resolved then
                    assert(action:IsShown() and action:GetAttribute("type") == "macro"
                        and action:GetAttribute("macro") == resolved,
                        context .. ": available macro overlay " .. i .. " was not shown")
                else
                    assert(not action:IsShown() and action:GetAttribute("type") == nil
                        and action:GetAttribute("macro") == nil,
                        context .. ": unavailable macro overlay " .. i .. " remained configured")
                end
            end
        end
    end

    local ok, err = pcall(function()
        ResetLive({
            MacroEntry("Account One", "icon-a", "/account-one"),
            MacroEntry("Account Two", "icon-b", "/account-two"),
        }, {
            MacroEntry("Character One", "icon-c", "/character-one"),
        })
        local accOne, accTwo = accountMacros[1], accountMacros[2]
        local chrOne = characterMacros[1]
        mod.db.macros = {}
        assert(addon:EnableModule("m_gamepad", true), "m_gamepad failed to enable for macro grid test")
        assert(type(mod.db.macros) == "table" and #mod.db.macros == 0,
            "Macro grid was not initialized empty")
        mod.Print = function(_, message) printed[#printed + 1] = message end

        -- Account and character macros are listed and resolved within their scope.
        local listed = mod:ListAvailableMacros()
        assert(#listed == 3, "Expected three available macros, got " .. #listed)
        assert(listed[1].scope == "account" and listed[1].index == 1
            and listed[1].name == "Account One" and listed[1].icon == "icon-a"
            and listed[1].body == "/account-one", "Account macro 1 was listed incorrectly")
        assert(listed[2].scope == "account" and listed[2].index == 2
            and listed[2].name == "Account Two" and listed[2].icon == "icon-b"
            and listed[2].body == "/account-two", "Account macro 2 was listed incorrectly")
        assert(listed[3].scope == "character" and listed[3].index == MaxAccountMacros() + 1
            and listed[3].name == "Character One" and listed[3].icon == "icon-c"
            and listed[3].body == "/character-one", "Character macro was listed incorrectly")
        local snapAcc1, snapAcc2, snapChr1 = listed[1], listed[2], listed[3]
        assert(mod:ResolveMacro(snapAcc1) == 1, "Account snapshot did not resolve")
        assert(mod:ResolveMacro(snapAcc2) == 2, "Second account snapshot did not resolve")
        assert(mod:ResolveMacro(snapChr1) == MaxAccountMacros() + 1,
            "Character snapshot did not resolve to its scoped slot")
        assert(mod:ResolveMacro({ scope = "character", name = "Account One",
            icon = "icon-a", body = "/account-one" }) == nil,
            "Account snapshot resolved in character scope")
        assert(mod:ResolveMacro({ scope = "account", name = "Account One",
            icon = "wrong", body = "/account-one" }) == nil,
            "Snapshot matched a changed icon")
        assert(mod:ResolveMacro({ scope = "account", name = "Account One",
            icon = "icon-a", body = "/changed" }) == nil,
            "Snapshot matched a changed body")
        assert(mod:ResolveMacro({ scope = "account", index = 1,
            name = "Account One", icon = "icon-a" }) == nil,
            "Snapshot without a body string resolved")
        assert(mod:ResolveMacro(nil) == nil and mod:ResolveMacro("bad") == nil
            and mod:ResolveMacro({ scope = "other", name = "Account One",
                icon = "icon-a", body = "/account-one" }) == nil,
            "Invalid macro snapshot resolved")

        -- Add and remove validate snapshots and only persist references.
        assert(not mod:AddMacro(nil), "Nil macro snapshot was added")
        assert(not mod:AddMacro({ scope = "account", index = 1,
            name = "Account One", icon = "icon-a", body = "/wrong" }),
            "Stale macro snapshot was added")
        assert(not mod:AddMacro({ scope = "account", index = 4,
            name = "Account One", icon = "icon-a", body = "/account-one" }),
            "Out-of-range macro index was added")
        assert(not mod:AddMacro({ scope = "account", index = 1.5,
            name = "Account One", icon = "icon-a", body = "/account-one" }),
            "Fractional macro index was added")
        assert(not mod:AddMacro({ scope = "character", index = 1,
            name = "Character One", icon = "icon-c", body = "/character-one" }),
            "Character macro accepted an account index")
        assert(not mod:AddMacro({ scope = "account", index = MaxAccountMacros() + 1,
            name = "Account One", icon = "icon-a", body = "/account-one" }),
            "Account macro accepted a character index")
        assert(#mod.db.macros == 0, "Rejected macro adds changed the saved grid")
        assert(mod:AddMacro(snapAcc1) == true, "AddMacro rejected a valid account macro")
        assert(mod:AddMacro(snapChr1) == true, "AddMacro rejected a valid character macro")
        assert(#mod.db.macros == 2)
        assert(mod.db.macros[1].scope == "account" and mod.db.macros[1].name == "Account One"
            and mod.db.macros[1].icon == "icon-a" and mod.db.macros[1].body == "/account-one"
            and mod.db.macros[1].index == nil, "Saved account macro snapshot was wrong")
        assert(mod.db.macros[2].scope == "character" and mod.db.macros[2].name == "Character One"
            and mod.db.macros[2].icon == "icon-c" and mod.db.macros[2].body == "/character-one"
            and mod.db.macros[2].index == nil, "Saved character macro snapshot was wrong")
        assert(#accountMacros == 2 and #characterMacros == 1 and #created == 0 and #picked == 0,
            "Adding macros modified live macros")
        for _, badIndex in ipairs({ 0, 3, -1, 1.5, "1" }) do
            assert(mod:RemoveMacro(badIndex) == false,
                "RemoveMacro accepted index " .. tostring(badIndex))
        end
        assert(mod:RemoveMacro(nil) == false and #mod.db.macros == 2,
            "Invalid macro removal changed the saved grid")
        assert(mod:RemoveMacro(1) == true and #mod.db.macros == 1
            and mod.db.macros[1].scope == "character",
            "RemoveMacro did not remove and shift saved macros")

        -- Config tab switching edits macros through the existing widgets.
        mod.macroEditorTab.scripts.OnClick()
        assert(mod.editorGrid == "macros" and mod.macroEditorTab.highlighted
            and not mod.messageEditorTab.highlighted and not mod.emoteEditorTab.highlighted,
            "Macro editor tab did not become active")
        assert(mod.macroDropdown:IsShown() and not mod.presetEdit:IsShown(),
            "Macro editor widgets were not switched in")
        assert(mod.addPresetButton:GetText() == "Add macro"
            and mod.savePresetButton:GetText() == "Replace"
            and not mod.resetQuickChatButton:IsShown(),
            "Macro editor button labels or reset visibility were wrong")
        assert(mod.presetPosition:GetText() == "Macro 1 / 1",
            "Macro position label was " .. tostring(mod.presetPosition:GetText()))
        local menuItems = {}
        local root = {
            SetScrollMode = function() end,
            CreateButton = function(_, label, callback)
                menuItems[#menuItems + 1] = { label = label, click = callback }
            end,
        }
        mod.macroDropdown.menuGenerator(mod.macroDropdown, root)
        assert(#menuItems == 3, "Macro dropdown did not list all live macros")
        local function Choose(text)
            for _, item in ipairs(menuItems) do
                if item.label:find(text, 1, true) then item.click(); return end
            end
            error("Missing macro dropdown option: " .. text)
        end
        Choose("Account 1: Account One")
        assert(mod.macroDraft and mod.macroDraft.index == 1
            and mod.macroDraft.scope == "account" and mod.macroDraft.name == "Account One",
            "Choosing an account macro did not update the draft")
        assert(mod.macroDropdown.defaultText == "Account 1: Account One",
            "Macro dropdown did not show the chosen account macro")
        mod.addPresetButton.scripts.OnClick()
        assert(mod.presetStatus:GetText() == "", "Valid config add reported an error")
        assert(#mod.db.macros == 2 and mod.db.macros[2].name == "Account One",
            "Config add did not save the chosen account macro")
        Choose("Character 1: Character One")
        assert(mod.macroDraft and mod.macroDraft.index == MaxAccountMacros() + 1
            and mod.macroDraft.scope == "character", "Choosing a character macro failed")
        mod.addPresetButton.scripts.OnClick()
        assert(mod.presetStatus:GetText() == "" and #mod.db.macros == 3
            and mod.db.macros[3].scope == "character" and mod.editIndex == 3,
            "Config add did not save the chosen character macro")
        mod.messageEditorTab.scripts.OnClick()
        assert(mod.editorGrid == "messages" and mod.presetEdit:IsShown()
            and not mod.macroDropdown:IsShown() and mod.resetQuickChatButton:IsShown(),
            "Switching to the message editor did not restore message widgets")
        assert(not mod.macroEditorTab.highlighted and mod.messageEditorTab.highlighted)
        mod.macroEditorTab.scripts.OnClick()
        assert(mod.editorGrid == "macros" and mod.editIndex == 3
            and mod.presetPosition:GetText() == "Macro 3 / 3",
            "Switching back did not restore the macro editor selection")
        mod.editorButtons[2].scripts.OnClick(mod.editorButtons[2])
        assert(mod.editIndex == 2 and mod.macroDraft
            and mod.macroDraft.name == "Account One" and mod.macroDraft.index == 1,
            "Selecting a saved macro did not load its draft")
        Choose("Account 2: Account Two")
        mod.savePresetButton.scripts.OnClick()
        assert(mod.presetStatus:GetText() == "" and mod.db.macros[2].name == "Account Two"
            and mod.db.macros[1].name == "Character One",
            "Config replace did not update the selected macro slot")
        mod.removePresetButton.scripts.OnClick()
        assert(mod.presetStatus:GetText() == "" and #mod.db.macros == 2,
            "Config remove did not delete the selected macro slot")

        -- Runtime macro grid, safe selection, and secure PAD1 binding.
        ResetLive({ accOne, accTwo }, { chrOne })
        mod.db.macros = {}
        assert(mod:AddMacro(snapAcc1) and mod:AddMacro(snapAcc2) and mod:AddMacro(snapChr1),
            "Runtime macro grid setup failed")
        inRaid, inGroup = false, false
        sent, printed = {}, {}
        mod:ToggleQuickChat()
        assert(mod.display:IsShown() and mod.activeGrid == "messages")
        assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "emotes")
        assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "quests")
        assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "macros")
        assert(mod.gridLabel:GetText():find("Macros", 1, true), "Macro tab label was not shown")
        assert(mod.selected == nil and mod.buttons[1]:GetText() == "Account One"
            and mod.buttons[3]:GetText() == "Character One", "Macro wheel labels were wrong")
        assert(mod.channelLabel:GetText() == "Select a macro and press A or R3, or click a macro",
            "Macro tab channel label was " .. tostring(mod.channelLabel:GetText()))
        assert(#sent == 0 and #performed == 0, "Opening macro tab performed an action")
        SelectSlot(1)
        AssertReady(1, "Opening macro tab")
        local combatSnippet = mod.macroOwner:GetAttribute("_onstate-combat")
        assert(type(combatSnippet) == "string"
            and combatSnippet:find("self:ClearBindings()", 1, true)
            and combatSnippet:find("for i = 1, 8 do", 1, true)
            and combatSnippet:find('self:GetFrameRef("action" .. i):Hide()', 1, true),
            "Secure combat state handler was not registered")
        assert(mod.macroAction:GetAttribute("useOnKeyDown") == false,
            "Secure action button click behavior was not configured")
        assert(mod:HandlePadButton("PAD1") == true,
            "PAD1 did not propagate while macro binding was ready")
        assert(mod.display:IsShown() and #sent == 0 and #printed == 0,
            "Ready PAD1 closed the picker or performed an action directly")
        SelectSlot(2)
        assert(mod.selected == 2)
        AssertReady(2, "Moving macro selection")
        assert(mod:HandlePadButton("PAD1") == true)
        SelectSlot(3)
        assert(mod.selected == 3)
        AssertReady(MaxAccountMacros() + 1, "Moving to character macro")
        local channelBefore = mod.channel
        assert(mod:HandlePadButton("PAD4") == false and mod.channel == channelBefore
            and mod.channelLabel:GetText() == "Select a macro and press A or R3, or click a macro"
            and #sent == 0, "Y changed chat destination on the macro tab")
        assert(mod:HandlePadButton("PAD2") == false and not mod.display:IsShown(),
            "PAD2 did not close the macro picker")
        AssertNoOverride("PAD2 close")

        -- Mouse clicks use the selected secure overlay; releasing closes the picker.
        mod:ToggleQuickChat()
        assert(mod.display:IsShown() and mod.activeGrid == "messages")
        assert(mod:HandlePadButton("PADLSHOULDER") == false and mod.activeGrid == "macros")
        SelectSlot(1)
        AssertReady(1, "Reopened macro tab for overlay click")
        local overlay = mod.macroActions[2]
        assert(overlay:IsShown() and overlay:GetAttribute("type") == "macro"
            and overlay:GetAttribute("macro") == 2,
            "Secure overlay for Account Two was not ready for a mouse click")
        overlay.scripts.PostClick(overlay, "LeftButton", true)
        assert(mod.display:IsShown() and mod.macroReady and #sent == 0,
            "Macro overlay mouse-down closed the picker or sent chat")
        overlay.scripts.PostClick(overlay, "LeftButton", false)
        assert(not mod.display:IsShown() and #sent == 0 and #printed == 0,
            "Macro overlay click did not close the picker cleanly")
        AssertNoOverride("Macro overlay click")

        -- Reordered and changed live macros resolve by identity and fail closed.
        mod:ToggleQuickChat()
        assert(mod.display:IsShown() and mod.activeGrid == "messages")
        assert(mod:HandlePadButton("PADLSHOULDER") == false and mod.activeGrid == "macros",
            "L1 did not wrap from messages to macros")
        SelectSlot(1)
        AssertReady(1, "Wrap to macro tab")
        accountMacros = { accTwo, accOne }
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "UPDATE_MACROS")
        assert(mod.buttons[1]:GetText() == "Account One",
            "Reordered live macro was marked unavailable")
        AssertReady(2, "Reordered macro slot")
        accOne.body = "/account-one-changed"
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "UPDATE_MACROS")
        assert(mod.buttons[1]:GetText() == "Account One (unavailable)",
            "Changed live macro was not marked unavailable")
        assert(mod.channelLabel:GetText() == "Macro changed or missing; reassign it in settings",
            "Changed macro did not update the channel label")
        AssertSelectedUnavailable("Changed live macro")
        printed = {}
        assert(mod:HandlePadButton("PAD1") == false,
            "PAD1 propagated for a changed live macro")
        assert(mod.display:IsShown() and #sent == 0 and #printed >= 1
            and printed[#printed]:find("Macro unavailable", 1, true),
            "Changed macro PAD1 did not refuse safely")
        accOne.body = "/account-one"
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "UPDATE_MACROS")
        AssertReady(2, "Restored changed macro")
        accountMacros = { accTwo, accOne, MacroEntry("Account One", "icon-a", "/account-one") }
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "UPDATE_MACROS")
        assert(mod.buttons[1]:GetText() == "Account One (unavailable)",
            "Ambiguous duplicate macro was not marked unavailable")
        AssertSelectedUnavailable("Ambiguous duplicate macro")
        assert(mod:HandlePadButton("PAD1") == false,
            "PAD1 propagated for an ambiguous duplicate macro")
        assert(mod.display:IsShown() and #sent == 0)
        accountMacros = { accOne, accTwo }
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "UPDATE_MACROS")
        AssertReady(1, "Restored macro order")

        -- Combat refuses saved-list edits, PAD1, and clears secure bindings.
        inCombat = true
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "PLAYER_REGEN_DISABLED")
        assert(mod.macroCombat == true, "Combat event did not mark macro combat state")
        assert(mod.channelLabel:GetText() == "Macros unavailable in combat",
            "Combat macro label was " .. tostring(mod.channelLabel:GetText()))
        local countBeforeCombat = #mod.db.macros
        local combatSnapshot = mod:ListAvailableMacros()[1]
        assert(not mod:AddMacro(combatSnapshot), "AddMacro changed saved macros in combat")
        assert(not mod:UpdateMacro(1, combatSnapshot),
            "UpdateMacro changed saved macros in combat")
        assert(not mod:RemoveMacro(1), "RemoveMacro changed saved macros in combat")
        assert(#mod.db.macros == countBeforeCombat,
            "Combat macro edits changed the saved grid")
        printed = {}
        assert(mod:HandlePadButton("PAD1") == false,
            "PAD1 propagated during combat lockdown")
        assert(mod.display:IsShown() and #sent == 0 and #printed >= 1
            and printed[#printed]:find("Macro unavailable", 1, true),
            "Combat PAD1 did not refuse safely")
        assert(not mod.macroReady, "Macro remained ready during combat")
        mod:SyncMacroControls()
        assert(not mod.macroReady, "SyncMacroControls marked macro ready in combat")
        inCombat = false
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "PLAYER_REGEN_ENABLED")
        assert(mod.macroCombat == false, "Combat end did not clear macro combat state")
        AssertReady(1, "Combat ended")
        assert(mod:HandlePadButton("PAD1") == true,
            "PAD1 did not propagate after combat ended")
        -- Without lockdown, the combat event handler clears the borrowed override.
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "PLAYER_REGEN_DISABLED")
        assert(mod.macroCombat == true)
        AssertNoOverride("Combat event")
        assert(mod.channelLabel:GetText() == "Macros unavailable in combat")
        assert(mod:HandlePadButton("PAD1") == false and mod.display:IsShown()
            and #sent == 0, "Non-lockdown combat state did not refuse PAD1")
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "PLAYER_REGEN_ENABLED")
        AssertReady(1, "Combat state restored")

        -- Changing tabs and disabling clear and restore the secure override.
        mod:SwitchGrid(1)
        assert(mod.activeGrid == "messages")
        AssertNoOverride("Switched away from macros")
        mod:SwitchGrid(-1)
        assert(mod.activeGrid == "macros")
        SelectSlot(1)
        AssertReady(1, "Returned to macros")
        assert(addon:DisableModule("m_gamepad", true), "Disable failed on macro tab")
        AssertNoOverride("Disabled on macro tab")
        assert(not mod.display:IsShown())
        assert(addon:EnableModule("m_gamepad", true), "Re-enable failed after macro tab test")
        AssertNoOverride("Enabled with closed popup")
        assert(#accountMacros == 2 and #characterMacros == 1 and #created == 0 and #picked == 0,
            "Macro grid test modified live macros or invoked client mutation APIs")
    end)

    inCombat = false
    mod.Print = savedPrint
    if mod.display and mod.display:IsShown() then mod.display:Hide() end
    if mod.macroOwner and mod.macroOwner.bindings then pcall(ClearOverrideBindings, mod.macroOwner) end
    accountMacros, characterMacros = savedAccount, savedCharacter
    created, picked = savedCreated, savedPicked
    createMode = savedCreateMode
    if savedEnabled then
        if not mod.enabled then pcall(addon.EnableModule, addon, "m_gamepad", true) end
    elseif mod.enabled then
        pcall(addon.DisableModule, addon, "m_gamepad", true)
    end
    mod.db.macros = savedMacros
    mod.db.enabled = savedDbEnabled
    mod.editorGrid, mod.editIndex = savedEditorGrid, savedEditIndex
    if type(savedEditorSelections) == "table" then
        for key in pairs(savedEditorSelections) do savedEditorSelections[key] = nil end
        for key, value in pairs(savedSelectionsCopy) do savedEditorSelections[key] = value end
        mod.editorSelections = savedEditorSelections
    else
        mod.editorSelections = savedEditorSelections
    end
    mod.activeGrid, mod.selected, mod.firstRow = savedActiveGrid, savedSelected, savedFirstRow
    mod.channel, mod.recipient = savedChannel, savedRecipient
    mod.channelChosen, mod.targetRecipient = savedChannelChosen, savedTargetRecipient
    mod.macroOwner, mod.macroAction = savedMacroOwner, savedMacroAction
    mod.macroActions = savedMacroActions
    mod.macroReady, mod.macroIndex = savedMacroReady, savedMacroIndex
    mod.macroCombat, mod.macroActive = savedMacroCombat, savedMacroActive
    _G.m_utilsQuickChatMacroAction = savedActionGlobal
    for i = 1, 8 do _G["m_utilsQuickChatMacroAction" .. i] = savedActionGlobals[i] end
    inCombat, inRaid, inGroup = savedInCombat, savedInRaid, savedInGroup
    sent = savedSent
    if mod.presetStatus and mod.presetStatus.SetText then
        mod.presetStatus:SetText(savedStatus or "")
    end
    if savedEditorGrid ~= "macros" or type(savedMacros) == "table" then
        if mod.RefreshPresetEditor then pcall(mod.RefreshPresetEditor, mod) end
    end
    if mod.RefreshSelection then pcall(mod.RefreshSelection, mod) end
    if savedShown and mod.enabled and mod.display then mod.display:Show() end
    if not ok then error(err, 0) end
end

local function RunWheel()
    local oldPresets, oldEmotes = mod.db.presets, mod.db.emotes
    local oldSendOnRelease = mod.db.sendOnRelease
    local oldQuestLog, oldGetQuestLink = C_QuestLog, GetQuestLink
    local savedEnabled, savedDbEnabled = mod.enabled, mod.db.enabled
    local savedActiveGrid, savedSelected, savedFirstRow = mod.activeGrid, mod.selected, mod.firstRow
    local savedChannel, savedRecipient, savedChannelChosen, savedTargetRecipient =
        mod.channel, mod.recipient, mod.channelChosen, mod.targetRecipient
    local savedSent, savedPerformed = sent, performed
    local savedInRaid, savedInGroup = inRaid, inGroup
    local ok, err = pcall(function()
        mod.db.presets = {}
        mod.db.sendOnRelease = false
        for i = 1, 17 do mod.db.presets[i] = "Wheel " .. i end
        mod.db.emotes = { { name = "Wave", token = "WAVE" } }
        assert(addon:EnableModule("m_gamepad", true))
        inRaid, inGroup = false, false
        sent, performed = {}, {}
        local frame = mod.stickReceiver
        assert(mod.stickReceiver and mod.stickReceiver.propagateKeyboard == true,
            "Stick input must propagate so left-stick movement reaches the game")
        assert(frame and type(frame.scripts.OnGamePadStick) == "function",
            "Quick Chat frame has no OnGamePadStick handler")
        assert(frame.gamepadStickEnabled == true,
            "Quick Chat frame did not enable gamepad stick input")
        local function OnStick(stick, x, y, len)
            return frame.scripts.OnGamePadStick(frame, stick, x, y, len)
        end
        mod:ToggleQuickChat()
        assert(mod.display:IsShown())
        assert(mod.wheelBackground.atlas == "gamepad-radial-menu-wheelbg"
            and mod.wheelBackground:IsShown(), "Native wheel background is missing")
        assert(mod.wheelHighlight.atlas == "gamepad-radial-menu-selected"
            and not mod.wheelHighlight:IsShown(), "Native selection highlight is incorrect")
        for _, font in ipairs({ mod.wheelCenter, mod.wheelDetail, mod.gridLabel, mod.channelLabel,
            mod.hint, mod.emptyLabel, mod.positionLabel, mod.questObjectivesHeading, mod.questObjectivesText }) do
            assert(font.textHeight == 14, "Quick Chat wheel text was not enlarged")
        end
        for _, button in ipairs(mod.buttons) do
            assert(button.label.textHeight == 14, "Quick Chat wedge text was not enlarged")
        end
        local blocker = assert(mod.stickBlocker, "Right-stick camera blocker is missing")
        assert(blocker.propagateKeyboard == false and blocker.gamepadStickEnabled,
            "Camera blocker must consume stick input")
        frame.scripts.OnUpdate(frame)
        OnStick("Left", 0, 1, 1)
        assert(not blocker:IsShown(), "Left-stick movement was blocked")
        OnStick("Right", 1, 0, 1)
        assert(not blocker:IsShown(), "Camera blocker intercepted pending movement")
        OnStick("Movement", 0, 1, 1)
        assert(blocker:IsShown() and mod.selected == 3,
            "Camera blocker did not wait for movement before blocking the right stick")
        blocker.scripts.OnGamePadStick(blocker, "Camera", 1, 0, 1)
        assert(not blocker:IsShown(), "Camera blocker remained active after the camera event")
        frame.scripts.OnUpdate(frame)
        OnStick("Right", 0, 1, 1)
        assert(blocker:IsShown(), "Right stick did not block camera movement")
        frame.scripts.OnUpdate(frame)
        assert(not blocker:IsShown(), "Camera blocker remained active after the frame")
        assert(#mod.buttons == 8, "Wheel must have 8 buttons, got " .. #mod.buttons)
        for i, button in ipairs(mod.buttons) do
            assert(button:IsShown(), "Wheel button " .. i .. " was hidden on a full page")
        end

        -- Eight distinct wedges arranged clockwise from the top.
        local seenPositions, top, right, bottom, left = {}, nil, nil, nil, nil
        for i, button in ipairs(mod.buttons) do
            local numbers = {}
            for _, value in ipairs(button.point or {}) do
                if type(value) == "number" then numbers[#numbers + 1] = value end
            end
            assert(#numbers >= 2, "Wheel button " .. i .. " has no layout position")
            local x, y = numbers[1], numbers[2]
            local key = string.format("%.1f,%.1f", x, y)
            assert(not seenPositions[key], "Wheel buttons overlap at " .. key)
            seenPositions[key] = true
            if not top or y > top.y then top = { slot = i, x = x, y = y } end
            if not bottom or y < bottom.y then bottom = { slot = i, x = x, y = y } end
            if not right or x > right.x then right = { slot = i, x = x, y = y } end
            if not left or x < left.x then left = { slot = i, x = x, y = y } end
        end
        assert(top.slot == 1 and math.abs(top.x) < 0.001,
            "Wheel slot 1 must be at the top")
        assert(right.slot == 3 and right.x > 0, "Wheel slot 3 must be on the right")
        assert(bottom.slot == 5 and math.abs(bottom.x) < 0.001,
            "Wheel slot 5 must be at the bottom")
        assert(left.slot == 7 and left.x < 0, "Wheel slot 7 must be on the left")
        assert(top.y > right.y and right.y > bottom.y and top.y > left.y
            and left.y > bottom.y, "Wheel wedges are not arranged clockwise from the top")

        local directions = {
            { 0, 1 }, { 1, 1 }, { 1, 0 }, { 1, -1 },
            { 0, -1 }, { -1, -1 }, { -1, 0 }, { -1, 1 },
        }
        for slot, direction in ipairs(directions) do
            local x, y = direction[1], direction[2]
            OnStick("Right", x, y, math.sqrt(x * x + y * y))
            assert(mod.selected == slot,
                "Right stick wedge " .. slot .. " selected " .. tostring(mod.selected))
            assert(mod.buttons[slot].highlighted and mod.buttons[slot]:GetText() == "Wheel " .. slot,
                "Right stick wedge " .. slot .. " did not highlight its button")
            assert(mod.wheelHighlight:IsShown()
                and math.abs(mod.wheelHighlight.rotation - (-math.pi - (slot - 1) * math.pi / 4)) < 1e-6,
                "Wheel highlight did not follow wedge " .. slot)
            assert(mod.wheelCenter:GetText() == "Wheel " .. slot
                and mod.wheelDetail:GetText() == "Wheel " .. slot,
                "Selected wheel entry was not shown in the center and detail")
        end

        -- Centered or below-deadzone right stick clears the selection.
        OnStick("Right", 0, 0, 0)
        assert(mod.selected == nil, "Centered right stick did not clear the selection")
        assert(not mod.wheelHighlight:IsShown() and mod.wheelCenter:GetText() == "",
            "Centered stick left a wheel highlight or label")
        for i, button in ipairs(mod.buttons) do
            assert(not button.highlighted,
                "Wheel button " .. i .. " stayed highlighted after centering")
        end
        OnStick("Right", 0, 1, 1)
        assert(mod.selected == 1)
        OnStick("Right", 0.1, 0.1, 0.1)
        assert(mod.selected == nil, "Stick inside the deadzone did not clear the selection")

        -- Left stick is ignored whether nothing or something is selected.
        OnStick("Left", 0, -1, 1)
        assert(mod.selected == nil, "Left stick selected a wedge")
        OnStick("Right", 1, 0, 1)
        assert(mod.selected == 3)
        OnStick("Left", 0, 1, 1)
        assert(mod.selected == 3, "Left stick changed the right stick selection")

        -- Right stick maps to wedges on later pages; triggers change pages.
        assert(mod:HandlePadButton("PADRTRIGGER") == false)
        assert(mod.firstRow == 1 and mod.selected == nil,
            "RT did not move to page 2 and clear selection")
        assert(mod.buttons[1]:GetText() == "Wheel 9" and mod.buttons[8]:GetText() == "Wheel 16")
        OnStick("Right", 0, -1, 1)
        assert(mod.selected == 13 and mod.buttons[5]:GetText() == "Wheel 13",
            "Right stick bottom wedge on page 2 did not select Wheel 13")
        assert(mod:HandlePadButton("PADRTRIGGER") == false)
        assert(mod.firstRow == 2 and mod.selected == nil,
            "RT did not move to page 3 and clear selection")
        assert(mod.buttons[1]:GetText() == "Wheel 17" and not mod.buttons[2]:IsShown(),
            "Last page did not hide unused wheel slots")
        OnStick("Right", 1, 1, 1)
        assert(mod.selected == nil, "Wedge beyond the last entry selected an out-of-range item")
        assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 2
            and mod.selected == nil, "RT did not clamp at the last page")
        assert(mod:HandlePadButton("PADLTRIGGER") == false and mod.firstRow == 1
            and mod.selected == nil, "LT did not return to page 2")
        assert(mod:HandlePadButton("PADLTRIGGER") == false and mod.firstRow == 0
            and mod.selected == nil, "LT did not return to page 1")
        assert(mod:HandlePadButton("PADLTRIGGER") == false and mod.firstRow == 0
            and mod.selected == nil, "LT did not clamp at the first page")

        -- Release sends only an armed message or emote when the setting is enabled.
        assert(mod.sendOnReleaseCheck, "Send-on-release checkbox is missing")
        assert(mod.sendOnReleaseCheck:GetChecked(), "Send on release must be checked by default")
        mod.sendOnReleaseCheck:SetChecked(false)
        mod.sendOnReleaseCheck.scripts.OnClick(mod.sendOnReleaseCheck)
        assert(mod.db.sendOnRelease == false, "Checkbox did not disable send on release")
        OnStick("Right", 0, 1, 1)
        OnStick("Right", 0, 0, 0)
        assert(mod.display:IsShown() and #sent == 0 and mod.selected == nil,
            "Disabled send-on-release sent a message")
        mod.sendOnReleaseCheck:SetChecked(true)
        mod.sendOnReleaseCheck.scripts.OnClick(mod.sendOnReleaseCheck)
        assert(mod.db.sendOnRelease == true, "Checkbox did not enable send on release")
        mod.db.sendOnRelease = nil
        OnStick("Right", 0, 0, 0)
        assert(mod.display:IsShown() and #sent == 0, "Centered stick sent without a selection")
        OnStick("Right", 0, 1, 1)
        OnStick("Left", 0, 0, 0)
        assert(mod.display:IsShown() and #sent == 0, "Left stick release sent a message")
        OnStick("Right", 0, 0, 0)
        assert(not mod.display:IsShown() and #sent == 1 and sent[1].message == "Wheel 1",
            "Default setting did not send the selected message on release")
        OnStick("Right", 0, 0, 0)
        assert(#sent == 1, "Repeated release sent a duplicate message")
        sent = {}
        mod:ToggleQuickChat()
        OnStick("Right", 0, 1, 1)
        mod:HandlePadButton("PADRTRIGGER")
        OnStick("Right", 0, 0, 0)
        assert(mod.display:IsShown() and #sent == 0, "Paging did not disarm release")
        mod:HandlePadButton("PADRTRIGGER")
        OnStick("Right", 1, 1, 1)
        OnStick("Right", 0, 0, 0)
        assert(mod.display:IsShown() and #sent == 0, "Empty wedge sent a message")
        mod:HandlePadButton("PADRSHOULDER")
        OnStick("Right", 0, 1, 1)
        OnStick("Right", 0, 0, 0)
        assert(not mod.display:IsShown() and #performed == 1 and performed[1] == "WAVE",
            "Release did not perform the selected emote")
        performed = {}
        mod:ToggleQuickChat()
        OnStick("Right", 0, 1, 1)
        mod:HandlePadButton("PADRSHOULDER")
        OnStick("Right", 0, 0, 0)
        assert(mod.display:IsShown() and #sent == 0 and #performed == 0,
            "Switching tabs did not disarm release")
        mod:HandlePadButton("PADLSHOULDER")

        -- The existing quest list ignores the right stick and keeps its controls.
        C_QuestLog = {
            GetNumQuestLogEntries = function() return 2, 2 end,
            GetInfo = function(index)
                return index == 1 and { questID = 1, title = "Quest One" }
                    or { questID = 2, title = "Quest Two" }
            end,
            GetQuestObjectives = function() return { { text = "Objective", finished = false } } end,
        }
        GetQuestLink = function(questID) return "|Hquest:" .. questID .. "|h[Quest]|h" end
        assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "emotes")
        assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "quests")
        assert(not mod.wheelBackground:IsShown() and not mod.wheelHighlight:IsShown(),
            "Wheel textures remained visible on the quest list")
        assert(mod.selected == 1, "Quest list did not open on its existing selection")
        OnStick("Right", 0, -1, 1)
        assert(mod.selected == 1 and mod.questObjectivesScroll:GetVerticalScroll() == 0,
            "Right stick changed the existing quest list")
        OnStick("Right", 0, 0, 0)
        assert(mod.display:IsShown() and #sent == 0, "Stick release sent a quest link")
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 2,
            "D-pad down did not keep moving quest selection")
        assert(mod:HandlePadButton("PADDUP") == false and mod.selected == 1,
            "D-pad up did not keep moving quest selection")
        assert(mod:HandlePadButton("PAD2") == false and not mod.display:IsShown())
    end)
    if mod.display and mod.display:IsShown() then mod.display:Hide() end
    addon:DisableModule("m_gamepad", true)
    C_QuestLog, GetQuestLink = oldQuestLog, oldGetQuestLink
    mod.db.presets, mod.db.emotes, mod.db.sendOnRelease = oldPresets, oldEmotes, oldSendOnRelease
    if mod.sendOnReleaseCheck then mod.sendOnReleaseCheck:SetChecked(oldSendOnRelease ~= false) end
    mod.db.enabled = savedDbEnabled
    if savedEnabled then
        if not mod.enabled then pcall(addon.EnableModule, addon, "m_gamepad", true) end
    elseif mod.enabled then
        pcall(addon.DisableModule, addon, "m_gamepad", true)
    end
    mod.activeGrid, mod.selected, mod.firstRow = savedActiveGrid, savedSelected, savedFirstRow
    mod.channel, mod.recipient = savedChannel, savedRecipient
    mod.channelChosen, mod.targetRecipient = savedChannelChosen, savedTargetRecipient
    inRaid, inGroup = savedInRaid, savedInGroup
    sent, performed = savedSent, savedPerformed
    if mod.RefreshSelection then pcall(mod.RefreshSelection, mod) end
    if not ok then error(err, 0) end
end

local ok, err = pcall(Run)
if ok then ok, err = pcall(RunCustomPresets) end
if ok then ok, err = pcall(RunEmoteGrid) end
if ok then ok, err = pcall(RunEditableEmotes) end
if ok then ok, err = pcall(RunQuestList) end
if ok then ok, err = pcall(RunTargetWhisper) end
if ok then ok, err = pcall(RunMessageEmotes) end
if ok then ok, err = pcall(RunResetQuickChat) end
if ok then ok, err = pcall(RunWheel) end
if saved.C_ChatInfo then
    saved.C_ChatInfo.SendChatMessage = savedSend
    saved.C_ChatInfo.PerformEmote = savedPerformEmote
end
C_ChatInfo = saved.C_ChatInfo
IsInRaid, IsInGroup = saved.IsInRaid, saved.IsInGroup
GetNumMacros, GetMacroInfo = saved.GetNumMacros, saved.GetMacroInfo
CreateMacro, PickupMacro = saved.CreateMacro, saved.PickupMacro
EditMacro = saved.EditMacro
InCombatLockdown = saved.InCombatLockdown
addon:DisableModule("m_gamepad", true)
if not ok then error(err, 0) end
