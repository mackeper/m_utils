local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_stats",
    description = "Per-hour rates and long-term snapshots for gold, XP, kills and more, shown in this tab.",
    defaultEnabled = true,
})

-- Every counter is cumulative so a rate is just a difference divided by time.
-- "gold" is the current balance, not a total; its rate is the net gain.
local FIELDS = {
    "gold", "earned", "spent", "loot", "vendor", "mail", "auction",
    "questGold", "otherGold", "repair", "xp", "mobXP", "questXP",
    "kills", "deaths", "honor", "reputation", "quests",
}

local SAMPLE_INTERVAL = 120
local SAMPLE_SECONDS = 3600 -- played time covered by samples: the longest rate window
local MAX_SAMPLES = 120
local DAY, DAYS = 24 * 60 * 60, 7
local WEEK = DAYS * DAY -- the window that shows daily totals instead of rates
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
    { label = "7 days", seconds = WEEK },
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
    { key = "mobXP", label = "  mobs", unavailable = true },
    { key = "questXP", label = "  quests" },
    { key = "kills", label = "Kills / hour", unavailable = true },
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

-- Short values for the day columns.
local function FormatDay(value, money)
    if value == 0 then return "-" end
    if money then
        local gold = value / 10000
        return string.format(math.abs(gold) >= 100 and "%.0fg" or math.abs(gold) >= 1 and "%.1fg" or "%.2fg", gold)
    end
    return value >= 10000 and string.format("%.1fk", value / 1000) or string.format("%d", value)
end

