local test = ...
local mod, addon = test.mod, test.addon
local saved = {
    C_Map = C_Map, C_Minimap = C_Minimap, GetCVar = GetCVar, GetPlayerFacing = GetPlayerFacing,
    WorldMapFrame = WorldMapFrame,
    OpenMapAPI = OpenMapAPI,
}
WorldMapFrame = nil
OpenMapAPI = nil
local mapID, available, rotate, facing = 1429, true, "0", 0
C_Map = {
    GetBestMapForUnit = function(unit) assert(unit == "player"); return mapID end,
    GetPlayerMapPosition = function(id, unit)
        assert(id == mapID and unit == "player")
        if available then return { GetXY = function() return 0.5, 0.5 end } end
    end,
    GetMapWorldSize = function() return 1000, 1000 end,
    GetMapInfo = function(id) return { name = "Zone " .. id } end,
}
C_Minimap = {
    GetViewRadius = function() return 100 end,
    IsRotateMinimapIgnored = function() return false end,
}
GetCVar = function() return rotate end
GetPlayerFacing = function() return facing end

assert(mod.enabled and mod.db.enabled and #mod.db.waypoints == 0)
assert(mod.empty.text:find("No waypoints", 1, true) and not mod.removeAll:IsEnabled())
for _, input in ipairs({ "", "abc", "-1 20", "20 -1", "101, 50", "50 101", "1,2,3",
    "1 2 label", "1..2 30", "nan 20", "1,,2" }) do
    test.command(input)
    test.lastMessageContains("Usage:")
    assert(#mod.db.waypoints == 0)
end
mapID = nil
test.command("46, 74")
test.lastMessageContains("unavailable")
assert(#mod.db.waypoints == 0)
mapID = 1429
test.command(" 46, 74 ")
assert(#mod.db.waypoints == 1)
assert(mod.db.waypoints[1].mapID == 1429 and mod.db.waypoints[1].x == 0.46
    and mod.db.waypoints[1].y == 0.74)
assert(mod.rows[1].label.text:find("Zone 1429", 1, true))
assert(mod.rows[1].remove:IsShown() and mod.removeAll:IsEnabled())
assert(mod.pins[1]:IsShown())
-- Southwest point clamps to the circular edge, not the minimap center.
local point = mod.pins[1].point
assert(point[4] < 0 and point[5] < 0)
assert(math.abs(math.sqrt(point[4]^2 + point[5]^2) - 60) < 0.001)
assert(next(mod.worldPins) == nil, "Waypoints forced the world map to load")

-- Simulate the world map loading later, independently of the player's zone.
local worldMap = CreateFrame("Frame")
local canvas = CreateFrame("Frame", nil, worldMap)
canvas:SetSize(1000, 800)
worldMap.mapID, worldMap.canvasScale = 1429, 1
function worldMap:GetMapID() return self.mapID end
function worldMap:GetCanvas() return canvas end
function worldMap:GetCanvasScale() return self.canvasScale end
WorldMapFrame = worldMap
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
local worldPin = mod.worldPins[1]
assert(worldPin:IsShown() and worldPin.parent == canvas)
assert(worldPin.point[3] == "TOPLEFT" and worldPin.point[4] == 460 and worldPin.point[5] == -592)
assert(worldPin.fonts[1].text == 1)
canvas:SetSize(2000, 1600)
worldMap.canvasScale = 2
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(worldPin.point[4] == 1840 and worldPin.point[5] == -2368 and worldPin.scale == 0.5)
worldMap:Hide()
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not worldPin:IsShown())
worldMap:Show()
worldMap.mapID = 1453
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not worldPin:IsShown(), "World-map pin appeared on the wrong zone")
worldMap.mapID = 1429
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(mod.worldPins[1] == worldPin and worldPin:IsShown())
-- OpenMap's seamless view uses coordinates relative to the current host map,
-- which can extend beyond 0..1. Its art can also cover ordinary canvas frames.
local stitched, hostX, hostY, artLevel = true, 1.25, -0.25, 80
OpenMapAPI = {
    major = 1,
    IsStitched = function() return stitched end,
    WorldFromMap = function(id, x, y)
        assert(id == 1429 and x == 0.46 and y == 0.74)
        return 0.2, 0.3
    end,
    MapFromWorld = function(id, u, v)
        assert(id == worldMap.mapID and u == 0.2 and v == 0.3)
        return hostX, hostY
    end,
    ArtTopLevel = function() return artLevel end,
}
worldMap.mapID = 13
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(worldPin:IsShown(), "OpenMap hid a waypoint outside the host zone")
assert(worldPin.point[4] == 5000 and worldPin.point[5] == 800)
assert(worldPin:GetFrameLevel() == 81, "OpenMap's artwork covered the waypoint")
hostX, hostY, artLevel = 0.4, 0.6, 100
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(worldPin.point[4] == 1600 and worldPin.point[5] == -1920)
assert(worldPin:GetFrameLevel() == 101)
hostX, hostY = nil, nil
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not worldPin:IsShown(), "Unmapped OpenMap coordinates left a stale marker")
stitched = false
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not worldPin:IsShown())
worldMap.mapID = 1429
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(worldPin:IsShown() and worldPin.point[4] == 1840 and worldPin:GetFrameLevel() == 10)
stitched = true
OpenMapAPI.WorldFromMap = function() return nil end
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not worldPin:IsShown(), "Unstitched zones used misleading host-map coordinates")
OpenMapAPI = nil
mod:UpdateWorldPins()
assert(worldPin:IsShown(), "Removing OpenMap did not restore Blizzard-map markers")

