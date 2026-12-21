local test = ...
local mod, addon = test.mod, test.addon

-- Macro tab and secure macro execution tests. These tests deliberately treat
-- WoW macro content as read-only: UpdateMacro/RemoveMacro replace or remove
-- addon-saved references in mod.db.macros, not the player's real macros.

local wheelSlots = 8
local globalNames = {
    "GetMacroInfo", "GetNumMacros", "MAX_ACCOUNT_MACROS", "MAX_CHARACTER_MACROS",
    "InCombatLockdown", "SetOverrideBindingClick", "ClearOverrideBindings", "RegisterStateDriver",
    "RunMacro", "EditMacro", "CreateMacro", "DeleteMacro", "PickupMacro",
    "IsInRaid", "IsInGroup", "C_ChatInfo", "m_utilsQuickChatMacroAction",
}
local macroActionNames = {}
for i = 1, wheelSlots do
    local name = "m_utilsQuickChatMacroAction" .. i
    macroActionNames[i] = name
    globalNames[#globalNames + 1] = name
end
local savedGlobals = {}
for _, name in ipairs(globalNames) do savedGlobals[name] = _G[name] end
IsInRaid = function() return false end
IsInGroup = function() return false end

local savedEnabled = mod.enabled
local savedDBEnabled = mod.db and mod.db.enabled
local hadMacrosField = mod.db and mod.db.macros ~= nil
local savedMacrosField = mod.db and mod.db.macros
local savedShown = mod.display and mod.display:IsShown() or false
local savedGrid = mod.activeGrid
local savedSelected = mod.selected
local savedFirstRow = mod.firstRow
local savedChannel, savedRecipient = mod.channel, mod.recipient
local savedChannelChosen, savedTargetRecipient = mod.channelChosen, mod.targetRecipient
local savedMacroOwner, savedMacroAction = mod.macroOwner, mod.macroAction
local savedMacroActions = mod.macroActions
local savedMacroActive, savedMacroCombat = mod.macroActive, mod.macroCombat
local savedMacroReady, savedMacroIndex = mod.macroReady, mod.macroIndex
local savedMacroActionGlobal = _G.m_utilsQuickChatMacroAction
local savedEditorGrid = mod.editorGrid
local savedEditIndex = mod.editIndex
local savedEditorSelections = mod.editorSelections
local savedMacroDraft = mod.macroDraft
local savedPresetStatus = mod.presetStatus and mod.presetStatus:GetText() or nil
local savedQuestOffset = mod.questOffset
local savedQuestNeedsSelection = mod.questNeedsSelection
local savedQuestDataRequests = mod.questDataRequests
local savedQuestUnavailable = mod.questUnavailable
local savedQuests = mod.quests
local savedObjectiveQuestID = mod.objectiveQuestID
local savedWhisperSenders = mod.whisperSenders
local savedLastTarget = mod.lastTarget

local oldChatInfo = C_ChatInfo
local chatInfo = type(oldChatInfo) == "table" and oldChatInfo or {}
local oldSend, oldPerform = chatInfo.SendChatMessage, chatInfo.PerformEmote
local sent, performed = {}, {}
C_ChatInfo = chatInfo
chatInfo.SendChatMessage = function(message, channel, language, target)
    sent[#sent + 1] = { message = message, channel = channel, language = language, target = target }
end
chatInfo.PerformEmote = function(token)
    performed[#performed + 1] = token
end

local MAX_ACCOUNT, MAX_CHARACTER = 4, 2
MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS = MAX_ACCOUNT, MAX_CHARACTER
local accountMacros, characterMacros = {}, {}
local function SetLiveMacros(account, character)
    accountMacros, characterMacros = account or {}, character or {}
end
local function MacroAt(index)
    if type(index) ~= "number" or index % 1 ~= 0 then return nil end
    if index >= 1 and index <= MAX_ACCOUNT then return accountMacros[index], "account" end
    if index > MAX_ACCOUNT and index <= MAX_ACCOUNT + MAX_CHARACTER then
        return characterMacros[index - MAX_ACCOUNT], "character"
    end
end
GetNumMacros = function() return #accountMacros, #characterMacros end
GetMacroInfo = function(index)
    local macro = MacroAt(index)
    if macro then return macro.name, macro.icon, macro.body end
end

local mutations, runMacroCalls = {}, {}
local function RecordingMutation(name)
    return function(...)
        mutations[#mutations + 1] = { name = name, ... }
        return nil
    end
end
EditMacro = RecordingMutation("EditMacro")
CreateMacro = RecordingMutation("CreateMacro")
DeleteMacro = RecordingMutation("DeleteMacro")
PickupMacro = RecordingMutation("PickupMacro")
RunMacro = function(index, ...)
    runMacroCalls[#runMacroCalls + 1] = { index = index, ... }
end

local combat, secure = false, false
local bindings, stateDrivers = {}, {}
local bindingWrites, insecureWrites, directClicks = {}, 0, 0
local function AssertSecureWrite(condition, message)
    if condition then return end
    insecureWrites = insecureWrites + 1
    error(message)
end
InCombatLockdown = function() return combat end
ClearOverrideBindings = function(frame)
    AssertSecureWrite(not combat or secure, "Insecure ClearOverrideBindings during combat")
    bindings[frame] = {}
    if frame then frame.bindings = {} end
    bindingWrites[#bindingWrites + 1] = { fn = "clear", frame = frame }
end
SetOverrideBindingClick = function(frame, priority, key, target, button)
    AssertSecureWrite(not combat or secure, "Insecure SetOverrideBindingClick during combat")
    assert(frame and key, "Override binding missing owner or key")
    bindings[frame] = bindings[frame] or {}
    bindings[frame][key] = { priority = priority, target = target, button = button }
    if frame then frame.bindings = bindings[frame] end
    bindingWrites[#bindingWrites + 1] = { fn = "set", frame = frame, key = key }
end
RegisterStateDriver = function(frame, state, condition)
    AssertSecureWrite(not combat or secure, "Insecure state driver registration during combat")
    stateDrivers[frame] = stateDrivers[frame] or {}
    stateDrivers[frame][state] = condition
end

local function CopyList(list)
    local copy = {}
    for i, entry in ipairs(list or {}) do
        if type(entry) == "table" then
            local item = {}
            for key, value in pairs(entry) do item[key] = value end
            copy[i] = item
        else
            copy[i] = entry
        end
    end
    return copy
end
local function CopyLive()
    local copy = { account = CopyList(accountMacros), character = CopyList(characterMacros) }
    return copy
end
local function AssertLive(expected, context)
    context = context or "Live macros"
    assert(#accountMacros == #expected.account, context .. ": account count changed")
    assert(#characterMacros == #expected.character, context .. ": character count changed")
    for i, want in ipairs(expected.account) do
        local actual = accountMacros[i]
        assert(actual and actual.name == want.name and actual.icon == want.icon
            and actual.body == want.body, context .. ": account macro " .. i .. " changed")
    end
    for i, want in ipairs(expected.character) do
        local actual = characterMacros[i]
        assert(actual and actual.name == want.name and actual.icon == want.icon
            and actual.body == want.body, context .. ": character macro " .. i .. " changed")
    end
end
local function AssertNoMutations(context)
    assert(#mutations == 0, (context or "Macro operation") .. " called a client mutation API: "
        .. tostring(mutations[1] and mutations[1].name))
    assert(#runMacroCalls == 0, (context or "Macro operation") .. " called RunMacro directly")
    assert(directClicks == 0, (context or "Macro operation") .. " called macroAction:Click()")
end
local function AssertNoChatOrEmote(context)
    assert(#sent == 0, (context or "Macro action") .. " sent chat: "
        .. tostring(sent[1] and sent[1].message))
    assert(#performed == 0, (context or "Macro action") .. " performed an emote")
end
local function FindSnapshot(list, scope, name)
    for _, snapshot in ipairs(list) do
        if snapshot.scope == scope and snapshot.name == name then return snapshot end
    end
end
local function SnapshotCopy(snapshot)
    local copy = {}
    for key, value in pairs(snapshot) do copy[key] = value end
    return copy
end
local function AssertSnapshot(snapshot, index, scope, macro, context)
    context = context or "Snapshot"
    assert(type(snapshot) == "table", context .. ": missing table")
    assert(snapshot.index == index, context .. ": index " .. tostring(snapshot.index)
        .. ", expected " .. tostring(index))
    assert(snapshot.scope == scope, context .. ": scope " .. tostring(snapshot.scope)
        .. ", expected " .. scope)
    assert(snapshot.name == macro.name, context .. ": name mismatch")
    assert(snapshot.body == macro.body, context .. ": body mismatch")
    assert(snapshot.icon == macro.icon, context .. ": icon mismatch")
end
local function AssertSavedEntry(entry, scope, macro, context)
    context = context or "Saved macro"
    assert(type(entry) == "table", context .. ": missing entry")
    assert(entry.scope == scope, context .. ": scope " .. tostring(entry.scope))
    assert(entry.name == macro.name, context .. ": name " .. tostring(entry.name))
    assert(entry.body == macro.body, context .. ": body " .. tostring(entry.body))
    assert(entry.icon == macro.icon, context .. ": icon " .. tostring(entry.icon))
end
local function SavedSnapshot()
    return CopyList(mod.db.macros)
end
local function AssertSavedUnchanged(expected, context)
    local actual = mod.db.macros
    assert(type(actual) == "table" and #actual == #expected,
        (context or "Rejected macro operation") .. ": saved macro count changed")
    for i, want in ipairs(expected) do
        AssertSavedEntry(actual[i], want.scope, want, (context or "Rejected macro operation") .. " slot " .. i)
    end
end
local function PAD1Binding()
    local owner = mod.macroOwner
    if not owner then return nil end
    local list = bindings[owner] or owner.bindings
    return list and list.PAD1
end
local function R3Binding()
    local owner = mod.macroOwner
    local list = owner and (bindings[owner] or owner.bindings)
    return list and list.PADRSTICK
end
local function SelectedSlot()
    if type(mod.selected) ~= "number" or type(mod.firstRow) ~= "number" then return nil end
    local slot = mod.selected - mod.firstRow * wheelSlots
    if slot >= 1 and slot <= wheelSlots then return slot end
end
local function AssertSecureControls(context)
    context = context or "Gamepad"
    assert(mod.macroOwner, context .. ": macroOwner secure owner is missing")
    assert(mod.macroOwner.template == "SecureHandlerStateTemplate",
        context .. ": macroOwner is not a secure state handler")
    assert(type(mod.macroActions) == "table" and #mod.macroActions == wheelSlots,
        context .. ": macroActions did not contain " .. wheelSlots .. " overlay buttons")
    for slot = 1, wheelSlots do
        local action = assert(mod.macroActions[slot], context .. ": macro overlay " .. slot .. " is missing")
        assert(action.template == "SecureActionButtonTemplate",
            context .. ": macro overlay " .. slot .. " is not a secure action button")
        assert(action.parent == UIParent,
            context .. ": macro overlay " .. slot .. " is not a UIParent overlay")
        assert(_G[macroActionNames[slot]] == action,
            context .. ": macro overlay " .. slot .. " is not named " .. macroActionNames[slot])
        assert(mod.macroOwner:GetFrameRef("action" .. slot) == action,
            context .. ": macroOwner frame ref action" .. slot .. " is wrong")
        assert(action.mouseEnabled == true,
            context .. ": macro overlay " .. slot .. " is not mouse-enabled")
        assert(action:GetAttribute("useOnKeyDown") == false,
            context .. ": macro overlay " .. slot .. " click behavior is not configured")
    end
    local combatSnippet = mod.macroOwner:GetAttribute("_onstate-combat")
    assert(type(combatSnippet) == "string"
        and combatSnippet:find("for i = 1, " .. wheelSlots .. " do", 1, true)
        and combatSnippet:find('self:GetFrameRef("action" .. i):Hide()', 1, true),
        context .. ": combat state handler does not hide all " .. wheelSlots .. " macro overlays")
    local action = assert(mod.macroAction, context .. ": macroAction compatibility button is missing")
    local found
    for _, candidate in ipairs(mod.macroActions) do
        if candidate == action then found = true; break end
    end
    assert(found, context .. ": macroAction does not point at a macro overlay")
end
local function AssertWheelGeometry(context)
    context = context or "Wheel geometry"
    local display = assert(mod.display, context .. ": Quick Chat display is missing")
    assert(display.width == 560 and display.height == 650,
        context .. ": Quick Chat frame was " .. tostring(display.width) .. "x" .. tostring(display.height))
    assert(type(mod.buttons) == "table" and #mod.buttons == wheelSlots,
        context .. ": expected " .. wheelSlots .. " wheel buttons")
    assert(type(mod.macroActions) == "table" and #mod.macroActions == wheelSlots,
        context .. ": expected " .. wheelSlots .. " wheel overlays")
    local positions = {}
    local function Near(actual, expected, label)
        assert(type(actual) == "number" and math.abs(actual - expected) < 1e-6,
            context .. ": " .. label .. " was " .. tostring(actual) .. ", expected " .. tostring(expected))
    end
    for slot = 1, wheelSlots do
        local angle = (slot - 1) * 2 * math.pi / wheelSlots
        local expectedX, expectedY = 150 * math.sin(angle), 150 * math.cos(angle)
        local x, y = mod:GetWheelPosition(slot)
        Near(x, expectedX, "slot " .. slot .. " wheel x")
        Near(y, expectedY, "slot " .. slot .. " wheel y")
        local key = string.format("%.4f,%.4f", x, y)
        assert(not positions[key], context .. ": slot " .. slot .. " reused wheel position " .. key)
        positions[key] = true
        local oppositeX, oppositeY = mod:GetWheelPosition((slot - 1 + wheelSlots / 2) % wheelSlots + 1)
        Near(x + oppositeX, 0, "slot " .. slot .. " opposite wheel x")
        Near(y + oppositeY, 0, "slot " .. slot .. " opposite wheel y")
        local button = assert(mod.buttons[slot], context .. ": wheel button " .. slot .. " is missing")
        local point = assert(button.point, context .. ": wheel button " .. slot .. " has no position")
        assert(point[1] == "CENTER" and point[2] == display and point[3] == "CENTER",
            context .. ": wheel button " .. slot .. " is not centered on the display")
        Near(point[4], x, "slot " .. slot .. " button x")
        Near(point[5], y, "slot " .. slot .. " button y")
        local action = assert(mod.macroActions[slot], context .. ": wheel overlay " .. slot .. " is missing")
        local actionPoint = assert(action.point, context .. ": wheel overlay " .. slot .. " has no position")
        assert(actionPoint[1] == "CENTER" and actionPoint[2] == UIParent and actionPoint[3] == "CENTER",
            context .. ": wheel overlay " .. slot .. " is not centered on UIParent")
        Near(actionPoint[4], x, "slot " .. slot .. " overlay x")
        Near(actionPoint[5], y, "slot " .. slot .. " overlay y")
        assert(button.width == action.width and button.height == action.height,
            context .. ": macro overlay size does not match slot " .. slot)
    end
    local topX, topY = mod:GetWheelPosition(1)
    Near(topX, 0, "top slot x"); Near(topY, 150, "top slot y")
    local rightX, rightY = mod:GetWheelPosition(3)
    Near(rightX, 150, "right slot x"); Near(rightY, 0, "right slot y")
    local bottomX, bottomY = mod:GetWheelPosition(5)
    Near(bottomX, 0, "bottom slot x"); Near(bottomY, -150, "bottom slot y")
    local leftX, leftY = mod:GetWheelPosition(7)
    Near(leftX, -150, "left slot x"); Near(leftY, 0, "left slot y")
end
local function AssertOverlayConfigured(slot, liveIndex, context)
    context = context or "Macro overlay"
    local action = assert(mod.macroActions and mod.macroActions[slot],
        context .. ": macro overlay " .. tostring(slot) .. " is missing")
    assert(action:GetAttribute("type") == "macro",
        context .. ": overlay " .. slot .. " type is not macro")
    local macro = action:GetAttribute("macro")
    assert(macro == liveIndex, context .. ": overlay " .. slot .. " macro attribute was "
        .. tostring(macro) .. ", expected live index " .. tostring(liveIndex))
    assert(action:IsShown(), context .. ": overlay " .. slot .. " is not shown")
    return action
end
local function AssertOverlayHidden(slot, context, requireClearedAttributes)
    context = context or "Macro overlay"
    local action = assert(mod.macroActions and mod.macroActions[slot],
        context .. ": macro overlay " .. tostring(slot) .. " is missing")
    assert(not action:IsShown(), context .. ": overlay " .. slot .. " is shown")
    if requireClearedAttributes then
        assert(action:GetAttribute("type") == nil and action:GetAttribute("macro") == nil,
            context .. ": invalid or unused overlay " .. slot .. " kept stale attributes")
    end
end
local function AssertVisibleMacroOverlays(context)
    context = context or "Macro overlays"
    assert(mod.macroActions and #mod.macroActions == wheelSlots, context .. ": macroActions missing")
    local entries = mod.db.macros or {}
    local first = (mod.firstRow or 0) * wheelSlots
    for slot = 1, wheelSlots do
        local entry = entries[first + slot]
        local liveIndex = entry and mod:ResolveMacro(entry)
        if liveIndex then
            AssertOverlayConfigured(slot, liveIndex, context)
        else
            AssertOverlayHidden(slot, context, true)
        end
    end
    local selectedSlot = SelectedSlot()
    local selectedEntry = mod.selected and entries[mod.selected]
    if selectedSlot and selectedEntry and mod:ResolveMacro(selectedEntry) then
        assert(mod.macroAction == mod.macroActions[selectedSlot],
            context .. ": macroAction did not point at selected overlay " .. selectedSlot)
    end
end
local function AssertNoDefaultMacroSelection(context, expectedFirstRow)
    context = context or "Unselected macro tab"
    expectedFirstRow = expectedFirstRow or 0
    assert(mod.selected == nil, context .. ": macro tab had a default selection")
    assert(mod.firstRow == expectedFirstRow, context .. ": unselected macro tab was on page "
        .. tostring(mod.firstRow) .. ", expected page " .. tostring(expectedFirstRow))
    assert(not PAD1Binding(), context .. ": unselected macro tab installed a PAD1 override")
    assert(not R3Binding(), context .. ": unselected macro tab installed an R3 override")
    assert(not mod.macroReady, context .. ": unselected macro tab marked a macro ready")
    assert(mod.macroAction, context .. ": macroAction compatibility button is missing")
    AssertSecureControls(context)
    AssertVisibleMacroOverlays(context)
end
local function AssertMacroActionConfigured(snapshot, liveIndex, context)
    context = context or "Selected macro"
    AssertSecureControls(context)
    local slot = assert(SelectedSlot(), context .. ": selected macro is not on the visible page")
    assert(mod.macroAction == mod.macroActions[slot],
        context .. ": macroAction did not point at selected overlay " .. slot)
    AssertOverlayConfigured(slot, liveIndex, context)
    AssertVisibleMacroOverlays(context)
    return mod.macroAction
end
local function AssertMacroReady(snapshot, liveIndex, context)
    context = context or "Ready macro"
    local action = AssertMacroActionConfigured(snapshot, liveIndex, context)
    local slot = assert(SelectedSlot(), context .. ": selected macro is not on the visible page")
    local binding = PAD1Binding()
    assert(binding, context .. ": PAD1 override is missing")
    assert(type(binding.target) == "string",
        context .. ": PAD1 override target is not the action name")
    assert(binding.target == macroActionNames[slot],
        context .. ": PAD1 override target was " .. binding.target
            .. ", expected " .. macroActionNames[slot])
    assert(_G[binding.target] == action,
        context .. ": PAD1 override name did not resolve to the selected action")
    assert(binding.button == "LeftButton", context .. ": PAD1 override did not use LeftButton")
    local r3 = R3Binding()
    assert(r3 and r3.target == binding.target and r3.button == binding.button,
        context .. ": R3 override did not target the selected macro")
    assert(mod.macroReady, context .. ": macro was not marked ready")
    assert(mod.macroIndex == liveIndex, context .. ": macroIndex was "
        .. tostring(mod.macroIndex) .. ", expected " .. tostring(liveIndex))
end
local function AssertNoMacroOverride(context, requireControls)
    context = context or "Inactive macro tab"
    assert(not PAD1Binding(), context .. ": stale PAD1 override remains")
    assert(not R3Binding(), context .. ": stale R3 override remains")
    if requireControls then
        assert(mod.macroAction, context .. ": macroAction compatibility button is missing")
        assert(mod.macroActions and #mod.macroActions == wheelSlots,
            context .. ": macro overlays are missing")
    end
    if mod.macroAction then
        assert(not mod.macroAction:IsShown(), context .. ": macroAction remained shown")
    end
    if mod.macroActions then
        for slot, action in ipairs(mod.macroActions) do
            assert(not action:IsShown(), context .. ": macro overlay " .. slot .. " remained shown")
        end
    end
end
local function AssertNoSelectedOverride(context)
    context = context or "Unavailable macro"
    assert(not PAD1Binding(), context .. ": stale PAD1 override remains")
    assert(not R3Binding(), context .. ": stale R3 override remains")
    if mod.macroAction then
        assert(not mod.macroAction:IsShown(), context .. ": selected macro overlay remained shown")
    end
    assert(not mod.macroReady, context .. ": macro remained marked ready")
end
local function GuardSecureFrame(frame)
    if not frame or frame._macroTestGuarded then return end
    frame._macroTestGuarded = true
    frame._macroTestOriginalSetAttribute = frame.SetAttribute
    local setAttribute = frame.SetAttribute
    frame.SetAttribute = function(self, ...)
        AssertSecureWrite(not combat or secure, "Insecure secure attribute write during combat")
        return setAttribute(self, ...)
    end
end
local function UnguardSecureFrame(frame)
    if not frame or not frame._macroTestGuarded then return end
    frame.SetAttribute = frame._macroTestOriginalSetAttribute
    frame._macroTestGuarded = nil
    frame._macroTestOriginalSetAttribute = nil
end
local function GuardMacroAction(action)
    GuardSecureFrame(action)
    if action and not action._macroTestClickGuarded then
        action._macroTestClickGuarded = true
        action._macroTestOriginalClick = action.Click
        action.Click = function() directClicks = directClicks + 1 end
    end
end
local function UnguardMacroAction(action)
    UnguardSecureFrame(action)
    if not action or not action._macroTestClickGuarded then return end
    action.Click = action._macroTestOriginalClick
    action._macroTestClickGuarded = nil
    action._macroTestOriginalClick = nil
end
local function GuardSecureControls()
    GuardSecureFrame(mod.macroOwner)
    if mod.macroActions then
        for _, action in ipairs(mod.macroActions) do GuardMacroAction(action) end
    end
    GuardMacroAction(mod.macroAction)
end

local function FindCombatSnippet()
    local owner = mod.macroOwner
    local attributes = owner and owner.attributes or {}
    for key, value in pairs(attributes) do
        if type(value) == "string" and (value:find("ClearBinding", 1, true)
            or value:find("ClearBindings", 1, true)) then
            return value, key
        end
    end
end
local function ExecuteStateSnippet(owner, snippet)
    assert(type(snippet) == "string", "Secure state snippet is missing")
    local env = {}
    local wrapper = {
        ClearBindings = function()
            bindings[owner] = nil
            owner.bindings = nil
        end,
        ClearBinding = function(_, key)
            local list = bindings[owner]
            if list then list[key] = nil end
            if owner.bindings then owner.bindings[key] = nil end
        end,
        GetFrameRef = function(_, name)
            return owner.frameRefs and owner.frameRefs[name]
        end,
        GetAttribute = function(_, name) return owner:GetAttribute(name) end,
        SetAttribute = function(_, name, value) return owner:SetAttribute(name, value) end,
        Hide = function() owner:Hide() end,
        Show = function() owner:Show() end,
        CallMethod = function(_, name, ...)
            if type(owner[name]) == "function" then return owner[name](owner, ...) end
        end,
    }
    local chunk = assert(load("return function(self, newstate, state)\n" .. snippet .. "\nend",
        "gamepad macro state snippet", "t", env))
    local fn = chunk()
    local priorSecure = secure
    secure = true
    local ok, err = pcall(fn, wrapper, "combat", "combat")
    secure = priorSecure
    assert(ok, "Macro state snippet failed: " .. tostring(err))
end

local function Macro(name, icon, body)
    return { name = name, icon = icon, body = body }
end
local Charge = Macro("Charge", 1001, "/cast Charge")
local Taunt = Macro("Taunt", 1002, "/cast Taunt\n/say Taunting")
local Potion = Macro("Potion", 2001, "/use Healing Potion")
local Bandage = Macro("Bandage", 2002, "/use Linen Bandage")
local LiveAccount = CopyList({ Charge, Taunt })
local LiveCharacter = CopyList({ Potion, Bandage })

local ok, err = pcall(function()
    -- Detach controls left by earlier tests so this test creates fresh owners
    -- against its own mocked secure APIs; cleanup restores the originals.
    mod.macroOwner, mod.macroActions, mod.macroAction = nil, nil, nil
    mod.macroReady, mod.macroIndex = nil, nil
    for i = 1, wheelSlots do _G[macroActionNames[i]] = nil end
    -- Start from a known enabled module with a fresh saved macro list.
    if mod.enabled then addon:DisableModule("m_gamepad", true) end
    mod.db.macros = {}
    SetLiveMacros(CopyList(LiveAccount), CopyList(LiveCharacter))
    assert(addon:EnableModule("m_gamepad", true), "m_gamepad failed to enable")

    -- ListAvailableMacros enumerates account then character snapshots.
    local listed = mod:ListAvailableMacros()
    assert(type(listed) == "table" and #listed == 4,
        "ListAvailableMacros returned " .. tostring(type(listed) == "table" and #listed or listed))
    AssertSnapshot(listed[1], 1, "account", accountMacros[1], "List account 1")
    AssertSnapshot(listed[2], 2, "account", accountMacros[2], "List account 2")
    AssertSnapshot(listed[3], MAX_ACCOUNT + 1, "character", characterMacros[1], "List character 1")
    AssertSnapshot(listed[4], MAX_ACCOUNT + 2, "character", characterMacros[2], "List character 2")
    AssertNoMutations("ListAvailableMacros")
    SetLiveMacros({}, {})
    local emptyList = mod:ListAvailableMacros()
    assert(type(emptyList) == "table" and #emptyList == 0,
        "ListAvailableMacros returned entries for empty macro slots")
    SetLiveMacros(CopyList(LiveAccount), CopyList(LiveCharacter))

    local snapCharge = SnapshotCopy(FindSnapshot(listed, "account", "Charge"))
    local snapTaunt = SnapshotCopy(FindSnapshot(listed, "account", "Taunt"))
    local snapPotion = SnapshotCopy(FindSnapshot(listed, "character", "Potion"))
    local snapBandage = SnapshotCopy(FindSnapshot(listed, "character", "Bandage"))

    -- ResolveMacro requires one exact scope+name+body+icon match and ignores
    -- a saved index, so it follows a reordered live macro slot.
    assert(mod:ResolveMacro(snapCharge) == 1, "Account snapshot did not resolve to index 1")
    assert(mod:ResolveMacro(snapTaunt) == 2, "Account snapshot did not resolve to index 2")
    assert(mod:ResolveMacro(snapPotion) == MAX_ACCOUNT + 1,
        "Character snapshot did not resolve to its scoped index")
    assert(mod:ResolveMacro(snapBandage) == MAX_ACCOUNT + 2,
        "Character snapshot did not resolve to its scoped index")
    local movedHint = SnapshotCopy(snapCharge)
    movedHint.index = 99
    assert(mod:ResolveMacro(movedHint) == 1, "ResolveMacro trusted a stale saved index")
    assert(mod:ResolveMacro(nil) == nil, "ResolveMacro accepted nil")
    assert(mod:ResolveMacro() == nil, "ResolveMacro accepted no argument")
    for _, invalid in ipairs({ false, 42, {}, { scope = "account" }, { index = 1 } }) do
        assert(mod:ResolveMacro(invalid) == nil, "ResolveMacro accepted an invalid snapshot")
    end

    -- Changed name, body, or icon no longer matches.
    for _, field in ipairs({ "name", "body", "icon" }) do
        local original = accountMacros[1][field]
        accountMacros[1][field] = field == "name" and "Renamed" or tostring(original) .. "-changed"
        if field == "icon" then accountMacros[1][field] = original + 500 end
        assert(mod:ResolveMacro(snapCharge) == nil, "ResolveMacro matched a changed " .. field)
        accountMacros[1][field] = original
    end

    -- Missing macros and duplicate same-scope matches fail closed.
    SetLiveMacros(CopyList({ Taunt }), CopyList({ Potion, Bandage }))
    assert(mod:ResolveMacro(snapCharge) == nil, "ResolveMacro found a missing account macro")
    SetLiveMacros(CopyList({ Charge }), CopyList({ Bandage }))
    assert(mod:ResolveMacro(snapPotion) == nil, "ResolveMacro found a missing character macro")
    SetLiveMacros(CopyList({ Charge, Charge }), {})
    assert(mod:ResolveMacro(snapCharge) == nil, "ResolveMacro matched an ambiguous duplicate macro")

    -- Identical content in another scope is not ambiguous because scope is
    -- part of macro identity.
    SetLiveMacros(CopyList({ Charge }), CopyList({ Charge }))
    local accountOnly = SnapshotCopy(snapCharge)
    accountOnly.scope = "account"
    local characterOnly = SnapshotCopy(snapCharge)
    characterOnly.scope = "character"
    characterOnly.index = MAX_ACCOUNT + 1
    assert(mod:ResolveMacro(accountOnly) == 1, "Account scope was confused by a character macro")
    assert(mod:ResolveMacro(characterOnly) == MAX_ACCOUNT + 1,
        "Character scope was confused by an account macro")
    SetLiveMacros(CopyList(LiveAccount), CopyList(LiveCharacter))

    -- Add/replace/remove only persist references in mod.db.macros and never
    -- touch the player's live macros.
    local liveBefore = CopyLive()
    assert(mod:AddMacro(snapCharge) == true, "AddMacro rejected a valid snapshot")
    assert(mod.db.macros and #mod.db.macros == 1, "AddMacro did not persist the first macro")
    AssertSavedEntry(mod.db.macros[1], "account", Charge, "Add account macro")
    assert(mod:AddMacro(snapPotion) == true, "AddMacro rejected a valid character snapshot")
    assert(#mod.db.macros == 2, "AddMacro did not append the character macro")
    AssertSavedEntry(mod.db.macros[2], "character", Potion, "Add character macro")
    AssertLive(liveBefore, "AddMacro")
    AssertNoMutations("AddMacro")

    local beforeSaved = SavedSnapshot()
    assert(mod:AddMacro(nil) == false, "AddMacro accepted nil")
    assert(mod:AddMacro() == false, "AddMacro accepted no argument")
    for _, bad in ipairs({ false, {}, { index = 1, scope = "account" },
        { index = 1, scope = "account", name = "", body = "", icon = 134400 },
        { index = 0, scope = "account", name = "Charge", body = Charge.body, icon = Charge.icon },
        { index = 5, scope = "account", name = "Potion", body = Potion.body, icon = Potion.icon },
        { index = 1, scope = "character", name = "Charge", body = Charge.body, icon = Charge.icon },
        { index = 1, scope = "account", name = "Changed", body = Charge.body, icon = Charge.icon },
        { index = 1, scope = "account", name = "Charge", body = "changed", icon = Charge.icon },
        { index = 1, scope = "account", name = "Charge", body = Charge.body, icon = 9999 },
        { index = 4, scope = "account", name = "Empty", body = "", icon = 134400 },
    }) do
        assert(mod:AddMacro(bad) == false, "AddMacro accepted an invalid/stale snapshot")
        AssertSavedUnchanged(beforeSaved, "Rejected AddMacro")
    end
    AssertLive(liveBefore, "Rejected AddMacro")
    AssertNoMutations("Rejected AddMacro")

    -- Stale snapshot after the live macro changes is rejected.
    local stale = SnapshotCopy(snapTaunt)
    accountMacros[2].body = "changed live body"
    assert(mod:AddMacro(stale) == false, "AddMacro accepted a stale snapshot")
    assert(mod:UpdateMacro(1, stale) == false, "UpdateMacro accepted a stale snapshot")
    AssertSavedUnchanged(beforeSaved, "Stale snapshot")
    accountMacros[2].body = Taunt.body
    assert(mod:AddMacro(stale) == true, "AddMacro rejected a restored valid snapshot")
    assert(#mod.db.macros == 3, "AddMacro did not append when valid again")
    AssertSavedEntry(mod.db.macros[3], "account", Taunt, "Add Taunt")

    -- Duplicate live matches are ambiguous and cannot be saved or replaced.
    local duplicateSaved = SavedSnapshot()
    accountMacros = CopyList({ Charge, Charge })
    assert(mod:AddMacro(snapCharge) == false, "AddMacro accepted an ambiguous duplicate macro")
    assert(mod:UpdateMacro(1, snapCharge) == false,
        "UpdateMacro accepted an ambiguous duplicate macro")
    AssertSavedUnchanged(duplicateSaved, "Duplicate macro snapshot")
    accountMacros = CopyList({ Charge, Taunt })

    -- Update replaces the saved reference at the given saved slot, including
    -- replacing an account reference with a character reference.
    assert(mod:UpdateMacro(2, snapBandage) == true, "UpdateMacro rejected a valid replacement")
    assert(#mod.db.macros == 3, "UpdateMacro changed the saved slot count")
    AssertSavedEntry(mod.db.macros[1], "account", Charge, "Update kept first slot")
    AssertSavedEntry(mod.db.macros[2], "character", Bandage, "Update replaced second slot")
    AssertSavedEntry(mod.db.macros[3], "account", Taunt, "Update kept third slot")
    beforeSaved = SavedSnapshot()
    assert(mod:UpdateMacro(nil, snapPotion) == false, "UpdateMacro accepted nil index")
    for _, badIndex in ipairs({ 0, 4, -1, 1.5, "1" }) do
        assert(mod:UpdateMacro(badIndex, snapPotion) == false,
            "UpdateMacro accepted saved index " .. tostring(badIndex))
        AssertSavedUnchanged(beforeSaved, "Rejected UpdateMacro index")
    end
    assert(mod:UpdateMacro(1, nil) == false, "UpdateMacro accepted nil snapshot")
    assert(mod:UpdateMacro(1) == false, "UpdateMacro accepted no snapshot")
    for _, bad in ipairs({ false, {}, { index = 1, scope = "account", name = "Charge",
        body = "wrong", icon = Charge.icon } }) do
        assert(mod:UpdateMacro(1, bad) == false, "UpdateMacro accepted an empty/stale snapshot")
        AssertSavedUnchanged(beforeSaved, "Rejected UpdateMacro snapshot")
    end
    AssertLive(liveBefore, "UpdateMacro")
    AssertNoMutations("UpdateMacro")

    -- Remove deletes only the saved reference and shifts later saved slots.
    assert(mod:RemoveMacro(2) == true, "RemoveMacro rejected a valid saved slot")
    assert(#mod.db.macros == 2, "RemoveMacro did not remove one slot")
    AssertSavedEntry(mod.db.macros[1], "account", Charge, "Remove kept first slot")
    AssertSavedEntry(mod.db.macros[2], "account", Taunt, "Remove shifted third slot")
    beforeSaved = SavedSnapshot()
    assert(mod:RemoveMacro(nil) == false, "RemoveMacro accepted nil index")
    assert(mod:RemoveMacro() == false, "RemoveMacro accepted no index")
    for _, badIndex in ipairs({ 0, 3, -1, 1.5, "1" }) do
        assert(mod:RemoveMacro(badIndex) == false,
            "RemoveMacro accepted saved index " .. tostring(badIndex))
        AssertSavedUnchanged(beforeSaved, "Rejected RemoveMacro index")
    end
    assert(mod:RemoveMacro(1) == true and #mod.db.macros == 1, "RemoveMacro failed on first slot")
    assert(mod:RemoveMacro(1) == true and #mod.db.macros == 0, "RemoveMacro failed on last slot")
    assert(mod:RemoveMacro(1) == false and #mod.db.macros == 0, "RemoveMacro removed from empty list")
    AssertLive(liveBefore, "RemoveMacro")
    AssertNoMutations("RemoveMacro")

    -- Saved references survive disable/enable and still resolve by identity.
    assert(mod:AddMacro(snapCharge) == true and mod:AddMacro(snapPotion) == true)
    assert(addon:DisableModule("m_gamepad", true), "Could not disable m_gamepad")
    AssertNoMutations("Disable")
    assert(addon:EnableModule("m_gamepad", true), "Could not re-enable m_gamepad")
    assert(#mod.db.macros == 2, "Disable/enable lost saved macros")
    AssertSavedEntry(mod.db.macros[1], "account", Charge, "Persisted account macro")
    AssertSavedEntry(mod.db.macros[2], "character", Potion, "Persisted character macro")
    AssertNoMacroOverride("Enable with closed popup")

    -- Combat refuses all saved-list changes.
    combat = true
    beforeSaved = SavedSnapshot()
    assert(mod:AddMacro(snapTaunt) == false, "AddMacro changed saved macros in combat")
    assert(mod:UpdateMacro(1, snapBandage) == false, "UpdateMacro changed saved macros in combat")
    assert(mod:RemoveMacro(1) == false, "RemoveMacro changed saved macros in combat")
    AssertSavedUnchanged(beforeSaved, "Combat macro edits")
    combat = false
    AssertLive(liveBefore, "Combat macro edits")
    AssertNoMutations("Combat macro edits")

    -- Configure a full saved macro grid for the runtime tab.
    while #mod.db.macros > 0 do mod:RemoveMacro(#mod.db.macros) end
    assert(mod:AddMacro(snapCharge) and mod:AddMacro(snapTaunt)
        and mod:AddMacro(snapPotion) and mod:AddMacro(snapBandage))
    assert(#mod.db.macros == 4, "Runtime grid setup did not save four macros")

    -- Four-tab rotation: messages -> emotes -> quests -> macros -> messages.
    if mod.display:IsShown() then mod:ToggleQuickChat() end
    mod:ToggleQuickChat()
    assert(mod.display:IsShown() and mod.activeGrid == "messages")
    assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "emotes")
    assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "quests")
    assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "macros")
    assert(mod.gridLabel:GetText():find("Macros", 1, true) ~= nil,
        "Macro tab label did not show the macro grid")
    AssertNoChatOrEmote("Cycle to macro tab")
    AssertNoMutations("Cycle to macro tab")
    assert(mod:HandlePadButton("PADRSHOULDER") == false and mod.activeGrid == "messages")
    assert(mod:HandlePadButton("PADLSHOULDER") == false and mod.activeGrid == "macros")
    mod:SwitchGrid(1)
    assert(mod.activeGrid == "messages", "SwitchGrid(1) did not cycle from macros to messages")
    mod:SwitchGrid(-1)
    assert(mod.activeGrid == "macros", "SwitchGrid(-1) did not cycle from messages to macros")
    mod:SwitchGrid(-1)
    assert(mod.activeGrid == "quests", "SwitchGrid(-1) did not step from macros to quests")
    mod:SwitchGrid(1)
    assert(mod.activeGrid == "macros", "SwitchGrid(1) did not return to macros")
    AssertNoChatOrEmote("Tab rotation")

    -- Macro grid shows saved macro names; each visible valid macro gets an
    -- independent transparent secure overlay for direct mouse execution.
    local visibleMacroButtons = 0
    local tauntButton
    for _, button in ipairs(mod.buttons or {}) do
        if button:IsShown() and button:IsVisible() then
            visibleMacroButtons = visibleMacroButtons + 1
            local text = button:GetText() or ""
            if text:find("Taunt", 1, true) then tauntButton = button end
        end
    end
    assert(visibleMacroButtons == 4, "Macro grid showed " .. visibleMacroButtons .. " buttons, expected 4")
    assert(tauntButton, "Macro grid did not show the saved Taunt macro")
    assert(mod.selected == nil, "Macro tab opened with a default selection")
    AssertSecureControls("Open macro tab")
    GuardSecureControls()
    AssertWheelGeometry("Open macro tab")
    AssertNoDefaultMacroSelection("Open macro tab without selection")
    assert(mod.buttons[1].icon:IsShown() and mod.buttons[1].icon.textureID == snapCharge.icon,
        "Macro wheel did not show the saved macro icon")
    AssertNoChatOrEmote("Opening macro tab")
    -- Multiple active overlays correspond to their own live macro indexes.
    AssertOverlayConfigured(1, 1, "Overlay slot 1")
    AssertOverlayConfigured(2, 2, "Overlay slot 2")
    AssertOverlayConfigured(3, MAX_ACCOUNT + 1, "Overlay slot 3")
    AssertOverlayConfigured(4, MAX_ACCOUNT + 2, "Overlay slot 4")
    for slot = 5, wheelSlots do AssertOverlayHidden(slot, "Unused overlay slot", true) end
    -- Opening the macro tab without a selection installs no PAD1 override.
    assert(mod:HandlePadButton("PAD1") == false,
        "PAD1 propagated on the macro tab before any macro was selected")
    assert(mod.display:IsShown(), "Unselected macro PAD1 closed the picker")
    AssertNoChatOrEmote("Unselected macro PAD1")
    -- Selecting a visible macro installs the secure binding.
    mod:MoveSelection(0, 1)
    assert(mod.selected == 1, "D-pad selection did not choose the first saved macro")
    AssertMacroReady(snapCharge, 1, "Select first macro")
    AssertNoMutations("Opening macro tab")
    -- A stale/invalid visible entry has no visible overlay while its valid
    -- neighbors remain active.
    accountMacros[1].body = "changed only overlay validation"
    mod:SyncMacroControls()
    AssertOverlayHidden(1, "Invalid visible overlay", true)
    AssertOverlayConfigured(2, 2, "Valid overlay beside invalid entry")
    AssertOverlayConfigured(3, MAX_ACCOUNT + 1, "Valid character overlay beside invalid entry")
    AssertOverlayConfigured(4, MAX_ACCOUNT + 2, "Second valid character overlay beside invalid entry")
    mod:MoveSelection(0, 1)
    assert(mod.selected == 2, "D-pad movement did not select saved slot 2")
    AssertMacroReady(snapTaunt, 2, "Selected valid macro next to invalid entry")
    accountMacros[1].body = Charge.body
    mod:SyncMacroControls()
    AssertMacroReady(snapTaunt, 2, "Restored valid macro overlay")
    AssertNoChatOrEmote("Overlay setup")
    AssertNoMutations("Overlay setup")

    -- Moving selection updates the secure selected action and PAD1 target,
    -- not chat/execution state. Horizontal D-pad input pages, not selects.
    mod:MoveSelection(1, 0)
    assert(mod.selected == 2 and mod.firstRow == 0,
        "Horizontal movement changed selection on a single-page grid")
    mod:MoveSelection(0, 1)
    assert(mod.selected == 3, "D-pad movement did not select saved slot 3")
    AssertNoChatOrEmote("Move macro selection")
    AssertMacroReady(snapPotion, MAX_ACCOUNT + 1, "Move macro selection")
    mod:MoveSelection(0, -1)
    assert(mod.selected == 2)
    AssertMacroReady(snapTaunt, 2, "Move macro selection back")

    -- Reordered live macro slots still resolve the selected saved reference.
    accountMacros = CopyList({ Taunt, Charge })
    snapTaunt = SnapshotCopy(snapTaunt)
    snapTaunt.index = 1 -- fake saved index; identity still identifies Taunt
    mod.db.macros[2] = SnapshotCopy(snapTaunt)
    assert(mod:ResolveMacro(mod.db.macros[2]) == 1,
        "Saved macro reference did not follow the reordered live slot")
    mod:SyncMacroControls()
    AssertOverlayConfigured(1, 2, "Reordered overlay slot 1")
    AssertOverlayConfigured(2, 1, "Reordered overlay slot 2")
    AssertMacroReady(mod.db.macros[2], 1, "Reordered live macro slot")
    AssertLive({ account = { Taunt, Charge }, character = { Potion, Bandage } },
        "Resolve reordered slot")
    -- Restore the original live order and saved snapshot index.
    accountMacros = CopyList({ Charge, Taunt })
    mod.db.macros[2] = SnapshotCopy(snapTaunt)
    mod.db.macros[2].index = 2
    mod:SyncMacroControls()
    AssertOverlayConfigured(1, 1, "Restored overlay slot 1")
    AssertOverlayConfigured(2, 2, "Restored overlay slot 2")
    AssertMacroReady(mod.db.macros[2], 2, "Restored live macro slot")

    -- PAD1 is propagated to the secure binding only while ready. It must not
    -- directly execute, click, send chat, or close the picker.
    sent, performed, runMacroCalls = {}, {}, {}
    assert(mod:HandlePadButton("PAD1") == true,
        "PAD1 did not propagate the secure binding while macro tab was ready")
    assert(mod:HandlePadButton("PADRSTICK") == true,
        "R3 did not propagate the secure binding while macro tab was ready")
    assert(mod.display:IsShown(), "Propagating PAD1 closed the macro picker")
    AssertNoChatOrEmote("PAD1 on ready macro tab")
    AssertNoMutations("PAD1 on ready macro tab")
    AssertMacroReady(mod.db.macros[2], 2, "After PAD1 propagation")

    local oldSendOnRelease = mod.db.sendOnRelease
    mod.db.sendOnRelease = true
    mod:HandlePadStick("Right", 1, 1, 1)
    mod:HandlePadStick("Right", 0, 0, 0)
    assert(mod.display:IsShown() and mod.selected == nil,
        "Stick release activated a macro")
    AssertNoChatOrEmote("Stick release on macro tab")
    AssertNoMutations("Stick release on macro tab")
    assert(not PAD1Binding() and not R3Binding() and not mod.macroReady,
        "Stick release left a macro confirmation binding")
    mod.db.sendOnRelease = oldSendOnRelease
    mod.selected = 2
    mod:RefreshSelection()
    AssertMacroReady(mod.db.macros[2], 2, "Reselected after stick release")

    -- Stale selected snapshot removes the override and PAD1 is handled locally.
    local originalTaunt = accountMacros[2]
    originalTaunt.body = "changed outside addon"
    mod:SyncMacroControls()
    AssertNoSelectedOverride("Selected macro became stale")
    AssertVisibleMacroOverlays("Selected macro became stale")
    AssertOverlayHidden(2, "Stale selected overlay", true)
    AssertOverlayConfigured(1, 1, "Valid overlay while selected macro stale")
    AssertOverlayConfigured(3, MAX_ACCOUNT + 1, "Valid character overlay while selected macro stale")
    AssertOverlayConfigured(4, MAX_ACCOUNT + 2, "Second character overlay while selected macro stale")
    assert(mod:HandlePadButton("PAD1") == false,
        "PAD1 propagated after the selected macro changed")
    assert(mod.display:IsShown(), "Stale macro PAD1 closed the picker")
    AssertNoChatOrEmote("Stale macro PAD1")
    originalTaunt.body = Taunt.body
    mod:SyncMacroControls()
    AssertMacroReady(mod.db.macros[2], 2, "Restored selected macro")

    -- Ambiguous duplicate live matches fail closed.
    accountMacros = CopyList({ Charge, Taunt, Taunt })
    mod:SyncMacroControls()
    AssertNoSelectedOverride("Ambiguous selected macro")
    AssertVisibleMacroOverlays("Ambiguous selected macro")
    AssertOverlayHidden(2, "Ambiguous selected overlay", true)
    assert(mod:HandlePadButton("PAD1") == false,
        "PAD1 propagated for an ambiguous selected macro")
    AssertNoChatOrEmote("Ambiguous macro PAD1")
    accountMacros = CopyList({ Charge, Taunt })
    mod:SyncMacroControls()
    AssertMacroReady(mod.db.macros[2], 2, "Resolved after ambiguity removed")

    -- Empty saved list and empty selection are not ready.
    local savedRuntimeMacros = CopyList(mod.db.macros)
    mod.db.macros = {}
    mod.selected = nil
    mod:RefreshSelection()
    mod:SyncMacroControls()
    AssertNoMacroOverride("Empty macro grid")
    AssertVisibleMacroOverlays("Empty macro grid")
    assert(mod:HandlePadButton("PAD1") == false, "PAD1 propagated on an empty macro grid")
    assert(mod.display:IsShown(), "Empty macro grid PAD1 closed the picker")
    AssertNoChatOrEmote("Empty macro grid PAD1")
    mod.db.macros = savedRuntimeMacros
    mod.selected = 2
    mod:RefreshSelection()
    mod:SyncMacroControls()
    AssertMacroReady(mod.db.macros[2], 2, "Restored macro grid")

    -- Paging reconfigures all 8 overlays using firstRow * 8, clears the
    -- selection on a page change, and keeps PAD1 aligned to the visible slot.
    local savedPageMacros = CopyList(mod.db.macros)
    local pageEntries = {}
    for i = 1, 18 do
        pageEntries[i] = SnapshotCopy(savedPageMacros[(i - 1) % #savedPageMacros + 1])
    end
    local function ShownWheelButtons()
        local count = 0
        for _, button in ipairs(mod.buttons) do
            if button:IsShown() then count = count + 1 end
        end
        return count
    end
    mod.db.macros = pageEntries
    mod.selected, mod.firstRow = 1, 0
    mod:RefreshSelection()
    assert(mod.selected == 1 and mod.firstRow == 0, "Page 1 setup did not show the first page")
    assert(mod.positionLabel:GetText() == "Page 1 / 3",
        "Page 1 position label was " .. tostring(mod.positionLabel:GetText()))
    assert(mod.previousPage:IsShown() and mod.nextPage:IsShown(),
        "Paging controls were hidden for 18 macros")
    assert(ShownWheelButtons() == wheelSlots, "Page 1 did not show all 8 wheel buttons")
    AssertMacroReady(pageEntries[1], 1, "Page 1 selected macro")
    for slot = 1, wheelSlots do
        local expected = assert(mod:ResolveMacro(pageEntries[slot]), "Page 1 slot did not resolve")
        AssertOverlayConfigured(slot, expected, "Page 1 overlay " .. slot)
    end
    assert(mod.macroActions[1]:GetAttribute("macro") == 1
        and mod.macroActions[3]:GetAttribute("macro") == MAX_ACCOUNT + 1
        and mod.macroActions[4]:GetAttribute("macro") == MAX_ACCOUNT + 2
        and mod.macroActions[8]:GetAttribute("macro") == MAX_ACCOUNT + 2,
        "First page overlays did not map to their visible saved slots")
    mod:MoveSelection(1, 0)
    assert(mod.selected == nil and mod.firstRow == 1,
        "Paging did not clear selection on page 2: selected=" .. tostring(mod.selected)
            .. " firstRow=" .. tostring(mod.firstRow))
    assert(mod.positionLabel:GetText() == "Page 2 / 3",
        "Page 2 position label was " .. tostring(mod.positionLabel:GetText()))
    assert(ShownWheelButtons() == wheelSlots, "Page 2 did not show all 8 wheel buttons")
    AssertNoDefaultMacroSelection("Page 2 without selection", 1)
    for slot = 1, wheelSlots do
        local expected = assert(mod:ResolveMacro(pageEntries[8 + slot]),
            "Page 2 slot did not resolve")
        AssertOverlayConfigured(slot, expected, "Page 2 overlay " .. slot)
    end
    assert(mod.macroActions[1]:GetAttribute("macro") == 1,
        "Second page first overlay did not map to visible saved slot 9")
    assert(mod.macroActions[8]:GetAttribute("macro") == MAX_ACCOUNT + 2,
        "Second page last overlay did not map to visible saved slot 16")
    mod:MoveSelection(0, 1)
    assert(mod.selected == 9 and mod.firstRow == 1,
        "D-pad down did not select the first slot on page 2")
    AssertMacroReady(pageEntries[9], mod:ResolveMacro(pageEntries[9]), "Page 2 first selected macro")
    assert(PAD1Binding() and PAD1Binding().target == "m_utilsQuickChatMacroAction1",
        "PAD1 did not target slot 1 on page 2")
    mod:MoveSelection(0, 99)
    assert(mod.selected == 16 and mod.firstRow == 1,
        "D-pad down did not clamp to the last slot on page 2")
    AssertMacroReady(pageEntries[16], mod:ResolveMacro(pageEntries[16]), "Page 2 last selected macro")
    assert(PAD1Binding() and PAD1Binding().target == "m_utilsQuickChatMacroAction8",
        "PAD1 did not target slot 8 on page 2")
    mod:MoveSelection(1, 0)
    assert(mod.selected == nil and mod.firstRow == 2,
        "Paging did not clear selection on the partial third page")
    assert(mod.positionLabel:GetText() == "Page 3 / 3",
        "Page 3 position label was " .. tostring(mod.positionLabel:GetText()))
    assert(ShownWheelButtons() == 2, "Partial page 3 did not show only two wheel buttons")
    AssertNoDefaultMacroSelection("Page 3 without selection", 2)
    for slot = 1, 2 do
        local expected = assert(mod:ResolveMacro(pageEntries[16 + slot]),
            "Page 3 slot did not resolve")
        AssertOverlayConfigured(slot, expected, "Page 3 overlay " .. slot)
    end
    for slot = 3, wheelSlots do AssertOverlayHidden(slot, "Page 3 unused overlay", true) end
    mod:MoveSelection(0, 1)
    assert(mod.selected == 17 and mod.firstRow == 2)
    AssertMacroReady(pageEntries[17], mod:ResolveMacro(pageEntries[17]), "Page 3 first selected macro")
    mod:MoveSelection(0, 99)
    assert(mod.selected == 18 and mod.firstRow == 2,
        "D-pad down did not clamp to the last macro on the partial page")
    AssertMacroReady(pageEntries[18], mod:ResolveMacro(pageEntries[18]), "Page 3 last selected macro")
    assert(PAD1Binding() and PAD1Binding().target == "m_utilsQuickChatMacroAction2",
        "PAD1 did not target slot 2 on the partial page")
    mod:MoveSelection(-1, 0)
    assert(mod.selected == nil and mod.firstRow == 1,
        "Paging left did not move to page 2 and clear selection")
    mod:MoveSelection(-1, 0)
    assert(mod.selected == nil and mod.firstRow == 0,
        "Paging left did not move to page 1 and clear selection")
    mod:MoveSelection(-1, 0)
    assert(mod.selected == nil and mod.firstRow == 0,
        "Paging left wrapped past the first page")
    mod:MoveSelection(0, 1)
    assert(mod.selected == 1 and mod.firstRow == 0,
        "D-pad down did not select the first slot on page 1")
    AssertMacroReady(pageEntries[1], 1, "Page 1 after paging back")
    mod:MoveSelection(-1, 0)
    assert(mod.selected == 1 and mod.firstRow == 0,
        "Paging left past the first page changed selection")
    mod:MoveSelection(1, 0)
    assert(mod.selected == nil and mod.firstRow == 1,
        "Paging right from page 1 did not clear selection")
    mod:MoveSelection(-1, 0)
    assert(mod.selected == nil and mod.firstRow == 0)
    mod:MoveSelection(0, 1)
    assert(mod.selected == 1 and mod.firstRow == 0)
    mod.nextPage.scripts.OnClick()
    assert(mod.selected == nil and mod.firstRow == 1,
        "Next page button did not page forward and clear selection")
    mod.previousPage.scripts.OnClick()
    assert(mod.selected == nil and mod.firstRow == 0,
        "Previous page button did not page back and clear selection")
    mod:MoveSelection(0, 1)
    AssertMacroReady(pageEntries[1], 1, "Page 1 after page button checks")
    mod.db.macros = savedPageMacros
    mod.selected, mod.firstRow = 2, 0
    mod:RefreshSelection()
    assert(mod.positionLabel:GetText() == "",
        "Short macro list kept a stale page label: " .. tostring(mod.positionLabel:GetText()))
    AssertMacroReady(mod.db.macros[2], 2, "Restored grid after page checks")

    -- The secure combat state driver clears the borrowed PAD1 binding and
    -- hides the action without Lua touching protected state.
    local drivers = stateDrivers[mod.macroOwner] or {}
    local combatDriver
    for state, condition in pairs(drivers) do
        if state == "combat" or (type(condition) == "string" and condition:find("[combat]", 1, true)) then
            combatDriver = condition
            break
        end
    end
    assert(combatDriver, "macroOwner did not register a combat state driver")
    local combatSnippet = FindCombatSnippet()
    assert(combatSnippet, "macroOwner state driver snippet does not clear bindings")
    combat = true
    ExecuteStateSnippet(mod.macroOwner, combatSnippet)
    AssertNoMacroOverride("Secure combat state snippet")
    local eventFrame = mod._eventFrame
    assert(eventFrame and eventFrame.scripts and eventFrame.scripts.OnEvent,
        "m_gamepad event frame unavailable")
    eventFrame.scripts.OnEvent(eventFrame, "PLAYER_REGEN_DISABLED")
    assert(insecureWrites == 0, "Combat event caused an insecure secure write")
    local combatWrites = #bindingWrites
    mod:SyncMacroControls()
    assert(#bindingWrites == combatWrites, "SyncMacroControls wrote bindings during combat")
    assert(insecureWrites == 0, "SyncMacroControls made an insecure write during combat")
    AssertNoMacroOverride("Combat sync guard")
    assert(mod:HandlePadButton("PAD1") == false, "PAD1 propagated during combat")
    assert(mod:HandlePadButton("PADRSTICK") == false, "R3 propagated during combat")
    assert(mod.display:IsShown(), "Combat macro PAD1 closed the picker")
    AssertNoChatOrEmote("Combat macro PAD1")
    beforeSaved = SavedSnapshot()
    assert(mod:RemoveMacro(1) == false and #mod.db.macros == #beforeSaved,
        "RemoveMacro mutated saved macros during combat")
    combat = false
    eventFrame.scripts.OnEvent(eventFrame, "PLAYER_REGEN_ENABLED")
    mod:SyncMacroControls()
    AssertMacroReady(mod.db.macros[2], 2, "Macro ready after combat")
    assert(mod:HandlePadButton("PAD1") == true,
        "PAD1 did not propagate after combat ended")

    -- A direct click on another visible macro overlay inspects its own
    -- protected action attributes and closes the picker on PostClick mouse-up.
    local directAction = mod.macroActions[4]
    AssertOverlayConfigured(4, MAX_ACCOUNT + 2, "Direct click overlay")
    assert(directAction ~= mod.macroAction, "Direct click test clicked the selected overlay")
    assert(type(directAction.scripts.PostClick) == "function",
        "Macro overlay does not have a PostClick handler")
    directAction.scripts.PostClick(directAction, "LeftButton", true)
    assert(mod.display:IsShown(), "Overlay PostClick down closed the picker")
    assert(mod.macroAction == mod.macroActions[2],
        "Overlay mouse-down changed the selected action")
    sent, performed = {}, {}
    directAction.scripts.PostClick(directAction, "LeftButton", false)
    assert(not mod.display:IsShown(), "Overlay PostClick up did not close the picker")
    AssertNoMacroOverride("Direct macro overlay click")
    AssertNoChatOrEmote("Direct macro overlay click")
    AssertNoMutations("Direct macro overlay click")
    directAction.scripts.PostClick(directAction, "LeftButton", false)
    assert(not mod.display:IsShown(), "Hidden picker responded to overlay PostClick")
    AssertNoMacroOverride("PostClick while picker hidden")

    -- Override restoration on popup close, tab change, and disable. Tabs
    -- reopen without a default selection and therefore without a PAD1 override.
    mod:ToggleQuickChat()
    assert(mod.display:IsShown() and mod.activeGrid == "messages")
    mod:SwitchGrid(-1)
    assert(mod.activeGrid == "macros", "Could not reopen the macro tab after direct click")
    AssertNoDefaultMacroSelection("Reopened macro tab after direct overlay click")
    mod:MoveSelection(0, 1)
    assert(mod.selected == 1)
    AssertMacroReady(mod.db.macros[1], 1, "Reopened macro tab selected macro")
    assert(mod:HandlePadButton("PAD2") == false and not mod.display:IsShown(),
        "PAD2 did not close the macro picker")
    AssertNoMacroOverride("Popup closed with PAD2")
    mod:ToggleQuickChat()
    assert(mod.display:IsShown() and mod.activeGrid == "messages")
    mod:SwitchGrid(-1)
    assert(mod.activeGrid == "macros")
    AssertNoDefaultMacroSelection("Reopened macro tab")
    mod:MoveSelection(0, 1)
    AssertMacroReady(mod.db.macros[1], 1, "Reopened macro tab after selecting a macro")
    mod:SwitchGrid(1)
    assert(mod.activeGrid == "messages")
    AssertNoMacroOverride("Tab changed away from macros")
    mod:SwitchGrid(-1)
    assert(mod.activeGrid == "macros")
    AssertNoDefaultMacroSelection("Returned to macro tab")
    mod:MoveSelection(0, 1)
    AssertMacroReady(mod.db.macros[1], 1, "Returned to macro tab after selecting a macro")
    mod:HandlePadButton("PADLSHOULDER")
    assert(mod.activeGrid == "quests")
    AssertNoMacroOverride("Shoulder changed away from macros")
    mod:HandlePadButton("PADRSHOULDER")
    assert(mod.activeGrid == "macros")
    AssertNoDefaultMacroSelection("Shoulder returned to macros")
    mod:MoveSelection(0, 1)
    AssertMacroReady(mod.db.macros[1], 1, "Selected macro before disabling")
    assert(addon:DisableModule("m_gamepad", true), "Disable failed on macro tab")
    AssertNoMacroOverride("Disable on macro tab")
    assert(not mod.display:IsShown(), "Disable left the Quick Chat frame shown")
    assert(addon:EnableModule("m_gamepad", true), "Re-enable after macro tab disable failed")
    AssertNoMacroOverride("Disabled module")
    GuardSecureControls()
    assert(insecureWrites == 0, "Runtime macro test made an insecure secure write")
    AssertNoMutations("Runtime macro tab")
    AssertNoChatOrEmote("Runtime macro tab")
end)

-- Clean up even if an assertion failed, preserving the caller's state.
combat = false
secure = false
if mod.db then
    if hadMacrosField then mod.db.macros = savedMacrosField else mod.db.macros = nil end
end
mod.activeGrid = savedGrid
mod.selected = savedSelected
mod.firstRow = savedFirstRow
mod.channel, mod.recipient = savedChannel, savedRecipient
mod.channelChosen, mod.targetRecipient = savedChannelChosen, savedTargetRecipient
if mod.display then
    if savedEnabled then
        if not mod.enabled then pcall(addon.EnableModule, addon, "m_gamepad", true) end
    elseif mod.enabled then
        pcall(addon.DisableModule, addon, "m_gamepad", true)
    end
end
if mod.db then mod.db.enabled = savedDBEnabled end
if mod.display then
    if savedShown and mod.enabled then mod.display:Show() else mod.display:Hide() end
end
if mod.RefreshSelection then pcall(mod.RefreshSelection, mod) end
if mod.RefreshChannel then pcall(mod.RefreshChannel, mod) end
if mod.SyncMacroControls then pcall(mod.SyncMacroControls, mod) end
local unguardedFrames = {}
local function UnguardFrame(frame)
    if not frame or unguardedFrames[frame] then return end
    unguardedFrames[frame] = true
    UnguardMacroAction(frame)
end
UnguardFrame(mod.macroOwner)
UnguardFrame(mod.macroAction)
if mod.macroActions then
    for _, action in ipairs(mod.macroActions) do UnguardFrame(action) end
end
if mod.macroOwner then bindings[mod.macroOwner] = nil end
if mod.macroOwner then mod.macroOwner.bindings = nil end
mod.macroOwner, mod.macroAction = savedMacroOwner, savedMacroAction
mod.macroActions = savedMacroActions
mod.macroActive, mod.macroCombat = savedMacroActive, savedMacroCombat
mod.macroReady, mod.macroIndex = savedMacroReady, savedMacroIndex
_G.m_utilsQuickChatMacroAction = savedMacroActionGlobal
mod.editorGrid, mod.editIndex = savedEditorGrid, savedEditIndex
mod.editorSelections = savedEditorSelections
mod.macroDraft = savedMacroDraft
if mod.presetStatus and savedPresetStatus and mod.presetStatus.SetText then
    mod.presetStatus:SetText(savedPresetStatus)
end
if mod.RefreshPresetEditor then pcall(mod.RefreshPresetEditor, mod) end
mod.questOffset, mod.questNeedsSelection = savedQuestOffset, savedQuestNeedsSelection
mod.questDataRequests, mod.questUnavailable = savedQuestDataRequests, savedQuestUnavailable
mod.quests, mod.objectiveQuestID = savedQuests, savedObjectiveQuestID
mod.whisperSenders, mod.lastTarget = savedWhisperSenders, savedLastTarget

chatInfo.SendChatMessage = oldSend
chatInfo.PerformEmote = oldPerform
for _, name in ipairs(globalNames) do _G[name] = savedGlobals[name] end
if not ok then error(err, 0) end
