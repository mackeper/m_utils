local test = ...
local mod, button = test.mod, test.mod.button
local savedCombat, savedShift, savedGetModule = InCombatLockdown, IsShiftKeyDown, test.addon.GetModule
local combat, shift = false, false
InCombatLockdown = function() return combat end
IsShiftKeyDown = function() return shift end
local starts = 0
local professions = { enabled = true }
function professions:IsEnabled() return self.enabled end
function professions:StartActivitySession() starts = starts + 1; self.activitySession = {} end
test.addon.GetModule = function(addon, name)
    if name == "m_professions" then return professions end
    return savedGetModule(addon, name)
end
assert(mod.db.rightClickActivity and mod.db.shiftRightClickReload)
assert(m_utilsMinimapRightClickActivity:GetChecked() and m_utilsMinimapShiftRightClickReload:GetChecked())
local check = m_utilsMinimapShiftRightClickReload
local reload = mod.reloadButton
assert(reload.template == "SecureActionButtonTemplate" and reload.parent == Minimap)
assert(reload:GetAttribute("type2") == nil and reload:GetAttribute("shift-type2") == "macro"
    and reload:GetAttribute("shift-macrotext2") == "/reload")
assert(reload.visibilityCondition == "[combat] hide; show" and reload:IsShown())
assert(reload.passThroughButtons[1] == "LeftButton", "Reload overlay consumes left-click/drag")
reload.scripts.OnClick(reload, "RightButton", true)
assert(starts == 0, "Mouse down started a session")
reload.scripts.OnClick(reload, "RightButton", false)
assert(starts == 1 and not m_utilsConfigFrame:IsShown(), "Right-click did not start a session")
reload.scripts.OnClick(reload, "RightButton", false)
assert(starts == 1, "Right-click reset a running session")
professions.activitySession = nil
shift = true
reload.scripts.OnClick(reload, "RightButton", false)
assert(starts == 1, "Shift-right-click started a session")
shift = false
local activityCheck = m_utilsMinimapRightClickActivity
activityCheck:SetChecked(false)
activityCheck.scripts.OnClick(activityCheck)
reload.scripts.OnClick(reload, "RightButton", false)
assert(starts == 1, "Disabled activity binding started a session")
activityCheck:SetChecked(true)
activityCheck.scripts.OnClick(activityCheck)
professions.enabled = false
reload.scripts.OnClick(reload, "RightButton", false)
assert(starts == 1, "Disabled professions module started a session")
professions.enabled = true
reload.scripts.OnEnter(reload)
reload.scripts.OnLeave(reload)
combat = true
check:SetChecked(false)
check.scripts.OnClick(check)
assert(mod.db.shiftRightClickReload == false and reload.visibilityCondition == "[combat] hide; show",
    "Combat changed protected reload-button configuration")
button.scripts.OnClick(button, "RightButton")
assert(starts == 2, "Combat right-click did not start a session")
combat = false
test.fire("PLAYER_REGEN_ENABLED")
assert(reload.visibilityCondition == "hide" and not reload:IsShown(),
    "Deferred reload-button cleanup did not run")
professions.activitySession = nil
shift = true
button.scripts.OnClick(button, "RightButton")
assert(starts == 2, "Disabled shift-reload binding started an activity session")
shift = false
button.scripts.OnClick(button, "RightButton")
assert(starts == 3, "Right-click failed when the reload overlay was disabled")
check:SetChecked(true)
check.scripts.OnClick(check)
local function Near(actual, expected)
    assert(math.abs(actual - expected) < 0.00001, tostring(actual) .. " ~= " .. tostring(expected))
end
local function Position(x, y)
    assert(button.point[1] == "CENTER" and button.point[2] == Minimap and button.point[3] == "CENTER")
    Near(button.point[4], x)
    Near(button.point[5], y)
    if mod.reloadButton then
        Near(mod.reloadButton.point[4], x)
        Near(mod.reloadButton.point[5], y)
    end
