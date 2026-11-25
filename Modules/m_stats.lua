local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_stats",
    description = "Per-hour rates and long-term snapshots for gold, XP, kills and more, shown in this tab.",
    defaultEnabled = false,
})

-- Every counter is cumulative so a rate is just a difference divided by time.
-- "gold" is the current balance, not a total; its rate is the net gain.
local FIELDS = {
    "gold", "earned", "spent", "loot", "vendor", "mail", "auction",
    "questGold", "otherGold", "repair", "xp", "mobXP", "questXP",
    "kills", "deaths", "honor", "reputation", "quests",
}

local SAMPLE_INTERVAL = 120
local MAX_SAMPLES = 14 * 24 * 30 -- 2-minute samples for two weeks
local HISTORY_SECONDS = 14 * 24 * 60 * 60
local LONG_TERM_INTERVAL = 2 * 24 * 60 * 60 -- one snapshot every other day

local FIELD_BY_CONTEXT = {
    merchant = "vendor", loot = "loot", mail = "mail", auction = "auction",
    questGold = "questGold", other = "otherGold",
}

local WINDOWS = {
    { label = "5 min", seconds = 300 },
    { label = "15 min", seconds = 900 },
    { label = "1 hour", seconds = 3600 },
    { label = "Login", seconds = 0 },
}
local DEFAULT_WINDOW = 300

local ROWS = {
    { key = "gold", label = "Net gold / hour", money = true },
    { key = "earned", label = "Gold earned / hour", money = true },
    { key = "loot", label = "  from loot", money = true },
    { key = "vendor", label = "  from vendors", money = true },
    { key = "mail", label = "  from mail", money = true },
    { key = "auction", label = "  from auction house", money = true },
    { key = "questGold", label = "  from quests", money = true },
    { key = "otherGold", label = "  other", money = true },
    { key = "spent", label = "Gold spent / hour", money = true },
    { key = "repair", label = "  repairs", money = true },
    { key = "xp", label = "XP / hour" },
    { key = "mobXP", label = "  mobs" },
    { key = "questXP", label = "  quests" },
    { key = "kills", label = "Kills / hour" },
    { key = "deaths", label = "Deaths / hour" },
    { key = "honor", label = "Honor gains / hour" },
    { key = "reputation", label = "Reputation gains / hour" },
    { key = "quests", label = "Quests / hour" },
}

local function Number(value)
    return type(value) == "number" and value or 0
end

local function CopyCounters(counters)
    local copy = {}
    for _, field in ipairs(FIELDS) do copy[field] = Number(counters[field]) end
    return copy
end

local function FormatMoney(value)
    return string.format("%s%.2f g/hr", value < 0 and "-" or "", math.abs(value) / 10000)
end

local function FormatGold(value)
    return string.format("%.2f g", Number(value) / 10000)
end

local function FormatCount(value)
    return string.format("%.1f/hr", value)
end

local function FormatDuration(seconds)
    local minutes = math.floor(seconds / 60)
    return minutes .. "m " .. (seconds - minutes * 60) .. "s"
end

function mod:Add(field, amount)
    local counters = self.db.counters
    counters[field] = Number(counters[field]) + amount
end

function mod:SetContext(context, seconds)
    self.context = context
    self.contextUntil = seconds and (time() + seconds) or math.huge
end

function mod:ClearContext()
    self.context, self.contextUntil = nil, 0
end

function mod:SeedXP()
    self.lastXP = UnitXP and Number(UnitXP("player")) or 0
    self.lastXPMax = UnitXPMax and Number(UnitXPMax("player")) or 0
end

function mod:NoteXP()
    if not self.lastXP then return end
    local xp = UnitXP and Number(UnitXP("player")) or 0
    local maxXP = UnitXPMax and Number(UnitXPMax("player")) or 0
    local delta
    if xp < self.lastXP then
        delta = math.max(0, self.lastXPMax - self.lastXP) + xp
    else
        delta = xp - self.lastXP
    end
    self.lastXP, self.lastXPMax = xp, maxXP
    if delta <= 0 then return end

    self:Add("xp", delta)
    local now = time()
    if self.questXPUntil and now <= self.questXPUntil then
        self:Add("questXP", delta)
    elseif self.lastKillAt and now - self.lastKillAt <= 3 then
        self:Add("mobXP", delta)
    end
end

function mod:NoteMoney()
    local money = GetMoney and Number(GetMoney()) or 0
    local delta = money - Number(self.db.counters.gold)
    self.db.counters.gold = money
    if delta == 0 then return end

    if delta > 0 then
        self:Add("earned", delta)
        local context = (self.context and time() <= self.contextUntil) and self.context or "other"
        self:Add(FIELD_BY_CONTEXT[context] or "otherGold", delta)
    else
        local spent = -delta
        self:Add("spent", spent)
        if self.context == "merchant" and time() <= self.contextUntil and self:WasRepair(spent) then
            self:Add("repair", spent)
        end
    end
