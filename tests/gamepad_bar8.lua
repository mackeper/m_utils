local mod, addon = ...
local wasEnabled, savedOptIn = mod.enabled, mod.db.enabled
if not wasEnabled then assert(addon:EnableModule(mod, true)) end
local owner, display = mod.bar8Owner, mod.bar8Display
local action = owner:GetFrameRef("action")
local savedGamePad, savedActionBar = C_GamePad, C_ActionBar
local savedCursor, savedPickup, savedPlace = GetCursorInfo, PickupAction, PlaceAction
local savedEditorGrid = mod.editorGrid
local savedLegacyMacros = mod.db.macros
local savedStickIndex = owner:GetAttribute("right-stick-index")
local savedCombat = InCombatLockdown
local actions = { [169] = true, [171] = true, [177] = true, [180] = true }
local stick = { x = 0, y = 0, len = 0 }
local state = { sticks = { { len = 1, x = -1, y = 0 }, stick } }
local testMath = setmetatable({ atan2 = math.atan2 or function(y, x) return math.atan(y, x) end }, { __index = math })
local env = {
    math = testMath,
    GetGamePadState = function() return state end,
    HasAction = function(slot) return actions[slot] == true end,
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
owner.RunAttribute = function(frame, name, ...) RunSnippet(frame:GetAttribute(name), frame, nil, nil, ...) end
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
    assert(action:GetAttribute("type") == "action")
    local slot = action:GetAttribute("action")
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
    for i = 1, 8 do
        local mouse = owner:GetFrameRef("mouse" .. i)
        assert(mouse:GetAttribute("type") == nil and mouse:GetAttribute("action") == nil,
            (context or "Macro Wheel") .. " left mouse target " .. i .. " armed")
    end
end

local function OpenWheel(page)
    if owner:GetAttribute("open") then SendOwnerClick("Cancel") end
    Click("LeftButton", true)
    assert(owner:GetAttribute("open") and display:IsShown(), "Macro Wheel did not open")
    if page == 1 then SendOwnerClick("PageNext") end
    assert(owner:GetAttribute("page") == (page or 0), "Macro Wheel opened on the wrong page")
end

local function ClickAction(frame, buttonName, down)
    local wrapper = frame.secureWrap
    assert(wrapper and wrapper.script == "OnClick" and wrapper.header == owner,
        "Missing secure click wrapper")
    local allow, post = RunSnippet(wrapper.pre, frame, buttonName, down)
    if allow == false then return nil end
    local executed = frame:GetAttribute("type") == "action" and frame:GetAttribute("action") or nil
    if post then RunSnippet(wrapper.post, frame, buttonName, down) end
    return executed
end

local function HasBinding(target, buttonName)
    for _, binding in pairs(bindings) do
        if binding.target == target and binding.button == buttonName then return true end
    end
    return false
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
    C_ActionBar = { GetActionTexture = function(slot) return actions[slot] and 1000 + slot end }
    InCombatLockdown = function() return false end
    mod._eventFrame.scripts.OnEvent(mod._eventFrame, "GAME_PAD_ACTIVE_CHANGED")
    assert(owner:GetAttribute("right-stick-index") == 2, "Prototype did not map the physical right stick")
    InCombatLockdown = function() return true end

    Click("LeftButton", true)
    assert(display:IsShown() and owner:GetAttribute("page") == 0)
    assert(Press("PAD1", false) == nil and display:IsShown(), "Centered stick used an action")
    stick.x, stick.y, stick.len = 1, 0, 1
    assert(Press("PAD1", true) == nil and display:IsShown(), "Confirm fired on key down")
    assert(Press("PAD1", false) == 171 and next(bindings) == nil)
    assert(display:IsShown(), "Wheel hid before the right stick centered")
    stick.x, stick.len = 0.1, 0.1
    display.scripts.OnUpdate(display)
    assert(display:IsShown(), "Wheel hid before the stick was fully centered")
    stick.x, stick.len = 0, 0
    display.scripts.OnUpdate(display)
    assert(not display:IsShown(), "Centered right stick did not hide the confirmed wheel")

    Click("LeftButton", true)
    assert(not bindings.PADDLEFT and not bindings.PADDRIGHT, "Macro Wheel still borrows D-pad paging")
    Press("PADRTRIGGER", true)
    assert(owner:GetAttribute("page") == 1)
    stick.x, stick.y, stick.len = 0, -1, 1
    assert(Press("PADRSTICK", false) == nil and display:IsShown(), "Invalid wedge used a slot beyond Bar 8")
    stick.x, stick.y = 1, -1
    assert(Press("PADRSTICK", false) == 180 and display:IsShown() and next(bindings) == nil)
    local connectedState = state
    state = nil
    display.scripts.OnUpdate(display)
    assert(not display:IsShown(), "Wheel lingered after controller disconnect")
    state = connectedState

    Click("LeftButton", true)
    stick.x, stick.y = 1, 1
    assert(Press("PAD1", false) == nil and display:IsShown(), "Empty slot used an action")
    Press("PADRTRIGGER", true)
    Press("PADLTRIGGER", true)
    assert(owner:GetAttribute("page") == 0)
    Press("PAD2", true)
    assert(not display:IsShown() and next(bindings) == nil, "B did not clear the wheel bindings")
    Click("LeftButton", true)
    Press("ESCAPE", true)
    assert(not display:IsShown() and next(bindings) == nil, "Escape did not clear the wheel bindings")
    Click("LeftButton", true)
    Click("LeftButton", true)
    assert(not display:IsShown() and next(bindings) == nil, "Opener did not close the wheel")

    -- Keyboard selection and paging use explicit secure owner buttons.
    OpenWheel(0)
    for _, name in ipairs({ "KeyPrevious", "KeyNext", "PagePrevious", "PageNext" }) do
        assert(HasBinding(owner, name), "Macro Wheel did not bind owner button " .. name)
    end
    assert(HasBinding(action, "Keyboard"), "Macro Wheel did not bind keyboard confirmation")
    assert(bindings.UP.button == "KeyPrevious" and bindings.DOWN.button == "KeyNext")
    assert(bindings.LEFT.button == "PagePrevious" and bindings.RIGHT.button == "PageNext")
    assert(bindings.ENTER.button == "Keyboard")
    SendOwnerClick("PageNext")
    assert(owner:GetAttribute("page") == 1, "PageNext did not move to page 2")
    AssertNoSelection("PageNext")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 177 and owner:GetAttribute("page") == 1,
        "KeyNext did not select the first occupied slot on page 2")
    SendOwnerClick("PagePrevious")
    assert(owner:GetAttribute("page") == 0, "PagePrevious did not move to page 1")
    AssertNoSelection("PagePrevious")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 169 and owner:GetAttribute("page") == 0,
        "KeyNext did not select from page 1 after paging back")

    -- Navigation skips empty slots across all twelve Bar 8 slots and wraps.
    OpenWheel(0)
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 169 and owner:GetAttribute("page") == 0)
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 171 and owner:GetAttribute("page") == 0,
        "KeyNext did not skip an empty slot")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 177 and owner:GetAttribute("page") == 1,
        "KeyNext did not skip to the occupied slot on page 2")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 180 and owner:GetAttribute("page") == 1,
        "KeyNext did not skip empty slots on page 2")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 169 and owner:GetAttribute("page") == 0,
        "KeyNext did not wrap to the first occupied slot")
    SendOwnerClick("KeyPrevious")
    assert(owner:GetAttribute("keyboard-selected") == 180 and owner:GetAttribute("page") == 1,
        "KeyPrevious did not wrap to the last occupied slot")
    SendOwnerClick("KeyPrevious")
    assert(owner:GetAttribute("keyboard-selected") == 177 and owner:GetAttribute("page") == 1)
    SendOwnerClick("KeyPrevious")
    assert(owner:GetAttribute("keyboard-selected") == 171 and owner:GetAttribute("page") == 0,
        "KeyPrevious did not skip to the occupied slot on page 1")
    SendOwnerClick("KeyPrevious")
    assert(owner:GetAttribute("keyboard-selected") == 169 and owner:GetAttribute("page") == 0)
    SendOwnerClick("KeyPrevious")
    assert(owner:GetAttribute("keyboard-selected") == 180 and owner:GetAttribute("page") == 1)

    -- Cancellation clears bindings, selection, and the armed action.
    assert(next(bindings) ~= nil)
    SendOwnerClick("Cancel")
    assert(not owner:GetAttribute("open") and not display:IsShown(), "Cancel did not close the wheel")
    for i = 1, 8 do assert(not owner:GetFrameRef("mouse" .. i):IsShown()) end
    assert(not owner:GetFrameRef("page-previous"):IsShown() and not owner:GetFrameRef("page-next"):IsShown())
    AssertNoSelection("Cancel")
    assert(next(bindings) == nil, "Cancel did not clear bindings")
    assert(action:GetAttribute("type") == nil and action:GetAttribute("action") == nil,
        "Cancel did not clear the action")
    AssertMouseTargetsCleared("Cancel")
    SendOwnerClick("KeyNext")
    AssertNoSelection("Closed navigation")
    assert(not owner:GetAttribute("open") and next(bindings) == nil,
        "Closed wheel handled a navigation click")

    OpenWheel(0)
    actions[169], actions[171], actions[177], actions[180] = nil, nil, nil, nil
    SendOwnerClick("KeyNext")
    AssertNoSelection("Empty action bar")
    assert(Press("ENTER", false) == nil and owner:GetAttribute("open"),
        "An empty action bar executed an action")
    actions[169], actions[171], actions[177], actions[180] = true, true, true, true
    SendOwnerClick("Cancel")

    -- Keyboard confirmation executes the selected slot on key-up, ignoring the stick.
    OpenWheel(0)
    SendOwnerClick("KeyNext")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 171)
    stick.x, stick.y, stick.len = 0, 1, 1
    assert(ClickAction(action, "Keyboard", true) == nil and owner:GetAttribute("open"),
        "Keyboard confirmation fired on key-down")
    assert(ClickAction(action, "Keyboard", false) == 171,
        "Keyboard confirmation did not use the keyboard selection instead of the stick")
    assert(not display:IsShown(),
        "Keyboard confirmation did not hide the wheel immediately with a deflected stick")
    assert(not owner:GetAttribute("open"), "Keyboard confirmation did not close the wheel")
    AssertNoSelection("Keyboard confirmation")
    assert(next(bindings) == nil, "Keyboard confirmation did not clear bindings")
    assert(action:GetAttribute("type") == nil and action:GetAttribute("action") == nil,
        "Keyboard confirmation did not clear the action")

    OpenWheel(1)
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 177 and owner:GetAttribute("page") == 1)
    stick.x, stick.y, stick.len = 0, 0, 0
    local connected = state
    state = nil
    assert(ClickAction(action, "Keyboard", true) == nil)
    assert(ClickAction(action, "Keyboard", false) == 177,
        "Keyboard confirmation required a connected controller")
    state = connected
    CenterStickAndHide()

    OpenWheel(0)
    stick.x, stick.y, stick.len = 0, 1, 1
    assert(ClickAction(action, "Keyboard", false) == nil and owner:GetAttribute("open"),
        "Keyboard confirmation without a selection fell back to the stick")
    SendOwnerClick("Cancel")

    -- Gamepad LeftButton confirmation still resolves the stick wedge.
    OpenWheel(0)
    SendOwnerClick("KeyNext")
    SendOwnerClick("KeyNext")
    assert(owner:GetAttribute("keyboard-selected") == 171)
    stick.x, stick.y, stick.len = 0, 1, 1
    assert(ClickAction(action, "LeftButton", true) == nil)
    assert(ClickAction(action, "LeftButton", false) == 169,
        "Gamepad confirmation used the keyboard selection instead of the stick")
    assert(not owner:GetAttribute("open"))
    assert(display:IsShown(), "Gamepad confirmation hid before the right stick centered")
    AssertNoSelection("Gamepad confirmation")
    CenterStickAndHide()
    assert(not display:IsShown(), "Centered right stick did not hide the gamepad-confirmed wheel")

    -- Secure mouse targets map to occupied slots on the current page.
    local mouseButtons = {}
    for i = 1, 8 do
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
    local previousPage, nextPage = owner:GetFrameRef("page-previous"), owner:GetFrameRef("page-next")
    assert(previousPage:IsShown() and nextPage:IsShown())
    RunSnippet(nextPage.secureWrap.pre, nextPage, "LeftButton", true)
    assert(owner:GetAttribute("page") == 1, "Mouse next page did not change page")
    RunSnippet(previousPage.secureWrap.pre, previousPage, "LeftButton", true)
    assert(owner:GetAttribute("page") == 0, "Mouse previous page did not change page")
    assert(ClickMouse(mouseButtons[1], "RightButton") == nil and owner:GetAttribute("open"),
        "Right-clicking a mouse target used an action")
    SendOwnerClick("Cancel")

    OpenWheel(0)
    stick.x, stick.y, stick.len = 1, 0, 1
    assert(ClickMouse(mouseButtons[1]) == 169,
        "Mouse confirmation did not use the clicked target with a deflected stick")
    assert(not display:IsShown(),
        "Mouse confirmation did not hide the wheel immediately with a deflected stick")
    assert(not owner:GetAttribute("open"), "Mouse confirmation did not close the wheel")
    AssertNoSelection("Mouse confirmation")
    assert(next(bindings) == nil, "Mouse confirmation did not clear bindings")
    AssertMouseTargetsCleared("Mouse confirmation")
    CenterStickAndHide()

    for page = 0, 1 do
        for i = 1, 8 do
            OpenWheel(page)
            local expected = 169 + page * 8 + i - 1
            local occupied = expected <= 180 and actions[expected] == true
            local slot = ClickMouse(mouseButtons[i])
            if occupied then
                assert(slot == expected, "Mouse target " .. i .. " on page " .. (page + 1)
                    .. " executed " .. tostring(slot) .. " instead of " .. expected)
                assert(not owner:GetAttribute("open"), "Mouse action did not close the wheel")
                AssertNoSelection("Mouse action")
                assert(next(bindings) == nil, "Mouse action did not clear bindings")
            else
                assert(slot == nil, "Empty mouse target " .. i .. " on page " .. (page + 1)
                    .. " executed slot " .. tostring(slot))
                assert(owner:GetAttribute("open"), "Empty mouse click closed the wheel")
                assert(action:GetAttribute("type") ~= "action", "Empty mouse click armed an action")
                SendOwnerClick("Cancel")
            end
            CenterStickAndHide()
        end
    end
    assert(not owner:GetAttribute("open") and next(bindings) == nil and not display:IsShown(),
        "Mouse targets left the wheel open")

    -- The settings panel edits the live Bar 8 slots, not a separate saved list.
    InCombatLockdown = function() return false end
    local cursor, picked, placed = "new spell", {}, {}
    local slotContents = { [169] = "old spell", [180] = "macro" }
    C_ActionBar.GetActionTexture = function(slot) return slotContents[slot] end
    GetCursorInfo = function() return cursor end
    PickupAction = function(slot)
        picked[#picked + 1] = slot
        cursor, slotContents[slot] = slotContents[slot], nil
    end
    PlaceAction = function(slot)
        placed[#placed + 1] = slot
        cursor, slotContents[slot] = slotContents[slot], cursor
    end
    local legacyMacros = { { name = "Previously saved" } }
    mod.db.macros = legacyMacros
    mod:SelectEditorGrid("actions")
    assert(mod.bar8Settings:IsShown() and not mod.editorScroll:IsShown())
    assert(#mod.bar8Settings.buttons == 12, "Settings must expose all twelve action slots")
    for i, button in ipairs(mod.bar8Settings.buttons) do
        assert(button.actionSlot == 168 + i, "Wrong action slot " .. i)
    end
    local first, last = mod.bar8Settings.buttons[1], mod.bar8Settings.buttons[12]
    assert(first.icon.textureID == "old spell" and last.icon.textureID == "macro",
        "Settings did not display live action icons")
    first.scripts.OnReceiveDrag(first)
    assert(placed[1] == 169 and slotContents[169] == "new spell" and cursor == "old spell",
        "Drop did not preserve the displaced action on the cursor")
    cursor = nil
    first.scripts.OnClick(first)
    assert(#placed == 1, "Click with empty cursor unexpectedly modified the bar")
    last.scripts.OnDragStart(last)
    assert(picked[1] == 180 and cursor == "macro" and slotContents[180] == nil,
        "Drag did not pick up the live action")
    first.scripts.OnClick(first)
    assert(placed[2] == 169 and slotContents[169] == "macro" and cursor == "new spell",
        "Click did not swap the picked-up action")
    slotContents[180] = "external update"
    mod.bar8Settings.scripts.OnEvent(mod.bar8Settings, "ACTIONBAR_SLOT_CHANGED", 180)
    assert(last.icon.textureID == "external update", "Settings did not refresh after a bar change")
    cursor = "item"
    InCombatLockdown = function() return true end
    first.scripts.OnReceiveDrag(first)
    last.scripts.OnDragStart(last)
    first.scripts.OnClick(first)
    assert(#placed == 2 and #picked == 1 and cursor == "item", "Combat allowed editing Bar 8")
    mod.bar8Settings.scripts.OnEvent(mod.bar8Settings, "PLAYER_REGEN_DISABLED")
    assert(first.icon.desaturated and mod.bar8Settings.status:GetText():find("combat", 1, true))
    InCombatLockdown = function() return false end
    mod.bar8Settings.scripts.OnEvent(mod.bar8Settings, "PLAYER_REGEN_ENABLED")
    assert(not first.icon.desaturated, "Settings stayed locked after combat")
    mod:SelectEditorGrid("messages")
    assert(not mod.bar8Settings:IsShown() and mod.editorScroll:IsShown(), "Editor did not restore messages")
    mod:SelectEditorGrid("macros")
    assert(mod.editorGrid == "messages" and mod.db.macros == legacyMacros,
        "Removed macro editor was accessible or legacy assignments changed")

    for i = 1, 8 do
        local mouse = owner:GetFrameRef("mouse" .. i)
        mouse:SetAttribute("type", "action")
        mouse:SetAttribute("action", 169)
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
GetCursorInfo, PickupAction, PlaceAction = savedCursor, savedPickup, savedPlace
mod.db.macros = savedLegacyMacros
if mod.editorGrid ~= savedEditorGrid then mod:SelectEditorGrid(savedEditorGrid or "messages") end
owner:SetAttribute("right-stick-index", savedStickIndex)
if not wasEnabled then assert(addon:DisableModule(mod, true)) end
mod.db.enabled = savedOptIn
assert(ok, err)
