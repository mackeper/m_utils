local test = ...
local mod, addon = test.mod, test.addon

local saved = {
    C_ChatInfo = C_ChatInfo,
    IsInRaid = IsInRaid,
    IsInGroup = IsInGroup,
    GetNumMacros = GetNumMacros,
    GetMacroInfo = GetMacroInfo,
    CreateMacro = CreateMacro,
    PickupMacro = PickupMacro,
    InCombatLockdown = InCombatLockdown,
}
local chatInfo = saved.C_ChatInfo or {}
local savedSend = chatInfo.SendChatMessage
local sent = {}
local inRaid, inGroup, inCombat = false, false, false
local accountMacros, characterMacros, created, picked = {}, {}, {}, {}
local createMode = "success"

C_ChatInfo = chatInfo
C_ChatInfo.SendChatMessage = function(message, channel, language, target)
    sent[#sent + 1] = { message = message, channel = channel, language = language, target = target }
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
    assert(mod.selected == 1, "Selection must start at index 1 when opened")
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
    mod:SendSelected()
    assert(#sent == 1 and sent[1].channel == "PARTY", "Party send did not use PARTY")
    assert(not mod.display:IsShown())

    sent = {}
    inRaid, inGroup = true, true
    mod:ToggleQuickChat()
    assert(mod.channelLabel.text == "RAID")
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
    mod:SendSelected()
    assert(#sent == 1 and sent[1].channel == "PARTY",
        "Send used the live group instead of the chosen channel")
    assert(not mod.display:IsShown())

    sent = {}
    inRaid, inGroup = false, false
    mod:ToggleQuickChat()
    CycleTarget(); CycleTarget(); CycleTarget()
    AssertWhisperTarget("carol", "Whisper send target")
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
    mod:SendSelected()
    assert(#sent == 1 and sent[1].channel == "WHISPER" and sent[1].target
        and sent[1].target:lower() == "dave", "Second whisper target was not used")
    assert(not mod.display:IsShown())

    -- 3x3 movement clamps at every edge and corner.
    mod:ToggleQuickChat()
    assert(mod.display:IsShown())
    assert(mod.selected == 1, "Selection must start at index 1 when opened")
    mod:MoveSelection(1, 0)
    assert(mod.selected == 2)
    mod:MoveSelection(1, 0)
    assert(mod.selected == 3)
    mod:MoveSelection(1, 0)
    assert(mod.selected == 3, "Selection moved past right edge")
    mod:MoveSelection(0, 1)
    assert(mod.selected == 6)
    mod:MoveSelection(0, 1)
    assert(mod.selected == 9)
    mod:MoveSelection(0, 1)
    assert(mod.selected == 9, "Selection moved past bottom edge")
    mod:MoveSelection(0, -1)
    assert(mod.selected == 6)
    mod:MoveSelection(0, -1)
    assert(mod.selected == 3)
    mod:MoveSelection(0, -1)
    assert(mod.selected == 3, "Selection moved past top edge")
    mod:MoveSelection(-1, 0)
    assert(mod.selected == 2)
    mod:MoveSelection(-1, 0)
    assert(mod.selected == 1)
    mod:MoveSelection(-1, 0)
    assert(mod.selected == 1, "Selection moved past left edge")
    mod:MoveSelection(99, 99)
    assert(mod.selected == 9)
    mod:MoveSelection(-99, -99)
    assert(mod.selected == 1)

    -- Toggling opens and closes without sending.
    mod:ToggleQuickChat()
    assert(not mod.display:IsShown(), "ToggleQuickChat did not close Quick Chat")
    sent = {}
    mod:ToggleQuickChat()
    assert(mod.display:IsShown())
    mod:ToggleQuickChat()
    assert(not mod.display:IsShown() and #sent == 0, "Closing Quick Chat sent a message")

    -- D-pad and face buttons.
    mod:MoveSelection(-99, -99)
    assert(mod.selected == 1)
    mod:ToggleQuickChat()
    assert(mod.display:IsShown())
    assert(mod:HandlePadButton("PADDRIGHT") == false, "PADDRIGHT must be handled")
    assert(mod.selected == 2)
    assert(mod:HandlePadButton("PADDDOWN") == false, "PADDDOWN must be handled")
    assert(mod.selected == 5)
    assert(mod:HandlePadButton("PADDLEFT") == false, "PADDLEFT must be handled")
    assert(mod.selected == 4)
    assert(mod:HandlePadButton("PADDUP") == false, "PADDUP must be handled")
    assert(mod.selected == 1)
    assert(mod:HandlePadButton("PADDUP") == false and mod.selected == 1, "PADDUP did not clamp")
    assert(mod:HandlePadButton("PADDLEFT") == false and mod.selected == 1, "PADDLEFT did not clamp")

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

    -- Same name but a different body is rejected without modifying anything.
    local different = { name = macroName, icon = "different-icon", body = macroBody .. " different" }
    ResetMacroMocks({}, { different })
    mod:PickupQuickChat()
    assert(#created == 0, "Same-name different-body macro was overwritten")
    assert(#picked == 0, "Same-name different-body macro was picked up")
    assert(different.name == macroName and different.icon == "different-icon"
        and different.body == macroBody .. " different" and #characterMacros == 1,
        "Same-name different-body macro was modified")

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
            "Hello!", "Thanks!", "Well played!",
            "Ready!", "One moment", "Need help!",
            "On my way!", "Out of mana", "Goodbye!",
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
                assert(mod.db.presets[i] == expected[i],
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
        assert(mod.selected == 1, "Custom preset list must open on index 1")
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
        mod:MoveSelection(1, 0)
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

        -- More than nine messages: the grid keeps three columns and at most
        -- three rows while D-pad selection remains absolute.
        for i = 1, 11 do
            assert(mod:AddPreset(string.format("Preset %02d", i)) == true)
        end
        assert(#mod.db.presets == 11)
        mod:ToggleQuickChat()
        assert(mod.selected == 1, "Eleven presets did not open on index 1")
        local grid = GridButtons()
        assert(#grid <= 9, "Grid showed more than three rows at once: " .. #grid)
        assert(#grid == 9, "Grid did not show three full rows: " .. #grid)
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
            assert(#numbers >= 2, "Grid button has no layout position")
            local x, y = numbers[1], numbers[2]
            if not xPositions[x] then xPositions[x] = true; xs = xs + 1 end
            if not yPositions[y] then yPositions[y] = true; ys = ys + 1 end
        end
        assert(xs == 3, "Grid must use three columns, got " .. xs)
        assert(ys == 3, "Grid must show three rows at a time, got " .. ys)

        mod:MoveSelection(2, 0)
        assert(mod.selected == 3, "Right movement from index 1 failed")
        mod:MoveSelection(0, 1)
        assert(mod.selected == 6, "Down movement failed")
        mod:MoveSelection(0, 1)
        assert(mod.selected == 9, "Second down movement failed")
        mod:MoveSelection(0, 1)
        assert(mod.selected == 11, "Moving down into partial row did not clamp to last, got "
            .. tostring(mod.selected))
        mod:MoveSelection(0, 1)
        assert(mod.selected == 11, "Moving down past the last message changed selection")
        mod:MoveSelection(1, 0)
        assert(mod.selected == 11, "Moving right past the partial row changed selection")
        mod:MoveSelection(0, -1)
        assert(mod.selected == 8, "Moving up from the partial row landed on "
            .. tostring(mod.selected))
        mod:MoveSelection(1, 0)
        assert(mod.selected == 9, "Moving right in the last full row failed")
        mod:MoveSelection(0, 1)
        assert(mod.selected == 11, "Moving down from the row end did not clamp to last, got "
            .. tostring(mod.selected))
        mod:MoveSelection(-99, 0)
        assert(mod.selected == 10, "Moving left from partial row landed on "
            .. tostring(mod.selected))
        mod:MoveSelection(99, 0)
        assert(mod.selected == 11, "Moving right into partial row did not clamp to last, got "
            .. tostring(mod.selected))
        mod:MoveSelection(0, -99)
        assert(mod.selected == 2, "Moving to the top row landed on " .. tostring(mod.selected))
        assert(#GridButtons() <= 9, "Grid showed more than three rows after navigation")

        mod:ToggleQuickChat()
        assert(not mod.display:IsShown())
        mod:ToggleQuickChat()
        assert(mod.display:IsShown() and mod.selected == 1,
            "Reopening did not reset selection to index 1")
        sent = {}
        assert(mod:HandlePadButton("PADDRIGHT") == false and mod.selected == 2)
        assert(mod:HandlePadButton("PADDRIGHT") == false and mod.selected == 3)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 6)
        assert(mod:HandlePadButton("PADDDOWN") == false and mod.selected == 9)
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

        -- Page buttons move the visible grid and map clicks to displayed messages.
        local function HighlightedLabel()
            local label, count = nil, 0
            for _, button in ipairs(GridButtons()) do
                if button.highlighted then
                    count = count + 1
                    label = button:GetText()
                end
            end
            assert(count == 1, "Expected one visible highlighted grid button, got " .. count)
            return label
        end
        local function FindVisibleButton(text)
            for _, button in ipairs(GridButtons()) do
                if button:GetText() == text then return button end
            end
        end
        mod:ToggleQuickChat()
        assert(mod.display:IsShown() and mod.selected == 1)
        mod.nextPage.scripts.OnClick()
        assert(mod.selected == 10, "Next page did not move selection, got "
            .. tostring(mod.selected))
        assert(HasLabel("Preset 04") and HasLabel("Preset 11") and not HasLabel("Preset 01"),
            "Next page did not show the lower three rows")
        assert(HighlightedLabel() == "Preset 10",
            "Next page did not highlight the selected visible message")
        local visibleButton = FindVisibleButton("Preset 08")
        assert(visibleButton, "Preset 08 was not visible after paging")
        sent = {}
        visibleButton.scripts.OnClick(visibleButton)
        assert(#sent == 1, "Clicking a visible paged button did not send one message")
        assert(sent[1].message == "Preset 08",
            "Paged button click sent " .. tostring(sent[1].message))
        assert(sent[1].channel == "SAY" and sent[1].target == nil and sent[1].language == nil,
            "Paged button click did not use SAY")
        assert(not mod.display:IsShown(), "Paged button click did not close Quick Chat")

        mod:ToggleQuickChat()
        mod.nextPage.scripts.OnClick()
        assert(mod.selected == 10 and HighlightedLabel() == "Preset 10")
        mod.previousPage.scripts.OnClick()
        assert(mod.selected == 1, "Previous page did not move selection, got "
            .. tostring(mod.selected))
        assert(HasLabel("Preset 01") and HasLabel("Preset 09")
            and not HasLabel("Preset 10") and not HasLabel("Preset 11"),
            "Previous page did not show the upper three rows")
        assert(HighlightedLabel() == "Preset 01",
            "Previous page did not highlight the selected visible message")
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
        mod:MoveSelection(1, 0)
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

local ok, err = pcall(Run)
if ok then ok, err = pcall(RunCustomPresets) end
if saved.C_ChatInfo then saved.C_ChatInfo.SendChatMessage = savedSend end
C_ChatInfo = saved.C_ChatInfo
IsInRaid, IsInGroup = saved.IsInRaid, saved.IsInGroup
GetNumMacros, GetMacroInfo = saved.GetNumMacros, saved.GetMacroInfo
CreateMacro, PickupMacro = saved.CreateMacro, saved.PickupMacro
InCombatLockdown = saved.InCombatLockdown
addon:DisableModule("m_gamepad", true)
if not ok then error(err, 0) end
