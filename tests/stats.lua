local test = ...
local mod, addon, fire = test.mod, test.addon, test.fire

local clock = 100000
time = function() return clock end
date = os.date

local money = 50000
GetMoney = function() return money end

local xp, maxXP = 100, 200
UnitXP = function() return xp end
UnitXPMax = function() return maxXP end

local repairCost = 0
GetRepairAllCost = function() return repairCost end

local level, tailoringSkill = 42, 210
UnitLevel = function() return level end
local function professions() return 1, nil, nil, 4, 5, 6 end
local function professionInfo(index)
    if index == 1 then return "Tailoring", "inv_misc_armorcraft", tailoringSkill, 225 end
    if index == 4 then return "Fishing", "inv_misc_questionmark", 150, 225 end
    if index == 5 then return "Cooking", "inv_misc_questionmark", 75, 225 end
    if index == 6 then return "First Aid", "inv_misc_questionmark", 300, 300 end
end
GetProfessions, GetProfessionInfo = professions, professionInfo

local function tick(seconds)
    clock = clock + seconds
    mod.updater.scripts.OnUpdate(mod.updater, seconds)
end

assert(not mod.enabled, "Saved m_stats opt-out was ignored")
assert(m_utilsConfigTab4.fonts[1].text == "Hourly stats", "m_stats tab missing")
assert(m_utilsStatsReset.point[3] <= mod.rowValues[18].point[3] - 12,
    "Rate rows overlap the reset button")
assert(mod.snapshotProfessions.point[3] >= -m_utilsStatsReset.parent.height + 32,
    "Long-term professions run past the bottom of the config page")
assert(mod.rowValues[1].point[3] - mod.rowValues[2].point[3] >= 16,
    "Stats rows did not expand into the taller page")
assert(mod.snapshotProfessions.width == m_utilsStatsReset.parent.width - 36)

-- Options work while the module is off.
m_utilsStatsWindow2.scripts.OnClick()
assert(mod.db.window == 900 and not mod.enabled, "Window selection enabled the module")
m_utilsStatsWindow1.scripts.OnClick()
assert(mod.db.window == 300)

-- Model both combat-log events as forbidden, even when the API exists.
local eventFrame = mod._eventFrame
local registerEvent = eventFrame.RegisterEvent
eventFrame.RegisterEvent = function(frame, event)
    assert(event ~= "COMBAT_LOG_EVENT" and event ~= "COMBAT_LOG_EVENT_UNFILTERED",
        "Stats attempted a forbidden combat-log registration")
    return registerEvent(frame, event)
end
CombatLogGetCurrentEventInfo = function()
    error("Stats attempted to read the restricted combat log")