-- The last seven days, oldest first. Counting back from noon keeps a clock change from skipping a day.
local function RecentDays()
    local now, days = time(), {}
    local noon = now + (12 - tonumber(date("%H", now))) * 3600
    for back = DAYS - 1, 0, -1 do
        local t = noon - back * DAY
        days[#days + 1] = { key = date("%Y-%m-%d", t), label = back == 0 and "Today" or date("%a", t) }
    end
    return days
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

-- Adds the played time and gains between two samples to the day of the later one.
function mod:AddToDay(t, active, before, after)
    local daily, key = self.db.daily, date("%Y-%m-%d", t)
    local day = daily[key] or { a = 0, v = {} }
    day.a = day.a + math.max(0, active)
    for _, field in ipairs(FIELDS) do
        local gain = Number(after[field]) - Number(before[field])
        -- "gold" is a balance; the net gain of a day is earned minus spent.
        if field ~= "gold" and gain > 0 then day.v[field] = Number(day.v[field]) + gain end
    end
    if day.a > 0 or next(day.v) then daily[key] = day end
end

function mod:PruneDays()
    local oldest = RecentDays()[1].key
    for key in pairs(self.db.daily) do
        if key < oldest then self.db.daily[key] = nil end
    end
end

function mod:UpdateDaily()
    local base = self.dailyBase
    if base then self:AddToDay(time(), self.activeTime - base.a, base.v, self.db.counters) end
    self.dailyBase = { a = self.activeTime, v = CopyCounters(self.db.counters) }
    self:PruneDays()
end

-- Older versions kept 14 days of samples. Their last week becomes daily totals before they are trimmed.
function mod:EnsureDaily()
    if type(self.db.daily) == "table" then return end
    self.db.daily = {}
    local samples = self.db.samples
    for i = 2, #samples do
        local previous, sample = samples[i - 1], samples[i]
        if time() - Number(sample.t) <= WEEK then
            self:AddToDay(Number(sample.t), Number(sample.a) - Number(previous.a), previous.v or {}, sample.v or {})
        end
    end
    self:PruneDays()
end

function mod:TrimSamples()
    local samples = self.db.samples
    local cutoff = (self.activeTime or Number(self.db.activeTime)) - SAMPLE_SECONDS
    local first = 1
    -- Keeps one sample at or before the cutoff, as the start of the longest window.
    while first < #samples and (Number(samples[first + 1].a) <= cutoff or #samples - first >= MAX_SAMPLES) do
        first = first + 1
    end
    if first == 1 then return end
    local kept = {}
    for i = first, #samples do kept[#kept + 1] = samples[i] end
    self.db.samples = kept
end

function mod:Sample()
    local now = time()
    local samples = self.db.samples
    samples[#samples + 1] = {
        t = now,
        a = self.activeTime or Number(self.db.activeTime),
        v = CopyCounters(self.db.counters),
    }
    self:TrimSamples()
    self:UpdateDaily()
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

function mod:RefreshDays()
    if self.enabled then self:UpdateDaily() end
    local days, played = RecentDays(), 0
    for column, day in ipairs(days) do
        self.dayLabels[column]:SetText(day.label)
        day.saved = type(self.db.daily) == "table" and self.db.daily[day.key] or { a = 0, v = {} }
        played = played + Number(day.saved.a)
    end
    for i, row in ipairs(ROWS) do
        local total = 0
        for column, day in ipairs(days) do
            local values = day.saved.v
            local value = row.key == "gold" and Number(values.earned) - Number(values.spent) or Number(values[row.key])
            total = total + value
            self.dayValues[i][column]:SetText(row.unavailable and "" or FormatDay(value, row.money))
        end
        self.rowValues[i]:SetText(row.unavailable and "Unavailable"
            or row.money and FormatGold(total) or string.format("%d", total))
    end
    self.trackingLabel:SetText(string.format("%dh %dm played", math.floor(played / 3600), math.floor(played / 60) % 60))
end

-- Rates name their unit in the label; the week shows totals, with a column for each day.
function mod:ShowDayColumns(shown)
    if self.daysShown == shown then return end
    self.daysShown = shown
    for i, row in ipairs(ROWS) do
        self.rowLabels[i]:SetText(shown and (row.label:gsub(" / hour", "")) or row.label)
        self.rowLabels[i]:SetWidth(shown and self.dayLabelWidth or self.rateLabelWidth)
        for _, cell in ipairs(self.dayValues[i]) do cell:SetText("") end
    end
    for _, label in ipairs(self.dayLabels) do label:SetText("") end
end

function mod:RefreshUI()
    if not self.rowValues then return end
    self:ShowDayColumns(self.db.window == WEEK)
    if self.daysShown then
        self:RefreshDays()
    elseif self.enabled then
        local rates, elapsed = self:GetRates()
        for i, row in ipairs(ROWS) do
            local value = rates[row.key] or 0
            self.rowValues[i]:SetText(row.unavailable and "Unavailable"
                or (row.money and FormatMoney(value) or FormatCount(value)))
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
    if self.enabled then self:UpdateDaily() end
    self.db.counters = {}
    for _, field in ipairs(FIELDS) do self.db.counters[field] = 0 end
    self.db.counters.gold = GetMoney and Number(GetMoney()) or 0
    self.db.samples = {}
    self.db.activeTime = 0
    self.activeTime = 0
    self:SeedXP()
    self:ClearContext()
    self.questXPUntil, self.lastRepairCost = nil, nil
    self.session = { t = time(), a = 0, v = CopyCounters(self.db.counters) }
    self.dailyBase = nil
    self:Sample()
    self:RefreshUI()
    self:Print("Stats reset. Daily totals are kept.")
end

function mod:OnEnable()
    self.db.counters = type(self.db.counters) == "table" and self.db.counters or {}
    self.db.samples = type(self.db.samples) == "table" and self.db.samples or {}
    self:EnsureLongTerm()
    if self.db.window == nil then self.db.window = DEFAULT_WINDOW end
    self:ClearContext()
    self.questXPUntil, self.lastRepairCost = nil, nil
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

    self:EnsureDaily()
    self.dailyBase = nil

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

    -- Forever restricts combat-log event registration to Blizzard UI code.
    -- Do not probe it with RegisterEvent: even pcall cannot prevent the popup.
    -- Kill rates and mob-XP attribution remain unavailable on this client.

    self:RefreshUI()
end

function mod:OnDisable()
    if not self.updater then return end
    self.updater:SetScript("OnUpdate", nil)
    self:Sample()
    self:ClearContext()
    self.questXPUntil, self.lastRepairCost = nil, nil
end

function mod:BuildConfigUI(parent, offset)
    local width = parent:GetWidth() - 36
    local windowWidth = (width - (#WINDOWS - 1) * 10) / #WINDOWS
    local rowHeight = math.max(11, math.floor((parent:GetHeight() + offset - 220) / #ROWS))
    local resetY = offset - 62 - #ROWS * rowHeight - 12
    local longTermY = resetY - 48
    if self.db.window == nil then self.db.window = DEFAULT_WINDOW end
    if type(self.db.counters) ~= "table" then self.db.counters = {} end
    if type(self.db.samples) ~= "table" then self.db.samples = {} end
    self:EnsureLongTerm()

    local windowButtons = {}
    for i, window in ipairs(WINDOWS) do
        local button = addon:CreateSubTab("m_utilsStatsWindow" .. i, parent)
        button:SetSize(windowWidth, 28)
        button:SetPoint("TOPLEFT", 18 + (i - 1) * (windowWidth + 10), offset)
        button:SetText(window.label)
        button:SetScript("OnClick", function()
            self.db.window = window.seconds
            self:RefreshUI()
        end)
        windowButtons[i] = button
    end
    self.windowButtons = windowButtons

    self.trackingLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    self.trackingLabel:SetPoint("TOPLEFT", 18, offset - 38)
    self.trackingLabel:SetText("Tracking for 0m 0s")

    -- Day columns fill the space between the labels and the values.
    local dayWidth = math.floor((width - 260) / DAYS)
    self.rateLabelWidth, self.dayLabelWidth, self.daysShown = math.floor(width * 0.6), 170, false
    local function DayCell(column, y)
        local cell = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        cell:SetPoint("TOPRIGHT", -110 - (DAYS - column) * dayWidth, y)
        cell:SetWidth(dayWidth - 4)
        cell:SetJustifyH("RIGHT")
        return cell
    end
    self.dayLabels, self.dayValues, self.rowLabels = {}, {}, {}
    for column = 1, DAYS do self.dayLabels[column] = DayCell(column, offset - 38) end

    self.rowValues = {}
    for i, row in ipairs(ROWS) do
        local y = offset - 62 - (i - 1) * rowHeight
        local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        label:SetPoint("TOPLEFT", 18, y)
        label:SetWidth(self.rateLabelWidth)
        label:SetJustifyH("LEFT")
        label:SetText(row.label)
        self.rowLabels[i], self.dayValues[i] = label, {}
        for column = 1, DAYS do self.dayValues[i][column] = DayCell(column, y) end

        local value = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        value:SetPoint("TOPRIGHT", -20, y)
        value:SetWidth(math.floor(width * 0.35))
        value:SetJustifyH("RIGHT")
        value:SetText(row.money and "0.00 g/hr" or "0.0/hr")
        self.rowValues[i] = value
    end

    local reset = addon:CreateButton("danger", "m_utilsStatsReset", parent)
    reset:SetSize(140, 28)
    reset:SetPoint("TOPLEFT", 18, resetY)
    reset:SetText("Reset stats")
    reset:SetScript("OnClick", function() self:Reset() end)

    local longTermLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    longTermLabel:SetPoint("TOPLEFT", 18, longTermY)
    longTermLabel:SetWidth(width - 260)
    longTermLabel:SetText("Long-term snapshots (every 2 days; kept forever)")

    local prev = addon:CreateButton("action", "m_utilsStatsPrev", parent)
    prev:SetSize(64, 26)
    prev:SetPoint("TOPRIGHT", -92, longTermY + 4)
    prev:SetText("Prev")
    prev:SetScript("OnClick", function() self:ShiftSnapshot(-1) end)

    local nextButton = addon:CreateButton("action", "m_utilsStatsNext", parent)
    nextButton:SetSize(64, 26)
    nextButton:SetPoint("TOPRIGHT", -18, longTermY + 4)
    nextButton:SetText("Next")
    nextButton:SetScript("OnClick", function() self:ShiftSnapshot(1) end)

    self.snapshotCount = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    self.snapshotCount:SetPoint("TOPRIGHT", -170, longTermY - 4)
    self.snapshotCount:SetJustifyH("RIGHT")

    self.snapshotLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    self.snapshotLabel:SetPoint("TOPLEFT", 18, longTermY - 34)
    self.snapshotLabel:SetWidth(width)
    self.snapshotLabel:SetJustifyH("LEFT")

    self.snapshotProfessions = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    self.snapshotProfessions:SetPoint("TOPLEFT", 18, longTermY - 58)
    self.snapshotProfessions:SetWidth(width)
    self.snapshotProfessions:SetJustifyH("LEFT")

    self:RefreshUI()
end
