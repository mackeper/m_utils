local test = ...
local mod, addon, fire = test.mod, test.addon, test.fire
local now, onTaxi, faction, perk = 1000, false, "Alliance", false
local old = {
    GetTime = GetTime, UnitOnTaxi = UnitOnTaxi, UnitFactionGroup = UnitFactionGroup,
    C_TaxiMap = C_TaxiMap, GetTaxiMapID = GetTaxiMapID, GetNumRoutes = GetNumRoutes,
    TaxiGetNodeSlot = TaxiGetNodeSlot, C_Traits = C_Traits, Constants = Constants,
}
GetTime = function() return now end
UnitOnTaxi = function() return onTaxi end
UnitFactionGroup = function() return faction end
GetTaxiMapID = function() return 1 end
local nodes = {
    { name = "Stormwind", kind = "CURRENT", id = 2 },
    { name = "Sentinel Hill", kind = "REACHABLE", id = 4 },
    { name = "Lakeshire", kind = "REACHABLE", id = 5 },
}
NumTaxiNodes = function() return #nodes end
TaxiNodeGetType = function(index) return nodes[index].kind end
TaxiNodeName = function(index) return nodes[index].name end
C_TaxiMap = { GetAllTaxiNodes = function()
    local result = {}
    for slot, node in ipairs(nodes) do result[slot] = { slotIndex = slot, nodeID = node.id } end
    return result
end }
local hops = {}
GetNumRoutes = function() return #hops + 1 end
TaxiGetNodeSlot = function(_, hop) return hops[hop - 1] end
Constants = { LegacyConsts = { LEGACY_TREE_ADVENTURE_ID = 123 } }
C_Traits = {
    GetConfigIDByTreeID = function() return 456 end,
    GetNodeInfo = function(_, id) assert(id == 110300); return { activeRank = perk and 1 or 0 } end,
}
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
    if mod.updater:IsShown() then mod.updater.scripts.OnUpdate(mod.updater, seconds) end
end
local function Depart(index)
    fire("TAXIMAP_OPENED")
    TakeTaxiNode(index or 2)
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

assert(addon.flightTimes.Alliance[2][4] == 78)
assert(addon.flightTimes.Horde[3203][21] == 120)
m_utilsFlightDB = { routes = { Stormwind = { ["Sentinel Hill"] = 999 } } }
mod.db.routes = { old = { route = 123 } }
assert(addon:EnableModule(mod))
assert(test.hookCount("TakeTaxiNode") == 1 and test.hookCount("TaxiRequestEarlyLanding") == 1)

Depart()
assert(mod.title.text == "Stormwind -> Sentinel Hill" and mod.timer.text == "Remaining: ~1:18")
Tick(20)
assert(mod.timer.text == "Remaining: ~0:58")
Land(58)
assert(m_utilsFlightDB.routes.Stormwind["Sentinel Hill"] == 999 and mod.db.routes.old.route == 123)

nodes[1], nodes[2] = { name = "Sentinel Hill", kind = "CURRENT", id = 4 },
    { name = "Stormwind", kind = "REACHABLE", id = 2 }
Depart()
assert(mod.timer.text == "Remaining: ~1:22", "Reverse direction must use its own time")
Land(1)
nodes[1], nodes[2] = { name = "Stormwind", kind = "CURRENT", id = 2 },
    { name = "Sentinel Hill", kind = "REACHABLE", id = 4 }
perk = true
Depart()
assert(mod.timer.text == "Remaining: ~1:05")
Land(1)
perk = false
faction = "Horde"
Depart()
assert(mod.timer.text == "Elapsed: 0:00", "Wrong faction must not use Alliance times")
Land(1)
faction = "Alliance"

-- Full-trip times take precedence, even if a hop is exposed by the map.
hops = { 2 }
Depart(3)
assert(mod.timer.text == "Remaining: ~1:53")
Land(1)
-- Unknown full trip: sum only the actual route legs.
local original = addon.flightTimes.Alliance[2][5]
addon.flightTimes.Alliance[2][5] = nil
Depart(3)
assert(mod.timer.text == "Remaining: ~3:28")
Land(1)
local leg = addon.flightTimes.Alliance[4][5]
addon.flightTimes.Alliance[4][5] = nil
Depart(3)
assert(mod.timer.text == "Elapsed: 0:00")
Land(1)
addon.flightTimes.Alliance[2][5], addon.flightTimes.Alliance[4][5] = original, leg
hops = {}

-- Missing map APIs and interrupted trips fall back to elapsed time.
C_TaxiMap = nil
Depart()
assert(mod.timer.text == "Elapsed: 0:00")
Land(1)
C_TaxiMap = { GetAllTaxiNodes = function()
    local result = {}
    for slot, node in ipairs(nodes) do result[slot] = { slotIndex = slot, nodeID = node.id } end
    return result
end }
Depart()
Tick(10)
TaxiRequestEarlyLanding()
Tick(1)
assert(mod.timer.text == "Elapsed: 0:11")
Land(1)

for _, mode in ipairs({ "state", "event" }) do
    takeoffMode = mode
    fire("TAXIMAP_OPENED")
    TakeTaxiNode(2)
    assert(mod.timer.text == "Remaining: ~1:18")
    Land(1)
end
takeoffMode = nil

Depart()
mod.display.scripts.OnDragStart()
mod.display.centerX, mod.display.centerY = 1100, 620
mod.display.scripts.OnDragStop()
assert(mod.db.position.x == 140 and mod.db.position.y == 80)
fire("PLAYER_LEAVING_WORLD")
assert(not mod.display:IsShown() and not mod.flight)
fire("PLAYER_ENTERING_WORLD")
assert(mod.title.text == "Flight")
Land(1)
assert(addon:DisableModule(mod))
assert(not mod.updater:IsShown() and not mod.updater.scripts.OnUpdate)
assert(addon:EnableModule(mod))
assert(test.hookCount("TakeTaxiNode") == 1)
local savedDB = m_utilsDB
mod:OnDisable()
mod.enabled = false
mod, addon = test.reload(savedDB)
assert(mod.enabled and mod.db.position.x == 140)
Depart()
assert(mod.timer.text == "Remaining: ~1:18")
Land(1)
for name, value in pairs(old) do _G[name] = value end