test.command("55 50")
assert(#mod.db.waypoints == 2 and mod.pins[2]:IsShown())
assert(math.abs(mod.pins[2].point[4] - 30) < 0.001)
rotate, facing = "1", math.pi / 2 -- Facing west: east is behind us.
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(math.abs(mod.pins[2].point[4]) < 0.001 and mod.pins[2].point[5] < 0)
rotate = "0"
available = false
mod:UpdatePins()
assert(not mod.pins[1]:IsShown() and not mod.pins[2]:IsShown())
available, mapID = true, 1453
mod:UpdatePins()
assert(not mod.pins[1]:IsShown())
mod:UpdateWorldPins()
assert(worldPin:IsShown(), "World-map markers incorrectly follow the player's zone")
test.command("0 100")
assert(#mod.db.waypoints == 3 and mod.pins[3]:IsShown() and not mod.pins[1]:IsShown())
test.command("46.5, .74")
assert(mod.db.waypoints[4].x == 0.465 and mod.db.waypoints[4].y == 0.0074)
test.command("100 0")
assert(mod.db.waypoints[5].x == 1 and mod.db.waypoints[5].y == 0)
-- Removal updates later row indices and hides unused markers/rows.
mod.rows[2].remove.scripts.OnClick()
assert(#mod.db.waypoints == 4 and mod.db.waypoints[2].mapID == 1453)
assert(not mod.rows[5]:IsShown() and not mod.pins[5]:IsShown())
assert(not mod.worldPins[2]:IsShown(), "Removing a waypoint left its old world-map marker")
mod.rows[2].remove.scripts.OnClick()
assert(#mod.db.waypoints == 3 and mod.db.waypoints[2].x == 0.465)

local waypoints, firstPin = mod.db.waypoints, mod.pins[1]
assert(addon:DisableModule("m_navigate"))
assert(not firstPin:IsShown() and mod.updater.scripts.OnUpdate == nil)
for _, pin in pairs(mod.worldPins) do assert(not pin:IsShown()) end
test.command("20 30")
assert(#mod.db.waypoints == 3, "Disabled command changed saved waypoints")
assert(addon:EnableModule("m_navigate"))
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(mod.db.waypoints == waypoints and mod.pins[1] == firstPin)
assert(mod.pins[2]:IsShown(), "Re-enabling failed to restore markers")
assert(worldPin:IsShown(), "Re-enabling failed to restore world-map markers")
mod.removeAll.scripts.OnClick()
assert(#mod.db.waypoints == 0 and not mod.removeAll:IsEnabled())
for _, pin in ipairs(mod.pins) do assert(not pin:IsShown()) end
for _, pin in pairs(mod.worldPins) do assert(not pin:IsShown()) end
for _, row in ipairs(mod.rows) do assert(not row:IsShown()) end
assert(addon:DisableModule("m_navigate"))
mod.removeAll.scripts.OnClick()
assert(#mod.db.waypoints == 0)
-- Saved points survive a full addon reload and remain character-specific.
assert(addon:EnableModule("m_navigate"))
test.command("46, 74")
local db = m_utilsDB
mod, addon = test.reload(db)
assert(#mod.db.waypoints == 1 and mod.db.waypoints[1].mapID == 1453)
assert(mod.rows[1].label.text:find("46.0, 74.0", 1, true))
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(mod.pins[1]:IsShown())
mod, addon = test.reload()
assert(#mod.db.waypoints == 0, "A new character inherited waypoints")
mod, addon = test.reload(db)
assert(#mod.db.waypoints == 1)
assert(addon:DisableModule("m_navigate"))
mod, addon = test.reload(db)
assert(not mod.enabled and not mod.updater and #mod.db.waypoints == 1)
assert(mod.rows[1]:IsShown(), "Disabled module lost its management list")
mod.removeAll.scripts.OnClick()
assert(#mod.db.waypoints == 0)
C_Map, C_Minimap = saved.C_Map, saved.C_Minimap
GetCVar, GetPlayerFacing = saved.GetCVar, saved.GetPlayerFacing
WorldMapFrame = saved.WorldMapFrame
OpenMapAPI = saved.OpenMapAPI
