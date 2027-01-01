local test = ...
local mod, addon, command, tick = test.mod, test.addon, test.command, test.tick
local names = { "UiMapPoint", "C_SuperTrack", "C_Navigation", "C_QuestLog", "InCombatLockdown", "WorldMapFrame", "issecretvalue",
    "C_Minimap" }
local saved = {}
for _, name in ipairs(names) do saved[name] = _G[name] end
local savedCVar = C_CVar.GetCVar

-- A model of the game's pin, what it follows, and where that is on screen.
local pin, tracked, quest, combat, writes = nil, false, 0, false, 0
local valid, clamped, distance, navFrame = true, false, 200, CreateFrame("Frame")
local settable, secret, navigation = true, {}, "1"
local function Fire(event) mod._eventFrame.scripts.OnEvent(mod._eventFrame, event) end
local function Write()
    assert(not combat and not (WorldMapFrame and WorldMapFrame:IsShown()), "Changed the game's waypoint at a bad time")
    writes = writes + 1
end
C_Map.HasUserWaypoint = function() return pin ~= nil end
C_Map.GetUserWaypoint = function() return pin end
C_Map.CanSetUserWaypointOnMap = function() return settable end
C_Map.SetUserWaypoint = function(point) Write(); pin = point; Fire("USER_WAYPOINT_UPDATED") end
C_Map.ClearUserWaypoint = function() Write(); pin, tracked = nil, false; Fire("USER_WAYPOINT_UPDATED") end
UiMapPoint = { CreateFromCoordinates = function(id, x, y) return { uiMapID = id, position = { x = x, y = y } } end }
C_SuperTrack = {
    SetSuperTrackedUserWaypoint = function(on)
        tracked = on
        if on then quest = 0 end
        Fire("SUPER_TRACKING_CHANGED")
    end,
    IsSuperTrackingUserWaypoint = function() return tracked end,
    IsSuperTrackingAnything = function() return tracked or quest ~= 0 end,
    GetSuperTrackedQuestID = function() return quest end,
}
local function FollowQuest(id) quest, tracked = id, false; Fire("SUPER_TRACKING_CHANGED") end
C_Navigation = {
    GetFrame = function() return navFrame end,
    HasValidScreenPosition = function() return valid end,
    WasClampedToScreen = function() return clamped end,
    GetDistance = function() return distance end,
}
local area
C_Minimap = setmetatable({ IsInsideQuestBlob = function(id) return id == area end }, { __index = saved.C_Minimap })
C_QuestLog = { GetTitleForQuestID = function(id) return "Quest " .. id end }
C_CVar.GetCVar = function(name) if name == "showInGameNavigation" then return navigation end return savedCVar(name) end
InCombatLockdown = function() return combat end
issecretvalue = function(value) return value == secret end
WorldMapFrame = nil

