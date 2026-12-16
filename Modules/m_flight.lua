local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_flight",
    description = "Flight timer with bundled route estimates. Drag the timer while flying to reposition it.",
    defaultEnabled = true,
})

local function FormatTime(seconds)
    seconds = math.max(0, math.floor(seconds))
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function HasFrequentFlier()
    local legacy = Constants and Constants.LegacyConsts
    if not legacy or not legacy.LEGACY_TREE_ADVENTURE_ID or not C_Traits
        or type(C_Traits.GetConfigIDByTreeID) ~= "function"
        or type(C_Traits.GetNodeInfo) ~= "function" then return false end
    local config = C_Traits.GetConfigIDByTreeID(legacy.LEGACY_TREE_ADVENTURE_ID)
    local node = config and C_Traits.GetNodeInfo(config, 110300)
    local rank = node and node.activeRank
    if type(issecretvalue) == "function" and issecretvalue(rank) then return false end
    return type(rank) == "number" and rank > 0
end

local function EstimateFlight(times, nodeIDs, origin, destination, slot)
    if not times or not origin or not destination then return nil end
    local direct = times[origin] and times[origin][destination]
    if direct then return direct end
    if type(GetNumRoutes) ~= "function" or type(TaxiGetNodeSlot) ~= "function" then return nil end
    local count = GetNumRoutes(slot)
    if not count or count < 2 then return nil end
    local sum, previous = 0, origin
    for hop = 2, count + 1 do
        local nextID = hop <= count and nodeIDs[TaxiGetNodeSlot(slot, hop, true)] or destination
        local duration = times[previous] and times[previous][nextID]
        if not duration then return nil end
        sum, previous = sum + duration, nextID
    end
    return sum
end

function mod:CaptureTaxiMap()
    self.taxiNodes, self.origin = {}, nil
    local nodeIDs, originSlot = {}, nil
    local mapID = type(GetTaxiMapID) == "function" and GetTaxiMapID()
    if mapID and C_TaxiMap and type(C_TaxiMap.GetAllTaxiNodes) == "function" then
        for _, node in ipairs(C_TaxiMap.GetAllTaxiNodes(mapID) or {}) do
            if node.slotIndex and node.nodeID then nodeIDs[node.slotIndex] = node.nodeID end
        end
    end
    for i = 1, NumTaxiNodes() do
        local kind, name = TaxiNodeGetType(i), TaxiNodeName(i)
        if kind == "CURRENT" then
            self.origin, originSlot = name, i
        elseif kind == "REACHABLE" then
            self.taxiNodes[i] = { name = name }
        end
    end
    local faction = type(UnitFactionGroup) == "function" and UnitFactionGroup("player")
    local times = addon.flightTimes and addon.flightTimes[faction]
    for slot, destination in pairs(self.taxiNodes) do
        destination.duration = EstimateFlight(times, nodeIDs, nodeIDs[originSlot], nodeIDs[slot], slot)
    end
end

function mod:SelectFlight(index)
    if not self.enabled then return end
    local destination = self.taxiNodes and self.taxiNodes[index]
    self.pending = nil
    if self.origin and destination then
        self.pending = {
            origin = self.origin, destination = destination.name, requestedAt = GetTime(),
            duration = destination.duration and (HasFrequentFlier()
                and destination.duration / 1.2 or destination.duration),
        }
        if UnitOnTaxi("player") then
            -- TakeTaxiNode can change taxi state (and fire control events)
            -- before its secure post-hook runs. Replace that anonymous start.
            if self.flight and not self.flight.origin then self.flight = nil end
            self:UpdateFlight()
        end
    end
end

function mod:InterruptFlight()
    local flight = self.flight or self.pending
    if flight then
        flight.interrupted = true
        flight.duration = nil
    end
end