end
local radius = Minimap:GetWidth() / 2 + 8
Position(-radius / math.sqrt(2), -radius / math.sqrt(2))
assert(button.icon.width == 17 and button.icon.height == 17)
assert(button.icon.point[1] == "TOPLEFT" and button.icon.point[2] == 7 and button.icon.point[3] == -6)
assert(button.border.width == 53 and button.border.point[2] == 0 and button.border.point[3] == 0,
    "Tracking border padding was not accounted for")

Minimap.centerX, Minimap.centerY, Minimap.scale = 1000, 500, 2
local cursorX, cursorY
GetCursorPosition = function() return cursorX, cursorY end
local function Cursor(x, y)
    cursorX = (Minimap.centerX + x) * Minimap.scale
    cursorY = (Minimap.centerY + y) * Minimap.scale
end
Cursor(300, 0)
button.scripts.OnMouseDown()
button.scripts.OnDragStart()
assert(mod.dragging and button.scripts.OnUpdate)
Position(radius, 0)
Near(mod.db.angle, 0)
Cursor(0, 300)
button.scripts.OnUpdate()
Position(0, radius)
Near(mod.db.angle, 90)
Cursor(-300, 0)
button.scripts.OnUpdate()
Position(-radius, 0)
Near(mod.db.angle, 180)
Cursor(0, -300)
button.scripts.OnUpdate()
Position(0, -radius)
Near(mod.db.angle, 270)
Cursor(0, 0)
button.scripts.OnUpdate()
Near(mod.db.angle, 270)

-- Recompute against the minimap's effective scale, not raw cursor coordinates.
Minimap.scale = 0.5
Cursor(100, -100)
button.scripts.OnUpdate()
Near(mod.db.angle, 315)
Position(radius / math.sqrt(2), -radius / math.sqrt(2))
button.scripts.OnDragStop()
assert(not mod.dragging and not button.scripts.OnUpdate)
assert(not m_utilsConfigFrame:IsShown())
button.scripts.OnClick()
assert(not m_utilsConfigFrame:IsShown(), "Releasing a drag opened settings")
button.scripts.OnMouseDown()
button.scripts.OnClick()
assert(m_utilsConfigFrame:IsShown(), "A normal click after dragging was swallowed")
button.scripts.OnMouseDown()
button.scripts.OnClick()
assert(not m_utilsConfigFrame:IsShown())

-- Disabling during a drag must remove its update callback.
Cursor(300, 0)
button.scripts.OnDragStart()
assert(test.addon:DisableModule("m_map_icon"))
assert(not button.scripts.OnUpdate and not mod.dragging and not button:IsShown())
assert(not reload:IsShown() and reload.visibilityCondition == "hide")
assert(test.addon:EnableModule("m_map_icon"))
Position(radius, 0)
assert(mod.button == button)
assert(mod.reloadButton == reload and reload:IsShown() and mod.db.shiftRightClickReload)
Minimap:SetSize(180, 100)
test.fire("DISPLAY_SIZE_CHANGED")
Position(98, 0)
Cursor(98, 58)
button.scripts.OnDragStart()
Position(98 / math.sqrt(2), 58 / math.sqrt(2))
button.scripts.OnDragStop()
Minimap:SetSize(140, 140)
test.fire("UI_SCALE_CHANGED")
Position(radius / math.sqrt(2), radius / math.sqrt(2))
-- Disabling in combat queues cleanup; the secure driver itself hides in combat.
combat = true
assert(test.addon:DisableModule(mod))
assert(reload.visibilityCondition == "[combat] hide; show")
combat = false
test.fire("PLAYER_REGEN_ENABLED")
assert(reload.visibilityCondition == "hide" and not reload:IsShown())
assert(test.addon:EnableModule(mod))
assert(reload:IsShown() and mod.db.shiftRightClickReload)
InCombatLockdown, IsShiftKeyDown, test.addon.GetModule = savedCombat, savedShift, savedGetModule
