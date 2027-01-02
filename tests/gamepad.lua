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
    assert(slot >= 1 and slot <= 12, "Invalid wheel slot: " .. tostring(slot))
    local angle = (slot - 1) * 2 * math.pi / 12
    local x, y = math.sin(angle), math.cos(angle)
    FireStick("Right", x, y, math.sqrt(x * x + y * y))
end

local function SelectEntry(index)
    local page = math.floor((index - 1) / 12)
    local current = mod.firstRow or 0
    while current < page do
        assert(mod:HandlePadButton("PADRTRIGGER") == false, "RT must be handled")
        current = current + 1
    end
    while current > page do
        assert(mod:HandlePadButton("PADLTRIGGER") == false, "LT must be handled")
        current = current - 1
    end
    SelectSlot(((index - 1) % 12) + 1)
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
    assert(#mod.buttons == 12 and mod.selectedText == nil, "Wheel did not use 12 buttons without a preview")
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
    assert(#mod.db.presets == 29, "Expected 29 default messages, got " .. tostring(#mod.db.presets))
    assert(mod.previousPage:IsShown() and mod.nextPage:IsShown(),
        "Default message paging controls were not shown for 29 messages")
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
    mod:MoveSelection(0, 11)
    assert(mod.selected == 12)
    mod:MoveSelection(0, 1)
    assert(mod.selected == 12, "Selection moved past the bottom of the page")
    -- Horizontal D-pad input changes wheel pages and clears the old selection.
    mod:MoveSelection(1, 0)
    assert(mod.firstRow == 1 and mod.selected == nil, "Right page change did not clear selection")
    assert(mod.buttons[1]:GetText() == "Please wait a moment."
        and mod.buttons[12]:GetText() == "My kid is waking up")
    mod:MoveSelection(0, 1)
    assert(mod.selected == 13, "Moving down on page 2 did not select its first wedge")
    mod:MoveSelection(0, -1)
    assert(mod.selected == 13, "Selection moved past the top of page 2")
    mod:MoveSelection(0, 11)
    assert(mod.selected == 24, "Selection did not reach the bottom of page 2")
    mod:MoveSelection(0, 1)
    assert(mod.selected == 24, "Selection moved past the bottom of page 2")
    mod:MoveSelection(1, 0)
    assert(mod.firstRow == 2 and mod.selected == nil and mod.buttons[5]:GetText() == "Could I get a buff, please? :)",
        "Page 3 did not show the last default message")
    mod:MoveSelection(0, 1)
    mod:MoveSelection(1, 0)
    assert(mod.firstRow == 2 and mod.selected == 25, "Paging moved past the last page")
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

    ResetMacroMocks()
    local secondDrag = assert(_G.m_utilsBar8WheelDrag2, "Second Macro Wheel has no drag icon")
    secondDrag.scripts.OnDragStart(secondDrag)
    assert(created[1].name == "Macro Wheel 2" and created[1].body == "/click m_utilsBar8WheelOpen Wheel2 1",
        "The second wheel's macro opens another wheel")
    ResetMacroMocks({}, { { name = "Macro Wheel", icon = 1, body = "/click m_utilsBar8WheelOpen LeftButton 1" } })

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
            "No problem", "Haha :D", "My kid is waking up",
            "Follow me", "Incoming!", "Alliance!",
            "Horde!", "Could I get a buff, please? :)",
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

        -- Fifteen messages use two wheel pages; navigation clamps within each page.
        for i = 1, 15 do
            assert(mod:AddPreset(string.format("Preset %02d", i)) == true)
        end
        assert(#mod.db.presets == 15)
        mod:ToggleQuickChat()
        assert(mod.selected == nil, "Presets did not open with no selection")
        local grid = GridButtons()
        assert(#grid == 12, "Wheel did not show twelve messages on page 1: " .. #grid)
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
        assert(xs == 7, "Wheel must use seven distinct horizontal positions, got " .. xs)
        assert(ys == 7, "Wheel must use seven distinct vertical positions, got " .. ys)
        assert(HasLabel("Preset 01") and HasLabel("Preset 12") and not HasLabel("Preset 13"),
            "First wheel page did not show the first twelve messages")

        -- Fewer slots put the same messages on more pages.
        mod:SetChatWheelSlots(6)
        assert(#GridButtons() == 6 and HasLabel("Preset 06") and not HasLabel("Preset 07"))
        assert(mod.positionLabel:GetText() == "Page 1 / 3"
            and mod.wheelBackground.textureID:find("WheelBackground6", 1, true))
        for slot = 1, 6 do
            local angle = (slot - 1) * math.pi / 3
            FireStick("Right", math.sin(angle), math.cos(angle), 1)
            assert(mod.selected == slot, "Six-slot wheel selected " .. tostring(mod.selected) .. " for " .. slot)
            assert(math.abs(mod.wheelHighlight.rotation + angle) < 0.000001)
        end
        mod:MoveSelection(1, 0)
        mod:MoveSelection(1, 0)
        assert(mod.firstRow == 2 and #GridButtons() == 3 and HasLabel("Preset 15"))
        mod:SetChatWheelSlots(12)
        mod.db.chatWheelSlots = nil
        assert(mod.firstRow == 0 and #GridButtons() == 12)
        for value, slots in pairs({ [0] = 4, [7] = 8, [99] = 12, bad = 12 }) do
            assert(mod:NormalizeWheelSlots(value) == slots)
        end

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
        assert(HasLabel("Preset 13") and HasLabel("Preset 15") and not HasLabel("Preset 12"),
            "Second wheel page did not show the remaining messages")
        mod:MoveSelection(0, 1)
        assert(mod.selected == 13, "Moving down on page 2 landed on " .. tostring(mod.selected))
        mod:MoveSelection(0, 1)
        assert(mod.selected == 14)
        mod:MoveSelection(0, 1)
        assert(mod.selected == 15)
        mod:MoveSelection(0, 1)
        assert(mod.selected == 15, "Moving down past the last message changed selection")
        mod:MoveSelection(0, -1)
        assert(mod.selected == 14)
        mod:MoveSelection(0, -1)
        assert(mod.selected == 13)
        mod:MoveSelection(0, -1)
        assert(mod.selected == 13, "Moving up past the first message of page 2 changed selection")
        mod:MoveSelection(-1, 0)
        assert(mod.firstRow == 0 and mod.selected == nil, "Left page movement did not clear selection")
        assert(#GridButtons() == 12, "First wheel page did not retain all twelve messages")

        mod:ToggleQuickChat()
        assert(not mod.display:IsShown())
        mod:ToggleQuickChat()
        assert(mod.display:IsShown() and mod.selected == nil and mod.firstRow == 0,
            "Reopening did not clear selection and reset to the first page")
        sent = {}
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 1)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 2)
        assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 1 and mod.selected == nil)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 13)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 14)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 15)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 15,
            "D-pad down did not clamp at preset 15")
        assert(mod:HandlePadButton("PAD1") == false, "PAD1 must be handled")
        assert(#sent == 1, "PAD1 did not send the selected custom preset")
        assert(sent[1].message == "Preset 15", "PAD1 sent " .. tostring(sent[1].message))
        assert(sent[1].channel == "SAY" and sent[1].target == nil and sent[1].language == nil,
            "Custom preset send did not use SAY")
        assert(not mod.display:IsShown())

        -- More than twelve messages use page buttons and preserve click mapping.
        for i = 16, 17 do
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
        assert(#GridButtons() == 12 and mod.previousPage:IsShown() and mod.nextPage:IsShown())
        mod.nextPage.scripts.OnClick()
        assert(mod.firstRow == 1 and mod.selected == nil,
            "Next page did not move to page 2 and clear selection")
        assert(HasLabel("Preset 13") and HasLabel("Preset 17")
            and not HasLabel("Preset 12"),
            "Next page did not show the second wheel page")
        SelectSlot(5)
        assert(mod.selected == 17, "Selecting the last wedge on page 2 did not choose preset 17")
        assert(HighlightedLabel() == "Preset 17",
            "Selecting a wedge did not highlight the selected visible message")
        local visibleButton = FindVisibleButton("Preset 13")
        assert(visibleButton, "Preset 13 was not visible after paging")
        sent = {}
        visibleButton.scripts.OnClick(visibleButton)
        assert(#sent == 1, "Clicking a visible paged button did not send one message")
        assert(sent[1].message == "Preset 13",
            "Paged button click sent " .. tostring(sent[1].message))
        assert(sent[1].channel == "SAY" and sent[1].target == nil and sent[1].language == nil,
            "Paged button click did not use SAY")
        assert(not mod.display:IsShown(), "Paged button click did not close Quick Chat")

        mod:ToggleQuickChat()
        mod.nextPage.scripts.OnClick()
        SelectSlot(5)
        assert(mod.selected == 17 and HighlightedLabel() == "Preset 17")
        mod.previousPage.scripts.OnClick()
        assert(mod.firstRow == 0 and mod.selected == nil,
            "Previous page did not move to page 1 and clear selection")
        assert(HasLabel("Preset 01") and HasLabel("Preset 12")
            and not HasLabel("Preset 13") and not HasLabel("Preset 17"),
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
        assert(#mod.buttons == 12 and mod.buttons[1]:GetText() == "Wave"
            and mod.buttons[12]:GetText() == "Apologize" and mod.buttons[12]:IsShown())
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
            if i > 12 then
                assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 1)
            end
            local slot = ((i - 1) % 12) + 1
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
        for i = 1, 16 do mod.db.presets[i] = "Message " .. i end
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
        assert(mod.selected == 16, "Last wedge on page 2 did not select message 16")
        SelectSlot(5)
        assert(mod.selected == nil, "Empty wedge beyond the last message kept a selection")
        SelectSlot(4)
        assert(mod.selected == 16)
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
        assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 1,
            "Paging moved past the last emote page")
        assert(mod.buttons[5]:GetText() == "Custom 17" and mod.buttons[5]:IsShown()
            and not mod.buttons[6]:IsShown(), "Last emote page did not show Custom 13–17")
        SelectSlot(5)
        assert(mod.selected == 17 and mod.firstRow == 1 and mod.buttons[5]:GetText() == "Custom 17")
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

local function RunQuestMap()
    local names = { "C_QuestLog", "C_Timer", "InCombatLockdown", "QuestLogMicroButton", "QuestMapFrame", "QuestScrollFrame",
        "QuestObjectiveTracker", "C_SuperTrack" }
    local saved, focused = {}, {}
    for _, name in ipairs(names) do saved[name] = _G[name] end
    local combat, timers, printed = false, {}, {}
    local oldPrint = mod.Print
    local function Button(fields)
        local button = CreateFrame("Button", nil, UIParent)
        button.Click = function() end
        for key, value in pairs(fields or {}) do button[key] = value end
        return button
    end
    local function Press(key)
        mod.display.scripts.OnKeyDown(mod.display, key)
        assert(mod.display.propagateKeyboard == true, "The map key did not reach the binding")
        mod.questMapOpen.scripts.PreClick(mod.questMapOpen)
        mod.questMapOpen.scripts.PostClick(mod.questMapOpen)
    end
    local function OpenQuests()
        mod:ToggleQuickChat()
        mod:HandlePadButton("PADLSHOULDER")
        mod:HandlePadButton("PADLSHOULDER")
        mod:HandlePadButton("PADLSHOULDER")
        assert(mod.activeGrid == "quests")
    end
    InCombatLockdown = function() return combat end
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    local infos = { { isHeader = true, title = "Westfall", isCollapsed = true }, { questID = 11, title = "One" },
        { questID = 22, title = "Two" } }
    C_QuestLog = {
        GetNumQuestLogEntries = function() return #infos end,
        GetInfo = function(index) return infos[index] end,
        GetLogIndexForQuestID = function(id) return id == 11 and 2 or 3 end,
        GetQuestObjectives = function() return {} end,
        SetSelectedQuest = function() error("The game's quest log was changed from addon code") end,
    }
    C_QuestLog.AddQuestWatch = function() error("The game's quest tracker was changed from addon code") end
    C_SuperTrack = { SetSuperTrackedQuestID = function(id) focused[#focused + 1] = id end }
    local back, details = Button(), Button()
    details.BackFrame = { BackButton = back }
    details:Hide()
    QuestMapFrame = Button({ DetailsFrame = details })
    QuestMapFrame:Hide()
    QuestLogMicroButton = Button()
    local children = {}
    QuestScrollFrame = { Contents = { GetChildren = function() return (table.unpack or unpack)(children) end } }
    QuestObjectiveTracker = { usedBlocks = {} }
    local ok, err = pcall(function()
        assert(addon:EnableModule("m_gamepad", true))
        mod.Print = function(_, text) printed[#printed + 1] = text end
        mod.questMapButton.GetLeft = function() return 700 end
        mod.questMapButton.GetBottom = function() return 200 end
        OpenQuests()
        local open = mod.questMapOpen
        assert(open and open:IsShown() and open.parent == UIParent and mod.questMapButton:IsShown())
        assert(open.bindings.M.target == "m_utilsQuestMapOpen" and open.bindings.PADBACK, "Map keys were not bound")

        -- Other keys stay captured, and one press runs only clicks on the game's own buttons.
        mod.display.scripts.OnKeyDown(mod.display, "DOWN")
        assert(mod.display.propagateKeyboard == false and mod.selected == 2)
        Press("M")
        assert(open:GetAttribute("macrotext") == "/click QuestLogMicroButton" .. ("\n/click m_utilsQuestMapAim"):rep(3))
        assert(mod.questMapID == 22 and not mod.display:IsShown() and mod.display.propagateKeyboard == false)
        assert(next(open.bindings) == nil and not open:IsShown(), "The map keys stayed bound")
        assert(#focused == 1 and focused[1] == 22, "The quest was not selected on the map")

        -- An untracked quest on the log's first opening needs a second press, offered for a short time.
        QuestMapFrame:Show()
        timers[1]()
        assert(open.bindings.M and printed[1]:find("again to open Two", 1, true), "No second press was offered")
        local line, folded = Button({ questID = 22, info = {} }), Button({ questLogIndex = 1 })
        children = { folded }
        local aim = mod.questMapAim
        open.scripts.PreClick(open)
        assert(not open:GetAttribute("macrotext"):find("QuestLogMicroButton"), "An open quest log was toggled shut")
        aim.scripts.PreClick(aim)
        assert(aim:GetAttribute("clickbutton") == folded, "A folded zone was not opened first")
        children = { Button({ info = { isHeader = true, questLogIndex = 1 } }) }
        assert(mod:GetQuestMapTarget(22) == children[1], "A folded zone known only by its info was not found")
        -- Objective lines come first, share the quest's ID and are not buttons.
        local objective = CreateFrame("Frame", nil, UIParent)
        objective.questID, objective.Click = 22, false
        children = { objective, Button({ questID = 22 }), folded, line }
        aim.scripts.PreClick(aim)
        assert(aim:GetAttribute("clickbutton") == line)
        aim.scripts.PostClick(aim)
        assert(aim:GetAttribute("clickbutton") == nil)
        open.scripts.PostClick(open)
        assert(next(open.bindings) == nil and #timers == 2, "The second press was offered again")

        -- Another quest's page is left first; the tracker's own header goes straight there.
        details.questID = 11
        details:Show()
        assert(mod:GetQuestMapTarget(22) == back)
        local header = Button()
        QuestObjectiveTracker.usedBlocks.template = { [22] = { HeaderButton = header } }
        assert(mod:GetQuestMapTarget(22) == header)
        details.questID = 22
        local target, there = mod:GetQuestMapTarget(22)
        assert(target == nil and there == true)

        -- An unused second press expires.
        details:Hide()
        QuestObjectiveTracker.usedBlocks, children = {}, {}
        timers = {}
        OpenQuests()
        C_SuperTrack = nil -- not every client has it
        Press("M")
        timers[1]()
        assert(open.bindings.M)
        timers[2]()
        assert(next(open.bindings) == nil, "The second press never expired")

        -- Combat removes the keys first; Quick Chat itself keeps working.
        OpenQuests()
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "PLAYER_REGEN_DISABLED")
        assert(next(open.bindings) == nil and not open:IsShown())
        combat = true
        mod:RefreshSelection()
        mod.display.scripts.OnKeyDown(mod.display, "M")
        assert(mod.display.propagateKeyboard == false and printed[#printed]:find("outside combat", 1, true))
        assert(mod.questMapButton.preview:GetText() == "Not available in combat" and not open:IsShown())
        combat = false
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "PLAYER_REGEN_ENABLED")
        assert(open.bindings.M and open:IsShown(), "The map keys did not return after combat")
        mod:HandlePadButton("PADRSHOULDER")
        assert(next(open.bindings) == nil and not open:IsShown(), "The map keys stayed bound on another tab")
        mod.display:Hide()
    end)
    combat = false
    if mod.display and mod.display:IsShown() then mod.display:Hide() end
    addon:DisableModule("m_gamepad", true)
    mod.Print = oldPrint
    for _, name in ipairs(names) do _G[name] = saved[name] end
    mod.activeGrid = "messages"
    if not ok then error(err, 0) end
end

local function RunQuestList()
    local saved = {
        C_QuestLog = C_QuestLog, GetQuestLink = GetQuestLink, GetQuestDifficultyColor = GetQuestDifficultyColor,
        QuestDifficultyColors = QuestDifficultyColors, GetQuestLogQuestText = GetQuestLogQuestText,
        GetRealZoneText = GetRealZoneText,
    }
    local names = { "C_QuestLog", "GetQuestLink", "GetQuestDifficultyColor", "QuestDifficultyColors",
        "GetQuestLogQuestText", "GetRealZoneText" }
    local oldPresets, oldSort = mod.db.presets, mod.db.questSort
    local entries = {
        { isHeader = true, title = "Duskwood" },
        { questID = 101, title = "Night Watch", level = 24 },
        { isHeader = true, title = "Westfall", isCollapsed = true },
        { questID = 202, title = "Hidden quest", isHidden = true, level = 17 },
        { questID = 303, title = "Coast", level = 12 },
        { questID = 404, title = "No level", level = 0 },
    }
    local objectives = {
        [101] = { { text = "Warriors slain: 3/8", numFulfilled = 3, numRequired = 8, finished = false },
            { text = "Report to the captain", finished = false } },
        [303] = { { text = "Fins: 6/8", numFulfilled = 6, numRequired = 8, finished = false },
            { text = "Find the boat", finished = true } },
        [404] = { { text = "|cffff0000Badge|r: 1/1", numFulfilled = 1, numRequired = 1, finished = true } },
    }
    local links, requested = {}, {}
    for _, id in ipairs({ 101, 202, 303, 404, 606 }) do links[id] = "|Hquest:" .. id .. "|h[Quest]|h" end
    local function Update() mod._eventFrame.scripts.OnEvent(mod._eventFrame, "QUEST_LOG_UPDATE") end
    local function Order()
        local ids = {}
        for i, quest in ipairs(mod.quests) do ids[i] = quest.id end
        return table.concat(ids, " ")
    end
    local function Headers()
        local shown = {}
        for _, header in ipairs(mod.questHeaders) do
            if header:GetText() ~= "" then shown[#shown + 1] = header:GetText() end
        end
        return table.concat(shown, ", ")
    end
    local function OpenQuests()
        mod:ToggleQuickChat()
        mod:HandlePadButton("PADLSHOULDER")
        mod:HandlePadButton("PADLSHOULDER")
        mod:HandlePadButton("PADLSHOULDER")
        assert(mod.activeGrid == "quests" and mod.questPane:IsShown(), "Quest tab did not open")
    end
    C_QuestLog = {
        GetNumQuestLogEntries = function() return #entries end,
        GetInfo = function(index) return entries[index] end,
        GetQuestObjectives = function(questID) return objectives[questID] end,
        SetSelectedQuest = function() error("The game's own quest selection was changed") end,
    }
    GetQuestLink = function(questID) return links[questID] end
    GetQuestLogQuestText = function(index) return "Story of " .. entries[index].title, "Summary" end
    GetRealZoneText = function() return "Westfall" end
    QuestDifficultyColors = {
        impossible = { r = 1, g = 0, b = 0 }, difficult = { r = 1, g = 1, b = 0 }, standard = { r = 0, g = 1, b = 0 },
    }
    GetQuestDifficultyColor = function(level)
        return QuestDifficultyColors[level >= 23 and "impossible" or level >= 16 and "difficult" or "standard"]
    end
    local ok, err = pcall(function()
        mod.db.presets, mod.db.questSort = { "One", "Two", "Three" }, nil
        assert(addon:EnableModule("m_gamepad", true))
        inRaid, inGroup = false, false
        sent, performed = {}, {}
        OpenQuests()

        -- Zone: the current zone first, then by level, with quests of unknown level last.
        assert(Order() == "303 202 404 101" and Headers() == "Westfall, Duskwood", Order() .. " / " .. Headers())
        assert(mod.selected == 1 and mod.questButtons[2].questIndex == 1 and not mod.questButtons[1]:IsShown())
        assert(mod.questButtons[2]:GetText() == "|cff00ff00[12] Coast|r" and mod.questButtons[2].highlighted)
        assert(mod.questButtons[4]:GetText() == "No level", "Unknown quest level was shown or colored")
        assert(mod.questButtons[4].status:GetText():find("Ready") and not mod.questButtons[4].bar:IsShown())
        assert(mod.questButtons[2].bar:IsShown() and mod.questButtons[2].bar:GetWidth() > 40)
        assert(not mod.buttons[1]:IsShown() and not mod.previousPage:IsShown(), "Quest tab showed the wheel")
        assert(mod.questObjectivesText:GetText() == "[ ] Fins: 6/8\n[x] Find the boat")
        assert(mod.questText:GetText() == "Story of Coast", "Quest text did not use the quest's log index")
        assert(mod.questZone:GetText() == "Westfall")

        -- Left and Right change the sort, which is remembered.
        assert(mod:HandlePadButton("PADDRIGHT") == false and mod:GetQuestSort() == "Progress")
        assert(Order() == "404 303 101 202" and Headers() == "Ready to hand in, In progress, Not started", Headers())
        mod:HandleKeyboard("RIGHT")
        assert(mod.db.questSort == "Level" and Order() == "101 202 303 404")
        assert(Headers() == "Too hard, Right level, Easy, Unknown level", Headers())

        -- Distance: nearest first, in yards; other continents and quests without a place go last.
        local squared = { [101] = 90000, [202] = 4e6, [303] = 100, [404] = 2500 }
        C_QuestLog.GetDistanceSqToQuest = function(id) return squared[id], id ~= 303 end
        mod:HandlePadButton("PADDRIGHT")
        assert(mod:GetQuestSort() == "Distance" and Order() == "404 101 202 303", Order())
        assert(Headers() == "Within 250 yards, Within 1000 yards, Farther away, Distance unknown", Headers())
        assert(mod.questButtons[2].status:GetText() == "|cff7fe07f50 yd|r"
            and mod.questButtons[4].status:GetText() == "300 yd" and mod.questButtons[8].status:GetText() == "")
        assert(not mod.questButtons[4].bar:IsShown() and not mod.questButtons[4].track:IsShown())
        C_QuestLog.GetDistanceSqToQuest = function() error("unavailable") end
        mod:RefreshQuests(false)
        assert(Headers() == "Distance unknown" and Order() == "303 202 101 404", Order())
        C_QuestLog.GetDistanceSqToQuest = nil
        mod:HandlePadButton("PADDRIGHT")
        assert(mod:GetQuestSort() == "Zone", "Sorting did not wrap")
        assert(mod.questButtons[2].bar:IsShown(), "Progress did not return after sorting by distance")
        mod.questSortButtons.Level.scripts.OnClick()
        assert(mod:GetQuestSort() == "Level" and mod.questSortButtons.Level.highlighted
            and not mod.questSortButtons.Zone.highlighted)
        mod:SetQuestSort("Zone")

        -- Triggers and Page Up/Down jump between groups; Up/Down stops at the ends.
        mod:HandlePadButton("PADDDOWN")
        mod:HandlePadButton("PADRTRIGGER")
        assert(mod.quests[mod.selected].id == 101)
        mod:HandlePadButton("PADRTRIGGER")
        mod:HandlePadButton("PADDDOWN")
        assert(mod.selected == 4)
        mod:HandleKeyboard("PAGEUP")
        assert(mod.selected == 1)
        mod:HandleKeyboard("PAGEDOWN")
        assert(mod.selected == 4)
        mod:HandleKeyboard("PAGEUP")

        -- The right stick scrolls long text and never moves the selection or sends.
        mod.questText.GetStringHeight = function() return 900 end
        mod:RefreshSelection()
        FireStick("Right", 0, -1, 1)
        mod.questPane.scripts.OnUpdate(mod.questPane, 0.1)
        local scrolled = mod.questScroll:GetVerticalScroll()
        assert(scrolled > 0 and mod.selected == 1, "Right stick did not scroll the quest text")
        Update()
        assert(mod.questScroll:GetVerticalScroll() == scrolled, "A quest update lost the scroll position")
        FireStick("Right", 0, 0, 0)
        mod.questPane.scripts.OnUpdate(mod.questPane, 0.1)
        assert(mod.questScroll:GetVerticalScroll() == scrolled and #sent == 0, "Text scrolled after the stick was released")
        mod:HandlePadButton("PADDDOWN")
        assert(mod.questScroll:GetVerticalScroll() == 0, "Selecting another quest kept the scroll position")
        mod.questText.GetStringHeight = nil

        -- Missing objectives are requested once, and progress waits for them.
        assert(mod.quests[2].id == 202 and mod.questObjectivesText:GetText() == "Objectives unavailable.")
        C_QuestLog.RequestLoadQuestByID = function(questID) requested[#requested + 1] = questID end
        mod:RefreshSelection()
        mod:RefreshSelection()
        assert(#requested == 1 and requested[1] == 202 and mod.questObjectivesText:GetText() == "Loading objectives...")
        mod:HandlePadButton("PAD3")
        assert(#sent == 0 and mod.display:IsShown(), "Progress was sent before it was loaded")
        objectives[202] = { { text = "Items: 1/4", numFulfilled = 1, numRequired = 4, finished = false } }
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "QUEST_DATA_LOAD_RESULT", 202, true)
        assert(mod.questObjectivesText:GetText() == "[ ] Items: 1/4", "Loaded quest data was not shown")

        -- Updates keep the same quest selected, and never replace one that is gone.
        table.insert(entries, 4, { questID = 606, title = "Another", level = 5 })
        Update()
        assert(mod.quests[mod.selected].id == 202 and mod.selected == 3, "Quest update lost the selection")
        for i, entry in ipairs(entries) do if entry.questID == 202 then table.remove(entries, i); break end end
        Update()
        Update()
        assert(mod.selected == nil and mod.questNeedsSelection, "A removed quest was replaced by another")
        assert(mod.questObjectivesText:GetText() == "Quest changed. Select a quest." and not mod.questSendLink:IsShown())
        mod:HandlePadButton("PAD1")
        mod:HandlePadButton("PAD3")
        assert(#sent == 0 and mod.display:IsShown(), "Removed quest caused a send")
        mod:HandlePadButton("PADDDOWN")
        assert(mod.selected == 1 and mod.quests[1].id == 606)
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "QUEST_DATA_LOAD_RESULT", 606, false)
        assert(mod.questObjectivesText:GetText() == "Objectives unavailable.", mod.questObjectivesText:GetText())

        -- A missing link must never send a fallback or close the list.
        links[606] = nil
        mod:HandlePadButton("PAD1")
        assert(#sent == 0 and mod.display:IsShown(), "Missing link was sent or closed the list")

        -- A mouse click only selects; the buttons send.
        for _, button in ipairs(mod.questButtons) do
            if button.questIndex and mod.quests[button.questIndex].id == 303 then button.scripts.OnClick(button); break end
        end
        assert(mod.quests[mod.selected].id == 303 and #sent == 0 and mod.display:IsShown(), "Clicking a quest sent it")
        assert(mod.questSendProgress.preview:GetText() == "[Coast] Fins: 6/8, Find the boat: done")
        mod:RememberWhisper("Alice")
        for _ = 1, 3 do mod:HandlePadButton("PAD4") end
        mod.questSendProgress.scripts.OnClick(mod.questSendProgress)
        assert(#sent == 1 and sent[1].message == links[303] .. " Fins: 6/8, Find the boat: done"
            and sent[1].channel == "WHISPER" and sent[1].target == "Alice" and not mod.display:IsShown())

        sent = {}
        inGroup = true
        OpenQuests()
        mod:HandlePadButton("PADRSTICK")
        assert(#sent == 0, "The first quest has no link and was sent")
        mod:HandlePadButton("PADDDOWN")
        mod:HandlePadButton("PAD1")
        assert(#sent == 1 and sent[1].message == links[303] and sent[1].channel == "PARTY", "A did not send only the link")
        sent = {}
        OpenQuests()
        mod:SetQuestSort("Progress")
        mod:HandleKeyboard("X")
        assert(#sent == 1 and sent[1].message == links[404] .. " Ready to hand in")

        -- Long progress leaves out whole objectives, and escape codes never reach chat.
        local quest = { id = 303, title = "Coast" }
        objectives[303] = {}
        for i = 1, 9 do objectives[303][i] = { text = "|cffffffffObjective " .. i .. (" word"):rep(6) .. "|r: 0/1" } end
        local message = mod:GetQuestMessage(quest, true)
        assert(#message <= 255 and message:find("Objective 1", 1, true) and message:match(": 0/1$"), message)
        assert(not message:sub(#links[303] + 1):find("|", 1, true), "Escape codes were sent to chat")
        assert(#performed == 0)

        -- Party members: who has the quest, and their progress from the client's tooltip data.
        local party = { UnitExists = UnitExists, UnitName = UnitName, UnitGUID = UnitGUID, Enum = Enum,
            C_TooltipInfo = C_TooltipInfo }
        local partyOk, partyError = pcall(function()
            assert(mod:GetQuestPartyText(303) == "", "A party was shown while solo")
            local units = { party1 = "Anna", party2 = "Bo", party3 = "Cid" }
            UnitExists = function(unit) return units[unit] ~= nil end
            UnitName = function(unit) return units[unit] end
            UnitGUID = function(unit) return "guid-" .. unit end
            Enum = { TooltipDataLineType = { QuestPlayer = 1, QuestObjective = 2 } }
            local lines = {
                { type = 1, guid = "guid-party1", leftText = "Anna" },
                { type = 2, leftText = " - Fins: 3/8", numFulfilled = 3, numRequired = 8 },
                { type = 2, leftText = "Boat: 1/1", numFulfilled = 1, numRequired = 1 },
            }
            C_TooltipInfo = { GetQuestPartyProgress = function(id) return id == 303 and { lines = lines } or nil end }
            C_QuestLog.IsUnitOnQuest = function(unit, id) return id == 303 and unit ~= "party3" end
            OpenQuests()
            mod:SetQuestSort("Zone")
            local row
            for _, button in ipairs(mod.questButtons) do
                local quest = button.questIndex and mod.quests[button.questIndex]
                if quest and quest.id == 303 then row = button
                elseif quest then assert(button.party:GetText() == "", "A quest nobody shares shows a count") end
            end
            assert(row.party:GetText() == "2/3", row.party:GetText())
            row.scripts.OnClick(row)
            local expected = "|cffffd100Party|r\nAnna\n    Fins: 3/8\n    |cff7fe07fBoat: 1/1|r\nBo: Has this quest"
                .. "\nCid: |cff909090Does not have this quest|r"
            assert(mod.questPartyText:GetText() == expected, mod.questPartyText:GetText())
            lines[2].leftText = "Fins: 4/8"
            mod.questPane.scripts.OnUpdate(mod.questPane, 1)
            assert(mod.questPartyText:GetText():find("Fins: 4/8", 1, true), "Party progress did not update while open")
            units.party2, units.party3 = nil, nil
            mod._eventFrame.scripts.OnEvent(mod._eventFrame, "GROUP_ROSTER_UPDATE")
            assert(row.party:GetText() == "1/1" and not mod.questPartyText:GetText():find("Bo:", 1, true))
            C_TooltipInfo.GetQuestPartyProgress = function() error("unavailable") end
            mod:RefreshQuestParty()
            assert(mod.questPartyText:GetText():find("Anna: Has this quest", 1, true))
            mod.display:Hide()
        end)
        for _, name in ipairs({ "UnitExists", "UnitName", "UnitGUID", "Enum", "C_TooltipInfo" }) do _G[name] = party[name] end
        C_QuestLog.IsUnitOnQuest = nil
        assert(partyOk, partyError)

        -- Long lists scroll with the selection and with the mouse wheel.
        entries = {}
        for i = 1, 20 do entries[i] = { questID = 1000 + i, title = string.format("Quest %02d", i) } end
        sent = {}
        mod:SetQuestSort("Zone")
        OpenQuests()
        assert(#mod.quests == 20 and mod.questThumb:IsShown() and Headers() == "Other")
        for _ = 1, 19 do mod:HandlePadButton("PADDDOWN") end
        assert(mod.selected == 20 and mod.questButtons[15].questIndex == 20 and mod.questButtons[15].highlighted)
        mod.questList.scripts.OnMouseWheel(mod.questList, 1)
        assert(mod.questButtons[15].questIndex == 17 and mod.selected == 20)
        Update()
        assert(mod.questButtons[15].questIndex == 17, "A quest update undid mouse scrolling")
        for _ = 1, 19 do mod:HandlePadButton("PADDUP") end
        assert(mod.selected == 1 and Headers() == "Other", "The first group's heading stayed hidden")

        entries = {}
        Update()
        assert(#mod.quests == 0 and mod.selected == nil and mod.emptyLabel:IsShown())
        for _, button in ipairs({ "PAD1", "PAD3", "PADDDOWN", "PADRTRIGGER", "PADDRIGHT" }) do mod:HandlePadButton(button) end
        assert(#sent == 0 and mod.display:IsShown(), "Empty quest list sent or closed")
        GetQuestDifficultyColor, GetQuestLink, GetQuestLogQuestText = nil, nil, nil
        entries = { { questID = 707, title = "Bare client", level = 12 } }
        mod:RefreshQuests(false)
        assert(mod.questButtons[2]:GetText() == "[12] Bare client" and mod.questText:GetText() == "Quest text unavailable.")
        mod:HandlePadButton("PAD1")
        assert(#sent == 0 and mod.display:IsShown(), "Unavailable link API sent or closed")
        mod:HandlePadButton("PADLSHOULDER")
        assert(mod.activeGrid == "emotes" and not mod.questPane:IsShown(), "Quests stayed visible on the emote grid")
        mod:HandlePadButton("PADRSHOULDER")
        mod:HandlePadButton("PADRSHOULDER")
        assert(mod.activeGrid == "console", "R1 did not move from quests to console")
        mod:HandlePadButton("PADRSHOULDER")
        assert(mod.activeGrid == "chat" and mod.chatPane:IsShown(), "R1 did not move from console to chat")
        mod:HandlePadButton("PADRSHOULDER")
        assert(mod.activeGrid == "messages" and not mod.chatPane:IsShown(), "R1 did not wrap from chat to messages")
        mod:HandlePadButton("PAD2")
    end)
    if mod.display and mod.display:IsShown() then mod.display:Hide() end
    addon:DisableModule("m_gamepad", true)
    for _, name in ipairs(names) do _G[name] = saved[name] end
    mod.db.presets, mod.db.questSort = oldPresets, oldSort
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
        assert(mod:HandlePadButton("PADLSHOULDER") == false and mod.activeGrid == "chat")
        assert(mod:HandlePadButton("PADLSHOULDER") == false and mod.activeGrid == "console")
        assert(mod:HandlePadButton("PADLSHOULDER") == false and mod.activeGrid == "quests")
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
            CreateButton = function(_, label, callback) items[#items + 1] = { label = label, click = callback } end,
        }
        mod.emoteTokenDropdown.configMenu(mod.emoteTokenDropdown, root)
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
            and mod.emoteTokenDropdown.text == "No emote")
        mod:SetEmoteToken("OOM")
        assert(mod.emoteTokenDropdown.text == "OOM", "Dropdown selection text was not updated")
        mod:SetEmoteToken(nil)
        Choose("OOM")
        assert(mod.emoteTokenEdit:GetText() == "OOM" and mod.emoteTokenDropdown.text == "OOM")
        mod.presetEdit:SetText("Out of mana!")
        mod.savePresetButton.scripts.OnClick()
        assert(type(mod.db.presets[1]) == "table" and mod.db.presets[1].text == "Out of mana!"
            and mod.db.presets[1].emote == "OOM", "Message emote was not saved")
        assert(mod.editorButtons[1]:GetText() == "Out of mana!", "Message grid did not show saved text")
        mod.editorButtons[2].scripts.OnClick(mod.editorButtons[2])
        assert(mod.emoteTokenEdit:GetText() == "" and mod.emoteTokenDropdown.text == "No emote",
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
        "No problem", "Haha :D", "My kid is waking up",
        "Follow me", "Incoming!", "Alliance!",
        "Horde!", "Could I get a buff, please? :)",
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
        assert(mod.wheelBackground.textureID == "Interface\\AddOns\\m_utils\\Textures\\WheelBackground"
            and mod.wheelBackground.width == 440 and mod.wheelBackground:IsShown(),
            "Wheel background is missing")
        assert(mod.wheelHighlight.textureID == "Interface\\AddOns\\m_utils\\Textures\\WheelHighlight"
            and mod.wheelHighlight.width == 440 and mod.wheelHighlight.height == 440
            and not mod.wheelHighlight:IsShown(), "Selection marker is incorrect")
        for _, font in ipairs({ mod.wheelCenter, mod.wheelDetail, mod.gridLabel, mod.channelLabel,
            mod.hint, mod.emptyLabel, mod.positionLabel, mod.questTitle, mod.questObjectivesText, mod.questText }) do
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
        assert(blocker:IsShown() and mod.selected == 4,
            "Camera blocker did not wait for movement before blocking the right stick")
        blocker.scripts.OnGamePadStick(blocker, "Camera", 1, 0, 1)
        assert(not blocker:IsShown(), "Camera blocker remained active after the camera event")
        frame.scripts.OnUpdate(frame)
        OnStick("Right", 0, 1, 1)
        assert(blocker:IsShown(), "Right stick did not block camera movement")
        frame.scripts.OnUpdate(frame)
        assert(not blocker:IsShown(), "Camera blocker remained active after the frame")
        assert(#mod.buttons == 12, "Wheel must have 12 buttons, got " .. #mod.buttons)
        for i, button in ipairs(mod.buttons) do
            assert(button:IsShown(), "Wheel button " .. i .. " was hidden on a full page")
        end

        -- Twelve distinct, non-overlapping buttons arranged clockwise from the top.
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
            for j = 1, i - 1 do
                local other = mod.buttons[j]
                local ox, oy = other.point[4], other.point[5]
                assert(math.abs(x - ox) >= button.width or math.abs(y - oy) >= button.height,
                    "Wheel click targets " .. j .. " and " .. i .. " overlap")
            end
            if not top or y > top.y then top = { slot = i, x = x, y = y } end
            if not bottom or y < bottom.y then bottom = { slot = i, x = x, y = y } end
            if not right or x > right.x then right = { slot = i, x = x, y = y } end
            if not left or x < left.x then left = { slot = i, x = x, y = y } end
        end
        assert(top.slot == 1 and math.abs(top.x) < 0.001,
            "Wheel slot 1 must be at the top")
        assert(right.slot == 4 and right.x > 0, "Wheel slot 4 must be on the right")
        assert(bottom.slot == 7 and math.abs(bottom.x) < 0.001,
            "Wheel slot 7 must be at the bottom")
        assert(left.slot == 10 and left.x < 0, "Wheel slot 10 must be on the left")
        assert(top.y > right.y and right.y > bottom.y and top.y > left.y
            and left.y > bottom.y, "Wheel wedges are not arranged clockwise from the top")

        for slot = 1, 12 do
            local angle = (slot - 1) * 2 * math.pi / 12
            local x, y = math.sin(angle), math.cos(angle)
            OnStick("Right", x, y, math.sqrt(x * x + y * y))
            assert(mod.selected == slot,
                "Right stick wedge " .. slot .. " selected " .. tostring(mod.selected))
            assert(mod.buttons[slot].highlighted and mod.buttons[slot]:GetText() == "Wheel " .. slot,
                "Right stick wedge " .. slot .. " did not highlight its button")
            assert(mod.wheelHighlight:IsShown()
                and mod.wheelHighlight.point[2] == mod.wheelBackground
                and math.abs(mod.wheelHighlight.rotation + (slot - 1) * math.pi / 6) < 1e-6,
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
        assert(mod.selected == 4)
        OnStick("Left", 0, 1, 1)
        assert(mod.selected == 4, "Left stick changed the right stick selection")

        -- Right stick maps to wedges on later pages; triggers change pages.
        assert(mod:HandlePadButton("PADRTRIGGER") == false)
        assert(mod.firstRow == 1 and mod.selected == nil,
            "RT did not move to page 2 and clear selection")
        assert(mod.buttons[1]:GetText() == "Wheel 13" and mod.buttons[5]:GetText() == "Wheel 17")
        OnStick("Right", 0, 1, 1)
        assert(mod.selected == 13 and mod.buttons[1]:GetText() == "Wheel 13")
        assert(mod:HandlePadButton("PADRTRIGGER") == false)
        assert(mod.firstRow == 1 and mod.selected == 13, "RT moved past the last page")
        assert(mod.buttons[5]:GetText() == "Wheel 17" and not mod.buttons[6]:IsShown(),
            "Last page did not hide unused wheel slots")
        OnStick("Right", 0, -1, 1)
        assert(mod.selected == nil, "Wedge beyond the last entry selected an out-of-range item")
        assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 1
            and mod.selected == nil, "RT did not clamp at the last page")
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
        -- A stick already pushed as the wheel opens is ignored until it centers or moves to another wedge.
        sent = {}
        local getWedge = mod.GetStickWedge
        mod.GetStickWedge = function() return 1 end
        mod:ToggleQuickChat()
        OnStick("Right", 0, 1, 1)
        OnStick("Right", 0, 0, 0)
        assert(mod.display:IsShown() and #sent == 0, "Opening with a pushed stick sent a message")
        OnStick("Right", 0, 1, 1)
        OnStick("Right", 0, 0, 0)
        assert(not mod.display:IsShown() and #sent == 1, "Recentering did not arm the starting wedge")
        sent = {}
        mod:ToggleQuickChat()
        OnStick("Right", 0, 1, 1)
        OnStick("Right", 1, 0, 1)
        OnStick("Right", 0, 0, 0)
        assert(#sent == 1 and sent[1].message == "Wheel 4", "Moving off the starting wedge did not arm")
        mod.GetStickWedge = getWedge
        sent = {}
        mod:ToggleQuickChat()
        OnStick("Right", 0, 1, 1)
        mod:HandlePadButton("PADRTRIGGER")
        OnStick("Right", 0, 0, 0)
        assert(mod.display:IsShown() and #sent == 0, "Paging did not disarm release")
        mod:HandlePadButton("PADRTRIGGER")
        OnStick("Right", 0, -1, 1)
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

        -- On the quest list the right stick only scrolls text.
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
        assert(mod.selected == 1 and mod.questStick == -1,
            "Right stick changed the selected quest")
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

local function RunConsole()
    local oldSetView, oldZoomIn, oldZoomOut, oldSaveView = SetView, CameraZoomIn, CameraZoomOut, SaveView
    local oldMinimap = Minimap
    local oldPrint = mod.Print
    local savedGetModule = addon.GetModule
    local savedSendOnRelease = mod.db.sendOnRelease
    local savedEnabled, savedDbEnabled = mod.enabled, mod.db.enabled
    local savedActiveGrid, savedSelected, savedFirstRow = mod.activeGrid, mod.selected, mod.firstRow
    local savedChannel, savedRecipient, savedChannelChosen, savedTargetRecipient =
        mod.channel, mod.recipient, mod.channelChosen, mod.targetRecipient
    local savedStickSelection = mod.stickSelection
    local savedSent, savedPerformed = sent, performed
    local savedInRaid, savedInGroup = inRaid, inGroup

    local actions = {
        { fn = "SetView", arg = 1, label = "View 1" },
        { fn = "SetView", arg = 2, label = "View 2" },
        { fn = "SetView", arg = 3, label = "View 3" },
        { fn = "SetView", arg = 4, label = "View 4" },
        { fn = "SetView", arg = 5, label = "View 5" },
        { fn = "CameraZoomIn", arg = 5, label = "Zoom in" },
        { fn = "CameraZoomOut", arg = 5, label = "Zoom out" },
        { fn = "SaveView", arg = 2, label = "Save view 2" },
        { fn = "SaveView", arg = 3, label = "Save view 3" },
        { fn = "SaveView", arg = 4, label = "Save view 4" },
        { fn = "SaveView", arg = 5, label = "Save view 5" },
        { fn = "CameraZoomOut", arg = 50, label = "Camera max out" },
        { fn = "Minimap:SetZoom", arg = 0, label = "Minimap max out" },
        { fn = "StartActivitySession", label = "Start activity" },
        { fn = "EndActivitySession", label = "Stop activity" },
        { fn = "ToggleActivityPause", label = "Pause / resume" },
    }
    -- The group actions in front have their own test; hidden, they leave the wheel to the others.
    local savedHidden = mod.db.hiddenConsole
    mod.db.hiddenConsole = { readyCheck = true, roleCheck = true, pullCountdown = true, roll = true,
        resetInstances = true, leaveParty = true, toggleHidden = true }
    local calls, printed = {}, {}
    local activityCalls = {}
    local professions

    local function NewProfessions()
        local fake = { enabled = true, active = true, activitySession = nil, failMethod = nil }
        function fake:IsEnabled()
            return self.enabled == true
        end
        function fake:StartActivitySession(...)
            activityCalls[#activityCalls + 1] = {
                name = "StartActivitySession",
                receiver = self,
                extraArgs = select("#", ...),
            }
            if self.failMethod == "StartActivitySession" then
                error("Expected StartActivitySession failure")
            end
            self.activitySession = { paused = false }
        end
        function fake:EndActivitySession(...)
            activityCalls[#activityCalls + 1] = {
                name = "EndActivitySession",
                receiver = self,
                extraArgs = select("#", ...),
            }
            if self.failMethod == "EndActivitySession" then
                error("Expected EndActivitySession failure")
            end
            self.activitySession = nil
        end
        function fake:ToggleActivityPause(...)
            activityCalls[#activityCalls + 1] = {
                name = "ToggleActivityPause",
                receiver = self,
                extraArgs = select("#", ...),
            }
            if self.failMethod == "ToggleActivityPause" then
                error("Expected ToggleActivityPause failure")
            end
            if self.activitySession then
                self.activitySession.paused = not self.activitySession.paused
            end
        end
        return fake
    end

    professions = NewProfessions()

    local function ResetProfessions()
        professions = NewProfessions()
        activityCalls = {}
        calls = {}
        printed = {}
    end

    local function AssertActivityCall(expectedName, context)
        assert(#activityCalls == 1, context .. " invoked " .. #activityCalls .. " activity methods")
        local call = activityCalls[1]
        assert(call.name == expectedName, context .. " invoked " .. tostring(call.name)
            .. ", expected " .. expectedName)
        assert(call.receiver == professions, context .. " did not pass m_professions as self")
        assert(call.extraArgs == 0, context .. " passed " .. tostring(call.extraArgs)
            .. " extra arguments to " .. expectedName)
    end

    local function AssertActivityWarning(context, check)
        assert(#printed > 0, context .. " did not inform the user")
        local text = tostring(printed[#printed])
        assert(#text > 0, context .. " printed an empty warning")
        local lower = text:lower()
        assert(lower:find("activity", 1, true) or lower:find("session", 1, true)
            or lower:find("profession", 1, true),
            context .. " warning was not informative: " .. text)
        if check then
            assert(check(lower), context .. " warning was not informative: " .. text)
        end
    end

    local function RecordCamera(name)
        return function(argument)
            calls[#calls + 1] = { name = name, arg = argument }
        end
    end

    local function RecordMinimapSetZoom()
        local mock = {}
        mock.SetZoom = function(self, zoom)
            calls[#calls + 1] = { name = "Minimap:SetZoom", arg = zoom, receiver = self }
        end
        return mock
    end

    local function SetCameraMocks()
        for _, name in ipairs({ "SetView", "CameraZoomIn", "CameraZoomOut", "SaveView" }) do
            _G[name] = RecordCamera(name)
        end
        Minimap = RecordMinimapSetZoom()
    end

    local function AssertInformativeWarning(actionName, context)
        assert(#printed > 0, context .. " did not inform the user")
        local text = tostring(printed[#printed])
        local lower = text:lower()
        assert(#text > 0 and (lower:find("camera", 1, true)
            or lower:find("unavailable", 1, true) or lower:find("available", 1, true)
            or lower:find("missing", 1, true) or lower:find(actionName:lower(), 1, true)),
            context .. " warning was not informative: " .. text)
    end

    local function AssertConsoleLabel(slot, index)
        local action = actions[index]
        local actual = mod.buttons[slot]:GetText()
        assert(type(actual) == "string", "Console button " .. slot .. " has no label")
        if index >= 8 then
            assert(actual:lower() == action.label:lower(),
                "Console button " .. slot .. " label was " .. actual
                    .. ", expected " .. action.label)
        else
            assert(actual == action.label,
                "Console button " .. slot .. " label was " .. actual
                    .. ", expected " .. action.label)
        end
    end

    local function AssertGridLabel(active)
        local parts = {}
        for _, name in ipairs({ "Messages", "Emotes", "Quests", "Console", "Chat" }) do
            parts[#parts + 1] = name:lower() == active and ("[ " .. name .. " ]") or name
        end
        local expectedLabel = table.concat(parts, " | ")
        assert(mod.gridLabel:GetText() == expectedLabel,
            "Grid tab label was " .. tostring(mod.gridLabel:GetText())
                .. ", expected " .. expectedLabel)
    end

    local function SwitchToConsole()
        for _ = 1, 3 do
            assert(mod:HandlePadButton("PADRSHOULDER") == false, "R1 must be handled")
        end
        assert(mod.activeGrid == "console", "R1 did not reach the console grid")
    end

    local function OpenConsole()
        if mod.display:IsShown() then mod:ToggleQuickChat() end
        mod:ToggleQuickChat()
        assert(mod.display:IsShown(), "ToggleQuickChat did not open Quick Chat")
        SwitchToConsole()
    end

    local function ConfirmAction(method)
        if method == "mouse" then
            local slot = mod.selected - (mod.firstRow or 0) * 12
            local button = mod.buttons[slot]
            assert(button and button:IsShown(), "Selected console button is not visible")
            button.scripts.OnClick(button)
        elseif method == "R3" then
            assert(mod:HandlePadButton("PADRSTICK") == false, "R3 must be handled")
        else
            assert(mod:HandlePadButton("PAD1") == false, "PAD1 must be handled")
        end
    end

    SetCameraMocks()
    mod.Print = function(_, message) printed[#printed + 1] = message end
    addon.GetModule = function(self, name)
        if name == "m_professions" then return professions end
        return savedGetModule(self, name)
    end

    local ok, err = pcall(function()
        assert(addon:GetModule("m_professions") == professions,
            "Mock GetModule did not return the fake m_professions module")
        assert(addon:GetModule("m_gamepad") == mod,
            "Mock GetModule affected other module lookups")
        addon:DisableModule("m_gamepad", true)
        assert(addon:EnableModule("m_gamepad", true), "m_gamepad failed to enable for console test")
        inRaid, inGroup = false, false
        sent, performed = {}, {}
        mod.db.sendOnRelease = true

        -- Five grids in order: messages, emotes, quests, console, chat.
        mod:ToggleQuickChat()
        assert(mod.display:IsShown() and mod.activeGrid == "messages")
        AssertGridLabel("messages")
        assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "emotes")
        AssertGridLabel("emotes")
        assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "quests")
        AssertGridLabel("quests")
        assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "console")
        AssertGridLabel("console")
        assert(mod.selected == nil and mod.firstRow == 0, "Console grid did not open unselected")
        assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "chat")
        AssertGridLabel("chat")
        assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "messages")
        AssertGridLabel("messages")
        assert(mod:HandlePadButton("PADLSHOULDER") == false and mod.activeGrid == "chat")
        assert(mod:HandlePadButton("PADLSHOULDER") == false and mod.activeGrid == "console")
        AssertGridLabel("console")
        assert(mod:HandlePadButton("PADLSHOULDER") == false and mod.activeGrid == "quests")
        AssertGridLabel("quests")
        assert(mod:HandlePadButton("PADLSHOULDER") == false and mod.activeGrid == "emotes")
        AssertGridLabel("emotes")
        assert(mod:HandlePadButton("PADLSHOULDER") == false and mod.activeGrid == "messages")
        AssertGridLabel("messages")
        assert(#sent == 0 and #performed == 0, "Switching grids sent chat or performed an emote")
        mod:ToggleQuickChat()

        -- Channel choice is disabled on the console grid and preserved across switches.
        mod:ToggleQuickChat()
        mod.channel, mod.recipient, mod.channelChosen, mod.targetRecipient =
            "WHISPER", "Alice", true, false
        if mod.RefreshChannel then mod:RefreshChannel() end
        assert(mod.channelLabel:GetText() == "Whisper: Alice")
        assert(mod:HandlePadButton("PADLSHOULDER") == false and mod.activeGrid == "chat")
        assert(mod:HandlePadButton("PADLSHOULDER") == false and mod.activeGrid == "console")
        local consoleChannelLabel = mod.channelLabel:GetText()
        for _ = 1, 3 do
            assert(mod:HandlePadButton("PAD4") == false, "PAD4 must be handled on console")
            assert(mod.channel == "WHISPER" and mod.recipient == "Alice",
                "Y changed the chat destination on the console grid")
            assert(mod.channelLabel:GetText() == consoleChannelLabel,
                "Y changed the console channel label")
        end
        assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "chat")
        assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "messages",
            "R1 did not wrap from chat to messages")
        assert(mod.channel == "WHISPER" and mod.recipient == "Alice",
            "Switching from console changed the chat destination")
        assert(mod:HandlePadButton("PAD4") == false
            and not (mod.channel == "WHISPER" and mod.recipient == "Alice"),
            "Y did not resume channel cycling on the message grid")
        assert(#sent == 0 and #performed == 0, "Console grid channel checks sent chat")
        mod:ToggleQuickChat()
        mod.channelChosen, mod.targetRecipient = false, false

        -- Console uses wheel paging, D-pad and stick navigation with labels.
        mod:ToggleQuickChat()
        SwitchToConsole()
        assert(mod.selected == nil and mod.firstRow == 0)
        assert(mod.previousPage:IsShown() and mod.nextPage:IsShown(),
            "Console paging controls were not shown for 16 actions")
        for slot = 1, 12 do
            assert(mod.buttons[slot]:IsShown(), "Console page 1 wedge " .. slot .. " was hidden")
            AssertConsoleLabel(slot, slot)
        end
        mod:MoveSelection(0, 1)
        assert(mod.selected == 1, "Down from no selection did not select View 1")
        mod:MoveSelection(0, 1)
        assert(mod.selected == 2)
        mod:MoveSelection(0, -1)
        assert(mod.selected == 1)
        mod:MoveSelection(0, -1)
        assert(mod.selected == 1, "Selection moved past the first console action")
        mod:MoveSelection(0, 11)
        assert(mod.selected == 12)
        mod:MoveSelection(0, 1)
        assert(mod.selected == 12, "Selection moved past the first console page")
        mod:MoveSelection(1, 0)
        assert(mod.firstRow == 1 and mod.selected == nil,
            "Right page change did not clear console selection")
        for slot = 1, 4 do
            assert(mod.buttons[slot]:IsShown(), "Console page 2 action " .. slot .. " was hidden")
            AssertConsoleLabel(slot, 12 + slot)
        end
        mod:MoveSelection(0, 1)
        assert(mod.selected == 13)
        mod:MoveSelection(0, 8)
        assert(mod.selected == 16)
        mod:MoveSelection(0, 1)
        assert(mod.selected == 16, "Selection moved past Pause / resume")
        mod:MoveSelection(0, -1)
        assert(mod.selected == 15)
        mod:MoveSelection(0, -1)
        assert(mod.selected == 14)
        mod:MoveSelection(0, -1)
        assert(mod.selected == 13)
        mod:MoveSelection(0, -1)
        assert(mod.selected == 13, "Selection moved before the second console page")
        mod:MoveSelection(1, 0)
        assert(mod.firstRow == 1 and mod.selected == 13,
            "Clamped paging past the last console page changed the page or selection")
        mod:MoveSelection(-1, 0)
        assert(mod.firstRow == 0 and mod.selected == nil)
        mod:MoveSelection(-1, 0)
        assert(mod.firstRow == 0 and mod.selected == nil,
            "Paging moved before the first console page")

        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 1)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 2)
        assert(mod:HandlePadButton("PADDUP") == false and mod.selected == 1)
        assert(mod:HandlePadButton("PADDUP") == false and mod.selected == 1)
        assert(mod:HandlePadButton("PADDLEFT") == true and mod.selected == 1,
            "D-pad left should not be handled on the console grid")
        assert(mod:HandlePadButton("PADDRIGHT") == true and mod.selected == 1,
            "D-pad right should not be handled on the console grid")
        assert(mod:HandlePadButton("PADRTRIGGER") == false
            and mod.firstRow == 1 and mod.selected == nil)
        assert(mod:HandlePadButton("PADRTRIGGER") == false
            and mod.firstRow == 1 and mod.selected == nil,
            "RT did not clamp on the last console page")
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 13)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 14)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 15)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 16)
        assert(mod:HandlePadButton("PADLTRIGGER") == false
            and mod.firstRow == 0 and mod.selected == nil)
        assert(mod:HandlePadButton("PADLTRIGGER") == false
            and mod.firstRow == 0 and mod.selected == nil,
            "LT did not clamp on the first console page")
        SelectSlot(1)
        assert(mod.selected == 1)
        assert(mod:HandlePadButton("PADBACK") == true and mod.selected == 1,
            "Unhandled button was consumed on the console grid")

        -- Stick wedges map to all four console actions on page 2.
        assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 1)
        for slot = 1, 4 do
            SelectSlot(slot)
            assert(mod.selected == 12 + slot,
                "Stick slot " .. slot .. " on console page 2 selected "
                    .. tostring(mod.selected) .. ", expected " .. (12 + slot))
        end
        assert(mod.buttons[1]:GetText():lower() == actions[13].label:lower()
            and mod.buttons[2]:GetText():lower() == actions[14].label:lower()
            and mod.buttons[3]:GetText():lower() == actions[15].label:lower()
            and mod.buttons[4]:GetText():lower() == actions[16].label:lower(),
            "Console page 2 wedge mapping was wrong")
        assert(#sent == 0 and #performed == 0 and #calls == 0 and #activityCalls == 0,
            "Navigation executed a console action or sent chat")

        -- No selection means confirmation does nothing.
        OpenConsole()
        assert(mod.selected == nil)
        assert(mod:HandlePadButton("PAD1") == false)
        assert(mod:HandlePadButton("PADRSTICK") == false)
        assert(mod.display:IsShown() and #calls == 0 and #sent == 0 and #performed == 0,
            "Confirming with no console selection acted or closed the grid")
        mod:ToggleQuickChat()

        -- Every camera/minimap console action is invoked once with its fixed argument and closes.
        local confirmMethods = { "PAD1", "mouse", "PAD1", "R3", "PAD1", "R3", "PAD1",
            "PAD1", "mouse", "R3", "PAD1", "R3", "mouse" }
        for index = 1, 13 do
            local action = actions[index]
            calls = {}
            mod.db.sendOnRelease = true
            OpenConsole()
            SelectEntry(index)
            assert(mod.selected == index, "Console selection was " .. tostring(mod.selected))
            assert(mod.display:IsShown() and #calls == 0,
                "Selecting console action " .. index .. " executed it")
            ConfirmAction(confirmMethods[index])
            assert(#calls == 1 and calls[1].name == action.fn and calls[1].arg == action.arg,
                "Console action " .. index .. " (" .. action.label .. ") invoked "
                    .. tostring(calls[1] and calls[1].name) .. "("
                    .. tostring(calls[1] and calls[1].arg) .. ")")
            if action.fn == "Minimap:SetZoom" then
                assert(calls[1].receiver == Minimap,
                    "Console action " .. index .. " did not call SetZoom on Minimap")
            end
            assert(not mod.display:IsShown(), "Console action " .. index .. " did not close Quick Chat")
            assert(#sent == 0 and #performed == 0,
                "Console action " .. index .. " sent chat or performed an emote")
        end

        -- The new zoom actions execute via A, R3 and click, then close cleanly.
        for _, index in ipairs({ 12, 13 }) do
            local action = actions[index]
            for _, method in ipairs({ "PAD1", "R3", "mouse" }) do
                calls = {}
                mod.db.sendOnRelease = true
                OpenConsole()
                SelectEntry(index)
                assert(mod.selected == index and mod.display:IsShown() and #calls == 0,
                    "Selecting console action " .. index .. " before " .. method .. " acted early")
                ConfirmAction(method)
                assert(#calls == 1 and calls[1].name == action.fn and calls[1].arg == action.arg,
                    "Console action " .. index .. " via " .. method .. " invoked "
                        .. tostring(calls[1] and calls[1].name) .. "("
                        .. tostring(calls[1] and calls[1].arg) .. ")")
                if action.fn == "Minimap:SetZoom" then
                    assert(calls[1].receiver == Minimap,
                        "Console action " .. index .. " via " .. method
                            .. " did not call SetZoom on Minimap")
                end
                assert(not mod.display:IsShown(),
                    "Console action " .. index .. " via " .. method .. " did not close Quick Chat")
                assert(#sent == 0 and #performed == 0,
                    "Console action " .. index .. " via " .. method
                        .. " sent chat or performed an emote")
            end
        end

        -- Stick release executes non-save actions when enabled and closes.
        for _, index in ipairs({ 1, 2, 3, 4, 5, 6, 7, 12, 13 }) do
            local action = actions[index]
            calls = {}
            mod.db.sendOnRelease = true
            OpenConsole()
            SelectEntry(index)
            assert(mod.selected == index and mod.display:IsShown() and #calls == 0,
                "Selecting console action " .. index .. " before release acted early")
            assert(FireStick("Right", 0, 0, 0) == false, "Stick release must be handled")
            assert(#calls == 1 and calls[1].name == action.fn and calls[1].arg == action.arg,
                "Stick release did not execute console action " .. index)
            if action.fn == "Minimap:SetZoom" then
                assert(calls[1].receiver == Minimap,
                    "Stick release did not call SetZoom on Minimap for action " .. index)
            end
            assert(not mod.display:IsShown(), "Stick release did not close after action " .. index)
            assert(#sent == 0 and #performed == 0, "Stick release sent chat or performed an emote")
        end

        -- Stick release never runs SaveView; repeated neutral events keep it selected.
        for index = 8, 11 do
            local action = actions[index]
            calls = {}
            mod.db.sendOnRelease = true
            OpenConsole()
            SelectEntry(index)
            assert(mod.selected == index and mod.display:IsShown() and #calls == 0)
            for _ = 1, 3 do
                assert(FireStick("Right", 0, 0, 0) == false, "Stick release must be handled")
                assert(#calls == 0, "Stick release executed SaveView " .. action.arg)
                assert(mod.display:IsShown(), "SaveView release closed the console grid")
                assert(mod.selected == index,
                    "Neutral stick release cleared SaveView " .. action.arg .. " selection")
                assert(#sent == 0 and #performed == 0,
                    "SaveView release sent chat or performed an emote")
            end
            local confirm = index == 9 and "R3" or "PAD1"
            if index == 10 then confirm = "mouse" end
            ConfirmAction(confirm)
            assert(#calls == 1 and calls[1].name == "SaveView" and calls[1].arg == action.arg,
                "Explicit confirm did not save view " .. action.arg)
            assert(not mod.display:IsShown(), "Confirmed SaveView did not close Quick Chat")
        end

        -- Disabled send-on-release keeps selection after neutral events until confirmed.
        calls = {}
        mod.db.sendOnRelease = false
        OpenConsole()
        SelectEntry(1)
        assert(mod.selected == 1 and #calls == 0)
        for _ = 1, 3 do
            assert(FireStick("Right", 0, 0, 0) == false, "Neutral stick must be handled")
            assert(#calls == 0 and mod.display:IsShown() and mod.selected == 1,
                "Neutral stick with send-on-release disabled executed or cleared the action")
            assert(#sent == 0 and #performed == 0)
        end
        ConfirmAction("PAD1")
        assert(#calls == 1 and calls[1].name == "SetView" and calls[1].arg == 1,
            "Disabled release action did not execute on explicit confirm")
        assert(not mod.display:IsShown())

        -- SaveView selection also persists through neutral events when release is disabled.
        calls = {}
        mod.db.sendOnRelease = false
        OpenConsole()
        SelectEntry(8)
        assert(mod.selected == 8)
        for _ = 1, 2 do
            assert(FireStick("Right", 0, 0, 0) == false)
            assert(mod.selected == 8 and #calls == 0 and mod.display:IsShown(),
                "Disabled release changed SaveView selection")
        end
        ConfirmAction("PAD1")
        assert(#calls == 1 and calls[1].name == "SaveView" and calls[1].arg == 2)
        assert(not mod.display:IsShown())

        -- Missing camera functions inform the user, send no chat, and remain open.
        local missing = {
            { index = 1, name = "SetView" },
            { index = 6, name = "CameraZoomIn" },
            { index = 7, name = "CameraZoomOut" },
            { index = 8, name = "SaveView" },
            { index = 12, name = "CameraZoomOut" },
        }
        for _, case in ipairs(missing) do
            local original = _G[case.name]
            assert(type(original) == "function", "Camera mock " .. case.name .. " is missing")
            _G[case.name] = nil
            calls, printed = {}, {}
            mod.db.sendOnRelease = true
            OpenConsole()
            SelectEntry(case.index)
            local confirmed, result = pcall(function() return mod:HandlePadButton("PAD1") end)
            _G[case.name] = original
            assert(confirmed, "Missing " .. case.name .. " raised: " .. tostring(result))
            assert(result == false, "PAD1 was not handled when " .. case.name .. " was missing")
            assert(#calls == 0, "Missing " .. case.name .. " invoked another action")
            assert(#sent == 0 and #performed == 0,
                "Missing " .. case.name .. " sent chat or performed an emote")
            assert(mod.display:IsShown(), "Missing " .. case.name .. " closed Quick Chat")
            assert(mod.selected == case.index, "Missing " .. case.name .. " lost the selection")
            AssertInformativeWarning(case.name, "Missing " .. case.name)
            mod:ToggleQuickChat()
        end

        -- Missing Minimap, missing SetZoom and SetZoom errors report and stay open.
        local minimapFailureCases = {
            {
                context = "Missing Minimap",
                setup = function() Minimap = nil end,
            },
            {
                context = "Missing Minimap SetZoom",
                setup = function() Minimap = {} end,
            },
            {
                context = "Errored Minimap SetZoom",
                setup = function()
                    local attempts = 0
                    Minimap = {
                        SetZoom = function()
                            attempts = attempts + 1
                            error("Expected Minimap SetZoom failure")
                        end,
                    }
                    return function() return attempts end
                end,
            },
        }
        for _, case in ipairs(minimapFailureCases) do
            local originalMinimapMock = Minimap
            calls, printed = {}, {}
            mod.db.sendOnRelease = true
            OpenConsole()
            SelectEntry(13)
            assert(mod.selected == 13, case.context .. ": Minimap action was not selected")
            local attempts = case.setup()
            local confirmed, result = pcall(function() return mod:HandlePadButton("PAD1") end)
            Minimap = originalMinimapMock
            assert(confirmed, case.context .. " raised: " .. tostring(result))
            assert(result == false, case.context .. ": PAD1 was not handled")
            if attempts then
                assert(attempts() == 1, case.context .. " did not call SetZoom once")
            end
            assert(#calls == 0, case.context .. " invoked another camera or minimap action")
            assert(#sent == 0 and #performed == 0,
                case.context .. " sent chat or performed an emote")
            assert(mod.display:IsShown(), case.context .. " closed Quick Chat")
            assert(mod.selected == 13, case.context .. " lost the Minimap max out selection")
            AssertInformativeWarning("Minimap", case.context)
            mod:ToggleQuickChat()
        end

        -- Missing Minimap on stick release also reports and stays open.
        calls, printed = {}, {}
        local originalMinimapRelease = Minimap
        Minimap = nil
        mod.db.sendOnRelease = true
        OpenConsole()
        SelectEntry(13)
        local releasedMinimap, minimapReleaseResult =
            pcall(function() return FireStick("Right", 0, 0, 0) end)
        Minimap = originalMinimapRelease
        assert(releasedMinimap, "Missing Minimap release raised: " .. tostring(minimapReleaseResult))
        assert(minimapReleaseResult == false, "Stick release was not handled when Minimap was missing")
        assert(#calls == 0 and #sent == 0 and #performed == 0,
            "Missing Minimap release executed another action or sent chat")
        assert(mod.display:IsShown() and mod.selected == 13,
            "Missing Minimap release closed or cleared the console grid")
        AssertInformativeWarning("Minimap", "Missing Minimap release")
        mod:ToggleQuickChat()

        -- Missing function on stick release also stays open and reports.
        calls, printed = {}, {}
        local originalSetView = _G.SetView
        _G.SetView = nil
        mod.db.sendOnRelease = true
        OpenConsole()
        SelectEntry(1)
        local released, releaseResult = pcall(function() return FireStick("Right", 0, 0, 0) end)
        _G.SetView = originalSetView
        assert(released, "Missing SetView release raised: " .. tostring(releaseResult))
        assert(releaseResult == false, "Stick release was not handled when SetView was missing")
        assert(#calls == 0 and #sent == 0 and #performed == 0,
            "Missing SetView release executed or sent chat")
        assert(mod.display:IsShown() and mod.selected == 1,
            "Missing SetView release closed or cleared the console grid")
        AssertInformativeWarning("SetView", "Missing SetView release")
        ConfirmAction("PAD1")
        assert(#calls == 1 and calls[1].name == "SetView" and calls[1].arg == 1,
            "Console action did not recover after SetView returned")
        assert(not mod.display:IsShown())
        assert(#sent == 0 and #performed == 0, "Console actions sent chat or performed an emote")

        -- Activity actions call m_professions methods with self and no extra arguments.
        local activityActions = {
            {
                index = 14,
                label = "Start activity",
                method = "StartActivitySession",
                setup = function() professions.activitySession = nil end,
                verify = function(context)
                    assert(professions.activitySession and professions.activitySession.paused == false,
                        context .. " did not start a running activity session")
                end,
            },
            {
                index = 15,
                label = "Stop activity",
                method = "EndActivitySession",
                setup = function() professions.activitySession = { paused = false } end,
                verify = function(context)
                    assert(professions.activitySession == nil,
                        context .. " did not stop the activity session")
                end,
            },
            {
                index = 16,
                label = "Pause / resume",
                method = "ToggleActivityPause",
                setup = function() professions.activitySession = { paused = false } end,
                verify = function(context)
                    assert(professions.activitySession and professions.activitySession.paused == true,
                        context .. " did not pause the running activity session")
                end,
            },
        }

        -- All three activity actions execute via A, R3 and mouse click, then close.
        for _, action in ipairs(activityActions) do
            for _, method in ipairs({ "PAD1", "R3", "mouse" }) do
                ResetProfessions()
                action.setup()
                mod.db.sendOnRelease = true
                OpenConsole()
                SelectEntry(action.index)
                local context = action.label .. " via " .. method
                assert(mod.selected == action.index and mod.display:IsShown() and #activityCalls == 0,
                    "Selecting " .. context .. " acted early")
                ConfirmAction(method)
                AssertActivityCall(action.method, context)
                action.verify(context)
                assert(not mod.display:IsShown(), context .. " did not close Quick Chat")
                assert(#calls == 0, context .. " invoked a camera or minimap action")
                assert(#sent == 0 and #performed == 0, context .. " sent chat or performed an emote")
            end
        end

        -- Pause / resume toggles a paused session back to running.
        ResetProfessions()
        professions.activitySession = { paused = true }
        mod.db.sendOnRelease = true
        OpenConsole()
        SelectEntry(16)
        assert(mod.selected == 16 and mod.display:IsShown() and #activityCalls == 0)
        ConfirmAction("PAD1")
        AssertActivityCall("ToggleActivityPause", "Pause / resume from paused")
        assert(professions.activitySession and professions.activitySession.paused == false,
            "Pause / resume did not resume a paused activity session")
        assert(not mod.display:IsShown(), "Pause / resume from paused did not close Quick Chat")
        assert(#calls == 0 and #sent == 0 and #performed == 0,
            "Pause / resume from paused invoked another action or sent chat")

        -- Stick release executes all three activity actions when enabled and closes.
        for _, action in ipairs(activityActions) do
            ResetProfessions()
            action.setup()
            mod.db.sendOnRelease = true
            OpenConsole()
            SelectEntry(action.index)
            local context = "Stick release " .. action.label
            assert(mod.selected == action.index and mod.display:IsShown() and #activityCalls == 0,
                "Selecting " .. context .. " before release acted early")
            assert(FireStick("Right", 0, 0, 0) == false, "Stick release must be handled")
            AssertActivityCall(action.method, context)
            action.verify(context)
            assert(not mod.display:IsShown(), context .. " did not close Quick Chat")
            assert(#calls == 0 and #sent == 0 and #performed == 0,
                context .. " invoked another action or sent chat")
        end

        -- Disabled send-on-release keeps activity selection until explicit confirm.
        for _, action in ipairs(activityActions) do
            ResetProfessions()
            action.setup()
            mod.db.sendOnRelease = false
            OpenConsole()
            SelectEntry(action.index)
            local context = "Disabled release " .. action.label
            assert(mod.selected == action.index and mod.display:IsShown() and #activityCalls == 0)
            for _ = 1, 2 do
                assert(FireStick("Right", 0, 0, 0) == false, "Neutral stick must be handled")
                assert(#activityCalls == 0 and mod.display:IsShown() and mod.selected == action.index,
                    context .. " executed or cleared the action on neutral stick")
                assert(#calls == 0 and #sent == 0 and #performed == 0,
                    context .. " invoked another action or sent chat")
            end
            ConfirmAction("PAD1")
            AssertActivityCall(action.method, context)
            action.verify(context)
            assert(not mod.display:IsShown(), context .. " did not close on explicit confirm")
            assert(#calls == 0 and #sent == 0 and #performed == 0,
                context .. " invoked another action or sent chat")
        end

        -- Start with an existing running or paused session reports and stays open.
        for _, paused in ipairs({ false, true }) do
            ResetProfessions()
            professions.activitySession = { paused = paused }
            mod.db.sendOnRelease = true
            OpenConsole()
            SelectEntry(14)
            local context = "Start with existing " .. (paused and "paused" or "running") .. " session"
            assert(mod.selected == 14 and mod.display:IsShown() and #activityCalls == 0)
            local confirmed, result = pcall(function() return mod:HandlePadButton("PAD1") end)
            assert(confirmed, context .. " raised: " .. tostring(result))
            assert(result == false, context .. ": PAD1 was not handled")
            assert(#activityCalls == 0, context .. " invoked StartActivitySession")
            assert(professions.activitySession and professions.activitySession.paused == paused,
                context .. " changed the existing activity session")
            assert(mod.display:IsShown() and mod.selected == 14,
                context .. " closed or cleared the console grid")
            assert(#calls == 0 and #sent == 0 and #performed == 0,
                context .. " invoked another action or sent chat")
            AssertActivityWarning(context, function(lower)
                return lower:find("already", 1, true)
                    and (lower:find("running", 1, true) or lower:find("paused", 1, true))
            end)
            mod:ToggleQuickChat()
        end

        -- Stop and Pause / resume with no session report and stay open.
        for _, index in ipairs({ 15, 16 }) do
            ResetProfessions()
            professions.activitySession = nil
            mod.db.sendOnRelease = true
            OpenConsole()
            SelectEntry(index)
            local context = actions[index].label .. " with no session"
            assert(mod.selected == index and mod.display:IsShown() and #activityCalls == 0)
            local confirmed, result = pcall(function() return mod:HandlePadButton("PAD1") end)
            assert(confirmed, context .. " raised: " .. tostring(result))
            assert(result == false, context .. ": PAD1 was not handled")
            assert(#activityCalls == 0, context .. " invoked an activity method")
            assert(professions.activitySession == nil, context .. " created an activity session")
            assert(mod.display:IsShown() and mod.selected == index,
                context .. " closed or cleared the console grid")
            assert(#calls == 0 and #sent == 0 and #performed == 0,
                context .. " invoked another action or sent chat")
            AssertActivityWarning(context, function(lower)
                return lower:find("no", 1, true)
                    and (lower:find("activity", 1, true) or lower:find("session", 1, true))
            end)
            mod:ToggleQuickChat()
        end

        -- Module, method and method-error failures report and stay open.
        local activityFailures = {
            {
                context = "Missing m_professions module",
                setup = function() professions = nil end,
                warning = function(lower)
                    return lower:find("enable", 1, true) or lower:find("profession", 1, true)
                        or lower:find("missing", 1, true) or lower:find("unavailable", 1, true)
                end,
                expectCall = false,
            },
            {
                context = "Disabled m_professions module",
                setup = function() professions.enabled = false end,
                warning = function(lower)
                    return lower:find("enable", 1, true) or lower:find("disabled", 1, true)
                        or lower:find("profession", 1, true)
                end,
                expectCall = false,
            },
            {
                context = "Inactive m_professions module",
                setup = function() professions.active = false end,
                warning = function(lower)
                    return lower:find("enable", 1, true) or lower:find("inactive", 1, true)
                        or lower:find("profession", 1, true)
                end,
                expectCall = false,
            },
            {
                context = "Missing activity method",
                setup = function(method) professions[method] = nil end,
                warning = function(lower)
                    return lower:find("unavailable", 1, true) or lower:find("missing", 1, true)
                end,
                expectCall = false,
            },
            {
                context = "Errored activity method",
                setup = function(method) professions.failMethod = method end,
                warning = function(lower)
                    return lower:find("could not", 1, true) or lower:find("failed", 1, true)
                        or lower:find("error", 1, true) or lower:find("performed", 1, true)
                end,
                expectCall = true,
            },
        }
        for _, action in ipairs(activityActions) do
            for _, failure in ipairs(activityFailures) do
                ResetProfessions()
                action.setup()
                local beforeSession = professions.activitySession
                failure.setup(action.method)
                local context = failure.context .. " for " .. action.label
                mod.db.sendOnRelease = true
                OpenConsole()
                SelectEntry(action.index)
                assert(mod.selected == action.index and mod.display:IsShown() and #activityCalls == 0,
                    context .. ": selecting the action acted early")
                local confirmed, result = pcall(function() return mod:HandlePadButton("PAD1") end)
                assert(confirmed, context .. " raised: " .. tostring(result))
                assert(result == false, context .. ": PAD1 was not handled")
                if failure.expectCall then
                    AssertActivityCall(action.method, context)
                    assert(professions.activitySession == beforeSession,
                        context .. " changed the activity session after an error")
                    if beforeSession then
                        assert(beforeSession.paused == false,
                            context .. " changed the paused state after an error")
                    end
                else
                    assert(#activityCalls == 0, context .. " invoked an activity method")
                    if professions then
                        assert(professions.activitySession == beforeSession,
                            context .. " changed the activity session")
                    end
                end
                assert(mod.display:IsShown() and mod.selected == action.index,
                    context .. " closed or cleared the console grid")
                assert(#calls == 0 and #sent == 0 and #performed == 0,
                    context .. " invoked another action or sent chat")
                AssertActivityWarning(context, failure.warning)
                mod:ToggleQuickChat()
            end
        end

        -- Activity method errors on stick release also report and stay open.
        for _, action in ipairs(activityActions) do
            ResetProfessions()
            action.setup()
            professions.failMethod = action.method
            mod.db.sendOnRelease = true
            OpenConsole()
            SelectEntry(action.index)
            local context = "Stick release error for " .. action.label
            assert(mod.selected == action.index and mod.display:IsShown() and #activityCalls == 0)
            local released, releaseResult = pcall(function() return FireStick("Right", 0, 0, 0) end)
            assert(released, context .. " raised: " .. tostring(releaseResult))
            assert(releaseResult == false, context .. ": stick release was not handled")
            AssertActivityCall(action.method, context)
            assert(mod.display:IsShown() and mod.selected == action.index,
                context .. " closed or cleared the console grid")
            assert(#calls == 0 and #sent == 0 and #performed == 0,
                context .. " invoked another action or sent chat")
            AssertActivityWarning(context, activityFailures[5].warning)
            mod:ToggleQuickChat()
        end
    end)

    if mod.display and mod.display:IsShown() then mod.display:Hide() end
    addon.GetModule = savedGetModule
    addon:DisableModule("m_gamepad", true)
    SetView, CameraZoomIn, CameraZoomOut, SaveView = oldSetView, oldZoomIn, oldZoomOut, oldSaveView
    Minimap = oldMinimap
    mod.Print = oldPrint
    mod.db.hiddenConsole = savedHidden
    mod.db.sendOnRelease = savedSendOnRelease
    if mod.sendOnReleaseCheck then
        mod.sendOnReleaseCheck:SetChecked(savedSendOnRelease ~= false)
    end
    mod.db.enabled = savedDbEnabled
    if savedEnabled then
        if not mod.enabled then pcall(addon.EnableModule, addon, "m_gamepad", true) end
    elseif mod.enabled then
        pcall(addon.DisableModule, addon, "m_gamepad", true)
    end
    mod.activeGrid, mod.selected, mod.firstRow = savedActiveGrid, savedSelected, savedFirstRow
    mod.channel, mod.recipient = savedChannel, savedRecipient
    mod.channelChosen, mod.targetRecipient = savedChannelChosen, savedTargetRecipient
    mod.stickSelection = savedStickSelection
    inRaid, inGroup = savedInRaid, savedInGroup
    sent, performed = savedSent, savedPerformed
    if mod.RefreshSelection then pcall(mod.RefreshSelection, mod) end
    if mod.RefreshChannel then pcall(mod.RefreshChannel, mod) end
    if not ok then error(err, 0) end
end

local function RunVisibility()
    local function CloneMap(value)
        if type(value) ~= "table" then return value end
        local copy = {}
        for key, item in pairs(value) do
            if type(item) == "table" then
                local nested = {}
                for nestedKey, nestedValue in pairs(item) do nested[nestedKey] = nestedValue end
                copy[key] = nested
            else
                copy[key] = item
            end
        end
        return copy
    end
    local function SnapshotList(list)
        if type(list) ~= "table" then return nil end
        return CloneMap(list)
    end
    local function RestoreList(field, original, snapshot)
        if type(original) == "table" and snapshot then
            for i = #original, 1, -1 do original[i] = nil end
            for i = 1, #snapshot do original[i] = snapshot[i] end
            mod.db[field] = original
        else
            mod.db[field] = original
        end
    end
    local function RestoreMap(field, original, snapshot)
        if type(original) == "table" and snapshot then
            for key in pairs(original) do original[key] = nil end
            for key, value in pairs(snapshot) do original[key] = value end
        end
        mod.db[field] = original
    end

    local savedPresets, savedEmotes = mod.db.presets, mod.db.emotes
    local savedPresetsCopy, savedEmotesCopy = SnapshotList(savedPresets), SnapshotList(savedEmotes)
    local savedHiddenMessages, savedHiddenEmotes, savedHiddenConsole =
        mod.db.hiddenMessages, mod.db.hiddenEmotes, mod.db.hiddenConsole
    local savedHiddenMessagesCopy = CloneMap(savedHiddenMessages)
    local savedHiddenEmotesCopy = CloneMap(savedHiddenEmotes)
    local savedHiddenConsoleCopy = CloneMap(savedHiddenConsole)
    local savedEnabled, savedDbEnabled = mod.enabled, mod.db.enabled
    local savedSendOnRelease = mod.db.sendOnRelease
    local savedActiveGrid, savedSelected, savedFirstRow = mod.activeGrid, mod.selected, mod.firstRow
    local savedChannel, savedRecipient, savedChannelChosen, savedTargetRecipient =
        mod.channel, mod.recipient, mod.channelChosen, mod.targetRecipient
    local savedStickSelection = mod.stickSelection
    local savedEditorGrid, savedEditIndex = mod.editorGrid, mod.editIndex
    local savedEditorSelectionsRef = mod.editorSelections
    local savedEditorSelections = CloneMap(mod.editorSelections)
    local savedResetPending = mod.resetQuickChatPending
    local savedDisplayShown = mod.display and mod.display:IsShown() or false
    local savedStatus = mod.presetStatus and mod.presetStatus:GetText() or nil
    local savedPresetEditText = mod.presetEdit and mod.presetEdit:GetText() or nil
    local savedEmoteTokenEditText = mod.emoteTokenEdit and mod.emoteTokenEdit:GetText() or nil
    local savedEmoteTokenEditShown = mod.emoteTokenEdit and mod.emoteTokenEdit:IsShown() or false
    local savedEmoteTokenEditFocused = mod.emoteTokenEdit and mod.emoteTokenEdit.focused == true
    local savedDropdownDefault = mod.emoteTokenDropdown and mod.emoteTokenDropdown.text
    local savedShowOnWheelChecked = mod.showOnWheelCheck and mod.showOnWheelCheck:GetChecked()
    local savedResetButtonText = mod.resetQuickChatButton and mod.resetQuickChatButton:GetText()

    local oldSetView, oldZoomIn, oldZoomOut, oldSaveView = SetView, CameraZoomIn, CameraZoomOut, SaveView
    local oldMinimap = Minimap
    local oldPrint = mod.Print
    local savedGetModule = addon.GetModule
    local savedSent, savedPerformed = sent, performed
    local savedInRaid, savedInGroup = inRaid, inGroup

    local calls, activityCalls, printed = {}, {}, {}
    local professions

    local function NewProfessions()
        local fake = { enabled = true, active = true, activitySession = nil }
        function fake:IsEnabled() return self.enabled == true end
        function fake:StartActivitySession(...)
            activityCalls[#activityCalls + 1] = {
                name = "StartActivitySession", receiver = self, extraArgs = select("#", ...),
            }
            self.activitySession = { paused = false }
        end
        function fake:EndActivitySession(...)
            activityCalls[#activityCalls + 1] = {
                name = "EndActivitySession", receiver = self, extraArgs = select("#", ...),
            }
            self.activitySession = nil
        end
        function fake:ToggleActivityPause(...)
            activityCalls[#activityCalls + 1] = {
                name = "ToggleActivityPause", receiver = self, extraArgs = select("#", ...),
            }
            if self.activitySession then
                self.activitySession.paused = not self.activitySession.paused
            end
        end
        return fake
    end

    local function RecordCamera(name)
        return function(argument)
            calls[#calls + 1] = { name = name, arg = argument }
        end
    end
    local function SetCameraMocks()
        for _, name in ipairs({ "SetView", "CameraZoomIn", "CameraZoomOut", "SaveView" }) do
            _G[name] = RecordCamera(name)
        end
        Minimap = {
            SetZoom = function(self, zoom)
                calls[#calls + 1] = { name = "Minimap:SetZoom", arg = zoom, receiver = self }
            end,
        }
    end

    local consoleLabels = {
        "Ready check", "Role check", "Pull countdown", "Roll 1-100", "Reset instances", "Leave party", "Toggle hidden",
        "View 1", "View 2", "View 3", "View 4", "View 5",
        "Zoom in", "Zoom out", "Save view 2", "Save view 3", "Save view 4",
        "Save view 5", "Camera max out", "Minimap max out", "Start activity",
        "Stop activity", "Pause / resume",
    }
    local function MessageFixtures()
        return {
            "Message 01",
            "Message 02",
            { text = "Message 03", emote = "DANCE" },
            "Message 04",
            "Message 05",
            "Message 06",
            "Message 07",
            "Message 08",
            "Message 09",
            "Message 10",
            "Message 11",
        }
    end
    local function EmoteFixtures()
        local list = {}
        for i = 1, 10 do
            list[i] = { name = string.format("Emote %02d", i), token = string.format("TOKEN%02d", i) }
        end
        return list
    end
    local function InstallFixtures()
        mod.db.presets = MessageFixtures()
        mod.db.emotes = EmoteFixtures()
        mod.db.hiddenMessages, mod.db.hiddenEmotes, mod.db.hiddenConsole = nil, nil, nil
        mod:RefreshSelection()
        mod:RefreshPresetEditor()
    end
    local function EditorButtons()
        local buttons = {}
        for _, button in ipairs(mod.editorButtons or {}) do
            if button:IsShown() then
                assert(type(button.presetIndex) == "number",
                    "Shown editor button has no presetIndex")
                buttons[#buttons + 1] = button
            end
        end
        table.sort(buttons, function(a, b) return a.presetIndex < b.presetIndex end)
        return buttons
    end
    local function FindEditorButton(index)
        for _, button in ipairs(EditorButtons()) do
            if button.presetIndex == index then return button end
        end
    end
    local function ClickEditor(index, context)
        local button = assert(FindEditorButton(index),
            (context or "Editor") .. ": missing button " .. tostring(index))
        button.scripts.OnClick(button)
        assert(mod.editIndex == index, (context or "Editor") .. ": click selected "
            .. tostring(mod.editIndex) .. " instead of " .. tostring(index))
    end
    local function SetVisibilityCheckbox(visible, context)
        local check = assert(mod.showOnWheelCheck, "Show on wheel checkbox is missing")
        check:SetChecked(visible)
        check.scripts.OnClick(check)
        assert(check:GetChecked() == visible,
            (context or "Show on wheel") .. ": checkbox state did not match visibility")
    end
    local function SparseCount(hidden, context)
        if hidden == nil then return 0 end
        assert(type(hidden) == "table", (context or "Hidden flags") .. " is not a table")
        local count = 0
        for key, value in pairs(hidden) do
            assert(value == true, (context or "Hidden flags") .. " stored "
                .. tostring(value) .. " at " .. tostring(key))
            assert(type(key) == "number" or type(key) == "string",
                (context or "Hidden flags") .. " has an invalid key")
            count = count + 1
        end
        return count
    end
    local function OpenGrid(grid)
        if mod.display and mod.display:IsShown() then mod:ToggleQuickChat() end
        mod:ToggleQuickChat()
        assert(mod.display:IsShown(), "ToggleQuickChat did not open Quick Chat")
        for _ = 1, 4 do
            if mod.activeGrid == grid then break end
            assert(mod:HandlePadButton("PADRSHOULDER") == false, "R1 must be handled")
        end
        assert(mod.activeGrid == grid, "Could not reach the " .. grid .. " wheel")
    end
    local function WheelButtons()
        local buttons = {}
        for _, button in ipairs(mod.buttons or {}) do
            if button:IsShown() then buttons[#buttons + 1] = button end
        end
        return buttons
    end
    local function WheelLabels()
        local labels = {}
        for _, button in ipairs(WheelButtons()) do labels[#labels + 1] = button:GetText() end
        return labels
    end
    local function AssertWheelLabels(expected, context)
        local labels = WheelLabels()
        assert(#labels == #expected, context .. ": expected " .. #expected
            .. " wheel buttons, got " .. #labels)
        for i, label in ipairs(expected) do
            assert(labels[i] == label, context .. ": wheel slot " .. i .. " showed "
                .. tostring(labels[i]) .. ", expected " .. tostring(label))
        end
    end
    local function ChooseEmoteOption(label)
        local items = {}
        local root = {
            SetScrollMode = function() end,
            CreateButton = function(_, text, callback)
                items[#items + 1] = { label = text, click = callback }
            end,
        }
        mod.emoteTokenDropdown.configMenu(mod.emoteTokenDropdown, root)
        for _, item in ipairs(items) do
            if item.label == label then item.click(); return end
        end
        error("Missing emote dropdown option: " .. tostring(label))
    end
    local function AssertListEntries(list, expected, context)
        assert(type(list) == "table" and #list == #expected,
            context .. ": expected " .. #expected .. " entries, got "
                .. tostring(type(list) == "table" and #list or list))
        for i, want in ipairs(expected) do
            local actual = list[i]
            if type(want) == "table" then
                assert(type(actual) == "table" and actual.text == want.text
                    and actual.emote == want.emote,
                    context .. ": entry " .. i .. " was " .. tostring(actual))
            elseif type(want) == "string" then
                assert(actual == want, context .. ": entry " .. i .. " was "
                    .. tostring(actual))
            else
                assert(type(actual) == "table" and actual.name == want.name
                    and actual.token == want.token,
                    context .. ": entry " .. i .. " was " .. tostring(actual))
            end
        end
    end

    local ok, err = pcall(function()
        SetCameraMocks()
        mod.Print = function(_, message) printed[#printed + 1] = message end
        addon.GetModule = function(self, name)
            if name == "m_professions" then return professions end
            return savedGetModule(self, name)
        end
        if mod.display and mod.display:IsShown() then mod.display:Hide() end
        if mod.enabled then addon:DisableModule("m_gamepad", true) end
        assert(addon:EnableModule("m_gamepad", true), "m_gamepad failed to enable for visibility test")
        professions = NewProfessions()
        mod.db.sendOnRelease = true
        inRaid, inGroup = false, false
        sent, performed = {}, {}
        InstallFixtures()
        mod:SelectEditorGrid("messages")
        mod:RefreshPresetEditor()
        mod.presetStatus:SetText("")

        assert(mod.consoleEditorTab and mod.showOnWheelCheck,
            "Console tab or Show on wheel checkbox is missing")
        assert(_G.m_utilsQuickChatShowOnWheelText
            and _G.m_utilsQuickChatShowOnWheelText:GetText() == "Show on wheel",
            "Show on wheel checkbox label is missing")
        local tabs = {
            mod.messageEditorTab, mod.emoteEditorTab, mod.bar8EditorTab, mod.consoleEditorTab,
        }
        local tabLabels = { "Messages", "Emotes", "Macro Wheel", "Console" }
        local configPage = mod.consoleEditorTab.parent
        assert(configPage and configPage:GetWidth() > 0, "Quick Chat config page is missing")
        for i, tab in ipairs(tabs) do
            assert(tab and tab:IsShown(), "Quick Chat editor tab " .. i .. " was hidden")
            assert(tab:GetText() == tabLabels[i],
                "Quick Chat editor tab " .. i .. " label was " .. tostring(tab:GetText()))
            assert(tab.parent == configPage, "Quick Chat editor tab " .. i
                .. " was not placed on the module config page")
            local point = tab.point or {}
            assert(type(point[2]) == "number" and type(point[3]) == "number",
                "Quick Chat editor tab " .. i .. " has no layout position")
            if i > 1 then
                local previous = tabs[i - 1].point
                assert(previous[2] + tabs[i - 1].width <= point[2],
                    "Quick Chat editor tabs overlap")
                assert(previous[3] == point[3], "Quick Chat editor tabs are not aligned")
            end
            assert(point[2] + tab.width <= configPage:GetWidth(),
                "Quick Chat editor tab " .. i .. " extends past the config page")
        end
        local checkPoint = mod.showOnWheelCheck.point or {}
        assert(type(checkPoint[2]) == "number"
            and checkPoint[2] >= 0
            and checkPoint[2] + mod.showOnWheelCheck.width <= configPage:GetWidth(),
            "Show on wheel checkbox is outside the config page")
        assert(mod.showOnWheelCheck.parent == configPage,
            "Show on wheel checkbox is not on the module config page")

        assert(mod.editorGrid == "messages" and mod.messageEditorTab.highlighted
            and not mod.emoteEditorTab.highlighted and not mod.bar8EditorTab.highlighted
            and not mod.consoleEditorTab.highlighted, "Initial editor tab state is wrong")
        assert(mod.consoleEditorTab:IsShown() and mod.showOnWheelCheck:IsShown(),
            "Console tab or Show on wheel checkbox was hidden on Messages")
        mod.emoteEditorTab.scripts.OnClick(mod.emoteEditorTab)
        assert(mod.editorGrid == "emotes" and mod.emoteEditorTab.highlighted
            and not mod.messageEditorTab.highlighted and mod.consoleEditorTab:IsShown()
            and mod.showOnWheelCheck:IsShown(),
            "Selecting Emotes did not show its tab and visibility controls")
        mod.bar8EditorTab.scripts.OnClick(mod.bar8EditorTab)
        assert(mod.editorGrid == "actions" and mod.bar8EditorTab.highlighted
            and not mod.consoleEditorTab.highlighted and not mod.emoteEditorTab.highlighted,
            "Selecting Macro Wheel did not switch editor tabs")
        assert(mod.bar8Settings:IsShown(), "Macro Wheel settings were not shown")
        for _, widget in ipairs({ mod.showOnWheelCheck, mod.editorScroll,
            mod.presetPosition, mod.presetEdit, mod.emoteTokenLabel, mod.emotePrivacy,
            mod.emoteTokenDropdown, mod.emoteTokenEdit, mod.savePresetButton,
            mod.addPresetButton, mod.removePresetButton, mod.resetQuickChatButton }) do
            assert(not widget:IsShown(), "Macro Wheel grid left a Quick Chat editor widget shown")
        end
        mod.consoleEditorTab.scripts.OnClick(mod.consoleEditorTab)
        assert(mod.editorGrid == "console" and mod.consoleEditorTab.highlighted
            and not mod.messageEditorTab.highlighted and not mod.emoteEditorTab.highlighted
            and not mod.bar8EditorTab.highlighted and not mod.bar8Settings:IsShown(),
            "Selecting Console did not switch to the console editor")
        assert(mod.consoleEditorTab:IsShown() and mod.showOnWheelCheck:IsShown()
            and mod.editorScroll:IsShown() and mod.presetPosition:IsShown(),
            "Console editor controls were hidden")
        for _, widget in ipairs({ mod.presetEdit, mod.emoteTokenLabel, mod.emotePrivacy,
            mod.emoteTokenDropdown, mod.emoteTokenEdit, mod.savePresetButton,
            mod.addPresetButton, mod.removePresetButton, mod.resetQuickChatButton }) do
            assert(not widget:IsShown(), "Console editor showed an editable message/emote control")
        end
        local consoleEditorButtons = EditorButtons()
        assert(#consoleEditorButtons == 23, "Console editor listed " .. #consoleEditorButtons
            .. " actions instead of 23")
        for i, button in ipairs(consoleEditorButtons) do
            assert(button.presetIndex == i, "Console editor button order was wrong at " .. i)
            assert(button:GetText() == consoleLabels[i], "Console editor button " .. i
                .. " was " .. tostring(button:GetText()) .. ", expected " .. consoleLabels[i])
        end
        assert(mod.editIndex == 1, "Console editor did not start on the first action")
        assert(mod.presetPosition:GetText() == "Console action 1 / 23",
            "Console editor position label was " .. tostring(mod.presetPosition:GetText()))
        assert(mod.showOnWheelCheck:IsEnabled() and mod.showOnWheelCheck:GetChecked() == true,
            "Console action did not start enabled for the wheel")

        local savedGrid, savedIndex = mod.editorGrid, mod.editIndex
        mod:SelectEditorGrid("invalid")
        mod:SelectEditorGrid(nil)
        mod:SelectEditorGrid("quests")
        assert(mod.editorGrid == savedGrid and mod.editIndex == savedIndex,
            "Invalid SelectEditorGrid changed the editor state")
        assert(#EditorButtons() == 23, "Invalid SelectEditorGrid changed console editor buttons")

        -- Every fixed console action can be hidden and shown from the visibility-only tab.
        for i = 1, 23 do
            ClickEditor(i, "Console visibility")
            assert(mod.showOnWheelCheck:GetChecked() == true,
                "Console action " .. i .. " did not start visible")
            assert(#mod.db.presets == 11 and #mod.db.emotes == 10,
                "Selecting a console action changed message or emote data")
            SetVisibilityCheckbox(false, "Hide console action " .. i)
            assert(SparseCount(mod.db.hiddenConsole, "hiddenConsole") == 1,
                "Console hidden flag was not sparse after hiding action " .. i)
            assert(mod.editorButtons[i]:GetText() == consoleLabels[i] .. " (hidden)",
                "Hidden console action " .. i .. " did not show (hidden): "
                    .. tostring(mod.editorButtons[i]:GetText()))
            assert(mod:SetEntryVisible("console", i, false) == true
                and SparseCount(mod.db.hiddenConsole, "hiddenConsole") == 1,
                "Repeated console visibility call created a duplicate flag")
            SetVisibilityCheckbox(true, "Show console action " .. i)
            assert(SparseCount(mod.db.hiddenConsole, "hiddenConsole") == 0,
                "Showing console action " .. i .. " left a hidden flag")
            assert(mod.editorButtons[i]:GetText() == consoleLabels[i],
                "Shown console action " .. i .. " kept its hidden indicator")
        end
        assert(#mod.db.presets == 11 and #mod.db.emotes == 10
            and #sent == 0 and #performed == 0 and #calls == 0 and #activityCalls == 0,
            "Console visibility-only grid edited data or executed an action")
        mod.db.hiddenConsole = nil

        -- Messages and emotes toggle through the same checkbox without changing value shape.
        mod.messageEditorTab.scripts.OnClick(mod.messageEditorTab)
        local message3 = mod.db.presets[3]
        for i = 1, #mod.db.presets do
            ClickEditor(i, "Message visibility")
            local expectedText = i == 3 and "Message 03" or ("Message " .. string.format("%02d", i))
            assert(mod.presetEdit:GetText() == expectedText,
                "Message editor did not load text for entry " .. i)
            if i == 3 then
                assert(mod.emoteTokenEdit:GetText() == "DANCE",
                    "Message editor did not load its emote for entry 3")
            end
            assert(mod.showOnWheelCheck:GetChecked() == true,
                "Message " .. i .. " did not start visible")
            SetVisibilityCheckbox(false, "Hide message " .. i)
            assert(mod.db.hiddenMessages and mod.db.hiddenMessages[i] == true
                and SparseCount(mod.db.hiddenMessages, "hiddenMessages") == 1,
                "Message " .. i .. " was not hidden sparsely by index")
            assert(mod.editorButtons[i]:GetText() == expectedText .. " (hidden)",
                "Hidden message " .. i .. " label was "
                    .. tostring(mod.editorButtons[i]:GetText()))
            assert(mod.presetEdit:GetText() == expectedText,
                "Hiding message " .. i .. " cleared its editable text")
            assert(mod.db.presets[3] == message3 and message3.text == "Message 03"
                and message3.emote == "DANCE",
                "Hiding changed an existing message table or emote shape")
            local keyCount = 0
            for _ in pairs(message3) do keyCount = keyCount + 1 end
            assert(keyCount == 2, "Hiding added fields to the message value")
            SetVisibilityCheckbox(true, "Show message " .. i)
            assert(SparseCount(mod.db.hiddenMessages, "hiddenMessages") == 0
                and mod.db.hiddenMessages[i] == nil,
                "Showing message " .. i .. " did not clear its hidden flag")
            assert(mod.editorButtons[i]:GetText() == expectedText,
                "Shown message " .. i .. " kept its hidden indicator")
            assert(mod.db.presets[3] == message3,
                "Showing a message replaced its existing value table")
        end

        mod.emoteEditorTab.scripts.OnClick(mod.emoteEditorTab)
        local emote1 = mod.db.emotes[1]
        for i = 1, #mod.db.emotes do
            ClickEditor(i, "Emote visibility")
            local name = string.format("Emote %02d", i)
            local token = string.format("TOKEN%02d", i)
            assert(mod.presetEdit:GetText() == name and mod.emoteTokenEdit:GetText() == token,
                "Emote editor did not load entry " .. i)
            SetVisibilityCheckbox(false, "Hide emote " .. i)
            assert(mod.db.hiddenEmotes and mod.db.hiddenEmotes[i] == true
                and SparseCount(mod.db.hiddenEmotes, "hiddenEmotes") == 1,
                "Emote " .. i .. " was not hidden sparsely by index")
            assert(mod.editorButtons[i]:GetText() == name .. " (hidden)",
                "Hidden emote " .. i .. " label was "
                    .. tostring(mod.editorButtons[i]:GetText()))
            assert(mod.db.emotes[1] == emote1 and emote1.name == "Emote 01"
                and emote1.token == "TOKEN01",
                "Hiding changed an existing emote value shape")
            local keyCount = 0
            for _ in pairs(emote1) do keyCount = keyCount + 1 end
            assert(keyCount == 2, "Hiding added fields to the emote value")
            SetVisibilityCheckbox(true, "Show emote " .. i)
            assert(SparseCount(mod.db.hiddenEmotes, "hiddenEmotes") == 0
                and mod.db.hiddenEmotes[i] == nil,
                "Showing emote " .. i .. " did not clear its hidden flag")
            assert(mod.editorButtons[i]:GetText() == name,
                "Shown emote " .. i .. " kept its hidden indicator")
            assert(mod.db.emotes[1] == emote1,
                "Showing an emote replaced its existing value table")
        end

        -- Toggling visibility while editing preserves unsaved message/emote drafts and
        -- custom-token visibility until an explicit save or entry switch.
        mod.messageEditorTab.scripts.OnClick(mod.messageEditorTab)
        ClickEditor(1, "Message draft")
        mod.presetEdit:SetText("Draft no emote")
        mod:SetEmoteToken(nil)
        assert(not mod.emoteTokenEdit:IsShown()
            and mod.emoteTokenDropdown.text == "No emote",
            "Clearing the message emote did not hide the custom field")
        SetVisibilityCheckbox(false, "Message draft hide")
        assert(mod.db.hiddenMessages[1] == true, "Message draft was not hidden")
        assert(mod.presetEdit:GetText() == "Draft no emote",
            "Hiding a message discarded its unsaved text")
        assert(not mod.emoteTokenEdit:IsShown()
            and mod.emoteTokenDropdown.text == "No emote",
            "Hiding a message changed its no-emote selection")
        SetVisibilityCheckbox(true, "Message draft show")
        assert(mod.db.hiddenMessages[1] == nil
            and mod.presetEdit:GetText() == "Draft no emote"
            and not mod.emoteTokenEdit:IsShown()
            and mod.emoteTokenDropdown.text == "No emote",
            "Showing a message discarded its unsaved no-emote draft")
        assert(mod.db.presets[1] == "Message 01", "Visibility toggle saved a message draft")

        mod.presetEdit:SetText("Draft standard emote")
        mod:SetEmoteToken("DANCE")
        assert(not mod.emoteTokenEdit:IsShown() and mod.emoteTokenEdit:GetText() == "DANCE"
            and mod.emoteTokenDropdown.text == "DANCE",
            "Standard emote choice was not loaded")
        SetVisibilityCheckbox(false, "Standard emote hide")
        assert(mod.presetEdit:GetText() == "Draft standard emote"
            and not mod.emoteTokenEdit:IsShown()
            and mod.emoteTokenEdit:GetText() == "DANCE"
            and mod.emoteTokenDropdown.text == "DANCE",
            "Hiding a message discarded its unsaved standard emote")
        SetVisibilityCheckbox(true, "Standard emote show")
        assert(mod.presetEdit:GetText() == "Draft standard emote"
            and not mod.emoteTokenEdit:IsShown()
            and mod.emoteTokenEdit:GetText() == "DANCE"
            and mod.emoteTokenDropdown.text == "DANCE",
            "Showing a message discarded its unsaved standard emote")
        assert(mod.db.presets[1] == "Message 01", "Standard emote draft was saved unexpectedly")

        ChooseEmoteOption("Custom token...")
        assert(mod.emoteTokenEdit:IsShown() and mod.emoteTokenEdit:GetText() == "DANCE",
            "Custom token option did not reveal the custom field")
        mod.presetEdit:SetText("Draft custom emote")
        mod.emoteTokenEdit:SetText("/dance")
        mod.emoteTokenEdit.scripts.OnTextChanged(mod.emoteTokenEdit)
        assert(mod.emoteTokenDropdown.text == "/dance",
            "Custom emote text did not update the dropdown")
        SetVisibilityCheckbox(false, "Custom emote hide")
        assert(mod.db.hiddenMessages[1] == true
            and mod.presetEdit:GetText() == "Draft custom emote"
            and mod.emoteTokenEdit:IsShown()
            and mod.emoteTokenEdit:GetText() == "/dance"
            and mod.emoteTokenDropdown.text == "/dance",
            "Hiding a message discarded its unsaved custom emote draft")
        SetVisibilityCheckbox(true, "Custom emote show")
        assert(mod.db.hiddenMessages[1] == nil
            and mod.presetEdit:GetText() == "Draft custom emote"
            and mod.emoteTokenEdit:IsShown()
            and mod.emoteTokenEdit:GetText() == "/dance"
            and mod.emoteTokenDropdown.text == "/dance",
            "Showing a message discarded its unsaved custom emote draft")
        assert(mod.db.presets[1] == "Message 01", "Custom emote draft was saved unexpectedly")
        mod.savePresetButton.scripts.OnClick(mod.savePresetButton)
        assert(type(mod.db.presets[1]) == "table" and mod.db.presets[1].text == "Draft custom emote"
            and mod.db.presets[1].emote == "DANCE",
            "Explicit save did not persist the custom draft")
        assert(mod.db.hiddenMessages[1] == nil and mod.presetStatus:GetText() == "",
            "Explicit save did not clear the draft state cleanly")
        assert(not mod.emoteTokenEdit:IsShown(),
            "Explicit save kept the custom token field open")

        ClickEditor(4, "Draft switch start")
        mod.presetEdit:SetText("Unsaved switch draft")
        ChooseEmoteOption("Custom token...")
        mod.emoteTokenEdit:SetText("/wave")
        mod.emoteTokenEdit.scripts.OnTextChanged(mod.emoteTokenEdit)
        assert(mod.emoteTokenEdit:IsShown(), "Custom field did not open before switching")
        ClickEditor(5, "Draft switch away")
        assert(mod.presetEdit:GetText() == "Message 05" and not mod.emoteTokenEdit:IsShown()
            and mod.db.presets[4] == "Message 04",
            "Switching messages kept a draft or changed saved text")
        ClickEditor(4, "Draft switch back")
        assert(mod.presetEdit:GetText() == "Message 04" and not mod.emoteTokenEdit:IsShown()
            and mod.emoteTokenEdit:GetText() == "",
            "Returning to a message did not reload its saved value")

        mod.emoteEditorTab.scripts.OnClick(mod.emoteEditorTab)
        ClickEditor(1, "Emote draft")
        assert(not mod.emoteTokenEdit:IsShown() and mod.presetEdit:GetText() == "Emote 01"
            and mod.emoteTokenEdit:GetText() == "TOKEN01", "Emote editor did not load entry 1")
        mod.presetEdit:SetText("Unsaved emote name")
        ChooseEmoteOption("Custom token...")
        assert(mod.emoteTokenEdit:IsShown() and mod.emoteTokenEdit:GetText() == "TOKEN01",
            "Emote custom token field did not open")
        mod.emoteTokenEdit:SetText("/dance")
        mod.emoteTokenEdit.scripts.OnTextChanged(mod.emoteTokenEdit)
        SetVisibilityCheckbox(false, "Emote draft hide")
        assert(mod.db.hiddenEmotes[1] == true
            and mod.presetEdit:GetText() == "Unsaved emote name"
            and mod.emoteTokenEdit:IsShown()
            and mod.emoteTokenEdit:GetText() == "/dance"
            and mod.emoteTokenDropdown.text == "/dance",
            "Hiding an emote discarded its unsaved custom draft")
        SetVisibilityCheckbox(true, "Emote draft show")
        assert(mod.db.hiddenEmotes[1] == nil
            and mod.presetEdit:GetText() == "Unsaved emote name"
            and mod.emoteTokenEdit:IsShown()
            and mod.emoteTokenEdit:GetText() == "/dance"
            and mod.emoteTokenDropdown.text == "/dance",
            "Showing an emote discarded its unsaved custom draft")
        assert(mod.db.emotes[1].name == "Emote 01" and mod.db.emotes[1].token == "TOKEN01",
            "Visibility toggle saved an emote draft")
        mod.savePresetButton.scripts.OnClick(mod.savePresetButton)
        assert(mod.db.emotes[1].name == "Unsaved emote name"
            and mod.db.emotes[1].token == "DANCE" and mod.db.hiddenEmotes[1] == nil,
            "Explicit emote save did not persist the custom draft")
        assert(not mod.emoteTokenEdit:IsShown(),
            "Explicit emote save kept the custom token field open")

        ClickEditor(2, "Emote switch start")
        mod.presetEdit:SetText("Unsaved emote switch")
        ChooseEmoteOption("Custom token...")
        mod.emoteTokenEdit:SetText("/cheer")
        mod.emoteTokenEdit.scripts.OnTextChanged(mod.emoteTokenEdit)
        ClickEditor(3, "Emote switch away")
        assert(mod.presetEdit:GetText() == "Emote 03" and not mod.emoteTokenEdit:IsShown()
            and mod.db.emotes[2].name == "Emote 02",
            "Switching emotes kept a draft or changed saved data")
        ClickEditor(2, "Emote switch back")
        assert(mod.presetEdit:GetText() == "Emote 02"
            and mod.emoteTokenEdit:GetText() == "TOKEN02"
            and not mod.emoteTokenEdit:IsShown(),
            "Returning to an emote did not reload its saved values")
        assert(#sent == 0 and #performed == 0 and #calls == 0 and #activityCalls == 0,
            "Editor draft checks executed actions")

        -- Invalid visibility inputs fail without changing entries, flags, or editor selection.
        InstallFixtures()
        mod.messageEditorTab.scripts.OnClick(mod.messageEditorTab)
        mod:RefreshPresetEditor()
        local presetsRef, emotesRef = mod.db.presets, mod.db.emotes
        local message3Ref = presetsRef[3]
        local editIndexBeforeInvalid = mod.editIndex
        local invalidCalls = {
            { nil, 1, false }, { "bogus", 1, false }, { "quests", 1, false },
            { "actions", 1, false }, { 1, 1, false },
            { "messages", nil, false }, { "messages", "1", false },
            { "messages", 0, false }, { "messages", -1, false },
            { "messages", 1.5, false }, { "messages", #presetsRef + 1, false },
            { "emotes", 0, false }, { "emotes", #emotesRef + 1, false },
            { "console", 0, false }, { "console", 24, false },
            { "messages", 1, nil }, { "messages", 1, 0 }, { "messages", 1, "true" },
            { "messages", 1, {} }, { "emotes", 1, nil }, { "emotes", 1, 1 },
            { "console", 1, nil }, { "console", 1, "false" },
        }
        for i, case in ipairs(invalidCalls) do
            local result = mod:SetEntryVisible(case[1], case[2], case[3])
            assert(result == false, "Invalid SetEntryVisible case " .. i .. " returned "
                .. tostring(result))
            assert(mod.db.hiddenMessages == nil and mod.db.hiddenEmotes == nil
                and mod.db.hiddenConsole == nil,
                "Invalid SetEntryVisible case " .. i .. " created hidden flags")
            assert(mod.db.presets == presetsRef and mod.db.emotes == emotesRef
                and mod.editIndex == editIndexBeforeInvalid,
                "Invalid SetEntryVisible case " .. i .. " changed data or editor state")
        end
        assert(mod.db.presets[3] == message3Ref and message3Ref.text == "Message 03"
            and message3Ref.emote == "DANCE", "Invalid visibility calls changed entry shape")

        -- Valid visibility calls persist sparse true flags by index or stable console identity.
        assert(mod:SetEntryVisible("messages", 2, false) == true)
        assert(mod.db.hiddenMessages[2] == true
            and SparseCount(mod.db.hiddenMessages, "hiddenMessages") == 1,
            "Valid message hide did not persist index 2")
        assert(mod.db.presets[3] == message3Ref, "Hiding a message replaced entry 3")
        assert(mod:SetEntryVisible("messages", 2, nil) == false
            and mod.db.hiddenMessages[2] == true,
            "Invalid visible value cleared an existing hidden message")
        assert(mod:SetEntryVisible("messages", 1, "true") == false
            and SparseCount(mod.db.hiddenMessages, "hiddenMessages") == 1,
            "Invalid visible value added a message flag")
        assert(mod:SetEntryVisible("messages", 2, false) == true
            and SparseCount(mod.db.hiddenMessages, "hiddenMessages") == 1,
            "Repeated hide was not idempotent")
        assert(mod:SetEntryVisible("messages", 2, true) == true
            and mod.db.hiddenMessages[2] == nil
            and SparseCount(mod.db.hiddenMessages, "hiddenMessages") == 0,
            "Showing message 2 did not clear its hidden flag")

        assert(mod:SetEntryVisible("emotes", 3, false) == true
            and mod.db.hiddenEmotes[3] == true
            and SparseCount(mod.db.hiddenEmotes, "hiddenEmotes") == 1,
            "Valid emote hide did not persist index 3")
        assert(mod:SetEntryVisible("emotes", 3, true) == true
            and mod.db.hiddenEmotes[3] == nil
            and SparseCount(mod.db.hiddenEmotes, "hiddenEmotes") == 0,
            "Showing emote 3 did not clear its hidden flag")
        assert(mod:SetEntryVisible("console", 4, false) == true
            and SparseCount(mod.db.hiddenConsole, "hiddenConsole") == 1,
            "Valid console hide did not persist one stable flag")
        assert(mod:SetEntryVisible("console", 4, true) == true
            and SparseCount(mod.db.hiddenConsole, "hiddenConsole") == 0
            and next(mod.db.hiddenConsole) == nil,
            "Showing console action 4 did not clear its hidden flag")

        -- Hidden entries stay in settings with (hidden), remain editable, and keep flags.
        mod.messageEditorTab.scripts.OnClick(mod.messageEditorTab)
        ClickEditor(2, "Hidden edit message")
        SetVisibilityCheckbox(false, "Hidden edit message hide")
        assert(mod.editorButtons[2]:GetText() == "Message 02 (hidden)",
            "Hidden message lost its settings indicator")
        mod.presetEdit:SetText("Edited hidden message")
        mod.savePresetButton.scripts.OnClick(mod.savePresetButton)
        assert(mod.db.presets[2] == "Edited hidden message"
            and mod.db.hiddenMessages[2] == true
            and SparseCount(mod.db.hiddenMessages, "hiddenMessages") == 1,
            "Editing a hidden message changed its visibility flag")
        assert(mod.editorButtons[2]:GetText() == "Edited hidden message (hidden)"
            and mod.showOnWheelCheck:GetChecked() == false
            and mod.presetEdit:GetText() == "Edited hidden message",
            "Edited hidden message did not retain its indicator or editor state")

        mod.emoteEditorTab.scripts.OnClick(mod.emoteEditorTab)
        ClickEditor(2, "Hidden edit emote")
        SetVisibilityCheckbox(false, "Hidden edit emote hide")
        assert(mod.editorButtons[2]:GetText() == "Emote 02 (hidden)",
            "Hidden emote lost its settings indicator")
        mod.presetEdit:SetText("Edited hidden emote")
        ChooseEmoteOption("Custom token...")
        mod.emoteTokenEdit:SetText("/dance2")
        mod.emoteTokenEdit.scripts.OnTextChanged(mod.emoteTokenEdit)
        mod.savePresetButton.scripts.OnClick(mod.savePresetButton)
        assert(mod.db.emotes[2].name == "Edited hidden emote"
            and mod.db.emotes[2].token == "DANCE2"
            and mod.db.hiddenEmotes[2] == true
            and SparseCount(mod.db.hiddenEmotes, "hiddenEmotes") == 1,
            "Editing a hidden emote changed its visibility flag")
        assert(mod.editorButtons[2]:GetText() == "Edited hidden emote (hidden)"
            and mod.showOnWheelCheck:GetChecked() == false,
            "Edited hidden emote did not retain its indicator or checkbox state")

        -- Removing messages shifts hidden flags with the surviving entries.
        mod.db.presets = { "A", "B", "C", "D" }
        mod.db.hiddenMessages = nil
        mod.messageEditorTab.scripts.OnClick(mod.messageEditorTab)
        mod:RefreshPresetEditor()
        assert(mod:SetEntryVisible("messages", 2, false)
            and mod:SetEntryVisible("messages", 4, false))
        local messageHiddenRef = mod.db.hiddenMessages
        for _, index in ipairs({ 0, 5, 1.5 }) do
            assert(mod:RemovePreset(index) == false, "Invalid RemovePreset succeeded")
        end
        assert(mod:RemovePreset("1") == false and mod:RemovePreset(nil) == false
            and mod.db.presets[1] == "A" and mod.db.presets[4] == "D"
            and messageHiddenRef[2] == true and messageHiddenRef[4] == true
            and SparseCount(mod.db.hiddenMessages, "hiddenMessages") == 2,
            "Invalid message removal shifted hidden flags or entries")
        assert(mod:UpdatePreset(2, "B edited") == true
            and mod.db.hiddenMessages[2] == true
            and mod.db.presets[2] == "B edited",
            "Editing a hidden message through API cleared its flag")
        assert(mod:UpdatePreset(3, "C edited", "WAVE") == true
            and mod.db.presets[3].text == "C edited" and mod.db.presets[3].emote == "WAVE"
            and mod.db.hiddenMessages[3] == nil,
            "Editing a visible message corrupted visibility or value shape")
        assert(mod:RemovePreset(1) == true)
        assert(#mod.db.presets == 3 and mod.db.presets[1] == "B edited"
            and mod.db.presets[2].text == "C edited" and mod.db.presets[3] == "D")
        assert(mod.db.hiddenMessages[1] == true and mod.db.hiddenMessages[2] == nil
            and mod.db.hiddenMessages[3] == true and mod.db.hiddenMessages[4] == nil
            and SparseCount(mod.db.hiddenMessages, "hiddenMessages") == 2,
            "Removing message 1 did not shift hidden flags with entries")
        assert(mod.editorButtons[1]:GetText() == "B edited (hidden)"
            and mod.editorButtons[2]:GetText() == "C edited"
            and mod.editorButtons[3]:GetText() == "D (hidden)",
            "Message settings labels did not follow shifted hidden flags")
        assert(mod:RemovePreset(1) == true)
        assert(#mod.db.presets == 2 and mod.db.presets[1].text == "C edited"
            and mod.db.presets[2] == "D")
        assert(mod.db.hiddenMessages[1] == nil and mod.db.hiddenMessages[2] == true
            and SparseCount(mod.db.hiddenMessages, "hiddenMessages") == 1,
            "Removing a hidden message lost the surviving hidden flag")
        assert(mod:AddPreset("E") == true and #mod.db.presets == 3
            and mod.db.presets[3] == "E" and mod.db.hiddenMessages[2] == true
            and mod.db.hiddenMessages[3] == nil,
            "Adding a message inherited a hidden flag")
        mod:RefreshPresetEditor()
        ClickEditor(3, "Added message")
        assert(mod.showOnWheelCheck:GetChecked() == true
            and mod.editorButtons[3]:GetText() == "E",
            "New message was not enabled on the wheel")
        SetVisibilityCheckbox(false, "Hide added message E")
        assert(mod.db.hiddenMessages[3] == true)
        assert(mod:AddPreset("F") == true and #mod.db.presets == 4
            and mod.db.presets[4] == "F" and mod.db.hiddenMessages[3] == true
            and mod.db.hiddenMessages[4] == nil,
            "Message added after hiding the last entry inherited a flag")
        assert(mod.editIndex == 4 and mod.showOnWheelCheck:GetChecked() == true
            and mod.editorButtons[4]:GetText() == "F",
            "New message was not enabled after adding")

        -- Removing emotes shifts hidden flags with the surviving entries.
        mod.db.emotes = {
            { name = "EA", token = "A" }, { name = "EB", token = "B" },
            { name = "EC", token = "C" }, { name = "ED", token = "D" },
        }
        mod.db.hiddenEmotes = nil
        mod.emoteEditorTab.scripts.OnClick(mod.emoteEditorTab)
        mod:RefreshPresetEditor()
        assert(mod:SetEntryVisible("emotes", 2, false)
            and mod:SetEntryVisible("emotes", 4, false))
        local emoteHiddenRef = mod.db.hiddenEmotes
        for _, index in ipairs({ 0, 5, 1.5 }) do
            assert(mod:RemoveEmote(index) == false, "Invalid RemoveEmote succeeded")
        end
        assert(mod:RemoveEmote("1") == false and mod:RemoveEmote(nil) == false
            and mod.db.emotes[1].name == "EA" and mod.db.emotes[4].name == "ED"
            and emoteHiddenRef[2] == true and emoteHiddenRef[4] == true
            and SparseCount(mod.db.hiddenEmotes, "hiddenEmotes") == 2,
            "Invalid emote removal shifted hidden flags or entries")
        assert(mod:UpdateEmote(2, "EB edited", "CHEER") == true
            and mod.db.emotes[2].name == "EB edited" and mod.db.emotes[2].token == "CHEER"
            and mod.db.hiddenEmotes[2] == true,
            "Editing a hidden emote through API cleared its flag")
        assert(mod:RemoveEmote(1) == true)
        assert(#mod.db.emotes == 3 and mod.db.emotes[1].name == "EB edited"
            and mod.db.emotes[2].name == "EC" and mod.db.emotes[3].name == "ED")
        assert(mod.db.hiddenEmotes[1] == true and mod.db.hiddenEmotes[2] == nil
            and mod.db.hiddenEmotes[3] == true and mod.db.hiddenEmotes[4] == nil
            and SparseCount(mod.db.hiddenEmotes, "hiddenEmotes") == 2,
            "Removing emote 1 did not shift hidden flags with entries")
        assert(mod.editorButtons[1]:GetText() == "EB edited (hidden)"
            and mod.editorButtons[2]:GetText() == "EC"
            and mod.editorButtons[3]:GetText() == "ED (hidden)",
            "Emote settings labels did not follow shifted hidden flags")
        assert(mod:RemoveEmote(1) == true and #mod.db.emotes == 2
            and mod.db.emotes[1].name == "EC" and mod.db.emotes[2].name == "ED"
            and mod.db.hiddenEmotes[1] == nil and mod.db.hiddenEmotes[2] == true
            and SparseCount(mod.db.hiddenEmotes, "hiddenEmotes") == 1,
            "Removing a hidden emote lost the surviving hidden flag")
        assert(mod:AddEmote("EE", "E") == true and #mod.db.emotes == 3
            and mod.db.emotes[3].name == "EE" and mod.db.hiddenEmotes[2] == true
            and mod.db.hiddenEmotes[3] == nil,
            "Adding an emote inherited a hidden flag")
        mod:RefreshPresetEditor()
        ClickEditor(3, "Added emote")
        assert(mod.showOnWheelCheck:GetChecked() == true
            and mod.editorButtons[3]:GetText() == "EE",
            "New emote was not enabled on the wheel")
        SetVisibilityCheckbox(false, "Hide added emote EE")
        assert(mod.db.hiddenEmotes[3] == true)
        assert(mod:AddEmote("EF", "F") == true and #mod.db.emotes == 4
            and mod.db.emotes[4].name == "EF" and mod.db.hiddenEmotes[3] == true
            and mod.db.hiddenEmotes[4] == nil,
            "Emote added after hiding the last entry inherited a flag")
        assert(mod.editIndex == 4 and mod.showOnWheelCheck:GetChecked() == true
            and mod.editorButtons[4]:GetText() == "EF",
            "New emote was not enabled after adding")

        -- Hidden flags live in per-character settings and survive disable/enable.
        InstallFixtures()
        assert(mod:SetEntryVisible("messages", 2, false)
            and mod:SetEntryVisible("emotes", 3, false)
            and mod:SetEntryVisible("console", 5, false))
        local hiddenMessagesRef = mod.db.hiddenMessages
        local hiddenEmotesRef = mod.db.hiddenEmotes
        local hiddenConsoleRef = mod.db.hiddenConsole
        assert(m_utilsDB and m_utilsDB.modules and m_utilsDB.modules.m_gamepad == mod.db
            and m_utilsDB.modules.m_gamepad.hiddenMessages == hiddenMessagesRef
            and m_utilsDB.modules.m_gamepad.hiddenEmotes == hiddenEmotesRef
            and m_utilsDB.modules.m_gamepad.hiddenConsole == hiddenConsoleRef,
            "Visibility flags are not stored in per-character settings")
        assert(addon:DisableModule("m_gamepad", true),
            "m_gamepad failed to disable for visibility persistence")
        assert(not mod.enabled and mod.db.hiddenMessages == hiddenMessagesRef
            and mod.db.hiddenEmotes == hiddenEmotesRef
            and mod.db.hiddenConsole == hiddenConsoleRef,
            "Disabling dropped visibility flag storage")
        assert(addon:EnableModule("m_gamepad", true),
            "m_gamepad failed to re-enable for visibility persistence")
        assert(mod.db.hiddenMessages[2] == true and mod.db.hiddenEmotes[3] == true
            and SparseCount(mod.db.hiddenMessages, "hiddenMessages") == 1
            and SparseCount(mod.db.hiddenEmotes, "hiddenEmotes") == 1
            and SparseCount(mod.db.hiddenConsole, "hiddenConsole") == 1,
            "Hidden entries did not survive module disable/re-enable")
        mod.messageEditorTab.scripts.OnClick(mod.messageEditorTab)
        ClickEditor(2, "Persisted hidden message")
        assert(mod.showOnWheelCheck:GetChecked() == false
            and mod.editorButtons[2]:GetText() == "Message 02 (hidden)",
            "Persisted hidden message lost its unchecked visibility state")
        InstallFixtures()

        -- Message wheel packs only visible entries, pages them, and dispatches the
        -- underlying message and emote for each filtered index.
        assert(mod:SetEntryVisible("messages", 1, false)
            and mod:SetEntryVisible("messages", 4, false))
        local visibleMessages = {
            { text = "Message 02" },
            { text = "Message 03", emote = "DANCE" },
            { text = "Message 05" }, { text = "Message 06" }, { text = "Message 07" },
            { text = "Message 08" }, { text = "Message 09" }, { text = "Message 10" },
            { text = "Message 11" },
        }
        local expectedMessageLabels = {}
        for i, entry in ipairs(visibleMessages) do
            expectedMessageLabels[i] = entry.text .. (entry.emote and "" or "")
            expectedMessageLabels[i] = entry.text
        end
        OpenGrid("messages")
        assert(mod.selected == nil and mod.firstRow == 0, "Message wheel did not open unselected")
        assert(not mod.previousPage:IsShown() and not mod.nextPage:IsShown()
            and mod.positionLabel:GetText() == "",
            "Filtered message wheel paging controls were wrong")
        AssertWheelLabels({
            "Message 02", "Message 03", "Message 05", "Message 06",
            "Message 07", "Message 08", "Message 09", "Message 10", "Message 11",
        }, "Filtered message page 1")
        for _, label in ipairs(WheelLabels()) do
            assert(label ~= "Message 01" and label ~= "Message 04",
                "Hidden message appeared on the wheel")
        end
        assert(mod:HandlePadButton("PADRTRIGGER") == false
            and mod.firstRow == 0 and mod.selected == nil)
        for i, entry in ipairs(visibleMessages) do
            sent, performed = {}, {}
            OpenGrid("messages")
            SelectEntry(i)
            assert(mod.selected == i, "Filtered message selection " .. i .. " was "
                .. tostring(mod.selected))
            local slot = mod.selected - (mod.firstRow or 0) * 12
            assert(mod.buttons[slot]:GetText() == expectedMessageLabels[i],
                "Filtered message slot label mismatch at " .. i)
            assert(mod:HandlePadButton("PAD1") == false, "PAD1 was not handled")
            assert(#sent == 1 and sent[1].message == entry.text,
                "Filtered message " .. i .. " sent " .. tostring(sent[1] and sent[1].message))
            if entry.emote then
                assert(#performed == 1 and performed[1] == entry.emote,
                    "Filtered message " .. i .. " performed the wrong emote")
            else
                assert(#performed == 0, "Message " .. i .. " performed an unexpected emote")
            end
            assert(not mod.display:IsShown(), "Filtered message dispatch did not close the wheel")
        end

        -- Toggling Show on wheel while the wheel is open disarms stick and selection.
        sent, performed = {}, {}
        OpenGrid("messages")
        SelectSlot(1)
        assert(mod.selected == 1 and mod.stickSelection == 1
            and mod.buttons[1]:GetText() == "Message 02",
            "Filtered message wheel did not arm stick selection")
        mod.messageEditorTab.scripts.OnClick(mod.messageEditorTab)
        mod.editIndex, mod.editorGrid = 2, "messages"
        mod:RefreshPresetEditor(true)
        assert(mod.showOnWheelCheck:GetChecked() == true)
        SetVisibilityCheckbox(false, "Hide selected message while wheel open")
        assert(mod.selected == nil and mod.firstRow == 0 and mod.stickSelection == nil,
            "Hiding an entry while the wheel was open did not disarm selection")
        assert(mod.buttons[1]:GetText() == "Message 03",
            "Open message wheel did not refresh after visibility toggle")
        assert(FireStick("Right", 0, 0, 0) == false,
            "Disarmed stick release was not handled")
        assert(#sent == 0 and #performed == 0 and mod.display:IsShown(),
            "Disarmed stick release sent a filtered message")
        mod:ToggleQuickChat()

        -- Re-enabling entries restores the original wheel order.
        assert(mod:SetEntryVisible("messages", 1, true)
            and mod:SetEntryVisible("messages", 2, true)
            and mod:SetEntryVisible("messages", 4, true))
        assert(SparseCount(mod.db.hiddenMessages, "hiddenMessages") == 0)
        OpenGrid("messages")
        AssertWheelLabels({
            "Message 01", "Message 02", "Message 03", "Message 04",
            "Message 05", "Message 06", "Message 07", "Message 08",
            "Message 09", "Message 10", "Message 11",
        }, "Restored message page 1")
        mod:ToggleQuickChat()

        -- Emote wheel filters, pages, and dispatches all surviving tokens by filtered index.
        assert(mod:SetEntryVisible("emotes", 2, false))
        local visibleEmotes = {
            { name = "Emote 01", token = "TOKEN01" },
            { name = "Emote 03", token = "TOKEN03" },
            { name = "Emote 04", token = "TOKEN04" },
            { name = "Emote 05", token = "TOKEN05" },
            { name = "Emote 06", token = "TOKEN06" },
            { name = "Emote 07", token = "TOKEN07" },
            { name = "Emote 08", token = "TOKEN08" },
            { name = "Emote 09", token = "TOKEN09" },
            { name = "Emote 10", token = "TOKEN10" },
        }
        OpenGrid("emotes")
        assert(mod.selected == nil and mod.firstRow == 0
            and not mod.previousPage:IsShown() and not mod.nextPage:IsShown()
            and mod.positionLabel:GetText() == "",
            "Filtered emote wheel paging state was wrong")
        AssertWheelLabels({
            "Emote 01", "Emote 03", "Emote 04", "Emote 05",
            "Emote 06", "Emote 07", "Emote 08", "Emote 09", "Emote 10",
        }, "Filtered emote page 1")
        assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 0
            and mod.selected == nil)
        for i, emote in ipairs(visibleEmotes) do
            sent, performed = {}, {}
            OpenGrid("emotes")
            SelectEntry(i)
            assert(mod.selected == i, "Filtered emote selection " .. i .. " was "
                .. tostring(mod.selected))
            local slot = mod.selected - (mod.firstRow or 0) * 12
            assert(mod.buttons[slot]:GetText() == emote.name,
                "Filtered emote slot label mismatch at " .. i)
            assert(mod:HandlePadButton("PAD1") == false)
            assert(#performed == 1 and performed[1] == emote.token,
                "Filtered emote " .. i .. " performed " .. tostring(performed[1]))
            assert(#sent == 0, "Filtered emote dispatched a chat message")
            assert(not mod.display:IsShown(), "Filtered emote dispatch did not close the wheel")
        end

        -- Console wheel filters actions, preserving SaveView confirmation and activity behavior.
        sent, performed = {}, {}
        for _, index in ipairs({ 8, 13, 15, 19 }) do
            assert(mod:SetEntryVisible("console", index, false))
        end
        -- The group actions in front have their own test.
        for index = 1, 7 do assert(mod:SetEntryVisible("console", index, false)) end
        assert(SparseCount(mod.db.hiddenConsole, "hiddenConsole") == 11)
        local visibleConsole = {
            "View 2", "View 3", "View 4", "View 5", "Zoom out",
            "Save view 3", "Save view 4", "Save view 5", "Minimap max out",
            "Start activity", "Stop activity", "Pause / resume",
        }
        OpenGrid("console")
        assert(mod.selected == nil and mod.firstRow == 0
            and not mod.previousPage:IsShown() and not mod.nextPage:IsShown()
            and mod.positionLabel:GetText() == "",
            "Filtered console paging state was wrong")
        AssertWheelLabels({
            "View 2", "View 3", "View 4", "View 5",
            "Zoom out", "Save view 3", "Save view 4", "Save view 5",
            "Minimap max out", "Start activity", "Stop activity", "Pause / resume",
        }, "Filtered console page 1")
        for _, hiddenLabel in ipairs({ "View 1", "Zoom in", "Save view 2", "Camera max out" }) do
            for _, label in ipairs(WheelLabels()) do
                assert(label ~= hiddenLabel, "Hidden console action " .. hiddenLabel
                    .. " appeared on the wheel")
            end
        end
        assert(mod:HandlePadButton("PADRTRIGGER") == false and mod.firstRow == 0
            and mod.selected == nil)
        assert(#WheelButtons() == 12, "Filtered console wheel did not show all actions")

        calls = {}
        OpenGrid("console")
        SelectEntry(1)
        assert(mod.selected == 1 and mod.buttons[1]:GetText() == "View 2")
        assert(mod:HandlePadButton("PAD1") == false)
        assert(#calls == 1 and calls[1].name == "SetView" and calls[1].arg == 2
            and not mod.display:IsShown(),
            "Filtered console View 2 did not invoke SetView(2)")

        calls = {}
        OpenGrid("console")
        SelectEntry(5)
        assert(mod.selected == 5 and mod.buttons[5]:GetText() == "Zoom out")
        assert(FireStick("Right", 0, 0, 0) == false)
        assert(#calls == 1 and calls[1].name == "CameraZoomOut" and calls[1].arg == 5
            and not mod.display:IsShown(),
            "Filtered console stick release did not invoke Zoom out")

        calls = {}
        OpenGrid("console")
        SelectEntry(9)
        assert(mod.selected == 9 and mod.buttons[9]:GetText() == "Minimap max out")
        assert(mod:HandlePadButton("PAD1") == false)
        assert(#calls == 1 and calls[1].name == "Minimap:SetZoom" and calls[1].arg == 0
            and calls[1].receiver == Minimap and not mod.display:IsShown(),
            "Filtered console Minimap action did not invoke SetZoom on Minimap")

        calls = {}
        mod.db.sendOnRelease = true
        OpenGrid("console")
        SelectEntry(6)
        assert(mod.selected == 6
            and mod.buttons[6]:GetText() == "Save view 3",
            "Filtered Save view 3 did not occupy filtered slot 6")
        for _ = 1, 2 do
            assert(FireStick("Right", 0, 0, 0) == false,
                "SaveView release must be handled")
            assert(#calls == 0 and mod.display:IsShown() and mod.selected == 6,
                "SaveView release executed or cleared filtered selection")
        end
        assert(mod:HandlePadButton("PADRSTICK") == false)
        assert(#calls == 1 and calls[1].name == "SaveView" and calls[1].arg == 3
            and not mod.display:IsShown(),
            "Filtered Save view 3 confirmation did not invoke SaveView(3)")

        calls = {}
        OpenGrid("console")
        SelectEntry(8)
        assert(mod.selected == 8 and mod.buttons[8]:GetText() == "Save view 5")
        assert(FireStick("Right", 0, 0, 0) == false and #calls == 0
            and mod.display:IsShown() and mod.selected == 8,
            "Filtered SaveView release acted before confirmation")
        local saveSlot = mod.selected - mod.firstRow * 12
        mod.buttons[saveSlot].scripts.OnClick(mod.buttons[saveSlot])
        assert(#calls == 1 and calls[1].name == "SaveView" and calls[1].arg == 5
            and not mod.display:IsShown(),
            "Filtered Save view 5 click did not invoke SaveView(5)")

        calls, activityCalls = {}, {}
        professions.activitySession = nil
        OpenGrid("console")
        SelectEntry(10)
        assert(mod.selected == 10
            and mod.buttons[10]:GetText() == "Start activity",
            "Filtered Start activity did not occupy slot 10")
        assert(FireStick("Right", 0, 0, 0) == false)
        assert(#activityCalls == 1 and activityCalls[1].name == "StartActivitySession"
            and activityCalls[1].receiver == professions and activityCalls[1].extraArgs == 0
            and professions.activitySession and professions.activitySession.paused == false
            and not mod.display:IsShown(),
            "Filtered Start activity did not start on stick release")

        activityCalls = {}
        professions.activitySession = { paused = true }
        OpenGrid("console")
        SelectEntry(11)
        assert(mod.selected == 11
            and mod.buttons[11]:GetText() == "Stop activity",
            "Filtered Stop activity did not occupy slot 11")
        assert(mod:HandlePadButton("PAD1") == false)
        assert(#activityCalls == 1 and activityCalls[1].name == "EndActivitySession"
            and activityCalls[1].receiver == professions and activityCalls[1].extraArgs == 0
            and professions.activitySession == nil and not mod.display:IsShown(),
            "Filtered Stop activity did not stop on A")

        activityCalls = {}
        professions.activitySession = { paused = false }
        OpenGrid("console")
        SelectEntry(12)
        assert(mod.selected == 12
            and mod.buttons[12]:GetText() == "Pause / resume",
            "Filtered Pause / resume did not occupy slot 12")
        mod.buttons[12].scripts.OnClick(mod.buttons[12])
        assert(#activityCalls == 1 and activityCalls[1].name == "ToggleActivityPause"
            and activityCalls[1].receiver == professions and activityCalls[1].extraArgs == 0
            and professions.activitySession.paused == true and not mod.display:IsShown(),
            "Filtered Pause / resume did not toggle on click")
        assert(#sent == 0 and #performed == 0 and #calls == 0,
            "Filtered console activity controls invoked another action or sent chat")

        -- Empty filtered grids show the empty state and execute nothing.
        InstallFixtures()
        for i = 1, #mod.db.presets do
            assert(mod:SetEntryVisible("messages", i, false))
        end
        assert(SparseCount(mod.db.hiddenMessages, "hiddenMessages") == #mod.db.presets)
        sent, performed, calls, activityCalls = {}, {}, {}, {}
        OpenGrid("messages")
        assert(#WheelButtons() == 0 and mod.selected == nil
            and mod.emptyLabel:IsShown()
            and mod.emptyLabel:GetText() == "No messages enabled. Check m_gamepad settings.",
            "All-hidden message wheel did not show its empty state")
        assert(not mod.previousPage:IsShown() and not mod.nextPage:IsShown())
        mod:MoveSelection(0, 1)
        assert(mod.selected == nil, "Empty message wheel selected an entry")
        assert(mod:HandlePadButton("PAD1") == false
            and mod:HandlePadButton("PADRSTICK") == false)
        assert(#sent == 0 and #performed == 0 and mod.display:IsShown(),
            "Empty message wheel sent a message or closed")

        for i = 1, #mod.db.emotes do
            assert(mod:SetEntryVisible("emotes", i, false))
        end
        assert(SparseCount(mod.db.hiddenEmotes, "hiddenEmotes") == #mod.db.emotes)
        OpenGrid("emotes")
        assert(#WheelButtons() == 0 and mod.selected == nil
            and mod.emptyLabel:IsShown()
            and mod.emptyLabel:GetText() == "No emotes enabled. Check m_gamepad settings.",
            "All-hidden emote wheel did not show its empty state")
        assert(mod:HandlePadButton("PAD1") == false
            and mod:HandlePadButton("PADRSTICK") == false)
        assert(#sent == 0 and #performed == 0 and mod.display:IsShown(),
            "Empty emote wheel performed an emote or closed")

        InstallFixtures()
        for i = 1, 23 do
            assert(mod:SetEntryVisible("console", i, false))
        end
        assert(SparseCount(mod.db.hiddenConsole, "hiddenConsole") == 23)
        calls, activityCalls, sent, performed = {}, {}, {}, {}
        OpenGrid("console")
        assert(#WheelButtons() == 0 and mod.selected == nil
            and mod.emptyLabel:IsShown()
            and mod.emptyLabel:GetText()
                == "No Console actions enabled. Check m_gamepad settings.",
            "All-hidden console wheel did not show its empty state")
        mod:MoveSelection(0, 1)
        assert(mod.selected == nil)
        assert(mod:HandlePadButton("PAD1") == false
            and mod:HandlePadButton("PADRSTICK") == false)
        assert(#calls == 0 and #activityCalls == 0 and #sent == 0 and #performed == 0
            and mod.display:IsShown(),
            "Empty console wheel executed an action or closed")
        mod:ToggleQuickChat()

        -- Reset both grids restores defaults and clears message/emote flags while keeping
        -- hidden console actions.
        InstallFixtures()
        assert(mod:SetEntryVisible("messages", 2, false)
            and mod:SetEntryVisible("emotes", 3, false)
            and mod:SetEntryVisible("console", 4, false))
        local preservedConsole = mod.db.hiddenConsole
        mod:ResetQuickChat()
        assert(type(mod.db.presets) == "table" and type(mod.db.emotes) == "table"
            and #mod.db.presets == 29 and #mod.db.emotes == 15,
            "ResetQuickChat did not restore default grid sizes")
        assert(mod.db.presets[1] == "Hello :)"
            and mod.db.presets[11].text == "Out of mana!"
            and mod.db.presets[11].emote == "OOM"
            and mod.db.emotes[1].name == "Wave" and mod.db.emotes[1].token == "WAVE"
            and mod.db.emotes[9].token == "BYE",
            "ResetQuickChat did not restore default messages or emotes")
        assert(mod.db.hiddenMessages == nil and mod.db.hiddenEmotes == nil,
            "ResetQuickChat did not clear message or emote hidden flags")
        assert(mod.db.hiddenConsole == preservedConsole
            and SparseCount(mod.db.hiddenConsole, "hiddenConsole") == 1,
            "ResetQuickChat did not preserve hidden console flags")
        mod.consoleEditorTab.scripts.OnClick(mod.consoleEditorTab)
        mod:RefreshPresetEditor()
        ClickEditor(4, "Preserved console after reset")
        assert(mod.editorButtons[4]:GetText() == consoleLabels[4] .. " (hidden)"
            and mod.showOnWheelCheck:GetChecked() == false,
            "Console visibility did not survive ResetQuickChat")
        OpenGrid("console")
        for _, label in ipairs(WheelLabels()) do
            assert(label ~= consoleLabels[4],
                "ResetQuickChat returned a hidden console action to the wheel")
        end
        mod:ToggleQuickChat()

        mod.db.presets = { "Custom reset message" }
        mod.db.emotes = { { name = "Custom reset emote", token = "CUSTOM" } }
        mod.db.hiddenMessages = { [1] = true }
        mod.db.hiddenEmotes = { [1] = true }
        assert(mod:SetEntryVisible("console", 6, false))
        assert(SparseCount(mod.db.hiddenConsole, "hiddenConsole") == 2)
        mod.messageEditorTab.scripts.OnClick(mod.messageEditorTab)
        mod:RefreshPresetEditor()
        local resetButton = mod.resetQuickChatButton
        assert(resetButton:IsShown(), "Reset both grids button is hidden on Messages")
        resetButton.scripts.OnClick(resetButton)
        assert(mod.resetQuickChatPending == true
            and resetButton:GetText() == "Confirm reset"
            and mod.db.presets[1] == "Custom reset message"
            and mod.db.hiddenMessages[1] == true
            and mod.db.hiddenEmotes[1] == true
            and mod.db.hiddenConsole == preservedConsole
            and SparseCount(mod.db.hiddenConsole, "hiddenConsole") == 2,
            "First reset click changed lists or visibility flags")
        assert(mod.presetStatus:GetText() ~= "",
            "First reset click did not show a confirmation warning")
        resetButton.scripts.OnHide(resetButton)
        assert(mod.resetQuickChatPending == false
            and resetButton:GetText() == "Reset both grids"
            and mod.db.presets[1] == "Custom reset message"
            and mod.db.hiddenMessages[1] == true
            and mod.presetStatus:GetText() == "",
            "Hiding the reset button did not cancel pending confirmation")
        resetButton.scripts.OnClick(resetButton)
        assert(mod.resetQuickChatPending == true
            and resetButton:GetText() == "Confirm reset"
            and mod.db.presets[1] == "Custom reset message", "Reset confirmation did not re-arm")
        resetButton.scripts.OnClick(resetButton)
        assert(mod.resetQuickChatPending == false
            and resetButton:GetText() == "Reset both grids"
            and #mod.db.presets == 29 and #mod.db.emotes == 15
            and mod.db.hiddenMessages == nil and mod.db.hiddenEmotes == nil
            and mod.db.hiddenConsole == preservedConsole
            and SparseCount(mod.db.hiddenConsole, "hiddenConsole") == 2,
            "Confirmed reset did not restore defaults or leaked visibility flags")
        assert(type(mod.presetStatus:GetText()) == "string"
            and mod.presetStatus:GetText():find("restored", 1, true),
            "Confirmed reset did not report restoration")

        -- Hidden Save/Add/Remove controls on the Console tab are visibility-only and cannot
        -- touch stored message or emote lists.
        InstallFixtures()
        assert(mod:SetEntryVisible("messages", 2, false)
            and mod:SetEntryVisible("emotes", 3, false))
        local guardPresets, guardEmotes = mod.db.presets, mod.db.emotes
        local guardPresetsCopy = SnapshotList(guardPresets)
        local guardEmotesCopy = SnapshotList(guardEmotes)
        local guardHiddenMessages = mod.db.hiddenMessages
        local guardHiddenEmotes = mod.db.hiddenEmotes
        mod.consoleEditorTab.scripts.OnClick(mod.consoleEditorTab)
        mod:RefreshPresetEditor()
        ClickEditor(2, "Console hidden controls guard")
        mod.presetEdit:SetText("Should not save")
        mod.emoteTokenEdit:SetText("BAD TOKEN")
        mod.presetStatus:SetText("sentinel")
        mod.savePresetButton.scripts.OnClick(mod.savePresetButton)
        mod.addPresetButton.scripts.OnClick(mod.addPresetButton)
        mod.removePresetButton.scripts.OnClick(mod.removePresetButton)
        assert(mod.db.presets == guardPresets and mod.db.emotes == guardEmotes
            and #mod.db.presets == #guardPresetsCopy
            and #mod.db.emotes == #guardEmotesCopy,
            "Hidden Console edit controls replaced the message or emote list")
        for i = 1, #guardPresetsCopy do
            local actual, expected = mod.db.presets[i], guardPresetsCopy[i]
            if type(expected) == "table" then
                assert(type(actual) == "table" and actual.text == expected.text
                    and actual.emote == expected.emote,
                    "Hidden Console Save/Add/Remove changed a message")
            else
                assert(actual == expected,
                    "Hidden Console Save/Add/Remove changed message " .. i)
            end
        end
        for i = 1, #guardEmotesCopy do
            local actual, expected = mod.db.emotes[i], guardEmotesCopy[i]
            assert(type(actual) == "table" and actual.name == expected.name
                and actual.token == expected.token,
                "Hidden Console Save/Add/Remove changed emote " .. i)
        end
        assert(mod.db.hiddenMessages == guardHiddenMessages
            and mod.db.hiddenMessages[2] == true
            and SparseCount(mod.db.hiddenMessages, "hiddenMessages") == 1
            and mod.db.hiddenEmotes == guardHiddenEmotes
            and mod.db.hiddenEmotes[3] == true
            and SparseCount(mod.db.hiddenEmotes, "hiddenEmotes") == 1
            and mod.db.hiddenConsole == nil,
            "Hidden Console edit controls changed visibility flags")
        assert(mod.editorGrid == "console" and mod.editIndex == 2
            and mod.presetStatus:GetText() == "sentinel"
            and #EditorButtons() == 23
            and mod.editorButtons[2]:GetText() == consoleLabels[2]
            and #sent == 0 and #performed == 0,
            "Hidden Console edit controls changed the console grid or sent actions")
    end)

    if mod.display and mod.display:IsShown() then mod.display:Hide() end
    addon.GetModule = savedGetModule
    addon:DisableModule("m_gamepad", true)
    SetView, CameraZoomIn, CameraZoomOut, SaveView = oldSetView, oldZoomIn, oldZoomOut, oldSaveView
    Minimap = oldMinimap
    mod.Print = oldPrint
    mod.db.sendOnRelease = savedSendOnRelease
    if mod.sendOnReleaseCheck then
        mod.sendOnReleaseCheck:SetChecked(savedSendOnRelease ~= false)
    end
    RestoreList("presets", savedPresets, savedPresetsCopy)
    RestoreList("emotes", savedEmotes, savedEmotesCopy)
    RestoreMap("hiddenMessages", savedHiddenMessages, savedHiddenMessagesCopy)
    RestoreMap("hiddenEmotes", savedHiddenEmotes, savedHiddenEmotesCopy)
    RestoreMap("hiddenConsole", savedHiddenConsole, savedHiddenConsoleCopy)
    mod.db.enabled = savedDbEnabled
    if savedEnabled then
        if not mod.enabled then pcall(addon.EnableModule, addon, "m_gamepad", true) end
    elseif mod.enabled then
        pcall(addon.DisableModule, addon, "m_gamepad", true)
    end
    mod.activeGrid, mod.selected, mod.firstRow = savedActiveGrid, savedSelected, savedFirstRow
    mod.channel, mod.recipient = savedChannel, savedRecipient
    mod.channelChosen, mod.targetRecipient = savedChannelChosen, savedTargetRecipient
    mod.stickSelection = savedStickSelection
    mod.editorGrid, mod.editIndex = savedEditorGrid, savedEditIndex
    if type(savedEditorSelectionsRef) == "table" then
        for key in pairs(savedEditorSelectionsRef) do savedEditorSelectionsRef[key] = nil end
        for key, value in pairs(savedEditorSelections or {}) do savedEditorSelectionsRef[key] = value end
        mod.editorSelections = savedEditorSelectionsRef
    else
        mod.editorSelections = savedEditorSelectionsRef
    end
    mod.resetQuickChatPending = savedResetPending
    if mod.RefreshSelection then pcall(mod.RefreshSelection, mod) end
    if mod.RefreshChannel then pcall(mod.RefreshChannel, mod) end
    if mod.RefreshPresetEditor then pcall(mod.RefreshPresetEditor, mod) end
    mod.editorGrid, mod.editIndex = savedEditorGrid, savedEditIndex
    if mod.presetEdit and savedPresetEditText ~= nil then mod.presetEdit:SetText(savedPresetEditText) end
    if mod.emoteTokenEdit then
        if savedEmoteTokenEditText ~= nil then mod.emoteTokenEdit:SetText(savedEmoteTokenEditText) end
        if savedEmoteTokenEditShown then mod.emoteTokenEdit:Show() else mod.emoteTokenEdit:Hide() end
        mod.emoteTokenEdit.focused = savedEmoteTokenEditFocused
    end
    if mod.emoteTokenDropdown then
        mod.emoteTokenDropdown.text = savedDropdownDefault
    end
    if mod.showOnWheelCheck then
        mod.showOnWheelCheck:SetChecked(savedShowOnWheelChecked)
    end
    if mod.presetStatus and savedStatus ~= nil then mod.presetStatus:SetText(savedStatus) end
    if mod.resetQuickChatButton and savedResetButtonText ~= nil then
        mod.resetQuickChatButton:SetText(savedResetButtonText)
    end
    if savedResetPending then
        mod.resetQuickChatPending = savedResetPending
    else
        mod.resetQuickChatPending = nil
    end
    if savedDisplayShown and mod.enabled and mod.display then mod.display:Show() end
    inRaid, inGroup = savedInRaid, savedInGroup
    sent, performed = savedSent, savedPerformed
    if not ok then error(err, 0) end
end

local function RunMostUsed()
    local fields = { "presets", "emotes", "hiddenMessages", "hiddenEmotes", "messageUses", "emoteUses", "countUses" }
    local savedDb = {}
    for _, field in ipairs(fields) do savedDb[field] = mod.db[field] end
    local savedGrid, savedIndex = mod.editorGrid, mod.editIndex
    local good, problem = pcall(function()
        if not mod.enabled then assert(addon:EnableModule("m_gamepad", true)) end
        if mod.display:IsShown() then mod:ToggleQuickChat() end
        local function Use(grid, index)
            mod:ToggleQuickChat()
            if grid ~= "messages" then mod:SelectGrid(grid) end
            mod.selected = index
            mod:SendSelected()
            assert(not mod.display:IsShown(), "Entry was not used")
        end
        local function Order(grid)
            local names = {}
            for i, entry in ipairs(grid == "emotes" and mod.db.emotes or mod.db.presets) do
                names[i] = type(entry) == "table" and (entry.text or entry.name) or entry
            end
            return table.concat(names, ",")
        end
        local click = mod.sortByUseButton.scripts.OnClick
        mod.db.presets = { "a", "b", { text = "c", emote = "OOM" }, "d" }
        mod.db.emotes = { { name = "Wave", token = "WAVE" }, { name = "Bow", token = "BOW" } }
        mod.db.hiddenMessages, mod.db.hiddenEmotes = { [2] = true }, nil
        mod.db.messageUses, mod.db.emoteUses, mod.db.countUses = nil, nil, nil
        mod.editorGrid, mod.editIndex = "messages", 4

        -- Uses are counted by default, and not with the setting off.
        Use("messages", 1)
        assert(mod.db.messageUses.a == 1, "A use was not counted by default")
        mod.db.messageUses = nil
        mod.countUsesCheck:SetChecked(false)
        mod.countUsesCheck.scripts.OnClick(mod.countUsesCheck)
        assert(mod.db.countUses == false, "Turning the setting off was not saved")
        Use("messages", 1)
        assert(mod.db.messageUses == nil, "A use was counted with the setting off")
        click(mod.sortByUseButton)
        assert(Order("messages") == "a,b,c,d" and mod.presetStatus:GetText():find("Turn on Count uses", 1, true))
        mod.countUsesCheck:SetChecked(true)
        mod.countUsesCheck.scripts.OnClick(mod.countUsesCheck)
        assert(mod.db.countUses == true, "The setting was not saved")

        -- b is hidden, so the wheel shows a, c, d. Using entries does not reorder them.
        Use("messages", 3); Use("messages", 3); Use("messages", 2)
        assert(mod.db.messageUses.d == 2 and mod.db.messageUses.c == 1, "Wrong messages were counted")
        assert(mod.db.emoteUses == nil, "A message's emote was counted as an emote")
        assert(Order("messages") == "a,b,c,d", "Messages were sorted without the button")
        click(mod.sortByUseButton)
        assert(Order("messages") == "d,c,a,b", "Wrong message order: " .. Order("messages"))
        assert(mod.db.hiddenMessages[4] and not mod.db.hiddenMessages[2], "Hidden state did not follow its message")
        assert(mod.editIndex == 1, "The edited message did not stay selected")
        assert(Order("emotes") == "Wave,Bow", "Sorting messages changed the emotes")

        Use("emotes", 2)
        assert(mod.db.emoteUses.BOW == 1, "The emote was not counted")
        mod:SelectEditorGrid("emotes")
        click(mod.sortByUseButton)
        assert(Order("emotes") == "Bow,Wave", "Wrong emote order: " .. Order("emotes"))

        -- Counts follow an edited entry and go away with a removed one.
        assert(mod:UpdatePreset(1, "d2") and mod.db.messageUses.d2 == 2 and mod.db.messageUses.d == nil)
        assert(mod:UpdatePreset(1, "d2", "OOM") and mod.db.messageUses.d2 == 2)
        assert(mod:RemovePreset(1) and mod.db.messageUses.d2 == nil)
        mod:SelectEditorGrid("console")
        assert(not mod.sortByUseButton:IsShown() and not mod.countUsesCheck:IsShown())
        assert(mod:SortByMostUsed("console") == false)
        mod:ResetQuickChat()
        assert(mod.db.messageUses == nil and mod.db.emoteUses == nil and mod.db.countUses == true)
    end)
    if mod.display:IsShown() then mod.display:Hide() end
    for _, field in ipairs(fields) do mod.db[field] = savedDb[field] end
    mod.countUsesCheck:SetChecked(mod.db.countUses ~= false)
    mod.editorGrid, mod.editIndex = savedGrid, savedIndex
    mod:RefreshPresetEditor()
    if not good then error(problem, 0) end
end

local function RunHiddenAndGroup()
    local fields = { "presets", "emotes", "hiddenMessages", "hiddenEmotes", "hiddenConsole", "sendOnRelease", "chatWheelSlots" }
    local globals = { "C_PartyInfo", "DoReadyCheck", "InitiateRolePoll", "UnitIsGroupLeader", "UnitIsGroupAssistant",
        "RandomRoll", "ResetInstances", "IsInInstance" }
    local savedDb, savedGlobals = {}, {}
    for _, field in ipairs(fields) do savedDb[field] = mod.db[field] end
    for _, name in ipairs(globals) do savedGlobals[name] = _G[name] end
    local savedRaid, savedGroup, savedPrint = inRaid, inGroup, rawget(mod, "Print")
    local savedWedge = rawget(mod, "GetStickWedge")
    local good, problem = pcall(function()
        if not mod.enabled then assert(addon:EnableModule("m_gamepad", true)) end
        if mod.display:IsShown() then mod:ToggleQuickChat() end
        local printed, left, checks, wedge, leader, assistant = nil, 0, 0, nil, false, false
        mod.Print = function(_, text) printed = text end
        mod.GetStickWedge = function() return wedge end
        C_PartyInfo = { LeaveParty = function() left = left + 1 end }
        DoReadyCheck = function() checks = checks + 1 end
        local polls = 0
        InitiateRolePoll = function() polls = polls + 1 end
        UnitIsGroupLeader = function() return leader end
        UnitIsGroupAssistant = function() return assistant end
        mod.db.presets = { "a", "b", "c" }
        mod.db.emotes = { { name = "Wave", token = "WAVE" }, { name = "Bow", token = "BOW" } }
        mod.db.hiddenMessages, mod.db.hiddenEmotes, mod.db.hiddenConsole = nil, nil, nil
        mod.db.sendOnRelease, mod.db.chatWheelSlots = true, nil
        inRaid, inGroup = false, false
        sent, performed = {}, {}
        local function Labels()
            local labels = {}
            for _, button in ipairs(mod.buttons) do
                if button:IsShown() then labels[#labels + 1] = button:GetText() end
            end
            return table.concat(labels, ",")
        end
        local gray = "|cff808080%s|r"

        mod:ToggleQuickChat()
        assert(mod:HandlePadButton("PAD3") == true and not mod.hint:GetText():find("hidden", 1, true),
            "X was offered with nothing hidden")
        mod:SelectGrid("console")
        mod.selected = 7
        mod:SendSelected()
        assert(printed:find("Nothing is hidden", 1, true) and not mod.showHidden and mod.display:IsShown())

        mod:SetEntryVisible("messages", 2, false)
        mod:SetEntryVisible("emotes", 1, false)
        mod:SetEntryVisible("console", 8, false)
        mod:SelectGrid("messages")
        assert(Labels() == "a,c" and mod.hint:GetText():find("Show hidden", 1, true))
        -- The stick rests on slot 2 while X is pressed: letting go must not send what moved there.
        wedge = 2
        SelectSlot(2)
        assert(mod:HandlePadButton("PAD3") == false)
        assert(Labels() == "a," .. gray:format("b") .. ",c", "Hidden messages were not shown: " .. Labels())
        assert(mod.hint:GetText():find("Hide hidden", 1, true))
        SelectSlot(2)
        FireStick("Right", 0, 0, 0)
        assert(#sent == 0, "Showing hidden entries sent a message")
        wedge = nil
        mod:SelectGrid("emotes")
        assert(Labels() == gray:format("Wave") .. ",Bow", "Hidden emotes were not shown")
        mod:SelectGrid("console")
        assert(mod.buttons[8]:GetText() == gray:format("View 1"), "Hidden Console actions were not shown")
        mod:HandleKeyboard("H")
        assert(mod.buttons[8]:GetText() == "View 2", "H did not hide them again")
        mod.selected = 7
        mod:SendSelected()
        assert(mod.showHidden and mod.display:IsShown(), "Toggle hidden did not work from the Console wheel")
        mod:SelectGrid("messages")
        mod.selected = 2
        mod:RefreshSelection()
        assert(mod.wheelDetail:GetText() == "b (hidden)")
        mod:SendSelected()
        assert(#sent == 1 and sent[1].message == "b", "A shown hidden message could not be sent")
        mod:ToggleQuickChat()
        assert(Labels() == "a,c", "Hidden entries stayed visible after reopening")
        mod:ToggleQuickChat()

        -- Views 2-5 and saving them start hidden, once; other hidden actions are kept.
        local savedStart = mod.db.consoleStartHidden
        mod.db.consoleStartHidden, mod.db.hiddenConsole = nil, { zoomIn = true }
        mod:InitPresets()
        for i = 2, 5 do
            assert(mod.db.hiddenConsole["view" .. i] and mod.db.hiddenConsole["saveView" .. i], "View " .. i .. " was shown")
        end
        assert(mod.db.hiddenConsole.zoomIn and not mod.db.hiddenConsole.view1 and not mod.db.hiddenConsole.readyCheck)
        assert(mod:SetEntryVisible("console", 9, true) and mod.db.hiddenConsole.view2 == nil)
        mod:InitPresets()
        assert(mod.db.hiddenConsole.view2 == nil, "A view shown in settings was hidden again")
        mod.db.consoleStartHidden = savedStart

        mod.db.hiddenConsole = nil
        local function Use(index)
            printed = nil
            if not mod.display:IsShown() then mod:ToggleQuickChat() end
            mod:SelectGrid("console")
            mod.selected = index
            mod:SendSelected()
            return not mod.display:IsShown()
        end
        assert(not Use(6) and left == 0 and printed == "You are not in a group.")
        assert(not Use(1) and checks == 0 and printed == "You are not in a group.")
        inGroup = true
        mod:SelectGrid("console")
        SelectEntry(6)
        assert(mod.selected == 6 and mod.wheelDetail:GetText():find("click to leave", 1, true))
        FireStick("Right", 0, 0, 0)
        assert(left == 0 and mod.display:IsShown(), "Letting go of the stick left the party")
        assert(Use(6) and left == 1, "Leave party did not work")
        assistant = true
        assert(not Use(1) and checks == 0 and printed:find("Only the group leader", 1, true))
        inRaid = true
        assert(Use(1) and checks == 1, "A raid assistant could not start a ready check")
        inRaid, assistant, leader = false, false, true
        assert(Use(1) and checks == 2, "The leader could not start a ready check")
        assert(Use(2) and polls == 1 and checks == 2, "The leader could not start a role check")
        leader = false
        assert(not Use(2) and polls == 1 and printed:find("can start a role check", 1, true))
        leader, InitiateRolePoll = true, nil
        assert(not Use(2) and printed == "Could not start a role check.")

        -- Pull countdown, roll and reset: a release does nothing, a press does.
        local used, inside, accepted = {}, false, true
        C_PartyInfo.DoCountdown = function(seconds) used[#used + 1] = "pull " .. seconds; return accepted end
        RandomRoll = function(low, high) used[#used + 1] = "roll " .. low .. "-" .. high end
        ResetInstances = function() used[#used + 1] = "reset" end
        IsInInstance = function() return inside end
        for index, want in pairs({ [3] = "pull 10", [4] = "roll 1-100", [5] = "reset" }) do
            used = {}
            if not mod.display:IsShown() then mod:ToggleQuickChat() end
            mod:SelectGrid("console")
            SelectEntry(index)
            FireStick("Right", 0, 0, 0)
            assert(#used == 0 and mod.display:IsShown(), "Stick release used " .. want)
            assert(Use(index) and #used == 1 and used[1] == want, "Wrong action for " .. want)
        end
        used, accepted = {}, false
        assert(not Use(3) and printed == "Could not start a pull countdown.")
        used, inside = {}, true
        assert(not Use(5) and #used == 0 and printed:find("Leave the instance", 1, true))
        inside, leader = false, false
        assert(not Use(5) and #used == 0 and printed:find("Only the group leader", 1, true))
        assert(not Use(3) and #used == 0 and printed:find("can start a pull countdown", 1, true))
        inGroup = false
        assert(Use(4) and Use(5) and used[1] == "roll 1-100" and used[2] == "reset", "Roll or reset failed alone")
    end)
    if mod.display:IsShown() then mod.display:Hide() end
    for _, field in ipairs(fields) do mod.db[field] = savedDb[field] end
    for _, name in ipairs(globals) do _G[name] = savedGlobals[name] end
    inRaid, inGroup, mod.Print, mod.GetStickWedge = savedRaid, savedGroup, savedPrint, savedWedge
    mod.showHidden = false
    if not good then error(problem, 0) end
end

local ok, err = pcall(Run)
if ok then ok, err = pcall(RunCustomPresets) end
if ok then ok, err = pcall(RunEmoteGrid) end
if ok then ok, err = pcall(RunEditableEmotes) end
if ok then ok, err = pcall(RunQuestList) end
if ok then ok, err = pcall(RunQuestMap) end
if ok then ok, err = pcall(RunTargetWhisper) end
if ok then ok, err = pcall(RunMessageEmotes) end
if ok then ok, err = pcall(RunResetQuickChat) end
if ok then ok, err = pcall(RunWheel) end
if ok then ok, err = pcall(RunConsole) end
if ok then ok, err = pcall(RunVisibility) end
if ok then ok, err = pcall(RunMostUsed) end
if ok then ok, err = pcall(RunHiddenAndGroup) end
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