function mod:UpdateFlight()
    local now = GetTime()
    if self.pending and now - self.pending.requestedAt > 10 then self.pending = nil end
    if UnitOnTaxi("player") then
        if not self.flight then
            self.flight = self.pending or {}
            self.pending = nil
            local flight = self.flight
            flight.startedAt = now
            self.title:SetText(flight.destination
                and (flight.origin .. " -> " .. flight.destination) or "Flight")
        end
        local elapsed = now - self.flight.startedAt
        if self.flight.duration then
            self.timer:SetText("Remaining: ~" .. FormatTime(math.ceil(self.flight.duration - elapsed)))
        else
            self.timer:SetText("Elapsed: " .. FormatTime(elapsed))
        end
        self.display:Show()
    else
        self.flight = nil
        self.display:Hide()
    end
end

function mod:ResetFlight()
    self.flight, self.pending = nil, nil
    self.taxiNodes, self.origin = nil, nil
    self.display:Hide()
end

function mod:StopMoving()
    if not self.dragging then return end
    self.display:StopMovingOrSizing()
    self.dragging = false
    local x, y = self.display:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    self.db.position = { x = x - parentX, y = y - parentY }
    self.display:ClearAllPoints()
    self.display:SetPoint("CENTER", UIParent, "CENTER", self.db.position.x, self.db.position.y)
end

function mod:OnEnable()
    if not self.display then
        local frame = self:TrackFrame(CreateFrame("Frame", "m_utilsFlightFrame", UIParent, "BackdropTemplate"))
        frame:SetSize(320, 62)
        frame:SetMovable(true)
        frame:SetClampedToScreen(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        frame:SetBackdropColor(0.06, 0.06, 0.10, 0.9)
        frame:SetScript("OnDragStart", function()
            frame:StartMoving()
            self.dragging = true
        end)
        frame:SetScript("OnDragStop", function() self:StopMoving() end)
        frame:SetScript("OnHide", function() self:StopMoving() end)
        self.display = frame
        self.title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        self.title:SetPoint("TOP", 0, -10)
        self.title:SetSize(296, 18)
        self.timer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
        self.timer:SetPoint("TOP", 0, -32)
        -- Poll separately: the timer itself is hidden between flights.
        self.updater = self:TrackFrame(CreateFrame("Frame", nil, UIParent))
    end
    if not self.hooked then
        hooksecurefunc("TakeTaxiNode", function(index) self:SelectFlight(index) end)
        if type(TaxiRequestEarlyLanding) == "function" then
            hooksecurefunc("TaxiRequestEarlyLanding", function()
                if self.enabled then self:InterruptFlight() end
            end)
        end
        self.hooked = true
    end
    local position = self.db.position or { x = 0, y = 160 }
    self.display:ClearAllPoints()
    self.display:SetPoint("CENTER", UIParent, "CENTER", position.x, position.y)
    self:RegisterEvent("TAXIMAP_OPENED", self.CaptureTaxiMap)
    self:RegisterEvent("PLAYER_CONTROL_LOST", self.UpdateFlight)
    self:RegisterEvent("PLAYER_CONTROL_GAINED", self.UpdateFlight)
    self:RegisterEvent("UNIT_FLAGS", function(self, _, unit)
        if unit == "player" then self:UpdateFlight() end
    end)
    self:RegisterEvent("PLAYER_DEAD", self.InterruptFlight)
    self:RegisterEvent("PLAYER_LEAVING_WORLD", self.ResetFlight)
    self:RegisterEvent("PLAYER_ENTERING_WORLD", function(self)
        -- A flight observed after a reload has no trustworthy departure time.
        self:ResetFlight()
        self:UpdateFlight()
    end)
    self.elapsed = 0
    self.updater:SetScript("OnUpdate", function(_, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed >= 0.1 then
            self.elapsed = 0
            self:UpdateFlight()
        end
    end)
    self.updater:Show()
    self:UpdateFlight()
end

function mod:OnDisable()
    self.updater:SetScript("OnUpdate", nil)
    self:ResetFlight()
end

function mod:BuildConfigUI(parent, offset)
    local text = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 24, offset)
    text:SetWidth(parent:GetWidth() - 48)
    text:SetJustifyH("LEFT")
    text:SetText("Known routes show an estimated countdown; unknown routes show elapsed time. Estimates account for the Frequent Flier perk.\n\nThe timer position saves per character. Drag the timer during a flight to move it.\n\nReloading or enabling mid-flight starts an elapsed-only timer.")
end
