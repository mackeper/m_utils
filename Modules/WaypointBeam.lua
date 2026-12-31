local addon = _G.m_utils
local mod = addon and addon:GetModule("m_navigate")
if not mod then return end

-- Follows one waypoint with the game's own map pin, and draws a beam where the game says its followed point is on screen.
-- Addons cannot place anything in the world itself.
local SAME_POINT = 1e-3
local RESTORE_WAIT = 1                          -- after login, the game may not have its own target yet
local MIN_WIDTH, MAX_WIDTH = 36, 90
local GOLD, BLUE = { 1, 0.78, 0.2 }, { 0.35, 0.75, 1 }

local function Plain(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- The function's plain result, or nil when it is missing, fails or is hidden from addons.
local function Ask(api, name, ...)
    local fn = type(api) == "table" and api[name]
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return Plain(value) end
end

function mod:CanFollow()
    return type(C_Map) == "table" and type(C_Map.SetUserWaypoint) == "function" and type(UiMapPoint) == "table"
        and type(C_SuperTrack) == "table" and type(C_SuperTrack.SetSuperTrackedUserWaypoint) == "function"
end

-- Why there can be no beam, or nil.
local function BeamProblem()
    if not mod:CanFollow() or type(C_Navigation) ~= "table" or type(C_Navigation.GetFrame) ~= "function" then
        return "No beam: not supported"
    end
    if Ask(C_CVar, "GetCVar", "showInGameNavigation") == "0" then return "No beam: game navigation is off" end
end

function mod:GetConfigStatus()
    return self.db.showBeam ~= false and BeamProblem() or "On"
end

-- Following --------------------------------------------------------------------------------------------------------

local function GameWaypointIs(point)
    if not point or not Ask(C_Map, "HasUserWaypoint") then return false end
    local current = Ask(C_Map, "GetUserWaypoint")
    if not current or Plain(current.uiMapID) ~= point.mapID or not current.position then return false end
    local x, y = Plain(current.position.x), Plain(current.position.y)
    return x ~= nil and y ~= nil and math.abs(x - point.x) < SAME_POINT and math.abs(y - point.y) < SAME_POINT
end

-- Changing the game's pin from addon code redraws the quest tracker and the open map as that code, which the game can
-- then block. So it waits for the end of combat and for the map to close.
local function CanWrite()
    return not InCombatLockdown() and not (WorldMapFrame and WorldMapFrame:IsShown())
end

-- self.follow is a change that is still waiting: a waypoint, or false to follow none.
function mod:ApplyFollow()
    local wanted = self.follow
    if wanted == nil or not self:CanFollow() or not CanWrite() then return end
    self.follow = nil
    if not wanted then
        -- Leave a pin that you or another addon has set since.
        if GameWaypointIs(self.db.gameWaypoint) then pcall(C_Map.ClearUserWaypoint) end
        self.db.gameWaypoint = nil
    elseif Ask(C_Map, "CanSetUserWaypointOnMap", wanted.mapID) == false or not pcall(function()
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(wanted.mapID, wanted.x, wanted.y))
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end) then
        self:Print("The game cannot follow a waypoint on this map.")
    else
        self.db.gameWaypoint = { mapID = wanted.mapID, x = wanted.x, y = wanted.y }
    end
    self:FollowChanged()
end

function mod:FollowWaypoint(waypoint)
    for _, other in ipairs(self.db.waypoints) do other.followed = nil end
    -- Saved, so it is followed again after a reload.
    waypoint.followed = true
    self.restoreIn = nil
    if self:CanFollow() then self.follow = waypoint end
    self:ApplyFollow()
    self:RefreshBeamTarget()
end

function mod:StopFollowing()
    self.restoreIn = nil
    if self:CanFollow() then self.follow = false end
    self:ApplyFollow()
    self:RefreshBeamTarget()
end

function mod:IsFollowing(waypoint)
    if self.follow ~= nil then return self.follow == waypoint end
    return waypoint.followed == true and Ask(C_SuperTrack, "IsSuperTrackingUserWaypoint") == true and GameWaypointIs(waypoint)
end

function mod:WaypointRemoved(waypoint)
    if not waypoint.followed then return end
    -- When you have chosen a quest since, keep following that.
    local following = self:IsFollowing(waypoint)
    local nearest = following and self:GetNearestWaypoint()
    if nearest then self:FollowWaypoint(nearest) else self:StopFollowing() end
end

local function IsFollowingAnything()
    local any = Ask(C_SuperTrack, "IsSuperTrackingAnything")
    if any ~= nil then return any end
    return (Ask(C_SuperTrack, "GetSuperTrackedQuestID") or 0) ~= 0
        or Ask(C_SuperTrack, "IsSuperTrackingUserWaypoint") == true
end

