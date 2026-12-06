local test = ...
local saved = {}
local globals = { "C_Item", "C_Container", "C_Spell", "C_SpellBook", "TooltipDataProcessor", "Auctionator",
    "GetTime", "GetProfessions", "GetProfessionInfo", "GetRealZoneText", "GameTooltip", "GetNumLootItems", "SendChatMessage" }
for _, name in ipairs(globals) do saved[name] = _G[name] end
local now, rank, zone = 100, 10, "Westfall"
GetTime = function() return now end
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
local function Link(id) return "|Hitem:" .. id .. "|h[Item " .. id .. "]|h" end
local mod, addon = test.reload(nil)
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
assert(#summaries == 1 and summaries[1]:find("Activity ended: Duskwood | Elapsed: 1:15 | Items: 6 | Skill gain: +6", 1, true))
assert(summaries[1]:find("Vendor: " .. mod:FormatProfessionMoney(30, 1), 1, true)
    and summaries[1]:find("AH est.: " .. mod:FormatProfessionMoney(800, 1), 1, true))
assert(first.items[1] ~= ended.items[1] and first.items[1].quantity == 3)
assert(not first.byID and not first.trunks and not first.startedAt, "History saved live tracking state")
mod:EndActivitySession()
assert(#history == 1, "Repeated End duplicated the history entry")
assert(#summaries == 1, "Repeated End duplicated the chat summary")
assert(mod.historyRows[1].columns[1].text == "Duskwood")
assert(mod.historyRows[1].columns[2].text == "6" and mod.historyRows[1].columns[3].text == "+6")
assert(mod.historyRows[1].columns[4].text == mod:FormatProfessionMoney(30, 1))
assert(mod.historyRows[1].columns[5].text == mod:FormatProfessionMoney(800, 1))

-- History is a separate read-only page; the real session keeps tracking.
mod:StartActivitySession()
local current = mod.activitySession
vendor[100], auction[100] = 9999, 99999
mod:CollectActivityItem(100, Link(100), 1)
m_utilsProfessionsActivityHistoryTab.scripts.OnClick()
m_utilsConfigFrame:Show()
assert(m_utilsProfessionsActivityHistory:IsShown() and not m_utilsProfessionsActivity:IsShown())
mod.historyRows[1].scripts.OnClick(mod.historyRows[1])
assert(mod.historyDetails:IsShown() and not mod.historyList:IsShown())
assert(mod.activitySession == current and not current.paused)
assert(mod.historyDetailSummary.text:find("Elapsed: 1:15", 1, true))
assert(mod.historyDetailSkills.text:find("(+6)", 1, true))
assert(mod.historyDetailValues.text:find(mod:FormatProfessionMoney(800, 1), 1, true))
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
assert(history[1].total == 2 and history[1].vendor == 19998 and history[1].auction == nil)
assert(mod.historyRows[1].columns[5].text == "Unavailable")
assert(#summaries == 2 and summaries[2]:find("AH est.: Unavailable", 1, true))
mod.historyRows[1].scripts.OnClick(mod.historyRows[1])
assert(not mod.historyDetailRows[2]:IsShown(), "Old item rows remained in a shorter historical session")
m_utilsActivityHistoryBack.scripts.OnClick()

-- Reload and disabling the module do not lose or prevent viewing history.
mod:StartActivitySession()
mod:EndActivitySession()
assert(#history == 3 and history[1].total == 0)
assert(#summaries == 3 and summaries[3]:find("Items: 0 | Skill gain: +0", 1, true))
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
    mod:EndActivitySession()
end
assert(#mod.db.activityHistory == 23 and #mod.historyRows == 23)
assert(mod.historyContent:GetHeight() > mod.historyScroll:GetHeight(), "Long history did not scroll")
mod.historyRows[23].scripts.OnClick(mod.historyRows[23])
assert(mod.historyDetailRows[1].columns[2].text == "3", "Old history rows opened the wrong session")
mod, addon = test.reload(nil)
assert(not mod.db.activityHistory and mod.historyEmpty.text:find("No completed sessions", 1, true),
    "Session history leaked between characters")
for _, name in ipairs(globals) do _G[name] = saved[name] end