end

function mod:WasRepair(amount)
    if not GetRepairAllCost then return false end
    local cost = Number(select(1, GetRepairAllCost()))
    local previous = self.lastRepairCost or 0
    self.lastRepairCost = cost
    return previous > 0 and cost < previous and previous - cost == amount
end

function mod:OnCombatLog()
    if not CombatLogGetCurrentEventInfo then return end
    local _, subevent = CombatLogGetCurrentEventInfo()
    if subevent == "PARTY_KILL" then
        self:Add("kills", 1)
        self.lastKillAt = time()
    end
end

function mod:OnCombatLogLegacy(_, _, subevent)
    if subevent == "PARTY_KILL" then
        self:Add("kills", 1)
        self.lastKillAt = time()
    end
end

function mod:EnsureLongTerm()
    if type(self.db.longTerm) ~= "table" then self.db.longTerm = {} end
end

function mod:TakeLongTermSnapshot()
    self:EnsureLongTerm()
    local snapshots = self.db.longTerm
    local last = snapshots[#snapshots]
    if last and time() - Number(last.t) < LONG_TERM_INTERVAL then return false end

    local professions = {}
    if GetProfessions and GetProfessionInfo then
        local count = select("#", GetProfessions())
        local indices = { GetProfessions() }
        for i = 1, count do
            local index = indices[i]
            if type(index) == "number" then
                local name, _, skill, maxSkill = GetProfessionInfo(index)
                if name then
                    professions[#professions + 1] = {
                        name = name, skill = Number(skill), max = Number(maxSkill),
                    }
                end
            end
        end
    end

    local wasNewest = not self.snapshotIndex or self.snapshotIndex >= #snapshots
    snapshots[#snapshots + 1] = {
        t = time(),
        level = UnitLevel and Number(UnitLevel("player")) or 0,
        gold = GetMoney and Number(GetMoney()) or 0,
        professions = professions,
    }
    if wasNewest then self.snapshotIndex = #snapshots end
    self:RefreshLongTermUI()
    return true
end

function mod:FormatProfessions(snapshot)
    local parts = {}
    for _, profession in ipairs(snapshot.professions or {}) do
        parts[#parts + 1] = string.format("%s %d/%d", profession.name,
            Number(profession.skill), Number(profession.max))
    end
    return table.concat(parts, ", ")
end

function mod:RefreshLongTermUI()
    if not self.snapshotLabel then return end
    self:EnsureLongTerm()
    local snapshots = self.db.longTerm
    if #snapshots == 0 then
        self.snapshotIndex = 0
        self.snapshotLabel:SetText("No long-term snapshots yet")
        self.snapshotProfessions:SetText("")
        self.snapshotCount:SetText("0/0")
        return
    end

    self.snapshotIndex = math.max(1, math.min(self.snapshotIndex or #snapshots, #snapshots))
    local snapshot = snapshots[self.snapshotIndex]
    self.snapshotLabel:SetText(date("%Y-%m-%d %H:%M", Number(snapshot.t))
        .. "  Level " .. Number(snapshot.level) .. "  " .. FormatGold(snapshot.gold))
    self.snapshotProfessions:SetText(self:FormatProfessions(snapshot))
    self.snapshotCount:SetText(self.snapshotIndex .. "/" .. #snapshots)
end

function mod:ShiftSnapshot(delta)
    self:EnsureLongTerm()
    local count = #self.db.longTerm
    if count == 0 then return end
    self.snapshotIndex = math.max(1, math.min((self.snapshotIndex or count) + delta, count))
    self:RefreshLongTermUI()
end

function mod:Sample()
    local now = time()
    local samples = self.db.samples
    samples[#samples + 1] = {
        t = now,
        a = self.activeTime or Number(self.db.activeTime),
        v = CopyCounters(self.db.counters),
    }
    while #samples > 1 and (now - samples[1].t > HISTORY_SECONDS or #samples > MAX_SAMPLES) do
        table.remove(samples, 1)
    end
    self:TakeLongTermSnapshot()
end

function mod:GetRates()
    local samples = self.db.samples
    local active = self.activeTime or Number(self.db.activeTime)
    local baseline
    local window = Number(self.db.window)
    if window == 0 then
        baseline = self.session
    else
        local cutoff = active - window
        for i = #samples, 1, -1 do
            if Number(samples[i].a) <= cutoff then
                baseline = samples[i]
                break
            end
        end
        baseline = baseline or samples[1]
    end

    local elapsed = baseline and math.max(1, active - Number(baseline.a)) or 1
    local nowValues = self.db.counters or {}
    local rates = {}
    for _, field in ipairs(FIELDS) do
        local before = baseline and Number(baseline.v[field]) or 0
        rates[field] = (Number(nowValues[field]) - before) * 3600 / elapsed
    end
    return rates, elapsed
end

function mod:RefreshUI()
    if not self.rowValues then return end
    if self.enabled then
        local rates, elapsed = self:GetRates()
        for i, row in ipairs(ROWS) do
            local value = rates[row.key] or 0
            self.rowValues[i]:SetText(row.money and FormatMoney(value) or FormatCount(value))
        end
        self.trackingLabel:SetText("Tracking for " .. FormatDuration(elapsed))
    else
        for i, row in ipairs(ROWS) do
            self.rowValues[i]:SetText(row.money and "0.00 g/hr" or "0.0/hr")
        end
        self.trackingLabel:SetText("Enable m_stats to start tracking")
    end

    local window = self.db.window
    for i, button in ipairs(self.windowButtons) do
        if WINDOWS[i].seconds == window then
            button:LockHighlight()
        else
            button:UnlockHighlight()
        end
    end
    self:RefreshLongTermUI()
end

function mod:Reset()
    self.db.counters = {}
    for _, field in ipairs(FIELDS) do self.db.counters[field] = 0 end
    self.db.counters.gold = GetMoney and Number(GetMoney()) or 0
    self.db.samples = {}
    self.db.activeTime = 0
    self.activeTime = 0
    self:SeedXP()
    self:ClearContext()
    self.lastKillAt, self.questXPUntil, self.lastRepairCost = nil, nil, nil
    self.session = { t = time(), a = 0, v = CopyCounters(self.db.counters) }
    self:Sample()
    self:RefreshUI()
    self:Print("Stats reset.")
end

function mod:OnEnable()
    self.db.counters = type(self.db.counters) == "table" and self.db.counters or {}
    self.db.samples = type(self.db.samples) == "table" and self.db.samples or {}
    self:EnsureLongTerm()
    if self.db.window == nil then self.db.window = DEFAULT_WINDOW end
    self:ClearContext()
    self.lastKillAt, self.questXPUntil, self.lastRepairCost = nil, nil, nil
    -- Money earned while disabled is deliberately not counted.
    self.db.counters.gold = GetMoney and Number(GetMoney()) or 0
    for _, field in ipairs(FIELDS) do
        if self.db.counters[field] == nil then self.db.counters[field] = 0 end
    end

    if self.db.activeTime == nil then
        for i, sample in ipairs(self.db.samples) do
            if sample.a == nil then sample.a = i * SAMPLE_INTERVAL end
        end
        self.db.activeTime = #self.db.samples * SAMPLE_INTERVAL
    end
    self.activeTime = Number(self.db.activeTime)

    self:SeedXP()
    self.session = { t = time(), a = self.activeTime, v = CopyCounters(self.db.counters) }
    self:Sample()

    if not self.updater then
        self.updater = self:TrackFrame(CreateFrame("Frame", nil, UIParent))
    end
    self.elapsed, self.sampleElapsed = 0, 0
    self.updater:SetScript("OnUpdate", function(_, delta)
        -- OnUpdate only runs while logged in, so offline time never enters rates.
        self.activeTime = self.activeTime + delta
        self.db.activeTime = self.activeTime
        self.elapsed = self.elapsed + delta
        self.sampleElapsed = self.sampleElapsed + delta
        if self.sampleElapsed >= SAMPLE_INTERVAL then
            self.sampleElapsed = 0
            self:Sample()
        end
        if self.elapsed >= 1 then
            self.elapsed = 0
            self:RefreshUI()
        end
    end)
    self.updater:Show()

    self:RegisterEvent("PLAYER_LOGOUT", function(s) s:Sample() end)
    self:RegisterEvent("PLAYER_MONEY", self.NoteMoney)
    self:RegisterEvent("PLAYER_XP_UPDATE", self.NoteXP)
    self:RegisterEvent("PLAYER_LEVEL_UP", self.NoteXP)
    self:RegisterEvent("PLAYER_DEAD", function(s) s:Add("deaths", 1) end)
    self:RegisterEvent("CHAT_MSG_MONEY", function(s) s:SetContext("loot", 3) end)
    self:RegisterEvent("CHAT_MSG_COMBAT_HONOR_GAIN", function(s) s:Add("honor", 1) end)
    self:RegisterEvent("CHAT_MSG_COMBAT_FACTION_CHANGE", function(s) s:Add("reputation", 1) end)
    self:RegisterEvent("QUEST_TURNED_IN", function(s)
        s:Add("quests", 1)
        s.questXPUntil = time() + 10
        s:SetContext("questGold", 10)
    end)
    self:RegisterEvent("MERCHANT_SHOW", function(s)
        s:SetContext("merchant")
        s.lastRepairCost = GetRepairAllCost and Number(select(1, GetRepairAllCost())) or 0
    end)
    self:RegisterEvent("MERCHANT_CLOSED", self.ClearContext)
    self:RegisterEvent("MAIL_SHOW", function(s) s:SetContext("mail") end)
    self:RegisterEvent("MAIL_CLOSED", self.ClearContext)
    self:RegisterEvent("AUCTION_HOUSE_SHOW", function(s) s:SetContext("auction") end)
    self:RegisterEvent("AUCTION_HOUSE_CLOSED", self.ClearContext)

    if CombatLogGetCurrentEventInfo then
        self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED", self.OnCombatLog)
    else
        self:RegisterEvent("COMBAT_LOG_EVENT", self.OnCombatLogLegacy)
    end

    self:RefreshUI()
end

function mod:OnDisable()
    if not self.updater then return end
    self.updater:SetScript("OnUpdate", nil)
    self:Sample()
    self:ClearContext()
    self.lastKillAt, self.questXPUntil, self.lastRepairCost = nil, nil, nil
end

function mod:BuildConfigUI(parent, offset)
    if self.db.window == nil then self.db.window = DEFAULT_WINDOW end
    if type(self.db.counters) ~= "table" then self.db.counters = {} end
    if type(self.db.samples) ~= "table" then self.db.samples = {} end
    self:EnsureLongTerm()

    local windowButtons = {}
    for i, window in ipairs(WINDOWS) do
        local button = CreateFrame("Button", "m_utilsStatsWindow" .. i, parent, "UIPanelButtonTemplate")
        button:SetSize(84, 24)
        button:SetPoint("TOPLEFT", 18 + (i - 1) * 90, offset)
        button:SetText(window.label)
        button:SetScript("OnClick", function()
            self.db.window = window.seconds
            self:RefreshUI()
        end)
        windowButtons[i] = button
    end
    self.windowButtons = windowButtons

    self.trackingLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    self.trackingLabel:SetPoint("TOPLEFT", 18, offset - 32)
    self.trackingLabel:SetText("Tracking for 0m 0s")

    self.rowValues = {}
    for i, row in ipairs(ROWS) do
        local y = offset - 52 - (i - 1) * 11
        local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", 18, y)
        label:SetJustifyH("LEFT")
        label:SetText(row.label)

        local value = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        value:SetPoint("TOPRIGHT", -20, y)
        value:SetWidth(200)
        value:SetJustifyH("RIGHT")
        value:SetText(row.money and "0.00 g/hr" or "0.0/hr")
        self.rowValues[i] = value
    end

    local reset = CreateFrame("Button", "m_utilsStatsReset", parent, "UIPanelButtonTemplate")
    reset:SetSize(100, 22)
    reset:SetPoint("TOPLEFT", 18, offset - 257)
    reset:SetText("Reset stats")
    reset:SetScript("OnClick", function() self:Reset() end)

    local longTermLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    longTermLabel:SetPoint("TOPLEFT", 18, offset - 283)
    longTermLabel:SetText("Long-term snapshots (every 2 days; kept forever)")

    local prev = CreateFrame("Button", "m_utilsStatsPrev", parent, "UIPanelButtonTemplate")
    prev:SetSize(44, 18)
    prev:SetPoint("TOPRIGHT", -56, offset - 280)
    prev:SetText("Prev")
    prev:SetScript("OnClick", function() self:ShiftSnapshot(-1) end)

    local nextButton = CreateFrame("Button", "m_utilsStatsNext", parent, "UIPanelButtonTemplate")
    nextButton:SetSize(44, 18)
    nextButton:SetPoint("TOPRIGHT", -4, offset - 280)
    nextButton:SetText("Next")
    nextButton:SetScript("OnClick", function() self:ShiftSnapshot(1) end)

    self.snapshotCount = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    self.snapshotCount:SetPoint("TOPRIGHT", -110, offset - 284)
    self.snapshotCount:SetJustifyH("RIGHT")

    self.snapshotLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    self.snapshotLabel:SetPoint("TOPLEFT", 18, offset - 297)
    self.snapshotLabel:SetWidth(500)
    self.snapshotLabel:SetJustifyH("LEFT")

    self.snapshotProfessions = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    self.snapshotProfessions:SetPoint("TOPLEFT", 18, offset - 311)
    self.snapshotProfessions:SetWidth(500)
    self.snapshotProfessions:SetJustifyH("LEFT")

    self:RefreshUI()
end