function mod:UpdateFollow(elapsed)
    if self.restoreIn then
        self.restoreIn = self.restoreIn - elapsed
        if self.restoreIn <= 0 then
            self.restoreIn = nil
            if not IsFollowingAnything() then
                for _, waypoint in ipairs(self.db.waypoints) do
                    if waypoint.followed then self:FollowWaypoint(waypoint); break end
                end
            end
        end
    end
    self:ApplyFollow()
    self:RefreshBeamTarget()
end

function mod:FollowChanged()
    self:RefreshBeamTarget()
    if self.content and self.content:IsVisible() then self:RefreshList() end
end

-- Beam -------------------------------------------------------------------------------------------------------------

-- Returns the color and name for what the game follows, or nil for no beam. Pins of the game's own map icons are left
-- out: ForeverDungeonJournal follows those for a moment to find your position.
local function FindTarget(self)
    if self.db.showBeam == false or BeamProblem() then return end
    if Ask(C_SuperTrack, "IsSuperTrackingUserWaypoint") then
        for _, waypoint in ipairs(self.db.waypoints) do
            if GameWaypointIs(waypoint) then
                -- While a change waits, the game still points at the old waypoint.
                if self.follow ~= nil and self.follow ~= waypoint then return end
                return GOLD, self:GetWaypointName(waypoint)
            end
        end
        if self.follow == false or GameWaypointIs(self.db.gameWaypoint) then return end
        if self.db.beamOthers ~= false then return BLUE, "Map pin" end
        return
    end
    if self.db.beamOthers == false then return end
    local questID = Ask(C_SuperTrack, "GetSuperTrackedQuestID")
    if questID and questID ~= 0 then return BLUE, Ask(C_QuestLog, "GetTitleForQuestID", questID) or "" end
    if Ask(C_SuperTrack, "IsSuperTrackingCorpse") then return BLUE, CORPSE or "Corpse" end
end

function mod:RefreshBeamTarget()
    if not self.beam then return end
    local color, name = FindTarget(self)
    self.beamActive = color ~= nil
    if color then
        self.beam.texture:SetVertexColor(color[1], color[2], color[3], 0.9)
        self.beam.label:SetTextColor(color[1], color[2], color[3])
        self.beam.label:SetText(name)
    end
    self:UpdateBeam()
end

-- Runs every frame while there is a target. The beam is anchored to the game's frame, so it moves with it.
function mod:UpdateBeam()
    local beam = self.beam
    local target = self.beamActive and Ask(C_Navigation, "GetFrame")
    -- A clamped position is at the edge of the screen, not at the point.
    if not target or Ask(C_Navigation, "HasValidScreenPosition") ~= true
        or Ask(C_Navigation, "WasClampedToScreen") ~= false then
        beam:Hide()
        return
    end
    if beam.target ~= target then
        beam:ClearAllPoints()
        beam:SetPoint("BOTTOM", target, "CENTER", 0, 0)
        beam.target = target
    end
    local distance = Ask(C_Navigation, "GetDistance")
    if type(distance) ~= "number" or distance <= 0 then distance = 100 end
    beam:SetSize(math.max(MIN_WIDTH, math.min(MAX_WIDTH, 5000 / distance)), UIParent:GetHeight() * 1.2)
    beam:SetAlpha(math.max(0, math.min(1, (distance - 3) / 7)))
    beam:Show()
end

function mod:EnableBeam()
    if not self.beam then
        local beam = self:TrackFrame(CreateFrame("Frame", nil, UIParent))
        beam:SetFrameStrata("BACKGROUND")
        beam:EnableMouse(false)
        beam:Hide()
        beam.texture = beam:CreateTexture(nil, "BACKGROUND")
        beam.texture:SetTexture("Interface\\AddOns\\m_utils\\Textures\\WaypointBeam")
        beam.texture:SetAllPoints()
        beam.label = beam:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        -- Above the game's own marker, which has the distance below it.
        beam.label:SetPoint("BOTTOM", beam, "BOTTOM", 0, 36)
        self.beam = beam
        self.beamDriver = self:TrackFrame(CreateFrame("Frame", nil, UIParent))
        self.beamDriver:SetScript("OnUpdate", function()
            if self.beamActive then self:UpdateBeam() end
        end)
    end
    self.beamDriver:Show()
    self.follow, self.restoreIn = nil, RESTORE_WAIT
    for _, event in ipairs({ "SUPER_TRACKING_CHANGED", "USER_WAYPOINT_UPDATED" }) do
        if C_EventUtils.IsEventValid(event) then self:RegisterEvent(event, self.FollowChanged) end
    end
    self:RegisterEvent("PLAYER_REGEN_ENABLED", self.ApplyFollow)
    self:RefreshBeamTarget()
end

function mod:DisableBeam()
    if not self.beam then return end
    self.beamActive, self.restoreIn = false, nil
    self.follow = false
    self:ApplyFollow()
    self.follow, self.beamActive = nil, false
    self.beam:Hide()
end
