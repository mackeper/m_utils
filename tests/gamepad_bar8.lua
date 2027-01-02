local mod, addon = ...
local wasEnabled, savedOptIn = mod.enabled, mod.db.enabled
if not wasEnabled then assert(addon:EnableModule(mod, true)) end
local owner, display = mod.bar8Owner, mod.bar8Display
local action = owner:GetFrameRef("action")
local savedGamePad, savedActionBar = C_GamePad, C_ActionBar
local savedSlots = mod.db.macroWheelSlots
local savedWheel, savedRelease = mod.db.macroWheels, mod.db.sendOnRelease
local saved = {}
for _, name in ipairs({ "GetCursorInfo", "ClearCursor", "PickupMacro", "GetNumMacros", "GetMacroInfo", "GetActionInfo",
    "C_Spell", "C_Item", "ForeverControllerTweaks" }) do saved[name] = _G[name] or false end
local savedEditorGrid = mod.editorGrid
local savedLegacyMacros = mod.db.macros
local savedStickIndex = owner:GetAttribute("right-stick-index")
local savedCombat = InCombatLockdown
local function SetSlots(list)
    for i = 1, 12 do owner:SetAttribute("kind1-" .. i, nil) end
    for _, i in ipairs(list) do
        owner:SetAttribute("kind1-" .. i, "spell")
        owner:SetAttribute("value1-" .. i, i)
    end
end
local driven = {}
local stick = { x = 0, y = 0, len = 0 }
local state = { sticks = { { len = 1, x = -1, y = 0 }, stick } }
local testMath = setmetatable({ atan2 = math.atan2 or function(y, x) return math.atan(y, x) end }, { __index = math })
local env = {
    math = testMath,
    GetGamePadState = function() return state end,
    newtable = function(...) return { ... } end,
    ipairs = ipairs,
    RegisterStateDriver = function(frame, state) driven[frame] = state end,
    UnregisterStateDriver = function(frame) driven[frame] = nil end,
}

local function RunSnippet(body, frame, button, down, ...)
    assert(not body:find("function") and not body:find("[{}]"), "Forbidden restricted syntax")
    local chunk = assert(load("return function(self, button, down, control, ...)\n" .. body .. "\nend",
        "Bar 8 secure handler", "t", env))
    return chunk()(frame, button, down, owner, ...)
end

local bindings = {}
owner.ClearBindings = function() bindings = {} end
owner.ClearBinding = function(_, key) bindings[key] = nil end
owner.SetBindingClick = function(_, priority, key, target, button)
    assert(priority)
    bindings[key] = { target = target, button = button }
end
owner.RunAttribute = function(frame, name, ...) return RunSnippet(frame:GetAttribute(name), frame, nil, nil, ...) end
owner.CallMethod = function(frame, method, ...) frame[method](frame, ...) end

local function Click(button, down)
    RunSnippet(owner:GetAttribute("_onclick"), owner, button, down)
end

local function Press(key, down)
    local binding = assert(bindings[key], "Missing binding for " .. key)
    if binding.target == owner then
        Click(binding.button, down)
        return
    end
    assert(binding.target == action and action.secureWrap.header == owner)
    local allow, post = RunSnippet(action.secureWrap.pre, action, binding.button, down)
    if allow == false then return end
    assert(action:GetAttribute("type") == "spell")
    local slot = action:GetAttribute("spell")
    if post then RunSnippet(action.secureWrap.post, action, binding.button, down) end
    return slot
end

local function SendOwnerClick(buttonName)
    Click(buttonName, true)
    Click(buttonName, false)
end

local function AssertNoSelection(context)
    local selected = owner:GetAttribute("keyboard-selected")
    assert(selected == nil or selected == 0,
        (context or "Macro Wheel selection") .. " was not cleared: " .. tostring(selected))
end

local function AssertMouseTargetsCleared(context)
    for i = 1, 96 do
        local mouse = owner:GetFrameRef("mouse" .. i)
        assert(mouse:GetAttribute("type") == nil and not mouse:IsShown(),
            (context or "Macro Wheel") .. " left mouse target " .. i .. " armed")
    end
end

local function OpenWheel()
    if owner:GetAttribute("open") then SendOwnerClick("Cancel") end
    Click("LeftButton", true)
    assert(owner:GetAttribute("open") and display:IsShown(), "Macro Wheel did not open")
end

local function ClickAction(frame, buttonName, down)
    local wrapper = frame.secureWrap
    assert(wrapper and wrapper.script == "OnClick" and wrapper.header == owner,
        "Missing secure click wrapper")
    local allow, post = RunSnippet(wrapper.pre, frame, buttonName, down)
    if allow == false then return nil end
    local executed = frame:GetAttribute("type") == "spell" and frame:GetAttribute("spell") or nil
    if post then RunSnippet(wrapper.post, frame, buttonName, down) end
    return executed
end

local function HasBinding(target, buttonName)
    for _, binding in pairs(bindings) do
        if binding.target == target and binding.button == buttonName then return true end
    end
    return false
end

local ticker = owner:GetFrameRef("ticker")
local function Tick()
    if driven[ticker] ~= "tick" then return end
    env.newstate = 1
    RunSnippet(ticker:GetAttribute("_onstate-tick"), ticker)
    assert(ticker:GetAttribute("state-tick") == 0, "The ticker did not rearm")
end

local function Aim(slot, len)
    local angle = (slot - 1) * 2 * math.pi / 12
    len = len or 1
    stick.x, stick.y, stick.len = math.sin(angle) * len, math.cos(angle) * len, len
end

local function CenterStickAndHide()
    stick.x, stick.y, stick.len = 0, 0, 0
    display.scripts.OnUpdate(display)
end