end
assert(addon:EnableModule("m_stats"))
assert(#mod.db.samples == 1 and mod.session, "Enable did not create a baseline")
assert(mod.db.counters.gold == money)
assert(mod.updater.scripts.OnUpdate and mod.updater:IsShown())
tick(1)
assert(mod.rowValues[12]:GetText() == "Unavailable", "Mob XP looks supported")
assert(mod.rowValues[14]:GetText() == "Unavailable", "Kill tracking looks supported")
CombatLogGetCurrentEventInfo = nil

-- The first login creates a long-term snapshot with level, gold and professions.
assert(#mod.db.longTerm == 1, "Enable did not create a long-term snapshot")
local firstSnapshot = mod.db.longTerm[1]
assert(firstSnapshot.level == 42 and firstSnapshot.gold == money)
assert(#firstSnapshot.professions == 4)
assert(mod.snapshotCount:GetText() == "1/1")
assert(mod.snapshotLabel:GetText():find("Level 42", 1, true))
assert(mod.snapshotProfessions:GetText():find("Tailoring 210/225", 1, true))

-- Gold sources are attributed by the most recent context.
tick(10)
money = 60000
fire("CHAT_MSG_MONEY", "You loot 10 Gold")
fire("PLAYER_MONEY")
assert(mod.db.counters.earned == 10000 and mod.db.counters.loot == 10000)

repairCost = 2000
fire("MERCHANT_SHOW")
money = 55000
fire("PLAYER_MONEY")
assert(mod.db.counters.spent == 5000 and mod.db.counters.repair == 0)
money = 60000
fire("PLAYER_MONEY")
assert(mod.db.counters.vendor == 5000)
repairCost = 0
money = 58000
fire("PLAYER_MONEY")
assert(mod.db.counters.spent == 7000 and mod.db.counters.repair == 2000,
    "Repairs were not separated from other merchant spending")
fire("MERCHANT_CLOSED")

fire("MAIL_SHOW")
money = 63000
fire("PLAYER_MONEY")
assert(mod.db.counters.mail == 5000)
fire("MAIL_CLOSED")

fire("AUCTION_HOUSE_SHOW")
money = 68000
fire("PLAYER_MONEY")
assert(mod.db.counters.auction == 5000)
fire("AUCTION_HOUSE_CLOSED")

fire("QUEST_TURNED_IN", 1, 0, 0)
assert(mod.db.counters.quests == 1)
money = 73000
fire("PLAYER_MONEY")
assert(mod.db.counters.questGold == 5000, "Quest reward was not attributed")

tick(11)
money = 78000
fire("PLAYER_MONEY")
assert(mod.db.counters.otherGold == 5000, "Unattributed gold was not counted")

-- XP is cumulative across level-ups; quest attribution works without combat logs.
xp = 150
fire("PLAYER_XP_UPDATE")
assert(mod.db.counters.xp == 50 and mod.db.counters.mobXP == 0)
tick(5)
fire("COMBAT_LOG_EVENT", clock, "PARTY_KILL", false, "Player-Me")
assert(mod.db.counters.kills == 0, "Restricted combat-log kills were counted")
xp = 170
fire("PLAYER_XP_UPDATE")
assert(mod.db.counters.mobXP == 0, "Mob XP attribution requires restricted combat logs")
tick(5)
fire("QUEST_TURNED_IN", 2, 0, 0)
xp = 190
fire("PLAYER_XP_UPDATE")
assert(mod.db.counters.questXP == 20, "Quest XP was not attributed to quests")
tick(5)
xp, maxXP = 10, 300
fire("PLAYER_XP_UPDATE")
assert(mod.db.counters.xp == 110, "Level-up XP change was miscalculated")
fire("PLAYER_LEVEL_UP", 61)
assert(mod.db.counters.xp == 110, "Duplicate XP events double-counted a level-up")

fire("COMBAT_LOG_EVENT", clock, "PARTY_KILL", false, "Player-Me")
fire("PLAYER_DEAD")
fire("CHAT_MSG_COMBAT_HONOR_GAIN", "", "You gain 15 honor points")
fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "", "Your reputation with Stormwind increased")
assert(mod.db.counters.kills == 0 and mod.db.counters.deaths == 1)
assert(mod.db.counters.honor == 1 and mod.db.counters.reputation == 1)

-- Rates are differences over active time, not wall-clock time or raw totals.
mod:Sample()
tick(120)
money = money + 6000
fire("PLAYER_MONEY")
local baseline = mod.db.samples[1]
local expectedElapsed = mod.activeTime - baseline.a
local expectedXPRate = (mod.db.counters.xp - (baseline.v.xp or 0)) * 3600 / expectedElapsed
mod:Sample()
local rates, elapsed = mod:GetRates()
assert(math.abs(rates.xp - expectedXPRate) < 0.001, "Rolling rate ignored the window baseline")
assert(elapsed == expectedElapsed and math.abs(rates.gold) > 0)
assert(mod.rowValues[11]:GetText():find("/hr", 1, true), "Rate table was not refreshed")

mod.db.samples[#mod.db.samples + 1] = {
    t = clock - 300,
    a = mod.activeTime - 300,
    v = { xp = mod.db.counters.xp - 3600, gold = mod.db.counters.gold },
}
local boundaryRates, boundaryElapsed = mod:GetRates()
assert(boundaryElapsed == 300 and math.abs(boundaryRates.xp - 43200) < 0.001,
    "A sample at the window cutoff was not used as the baseline")

m_utilsStatsWindow4.scripts.OnClick()
local sessionRates, sessionElapsed = mod:GetRates()
assert(sessionElapsed == mod.activeTime - mod.session.a)
assert(math.abs(sessionRates.gold - (mod.db.counters.gold - mod.session.v.gold)
    * 3600 / sessionElapsed) < 0.001, "Login window did not use the session baseline")

-- Reset keeps the current balance but clears history, active time and totals.
m_utilsStatsReset.scripts.OnClick()
assert(mod.db.counters.gold == money and mod.db.counters.earned == 0)
assert(mod.db.counters.xp == 0 and #mod.db.samples == 1 and mod.session.a == 0)
assert(mod.activeTime == 0 and mod.db.activeTime == 0)
assert(mod.rowValues[1]:GetText():find("0.00 g/hr", 1, true))
assert(#mod.db.longTerm == 1, "Reset deleted long-term snapshots")

-- A new long-term snapshot is due only after two real days, not two active days.
level, tailoringSkill = 43, 225
money = money + 10000
tick(2 * 24 * 60 * 60 - (clock - firstSnapshot.t) - 1)
assert(#mod.db.longTerm == 1, "Long-term snapshot taken too soon")
tick(120)
assert(#mod.db.longTerm == 2, "Long-term snapshot was not taken after two days")
local secondSnapshot = mod.db.longTerm[2]
assert(secondSnapshot.level == 43 and secondSnapshot.gold == money)
assert(secondSnapshot.professions[1].skill == 225)
assert(mod.snapshotCount:GetText() == "2/2")
m_utilsStatsPrev.scripts.OnClick()
assert(mod.snapshotCount:GetText() == "1/2")
assert(mod.snapshotLabel:GetText():find("Level 42", 1, true))
m_utilsStatsNext.scripts.OnClick()
assert(mod.snapshotCount:GetText() == "2/2")
assert(mod.snapshotLabel:GetText():find("Level 43", 1, true))

-- A long logout keeps rate history but does not add active time or stale gold.
assert(addon:DisableModule("m_stats"))
assert(not mod.updater.scripts.OnUpdate and next(mod._handlers) == nil)
local activeBeforeLogout, samplesBeforeLogout = mod.activeTime, #mod.db.samples
clock = clock + 2 * 24 * 60 * 60
money = money + 7000 -- earned while logged out is intentionally ignored
assert(addon:EnableModule("m_stats"))
assert(mod.activeTime == activeBeforeLogout, "Offline time counted as active time")
assert(#mod.db.samples == samplesBeforeLogout + 1, "History was cleared on login")
assert(#mod.db.longTerm == 3, "A long logout did not add a long-term snapshot")
assert(mod.db.longTerm[3].level == 43 and mod.db.longTerm[3].gold == money)
assert(mod.db.counters.gold == money and mod.db.counters.earned == 0,
    "Login booked money earned while logged out")
fire("PLAYER_MONEY")
assert(mod.db.counters.earned == 0, "A stale money delta was counted after login")
fire("PLAYER_LOGOUT")
assert(#mod.db.samples == samplesBeforeLogout + 2, "Logout did not save a final sample")

local samplesForPoll = #mod.db.samples
tick(121)
assert(#mod.db.samples == samplesForPoll + 1, "Periodic sampling stopped")
tick(1)
assert(mod.rowValues[1]:GetText():find("g/hr", 1, true))

for i = 1, 10100 do
    mod.db.samples[#mod.db.samples + 1] = {
        t = clock - 1, a = mod.activeTime - 1, v = { gold = money },
    }
end
mod:Sample()
assert(#mod.db.samples == 120, "Sample history is unbounded")

-- Samples cover the longest rate window, with one sample at or before its start.
mod.db.samples = {}
for i = 1, 60 do
    mod.db.samples[i] = { t = clock, a = mod.activeTime - (60 - i) * 120, v = { gold = money } }
end
mod:TrimSamples()
assert(#mod.db.samples == 31 and mod.db.samples[1].a == mod.activeTime - 3600, "About an hour of samples should remain")
mod.db.window = 3600
assert(select(2, mod:GetRates()) == 3600, "Trimming shortened the 1 hour window")

-- Daily totals: gains go to the day they happened, and the 7 days view adds them up.
local function Day(back) return date("%Y-%m-%d", clock - back * 86400) end
clock = clock + (12 - tonumber(date("%H", clock))) * 3600 -- noon, so the ticks below stay on one day
mod.db.daily = {}
mod:UpdateDaily()
assert(not next(mod.db.daily), "A day without playing was saved")
tick(60)
money = money + 25000
fire("PLAYER_MONEY")
money = money - 5000
fire("PLAYER_MONEY")
fire("QUEST_TURNED_IN", 3, 0, 0)
mod:Sample()
mod:Sample()
local today = mod.db.daily[Day(0)]
assert(today.a == 60 and today.v.earned == 25000 and today.v.spent == 5000 and today.v.quests == 1, "Today's totals are wrong")
assert(not today.v.gold and not today.v.deaths, "Unchanged fields were saved")
clock = clock + 2 * 86400
tick(120)
fire("PLAYER_DEAD")
m_utilsStatsWindow5.scripts.OnClick()
assert(mod.dayLabels[7].text == "Today" and mod.dayLabels[5].text == date("%a", clock - 2 * 86400))
assert(mod.rowLabels[1].text == "Net gold" and mod.rowValues[1].text == "2.00 g")
assert(mod.dayValues[1][5].text == "2.0g" and mod.dayValues[1][6].text == "-" and mod.dayValues[1][7].text == "-")
assert(mod.rowValues[15].text == "1" and mod.dayValues[15][7].text == "1", "Today is missing until the next sample")
assert(mod.rowValues[14].text == "Unavailable" and mod.dayValues[14][7].text == "")
assert(mod.trackingLabel.text == "0h 3m played")
-- Resetting rates keeps the days, and does not count anything twice.
m_utilsStatsReset.scripts.OnClick()
assert(mod.rowValues[1].text == "2.00 g" and mod.rowValues[15].text == "1", "Reset changed the daily totals")
-- Rates come back with their own labels.
m_utilsStatsWindow1.scripts.OnClick()
assert(mod.rowLabels[1].text == "Net gold / hour" and mod.dayValues[1][5].text == "" and mod.dayLabels[7].text == "")
assert(mod.rowValues[1].text:find("g/hr", 1, true))
-- Days older than a week are dropped.
clock = clock + 5 * 86400
mod:UpdateDaily()
assert(not mod.db.daily[Day(7)] and mod.db.daily[Day(5)], "The wrong days were dropped")

-- Samples from an older version become daily totals once.
local realSamples, realDaily = mod.db.samples, mod.db.daily
mod.db.daily, mod.db.samples = nil, {
    { t = clock - 9 * 86400, a = 0, v = { earned = 0, gold = 100 } },
    { t = clock - 8 * 86400, a = 100, v = { earned = 500, gold = 600 } },
    { t = clock - 86400, a = 160, v = { earned = 800, gold = 900 } },
    { t = clock - 86400 + 60, a = 220, v = { earned = 900, gold = 50000 } },
}
mod:EnsureDaily()
assert(mod.db.daily[Day(1)].a == 120 and mod.db.daily[Day(1)].v.earned == 400 and not mod.db.daily[Day(8)],
    "Old samples were not turned into daily totals")
local migrated = mod.db.daily
mod:EnsureDaily()
assert(mod.db.daily == migrated and migrated[Day(1)].v.earned == 400, "Old samples were counted twice")
mod.db.samples, mod.db.daily = realSamples, realDaily
while #mod.db.longTerm > 3 do table.remove(mod.db.longTerm) end
mod.snapshotIndex = 3
mod:RefreshLongTermUI()

-- Prev/Next clamp at both ends, and a new snapshot does not yank the browser.
m_utilsStatsPrev.scripts.OnClick()
m_utilsStatsPrev.scripts.OnClick()
m_utilsStatsPrev.scripts.OnClick()
assert(mod.snapshotCount:GetText() == "1/3", "Prev did not clamp at the oldest snapshot")
m_utilsStatsNext.scripts.OnClick()
m_utilsStatsNext.scripts.OnClick()
m_utilsStatsNext.scripts.OnClick()
m_utilsStatsNext.scripts.OnClick()
assert(mod.snapshotCount:GetText() == "3/3", "Next did not clamp at the newest snapshot")
m_utilsStatsPrev.scripts.OnClick()
clock = clock + 2 * 24 * 60 * 60
mod:TakeLongTermSnapshot()
assert(#mod.db.longTerm == 4)
assert(mod.snapshotCount:GetText() == "2/4", "A new snapshot moved the browser")
m_utilsStatsNext.scripts.OnClick()
m_utilsStatsNext.scripts.OnClick()

-- Missing APIs, nil slots and nil profession names are handled safely.
local realLongTerm, realProfessions, realProfessionInfo =
    mod.db.longTerm, GetProfessions, GetProfessionInfo
mod.db.longTerm = {}
GetProfessions, GetProfessionInfo = nil, nil
mod:TakeLongTermSnapshot()
assert(mod.snapshotCount:GetText() == "1/1")
assert(#mod.db.longTerm[1].professions == 0, "Missing APIs created professions")
m_utilsStatsPrev.scripts.OnClick()
assert(mod.snapshotCount:GetText() == "1/1", "Prev moved with no history")
mod.db.longTerm = {}
GetProfessions = function() return 1 end
GetProfessionInfo = function() return nil end
mod:TakeLongTermSnapshot()
assert(#mod.db.longTerm[1].professions == 0, "A nil profession name was stored")
mod.db.longTerm = realLongTerm
GetProfessions, GetProfessionInfo = realProfessions, realProfessionInfo
mod.snapshotIndex = #mod.db.longTerm
mod:RefreshUI()

-- Settings and history survive a reload while the module stays opted out.
assert(addon:DisableModule("m_stats"))
local savedWindow, savedSamples, savedActive = mod.db.window, #mod.db.samples, mod.activeTime
local savedSnapshots = #mod.db.longTerm
frames = {}
load("Core.lua")
load("Modules/m_stats.lua")
fire("ADDON_LOADED", "m_utils")
fire("PLAYER_LOGIN")
local reloaded = m_utils:GetModule("m_stats")
assert(not reloaded.enabled and reloaded.db.window == savedWindow)
assert(#reloaded.db.samples == savedSamples and reloaded.db.counters.gold == money)
assert(reloaded.db.counters.repair == 0 and reloaded.db.counters.xp == 0)
assert(reloaded.db.activeTime == savedActive, "Active time did not survive reload")
assert(#reloaded.db.longTerm == savedSnapshots, "Long-term snapshots did not survive reload")
assert(reloaded.db.longTerm[1].professions[1].name == "Tailoring")
assert(addon:EnableModule("m_stats"))
assert(reloaded.activeTime == savedActive, "Rates restarted from zero after reload")