local ok, err = xpcall(function()
    local beam = mod.beam
    local function Shown(text)
        mod.beamDriver.scripts.OnUpdate()
        return beam:IsShown() and (not text or beam.label:GetText() == text)
    end
    local function PinAt(id, x) return pin and pin.uiMapID == id and pin.position.x == x end
    mod.db.gameWaypoint = nil
    mod:RemoveAll()
    tick()
    assert(not Shown())

    -- A new waypoint is followed. Follow moves the beam.
    command("70, 50 One"); command("90, 50 Two")
    assert(PinAt(1429, 0.9) and tracked and Shown("Two"))
    assert(beam.point[1] == "BOTTOM" and beam.point[2] == navFrame and beam.point[3] == "CENTER")
    assert(mod.rows[2].follow:GetText() == "Following" and mod.rows[1].follow:GetText() == "Follow")
    mod.rows[1].follow.scripts.OnClick()
    assert(PinAt(1429, 0.7) and Shown("One") and mod.rows[1].follow:GetText() == "Following")
    assert(mod.db.waypoints[1].followed and not mod.db.waypoints[2].followed)

    -- Hidden when the point is off screen, unknown, or kept from addons. Always wide enough to see, and faint up close.
    clamped = true; assert(not Shown())
    clamped, valid = false, false; assert(not Shown())
    valid = secret; assert(not Shown())
    valid, distance = true, 5000; assert(Shown() and beam.width == 36 and beam.alpha == 1)
    distance = secret; assert(Shown())
    distance = 3; assert(Shown() and beam.alpha == 0)
    distance = 200
    mod.db.showBeam = false; mod:RefreshBeamTarget(); assert(not Shown() and PinAt(1429, 0.7))
    mod.db.showBeam = nil; mod:RefreshBeamTarget(); assert(Shown("One"))
    navigation = "0"; mod:RefreshBeamTarget()
    assert(not Shown() and mod:GetConfigStatus():find("navigation is off", 1, true))
    navigation = "1"; mod:RefreshBeamTarget()
    assert(mod:GetConfigStatus() == "On")

    -- Designs change right away, from the settings too. Moving ones scroll; the others stay still.
    local dropdown = m_utilsNavigateBeamDesign
    assert(dropdown.label:GetText() == "Soft light" and beam.texture.textureID:find("WaypointBeam$"))
    local savedTime, now = GetTime, 100
    GetTime = function() return now end
    addon:FillMenu(dropdown.list, dropdown, 26) -- the settings are closed here; opening the list does this
    for index, design in ipairs(mod.beamDesigns) do
        local file = assert(io.open("Textures/" .. design.texture .. ".tga", "rb"), design.texture .. " is missing")
        local data = file:read("*a")
        file:close()
        local width, height = data:byte(13) + data:byte(14) * 256, data:byte(15) + data:byte(16) * 256
        assert(width == 64 and #data == 18 + width * height * 4 and data:byte(17) == 32 and data:byte(18) == 40)
        assert(not design.ratio or height / width == design.ratio, design.name .. " is stretched")
        dropdown.list.buttons[index].scripts.OnClick()
        assert(dropdown.label:GetText() == design.name and beam.texture.textureID:find(design.texture .. "$"))
        assert(Shown("One") and beam.width == 36 * design.scale)
        local before = beam.texture.texCoord
        now = now + 0.3
        assert(Shown())
        local after = beam.texture.texCoord
        assert((after[4] ~= before[4]) == (design.ratio ~= nil), design.name .. " moves wrongly")
        assert(design.ratio or after[3] == 0 and after[4] == 1, design.name .. " kept another design's position")
    end
    GetTime = savedTime
    assert(mod.db.beamDesign == "spiral")
    mod.db.beamDesign = "removed"; mod:RefreshBeamTarget()
    assert(beam.design.key == "soft" and Shown("One"))
    mod:SetBeamDesign("soft"); assert(mod.db.beamDesign == nil)

    -- The nearest waypoint left takes over.
    command("52, 50 Three"); command("95, 50 Four")
    mod:RemoveWaypoint(4)
    assert(PinAt(1429, 0.52) and Shown("Three"))

    -- A quest chosen later keeps the beam, also when the waypoint goes away.
    FollowQuest(77)
    mod:RefreshList() -- the settings are closed here; opening them does this
    assert(Shown("Quest 77") and mod.rows[3].follow:GetText() == "Follow")
    -- No beam inside the quest's area; it is back when you leave.
    area = 77; assert(not Shown(), "The beam stayed inside the quest area")
    area = 78; assert(Shown("Quest 77"))
    area = nil; assert(Shown("Quest 77"))
    mod.db.beamOthers = false; mod:RefreshBeamTarget(); assert(not Shown())
    mod.db.beamOthers = nil; mod:RefreshBeamTarget()
    mod:RemoveWaypoint(3)
    assert(quest == 77 and Shown("Quest 77") and pin == nil, "Removing a waypoint took the quest's beam")
    mod.rows[2].follow.scripts.OnClick()
    assert(Shown("Two") and quest == 0)
    area = 77; assert(Shown("Two"), "A quest area hid a waypoint's beam")
    area = nil

    -- In combat, and with the map open, changes wait and the old point has no beam.
    combat = true
    local before = writes
    command("30, 50 Five")
    tick()
    assert(writes == before and not Shown() and mod.rows[3].follow:GetText() == "Following")
    command("20, 50 Six")
    combat = false
    Fire("PLAYER_REGEN_ENABLED")
    assert(writes == before + 1 and PinAt(1429, 0.2) and Shown("Six"), "Only the latest choice should be applied")
    WorldMapFrame = CreateFrame("Frame")
    for _, name in ipairs({ "GetCanvas", "GetMapID", "GetCanvasScale" }) do
        WorldMapFrame[name] = name == "GetCanvas" and function() return navFrame end or function() return 1 end
    end
    mod:RemoveAll()
    tick()
    assert(pin and not Shown())
    WorldMapFrame:Hide()
    tick()
    assert(pin == nil and not Shown())

    -- A pin set by you or another addon is never cleared, and gets the other beam.
    command("70, 50 One")
    pin = UiMapPoint.CreateFromCoordinates(1429, 0.11, 0.5)
    Fire("USER_WAYPOINT_UPDATED")
    assert(Shown("Map pin"))
    mod:RemoveAll()
    assert(PinAt(1429, 0.11), "Cleared a pin of another addon")

    -- A map the game does not take.
    pin, tracked, settable = nil, false, false
    command("70, 50 One")
    test.lastMessageContains("cannot follow")
    assert(#mod.db.waypoints == 1 and pin == nil and not Shown())
    settable = true

    -- Turning the module off clears its pin; on again, or after a reload, it is followed unless a quest is.
    mod.rows[1].follow.scripts.OnClick()
    assert(Shown("One"))
    assert(addon:DisableModule("m_navigate"))
    assert(pin == nil and not beam:IsShown())
    assert(addon:EnableModule("m_navigate"))
    tick()
    assert(pin == nil)
    for _ = 1, 11 do tick() end
    assert(PinAt(1429, 0.7) and Shown("One"))
    assert(addon:DisableModule("m_navigate"))
    FollowQuest(5)
    assert(addon:EnableModule("m_navigate"))
    for _ = 1, 11 do tick() end
    assert(pin == nil and quest == 5 and Shown("Quest 5"))

    -- Without the game's functions, waypoints still work.
    C_SuperTrack, C_Navigation = nil, nil
    command("30, 50 Plain")
    tick()
    assert(#mod.db.waypoints == 2 and not Shown() and mod:GetConfigStatus():find("not supported", 1, true))
    assert(not mod.rows[1].follow:IsEnabled())
    mod:RemoveAll()
end, debug.traceback)

C_CVar.GetCVar = savedCVar
for _, name in ipairs(names) do _G[name] = saved[name] end
assert(ok, err)
