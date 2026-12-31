local test = ...
local saved = {}
local globals = { "C_Item", "C_Container", "C_Spell", "C_SpellBook", "TooltipDataProcessor", "Auctionator", "TSM_API",
    "GetTime", "UnitXP", "UnitXPMax", "UnitLevel", "GetProfessions", "GetProfessionInfo", "GetRealZoneText", "GameTooltip", "GetNumLootItems", "SendChatMessage",
    "time", "date", "GOLD_AMOUNT", "SILVER_AMOUNT", "COPPER_AMOUNT", "YOU_LOOT_MONEY", "LOOT_MONEY_SPLIT" }
for _, name in ipairs(globals) do saved[name] = _G[name] end
GOLD_AMOUNT = "%d Gold"
SILVER_AMOUNT = "%d Silver"
COPPER_AMOUNT = "%d Copper"
YOU_LOOT_MONEY = "You loot %s"
LOOT_MONEY_SPLIT = "Your share of the loot is %s."
local function Money(gold, silver, copper)
    local parts = {}
    if gold > 0 then parts[#parts + 1] = string.format(GOLD_AMOUNT, gold) end
    if silver > 0 then parts[#parts + 1] = string.format(SILVER_AMOUNT, silver) end
    if copper > 0 then parts[#parts + 1] = string.format(COPPER_AMOUNT, copper) end
    return table.concat(parts, " ")
end
local now, rank, zone = 100, 10, "Westfall"
local xp, xpMax, level = 100, 1000, 10
GetTime = function() return now end
local wall = 1790000000
time = function() return wall end
date = os.date
UnitXP = function(unit) assert(unit == "player"); return xp end
UnitXPMax = function(unit) assert(unit == "player"); return xpMax end
UnitLevel = function(unit) assert(unit == "player"); return level end
GetProfessions = function() return 1 end
GetProfessionInfo = function() return "Fishing", nil, rank, 75, nil, nil, 356 end
GetRealZoneText = function() return zone end
GetNumLootItems = function() return 0 end
SendChatMessage = function() error("Activity summaries must not be broadcast") end
C_SpellBook = { IsSpellKnown = function() return false end }
C_Spell = { GetSpellInfo = function() end }
C_Container = { GetContainerNumSlots = function() return 0 end }
TooltipDataProcessor = nil
local vendor, auction = { [100] = 10, [101] = 0 }, { [100] = 100, [101] = 250 }
C_Item = {
    GetItemInfoInstant = function(id) return id, nil, nil, nil, 134400 end,
    GetItemInfo = function(link)
        return "Item", link, nil, nil, nil, nil, nil, nil, nil, nil, vendor[tonumber(link:match("item:(%d+)"))]
    end,
}
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
    assert(caller == "m_utils")
    return auction[id]
end } } }
GameTooltip = {
    SetOwner = function(self, row) self.owner = row end,
    IsOwned = function(self, row) return self.owner == row end,
    SetHyperlink = function(self, link) self.link = link end,
    Show = function(self) self.shown = true end,
    Hide = function(self) self.shown, self.owner = false, nil end,
}
local function Link(id) return "|cffFFFFFF|Hitem:" .. id .. "|h[Item " .. id .. "]|h|r" end
local mod, addon = test.reload(nil)
TSM_API = nil
mod:SetActivityAuctionProvider("auctionator")
local summaries = {}
mod.Print = function(self, text)
    assert(self == mod)
    summaries[#summaries + 1] = text
end
assert(m_utilsProfessionsActivityHistoryTab.text == "Activity history")
assert(not m_utilsProfessionsActivityHistory:IsShown())
assert(mod.historyEmpty.text:find("No completed sessions", 1, true))
assert(addon:EnableModule(mod))
mod:StartActivitySession("fishing")
local ended = mod.activitySession
mod:CollectActivityItem(100, Link(100), 3)
mod:CollectActivityItem(101, Link(101), 2)
test.fire("CHAT_MSG_MONEY", "You loot " .. Money(1, 2, 3))
test.fire("CHAT_MSG_MONEY", "Your share of the loot is " .. Money(0, 4, 5) .. ".")
rank, now = 14, 160
mod:PauseActivitySession()
rank, now, zone = 20, 600, "Duskwood"
assert(not mod.db.activityHistory, "Pause archived an unfinished session")
assert(#summaries == 0, "Pausing printed an end summary")
mod:ResumeActivitySession()
mod:CollectActivityItem(102, Link(102), 1) -- uncached/unpriced item
rank, now = 22, 615
mod:EndActivitySession()
local history = mod.db.activityHistory
assert(#history == 1 and not mod.activitySession)
local first = history[1]
assert(first.zone == "Duskwood" and first.total == 6 and first.elapsed == 75)
assert(first.skillGain == 6 and first.skills[1].gain == 6, "Paused skill gains entered history")
assert(first.vendor == 30 and first.vendorMissing == 1)
assert(first.auction == 800 and first.auctionMissing == 1)
assert(first.gold == 10608, "Looted gold was not archived in copper")
assert(#summaries == 1 and summaries[1]:find("Activity ended: Duskwood | Elapsed: 1:15 | Items: 6 | Skill gain: +6", 1, true))
assert(summaries[1]:find("Vendor: " .. mod:FormatProfessionMoney(30, 1), 1, true)
    and summaries[1]:find("AH est.: " .. mod:FormatProfessionMoney(800, 1), 1, true)
    and summaries[1]:find("Gold looted: " .. mod:FormatProfessionMoney(10608), 1, true))
assert(first.items[1] ~= ended.items[1] and first.items[1].quantity == 3)
assert(not first.byID and not first.trunks and not first.startedAt, "History saved live tracking state")
mod:EndActivitySession()
assert(#history == 1, "Repeated End duplicated the history entry")
assert(#summaries == 1, "Repeated End duplicated the chat summary")
assert(first.endedAt == wall)
local cells = mod.historyRows[1].columns
assert(cells[1].text == date("%Y-%m-%d", wall) and cells[2].text == "Duskwood")
assert(cells[3].text == "6" and cells[4].text == "+6" and cells[5].text == "0")
-- 10608 looted plus 30 at a vendor in 75 seconds; the star marks an item without a price.
assert(cells[6].text == mod:FormatProfessionMoney(10638 * 3600 / 75, 1))
assert(cells[7].text == mod:FormatProfessionMoney(800, 1))
assert(mod.historyBest.text:find("10 minutes", 1, true), "A short session decided the best zone")

-- History is a separate read-only page; the real session keeps tracking.
mod:StartActivitySession()
local current = mod.activitySession
vendor[100], auction[100] = 9999, 99999
mod:CollectActivityItem(100, Link(100), 1)
m_utilsProfessionsActivityHistoryTab.scripts.OnClick()
m_utilsConfigFrame:Show()
addon:SelectConfigFeature("m_professions")
assert(m_utilsProfessionsActivityHistory:IsShown() and not m_utilsProfessionsActivity:IsShown())
mod.historyRows[1].scripts.OnClick(mod.historyRows[1])
assert(mod.historyDetails:IsShown() and not mod.historyList:IsShown())
assert(mod.activitySession == current and not current.paused)
assert(mod.historyDetailSummary.text:find("Elapsed: 1:15", 1, true))
assert(mod.historyDetailSkills.text:find("(+6)", 1, true))
assert(mod.historyDetailValues.text:find(mod:FormatProfessionMoney(800, 1), 1, true)
    and mod.historyDetailValues.text:find("Gold looted: " .. mod:FormatProfessionMoney(10608), 1, true))
assert(mod.historyDetailRows[1].columns[1].text == Link(100))
assert(mod.historyDetailRows[1].columns[2].text == "3")
assert(mod.historyDetailRows[1].columns[3].text == mod:FormatProfessionMoney(30))
assert(mod.historyDetailRows[1].columns[4].text == mod:FormatProfessionMoney(300))
assert(mod.historyDetailRows[3].columns[3].text == "Unpriced")
local row = mod.historyDetailRows[1]
row.scripts.OnEnter(row)
assert(GameTooltip.shown and GameTooltip.link == Link(100))
mod:CollectActivityItem(100, Link(100), 1)
mod.updater.scripts.OnUpdate(mod.updater, 1)
assert(current.total == 2 and first.total == 6 and first.items[1].quantity == 3)
assert(#summaries == 1, "Viewing history printed an end summary")
assert(mod.historyDetailRows[1].columns[3].text == mod:FormatProfessionMoney(30),
    "Historical prices changed with live prices")
m_utilsActivityHistoryBack.scripts.OnClick()
assert(not GameTooltip.shown and mod.historyList:IsShown())
mod:PauseActivitySession()
assert(#history == 1)
Auctionator = nil
mod:EndActivitySession()
assert(#history == 2 and history[2] == first, "History is not newest first")
assert(history[1].total == 2 and history[1].vendor == 19998 and history[1].auction == nil
    and history[1].gold == 0)
assert(mod.historyRows[1].columns[7].text == "Unavailable")
assert(#summaries == 2 and summaries[2]:find("AH est.: Unavailable", 1, true)
    and summaries[2]:find("Gold looted: " .. mod:FormatProfessionMoney(0), 1, true))
mod.historyRows[1].scripts.OnClick(mod.historyRows[1])
assert(not mod.historyDetailRows[2]:IsShown(), "Old item rows remained in a shorter historical session")
m_utilsActivityHistoryBack.scripts.OnClick()

-- Empty sessions end normally without adding an archive.
mod:StartActivitySession()
mod:EndActivitySession()
assert(#history == 2 and history[2] == first and not mod.activitySession and not mod.db.activitySession)
assert(#summaries == 3 and summaries[3]:find("Items: 0 | Skill gain: +0", 1, true))
-- A skill gain alone is enough to preserve a session.
mod:StartActivitySession()
rank = rank + 1
mod:EndActivitySession()
assert(#history == 3 and history[1].total == 0 and history[1].skillGain == 1)
mod.historyRows[1].scripts.OnClick(mod.historyRows[1])
assert(mod.historyDetailEmpty.text == "No items acquired." and not mod.historyDetailRows[1]:IsShown())
assert(addon:DisableModule(mod))
mod, addon = test.reload(m_utilsDB)
assert(not mod.enabled and not mod.activitySession and #mod.db.activityHistory == 3)
m_utilsProfessionsActivityHistoryTab.scripts.OnClick()
mod.historyRows[3].scripts.OnClick(mod.historyRows[3])
assert(mod.historyDetailRows[1].columns[2].text == "3")
assert(not mod.activitySession, "Viewing history restored a live session")
assert(addon:EnableModule(mod))
for _ = 1, 20 do
    mod:StartActivitySession()
    mod:CollectActivityItem(100, Link(100), 1)
    mod:EndActivitySession()
end
assert(#mod.db.activityHistory == 23 and #mod.historyRows == 23)
assert(mod.historyContent:GetHeight() > mod.historyScroll:GetHeight(), "Long history did not scroll")
mod.historyRows[23].scripts.OnClick(mod.historyRows[23])
assert(mod.historyDetailRows[1].columns[2].text == "3", "Old history rows opened the wrong session")

-- Filtered archives keep raw End-time snapshots and gray read-only details.
mod.Print = function(self, text)
    assert(self == mod)
    summaries[#summaries + 1] = text
end
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
    assert(caller == "m_utils")
    return auction[id]
end } } }
vendor[200], vendor[201], vendor[202] = 10, 20, nil
auction[200], auction[201], auction[202] = 100, 200, nil
mod:StartActivitySession()
local filtered = mod.activitySession
mod:CollectActivityItem(200, Link(200), 2)
mod:CollectActivityItem(201, Link(201), 3)
mod:CollectActivityItem(202, Link(202), 1)
local function LiveRow(id)
    for i = 1, #mod.sessionRows do
        local row = mod.sessionRows[i]
        if row.item and row.item.id == id then return row end
    end
end
LiveRow(201).scripts.OnClick(LiveRow(201), "RightButton")
LiveRow(202).scripts.OnClick(LiveRow(202), "RightButton")
assert(filtered.excludedItemIDs[201] and filtered.excludedItemIDs[202]
    and not filtered.excludedItemIDs[200])
mod.sessionVendorHeaderButton.scripts.OnClick(mod.sessionVendorHeaderButton, "LeftButton")
assert(mod.sessionRows[1].item.id == 201 and mod.sessionRows[2].item.id == 200,
    "Live sorting did not move the excluded row")
local summaryCount = #summaries
vendor[200], auction[200] = 50, 500
vendor[201], auction[201] = 30, 300
mod:EndActivitySession()
assert(#mod.db.activityHistory == 24 and #summaries == summaryCount + 1)
local filteredEntry = mod.db.activityHistory[1]
assert(filteredEntry.total == 2 and filteredEntry.vendor == 100 and filteredEntry.vendorMissing == 0
    and filteredEntry.auction == 1000 and filteredEntry.auctionMissing == 0)
assert(#filteredEntry.items == 3)
assert(filteredEntry.items[1].id == 200 and filteredEntry.items[1].quantity == 2
    and filteredEntry.items[1].vendor == 100 and filteredEntry.items[1].auction == 1000
    and not filteredEntry.items[1].excluded)
assert(filteredEntry.items[2].id == 201 and filteredEntry.items[2].quantity == 3
    and filteredEntry.items[2].vendor == 90 and filteredEntry.items[2].auction == 900
    and filteredEntry.items[2].excluded == true)
assert(filteredEntry.items[3].id == 202 and filteredEntry.items[3].quantity == 1
    and not filteredEntry.items[3].vendor and not filteredEntry.items[3].auction
    and filteredEntry.items[3].excluded == true)
assert(summaries[#summaries]:find("Items: 2 | Skill gain: +0", 1, true)
    and summaries[#summaries]:find("Vendor: " .. mod:FormatProfessionMoney(100), 1, true)
    and summaries[#summaries]:find("AH est.: " .. mod:FormatProfessionMoney(1000), 1, true))
mod.historyRows[1].scripts.OnClick(mod.historyRows[1])
assert(mod.historyDetailRows[1].columns[1].text == Link(200)
    and mod.historyDetailRows[1].columns[2].text == "2")
assert(mod.historyDetailRows[1].columns[1].textColor[1] == 1
    and not mod.historyDetailRows[1].icon.desaturated)
assert(mod.historyDetailRows[2].columns[1].text:find("Item 201", 1, true)
    and not mod.historyDetailRows[2].columns[1].text:find("|c", 1, true))
for _, column in ipairs(mod.historyDetailRows[2].columns) do
    assert(column.textColor[1] == 0.5 and column.textColor[2] == 0.5
        and column.textColor[3] == 0.5)
end
assert(mod.historyDetailRows[2].icon.desaturated and mod.historyDetailRows[2].columns[2].text == "3"
    and mod.historyDetailRows[2].columns[3].text == mod:FormatProfessionMoney(90))
assert(mod.historyDetailRows[3].columns[1].text:find("Item 202", 1, true)
    and mod.historyDetailRows[3].columns[2].text == "1"
    and mod.historyDetailRows[3].columns[3].text == "Unpriced"
    and mod.historyDetailRows[3].columns[4].text == "Unpriced"
    and mod.historyDetailRows[3].icon.desaturated)
-- Reusing rows for an included/legacy entry resets the exclusion styling.
local legacyEntry = { zone = "Legacy", total = 2, elapsed = 60, vendor = 20, vendorMissing = 0,
    auction = 200, auctionMissing = 0, skillGain = 0, skills = {},
    items = {
        { id = 200, link = Link(200), quantity = 2, vendor = 20, auction = 200 },
        { id = 201, link = Link(201), quantity = 1, vendor = 20, auction = 200 },
    } }
mod:ShowActivityHistoryEntry(legacyEntry)
assert(mod.historyDetailValues.text:find("Gold looted: —", 1, true),
    "Legacy history entries did not show unavailable looted gold")
assert(mod.historyDetailXP.text == "XP: —", "Legacy history entries did not show unavailable XP")
assert(mod.historyDetailRows[1].columns[1].text == Link(200)
    and mod.historyDetailRows[1].columns[1].textColor[1] == 1
    and not mod.historyDetailRows[1].icon.desaturated)
assert(mod.historyDetailRows[2].columns[1].text == Link(201)
    and mod.historyDetailRows[2].columns[1].textColor[1] == 1
    and not mod.historyDetailRows[2].icon.desaturated,
    "Included/legacy detail rows did not reset exclusion styling")
assert(not mod.historyDetailRows[3]:IsShown())
-- An all-excluded archive still retains and displays its rows.
mod:StartActivitySession()
mod:CollectActivityItem(200, Link(200), 4)
local allRow = LiveRow(200)
allRow.scripts.OnClick(allRow, "RightButton")
local allSummary = #summaries
mod:EndActivitySession()
local allExcluded = mod.db.activityHistory[1]
assert(allExcluded.total == 0 and allExcluded.vendor == 0 and allExcluded.auction == 0
    and #allExcluded.items == 1 and allExcluded.items[1].excluded
    and allExcluded.items[1].quantity == 4
    and allExcluded.items[1].vendor == 200 and allExcluded.items[1].auction == 2000)
assert(#summaries == allSummary + 1 and summaries[#summaries]:find("Items: 0", 1, true))
mod:ShowActivityHistoryEntry(allExcluded)
assert(mod.historyDetailRows[1]:IsShown()
    and mod.historyDetailRows[1].columns[1].text:find("Item 200", 1, true)
    and mod.historyDetailRows[1].columns[1].textColor[1] == 0.5
    and mod.historyDetailRows[1].columns[2].text == "4"
    and mod.historyDetailRows[1].icon.desaturated)
-- History detail is read-only and cannot touch a live session's exclusions.
mod:StartActivitySession("fishing")
local live = mod.activitySession
mod:CollectActivityItem(201, Link(201), 1)
local liveExcluded = live.excludedItemIDs
assert(not liveExcluded[201])
mod.historyRows[1].scripts.OnClick(mod.historyRows[1])
assert(mod.activitySession == live and not live.paused)
assert(mod.historyDetailRows[1].scripts.OnClick == nil,
    "History detail rows registered an exclusion handler")
mod.historyDetailRows[1].scripts.OnEnter(mod.historyDetailRows[1])
mod.historyDetailRows[1].scripts.OnLeave(mod.historyDetailRows[1])
assert(not liveExcluded[201] and not next(liveExcluded))
mod:EndActivitySession()

mod, addon = test.reload(nil)
assert(not mod.db.activityHistory and mod.historyEmpty.text:find("No completed sessions", 1, true),
    "Session history leaked between characters")
assert(mod:GetActivityAuctionProvider() == "tsm_min_buyout")
local tsmPrice, tsmCalls = 125, 0
TSM_API = {
    ToItemString = function(link) return "i:" .. assert(link:match("item:(%d+)")) end,
    GetCustomPriceValue = function(source, itemString)
        assert(source == "DBMinBuyout" and itemString == "i:100")
        tsmCalls = tsmCalls + 1
        return tsmPrice
    end,
}
assert(addon:EnableModule(mod))
mod:StartActivitySession()
mod:CollectActivityItem(100, Link(100), 3)
mod:RefreshActivityValues()
assert(mod.sessionMetrics[100].auction == 375)
tsmPrice = 200
mod:EndActivitySession()
assert(mod.db.activityHistory[1].auction == 600 and tsmCalls >= 2)
local tsmHistory = mod.db.activityHistory
mod:SetActivityAuctionProvider("auctionator")
tsmPrice = 500
mod, addon = test.reload(m_utilsDB)
assert(mod:GetActivityAuctionProvider() == "auctionator")
assert(mod.db.activityHistory == tsmHistory and mod.db.activityHistory[1].auction == 600)
mod:SetActivityAuctionProvider("tsm_min_buyout")
TSM_API = nil
assert(addon:EnableModule(mod))
mod:StartActivitySession()
mod:CollectActivityItem(100, Link(100), 1)
mod:EndActivitySession()
assert(mod.db.activityHistory[1].auction == nil and mod.db.activityHistory[2].auction == 600)
-- No history table is created for an empty session, including after reload.
mod, addon = test.reload(nil)
assert(addon:EnableModule(mod))
mod:StartActivitySession()
mod:PauseActivitySession()
test.fire("PLAYER_LOGOUT")
mod, addon = test.reload(m_utilsDB)
assert(mod.activitySession and mod.activitySession.paused)
mod:EndActivitySession()
assert(not mod.db.activityHistory and not mod.activitySession and not mod.db.activitySession)
-- A coin-only session is loot even with no item rows.
assert(addon:EnableModule(mod))
mod:StartActivitySession()
test.fire("CHAT_MSG_MONEY", "You loot 5 Copper")
mod:EndActivitySession()
assert(#mod.db.activityHistory == 1 and mod.db.activityHistory[1].gold == 5
    and mod.db.activityHistory[1].total == 0 and mod.db.activityHistory[1].skillGain == 0)
-- An XP-only session is archived, and its detail view shows total and hourly XP.
local summaryCount = #summaries
mod.Print = function(self, text)
    assert(self == mod)
    summaries[#summaries + 1] = text
end
xp, xpMax, level = 100, 1000, 10
mod:StartActivitySession()
local xpOnly = mod.activitySession
assert(xpOnly.xp == 0 and xpOnly.lastXP == 100 and xpOnly.lastXPLevel == 10)
now = now + 60
xp = 250
test.fire("PLAYER_XP_UPDATE", "player")
assert(xpOnly.xp == 150)
mod:EndActivitySession()
local xpEntry = mod.db.activityHistory[1]
assert(xpEntry.xp == 150 and xpEntry.total == 0 and xpEntry.gold == 0
    and xpEntry.skillGain == 0, "XP-only session was not archived")
assert(#summaries == summaryCount + 1 and summaries[#summaries]:find("XP: 150", 1, true))
mod:ShowActivityHistoryEntry(xpEntry)
assert(mod.historyDetailXP.text == "XP: 150  |  XP/h: 9000.0",
    "History detail did not show the XP total and hourly rate")
mod, addon = test.reload(m_utilsDB)
assert(mod.db.activityHistory[1].xp == 150, "Reload lost the historical XP")

-- Best zones use all sessions of a zone together, and sessions from before dates and coins were saved still work.
local function Entry(zone, elapsed, gold, vendor, xp, endedAt)
    return { zone = zone, elapsed = elapsed, gold = gold, vendor = vendor, vendorMissing = 0, xp = xp, endedAt = endedAt,
        total = 1, skillGain = 0, skills = {}, items = {} }
end
local lucky, old = Entry("Lucky", 30, 90000, 0, 9000, wall), Entry("Westfall", 400, nil, 1000, nil, nil)
local westfall, duskwood = Entry("Westfall", 400, 2000, 1000, 100, wall), Entry("Duskwood", 1200, 0, 600, 5000, wall)
local unknown, instant = Entry("Unknown zone", 5000, 900000, 0, 900000, wall), Entry("Lucky", 0, 0, 0, 0, wall)
mod.db.activityHistory = { lucky, old, westfall, duskwood, unknown, instant }
mod:RefreshActivityHistory()
local bestGold, bestXP = mod:GetBestActivityZones()
assert(bestGold.name == "Westfall" and bestGold.goldRate == 18000 and bestXP.name == "Duskwood" and bestXP.xpRate == 15000)
assert(mod.historyBest.text == "Best gold: Westfall, " .. mod:FormatProfessionMoney(18000) .. "/h  |  Best XP: Duskwood, 15.0k/h")
assert(mod.historyRows[2].columns[1].text == "—" and mod.historyRows[2].columns[5].text == "—")
assert(mod.historyRows[6].columns[5].text == "--" and mod.historyRows[6].columns[6].text == "--")

-- Deleting takes two presses, and removes only the open session.
local remove = m_utilsActivityHistoryDelete
mod.historyRows[2].scripts.OnClick(mod.historyRows[2])
assert(remove.text == "Delete session" and not mod.historyDetailSummary.text:find("%d%d%d%d%-"))
remove.scripts.OnClick()
assert(remove.text == "Confirm delete" and #mod.db.activityHistory == 6, "One press deleted a session")
m_utilsActivityHistoryBack.scripts.OnClick()
mod.historyRows[3].scripts.OnClick(mod.historyRows[3])
assert(remove.text == "Delete session", "The confirmation carried over to another session")
assert(mod.historyDetailSummary.text:find(date("%Y-%m-%d %H:%M", wall), 1, true))
remove.scripts.OnClick()
remove.scripts.OnClick()
assert(#mod.db.activityHistory == 5 and mod.db.activityHistory[2] == old and mod.db.activityHistory[3] == duskwood)
assert(mod.historyList:IsShown() and not mod.historyDetails:IsShown())
assert(mod.historyRows[3].entry == duskwood and mod.historyRows[5]:IsShown() and not mod.historyRows[6]:IsShown())
assert(mod:GetBestActivityZones().name == "Duskwood", "The best zone still counts a deleted session")
while mod.db.activityHistory[1] do
    mod.historyRows[1].scripts.OnClick(mod.historyRows[1])
    remove.scripts.OnClick()
    remove.scripts.OnClick()
end
assert(mod.historyEmpty.text:find("No completed sessions", 1, true) and mod.historyBest.text == "")
for _, name in ipairs(globals) do _G[name] = saved[name] end
