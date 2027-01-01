local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_navigate",
    description = "Waypoints on the map and minimap, with a beam to the one you follow. Add one with /way 46, 74.",
    defaultEnabled = true,
})

local USAGE = "Usage: /way 46, 74 Name, or /way Westfall 46, 74 Name (coordinates from 0 to 100, the name is optional)."
local NAME_LIMIT = 60
local ROW_HEIGHT = 34
local DEFAULT_ARRIVAL = 15

-- Kept only while playing: where waypoints are in the world, and which ones you have been away from.
local places = setmetatable({}, { __mode = "k" })
local armed = setmetatable({}, { __mode = "k" })
local zones

local function Plain(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function CleanName(name)
    name = (name or ""):gsub("|", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if #name > NAME_LIMIT then
        -- Do not leave half a character at the end.
        name = name:sub(1, NAME_LIMIT):gsub("[\192-\255][\128-\191]*$", "")
    end
    return name ~= "" and name or nil
end

-- Zones ------------------------------------------------------------------------------------------------------------

function mod:GetCurrentMap()
    return C_Map and C_Map.GetBestMapForUnit and Plain(C_Map.GetBestMapForUnit("player")) or nil
end

-- All zones as { name, mapID }, longest name first, in the game's language.
local function GetZones()
    if zones then return zones end
    if not C_Map or not C_Map.GetMapChildrenInfo or not C_Map.GetMapInfo then return {} end
    local root = mod:GetCurrentMap()
    for _ = 1, 10 do
        local info = root and C_Map.GetMapInfo(root)
        if not info or not info.parentMapID or info.parentMapID == 0 then break end
        root = info.parentMapID
    end
    local found = {}
    for _, info in ipairs(root and C_Map.GetMapChildrenInfo(root, Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3, true)
        or {}) do
        if info.name and info.name ~= "" then
            local name = info.name:lower()
            found[#found + 1] = { name = name, mapID = info.mapID }
            -- People write "Barrens" for The Barrens.
            if name:find("^the ") then found[#found + 1] = { name = name:sub(5), mapID = info.mapID } end
        end
    end
    table.sort(found, function(a, b)
        if #a.name ~= #b.name then return #a.name > #b.name end
        return a.mapID < b.mapID
    end)
    if #found > 0 then zones = found end
    return found
end

local function IsLetter(byte)
    return byte ~= nil and (byte >= 128 or string.char(byte):find("%w") ~= nil)
end

-- The map ID of the zone named in the text, and where its name ends. atStart accepts only a name the text starts with.
function mod:FindZone(text, atStart)
    text = text:lower()
    for _, zone in ipairs(GetZones()) do
        local from = 1
        while true do
            local first, last = text:find(zone.name, from, true)
            if not first or atStart and first > 1 then break end
            if not IsLetter(first > 1 and text:byte(first - 1) or nil) and not IsLetter(text:byte(last + 1)) then
                return zone.mapID, last
            end
            from = first + 1
        end
    end
end

-- Names and distances ----------------------------------------------------------------------------------------------

function mod:GetPlaceText(mapID, x, y)
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    return string.format("%s %.1f, %.1f", info and info.name or tostring(mapID), x * 100, y * 100)
end

function mod:GetWaypointName(waypoint)
    return waypoint.name or self:GetPlaceText(waypoint.mapID, waypoint.x, waypoint.y)
end

-- position is a map position from the game. Returns nil where the game has no world position.
local function WorldPlace(mapID, position)
    if not position or not C_Map.GetWorldPosFromMapPos then return end
    local continent, world = C_Map.GetWorldPosFromMapPos(mapID, position)
    continent, world = Plain(continent), Plain(world)
    if not continent or not world then return end
    local x, y = world:GetXY()
    x, y = Plain(x), Plain(y)
    if x and y then return { continent = continent, x = x, y = y } end
end

-- Where the player is, for GetDistance.
function mod:GetPlayerPlace()
    local mapID = self:GetCurrentMap()
    local position = mapID and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
    if not position then return end
    local x, y = position:GetXY()
    x, y = Plain(x), Plain(y)
    if not x or not y then return end
    return { mapID = mapID, x = x, y = y, world = WorldPlace(mapID, position) }
end

-- Yards to a waypoint, or nil when it is on another continent or the game does not say where you are.
function mod:GetDistance(waypoint, player)
    player = player or self:GetPlayerPlace()
    if not player then return end
    if player.world and not places[waypoint] and CreateVector2D then
        places[waypoint] = WorldPlace(waypoint.mapID, CreateVector2D(waypoint.x, waypoint.y))
    end
    local place = places[waypoint]
    if player.world and place then
        if place.continent ~= player.world.continent then return end
        return math.sqrt((place.x - player.world.x) ^ 2 + (place.y - player.world.y) ^ 2)
    end
    if waypoint.mapID ~= player.mapID then return end
    local width, height = C_Map.GetMapWorldSize(player.mapID)
    if not width or not height then return end
    return math.sqrt(((waypoint.x - player.x) * width) ^ 2 + ((waypoint.y - player.y) * height) ^ 2)
end

function mod:GetDistanceText(waypoint, player)
    local distance = self:GetDistance(waypoint, player)
    return distance and string.format("%d yd", math.floor(distance + 0.5)) or nil
end

-- Adding and removing ----------------------------------------------------------------------------------------------

-- x and y are from 0 to 1. The new waypoint is followed right away.
function mod:AddWaypoint(mapID, x, y, name)
    if not mapID then
        self:Print("Your current zone map is unavailable.")
        return
    end
    local waypoint = { mapID = mapID, x = x, y = y, name = CleanName(name) }
    table.insert(self.db.waypoints, waypoint)
    self:Print("Added waypoint: " .. (waypoint.name and waypoint.name .. ", " or "") .. self:GetPlaceText(mapID, x, y) .. ".")
    self:FollowWaypoint(waypoint)
    self:Refresh()
    return waypoint
end

function mod:HandleCommand(input)
    local mapID, rest = input:match("^%s*#(%d+)%s+(.*)$")
    mapID = tonumber(mapID)
    if mapID then
        if not C_Map.GetMapInfo(mapID) then
            self:Print("There is no map #" .. mapID .. ".")
            return
        end
    else
        rest = input:gsub("^%s+", "")
        local zone, last = self:FindZone(rest, true)
        if zone then mapID, rest = zone, rest:sub(last + 1) end
    end
    local x, y, name = rest:match("^%s*(%d*%.?%d+)%s*,%s*(%d*%.?%d+)(.*)$")
    if not x then x, y, name = rest:match("^%s*(%d*%.?%d+)%s+(%d*%.?%d+)(.*)$") end
    x, y = tonumber(x), tonumber(y)
    if not x or not y or x > 100 or y > 100 or not name:find("^%s") and name ~= "" then
        self:Print(USAGE)
        return
    end
    self:AddWaypoint(mapID or self:GetCurrentMap(), x / 100, y / 100, name)
end

-- Leaving a name box saves it, so do that while the rows still show the same waypoints.
function mod:SaveNames()
    for _, row in ipairs(self.rows or {}) do row.name:ClearFocus() end
end

function mod:RenameWaypoint(waypoint, name)
    waypoint.name = CleanName(name)
    self:Refresh()
end

function mod:RemoveWaypoint(index)
    self:SaveNames()
    local waypoint = table.remove(self.db.waypoints, index)
    if waypoint then self:WaypointRemoved(waypoint) end
    self:Refresh()
end

function mod:RemoveAll()
    self:SaveNames()
    self.db.waypoints = {}
    self:StopFollowing()
    self:Refresh()
end

function mod:GetNearestWaypoint()
    local player, nearest, best = self:GetPlayerPlace(), nil, nil
    for _, waypoint in ipairs(self.db.waypoints) do
        local distance = self:GetDistance(waypoint, player) or math.huge
        if not best or distance < best then nearest, best = waypoint, distance end
    end
    return nearest
end

function mod:GetArrivalDistance()
    return self.db.arrivalDistance or DEFAULT_ARRIVAL
end

-- A waypoint counts as reached only after you have been farther away, so one added where you stand stays.
function mod:CheckArrival()
    if self.db.removeOnArrival == false or #self.db.waypoints == 0 or UnitOnTaxi and UnitOnTaxi("player") then return end
    local player, range = self:GetPlayerPlace(), self:GetArrivalDistance()
    if not player then return end
    for i = #self.db.waypoints, 1, -1 do
        local waypoint = self.db.waypoints[i]
        local distance = self:GetDistance(waypoint, player)
        if distance and distance > range then
            armed[waypoint] = true
        elseif distance and armed[waypoint] then
            self:Print("Reached " .. self:GetWaypointName(waypoint) .. ".")
            self:RemoveWaypoint(i)
        end
    end
end

-- Map markers ------------------------------------------------------------------------------------------------------

function mod:CreatePin(parent, index)
    local pin = self:TrackFrame(CreateFrame("Frame", nil, parent))
    pin:SetSize(20, 20)
    pin:SetFrameLevel(parent:GetFrameLevel() + 10)
    local icon = pin:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
    local label = pin:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER")
    label:SetText(index)
    -- Hovering only: clicks go to the map below.
    if pin.SetMouseMotionEnabled then pin:SetMouseMotionEnabled(true) end
    pin:SetScript("OnEnter", function()
        local waypoint = self.db.waypoints[index]
        if not waypoint then return end
        GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
        GameTooltip:SetText(self:GetWaypointName(waypoint))
        if waypoint.name then
            GameTooltip:AddLine(self:GetPlaceText(waypoint.mapID, waypoint.x, waypoint.y), 1, 1, 1)
        end
        local distance = self:GetDistanceText(waypoint)
        if distance then GameTooltip:AddLine(distance, 0.8, 0.8, 0.8) end
        GameTooltip:Show()
    end)
    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pin:SetScript("OnHide", function() if GameTooltip:IsOwned(pin) then GameTooltip:Hide() end end)
    return pin
end

function mod:UpdateWorldPins()
    if not self.worldPins then return end
    for _, pin in pairs(self.worldPins) do pin:Hide() end
    -- The world map is loaded on demand; don't force it to load or open.
    local map = WorldMapFrame
    if not self.enabled or not map or not map:IsShown() then return end
    local canvas = map:GetCanvas()
    local width, height = canvas:GetWidth(), canvas:GetHeight()
    local scale = 1 / map:GetCanvasScale()
    local openMap = OpenMapAPI
    local stitched = openMap and openMap.major == 1 and openMap.IsStitched()
    local frameLevel = canvas:GetFrameLevel() + 10
    if stitched and openMap.ArtTopLevel then
        frameLevel = math.max(frameLevel, (openMap.ArtTopLevel() or 0) + 1)
    end
    for i, waypoint in ipairs(self.db.waypoints) do
        local x, y
        if stitched then
            local u, v = openMap.WorldFromMap(waypoint.mapID, waypoint.x, waypoint.y)
            if u and v then x, y = openMap.MapFromWorld(map:GetMapID(), u, v) end
        elseif waypoint.mapID == map:GetMapID() then
            x, y = waypoint.x, waypoint.y
        end
        if x and y then
            local pin = self.worldPins[i]
            if not pin then
                pin = self:CreatePin(canvas, i)
                self.worldPins[i] = pin
            end
            -- Canvas parenting follows pan/zoom; inverse scaling keeps icons readable.
            pin:SetFrameLevel(frameLevel)
            pin:SetScale(scale)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", canvas, "TOPLEFT", x * width / scale, -y * height / scale)
            pin:Show()
        end
    end
end

function mod:UpdatePins()
    if #self.pins == 0 then return end
    if not self.enabled or #self.db.waypoints == 0 then
        for _, pin in ipairs(self.pins) do pin:Hide() end
        return
    end
    local mapID = C_Map.GetBestMapForUnit("player")
    local position = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
    local width, height
    if position then width, height = C_Map.GetMapWorldSize(mapID) end
    local radius = C_Minimap.GetViewRadius()
    local ready = position and width and height and radius > 0
    local px, py
    if ready then px, py = position:GetXY() end
    local angle = 0
    if GetCVar("rotateMinimap") == "1" and not C_Minimap.IsRotateMinimapIgnored() then
        angle = GetPlayerFacing() or 0
    end
    local cos, sin = math.cos(angle), math.sin(angle)
    local screenRadius = math.max(0, math.min(Minimap:GetWidth(), Minimap:GetHeight()) / 2 - 10)
    for i, pin in ipairs(self.pins) do
        local waypoint = self.db.waypoints[i]
        if ready and waypoint and waypoint.mapID == mapID then
            local dx = (waypoint.x - px) * width
            local dy = (py - waypoint.y) * height
            local x, y = dx * cos + dy * sin, dy * cos - dx * sin
            -- Distant waypoints stay at the minimap edge to indicate direction.
            local scale = screenRadius / math.max(radius, math.sqrt(x * x + y * y))
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", Minimap, "CENTER", x * scale, y * scale)
            pin:Show()
        else
            pin:Hide()
        end
    end
end

function mod:Refresh()
    if self.pins then
        for i = 1, #self.db.waypoints do
            if not self.pins[i] then
                self.pins[i] = self:CreatePin(Minimap, i)
            end
        end
        self:UpdatePins()
    end
    self:UpdateWorldPins()
    self:RefreshList()
end

-- Settings ---------------------------------------------------------------------------------------------------------

function mod:CreateRow(index)
    local row = CreateFrame("Frame", nil, self.content)
    row:SetSize(self.content:GetWidth(), ROW_HEIGHT - 2)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
    row.number = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.number:SetPoint("LEFT", 0, 0)
    row.number:SetText(index .. ".")
    row.name = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.name:SetPoint("LEFT", 32, 0)
    row.name:SetSize(190, 26)
    row.name:SetAutoFocus(false)
    row.name:SetScript("OnEnterPressed", function() row.name:ClearFocus() end)
    row.name:SetScript("OnEscapePressed", function()
        row.name:SetText(row.waypoint.name or "")
        row.name:ClearFocus()
    end)
    row.name:SetScript("OnEditFocusLost", function() self:RenameWaypoint(row.waypoint, row.name:GetText()) end)
    row.name:SetScript("OnHide", function() row.name:ClearFocus() end)
    row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.label:SetPoint("LEFT", 234, 0)
    row.label:SetWidth(row:GetWidth() - 234 - 190)
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false)
    row.follow = addon:CreateButton("choice", nil, row)
    row.follow:SetPoint("RIGHT", -92, 0)
    row.follow:SetSize(92, 26)
    row.follow:SetScript("OnClick", function()
        self:FollowWaypoint(row.waypoint)
        self:Refresh()
    end)
    row.remove = addon:CreateButton("danger", nil, row)
    row.remove:SetPoint("RIGHT", 0, 0)
    row.remove:SetSize(84, 26)
    row.remove:SetText("Remove")
    row.remove:SetScript("OnClick", function() self:RemoveWaypoint(index) end)
    return row
end

function mod:RefreshList()
    if not self.content then return end
    local waypoints = self.db and self.db.waypoints or {}
    local player = #waypoints > 0 and self:GetPlayerPlace() or nil
    for i, waypoint in ipairs(waypoints) do
        local row = self.rows[i] or self:CreateRow(i)
        self.rows[i] = row
        row.waypoint = waypoint
        if not row.name:HasFocus() then row.name:SetText(waypoint.name or "") end
        local distance = self.enabled and self:GetDistanceText(waypoint, player)
        row.label:SetText(self:GetPlaceText(waypoint.mapID, waypoint.x, waypoint.y)
            .. (distance and "  |cff8a9296" .. distance .. "|r" or ""))
        local following = self:IsFollowing(waypoint)
        row.follow:SetText(following and "Following" or "Follow")
        if following then row.follow:LockHighlight() else row.follow:UnlockHighlight() end
        row.follow:SetEnabled(self.enabled and self:CanFollow())
        row:Show()
    end
    for i = #waypoints + 1, #self.rows do self.rows[i]:Hide() end
    self.content:SetSize(self.content:GetWidth(), math.max(1, #waypoints * ROW_HEIGHT))
    self.empty:SetText(#waypoints == 0 and "No waypoints. Add one with /way 46, 74 or from the Chat tab of Quick Chat." or "")
    self.removeAll:SetEnabled(#waypoints > 0)
end

-- Lifecycle --------------------------------------------------------------------------------------------------------

function mod:OnEnable()
    self.db.waypoints = self.db.waypoints or {}
    self.pins = self.pins or {}
    self.worldPins = self.worldPins or {}
    self:RegisterSlashCommand("way", self.HandleCommand)
    if not self.updater then self.updater = self:TrackFrame(CreateFrame("Frame")) end
    self.elapsed, self.listElapsed = 0, 0
    self.updater:SetScript("OnUpdate", function(_, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed < 0.1 then return end
        self.listElapsed = self.listElapsed + self.elapsed
        self:UpdateFollow(self.elapsed)
        self.elapsed = 0
        self:CheckArrival()
        self:UpdatePins()
        self:UpdateWorldPins()
        if self.listElapsed >= 0.5 then
            self.listElapsed = 0
            if self.content and self.content:IsVisible() then self:RefreshList() end
        end
    end)
    self.updater:Show()
    self:EnableBeam()
    self:Refresh()
end

function mod:OnDisable()
    if self.updater then self.updater:SetScript("OnUpdate", nil) end
    self:DisableBeam()
end

mod.configHelp = "Type /way 46, 74 Gold vein for your zone, or /way Westfall 46, 74 for another. The name is optional.\n\n"
    .. "The game can follow one point at a time. The beam is drawn over hills and buildings, and disappears while the "
    .. "point is behind you; the game's own marker then shows the direction. In combat or with the map open, a change of "
    .. "the followed waypoint waits until that ends."

function mod:BuildConfigUI(parent, offset)
    local function Check(name, key, text, help)
        local check = CreateFrame("CheckButton", name, parent, "UICheckButtonTemplate")
        local label = _G[name .. "Text"]
        label:SetText(text)
        check:SetChecked(self.db[key] ~= false)
        check:SetScript("OnClick", function(button)
            self.db[key] = button:GetChecked() == true
            if self.enabled then self:RefreshBeamTarget() end
        end)
        offset = addon:PlaceConfigCheck(parent, offset, check, label, help)
    end
    Check("m_utilsNavigateBeam", "showBeam", "Show beam",
        "A beam of light at the waypoint you follow, visible from far away.")
    local design = addon:CreateMenuDropdown("m_utilsNavigateBeamDesign", parent, {}, function(dropdown, root)
        for _, entry in ipairs(self.beamDesigns) do
            root:CreateButton(entry.name, function()
                self:SetBeamDesign(entry.key)
                dropdown.label:SetText(entry.name)
            end)
        end
    end)
    design.label:SetText(self:GetBeamDesign().name)
    local designLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    designLabel:SetText("Beam design")
    offset = addon:PlaceConfigDropdown(parent, offset, design, designLabel,
        "How the beam looks. It changes right away, so you can compare while following a waypoint.")
    Check("m_utilsNavigateBeamOthers", "beamOthers", "Beam for quests and other targets",
        "A blue beam when the game follows a quest, a map pin or your corpse.")
    Check("m_utilsNavigateArrival", "removeOnArrival", "Remove on arrival",
        "Removes a waypoint when you reach it, and follows the nearest one left.")
    local slider = CreateFrame("Slider", "m_utilsNavigateArrivalDistance", parent, "OptionsSliderTemplate")
    slider:SetMinMaxValues(5, 50)
    slider:SetValueStep(5)
    slider:SetObeyStepOnDrag(true)
    _G.m_utilsNavigateArrivalDistanceLow:SetText("")
    _G.m_utilsNavigateArrivalDistanceHigh:SetText("")
    local label = _G.m_utilsNavigateArrivalDistanceText
    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value / 5 + 0.5) * 5
        self.db.arrivalDistance = value ~= DEFAULT_ARRIVAL and value or nil
        label:SetText("Arrival distance: " .. value .. " yd")
    end)
    slider:SetValue(self:GetArrivalDistance())
    offset = addon:PlaceConfigSlider(parent, offset, slider, label, "How close counts as reaching a waypoint.")

    self.rows = {}
    offset = offset - 12
    for _, heading in ipairs({ { "Name", 48 }, { "Place", 250 } }) do
        local text = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        text:SetPoint("TOPLEFT", heading[2], offset - 9)
        text:SetText(heading[1])
    end
    self.removeAll = addon:CreateButton("danger", "m_utilsNavigateRemoveAll", parent)
    self.removeAll:SetPoint("TOPRIGHT", -46, offset)
    self.removeAll:SetSize(120, 28)
    self.removeAll:SetText("Remove all")
    self.removeAll:SetScript("OnClick", function() self:RemoveAll() end)
    offset = offset - 36
    self.empty = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.empty:SetPoint("TOPLEFT", 16, offset - 8)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, offset)
    scroll:SetSize(parent:GetWidth() - 62, parent:GetHeight() + offset - 8)
    self.content = CreateFrame("Frame", nil, scroll)
    self.content:SetSize(scroll:GetWidth(), 1)
    scroll:SetScrollChild(self.content)
    parent:HookScript("OnShow", function() self:RefreshList() end)
    self:RefreshList()
end