local ok, err = pcall(function()
    for _, font in ipairs(display.fonts) do
        assert(font.textHeight == 14, "Macro Wheel text was not enlarged")
    end
    C_GamePad = {
        StickIndexToConfigName = function(index) return ({ [0] = "Left", "Right", "Camera" })[index] end,
        GetDeviceMappedState = function() return state end,
    }
    mod.db.macroWheels, mod.db.sendOnRelease = { {} }, nil
    C_Spell = { GetSpellTexture = function(id) return 1000 + id end, GetSpellName = function(id) return "Spell " .. id end }
    GetNumMacros = function() return 0, 0 end
    mod:ApplyMacroWheel()
    SetSlots({ 1, 3, 9, 12 })
    InCombatLockdown = function() return false end
    mod._eventFrame.scripts.OnEvent(mod._eventFrame, "GAME_PAD_ACTIVE_CHANGED")
    assert(owner:GetAttribute("right-stick-index") == 2, "Prototype did not map the physical right stick")
    InCombatLockdown = function() return true end

    Click("LeftButton", true)
    assert(display:IsShown())
    assert(Press("PAD1", false) == nil and display:IsShown(), "Centered stick used an action")
    stick.x, stick.y, stick.len = math.sin(math.pi / 3), math.cos(math.pi / 3), 1
    assert(Press("PAD1", true) == nil and display:IsShown(), "Confirm fired on key down")
    assert(Press("PAD1", false) == 3 and next(bindings) == nil)
    assert(display:IsShown(), "Wheel hid before the right stick centered")
    stick.x, stick.y, stick.len = 0.3, 0, 0.3
    display.scripts.OnUpdate(display)
    assert(display:IsShown(), "Wheel hid before the stick was centered")
    stick.x, stick.len = 0.1, 0.1
    display.scripts.OnUpdate(display)
    assert(not display:IsShown(), "Centered right stick did not hide the confirmed wheel")

    Click("LeftButton", true)
    assert(not bindings.PADDLEFT and not bindings.PADDRIGHT, "Macro Wheel still borrows D-pad paging")
    Press("PADRTRIGGER", true)
    stick.x, stick.y, stick.len = math.sin(11 * math.pi / 6), math.cos(11 * math.pi / 6), 1
    assert(Press("PADRSTICK", false) == 12 and display:IsShown() and next(bindings) == nil)
    local connectedState = state
    state = nil
    display.scripts.OnUpdate(display)
    assert(not display:IsShown(), "Wheel lingered after controller disconnect")
    state = connectedState

    stick.x, stick.y, stick.len = 0, 0, 0
    Click("LeftButton", true)
    stick.len = 1
    stick.x, stick.y = math.sin(math.pi / 6), math.cos(math.pi / 6)
    assert(Press("PAD1", false) == nil and display:IsShown(), "Empty slot used an action")
    Press("PADRTRIGGER", true)
    Press("PADLTRIGGER", true)
    Press("PAD2", true)
    assert(not display:IsShown() and next(bindings) == nil, "B did not clear the wheel bindings")
    Click("LeftButton", true)
    Press("ESCAPE", true)
    assert(not display:IsShown() and next(bindings) == nil, "Escape did not clear the wheel bindings")
    Click("LeftButton", true)
    Click("LeftButton", true)
    assert(not display:IsShown() and next(bindings) == nil, "Opener did not close the wheel")

    -- Keyboard navigation uses secure owner buttons; old page keys are suppressed.
    OpenWheel()
    for _, name in ipairs({ "KeyPrevious", "KeyNext" }) do
        assert(HasBinding(owner, name), "Macro Wheel did not bind owner button " .. name)
    end
    assert(HasBinding(action, "Keyboard"), "Macro Wheel did not bind keyboard confirmation")
    assert(bindings.UP.button == "KeyPrevious" and bindings.DOWN.button == "KeyNext")
    assert(bindings.LEFT.button == "WheelPrevious" and bindings.RIGHT.button == "WheelNext")
    assert(bindings.ENTER.button == "Keyboard")
    Press("RIGHT", true)
    AssertNoSelection("Right")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 1)

    -- Navigation skips empty slots across all twelve Bar 8 slots and wraps.
    OpenWheel(0)
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 1)
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 3,
        "KeyNext did not skip an empty slot")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 9,
        "KeyNext did not skip to the next occupied slot")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 12,
        "KeyNext did not skip empty slots")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 1,
        "KeyNext did not wrap to the first occupied slot")
    SendOwnerClick("KeyPrevious")
    assert(owner:GetAttribute("keyboard-selected") == 12,
        "KeyPrevious did not wrap to the last occupied slot")
    SendOwnerClick("KeyPrevious")
    assert(owner:GetAttribute("keyboard-selected") == 9)
    SendOwnerClick("KeyPrevious")
    assert(owner:GetAttribute("keyboard-selected") == 3,
        "KeyPrevious did not skip to the occupied slot")
    SendOwnerClick("KeyPrevious")
    assert(owner:GetAttribute("keyboard-selected") == 1)
    SendOwnerClick("KeyPrevious")
    assert(owner:GetAttribute("keyboard-selected") == 12)

    -- Cancellation clears bindings, selection, and the armed action.
    assert(next(bindings) ~= nil)
    SendOwnerClick("Cancel")
    assert(not owner:GetAttribute("open") and not display:IsShown(), "Cancel did not close the wheel")
    for i = 1, 12 do assert(not owner:GetFrameRef("mouse" .. i):IsShown()) end
    AssertNoSelection("Cancel")
    assert(next(bindings) == nil, "Cancel did not clear bindings")
    assert(action:GetAttribute("type") == nil,
        "Cancel did not clear the action")
    AssertMouseTargetsCleared("Cancel")
    SendOwnerClick("KeyNext")
    AssertNoSelection("Closed navigation")
    assert(not owner:GetAttribute("open") and next(bindings) == nil,
        "Closed wheel handled a navigation click")

    OpenWheel(0)
    SetSlots({})
    SendOwnerClick("KeyNext")
    AssertNoSelection("Empty action bar")
    assert(Press("ENTER", false) == nil and owner:GetAttribute("open"),
        "An empty action bar executed an action")
    SetSlots({ 1, 3, 9, 12 })
    SendOwnerClick("Cancel")

    -- Keyboard confirmation executes the selected slot on key-up, ignoring the stick.
    OpenWheel(0)
    SendOwnerClick("KeyNext")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 3)
    stick.x, stick.y, stick.len = 0, 1, 1
    assert(ClickAction(action, "Keyboard", true) == nil and owner:GetAttribute("open"),
        "Keyboard confirmation fired on key-down")
    assert(ClickAction(action, "Keyboard", false) == 3,
        "Keyboard confirmation did not use the keyboard selection instead of the stick")
    assert(not display:IsShown(),
        "Keyboard confirmation did not hide the wheel immediately with a deflected stick")
    assert(not owner:GetAttribute("open"), "Keyboard confirmation did not close the wheel")
    AssertNoSelection("Keyboard confirmation")
    assert(next(bindings) == nil, "Keyboard confirmation did not clear bindings")
    assert(action:GetAttribute("type") == nil,
        "Keyboard confirmation did not clear the action")

    OpenWheel()
    SendOwnerClick("KeyNext")
    SendOwnerClick("KeyNext")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 9)
    stick.x, stick.y, stick.len = 0, 0, 0
    local connected = state
    state = nil
    assert(ClickAction(action, "Keyboard", true) == nil)
    assert(ClickAction(action, "Keyboard", false) == 9,
        "Keyboard confirmation required a connected controller")
    state = connected
    CenterStickAndHide()

    OpenWheel(0)
    stick.x, stick.y, stick.len = 0, 1, 1
    assert(ClickAction(action, "Keyboard", false) == nil and owner:GetAttribute("open"),
        "Keyboard confirmation without a selection fell back to the stick")
    SendOwnerClick("Cancel")

    -- Gamepad LeftButton confirmation still resolves the stick wedge.
    stick.x, stick.y, stick.len = 0, 0, 0
    OpenWheel(0)
    SendOwnerClick("KeyNext")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 3)
    stick.x, stick.y, stick.len = 0, 1, 1
    assert(ClickAction(action, "LeftButton", true) == nil)
    assert(ClickAction(action, "LeftButton", false) == 1,
        "Gamepad confirmation used the keyboard selection instead of the stick")
    assert(not owner:GetAttribute("open"))
    assert(display:IsShown(), "Gamepad confirmation hid before the right stick centered")
    AssertNoSelection("Gamepad confirmation")
    CenterStickAndHide()
    assert(not display:IsShown(), "Centered right stick did not hide the gamepad-confirmed wheel")

    -- Secure mouse targets map to all occupied slots.
    local mouseButtons = {}
    for i = 1, 12 do
        local button = assert(owner:GetFrameRef("mouse" .. i), "Missing mouse frame ref " .. i)
        assert(type(button.template) == "string"
            and button.template:find("SecureActionButtonTemplate", 1, true),
            "Mouse target " .. i .. " is not a secure button")
        assert(button.secureWrap and button.secureWrap.script == "OnClick"
            and button.secureWrap.header == owner,
            "Mouse target " .. i .. " is missing its secure wrapper")
        mouseButtons[i] = button
    end
    local function ClickMouse(button, buttonName)
        local down = ClickAction(button, buttonName or "LeftButton", true)
        local up = ClickAction(button, buttonName or "LeftButton", false)
        return down or up
    end
    OpenWheel(0)
    assert(not owner:GetFrameRef("page-previous") and not owner:GetFrameRef("page-next"))
    assert(ClickMouse(mouseButtons[1], "RightButton") == nil and owner:GetAttribute("open"),
        "Right-clicking a mouse target used an action")
    SendOwnerClick("Cancel")

    OpenWheel(0)
    stick.x, stick.y, stick.len = 1, 0, 1
    assert(ClickMouse(mouseButtons[1]) == 1,
        "Mouse confirmation did not use the clicked target with a deflected stick")
    assert(not display:IsShown(),
        "Mouse confirmation did not hide the wheel immediately with a deflected stick")
    assert(not owner:GetAttribute("open"), "Mouse confirmation did not close the wheel")
    AssertNoSelection("Mouse confirmation")
    assert(next(bindings) == nil, "Mouse confirmation did not clear bindings")
    AssertMouseTargetsCleared("Mouse confirmation")
    CenterStickAndHide()

    for i = 1, 12 do
        OpenWheel()
        local expected = i
        local slot = ClickMouse(mouseButtons[i])
        if owner:GetAttribute("kind1-" .. expected) then
            assert(slot == expected, "Mouse target " .. i
                .. " executed " .. tostring(slot) .. " instead of " .. expected)
            assert(not owner:GetAttribute("open"), "Mouse action did not close the wheel")
            AssertNoSelection("Mouse action")
            assert(next(bindings) == nil, "Mouse action did not clear bindings")
        else
            assert(slot == nil, "Empty mouse target " .. i .. " executed slot " .. tostring(slot))
            assert(owner:GetAttribute("open"), "Empty mouse click closed the wheel")
            assert(action:GetAttribute("type") == nil, "Empty mouse click armed an action")
            SendOwnerClick("Cancel")
        end
        CenterStickAndHide()
    end
    assert(not owner:GetAttribute("open") and next(bindings) == nil and not display:IsShown(),
        "Mouse targets left the wheel open")

    -- All twelve directions resolve to their exact secure action, including in combat.
    SetSlots({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 })
    for i = 1, 12 do
        OpenWheel()
        local angle = (i - 1) * 2 * math.pi / 12
        stick.x, stick.y, stick.len = math.sin(angle), math.cos(angle), 1
        assert(Press("PAD1", false) == i, "Secure stick target " .. i .. " used the wrong action")
        assert(not owner:GetAttribute("open") and next(bindings) == nil)
        AssertMouseTargetsCleared("Secure stick confirmation")
        CenterStickAndHide()
        OpenWheel()
        assert(ClickMouse(mouseButtons[i]) == i, "Secure mouse target " .. i .. " used the wrong action")
        assert(not owner:GetAttribute("open") and next(bindings) == nil)
    end
    -- Letting the stick go uses the slot, in combat too, without a press.
    for i = 1, 12 do
        OpenWheel()
        Aim(i)
        local x, y = stick.x, stick.y
        local keys = {}
        if y > 0.5 then keys[#keys + 1] = "PADRSTICKUP" elseif y < -0.5 then keys[#keys + 1] = "PADRSTICKDOWN" end
        if x > 0.5 then keys[#keys + 1] = "PADRSTICKRIGHT" elseif x < -0.5 then keys[#keys + 1] = "PADRSTICKLEFT" end
        for _, key in ipairs(keys) do assert(Press(key, true) == nil, "A stick push used an action") end
        stick.x, stick.y, stick.len = 0, 0, 0
        assert(Press(keys[1], false) == i, "Releasing the stick did not use slot " .. i)
        assert(not owner:GetAttribute("open") and next(bindings) == nil and not driven[ticker]
            and SecureStateDriverManager:GetAttribute("updatetime") == 0.2, "Release did not clean up")
        assert(not display:IsShown())
    end

    -- Moving to the next slot without a key event: the ticker follows, and the way back does not change it.
    OpenWheel()
    assert(SecureStateDriverManager:GetAttribute("updatetime") == 0.05)
    Aim(1)
    Press("PADRSTICKUP", true)
    Aim(2)
    Tick()
    Aim(4, 0.35)
    Tick()
    assert(Press("PADRSTICKUP", false) == 2, "Release used the slot from the first push")
    CenterStickAndHide()

    -- The state driver's timer is shared: a faster rate set by another addon must survive the wheel.
    SecureStateDriverManager:SetAttribute("updatetime", 0.02)
    OpenWheel()
    assert(SecureStateDriverManager:GetAttribute("updatetime") == 0.02, "The wheel slowed the shared timer")
    SendOwnerClick("Cancel")
    assert(SecureStateDriverManager:GetAttribute("updatetime") == 0.02, "The wheel reset the shared timer")
    SecureStateDriverManager:SetAttribute("updatetime", 0.1)
    OpenWheel()
    SendOwnerClick("Cancel")
    assert(SecureStateDriverManager:GetAttribute("updatetime") == 0.1, "The shared timer was not restored")
    SecureStateDriverManager:SetAttribute("updatetime", nil)

    -- Rolling around the rim releases keys without letting go.
    OpenWheel()
    Aim(1)
    Press("PADRSTICKUP", true)
    Aim(3)
    Press("PADRSTICKRIGHT", true)
    Aim(4)
    assert(Press("PADRSTICKUP", false) == nil and owner:GetAttribute("open"), "Rolling the stick used an action")
    Aim(4, 0.4)
    assert(Press("PADRSTICKRIGHT", false) == 4)
    CenterStickAndHide()

    -- A diagonal let go slowly releases its last key well away from the center.
    OpenWheel()
    Aim(2)
    Press("PADRSTICKUP", true)
    Press("PADRSTICKRIGHT", true)
    Aim(2, 0.7)
    assert(Press("PADRSTICKRIGHT", false) == nil and owner:GetAttribute("open"))
    assert(Press("PADRSTICKUP", false) == 2)
    CenterStickAndHide()

    -- A stick already pushed as the wheel opens does nothing until it centers or points elsewhere.
    Aim(1)
    OpenWheel()
    Tick()
    stick.x, stick.y, stick.len = 0, 0, 0
    assert(Press("PADRSTICKUP", false) == nil and owner:GetAttribute("open"), "The starting direction used an action")
    Aim(1)
    Press("PADRSTICKUP", true)
    stick.x, stick.y, stick.len = 0, 0, 0
    assert(Press("PADRSTICKUP", false) == 1)
    CenterStickAndHide()

    -- Empty slots keep the wheel open, and a selection whose release never came is dropped.
    SetSlots({ 1 })
    OpenWheel()
    Aim(4)
    Press("PADRSTICKRIGHT", true)
    CenterStickAndHide()
    assert(Press("PADRSTICKRIGHT", false) == nil and owner:GetAttribute("open"), "An empty slot closed the wheel")
    Aim(1)
    Tick()
    stick.x, stick.y, stick.len = 0, 0, 0
    Tick()
    assert(owner:GetAttribute("aimed") == 1)
    Tick()
    assert(owner:GetAttribute("aimed") == nil, "A lost release left a selection")
    SendOwnerClick("Cancel")

    -- The stick-key CVar is on only while the wheel is up, and the player's value comes back.
    local AXIS = "GamePadStickAxisButtons"
    assert(C_CVar.GetCVar(AXIS) == "0" and mod.db.stickAxisSaved == nil)
    OpenWheel()
    assert(C_CVar.GetCVar(AXIS) == "1" and mod.db.stickAxisSaved == "0", "Stick keys were not enabled")
    SendOwnerClick("Cancel")
    assert(C_CVar.GetCVar(AXIS) == "0" and mod.db.stickAxisSaved == nil, "Stick keys were not restored")
    C_CVar.SetCVar(AXIS, "1")
    OpenWheel()
    SendOwnerClick("Cancel")
    assert(C_CVar.GetCVar(AXIS) == "1", "Another owner's stick keys were turned off")
    C_CVar.SetCVar(AXIS, "0")
    -- In combat, never drop a layout that Forever Controller Tweaks cannot apply again.
    ForeverControllerTweaks = { Remap = { Outputs = function() return {} end } }
    OpenWheel()
    assert(C_CVar.GetCVar(AXIS) == "0", "Changing the CVar in combat would drop the controller layout")
    SendOwnerClick("Cancel")
    ForeverControllerTweaks = nil

    -- With the setting off, the stick only selects.
    InCombatLockdown = function() return false end
    mod.db.sendOnRelease = false
    mod:ApplyMacroWheel()
    OpenWheel()
    assert(not bindings.PADRSTICKUP and not driven[ticker] and C_CVar.GetCVar(AXIS) == "0")
    SendOwnerClick("Cancel")
    mod.db.sendOnRelease = nil

    -- Action Bar 8 is imported once; the wheel then has its own list.
    local macros = { [1] = { "Burst", 77, "/cast A" }, [2] = { "Other", 78, "/cast B" } }
    GetNumMacros = function() return #macros, 0 end
    GetMacroInfo = function(i) if macros[i] then return macros[i][1], macros[i][2], macros[i][3] end end
    C_Item = { GetItemIconByID = function(id) return 2000 + id end, GetItemNameByID = function(id) return "Item " .. id end }
    C_ActionBar = { GetActionText = function(slot) return slot == 171 and "Burst" or nil end }
    local bar = {}
    GetActionInfo = function(slot) if bar[slot] then return bar[slot][1], bar[slot][2] end end
    mod.db.macroWheels = nil
    mod:ImportBar8(false)
    assert(mod.db.macroWheels == nil, "Unloaded action slots were imported as an empty wheel")
    bar = { [169] = { "spell", 5 }, [170] = { "item", 6 }, [171] = { "macro", 999 } }
    mod._eventFrame.scripts.OnEvent(mod._eventFrame, "PLAYER_ENTERING_WORLD")
    local function AssertSlot(i, kind, value)
        assert(owner:GetAttribute("kind1-" .. i) == kind and owner:GetAttribute("value1-" .. i) == value,
            "Wrong secure action in slot " .. i .. ": " .. tostring(owner:GetAttribute("value1-" .. i)))
    end
    AssertSlot(1, "spell", 5)
    AssertSlot(2, "item", "item:6")
    AssertSlot(3, "macro", 1)
    bar = { [172] = { "spell", 7 } }
    mod:ImportBar8(true)
    assert(mod.db.macroWheels[1][4] == nil, "Action Bar 8 was imported again")

    -- Macros are followed when they move, are edited or are renamed.
    table.insert(macros, 1, { "Added", 79, "/dance" })
    local function MacrosChanged() mod._eventFrame.scripts.OnEvent(mod._eventFrame, "UPDATE_MACROS") end
    MacrosChanged()
    AssertSlot(3, "macro", 2)
    macros[2][3] = "/cast C"
    MacrosChanged()
    macros[2][1] = "Renamed"
    MacrosChanged()
    AssertSlot(3, "macro", 2)
    assert(mod.db.macroWheels[1][3].name == "Renamed")
    local removed = table.remove(macros, 2)
    MacrosChanged()
    AssertSlot(3, nil, nil)
    macros[3] = removed
    MacrosChanged()
    AssertSlot(3, "macro", 3)

    -- The settings panel drags actions in, out and between slots without touching action bars.
    local cursor
    GetCursorInfo = function() if cursor then return table.unpack(cursor, 1, 4) end end
    ClearCursor = function() cursor = nil end
    PickupMacro = function(i) cursor = { "macro", i } end
    C_Spell.PickupSpell = function(id) cursor = { "spell", 1, "spell", id } end
    C_Item.PickupItem = function(id) cursor = { "item", id } end
    local legacyMacros = { { name = "Previously saved" } }
    mod.db.macros = legacyMacros
    mod:SelectEditorGrid("actions")
    assert(mod.bar8Settings:IsShown() and not mod.editorScroll:IsShown())
    assert(#mod.bar8Settings.buttons == 12, "Settings must expose all twelve slots")
    local buttons = mod.bar8Settings.buttons
    assert(buttons[1].icon.textureID == 1005 and buttons[2].icon.textureID == 2006
        and buttons[3].icon.textureID == 77 and buttons[4].icon.textureID == nil, "Settings icons are wrong")
    buttons[1].scripts.OnClick(buttons[1])
    AssertSlot(1, "spell", 5)
    cursor = { "spell", 3, "spell", 8 }
    buttons[1].scripts.OnReceiveDrag(buttons[1])
    AssertSlot(1, "spell", 8)
    assert(cursor and cursor[4] == 5, "Drop did not hand back the replaced action")
    buttons[12].scripts.OnClick(buttons[12])
    AssertSlot(12, "spell", 5)
    assert(cursor == nil)
    buttons[2].scripts.OnDragStart(buttons[2])
    AssertSlot(2, nil, nil)
    assert(cursor[1] == "item" and cursor[2] == 6)
    buttons[3].scripts.OnClick(buttons[3])
    AssertSlot(3, "item", "item:6")
    assert(cursor[1] == "macro" and cursor[2] == 3)
    buttons[2].scripts.OnClick(buttons[2])
    AssertSlot(2, "macro", 3)
    cursor = { "money", 5 }
    buttons[2].scripts.OnClick(buttons[2])
    AssertSlot(2, "macro", 3)
    assert(cursor, "An unsupported cursor was cleared")
    cursor = { "item", 9 }
    InCombatLockdown = function() return true end
    buttons[1].scripts.OnReceiveDrag(buttons[1])
    buttons[12].scripts.OnDragStart(buttons[12])
    AssertSlot(1, "spell", 8)
    AssertSlot(12, "spell", 5)
    mod.bar8Settings.scripts.OnEvent(mod.bar8Settings, "PLAYER_REGEN_DISABLED")
    assert(buttons[1].icon.desaturated and mod.bar8Settings.status:GetText():find("combat", 1, true))
    InCombatLockdown = function() return false end
    mod.bar8Settings.scripts.OnEvent(mod.bar8Settings, "PLAYER_REGEN_ENABLED")
    assert(not buttons[1].icon.desaturated, "Settings stayed locked after combat")

    -- Without dragging: click a slot, then an action in the list beside the wheel. The highest rank is listed once.
    local settings, search = mod.bar8Settings, addon.SpellSearch
    local savedIDs, savedInfo, savedItem = search.SpellbookIDs, search.SpellInfo, buttons[12].icon.textureID
    search.SpellbookIDs = function() return { 40, 41, 42 } end
    search.SpellInfo = function(id) return id == 42 and "Arcane Shot" or "Serpent Sting", 1 end
    cursor = nil
    buttons[5].scripts.OnClick(buttons[5])
    settings.sourceTabs[1].scripts.OnClick()
    assert(buttons[5].highlighted and not buttons[12].highlighted and settings.status:GetText():find("Slot 5", 1, true))
    assert(settings.actions[1].entry.id == 42 and settings.actions[2].entry.id == 41 and not settings.actions[3])
    settings.actions[2].scripts.OnClick(settings.actions[2])
    AssertSlot(5, "spell", 41)
    assert(settings.actions[2].nameLabel:GetText() == "Serpent Sting"
        and buttons[5].nameLabel:GetText() == C_Spell.GetSpellName(41), "Icons do not show their names")
    assert(mod.db.macroWheels[1][5].name == nil, "The list's label was saved with the action")
    assert(mod:GetConfigStatus() == "1 of 4 wheels in use")
    settings.sourceTabs[3].scripts.OnClick()
    assert(settings.actions[1].entry.type == "macro" and settings.actions[1].configNext() == buttons[5])
    InCombatLockdown = function() return true end
    settings.actions[1].scripts.OnClick(settings.actions[1])
    settings.emptyButton.scripts.OnClick()
    AssertSlot(5, "spell", 41)
    InCombatLockdown = function() return false end
    settings.emptyButton.scripts.OnClick()
    AssertSlot(5, nil, nil)
    assert(buttons[5].nameLabel:GetText() == "")
    search.SpellbookIDs, search.SpellInfo = savedIDs, savedInfo
    assert(buttons[12].icon.textureID == savedItem)

    -- On a controller the D-pad follows the ring and never leaves it, and the slot in focus is the one that is filled.
    do
        local function Index(button)
            for i, other in ipairs(buttons) do if other == button then return i end end
        end
        local function Hold(slot, direction)
            for _ = 1, 12 do
                local target = Index(buttons[slot].configMove(direction))
                assert(target and target <= mod:GetMacroWheelSlots(1), "The D-pad left the wheel")
                if target == slot then return slot end
                slot = target
            end
            error("Holding " .. direction .. " never stopped")
        end
        for _, slots in ipairs({ 4, 6, 8, 10, 12 }) do
            mod:SetMacroWheelSlots(1, slots)
            for slot = 1, slots do
                assert(Hold(slot, "up") == 1 and Hold(slot, "down") == slots / 2 + 1, "Up or Down stopped early")
                Hold(slot, "left")
                Hold(slot, "right")
            end
        end
        assert(Hold(1, "left") == 10 and Hold(1, "right") == 4 and Hold(10, "right") == 4)
        assert(buttons[12].configMove("left") == buttons[11] and buttons[10].configMove("left") == buttons[10])

        buttons[7].configFocus()
        assert(mod.editSlot == 7 and buttons[7].highlighted and buttons[2].configEntry() == buttons[7])
        assert(settings.actions[1].configMove("left") == buttons[7] and settings.actions[1].configMove("down") == nil)
        assert(buttons[7].configNext() == settings.actions[1] and buttons[7].configBack() == settings.wheelTabs[1])
        settings.actions[1]:Hide()
        assert(buttons[7].configNext() == settings.sourceTabs[3], "An empty list could not be left for another")
        settings.actions[1]:Show()
        assert(buttons[7].configStep(-1) == buttons[7] and mod.editWheel == 4)
        assert(buttons[7].configStep(1) == buttons[7] and mod.editWheel == 1)
    end

    -- Each wheel is edited, named and opened separately.
    cursor = { "spell", 1, "spell", 20 }
    mod.bar8Settings.wheelTabs[2].scripts.OnClick(mod.bar8Settings.wheelTabs[2])
    assert(buttons[1].icon.textureID == nil, "Wheel 2 showed the actions of wheel 1")
    buttons[1].scripts.OnClick(buttons[1])
    AssertSlot(1, "spell", 8)
    assert(owner:GetAttribute("value2-1") == 20 and mod.db.macroWheels[2][1].id == 20)
    local nameEdit = mod.bar8Settings.nameEdit
    nameEdit:SetFocus()
    nameEdit:SetText(" Mounts ")
    mod.bar8Settings.wheelTabs[1].scripts.OnClick(mod.bar8Settings.wheelTabs[1])
    assert(mod:GetMacroWheelName(2) == "Mounts" and mod:GetMacroWheelName(1) == "Macro Wheel"
        and nameEdit:GetText() == "" and mod.bar8Settings.wheelTabs[2].text == "Mounts",
        "Selecting another wheel lost or misplaced the name")
    for i = 2, 4 do
        assert(_G["BINDING_NAME_CLICK m_utilsBar8WheelOpen:Wheel" .. i] == "Open Macro Wheel " .. i)
    end

    CenterStickAndHide()
    Click("Wheel2", true)
    assert(display:IsShown() and owner:GetAttribute("wheel") == 2 and display.fonts[1].text == "Mounts")
    Aim(1)
    assert(Press("PAD1", false) == 20, "Wheel 2 used another wheel's action")
    CenterStickAndHide()
    Click("LeftButton", true)
    Click("Wheel2", true)
    assert(owner:GetAttribute("open") and owner:GetAttribute("wheel") == 2 and display:IsShown()
        and C_CVar.GetCVar(AXIS) == "1", "Another opener did not replace the open wheel")
    Click("Wheel2", true)
    assert(not owner:GetAttribute("open") and not display:IsShown() and C_CVar.GetCVar(AXIS) == "0",
        "A wheel's own opener did not close it")
    Click("LeftButton", true)
    Aim(1)
    assert(Press("PAD1", false) == 8, "Wheel 1 did not keep its own action")
    CenterStickAndHide()

    -- Each wheel has its own number of slots; the stick, keyboard, mouse and settings follow it.
    local slider = settings.slotsSlider
    assert(slider.value == 12)
    slider:SetValue(6)
    assert(mod.db.macroWheelSlots[1] == 6 and owner:GetAttribute("slots1") == 6 and owner:GetAttribute("slots2") == 12)
    AssertSlot(12, nil, nil)
    assert(mod.db.macroWheels[1][12].id == 5, "Removing slots deleted an action")
    assert(buttons[6]:IsShown() and not buttons[7]:IsShown() and settings.status:GetText():find("hidden", 1, true)
        and settings.dial.textureID:find("WheelBackground6", 1, true), "Settings do not show six slots")
    for i = 1, 6 do mod.db.macroWheels[1][i] = { type = "spell", id = 100 + i } end
    mod:ApplyMacroWheel()
    InCombatLockdown = function() return true end
    for i = 1, 6 do
        local angle = (i - 1) * math.pi / 3
        Click("LeftButton", true)
        stick.x, stick.y, stick.len = math.sin(angle), math.cos(angle), 1
        assert(Press("PAD1", false) == 100 + i, "Six-slot stick target " .. i .. " used the wrong action")
        CenterStickAndHide()
        Click("LeftButton", true)
        local mouse = owner:GetFrameRef("mouse" .. i)
        assert(mouse:IsShown() and math.abs(mouse.point[4] - 150 * math.sin(angle)) < 0.001
            and math.abs(mouse.point[5] - 150 * math.cos(angle)) < 0.001, "Click target " .. i .. " is misplaced")
        assert(ClickAction(mouse, "LeftButton", false) == 100 + i)
        CenterStickAndHide()
    end
    Click("LeftButton", true)
    assert(not owner:GetFrameRef("mouse7"):IsShown())
    SendOwnerClick("KeyPrevious")
    assert(owner:GetAttribute("keyboard-selected") == 6)
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 1, "Keyboard selection did not wrap at six slots")
    Click("Wheel2", true)
    assert(not owner:GetFrameRef("mouse1"):IsShown() and owner:GetFrameRef("mouse13"):IsShown()
        and owner:GetFrameRef("mouse24"):IsShown(), "Another wheel kept the click targets of the first")
    Click("Wheel2", true)
    mod:SetMacroWheelSlots(1, 8)
    assert(mod:GetMacroWheelSlots(1) == 6, "Slots changed in combat")
    InCombatLockdown = function() return false end
    settings.wheelTabs[2].scripts.OnClick(settings.wheelTabs[2])
    assert(slider.value == 12 and mod:GetMacroWheelSlots(1) == 6, "Selecting a wheel changed its slots")
    settings.wheelTabs[1].scripts.OnClick(settings.wheelTabs[1])
    assert(slider.value == 6)
    slider:SetValue(12)
    AssertSlot(12, "spell", 5)

    -- The Quest Item Wheel fills itself, and can use its nearest item without aiming.
    do
        local savedCollect, found = mod.CollectQuestItems, {}
        mod.CollectQuestItems = function()
            local copy = {}
            for i, entry in ipairs(found) do copy[i] = entry end
            return copy
        end
        -- The secure action is an item here, which Press does not expect.
        local function Use(key, down)
            local binding = assert(bindings[key])
            local allow = RunSnippet(action.secureWrap.pre, action, binding.button, down)
            if allow == false then return end
            assert(action:GetAttribute("type") == "item")
            local item = action:GetAttribute("item")
            RunSnippet(action.secureWrap.post, action, binding.button, down)
            CenterStickAndHide()
            return item
        end
        local function Open()
            owner.scripts.PreClick(owner, "QuestItems", true)
            Click("QuestItems", true)
        end
        local function Center() return display.fonts[2].text end
        CenterStickAndHide()
        Open()
        assert(owner:GetAttribute("wheel") == 5 and owner:GetAttribute("slots5") == 4 and display.fonts[1].text
            == "Quest Item Wheel" and Center() == "No usable quest items", "Empty quest wheel is not explained")
        Use("PAD1", true)
        assert(not Use("PAD1", false) and owner:GetAttribute("open"), "An empty quest wheel used something")
        found = { { type = "item", id = 501, quest = "Near quest", distance = 12.4 }, { type = "item", id = 502 } }
        mod:RefreshBagWheels()
        assert(owner:GetAttribute("value5-1") == nil, "Items changed while their wheel was open")
        Open()
        assert(not owner:GetAttribute("open"), "The opener did not close the quest wheel")

        Open()
        assert(owner:GetAttribute("value5-1") == "item:501" and owner:GetAttribute("kind5-3") == nil)
        assert(Center():find("Nearest", 1, true) and Center():find("Near quest", 1, true) and Center():find("12 yd", 1, true),
            "The nearest item is not described: " .. tostring(Center()))
        assert(not Use("PAD1", false) and owner:GetAttribute("open"), "Releasing the opener's button used an item")
        for _, key in ipairs({ "PAD1", "PADRSTICK", "ENTER" }) do
            if not owner:GetAttribute("open") then Open() end
            assert(not Use(key, true))
            assert(Use(key, false) == "item:501", key .. " did not use the nearest item")
        end
        -- Another selection wins, and pointing at an empty slot uses nothing.
        Open()
        SendOwnerClick("KeyNext"); SendOwnerClick("KeyNext")
        Use("PAD1", true)
        assert(not Use("PAD1", false), "A used the nearest item although the keyboard selected another")
        Use("ENTER", true)
        assert(Use("ENTER", false) == "item:502")
        Open()
        stick.x, stick.y, stick.len = 0, -1, 1
        Use("PAD1", true)
        assert(not Use("PAD1", false) and owner:GetAttribute("open"), "Pointing at an empty slot used the nearest item")
        SendOwnerClick("Cancel")
        CenterStickAndHide()

        -- Combat keeps the items; the last change is just before it.
        found = { found[2] }
        mod._eventFrame.scripts.OnEvent(mod._eventFrame, "PLAYER_REGEN_DISABLED")
        assert(owner:GetAttribute("value5-1") == "item:502", "Items were not refreshed as combat started")
        InCombatLockdown = function() return true end
        found = {}
        Open()
        assert(owner:GetAttribute("value5-1") == "item:502" and Center():find("First", 1, true))
        Use("PAD1", true)
        assert(Use("PAD1", false) == "item:502", "The quest wheel did not work in combat")
        InCombatLockdown = function() return false end
        for i = 1, 14 do found[i] = { type = "item", id = 600 + i } end
        mod:RefreshBagWheels()
        assert(owner:GetAttribute("slots5") == 12 and owner:GetAttribute("value5-12") == "item:612"
            and owner:GetAttribute("value5-13") == nil)
        assert(mod.db.macroWheels[5] == nil and #settings.wheelTabs == 4, "The quest wheel was saved or is editable")
        found = {}
        mod:RefreshBagWheels()
        mod.CollectQuestItems = savedCollect

        -- The Macro Wheels still need a selection.
        Click("LeftButton", true)
        assert(not Press("PAD1", true) and not Press("PAD1", false) and owner:GetAttribute("open"),
            "A Macro Wheel used an action without a selection")
        SendOwnerClick("Cancel")
        CenterStickAndHide()
    end

    -- L1/R1 and Left/Right go to the other Macro Wheels that have actions, in combat too.
    do
        local savedNames, savedWheelSlots = mod.db.macroWheelNames, mod.db.macroWheelSlots
        mod.db.macroWheelNames, mod.db.macroWheelSlots = { [2] = "Mounts" }, { [4] = 6 }
        -- Wheel 3 is empty, and wheel 4 has six slots.
        mod.db.macroWheels = { { { type = "spell", id = 11 } }, { { type = "spell", id = 21 }, { type = "spell", id = 22 } },
            {}, { { type = "spell", id = 41 } } }
        mod:ApplyMacroWheel()
        InCombatLockdown = function() return true end
        local function Shown(wheel)
            assert(owner:GetAttribute("wheel") == wheel and owner:GetAttribute("open") and display:IsShown(),
                "Expected wheel " .. wheel .. ", got " .. tostring(owner:GetAttribute("wheel")))
            for i = 1, 96 do
                local first = (wheel - 1) * 12
                assert(owner:GetFrameRef("mouse" .. i):IsShown()
                    == (i > first and i <= first + owner:GetAttribute("slots" .. wheel)), "Wrong click target " .. i)
            end
        end
        CenterStickAndHide()
        Click("LeftButton", true)
        Shown(1)
        assert(display.fonts[4].text:find("Macro Wheel 4", 1, true) and display.fonts[5].text:find("Mounts", 1, true),
            "The neighboring wheels are not named")
        SendOwnerClick("KeyNext")
        Press("PADRSHOULDER", true); Press("PADRSHOULDER", false)
        Shown(2)
        assert(display.fonts[1].text == "Mounts")
        AssertNoSelection("Switching wheels")
        Press("RIGHT", true)
        Shown(4)
        Press("PADRSHOULDER", true)
        Shown(1)
        Press("PADLSHOULDER", true)
        Shown(4)
        Press("LEFT", true)
        Shown(2)
        Aim(2)
        assert(Press("PAD1", false) == 22, "The new wheel did not use its own action")
        assert(next(bindings) == nil)
        AssertMouseTargetsCleared("Switched wheel")
        CenterStickAndHide()

        -- A stick already tilted when switching uses nothing until it points elsewhere.
        Click("LeftButton", true)
        Aim(1)
        Press("PADRSTICKUP", true)
        Press("PADRSHOULDER", true)
        Tick()
        stick.x, stick.y, stick.len = 0, 0, 0
        assert(Press("PADRSTICKUP", false) == nil and owner:GetAttribute("open"), "Release after switching used an action")
        Aim(2)
        Press("PADRSTICKUP", true)
        stick.x, stick.y, stick.len = 0, 0, 0
        assert(Press("PADRSTICKUP", false) == 22, "The stick did not work after switching")
        CenterStickAndHide()

        -- The Macro Wheels are not in the row of the Quest Item Wheel, and a single wheel stays where it is.
        Click("QuestItems", true)
        Press("PADRSHOULDER", true)
        Shown(5)
        assert(display.fonts[4].text == "" and display.fonts[5].text == "")
        SendOwnerClick("Cancel")
        InCombatLockdown = function() return false end
        mod.db.macroWheels = { { { type = "spell", id = 11 } }, {}, {}, {} }
        mod:ApplyMacroWheel()
        Click("LeftButton", true)
        Press("PADLSHOULDER", true)
        Shown(1)
        assert(display.fonts[4].text == "" and display.fonts[5].text == "", "An empty wheel was offered")
        SendOwnerClick("Cancel")
        mod.db.macroWheelNames, mod.db.macroWheelSlots = savedNames, savedWheelSlots
    end

    -- The Item Wheel has the other usable items, and L1/R1 go between it and the Quest Item Wheel, in combat too.
    do
        local savedQuest, savedUsable = mod.CollectQuestItems, mod.CollectUsableItems
        local quest, usable = { { type = "item", id = 503, quest = "Quest" } }, {}
        mod.CollectQuestItems = function() return quest end
        mod.CollectUsableItems = function() return usable end
        local function Open(button)
            owner.scripts.PreClick(owner, button, true)
            Click(button, true)
        end
        local function Shown(wheel, name)
            assert(owner:GetAttribute("open") and owner:GetAttribute("wheel") == wheel and display.fonts[1].text == name,
                "Expected " .. name .. ", got " .. tostring(display.fonts[1].text))
        end
        CenterStickAndHide()
        Open("Items")
        Shown(6, "Item Wheel")
        assert(display.fonts[2].text == "No usable items")
        SendOwnerClick("Cancel")
        for i = 1, 14 do usable[i] = { type = "item", id = 500 + i } end
        Open("Items")
        assert(owner:GetAttribute("value6-2") == "item:502" and owner:GetAttribute("value6-3") == "item:504"
            and owner:GetAttribute("value6-12") == "item:513" and owner:GetAttribute("value7-1") == "item:514"
            and owner:GetAttribute("kind7-2") == nil and owner:GetAttribute("kind8-1") == nil, "Wrong items on the wheels")
        InCombatLockdown = function() return true end
        Press("PADLSHOULDER", true)
        Shown(5, "Quest Item Wheel")
        assert(display.fonts[4].text:find("Item Wheel 2", 1, true) and display.fonts[5].text:find("Item Wheel", 1, true))
        Press("RIGHT", true)
        Shown(6, "Item Wheel")
        -- Nothing is used without a selection.
        local binding = bindings.PAD1
        local function A(down)
            return RunSnippet(action.secureWrap.pre, action, binding.button, down) ~= false
                and action:GetAttribute("item") or nil
        end
        assert(not A(true) and not A(false), "The Item Wheel used an item without a selection")
        Press("PADRSHOULDER", true)
        Shown(7, "Item Wheel 2")
        assert(owner:GetFrameRef("mouse73"):IsShown() and not owner:GetFrameRef("mouse61"):IsShown())
        Aim(1)
        A(true)
        assert(A(false) == "item:514", "Item Wheel 2 used the wrong item")
        SendOwnerClick("Cancel")
        AssertMouseTargetsCleared("Item Wheel")
        CenterStickAndHide()
        InCombatLockdown = function() return false end
        for i = 1, 50 do usable[i] = { type = "item", id = 700 + i } end
        mod:RefreshBagWheels()
        assert(owner:GetAttribute("value8-12") == "item:736" and owner:GetAttribute("first8") == 5)
        quest, usable = {}, {}
        mod:RefreshBagWheels()
        mod.CollectQuestItems, mod.CollectUsableItems = savedQuest, savedUsable
        assert(_G["BINDING_NAME_CLICK m_utilsBar8WheelOpen:Items"] == "Open Item Wheel")
    end

    -- Settings saved with a single wheel become the first of four.
    mod.db.macroWheels, mod.db.macroWheel = nil, { { type = "spell", id = 30 } }
    mod:ImportBar8(false)
    mod:ApplyMacroWheel()
    AssertSlot(1, "spell", 30)
    assert(mod.db.macroWheel == nil and #mod.db.macroWheels == 4 and owner:GetAttribute("kind2-1") == nil)
    mod.db.macroWheelNames = nil
    mod:SelectEditorGrid("messages")
    assert(not mod.bar8Settings:IsShown() and mod.editorScroll:IsShown(), "Editor did not restore messages")
    mod:SelectEditorGrid("macros")
    assert(mod.editorGrid == "messages" and mod.db.macros == legacyMacros,
        "Removed macro editor was accessible or legacy assignments changed")

    for i = 1, 12 do
        local mouse = owner:GetFrameRef("mouse" .. i)
        mouse:SetAttribute("type", "spell")
    end
    mod:DisableBar8Prototype()
    AssertMouseTargetsCleared("Disable")
    mod:EnableBar8Prototype()
    assert(owner:GetAttribute("enabled") == true,
        "Disable check did not restore the Macro Wheel prototype")
end)

RunSnippet(owner:GetAttribute("close"), owner)
owner.ClearBindings, owner.ClearBinding, owner.SetBindingClick, owner.RunAttribute, owner.CallMethod = nil, nil, nil, nil, nil
C_GamePad, C_ActionBar, InCombatLockdown = savedGamePad, savedActionBar, savedCombat
for name, value in pairs(saved) do _G[name] = value or nil end
mod.db.macroWheels, mod.db.sendOnRelease = savedWheel, savedRelease
mod.db.macroWheelSlots = savedSlots
mod:ApplyMacroWheel()
mod.db.macros = savedLegacyMacros
if mod.editorGrid ~= savedEditorGrid then mod:SelectEditorGrid(savedEditorGrid or "messages") end
owner:SetAttribute("right-stick-index", savedStickIndex)
owner:SetAttribute("wheel", 1)
if not wasEnabled then assert(addon:DisableModule(mod, true)) end
mod.db.enabled = savedOptIn
assert(ok, err)
