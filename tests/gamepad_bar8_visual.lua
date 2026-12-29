local mod, addon = ...
assert(mod, "gamepad_bar8_visual test requires the m_gamepad module")
assert(addon, "gamepad_bar8_visual test requires the m_utils addon")

local saved = {
    enabled = mod.enabled,
    optIn = mod.db and mod.db.enabled,
    combat = InCombatLockdown,
    gamePad = C_GamePad,
    getNumMacros = GetNumMacros,
    wheel = mod.db and mod.db.macroWheels,
}
local owner, display
local savedAttributes, savedShown

local function ReadPreviewParts(frame)
    local wheel, stickHighlight, keyboardHighlight
    local update = assert(frame.scripts and frame.scripts.OnUpdate,
        "Macro Wheel preview has no update handler")
    for index = 1, 64 do
        local name, value = debug.getupvalue(update, index)
        if not name then break end
        if name == "highlight" then stickHighlight = value
        elseif name == "keyboardHighlight" then keyboardHighlight = value end
    end
    wheel = stickHighlight and stickHighlight.point and stickHighlight.point[2]
    local details, hint
    for _, font in ipairs(frame.fonts or {}) do
        local anchor = font.point and font.point[1]
        if anchor == "CENTER" then
            details = font
        elseif anchor == "BOTTOM" then
            hint = font
        end
    end
    assert(wheel and stickHighlight and keyboardHighlight and details and hint,
        "Macro Wheel preview textures or labels are missing")
    assert(wheel.textureID == "Interface\\AddOns\\m_utils\\Textures\\WheelBackground"
        and wheel.width == 440 and wheel.height == 440)
    assert(stickHighlight.textureID == "Interface\\AddOns\\m_utils\\Textures\\WheelHighlight"
        and keyboardHighlight.textureID == stickHighlight.textureID
        and stickHighlight.width == 440 and keyboardHighlight.width == 440,
        "Macro Wheel selection markers have the wrong size")
    assert(keyboardHighlight.vertexColor[1] == 0.4
        and keyboardHighlight.vertexColor[2] == 0.7
        and keyboardHighlight.vertexColor[3] == 1,
        "Macro Wheel keyboard highlight is not blue")
    return { wheel = wheel, stick = stickHighlight, keyboard = keyboardHighlight,
        details = details, hint = hint }
end

