local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_navigate",
    description = "Add current-zone map and minimap waypoints with /way 46, 74. Manage saved waypoints below.",
    defaultEnabled = true,
})

function mod:HandleCommand(input)
    local x, y = input:match("^%s*(%d*%.?%d+)%s*,%s*(%d*%.?%d+)%s*$")
    if not x then x, y = input:match("^%s*(%d*%.?%d+)%s+(%d*%.?%d+)%s*$") end
    x, y = tonumber(x), tonumber(y)
    if not x or not y or x > 100 or y > 100 then
        self:Print("Usage: /way 46, 74 (coordinates from 0 to 100). Remove waypoints in the m_navigate tab.")
        return
    end
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then
        self:Print("Your current zone map is unavailable.")
        return
    end
    table.insert(self.db.waypoints, { mapID = mapID, x = x / 100, y = y / 100 })
    self:Refresh()
    self:Print(string.format("Added waypoint: %.1f, %.1f.", x, y))
end

function mod:RemoveWaypoint(index)
    table.remove(self.db.waypoints, index)
    self:Refresh()
end

function mod:RemoveAll()
    self.db.waypoints = {}
    self:Refresh()
end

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
    if not self.content then return end
    local waypoints = self.db and self.db.waypoints or {}
    for _, row in ipairs(self.rows) do row:Hide() end
    for i, waypoint in ipairs(waypoints) do
        local row = self.rows[i]
        if not row then
            row = CreateFrame("Frame", nil, self.content)
            row:SetSize(self.content:GetWidth(), 32)
            row:SetPoint("TOPLEFT", 0, -(i - 1) * 34)
            row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.label:SetPoint("LEFT", 0, 0)
            row.label:SetWidth(row:GetWidth() - 110)
            row.label:SetJustifyH("LEFT")
            row.remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            row.remove:SetPoint("RIGHT", 0, 0)
            row.remove:SetSize(90, 26)
            row.remove:SetText("Remove")
            row.remove:SetScript("OnClick", function() self:RemoveWaypoint(i) end)
            self.rows[i] = row
        end
        local info = C_Map.GetMapInfo(waypoint.mapID)
        row.label:SetText(string.format("%d. %s — %.1f, %.1f",
            i, info and info.name or tostring(waypoint.mapID), waypoint.x * 100, waypoint.y * 100))
        row:Show()
    end
    self.content:SetSize(self.content:GetWidth(), math.max(1, #waypoints * 34))
    self.empty:SetText(#waypoints == 0 and "No waypoints. Add one with /way 46, 74." or "")
    self.removeAll:SetEnabled(#waypoints > 0)
end

function mod:OnEnable()
    self.db.waypoints = self.db.waypoints or {}
    self.pins = self.pins or {}
    self.worldPins = self.worldPins or {}
    self:RegisterSlashCommand("way", self.HandleCommand)
    if not self.updater then self.updater = self:TrackFrame(CreateFrame("Frame")) end
    self.elapsed = 0
    self.updater:SetScript("OnUpdate", function(_, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed >= 0.1 then
            self.elapsed = 0
            self:UpdatePins()
            self:UpdateWorldPins()
        end
    end)
    self.updater:Show()
    self:Refresh()
end

function mod:OnDisable()
    if self.updater then self.updater:SetScript("OnUpdate", nil) end
end

function mod:BuildConfigUI(parent, offset)
    self.rows = {}
    self.removeAll = CreateFrame("Button", "m_utilsNavigateRemoveAll", parent, "UIPanelButtonTemplate")
    self.removeAll:SetPoint("TOPRIGHT", -24, offset)
    self.removeAll:SetSize(120, 28)
    self.removeAll:SetText("Remove all")
    self.removeAll:SetScript("OnClick", function() self:RemoveAll() end)
    self.empty = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.empty:SetPoint("TOPLEFT", 24, offset - 44)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 24, offset - 70)
    scroll:SetSize(parent:GetWidth() - 70, parent:GetHeight() + offset - 94)
    self.content = CreateFrame("Frame", nil, scroll)
    self.content:SetSize(scroll:GetWidth(), 1)
    scroll:SetScrollChild(self.content)
    self:Refresh()
end
