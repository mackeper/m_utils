local test = ...
local mod, addon, fire = test.mod, test.addon, test.fire
local now, onTaxi = 1000, false
local oldGetTime, oldUnitOnTaxi = GetTime, UnitOnTaxi
GetTime = function() return now end
UnitOnTaxi = function(unit)
    assert(unit == "player")
    return onTaxi
end
local nodes = {
    { name = "Stormwind", kind = "CURRENT" },
    { name = "Sentinel Hill", kind = "REACHABLE" },
    { name = "Lakeshire", kind = "NONE" },
}
NumTaxiNodes = function() return #nodes end
TaxiNodeGetType = function(index) return nodes[index].kind end
TaxiNodeName = function(index) return nodes[index].name end
local takeoffMode
TakeTaxiNode = function()
    if takeoffMode then
        onTaxi = true
        if takeoffMode == "event" then fire("PLAYER_CONTROL_LOST") end
    end
end
TaxiRequestEarlyLanding = function() end

local function Tick(seconds)
    now = now + seconds
    if mod.updater:IsShown() and mod.updater.scripts.OnUpdate then
        mod.updater.scripts.OnUpdate(mod.updater, seconds)
    end
end
local function Depart(index)
    fire("TAXIMAP_OPENED")
    TakeTaxiNode(index or 2)
    assert(not mod.display:IsShown(), "Clicking a destination started the timer before takeoff")
    onTaxi = true
    fire("PLAYER_CONTROL_LOST")
    assert(mod.display:IsShown())
end
local function Land(seconds)
    now = now + seconds
    onTaxi = false
    fire("PLAYER_CONTROL_GAINED")
    assert(not mod.display:IsShown())
end

assert(not mod.enabled and not mod.display, "Flight timer started before being enabled")
mod.db.routes = { Ironforge = { Stormwind = 210 } }
assert(addon:EnableModule(mod))
assert(mod.routes == m_utilsFlightDB.routes and mod.routes.Ironforge.Stormwind == 210)
assert(mod.db.routes == nil, "Legacy routes were not migrated out of character settings")
assert(not mod.display:IsShown() and mod.updater:IsShown())
assert(mod.display.template == "BackdropTemplate" and mod.display.movable and mod.display.clamped)
assert(test.hookCount("TakeTaxiNode") == 1 and test.hookCount("TaxiRequestEarlyLanding") == 1)

Depart()
assert(mod.title.text == "Stormwind -> Sentinel Hill" and mod.timer.text == "Elapsed: 0:00")
Tick(65)
assert(mod.timer.text == "Elapsed: 1:05")
mod.display.scripts.OnDragStart()
assert(mod.dragging and mod.display.moving)
mod.display.centerX, mod.display.centerY = 1100, 620
mod.display.scripts.OnDragStop()
assert(not mod.dragging and not mod.display.moving)
assert(mod.db.position.x == 140 and mod.db.position.y == 80)
Land(10)
assert(mod.routes.Stormwind["Sentinel Hill"] == 75)

-- Estimates never end the flight; a later landing replaces the learned time.
Depart()
assert(mod.timer.text == "Remaining: ~1:15")
Tick(20)
assert(mod.timer.text == "Remaining: ~0:55")
Tick(60)
assert(mod.display:IsShown() and mod.timer.text == "Remaining: ~0:00")
Land(2)
assert(mod.routes.Stormwind["Sentinel Hill"] == 82)

-- Direction matters. Returning is a new route.
nodes[1].name, nodes[2].name = "Sentinel Hill", "Stormwind"
Depart()
assert(mod.timer.text == "Elapsed: 0:00")
Land(70)
assert(mod.routes["Sentinel Hill"].Stormwind == 70)
nodes[1].name, nodes[2].name = "Stormwind", "Sentinel Hill"

-- The protected API may change state or dispatch an event before its post-hook.
for _, mode in ipairs({ "state", "event" }) do
    takeoffMode = mode
    fire("TAXIMAP_OPENED")
    TakeTaxiNode(2)
    assert(mod.title.text == "Stormwind -> Sentinel Hill")
    assert(mod.timer.text == "Remaining: ~1:22", "A synchronous takeoff lost its route")
    Land(82)
end
takeoffMode = nil

-- Polling detects both ends even when no control event is delivered.
fire("TAXIMAP_OPENED")
TakeTaxiNode(2)
onTaxi = true
Tick(0.1)
assert(mod.display:IsShown() and mod.timer.text == "Remaining: ~1:22")
onTaxi = false
Tick(82)
assert(not mod.display:IsShown() and mod.routes.Stormwind["Sentinel Hill"] == 82)

