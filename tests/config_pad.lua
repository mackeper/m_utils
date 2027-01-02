-- Controller navigation on a small made-up layout, because the shared mock has no screen positions.
local Control = {}
Control.__index = Control
local function New(kind, parent, left, top, width, height)
    local control = setmetatable({ kind = kind, parent = parent, children = {}, scripts = {}, shown = true, clicks = 0,
        left = left, top = top, width = width, height = height, value = 5 }, Control)
    if parent then parent.children[#parent.children + 1] = control end
    return control
end
function Control:GetChildren() return table.unpack(self.children) end
function Control:GetParent() return self.parent end
function Control:GetObjectType() return self.kind end
function Control:IsShown() return self.shown end
function Control:Show() self.shown = true end
function Control:Hide() self.shown = false end
function Control:IsEnabled() return not self.disabled end
function Control:GetLeft() return self.left end
function Control:GetRight() return self.left + self.width end
function Control:GetTop() return self.top end
function Control:GetBottom() return self.top - self.height end
function Control:GetFrameLevel() return 1 end
function Control:SetScript(name, handler) self.scripts[name] = handler end
function Control:GetScript(name) return self.scripts[name] end
function Control:Click() self.clicks = self.clicks + 1; if self.scripts.OnClick then self.scripts.OnClick(self) end end
function Control:HasFocus() return self.focused end
function Control:SetFocus() self.focused = true end
function Control:ClearFocus() self.focused = false end
function Control:GetMinMaxValues() return 1, 10 end
function Control:GetValueStep() return 1 end
function Control:GetValue() return self.value end
function Control:SetValue(value) self.value = value end
function Control:GetWidth() return self.width or 0 end
function Control:SetText(text) self.text = text end
function Control:GetText() return self.text or "" end
function Control:SetPropagateKeyboardInput(propagate) self.propagate = propagate end
for _, name in ipairs({ "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "EnableMouse", "SetParent",
    "SetFrameLevel", "SetFrameStrata", "ClearAllPoints", "SetPoint", "SetSize", "EnableGamePadButton", "RegisterEvent",
    "SetScrollChild", "SetVerticalScroll" }) do Control[name] = function() end end

local frame = New("Frame", nil, 0, 600, 800, 600)
frame.footer = New("FontString", nil, 0, 0, 1, 1)
local nav = New("Frame", frame, -250, 540, 240, 500)
local search = New("EditBox", nav, -250, 540, 240, 30)
local header = New("Button", nav, -250, 500, 240, 40)
local second = New("Button", nav, -250, 460, 240, 40)
header.configFeature, second.configFeature = "One", "Two"
search.configNav, header.configNav, second.configNav = true, true, true
local quick = New("CheckButton", header, -40, 495, 30, 30)
quick.configSkip = true
local list = New("Frame", frame, 0, 500, 700, 500)
local check = New("CheckButton", list, 660, 450, 30, 30)
check.configRow = New("Texture", nil, 0, 455, 700, 36)
check.configRow.shown = false
check.scripts.OnEnter = function() check.configRow:Show() end
local slider = New("Slider", list, 400, 410, 260, 16)
local box = New("EditBox", list, 10, 370, 200, 30)
local slot = New("Button", list, 300, 370, 40, 40)
local disabled = New("Button", list, 350, 370, 40, 40)
disabled.disabled = true
local action = New("Button", list, 400, 370, 40, 40)

local capturing = false
local toggled, steps, scrolled, selected = {}, 0, 0, header
local addon = {
    FillMenu = m_utils.FillMenu,
    CreateButton = function(_, _, _, parent) return CreateFrame("Button", nil, parent) end,
    ConfigShortcut = { Capture = function() return capturing end },
    ToggleConfigFeature = function(_, name) toggled[#toggled + 1] = name end,
    StepConfigFeature = function(_, step) steps = steps + step end,
    GetConfigHome = function() return search:GetText() ~= "" and search or selected end,
    SelectConfigFeature = function(_, name)
        search:SetText("")
        selected = name == "One" and header or second
    end,
    ScrollConfigPage = function(_, distance) scrolled = scrolled + distance end,
}
local saved = { m_utils, CreateFrame, GetCursorPosition, GetTime, InCombatLockdown }
local savedNames = { "m_utils", "CreateFrame", "GetCursorPosition", "GetTime", "InCombatLockdown" }
local cursor, now, combat = 0, 0, false
m_utils = addon
CreateFrame = function(kind, _, parent) local new = New(kind, parent); new.shown = true; return new end
GetCursorPosition = function() return cursor, 0 end
GetTime = function() return now end
InCombatLockdown = function() return combat end
local ok, err = pcall(function()
    assert(loadfile("ConfigPad.lua"))("m_utils")
    local pad = addon.ConfigPad
    pad:Attach(frame, nav, list)
    local function Press(button)
        local passedOn = frame.scripts.OnGamePadButtonDown(frame, button)
        frame.scripts.OnGamePadButtonUp(frame, button)
        assert(combat or frame.propagate == passedOn)
        return not passedOn
    end

    -- While the shortcut is being changed, presses do nothing else.
    capturing = true
    assert(Press("PADDDOWN") and not pad.active)
    capturing = false

    -- Until the D-pad is used, the game keeps every press, so its own cursor still clicks.
    assert(not Press("PAD1") and not pad.active)
    assert(Press("PADDDOWN") and pad.active and pad.focus == header)
    -- The left pane previews each feature on the way; A or right goes to its settings, left or B comes back.
    Press("PADDDOWN")
    assert(pad.focus == second and selected == second)
    Press("PADDDOWN")
    assert(pad.focus == second)
    Press("PADDUP")
    assert(pad.focus == header and selected == header)
    assert(Press("PAD1") and header.clicks == 0 and pad.focus == check)
    Press("PADDLEFT")
    assert(pad.focus == header, "Left at the edge did not return to the features")
    Press("PADDRIGHT")
    assert(pad.focus == check)
    Press("PAD2")
    assert(pad.focus == header)
    assert(not Press("PADLSTICK"), "An unused button did not reach the game")

    -- Settings rows are reached by row; the switch in the left pane and disabled buttons are left out.
    Press("PAD1")
    assert(pad.focus == check and check.configRow:IsShown())
    Press("PAD3")
    assert(toggled[1] == "One", "X did not turn the feature on or off")
    Press("PADDDOWN")
    assert(pad.focus == slider and not check.configRow:IsShown())
    Press("PADDRIGHT")
    Press("PADDLEFT")
    Press("PADDLEFT")
    assert(pad.focus == slider and slider.value == 4)
    pad:Focus(slot)
    Press("PADDRIGHT")
    assert(pad.focus == action, "Navigation stopped at a disabled button")
    Press("PADDLEFT")
    Press("PADDLEFT")
    assert(pad.focus == box)
    Press("PAD1")
    assert(box.focused)
    Press("PAD2")
    assert(not box.focused and pad.focus == box, "B left the text field instead of ending the typing")
    Press("PAD2")
    assert(pad.focus == header, "B did not go back to the feature")

    -- Holding a direction repeats it.
    pad:Focus(check)
    frame.scripts.OnGamePadButtonDown(frame, "PADDDOWN")
    assert(pad.focus == slider)
    now = 0.4
    frame.scripts.OnUpdate()
    assert(pad.focus == action)
    frame.scripts.OnGamePadButtonUp(frame, "PADDDOWN")
    now = 1
    frame.scripts.OnUpdate()
    assert(pad.focus == action)

    -- Wheel slots: A goes on to the actions, an action returns, X empties, and the right stick points at a slot.
    local cleared, pointed = 0, nil
    slot.configNext = function() return action end
    slot.configClear = function() cleared = cleared + 1 end
    action.configNext = function() return slot end
    action.configBack = action.configNext
    slot.configStick = function() return pointed end
    pad:Focus(slot)
    Press("PAD1")
    assert(slot.clicks == 1 and pad.focus == action)
    Press("PAD1")
    assert(action.clicks == 1 and pad.focus == slot)
    Press("PAD3")
    assert(cleared == 1 and #toggled == 1)
    pad:Focus(action)
    Press("PAD2")
    assert(pad.focus == slot)
    pointed = box
    frame.scripts.OnUpdate()
    assert(pad.focus == box)

    -- A control can choose where the D-pad goes, where others enter it, and what L1/R1 do.
    pointed = nil
    local arrived, stepped = 0, 0
    slot.configFocus = function() arrived = arrived + 1 end
    slot.configMove = function(direction) return direction == "left" and slot or direction == "up" and action or nil end
    slot.configStep = function(step) stepped = stepped + step; return action end
    pad:Focus(slot)
    Press("PADDLEFT")
    assert(pad.focus == slot and arrived == 1, "The control did not keep the selection")
    Press("PADDRIGHT")
    assert(pad.focus == action, "Without an answer the D-pad did not move by position")
    Press("PADDLEFT")
    assert(pad.focus == slot and arrived == 2)
    Press("PADRSHOULDER")
    assert(stepped == 1 and steps == 0 and pad.focus == action, "L1/R1 changed the feature")
    slot.configEntry = function() return check end
    Press("PADDLEFT")
    assert(pad.focus == check, "A move by position ignored the entry")
    slot.configFocus, slot.configMove, slot.configStep, slot.configEntry = nil, nil, nil, nil

    -- A control can have its own action for A, and pad.capture gets every press first.
    local activated, got = 0, nil
    box.configActivate = function() activated = activated + 1 end
    pad:Focus(box)
    Press("PAD1")
    assert(activated == 1 and not box.focused)
    box.configActivate = nil
    pad.capture = function(button) got = button; return true end
    assert(Press("PADDUP") and got == "PADDUP" and pad.focus == box, "A captured press still moved the selection")
    pad.capture = nil

    -- An open dialog takes over; closing it returns to the control that opened it.
    local dialog = New("Frame", New("Frame", frame, 0, 600, 800, 600), 100, 500, 400, 400)
    dialog.configDialog, dialog.shown = true, false
    local close = New("Button", dialog, 120, 480, 100, 30)
    action.scripts.OnClick = function() dialog:Show() end
    pad:Focus(action)
    Press("PAD1")
    assert(pad.focus == close)
    Press("PADRSHOULDER")
    assert(steps == 0, "The feature changed behind a dialog")
    Press("PAD2")
    assert(not dialog.shown and pad.focus == action)
    Press("PADRSHOULDER")
    assert(steps == 1 and pad.focus == header)
    Press("PADRTRIGGER")
    assert(scrolled == 150)

    -- A dropdown opens as a list.
    local chosen
    local dropdown = New("Button", list, 10, 240, 100, 30)
    dropdown.configMenu = function(_, root)
        root:CreateButton("First", function() chosen = 1 end):SetTooltip(function() end)
        root:CreateButton("Second", function() chosen = 2 end)
    end
    pad:Focus(dropdown)
    pad:OpenMenu(dropdown)
    local menu = frame.children[#frame.children]
    assert(menu.configDialog and menu.shown and #menu.buttons == 2 and menu.buttons[2].text == "Second")
    menu.buttons[2]:Click()
    assert(chosen == 2 and not menu.shown)

    -- A narrow control between wide rows is reached because it moves by its row, as Add item in Supplies does.
    local above, below = New("CheckButton", list, 660, 200, 28, 28), New("EditBox", list, 350, 118, 46, 26)
    above.configRow = New("Texture", nil, 4, 205, 740, 49)
    local add = New("Button", list, 16, 144, 130, 28)
    pad:Focus(above)
    Press("PADDDOWN")
    assert(pad.focus == below, "The layout no longer needs a row")
    add.configRow = New("Texture", nil, 4, 147, 740, 34)
    pad:Focus(above)
    Press("PADDDOWN")
    assert(pad.focus == add, "Down skipped the narrow control")
    Press("PADDDOWN")
    assert(pad.focus == below)
    Press("PADDUP")
    assert(pad.focus == add, "Up skipped the narrow control")
    above.shown, below.shown, add.shown = false, false, false
    pad:Focus(dropdown)

    -- Moving the mouse gives control back to it; combat passes every press on to the game.
    cursor = 50
    frame.scripts.OnUpdate()
    assert(not pad.active and not pad.focus)
    Press("PADDUP")
    assert(pad.active)
    frame.scripts.OnEvent()
    assert(not pad.active and frame.propagate == true)
    combat = true
    assert(not Press("PADDUP") and not pad.active)
    combat = false
    Press("PADDUP")
    -- Text in the search box: down goes to the matches, B returns to the box and then clears it.
    pad:Focus(header)
    Press("PADDUP")
    assert(pad.focus == search)
    search:SetText("mana")
    Press("PADDDOWN")
    assert(pad.focus == check)
    Press("PAD3")
    assert(#toggled == 1, "X switched a feature that is not in view")
    Press("PAD2")
    assert(pad.focus == search)
    Press("PAD2")
    assert(search:GetText() == "" and pad.focus == header and frame.shown)
    Press("PAD2")
    assert(not frame.shown, "B on a feature did not close the settings")
end)
for i, name in ipairs(savedNames) do _G[name] = saved[i] end
assert(ok, err)