local ok, err = pcall(function()
    InCombatLockdown = function() return false end
    if not mod.enabled then
        assert(addon:EnableModule(mod, true), "m_gamepad failed to enable for visual preview test")
    end
    owner, display = mod.bar8Owner, mod.bar8Display
    assert(owner and display, "Macro Wheel prototype was not created")
    savedAttributes = {
        open = owner:GetAttribute("open"),
        ["keyboard-selected"] = owner:GetAttribute("keyboard-selected"),
        ["right-stick-index"] = owner:GetAttribute("right-stick-index"),
    }
    savedShown = display:IsShown()

    GetNumMacros = function() return 0, 0 end
    local entries = {}
    mod.db.macroWheels = { entries }
    local function SetActions(list)
        for i = 1, 12 do entries[i] = nil end
        for _, i in ipairs(list) do entries[i] = { type = "macro", name = "Slot " .. i } end
        for i = 1, 12 do owner:SetAttribute("kind1-" .. i, entries[i] and "macro" or nil) end
    end
    SetActions({ 1, 3, 4, 6, 9, 12 })
    local stick = { x = 0, y = 0, len = 0 }
    local state = { sticks = { { len = 1, x = -1, y = 0 }, stick } }
    C_GamePad = { GetDeviceMappedState = function() return state end }

    owner:SetAttribute("right-stick-index", 2)
    owner:SetAttribute("open", true)
    owner:SetAttribute("keyboard-selected", 0)
    display:Show()

    local parts = ReadPreviewParts(display)
    local function AssertHighlight(texture, visible, slot, page, context)
        assert(texture:IsShown() == visible,
            context .. " visibility was " .. tostring(texture:IsShown())
                .. ", expected " .. tostring(visible))
        if not visible or not slot then return end
        local wedge = slot
        local point = assert(texture.point, context .. " has no position")
        assert(point[1] == "CENTER" and point[2] == parts.wheel and point[3] == "CENTER",
            context .. " is not anchored to the Macro Wheel")
        assert(math.abs(texture.rotation + (wedge - 1) * 2 * math.pi / 12) < 0.000001,
            context .. " is at the wrong wedge rotation")
    end

    -- A stick direction and an independent keyboard selection preview together.
    stick.x, stick.y, stick.len = 1, 0, 1
    owner:SetAttribute("keyboard-selected", 6)
    display:Refresh()
    assert(display:IsShown(), "Macro Wheel was not shown for preview")
    assert(parts.details:GetText() == "Stick: Slot 4\nKeyboard: Slot 6",
        "Mixed preview text was: " .. tostring(parts.details:GetText()))
    assert(parts.hint:GetText():find("blue = keyboard", 1, true),
        "Macro Wheel hint did not identify the keyboard highlight color")
    AssertHighlight(parts.stick, true, 4, 0, "Mixed stick highlight")
    AssertHighlight(parts.keyboard, true, 6, 0, "Mixed keyboard highlight")

    -- The same slot can be shown by both input methods and produces both labels.
    owner:SetAttribute("keyboard-selected", 4)
    display.scripts.OnUpdate(display)
    assert(parts.details:GetText() == "Stick: Slot 4\nKeyboard: Slot 4",
        "Overlapping preview text was: " .. tostring(parts.details:GetText()))
    AssertHighlight(parts.stick, true, 4, 0, "Overlapping stick highlight")
    AssertHighlight(parts.keyboard, true, 4, 0, "Overlapping keyboard highlight")

    -- Clearing keyboard selection leaves only the stick preview.
    owner:SetAttribute("keyboard-selected", 0)
    display.scripts.OnUpdate(display)
    assert(parts.details:GetText() == "Stick: Slot 4",
        "Stick-only preview text was: " .. tostring(parts.details:GetText()))
    AssertHighlight(parts.stick, true, 4, 0, "Stick-only highlight")
    AssertHighlight(parts.keyboard, false, nil, 0, "Cleared keyboard highlight")

    -- Centering the stick leaves only the keyboard preview.
    stick.x, stick.y, stick.len = 0, 0, 0
    owner:SetAttribute("keyboard-selected", 1)
    display.scripts.OnUpdate(display)
    assert(parts.details:GetText() == "Keyboard: Slot 1",
        "Keyboard-only preview text was: " .. tostring(parts.details:GetText()))
    AssertHighlight(parts.stick, false, nil, 0, "Centered stick highlight")
    AssertHighlight(parts.keyboard, true, 1, 0, "Keyboard-only highlight")

    -- The ninth slot previews on the same wheel; empty slots do not.
    owner:SetAttribute("keyboard-selected", 9)
    display.scripts.OnUpdate(display)
    assert(parts.details:GetText() == "Keyboard: Slot 9")
    AssertHighlight(parts.keyboard, true, 9, 0, "Ninth-slot keyboard highlight")
    owner:SetAttribute("keyboard-selected", 5)
    display.scripts.OnUpdate(display)
    assert(parts.details:GetText() == "",
        "Empty-slot keyboard preview text was: " .. tostring(parts.details:GetText()))
    AssertHighlight(parts.keyboard, false, nil, 0, "Empty-slot keyboard highlight")

    -- The last slot previews alongside an independent keyboard selection.
    owner:SetAttribute("keyboard-selected", 9)
    stick.x, stick.y, stick.len = math.sin(11 * math.pi / 6), math.cos(11 * math.pi / 6), 1
    display.scripts.OnUpdate(display)
    assert(parts.details:GetText() == "Stick: Slot 12\nKeyboard: Slot 9",
        "Mixed preview text was: " .. tostring(parts.details:GetText()))
    AssertHighlight(parts.stick, true, 12, 0, "Last-slot stick highlight")
    AssertHighlight(parts.keyboard, true, 9, 0, "Ninth-slot keyboard highlight")

    -- An empty stick slot is ignored while the keyboard preview remains.
    owner:SetAttribute("keyboard-selected", 9)
    stick.x, stick.y, stick.len = 0, -1, 1
    display.scripts.OnUpdate(display)
    assert(parts.details:GetText() == "Keyboard: Slot 9",
        "Empty stick preview text was: " .. tostring(parts.details:GetText()))
    AssertHighlight(parts.stick, false, nil, 0, "Empty stick highlight")
    AssertHighlight(parts.keyboard, true, 9, 0, "Keyboard highlight beside empty stick")

    -- Every direction previews the same slot used by secure confirmation.
    SetActions({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 })
    owner:SetAttribute("keyboard-selected", 0)
    for i = 1, 12 do
        local angle = (i - 1) * 2 * math.pi / 12
        stick.x, stick.y, stick.len = math.sin(angle), math.cos(angle), 1
        display.scripts.OnUpdate(display)
        assert(parts.details:GetText() == "Stick: Slot " .. i)
        AssertHighlight(parts.stick, true, i, 0, "Stick slot " .. i)
    end

    -- The highlight follows what the secure side would use, and skips the wedge ignored since opening.
    owner:SetAttribute("aimed", 3)
    display.scripts.OnUpdate(display)
    assert(parts.details:GetText() == "Stick: Slot 3", "Preview differs from the secure selection")
    owner:SetAttribute("aimed", nil)
    owner:SetAttribute("stale", 12)
    display.scripts.OnUpdate(display)
    assert(parts.details:GetText() == "", "The ignored starting wedge was highlighted")
    owner:SetAttribute("stale", nil)

    -- After use, a stick that never centers stops holding the wheel after a second.
    owner:SetAttribute("open", false)
    stick.len = 1
    display.scripts.OnUpdate(display, 0.5)
    assert(display:IsShown(), "Wheel hid before the stick centered")
    display.scripts.OnUpdate(display, 0.6)
    assert(not display:IsShown(), "Wheel stayed up with a deflected stick")
    owner:SetAttribute("open", true)
    display:Show()
    display.scripts.OnUpdate(display, 0)

    -- After the action completes, centering hides the visible wheel, stick drift included.
    owner:SetAttribute("open", false)
    stick.x, stick.y, stick.len = 0.1, 0, 0.1
    display.scripts.OnUpdate(display)
    assert(not display:IsShown(), "Centered closed Macro Wheel remained visible")
end)

if owner then
    for name, value in pairs(savedAttributes or {}) do
        owner:SetAttribute(name, value)
    end
end
if display then
    if savedShown then display:Show() else display:Hide() end
end
C_GamePad, GetNumMacros = saved.gamePad, saved.getNumMacros
if mod.db then mod.db.macroWheels = saved.wheel end
InCombatLockdown = function() return false end
if not saved.enabled and mod.enabled then
    assert(addon:DisableModule(mod, true))
end
InCombatLockdown = saved.combat
if mod.db then mod.db.enabled = saved.optIn end
if not ok then error(err, 0) end