-- An early landing must not teach a partial duration.
Depart()
Tick(10)
TaxiRequestEarlyLanding()
Tick(1)
assert(mod.timer.text == "Elapsed: 0:11")
Land(5)
assert(mod.routes.Stormwind["Sentinel Hill"] == 82)

-- Failed clicks, unreachable nodes, and unrelated events cannot select routes.
fire("TAXIMAP_OPENED")
TakeTaxiNode(3)
assert(not mod.pending)
TakeTaxiNode(2)
Tick(11)
assert(not mod.pending and not mod.display:IsShown())
onTaxi = true
fire("UNIT_FLAGS", "target")
assert(not mod.display:IsShown(), "Another unit's flags updated the timer")
Tick(1)
assert(mod.display:IsShown() and mod.title.text == "Flight")
Land(30)
assert(mod.routes.Stormwind["Sentinel Hill"] == 82)

-- Disabling in flight clears updates and dragging, but preserves learned routes.
Depart()
mod.display.scripts.OnDragStart()
local display, updater = mod.display, mod.updater
assert(addon:DisableModule(mod))
assert(not display:IsShown() and not updater:IsShown() and not updater.scripts.OnUpdate)
assert(not mod.flight and not mod.pending and not mod.dragging and not display.moving)
TakeTaxiNode(2)
assert(not mod.pending, "A permanent secure hook acted while disabled")
assert(addon:EnableModule(mod))
assert(mod.display == display and mod.updater == updater)
assert(mod.title.text == "Flight" and mod.timer.text == "Elapsed: 0:00")
assert(mod.display.point[4] == 140 and mod.display.point[5] == 80)
assert(test.hookCount("TakeTaxiNode") == 1, "Re-enable duplicated the secure hook")
Land(40)
assert(mod.routes.Stormwind["Sentinel Hill"] == 82)

-- Loading screens and death discard partial samples.
Depart()
Tick(10)
fire("PLAYER_LEAVING_WORLD")
assert(not mod.display:IsShown() and not mod.flight)
fire("PLAYER_ENTERING_WORLD")
assert(mod.title.text == "Flight" and mod.timer.text == "Elapsed: 0:00")
Land(30)
assert(mod.routes.Stormwind["Sentinel Hill"] == 82)
Depart()
Tick(10)
fire("PLAYER_DEAD")
Land(1)
assert(mod.routes.Stormwind["Sentinel Hill"] == 82)

-- Reload with the per-character DB intact, including a reload while airborne.
Depart()
Tick(20)
local savedDB = m_utilsDB
-- Retire the old instance's permanent hooks in this simulated reload.
mod:OnDisable()
mod.enabled = false
mod, addon = test.reload(savedDB)
assert(mod.enabled and mod.db == savedDB.modules.m_flight)
assert(mod.routes.Stormwind["Sentinel Hill"] == 82)
assert(mod.title.text == "Flight" and mod.timer.text == "Elapsed: 0:00")
assert(mod.display.point[4] == 140 and mod.display.point[5] == 80)
Land(20)
assert(mod.routes.Stormwind["Sentinel Hill"] == 82, "Reload taught a partial flight")
assert(addon:DisableModule(mod))
mod, addon = test.reload(savedDB)
assert(not mod.enabled and not mod.display, "Reload lost the disabled state")

local firstCharacterDB = m_utilsDB
mod, addon = test.reload(nil)
assert(mod.enabled, "New character did not enable the flight timer by default")
assert(addon:EnableModule(mod))
assert(mod.routes.Stormwind["Sentinel Hill"] == 82 and mod.db.position == nil,
    "Another character did not share routes or inherited the timer position")
Depart()
assert(mod.timer.text == "Remaining: ~1:22", "Another character did not use the shared estimate")
Land(85)
assert(addon:DisableModule(mod))
-- Another character's legacy data fills gaps but cannot overwrite shared times.
mod.db.routes = { Stormwind = { ["Sentinel Hill"] = 60, Lakeshire = 120 } }
assert(addon:EnableModule(mod))
assert(mod.routes.Stormwind["Sentinel Hill"] == 85 and mod.routes.Stormwind.Lakeshire == 120)
assert(mod.db.routes == nil)
assert(addon:DisableModule(mod))
mod, addon = test.reload(firstCharacterDB)
assert(addon:EnableModule(mod))
assert(mod.routes.Stormwind["Sentinel Hill"] == 85 and mod.db.position.x == 140)

GetTime, UnitOnTaxi = oldGetTime, oldUnitOnTaxi
