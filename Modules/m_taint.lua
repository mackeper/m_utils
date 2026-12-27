local ADDON_NAME = ...
local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_taint",
    description = "Opt-in log of blocked UI actions and nearby loot events. Use /mutilstaint to view.",
    defaultEnabled = false,
})

local MAX_INCIDENTS = 10
local MAX_LOOT_EVENTS = 10
local LOOT_WINDOW = 10

local function ReadText(value, limit)
    if issecretvalue and issecretvalue(value) then return nil end
    if type(value) == "string" then return value:sub(1, limit) end
end

local function CaptureStack()
    if not debugstack then return nil end
    local ok, stack = pcall(debugstack, 2, 16, 0)
    if ok then return ReadText(stack, 3000) end
end

local function GetEnabledAddons()
    local character = UnitName("player")
    if not character or (issecretvalue and issecretvalue(character)) then return nil end

    local enabled = {}
    for index = 1, C_AddOns.GetNumAddOns() do
        local name = C_AddOns.GetAddOnInfo(index)
        if name and name ~= ADDON_NAME and C_AddOns.GetAddOnEnableState(name, character) > 0 then
            enabled[#enabled + 1] = name
        end
    end
    table.sort(enabled)
    return enabled
end

local function RecordLoot(self, event)
    local recent = self.recentLoot
    recent[#recent + 1] = { event = event, time = GetTime() }
    if #recent > MAX_LOOT_EVENTS then table.remove(recent, 1) end
end

local function SaveIncident(self, event, attribution, action)
    local now = GetTime()
    local loot = {}
    for _, entry in ipairs(self.recentLoot) do
        local age = now - entry.time
        if age <= LOOT_WINDOW then
            loot[#loot + 1] = { event = entry.event, secondsAgo = age }
        end
    end

    local input = "unknown"
    if IsUsingGamepad then
        input = IsUsingGamepad() and "gamepad" or "keyboard/mouse"
    end
    local stack = event ~= "MANUAL_MARK" and CaptureStack() or nil
    local addonsAvailable, enabledAddons = pcall(GetEnabledAddons)
    local incidents = self.db.incidents
    table.insert(incidents, 1, {
        event = event,
        attribution = ReadText(attribution, 160),
        action = ReadText(action, 300),
        timestamp = time(),
        inCombat = not not InCombatLockdown(),
        input = input,
        loot = loot,
        stack = stack,
        enabledAddons = addonsAvailable and enabledAddons or nil,
    })
    if #incidents > MAX_INCIDENTS then table.remove(incidents) end
end

local function ShowIncident(self, msg)
    local arg = (msg or ""):match("^%s*(.-)%s*$")
    if arg == "mark" then
        SaveIncident(self, "MANUAL_MARK")
        self:Print("Saved a manual mark. Use /mutilstaint to view it.")
        return
    end

    local index = arg == "" and 1 or tonumber(arg)
    local incidents = self.db.incidents
    local incident = index and incidents[index]
    if not incident then
        self:Print("No incident at that position. Use /mutilstaint [number] or /mutilstaint mark.")
        return
    end

    self:Print(("%d/%d %s — %s: %s — %s (%s, %s)"):format(index, #incidents,
        date("%Y-%m-%d %H:%M:%S", incident.timestamp), incident.event,
        incident.attribution or "no addon reported", incident.action or "no action reported",
        incident.input, incident.inCombat and "in combat" or "out of combat"))
    if incident.enabledAddons then
        local names = #incident.enabledAddons > 0 and table.concat(incident.enabledAddons, ", ") or "none"
        self:Print("Other enabled addons: " .. names)
    end

    local loot = {}
    for _, entry in ipairs(incident.loot) do
        loot[#loot + 1] = ("%s (%.2fs before)"):format(entry.event, entry.secondsAgo)
    end
    self:Print(#loot > 0 and table.concat(loot, ", ") or "No loot events in the preceding 10 seconds.")
    if incident.stack then self:Print(incident.stack) end
end

function mod:OnEnable()
    self.recentLoot = {}
    if type(self.db.incidents) ~= "table" then self.db.incidents = {} end
    self:RegisterEvent("LOOT_READY", RecordLoot)
    self:RegisterEvent("LOOT_OPENED", RecordLoot)
    self:RegisterEvent("LOOT_CLOSED", RecordLoot)
    self:RegisterEvent("ADDON_ACTION_BLOCKED", SaveIncident)
    self:RegisterEvent("ADDON_ACTION_FORBIDDEN", SaveIncident)
    self:RegisterSlashCommand("mutilstaint", ShowIncident)
end
