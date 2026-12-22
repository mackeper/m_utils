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
end)

RunSnippet(owner:GetAttribute("close"), owner)
owner.ClearBindings, owner.SetBindingClick, owner.RunAttribute, owner.CallMethod = nil, nil, nil, nil
C_GamePad, C_ActionBar, InCombatLockdown = savedGamePad, savedActionBar, savedCombat
GetCursorInfo, PickupAction, PlaceAction = savedCursor, savedPickup, savedPlace
mod.db.macros = savedLegacyMacros
if mod.editorGrid ~= savedEditorGrid then mod:SelectEditorGrid(savedEditorGrid or "messages") end
owner:SetAttribute("right-stick-index", savedStickIndex)
if not wasEnabled then assert(addon:DisableModule(mod, true)) end
mod.db.enabled = savedOptIn
assert(ok, err)
