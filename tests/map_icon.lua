local test = ...
local mod, button = test.mod, test.mod.button
local function Near(actual, expected)
    assert(math.abs(actual - expected) < 0.00001, tostring(actual) .. " ~= " .. tostring(expected))
end
local function Position(x, y)
    assert(button.point[1] == "CENTER" and button.point[2] == Minimap and button.point[3] == "CENTER")
    Near(button.point[4], x)
    Near(button.point[5], y)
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
assert(test.addon:EnableModule("m_map_icon"))
Position(radius, 0)
assert(mod.button == button)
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
