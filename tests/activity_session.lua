local test = ...
local saved = {}
local globals = { "GetRealZoneText", "C_EventUtils", "C_Item", "C_Container", "C_Spell", "C_SpellBook", "C_TooltipInfo", "TooltipDataProcessor",
    "GameTooltip", "GetTime", "UnitXP", "UnitXPMax", "UnitLevel", "GetProfessions", "GetProfessionInfo", "InCombatLockdown", "GetNumLootItems",
    "GetLootSlotInfo", "GetLootSlotLink", "GetLootSourceInfo", "IsFishingLoot", "issecretvalue", "Auctionator", "TSM_API",
    "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_CREATED_SELF", "LOOT_ITEM_CREATED_SELF_MULTIPLE",
    "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "GetTradeSkillLine", "GetNumTradeSkills",
    "GetTradeSkillRecipeLink", "GetTradeSkillInfo", "GetCraftDisplaySkillLine", "GetNumCrafts",
    "GetCraftRecipeLink", "GetCraftInfo", "GOLD_AMOUNT", "SILVER_AMOUNT", "COPPER_AMOUNT",
    "YOU_LOOT_MONEY", "LOOT_MONEY_SPLIT" }
for _, name in ipairs(globals) do saved[name] = _G[name] end

local now, combat, fishing, slots = 100, false, false, {}
local xp, xpMax, level = 100, 1000, 10
local zone = "Elwynn Forest"
GetRealZoneText = function() return zone end
UnitXP = function(unit) assert(unit == "player"); return xp end
UnitXPMax = function(unit) assert(unit == "player"); return xpMax end
UnitLevel = function(unit) assert(unit == "player"); return level end
C_EventUtils = { IsEventValid = function(event)
    return event ~= "TRADE_SKILL_UPDATE" and event ~= "CRAFT_UPDATE"
end }
local secret = {}
issecretvalue = function(value) return value == secret end
TooltipDataProcessor = nil
GetTime = function() return now end
InCombatLockdown = function() return combat end
IsFishingLoot = function() return fishing end
GetNumLootItems = function() return #slots end
GetLootSlotLink = function(slot) return slots[slot] and slots[slot].link end
GetLootSlotInfo = function(slot) if slots[slot] then return nil, nil, slots[slot].quantity end end
GetLootSourceInfo = function(slot) if slots[slot] then return slots[slot].source, slots[slot].quantity end end
C_Container = { GetContainerNumSlots = function() return 0 end }
local unitValues = { [1000] = 10, [1001] = 100, [1002] = 50 }
C_Item = {
    GetItemInfoInstant = function(id) return id, nil, nil, nil, 134400 end,
    GetItemInfo = function(link)
        local id = tonumber(link:match("item:(%d+)"))
        return "Item", link, nil, nil, nil, nil, nil, nil, nil, nil, unitValues[id]
    end,
}
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
    assert(caller == "m_utils")
    return unitValues[id] and unitValues[id] * 10
end } } }
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s.", "You receive loot: %sx%d."
LOOT_ITEM_CREATED_SELF, LOOT_ITEM_CREATED_SELF_MULTIPLE = "You create: %s.", "You create: %sx%d."
LOOT_ITEM_PUSHED_SELF, LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %s.", "You receive item: %sx%d."
-- Match the client's localized coin substrings; texture markup is a fallback.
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
GameTooltip = {
    SetOwner = function(self, owner) self.owner = owner end,
    IsOwned = function(self, owner) return self.owner == owner end,
    SetHyperlink = function(self, link) self.link = link end,
    SetText = function(self, text) self.lines = { text } end,
    AddLine = function(self, text) self.lines[#self.lines + 1] = text end,
    Show = function(self) self.shown = true end,
    Hide = function(self) self.owner, self.shown = nil, false end,
}
local skills = {
    { id = 356, name = "Pêche", rank = 10, maximum = 75 },
    { id = 393, name = "Dépeçage", rank = 20, maximum = 75 },
    { id = 186, name = "Minage", rank = 30, maximum = 75 },
    { id = 182, name = "Herboristerie", rank = 40, maximum = 75 },
    { id = 171, name = "Alchimie", rank = 50, maximum = 75 },
    { id = 164, name = "Forge", rank = 60, maximum = 75 },
    { id = 333, name = "Enchantement", rank = 70, maximum = 150 },
    { id = 202, name = "Ingénierie", rank = 80, maximum = 150 },
    { id = 165, name = "Travail du cuir", rank = 90, maximum = 150 },
    { id = 197, name = "Couture", rank = 100, maximum = 150 },
    { id = 185, name = "Cuisine", rank = 110, maximum = 150 },
    { id = 129, name = "Secourisme", rank = 120, maximum = 150 },
}
local hasProfessions = true
GetProfessions = function()
    if hasProfessions then return 1, 2, nil, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 end
end
GetProfessionInfo = function(index)
    local skill = skills[index]
    return skill.name, nil, skill.rank, skill.maximum, nil, nil, skill.id, nil, 100
end
local spells = {
    [7620] = "Pêche", [7731] = "Pêche", [8613] = "Dépeçage", [2575] = "Minage",
    [2366] = "Herboristerie", [13262] = "Désenchantement", [2656] = "Fonte", [999] = "Other spell",
}
C_Spell = { GetSpellInfo = function(id) if spells[id] then return { name = spells[id] } end end }
C_SpellBook = { IsSpellKnown = function() return false end }
local book, craftBook
GetTradeSkillLine = function() return book and book.name end
GetNumTradeSkills = function() return book and 1 or 0 end
GetTradeSkillRecipeLink = function() return book and ("|Henchant:" .. book.spell .. "|h[Recipe]|h") end
GetTradeSkillInfo = function() return book and spells[book.spell], "optimal" end
GetCraftDisplaySkillLine = function() return craftBook and craftBook.name end
GetNumCrafts = function() return craftBook and 1 or 0 end
GetCraftRecipeLink = function() return craftBook and ("|Henchant:" .. craftBook.spell .. "|h[Recipe]|h") end
GetCraftInfo = function() return craftBook and spells[craftBook.spell], nil, "optimal" end

local mod, addon = test.reload(nil)
TSM_API = nil
assert(mod:GetActivityAuctionProvider() == "tsm_min_buyout")
assert(mod.activityAuctionProviderChecks.tsm_min_buyout:GetChecked())
mod.db.activityAuctionProvider = "invalid"
assert(mod:GetActivityAuctionProvider() == "tsm_min_buyout")
mod:SetActivityAuctionProvider("auctionator")
assert(mod.activityAuctionProviderChecks.auctionator:GetChecked()
    and not mod.activityAuctionProviderChecks.tsm_min_buyout:GetChecked())
assert(not mod.enabled and not mod.activitySession and not mod.sessionFrame)
assert(next(mod.db.autoStart) == nil, "Auto-start was enabled by default")
assert(not m_utilsActivityStart:IsEnabled() and not m_utilsActivityEnd:IsEnabled())
assert(m_utilsProfessionsActivityTab.text == "Activity session")
assert(not m_utilsProfessionsActivity:IsShown() and m_utilsProfessionsFishing:IsShown())
local controls = 0
for _, check in pairs(mod.activityAutoChecks) do assert(not check:GetChecked()); controls = controls + 1 end
assert(controls == 14)
assert(addon:EnableModule(mod))
assert(mod.db.sessionShowTotals and mod.db.sessionShowRates, "New sessions should show totals and rates")
assert(not mod.sessionFrame and mod.db.sessionScale == 1 and m_utilsActivityScale.value == 100)
m_utilsActivityScale:SetValue(1)
assert(mod.db.sessionScale == 0.5 and m_utilsActivityScaleText.text == "Session scale: 50%")
m_utilsActivityScale:SetValue(999)
assert(mod.db.sessionScale == 1.5 and m_utilsActivityScaleText.text == "Session scale: 150%")
m_utilsActivityScale:SetValue(100)
mod.db.sessionShowRates = false
assert(mod._eventFrame.events.TRADE_SKILL_LIST_UPDATE, "Forever recipe updates were not registered")
assert(not mod._eventFrame.events.TRADE_SKILL_UPDATE and not mod._eventFrame.events.CRAFT_UPDATE,
    "Unsupported profession events were registered")
assert(m_utilsActivityStart:IsEnabled() and not m_utilsActivityEnd:IsEnabled())
assert(not mod._eventFrame.events.COMBAT_LOG_EVENT_UNFILTERED, "Activity tracking requested restricted combat logs")
local function Auto(key)
    for name, check in pairs(mod.activityAutoChecks) do
        check:SetChecked(name == key)
        check.scripts.OnClick(check)
    end
end
local serial = 0
local function Cast(spell, event)
    mod.activityInput.scripts.OnKeyDown(mod.activityInput, "1")
    serial = serial + 1
    local guid = "Cast-" .. serial
    test.fire(event or "UNIT_SPELLCAST_START", "player", guid, spell)
    return guid
end
local function Link(id) return "|cffFFFFFF|Hitem:" .. id .. ":0|h[Item " .. id .. "]|h|r" end
local function Window(id, quantity, isFishing, source)
    slots, fishing = { { link = Link(id), quantity = quantity, source = source or "Creature-1" } }, isFishing == true
    test.fire("LOOT_READY")
    test.fire("LOOT_OPENED")
end
local function Own(id, quantity, created)
    local format = created and (quantity == 1 and LOOT_ITEM_CREATED_SELF or LOOT_ITEM_CREATED_SELF_MULTIPLE)
        or (quantity == 1 and LOOT_ITEM_SELF or LOOT_ITEM_SELF_MULTIPLE)
    test.fire("CHAT_MSG_LOOT", string.format(format, Link(id), quantity))
end
local function Close()
    test.fire("LOOT_CLOSED")
    slots, fishing = {}, false
end
Cast(7620, "UNIT_SPELLCAST_CHANNEL_START")
Window(1000, 2, true)
Own(1000, 2)
assert(not mod.activitySession, "Fishing started a session without opting in")
Close()
Window(1000, 2)
Own(1000, 2)
Own(1001, 1, true)
assert(not mod.activitySession, "Loot/crafting started a session with all checks off")
Close()

-- Looted gold is read from the client's localized self/group-split money
-- messages and kept in copper. Other money messages and manual pauses ignore it.
local historyBeforeGold = mod.db.activityHistory
local historyBeforeGoldCount = historyBeforeGold and #historyBeforeGold or 0
Auto(nil)
test.fire("CHAT_MSG_MONEY", "You loot " .. Money(0, 0, 50))
assert(not mod.activitySession, "A money message started a session with all auto-start choices off")
Auto("loot")
test.fire("CHAT_MSG_MONEY", "You loot " .. Money(0, 0, 50))
assert(not mod.activitySession, "Coin-only loot started an auto-start session")
Auto(nil)
m_utilsActivityStart.scripts.OnClick()
local goldSession = mod.activitySession
test.fire("CHAT_MSG_MONEY", "You loot " .. Money(1, 23, 45))
assert(goldSession.gold == 12345
    and mod.sessionGoldValue.text == mod:FormatProfessionMoney(12345),
    "Self-looted money was not stored in copper")
test.fire("CHAT_MSG_MONEY", "You loot " .. string.format(COPPER_AMOUNT, 7))
test.fire("CHAT_MSG_MONEY", "Your share of the loot is " .. string.format(SILVER_AMOUNT, 2) .. ".")
test.fire("CHAT_MSG_MONEY", "You loot " .. string.format(GOLD_AMOUNT, 2))
assert(goldSession.gold == 32552, "Single coin denominations were not counted")
GOLD_AMOUNT = "%d|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
SILVER_AMOUNT = "%d|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
COPPER_AMOUNT = "%d|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"
test.fire("CHAT_MSG_MONEY", "You loot " .. Money(0, 3, 4))
assert(goldSession.gold == 32856, "Texture-marked coin amounts were not counted")
GOLD_AMOUNT = "%d pièces d'or"
SILVER_AMOUNT = "%d pièces d'argent"
COPPER_AMOUNT = "%d pièces de cuivre"
YOU_LOOT_MONEY, LOOT_MONEY_SPLIT = "Vous récupérez %1$s", "Votre part du butin s'élève à %1$s."
test.fire("CHAT_MSG_MONEY", "Vous récupérez " .. Money(2, 3, 0))
test.fire("CHAT_MSG_MONEY", "Votre part du butin s'élève à " .. Money(0, 0, 9) .. ".")
assert(goldSession.gold == 53165, "Localized positional money formats were not parsed")
GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%d Gold", "%d Silver", "%d Copper"
YOU_LOOT_MONEY, LOOT_MONEY_SPLIT = "You loot %s", "Your share of the loot is %s."
local goldBeforeIgnored = goldSession.gold
for _, message in ipairs({
    "Someone loots " .. Money(0, 0, 50),
    "You receive money: " .. Money(0, 0, 50),
    "Your loot is " .. Money(0, 0, 50),
}) do test.fire("CHAT_MSG_MONEY", message) end
test.fire("CHAT_MSG_MONEY", secret)
test.fire("CHAT_MSG_MONEY", Money(0, 0, 50))
assert(goldSession.gold == goldBeforeIgnored, "Unrelated money messages counted as looted gold")
now = 110
m_utilsActivityPauseSession.scripts.OnClick()
test.fire("CHAT_MSG_MONEY", "You loot " .. Money(0, 0, 25))
assert(goldSession.paused and goldSession.gold == goldBeforeIgnored,
    "Money was counted or a manual pause resumed")
m_utilsActivityPauseSession.scripts.OnClick()
mod:EndActivitySession()
-- An idle auto-pause resumes on a money receipt, like other tracked activity.
now = 200
mod:StartActivitySession()
goldSession = mod.activitySession
now = 260
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(goldSession.autoPaused)
test.fire("CHAT_MSG_MONEY", "You loot " .. Money(0, 0, 10))
assert(not goldSession.paused and goldSession.gold == 10,
    "Money loot did not resume an idle-paused session")
mod:EndActivitySession()
if historyBeforeGold then
    for _ = 1, #historyBeforeGold - historyBeforeGoldCount do table.remove(historyBeforeGold, 1) end
else
    mod.db.activityHistory = nil
end
mod:RefreshActivityHistory()
now = 100

-- XP is read from UnitXP/UnitXPMax deltas, counts level rollover, contributes
-- to totals and hourly rates, ignores manual pauses, resumes auto-pauses, and
-- survives reload. An XP-only session is archived.
local historyBeforeXP = mod.db.activityHistory
local historyBeforeXPCount = historyBeforeXP and #historyBeforeXP or 0
local ratesBeforeXP = mod.db.sessionShowRates
Auto(nil)
xp, xpMax, level = 100, 1000, 10
mod:StartActivitySession()
local xpSession = mod.activitySession
assert(xpSession.xp == 0 and xpSession.lastXP == 100 and xpSession.lastXPMax == 1000
    and xpSession.lastXPLevel == 10, "XP baseline was not captured at session start")
mod.sessionRateToggle.scripts.OnClick()
assert(mod.db.sessionShowRates and mod.sessionXP.text == "XP: 0   XP/h: --",
    "Zero elapsed XP did not produce a valid total and rate")
now = 110
xp = 250
test.fire("PLAYER_XP_UPDATE", "player")
assert(xpSession.xp == 150 and mod.sessionRates.xp == "XP/h: 54000.0",
    "XP gain or its hourly rate was not tracked")
assert(mod.sessionXP.text == "XP: 150   XP/h: 54000.0",
    "XP total and hourly rate were not shown together")
mod.sessionXPHover.scripts.OnEnter(mod.sessionXPHover)
assert(GameTooltip.lines[1] == "Experience gained" and GameTooltip.lines[2] == "Total: 150 XP"
    and GameTooltip.lines[3] == "XP/h: 54000.0", "XP hover did not show the total and rate")
mod.sessionXPHover.scripts.OnLeave(mod.sessionXPHover)
test.fire("PLAYER_XP_UPDATE", "party1")
assert(xpSession.xp == 150, "Another player's XP update was counted")
-- A level-up counts the remainder of the old level plus the new level's XP.
-- If UnitLevel lags, the wrap flag prevents a later duplicate from double-counting.
xp, xpMax = 950, 1000
test.fire("PLAYER_XP_UPDATE", "player")
assert(xpSession.xp == 850)
xp, xpMax = 50, 1100
test.fire("PLAYER_XP_UPDATE", "player")
assert(xpSession.xp == 950 and xpSession.xpWrappedBeforeLevel)
local rolledXP = xpSession.xp
level = 11
test.fire("PLAYER_XP_UPDATE", "player")
assert(xpSession.xp == rolledXP and not xpSession.xpWrappedBeforeLevel,
    "A repeated XP update after a level-up double-counted the rollover")
-- New XP can also be higher than the previous value when the level rises.
xp, xpMax, level = 150, 1200, 12
test.fire("PLAYER_XP_UPDATE", "player")
assert(xpSession.xp == 2150, "A level-up with higher XP did not count the old-level remainder")
local levelUpXP = xpSession.xp
test.fire("PLAYER_XP_UPDATE", "player")
assert(xpSession.xp == levelUpXP, "A duplicate XP update after a level-up was counted")
test.fire("PLAYER_XP_UPDATE", "party1")
assert(xpSession.xp == levelUpXP, "Another player's level-up XP was counted")
-- Manual pauses ignore XP entirely; resuming rebases the XP baseline.
now = 110
mod:PauseActivitySession()
local manualXP = xpSession.xp
xp = 500
test.fire("PLAYER_XP_UPDATE", "player")
assert(xpSession.paused and not xpSession.autoPaused and xpSession.xp == manualXP,
    "XP was counted while manually paused")
mod:ResumeActivitySession()
xp = 550
test.fire("PLAYER_XP_UPDATE", "player")
assert(not xpSession.paused and xpSession.xp == manualXP + 50,
    "XP ignored during a manual pause was counted after resume")
-- Idle auto-pause resumes on an XP update without counting the idle gap.
now = 200
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(xpSession.autoPaused and mod:ActivityElapsed() == 70)
local autoXP, autoElapsed = xpSession.xp, mod:ActivityElapsed()
xp = 600
test.fire("PLAYER_XP_UPDATE", "player")
assert(not xpSession.paused and xpSession.xp == autoXP + 50,
    "XP did not resume an idle-paused session")
assert(mod:ActivityElapsed() == autoElapsed, "Idle time was counted when XP resumed the session")
-- The total survives reload, and resuming rebases past XP earned while offline.
now = 210
xp = 700
test.fire("PLAYER_LOGOUT")
assert(mod.db.activitySession.xp == 2250 and mod.activitySession.paused)
mod, addon = test.reload(m_utilsDB)
xpSession = mod.activitySession
assert(xpSession.xp == 2250 and xpSession.paused and not xpSession.autoPaused)
assert(mod.sessionXP.text == "XP: 2250   XP/h: 101250.0", "Reload lost the session XP")
now = 220
mod:ResumeActivitySession()
xp = 800
test.fire("PLAYER_XP_UPDATE", "player")
assert(mod.activitySession.xp == 2350, "XP after reload was not added to the restored total")
mod:EndActivitySession()
assert(mod.db.activityHistory[1].xp == 2350, "History lost the session XP")
if historyBeforeXP then
    for _ = 1, #historyBeforeXP - historyBeforeXPCount do table.remove(historyBeforeXP, 1) end
else
    mod.db.activityHistory = nil
end
mod:RefreshActivityHistory()
mod.db.sessionShowRates = ratesBeforeXP
mod:RefreshActivitySessionLayout()
now = 100

-- A level event before the XP bar resets must not sample the old value, while
-- the same event after the reset counts the old-level remainder exactly once.
local historyBeforeLevel = mod.db.activityHistory
local historyBeforeLevelCount = historyBeforeLevel and #historyBeforeLevel or 0
Auto(nil)
xp, xpMax, level = 900, 1000, 10
mod:StartActivitySession()
local levelSession = mod.activitySession
assert(levelSession.xp == 0 and levelSession.lastXP == 900)
level = 11
test.fire("PLAYER_LEVEL_UP")
assert(levelSession.xp == 0 and levelSession.lastXP == 900,
    "A pre-reset level event counted XP")
xp = 50
test.fire("PLAYER_LEVEL_UP")
assert(levelSession.xp == 150, "A post-reset level event did not count rollover XP")
local levelXP = levelSession.xp
test.fire("PLAYER_XP_UPDATE", "player")
assert(levelSession.xp == levelXP, "A duplicate XP update after a level event was counted")
test.fire("PLAYER_XP_UPDATE", "party1")
assert(levelSession.xp == levelXP, "Another player's XP update was counted")
mod:EndActivitySession()
if historyBeforeLevel then
    for _ = 1, #historyBeforeLevel - historyBeforeLevelCount do table.remove(historyBeforeLevel, 1) end
else
    mod.db.activityHistory = nil
end
mod:RefreshActivityHistory()
now = 100

-- A manual mixed session accepts every supported activity, not just checked
-- auto-start sources, and counts only the local player's received items.
m_utilsActivityStart.scripts.OnClick()
local session = mod.activitySession
assert(session and session.startedAt == 100 and session.total == 0)
assert(mod.sessionRates.skill == "Skill/h: --" and mod.sessionRates.items == "Items/h: --"
    and mod.sessionRates.vendor == "Vendor/h: --" and mod.sessionRates.auction == "AH est./h: --",
    "Zero elapsed time produced invalid hourly rates")
assert(mod.db.sessionShowTotals and not mod.db.sessionShowRates and not mod.sessionRateToggle.highlighted)
assert(mod.db.sessionAutoPause == true and mod.sessionAutoPauseToggle.highlighted
    and not mod.sessionAutoPauseIcon.desaturated and mod.sessionAutoPauseIcon.alpha == 1)
assert(#mod.sessionAutoPauseToggle.fonts == 0 and mod.sessionAutoPauseToggle:GetWidth() == 16,
    "Auto-pause toggle should be icon-only")
mod.sessionAutoPauseToggle.scripts.OnEnter(mod.sessionAutoPauseToggle)
assert(GameTooltip.lines[1] == "Toggle auto-pause/resume"
    and GameTooltip.lines[2]:find("ON", 1, true))
mod.sessionAutoPauseToggle.scripts.OnLeave(mod.sessionAutoPauseToggle)
assert(mod.sessionRateToggle.point[1] == "TOPRIGHT" and mod.sessionRateToggle:GetWidth() == 16)
assert(#mod.sessionRateToggle.fonts == 0, "Rate toggle should be icon-only")
assert(mod.sessionRateIcon.desaturated and mod.sessionRateIcon.alpha == 0.45)
mod.sessionRateToggle.scripts.OnEnter(mod.sessionRateToggle)
assert(GameTooltip.lines[1] == "Toggle hourly rates" and GameTooltip.shown)
assert(GameTooltip.lines[2] == "OFF")
mod.sessionRateToggle.scripts.OnClick()
assert(not mod.sessionRateIcon.desaturated and mod.sessionRateIcon.alpha == 1
    and GameTooltip.lines[2] == "ON",
    "Toggle state and hovered tooltip did not update immediately")
mod.sessionRateToggle.scripts.OnClick()
assert(mod.sessionRateIcon.desaturated and mod.sessionRateIcon.alpha == 0.45
    and GameTooltip.lines[2] == "OFF")
mod.sessionRateToggle.scripts.OnLeave(mod.sessionRateToggle)
assert(not GameTooltip.shown)
mod.sessionRateToggle.scripts.OnClick()
assert(mod.db.sessionShowRates and mod.sessionRateToggle.highlighted)
assert(not mod.sessionRateIcon.desaturated and mod.sessionRateIcon.alpha == 1)
assert(mod.sessionItemRate.text == "--" and mod.sessionVendorRate.text == "--"
    and mod.sessionAuctionRate.text == "--" and mod.sessionSkillRate.text == "--"
    and mod.sessionGoldRate.text == "--" and mod.sessionRates.gold == "Gold looted/h: --")
mod.sessionRateToggle.scripts.OnClick()
assert(not mod.db.sessionShowRates and mod.sessionItemCount.text == "0")
assert(#mod.sessionMinimizeToggle.fonts == 0 and not mod.db.sessionMinimized,
    "Minimize control should be icon-only and start expanded")
mod.sessionMinimizeToggle.scripts.OnEnter(mod.sessionMinimizeToggle)
assert(GameTooltip.lines[1] == "Minimize activity session")
mod.sessionMinimizeToggle.scripts.OnClick()
assert(mod.db.sessionMinimized and mod.sessionFrame:GetHeight() == 88)
assert(mod.sessionMinimizeToggle.point[2] == -9.8
    and mod.sessionRateToggle.point[2] < mod.sessionMinimizeToggle.point[2]
    and mod.sessionAutoPauseToggle.point[2] < mod.sessionRateToggle.point[2])
assert(mod.sessionTimer.point[3] == mod.sessionSkill.point[3]
    and mod.sessionTimer.text == "0:00", "Compact time and skill are not on the top row")
assert(mod.sessionSkill.point[1] == "TOPLEFT"
    and mod.sessionSkill.point[2] == 98
    and mod.sessionSkill.justify == "LEFT" and mod.sessionSkill:GetWidth() == 126,
    "Compact skill text was not moved left")
assert(mod.sessionSkillHover.point[2] == mod.sessionSkill.point[2]
    and mod.sessionSkillHover:GetWidth() == 126, "Skill hover area did not move with the text")
assert(not mod.sessionItemHeader:IsShown() and not mod.sessionVendorHeader:IsShown()
    and not mod.sessionAuctionHeader:IsShown(), "Minimized view retained column headers")
assert(not mod.sessionTitle:IsShown() and not mod.sessionScroll:IsShown()
    and not mod.sessionPauseButton:IsShown() and not mod.sessionEndButton:IsShown())
assert(mod.sessionItemHover:IsVisible() and mod.sessionSkillHover:IsVisible()
    and mod.sessionVendorHover:IsVisible() and mod.sessionAuctionHover:IsVisible())
assert(mod.sessionRateToggle:IsVisible() and mod.sessionAutoPauseToggle:IsVisible()
    and mod.sessionMinimizeToggle:IsVisible())
assert(GameTooltip.lines[1] == "Expand activity session")
assert(mod.sessionMinimizeIcon.textureID == "Interface\\Buttons\\UI-PlusButton-Up")
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not mod.sessionScroll:IsShown(), "A session refresh expanded the minimized list")
assert(not mod.sessionAuctionHeader:IsShown(), "An AH price refresh exposed a minimized header")
mod.sessionMinimizeToggle.scripts.OnClick()
assert(not mod.db.sessionMinimized and mod.sessionFrame:GetHeight() == 248.2)
assert(mod.sessionTitle:IsShown() and mod.sessionScroll:IsShown()
    and mod.sessionPauseButton:IsShown() and mod.sessionEndButton:IsShown())
assert(mod.sessionItemHeader:IsShown() and mod.sessionVendorHeader:IsShown()
    and mod.sessionAuctionHeader:IsShown() and mod.sessionTimer.text == "Elapsed: 0:00")
assert(mod.sessionItemCount.point[1] == "TOPLEFT" and mod.sessionTimer:GetWidth() == 120,
    "Expanding did not restore the full layout")
assert(mod.sessionSkill.point[1] == "TOPLEFT" and mod.sessionSkill.justify == "LEFT"
    and mod.sessionSkill:GetWidth() == 182 and mod.sessionSkillHover:GetWidth() == 182
    and mod.sessionSkill.point[2] == 128 and mod.sessionSkillHover.point[2] == 128,
    "Expanded skill text or hover position changed")
assert(mod.sessionMinimizeIcon.textureID == "Interface\\Buttons\\UI-MinusButton-Up")
mod.sessionMinimizeToggle.scripts.OnLeave(mod.sessionMinimizeToggle)
assert(not GameTooltip.shown)
assert(session.zone == "Elwynn Forest")
zone = "Westfall"
test.fire("ZONE_CHANGED_NEW_AREA")
assert(session.zone == "Westfall")
zone = ""
test.fire("PLAYER_ENTERING_WORLD")
assert(session.zone == "Westfall", "Unavailable zone data cleared the session zone")
zone = "Westfall"
mod.sessionFrame.scripts.OnDragStart()
mod.sessionFrame.centerX, mod.sessionFrame.centerY = 1150, 650
mod.sessionFrame.scripts.OnDragStop()
assert(mod.db.sessionPosition.x == 190 and mod.db.sessionPosition.y == 110)
assert(mod.sessionFrame.point[4] == 190 and mod.sessionFrame.point[5] == 110)
m_utilsActivityFontSize:SetValue(16)
assert(mod.db.sessionFontSize == 16 and mod.sessionTimer.textHeight == 16)
assert(mod.sessionRows[1].name.textHeight == 16)
assert(mod.sessionFrame:GetWidth() == 320 and mod.sessionFrame:GetHeight() == 248.2
    and mod.sessionFrame.scale == 1, "Font slider resized the session frame")
assert(mod.sessionScroll:GetWidth() == 282.2 and mod.sessionScroll:GetHeight() == 80.8)
assert(mod.db.sessionScale == 1 and m_utilsActivityScale.value == 100)
m_utilsActivityScale:SetValue(75)
assert(mod.db.sessionScale == 0.75 and mod.sessionFrame.scale == 0.75
    and math.abs(mod.sessionFrame.point[4] * 0.75 - 190) < 0.001
    and math.abs(mod.sessionFrame.point[5] * 0.75 - 110) < 0.001,
    "Scale slider moved the session or did not apply immediately")
mod.sessionFrame.scripts.OnDragStart()
mod.sessionFrame.centerX, mod.sessionFrame.centerY = 1170 / 0.75, 660 / 0.75
mod.sessionFrame.scripts.OnDragStop()
assert(math.abs(mod.db.sessionPosition.x - 210) < 0.001
    and math.abs(mod.db.sessionPosition.y - 120) < 0.001,
    "Dragging a scaled frame saved incorrect screen coordinates")
m_utilsActivityScale:SetValue(125)
assert(mod.sessionFrame.scale == 1.25
    and math.abs(mod.sessionFrame.point[4] * 1.25 - 210) < 0.001
    and math.abs(mod.sessionFrame.point[5] * 1.25 - 120) < 0.001,
    "Changing scale did not preserve the dragged position")
mod.sessionFrame.scripts.OnDragStart()
mod.sessionFrame.centerX, mod.sessionFrame.centerY = 1150 / 1.25, 650 / 1.25
mod.sessionFrame.scripts.OnDragStop()
m_utilsActivityScale:SetValue(75)
assert(not m_utilsActivityStart:IsEnabled() and m_utilsActivityEnd:IsEnabled())
assert(m_utilsActivitySessionFrame.fonts[1].text == "Activity session")
m_utilsActivityStart.scripts.OnClick()
assert(mod.activitySession == session, "Start reset an already running session")
Window(1000, 3)
test.fire("LOOT_SLOT_CLEARED", 1)
test.fire("CHAT_MSG_LOOT", "Someone receives loot: " .. Link(1000) .. "x3.")
assert(session.total == 0, "A party member's cleared loot slot was counted")
Own(1000, 3)
assert(session.total == 3 and session.byID[1000].quantity == 3)
Close()
Cast(2366)
Window(1002, 2, false, "GameObject-1")
Own(1002, 2)
assert(session.total == 5 and mod.activitySession == session)
Close()
Own(1001, 2, true)
assert(session.total == 7 and session.byID[1001].quantity == 2)
assert(mod.sessionRows[3].name.textHeight == 16, "New item rows ignored the selected font size")
assert(mod.sessionVendorValue.text == mod:FormatProfessionMoney(330))
assert(mod.sessionAuctionValue.text == mod:FormatProfessionMoney(3300))
for _, text in ipairs({
    string.format(LOOT_ITEM_PUSHED_SELF, Link(1001)), -- vendor / mail / trade / quest grants
    string.format(LOOT_ITEM_PUSHED_SELF_MULTIPLE, Link(1001), 5),
    string.format(LOOT_ITEM_SELF, Link(1001)), -- receipt without a loot window
}) do test.fire("CHAT_MSG_LOOT", text) end
test.fire("BAG_UPDATE_DELAYED")
test.fire("CHAT_MSG_LOOT", secret)
assert(session.total == 7, "Non-loot transfers or restricted messages counted as activity output")
skills[1].rank, skills[3].rank = 16, 32
test.fire("SKILL_LINES_CHANGED")
assert(session.startSkills[356] == 10 and session.startSkills[186] == 30)
mod.sessionSkillHover.scripts.OnEnter(mod.sessionSkillHover)
local text = table.concat(GameTooltip.lines, "\n")
assert(text:find("Pêche: 16/75 (+6)", 1, true) and text:find("Minage: 32/75 (+2)", 1, true),
    "Combined-session profession gains were not retained")
mod.sessionSkillHover.scripts.OnLeave(mod.sessionSkillHover)
assert(not GameTooltip.shown)
now = 225
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(session.autoPaused and mod.sessionTimer.text == "Auto-paused: 1:00")
assert(mod.sessionRates.skill == "Skill/h: 480.0", "Skill/hour did not combine profession gains")
assert(mod.sessionRates.items == "Items/h: 420.0", "Items/hour did not count stack quantities")
assert(mod.sessionRates.vendor == "Vendor/h: " .. mod:FormatProfessionMoney(330 * 60))
assert(mod.sessionRates.auction == "AH est./h: " .. mod:FormatProfessionMoney(3300 * 60))
mod.sessionRateToggle.scripts.OnClick()
assert(mod.sessionItemRate.text == "420.0/h" and mod.sessionSkillRate.text == "480.0/h")
assert(mod.sessionVendorRate.text == mod:FormatProfessionMoney(330 * 60) .. "/h"
    and mod.sessionAuctionRate.text == mod:FormatProfessionMoney(3300 * 60) .. "/h")
assert(mod.sessionItemHeader.text == "Items" and mod.sessionVendorHeader.text == "Vendor"
    and mod.sessionAuctionHeader.text == "AH est.")
assert(session.total == 7 and mod.sessionRows[1].quantity.text == "3",
    "Hourly display changed session totals or item rows")
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(mod.sessionItemRate.text == "420.0/h", "Paused hourly display changed after an update")
mod.sessionRateToggle.scripts.OnClick()
assert(mod.sessionItemCount.text == "7" and mod.sessionSkill.text == "Minage: 32/75 (+2)")
assert(mod.sessionVendorValue.text == mod:FormatProfessionMoney(330)
    and mod.sessionAuctionValue.text == mod:FormatProfessionMoney(3300))
assert(mod.sessionItemHeader.text == "Items" and mod.sessionVendorHeader.text == "Vendor"
    and mod.sessionAuctionHeader.text == "AH est.")
GameTooltip:SetOwner(mod.sessionRows[1], "ANCHOR_RIGHT")
GameTooltip:Show()
mod.sessionMinimizeToggle.scripts.OnClick()
assert(not GameTooltip.shown, "Minimizing left a hidden item's tooltip visible")
mod.sessionRateToggle.scripts.OnClick()
assert(mod.sessionItemRate.text == "420.0/h" and not mod.sessionScroll:IsShown(),
    "Hourly display did not work while minimized")
mod.sessionRateToggle.scripts.OnClick()
mod.sessionMinimizeToggle.scripts.OnClick()
for _, hover in ipairs({ mod.sessionSkillHover, mod.sessionItemHover, mod.sessionVendorHover, mod.sessionAuctionHover, mod.sessionGoldHover }) do
    hover.scripts.OnEnter(hover)
    assert(GameTooltip:IsOwned(hover) and GameTooltip.shown)
    assert(GameTooltip.lines[#GameTooltip.lines] == mod.sessionRates[hover.rateKind],
        "Hover did not show the corresponding hourly rate")
    hover.scripts.OnLeave(hover)
    assert(not GameTooltip.shown)
end
mod.sessionItemHover.scripts.OnEnter(mod.sessionItemHover)
m_utilsActivityEndSession.scripts.OnClick()
assert(not mod.activitySession and not mod.sessionFrame:IsShown())
assert(not GameTooltip.shown, "Ending a session left its rate tooltip visible")

-- Ordinary-loot auto-start must not also mean profession-loot auto-start.
Auto("loot")
Cast(2575)
Window(1002, 1, false, "GameObject-Ore")
Own(1002, 1)
assert(not mod.activitySession, "Ordinary-loot auto-start included Mining")
Close()
Cast(7731, "UNIT_SPELLCAST_CHANNEL_START")
Window(1000, 1, true)
Own(1000, 1)
assert(not mod.activitySession, "Ordinary-loot auto-start included Fishing")
Close()
Cast(8613)
Window(1000, 1, false, "GameObject-Chest")
Own(1000, 1)
assert(mod.activitySession and mod.activitySession.total == 1, "A chest was mistaken for recent Skinning")
Close()
m_utilsActivityEnd.scripts.OnClick()
hasProfessions, combat = false, true
Window(1000, 2)
assert(not mod.activitySession, "Opening loot without receiving it started a session")
test.fire("LOOT_SLOT_CLEARED", 1)
Own(1000, 2) -- receipt can follow slot-cleared, even in combat
assert(mod.activitySession.total == 2 and not next(mod.activitySession.skills))
assert(mod.sessionSkill.text == "")
m_utilsActivityEnd.scripts.OnClick()
Own(1000, 2)
test.fire("LOOT_OPENED")
assert(not mod.activitySession, "Ending a session restarted from the same loot window")
slots[2] = { link = Link(1001), quantity = 1, source = "Creature-1" }
test.fire("LOOT_READY")
Own(1001, 1)
assert(not mod.activitySession, "Late item data restarted an ended loot window")
Close()
combat, hasProfessions = false, true
now = 230
Window(1000, 1)
Close()
Own(1000, 1) -- normal client receipt order can follow LOOT_CLOSED
assert(mod.activitySession.total == 1)
m_utilsActivityEnd.scripts.OnClick()
now = 240
Own(1000, 1)
assert(not mod.activitySession, "An expired loot source was reused")

-- All gathering/crafting choices work independently; recipe IDs are learned
-- from the actual Classic/Forever profession windows, not inferred from bags.
local recipeByKind = {}
for _, kind in ipairs(mod.activityKinds) do
    if kind.crafting then
        local skill = mod:GetActivitySkills()[kind.skillLine]
        local spell = 60000 + kind.skillLine
        spells[spell] = "Recipe " .. kind.key
        recipeByKind[kind.key] = spell
        if kind.key == "enchanting" then
            craftBook = { name = skill.name, spell = spell }
            test.fire("CRAFT_SHOW")
            craftBook = nil
        else
            book = { name = kind.key == "mining" and "Fonte" or skill.name, spell = spell }
            test.fire("TRADE_SKILL_SHOW")
            book = nil
        end
        assert(mod.activityRecipes[spell] == kind.key)
    end
end
for _, kind in ipairs(mod.activityKinds) do
    if kind.key ~= "loot" then
        Auto(kind.key)
        local spell = kind.spell or recipeByKind[kind.key]
        test.fire("UNIT_SPELLCAST_START", "party1", "Other-player", spell)
        assert(not mod.activitySession, "Another player's cast started tracking")
        local guid = Cast(spell, kind.key == "fishing" and "UNIT_SPELLCAST_CHANNEL_START" or nil)
        assert(mod.activitySession and mod.activitySession.lastSkill == kind.skillLine, kind.key .. " did not auto-start")
        m_utilsActivityEnd.scripts.OnClick()
        test.fire("UNIT_SPELLCAST_START", "player", guid, spell)
        test.fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, spell)
        Own(1001, 1, true)
        assert(not mod.activitySession, "An ended session restarted from an existing " .. kind.key .. " cast")
    end
end
Auto("alchemy")
local spell = recipeByKind.alchemy
spells[90000] = spells[spell] -- using a potion can have the same name as its recipe
Cast(90000)
assert(not mod.activitySession, "Using a potion was mistaken for crafting it")
local guid = Cast(spell)
Own(1001, 3, true)
assert(mod.activitySession.total == 3)
test.fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, spell)
assert(mod.activitySession.total == 3, "A craft was counted by both receipt and spell-success events")
m_utilsActivityEnd.scripts.OnClick()
Cast(spell) -- next item in a crafting batch is a genuinely new activity
assert(mod.activitySession and mod.activitySession.total == 0)
m_utilsActivityEnd.scripts.OnClick()
Auto("mining")
Cast(recipeByKind.mining) -- smelting uses the Mining checkbox too
assert(mod.activitySession)
m_utilsActivityEnd.scripts.OnClick()

-- Localized positional formats work; client message order does not duplicate
-- items when loot snapshots are repeated.
Auto(nil)
m_utilsActivityStart.scripts.OnClick()
Window(1002, 4)
test.fire("LOOT_READY")
LOOT_ITEM_SELF_MULTIPLE = "Vous recevez (butin): %1$s x%2$d!"
test.fire("CHAT_MSG_LOOT", "Vous recevez (butin): " .. Link(1002) .. " x4!")
assert(mod.activitySession.total == 4)
test.fire("LOOT_SLOT_CLEARED", 1)
test.fire("LOOT_OPENED")
assert(mod.activitySession.total == 4)
slots[2] = { link = Link(1001), quantity = 1, source = "Creature-1" }
test.fire("LOOT_READY")
m_utilsActivityEnd.scripts.OnClick()
test.fire("CHAT_MSG_LOOT", "Someone receives loot: " .. Link(1001) .. ".")
m_utilsActivityStart.scripts.OnClick()
Own(1001, 1)
assert(mod.activitySession.total == 1, "Manual Start could not resume collecting from an open window")
Close()
m_utilsActivityEnd.scripts.OnClick()
-- Pauses freeze time, receipts and skills, and only a new matching activity
-- resumes automatically (independently of the auto-start checkboxes).
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
Auto(nil)
now = 1000
m_utilsActivityStart.scripts.OnClick()
local pauseCast = Cast(7620, "UNIT_SPELLCAST_CHANNEL_START")
Window(1000, 2, true)
Own(1000, 2)
Close()
session = mod.activitySession
test.fire("CHAT_MSG_MONEY", "You loot " .. Money(0, 5, 5))
assert(session.gold == 505 and mod.sessionGoldValue.text == mod:FormatProfessionMoney(505))
skills[1].rank = skills[1].rank + 1
now = 1010
m_utilsActivityPauseSession.scripts.OnClick()
assert(session.paused and mod:ActivityElapsed() == 10 and mod.sessionTimer.text == "Paused: 0:10")
local pausedSkillRate, pausedItemRate = mod.sessionRates.skill, mod.sessionRates.items
local pausedVendorRate, pausedAuctionRate = mod.sessionRates.vendor, mod.sessionRates.auction
local pausedGoldRate = mod.sessionRates.gold
assert(pausedGoldRate == "Gold looted/h: " .. mod:FormatProfessionMoney(505 * 360))
assert(mod.sessionGoldRate.text == mod:FormatProfessionMoney(505 * 360) .. "/h")
mod.sessionGoldHover.scripts.OnEnter(mod.sessionGoldHover)
assert(GameTooltip.lines[1] == "Gold looted"
    and GameTooltip.lines[2] == "Total: " .. mod:FormatProfessionMoney(505)
    and GameTooltip.lines[3] == pausedGoldRate)
mod.sessionGoldHover.scripts.OnLeave(mod.sessionGoldHover)
zone = "Duskwood"
test.fire("ZONE_CHANGED_NEW_AREA")
assert(session.zone == "Westfall", "Paused session zone was changed")
assert(m_utilsActivityPause.text == "Resume session" and m_utilsActivityPauseSession.text == "Resume")
assert(not m_utilsActivityStart:IsEnabled() and m_utilsActivityEnd:IsEnabled())
now = 1100
test.fire("UNIT_SPELLCAST_SUCCEEDED", "player", pauseCast, 7620)
assert(session.paused, "The cast paused mid-activity resumed itself")
Cast(8613)
Window(1002, 1, false, "Creature-Skin")
Own(1002, 1)
Close()
Own(1001, 1, true)
skills[1].rank = skills[1].rank + 3
test.fire("SKILL_LINES_CHANGED")
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(session.paused and session.total == 2 and mod:ActivityElapsed() == 10)
assert(mod.sessionRates.skill == pausedSkillRate and mod.sessionRates.items == pausedItemRate
    and mod.sessionRates.vendor == pausedVendorRate and mod.sessionRates.auction == pausedAuctionRate
    and mod.sessionRates.gold == pausedGoldRate,
    "Paused time or ignored receipts changed hourly rates")
assert(session.skills[356].rank == skills[1].rank - 3, "Paused skill gains were tracked")
Cast(7731, "UNIT_SPELLCAST_CHANNEL_START")
assert(not session.paused and mod.activitySession == session, "Matching Fishing did not resume with auto-start off")
assert(session.zone == "Duskwood", "Resume did not refresh the session zone")
assert(mod:ActivityElapsed() == 10 and session.skills[356].rank - session.startSkills[356] == 1)
Window(1000, 1, true)
Own(1000, 1)
Close()
assert(session.total == 3)
now = 1105
m_utilsActivityPause.scripts.OnClick()
assert(session.paused and mod:ActivityElapsed() == 15)
Window(1002, 1)
Own(1002, 1)
assert(session.paused and session.total == 3)
now = 1200
m_utilsActivityPause.scripts.OnClick()
assert(not session.paused and mod:ActivityElapsed() == 15)
Own(1002, 1)
assert(session.total == 3, "An item received while paused was counted after manual resume")
Close()

-- Logout snapshots contain no uptime-based timer or duplicate item index;
-- loading with a different GetTime restores the same totals, paused.
session.trunks["Item-Persisted"] = { replaced = true }
session.seenTrunks["Item-Persisted"] = true
now = 1205
mod.sessionRateToggle.scripts.OnClick()
assert(mod.db.sessionShowRates)
mod.sessionMinimizeToggle.scripts.OnClick()
assert(mod.db.sessionMinimized)
test.fire("PLAYER_LOGOUT")
assert(session.paused and mod.db.activitySession.elapsed == 20)
assert(mod.db.activitySession.gold == 505, "Logout lost the looted gold")
assert(not mod.db.activitySession.startedAt and not mod.db.activitySession.byID)
local persisted = m_utilsDB
zone = "Redridge Mountains"
now = 5
mod, addon = test.reload(persisted)
session = mod.activitySession
assert(session and session.paused and session.total == 3 and mod:ActivityElapsed() == 20)
assert(session.zone == "Duskwood", "Reload lost the saved session zone")
assert(math.abs(mod.sessionFrame.point[4] * 0.75 - 190) < 0.001
    and math.abs(mod.sessionFrame.point[5] * 0.75 - 110) < 0.001,
    "Reload lost the frame position")
assert(session.byID[1000] == session.items[1] and session.byID[1000].quantity == 3)
assert(session.gold == 505 and mod.sessionGoldValue.text == mod:FormatProfessionMoney(505),
    "Reload lost the looted gold")
assert(session.trunks["Item-Persisted"].replaced and session.seenTrunks["Item-Persisted"])
assert(mod.sessionFrame:IsShown() and mod.sessionRows[1].quantity.text == "3")
assert(mod.db.sessionShowRates and mod.sessionRateToggle.highlighted
    and mod.sessionItemRate.text == "540.0/h", "Reload lost hourly display mode")
assert(mod.db.sessionMinimized and mod.sessionFrame:GetHeight() == 106
    and not mod.sessionScroll:IsShown(), "Reload lost minimized mode")
mod.sessionMinimizeToggle.scripts.OnClick()
mod.sessionRateToggle.scripts.OnClick()
assert(mod.sessionItemCount.text == "3")
assert(mod.sessionRates.items == "Items/h: 540.0", "Restored rates counted offline time")
assert(session.skills[356].rank - session.startSkills[356] == 1)
now = 500
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(session.paused and mod:ActivityElapsed() == 20, "Offline time was counted")
Cast(8613)
assert(session.paused, "Different activity resumed the saved session")
Cast(7620, "UNIT_SPELLCAST_CHANNEL_START")
assert(not session.paused and mod:ActivityElapsed() == 20)
assert(session.zone == "Redridge Mountains", "Restored session did not refresh its zone on resume")
Window(1000, 1, true)
Own(1000, 1)
Close()
assert(session.byID[1000] == session.items[1] and session.total == 4 and #session.items == 1)
now = 505
assert(mod:ActivityElapsed() == 25)
test.fire("PLAYER_LOGOUT")
mod, addon = test.reload(m_utilsDB)
assert(mod.activitySession.paused and mod:ActivityElapsed() == 25)
m_utilsActivityPause.scripts.OnClick()
assert(not mod.activitySession.paused, "Restored session could not be resumed manually")
m_utilsActivityEnd.scripts.OnClick()
assert(not mod.db.activitySession)
test.fire("PLAYER_LOGOUT")
mod, addon = test.reload(m_utilsDB)
assert(not mod.activitySession, "End failed to clear the persisted session")
assert(mod.db.sessionPosition.x == 190 and mod.db.sessionPosition.y == 110,
    "Ending the session cleared the frame position")
Auto("skinning")
assert(addon:DisableModule(mod))
Cast(8613)
assert(not mod.activitySession and not m_utilsActivityStart:IsEnabled())
local db = m_utilsDB
mod, addon = test.reload(db)
assert(mod.db.autoStart.skinning == true and mod.activityAutoChecks.skinning:GetChecked())
assert(mod.db.sessionFontSize == 16 and m_utilsActivityFontSize.value == 16,
    "Reload lost the session font size")
assert(mod.db.sessionScale == 0.75 and m_utilsActivityScale.value == 75,
    "Reload lost the session scale")
assert(not mod.activitySession, "Reload retained a session")
assert(addon:EnableModule(mod))
Cast(8613)
assert(mod.activitySession and mod.activitySession.total == 0)
mod:EndActivitySession()

-- Input, loot and profession activity keep sessions alive. Unrelated game
-- events do not; late updates still stop elapsed time at the exact deadline.
Auto(nil)
now = 2000
mod:StartActivitySession()
session = mod.activitySession
Own(1001, 1, true)
now = 2059
test.fire("UNIT_SPELLCAST_START", "player", "Unrelated-spell", 999)
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not session.paused and mod:ActivityElapsed() == 59)
now = 2060
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(session.autoPaused and session.paused and mod:ActivityElapsed() == 60)
assert(mod.activityStatus.text:find("auto-paused", 1, true))
now = 2200
test.fire("UNIT_SPELLCAST_START", "player", "Unrelated-spell-again", 999)
test.fire("UNIT_SPELLCAST_START", "party1", "Other-idle", 7620)
test.fire("CHAT_MSG_LOOT", "Someone receives loot: " .. Link(1000) .. ".")
Own(1000, 1) -- no owned loot window
test.fire("BAG_UPDATE_DELAYED")
assert(session.autoPaused and mod:ActivityElapsed() == 60 and session.total == 1)
assert(mod.activityInput.keyboardEnabled and mod.activityInput.propagateKeyboard,
    "Keyboard observation would swallow gameplay input")
mod.activityInput.scripts.OnKeyDown(mod.activityInput, "W")
assert(not session.paused and mod.activitySession == session and session.total == 1)
m_utilsActivityPauseSession.scripts.OnClick()
assert(not session.paused, "A Resume click immediately re-paused the input-resumed session")
Window(1000, 1)
Own(1000, 1)
Close()
assert(session.total == 2)
assert(mod:ActivityElapsed() == 60 and session.kind == "loot")
now = 2230
test.fire("GLOBAL_MOUSE_DOWN", "RightButton")
assert(session.lastActivityAt == 2230)
now = 2289
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not session.paused and mod:ActivityElapsed() == 149)
now = 2400
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(session.autoPaused and mod:ActivityElapsed() == 150)
-- Mouse presses resume without any profession/loot event or auto-start setting.
test.fire("GLOBAL_MOUSE_DOWN", "MiddleButton")
assert(not session.paused and mod:ActivityElapsed() == 150)
Cast(8613)
assert(not session.paused and session.kind == "skinning" and mod:ActivityElapsed() == 150)
Window(1002, 1, false, "Creature-IdleSkin")
Own(1002, 1)
Close()
assert(session.total == 3)
now = 2410
mod:PauseActivitySession()
assert(session.paused and not session.autoPaused and mod:ActivityElapsed() == 160)
now = 2600
mod.activityInput.scripts.OnKeyDown(mod.activityInput, "SPACE")
test.fire("GLOBAL_MOUSE_DOWN", "Button4")
assert(session.paused and not session.autoPaused, "Input undid a manual pause")
Cast(7620, "UNIT_SPELLCAST_CHANNEL_START")
assert(session.paused, "Unrelated activity resumed a manual pause")
Cast(8613)
assert(not session.paused and mod:ActivityElapsed() == 160)
-- An input arriving after the deadline excludes the idle gap even without a tick.
now = 2800
mod.activityInput.scripts.OnKeyDown(mod.activityInput, "ESCAPE")
Window(1000, 2)
Own(1000, 2)
Close()
assert(not session.paused and session.total == 5 and mod:ActivityElapsed() == 220)
now = 2900
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(session.autoPaused and mod:ActivityElapsed() == 280)
Own(1001, 1, true)
assert(not session.paused and session.total == 6 and mod:ActivityElapsed() == 280)
-- Reload deliberately restores a manual-style pause, never idle auto-resume.
now = 3000
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(session.autoPaused and mod:ActivityElapsed() == 340)
local idleDB = m_utilsDB
test.fire("PLAYER_LOGOUT")
assert(not idleDB.modules.m_professions.activitySession.autoPaused
    and not idleDB.modules.m_professions.activitySession.lastActivityAt)
now = 1
mod, addon = test.reload(idleDB)
assert(mod.activitySession.paused and not mod.activitySession.autoPaused)
mod.activityInput.scripts.OnKeyDown(mod.activityInput, "W")
test.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
assert(mod.activitySession.paused, "Input resumed a session restored paused after reload")
Cast(7620, "UNIT_SPELLCAST_CHANNEL_START")
assert(mod.activitySession.paused, "Reloaded idle session resumed on an unrelated activity")
mod:EndActivitySession()
assert(mod.db.activityHistory[1].elapsed == 340 and mod.db.activityHistory[1].total == 6)
-- Crafting and loot extend the idle deadline without any keyboard/mouse event,
-- and the next tracked activity resumes an auto-pause with auto-start off.
Auto(nil)
now = 4000
mod:StartActivitySession()
session = mod.activitySession
book = { name = skills[5].name, spell = recipeByKind.alchemy }
test.fire("TRADE_SKILL_SHOW")
book = nil
now = 4050
test.fire("UNIT_SPELLCAST_START", "player", "Idle-crafting", recipeByKind.alchemy)
assert(session.lastActivityAt == 4050)
now = 4100
Own(1001, 1, true)
assert(session.lastActivityAt == 4100 and session.total == 1)
now = 4159
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not session.paused and mod:ActivityElapsed() == 159)
now = 4160
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(session.autoPaused and mod:ActivityElapsed() == 160)
now = 4300
Window(1000, 1)
Own(1000, 1)
Close()
assert(not session.paused and session.total == 2 and mod:ActivityElapsed() == 160)
now = 4500
test.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Idle-fishing", 7620)
assert(not session.paused and session.kind == "fishing" and mod:ActivityElapsed() == 220)
now = 4510
test.fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
assert(session.lastActivityAt == 4510, "Standalone modifier presses were ignored")
now = 4520
test.fire("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
assert(session.lastActivityAt == 4510, "Modifier release counted as a press")
now = 4530
test.fire("GLOBAL_MOUSE_DOWN", "Button5")
assert(session.lastActivityAt == 4530, "Side mouse button presses were ignored")
mod:EndActivitySession()
-- Both icon preferences survive new sessions and reloads. Changing the idle
-- policy preserves elapsed time and never resumes a manual pause.
now = 5000
mod:StartActivitySession()
session = mod.activitySession
now = 5050
mod.sessionAutoPauseToggle.scripts.OnEnter(mod.sessionAutoPauseToggle)
mod.sessionAutoPauseToggle.scripts.OnClick()
assert(mod.db.sessionAutoPause == false and not mod.sessionAutoPauseToggle.highlighted)
assert(mod.sessionAutoPauseIcon.desaturated and mod.sessionAutoPauseIcon.alpha == 0.45)
assert(GameTooltip.lines[2] == "OFF — inactivity pause/resume disabled")
mod.sessionAutoPauseToggle.scripts.OnLeave(mod.sessionAutoPauseToggle)
assert(mod:ActivityElapsed() == 50)
now = 5300
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not session.paused and mod:ActivityElapsed() == 300, "Disabled auto-pause capped elapsed time")
mod:EndActivitySession()
now = 5400
mod:StartActivitySession()
session = mod.activitySession
assert(mod.db.sessionAutoPause == false, "A new activity session reset the idle preference")
now = 5480
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not session.paused and mod:ActivityElapsed() == 80)
mod.sessionRateToggle.scripts.OnClick()
assert(mod.db.sessionShowRates == true)
mod:EndActivitySession()
now = 5500
mod:StartActivitySession()
session = mod.activitySession
assert(mod.db.sessionShowRates == true, "A new activity session reset hourly display")
now = 5580
mod.sessionAutoPauseToggle.scripts.OnClick()
assert(mod.db.sessionAutoPause == true and mod:ActivityElapsed() == 80)
now = 5639
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not session.paused and mod:ActivityElapsed() == 139)
now = 5640
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(session.autoPaused and mod:ActivityElapsed() == 140)
mod.sessionAutoPauseToggle.scripts.OnClick()
assert(not session.paused and mod.db.sessionAutoPause == false and mod:ActivityElapsed() == 140,
    "Disabling auto-pause did not resume an idle-paused session")
now = 5650
mod:PauseActivitySession()
assert(session.paused and not session.autoPaused and mod:ActivityElapsed() == 150)
mod.sessionAutoPauseToggle.scripts.OnClick()
assert(session.paused and mod.db.sessionAutoPause == true, "Enabling auto-pause undid a manual pause")
mod.sessionAutoPauseToggle.scripts.OnClick()
assert(session.paused and mod.db.sessionAutoPause == false, "Disabling auto-pause undid a manual pause")
local toggleDB = m_utilsDB
mod, addon = test.reload(toggleDB)
session = mod.activitySession
assert(mod.db.sessionAutoPause == false and mod.db.sessionShowRates == true)
assert(not mod.sessionAutoPauseToggle.highlighted and mod.sessionRateToggle.highlighted,
    "Reload did not restore the icon states")
assert(session.paused and not session.autoPaused)
mod:ResumeActivitySession()
now = 5750
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not session.paused and mod:ActivityElapsed() == 250)
mod:EndActivitySession()
assert(addon:DisableModule(mod))
assert(not mod.activityInput:IsShown(), "Disabled module retained its keyboard listener")
test.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
mod.activityInput.scripts.OnKeyDown(mod.activityInput, "W")
assert(not mod.activitySession, "Input created a session while disabled")
mod, addon = test.reload(nil)
mod:SetActivityAuctionProvider("auctionator")
assert(not mod.enabled and next(mod.db.autoStart) == nil, "Auto-start choices leaked between characters")
assert(not mod.db.sessionHourlyRates, "Hourly display choice leaked between characters")
assert(not mod.db.sessionMinimized, "Minimized mode leaked between characters")
assert(addon:EnableModule(mod))
assert(mod.db.sessionAutoPause == true and mod.db.sessionShowTotals == true and mod.db.sessionShowRates == true,
    "New characters did not get auto-pause, totals, and hourly rates")
mod.db.sessionShowRates = false

-- Independent summaries and controls work in all combinations and layouts.
mod.db.sessionAutoPause = false
now = 6000
mod:StartActivitySession()
session = mod.activitySession
assert(mod.sessionItemCount.text == "0" and mod.sessionRates.items == "Items/h: --")
assert(mod.sessionGoldValue:IsShown(), "Expanded totals hid the looted gold row")
mod.sessionRateToggle.scripts.OnClick()
assert(mod.db.sessionShowTotals and mod.db.sessionShowRates and mod.sessionFrame:GetHeight() == 266.2)
assert(mod.sessionItemCount:IsShown() and mod.sessionItemRate:IsShown()
    and mod.sessionItemRate.text == "--" and mod.sessionSkillRate.text == "--")
assert(mod.sessionGoldValue:IsShown() and mod.sessionGoldRate:IsShown()
    and mod.sessionGoldRate.text == "--" and mod.sessionRates.gold == "Gold looted/h: --")
assert(mod.sessionItemLabel.point[2] == 9.8 and mod.sessionVendorLabel.point[2] == 84
    and mod.sessionAuctionLabel.point[2] == 158 and mod.sessionGoldLabel.point[2] == 232)
assert(mod.sessionItemHeader.point[3] == -135 and mod.sessionVendorHeader.point[3] == -135
    and mod.sessionAuctionHeader.point[3] == -135
    and math.abs(mod.sessionScroll.point[3] + 150.4) < 0.001,
    "Totals and rates did not move headers and rows down for the XP summary")
assert(mod.sessionXP:IsShown() and mod.sessionXPHover:IsVisible() and mod.sessionXP.point[3] == -99,
    "Totals and rates did not place the XP summary")
assert(mod.sessionGoldValue.point[2] == mod.sessionGoldRate.point[2]
    and mod.sessionGoldRate.point[3] < mod.sessionGoldValue.point[3])
assert(mod.sessionSummaryBackground:IsShown() and mod.sessionSummaryBackground:GetHeight() == 76)
mod.sessionTotalToggle.scripts.OnClick()
assert(not mod.db.sessionShowTotals and mod.db.sessionShowRates
    and mod.sessionFrame:GetHeight() == 248.2 and mod.sessionItemCount.text == "--")
assert(mod.sessionItemHeader.point[3] == -117 and math.abs(mod.sessionScroll.point[3] + 132.4) < 0.001
    and mod.sessionXP.point[3] == -81, "Rates-only mode did not reserve one XP summary row")
assert(mod.sessionGoldValue:IsShown() and not mod.sessionGoldRate:IsShown()
    and mod.sessionGoldValue.text == "--", "Expanded rates-only mode lost the gold rate")
mod.sessionRateToggle.scripts.OnClick()
assert(not mod.sessionSkill:IsShown() and not mod.sessionItemCount:IsShown()
    and not mod.sessionItemHover:IsVisible() and mod.sessionTimer:IsVisible())
assert(not mod.sessionSummaryBackground:IsShown())
assert(mod.sessionScroll:IsShown() and mod.sessionItemHeaderButton:IsShown())
mod.sessionMinimizeToggle.scripts.OnClick()
assert(mod.sessionFrame:GetHeight() == 34 and mod.sessionTimer:IsVisible())
assert(not mod.sessionGoldValue:IsShown(), "Minimized rates-only mode kept the looted gold row")
mod.sessionTotalToggle.scripts.OnClick()
assert(mod.sessionFrame:GetHeight() == 88 and mod.sessionItemCount:IsShown())
assert(mod.sessionGoldValue:IsShown(), "Minimized totals hid the looted gold row")
mod.sessionRateToggle.scripts.OnClick()
assert(mod.sessionFrame:GetHeight() == 106 and mod.sessionItemRate:IsShown())
assert(mod.sessionGoldValue:IsShown(), "Minimized totals plus rates hid the looted gold row")
assert(mod.sessionSkill.point[2] + mod.sessionSkill:GetWidth() <= mod.sessionSkillRate.point[2]
    and mod.sessionSkillRate.point[2] + mod.sessionSkillRate:GetWidth() < 228,
    "Minimized skill rate overlaps the skill or controls")
mod.sessionTotalToggle.scripts.OnClick()
assert(mod.sessionFrame:GetHeight() == 88 and mod.sessionItemCount:IsShown())
assert(mod.sessionGoldValue:IsShown() and not mod.sessionGoldRate:IsShown(),
    "Minimized rates-only mode lost the gold rate")
mod.sessionTotalToggle.scripts.OnClick()
mod.sessionRateToggle.scripts.OnClick()
mod.sessionMinimizeToggle.scripts.OnClick()
assert(mod.sessionGoldValue:IsShown(), "Expanded totals hid the looted gold row")

-- Sort raw rows with stable ties, missing prices last, and no price reads on clicks.
unitValues[2101], unitValues[2102], unitValues[2103], unitValues[2104] = 10, 20, 0, nil
local priceCalls = 0
local pricing = { API = { v1 = { GetAuctionPriceByItemID = function(_, id)
    priceCalls = priceCalls + 1
    return unitValues[id] and unitValues[id] * 10
end } } }
Auctionator = pricing
for _, item in ipairs({ { 2101, 4 }, { 2102, 2 }, { 2103, 5 }, { 2104, 1 } }) do
    mod:CollectActivityItem(item[1], Link(item[1]), item[2])
end
local function Order()
    local ids = {}
    for i = 1, #session.items do ids[i] = mod.sessionRows[i].item.id end
    return table.concat(ids, ",")
end
local function Header(button, mouse)
    button.scripts.OnClick(button, mouse or "LeftButton")
end
local function Row(id)
    for _, row in ipairs(mod.sessionRows) do if row.item and row.item.id == id then return row end end
end
assert(Order() == "2101,2102,2103,2104")
priceCalls = 0
Header(mod.sessionItemHeaderButton)
assert(Order() == "2103,2101,2102,2104" and mod.sessionItemHeader.text == "Items ▼")
Header(mod.sessionItemHeaderButton)
assert(Order() == "2104,2102,2101,2103" and mod.sessionItemHeader.text == "Items ▲")
Header(mod.sessionVendorHeaderButton)
assert(Order() == "2101,2102,2103,2104" and mod.sessionVendorHeader.text == "Vendor ▼")
Header(mod.sessionVendorHeaderButton)
assert(Order() == "2103,2101,2102,2104" and mod.sessionVendorHeader.text == "Vendor ▲")
Header(mod.sessionAuctionHeaderButton)
assert(Order() == "2101,2102,2103,2104" and mod.sessionAuctionHeader.text == "AH est. ▼")
Header(mod.sessionAuctionHeaderButton)
assert(Order() == "2101,2102,2103,2104" and mod.sessionAuctionHeader.text == "AH est. ▲")
Header(mod.sessionAuctionHeaderButton, "RightButton")
assert(priceCalls == 0 and session.sortDirection == "ascending")
mod.sessionMinimizeToggle.scripts.OnClick()
mod.sessionMinimizeToggle.scripts.OnClick()
assert(session.sortColumn == "auction" and session.sortDirection == "ascending")
Auctionator = nil
now = now + 1
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(Order() == "2101,2102,2103,2104" and not mod.sessionAuctionHeader:IsShown())
Auctionator = pricing
now = now + 1
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(session.sortColumn == "auction" and mod.sessionAuctionHeader:IsShown())
unitValues[2101] = 100
now = now + 1
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(Order() == "2102,2101,2103,2104"
    and Row(2101).vendor.text == mod:FormatProfessionMoney(400),
    "Price refresh did not update and reorder the cached row")

-- Exclusion is keyed by item ID, filtered from aggregates, and saved while paused.
now = 7800
mod:PauseActivitySession()
assert(mod:ActivityElapsed() == 1800)
local row = Row(2101)
local before = priceCalls
row.scripts.OnClick(row, "LeftButton")
assert(not session.excludedItemIDs[2101])
row.scripts.OnClick(row, "RightButton")
assert(session.paused and session.excludedItemIDs[2101] and priceCalls == before and session.total == 12)
assert(row.name.textColor[1] == 0.5 and row.quantity.text == "4" and row.icon.desaturated)
row.scripts.OnEnter(row)
assert(GameTooltip.link == Link(2101))
row.scripts.OnLeave(row)
assert(mod.sessionValueTotals.includedTotal == 8 and mod.db.activitySession.excludedItemIDs[2101])
assert(mod.sessionRates.items == "Items/h: 16.0")
local pausedElapsed = mod:ActivityElapsed()
local tsmCalls = 0
TSM_API = {
    ToItemString = function(link) return "i:" .. assert(link:match("item:(%d+)")) end,
    GetCustomPriceValue = function(source, itemString)
        assert(source == "DBMinBuyout")
        tsmCalls = tsmCalls + 1
        if itemString == "i:2101" then return 125 end
        if itemString == "i:2102" then return 200 end
    end,
}
mod.sessionMinimizeToggle.scripts.OnClick()
mod.activityAuctionProviderChecks.tsm_min_buyout.scripts.OnClick()
assert(tsmCalls == 4 and session.paused and mod:ActivityElapsed() == pausedElapsed)
assert(mod.sessionMetrics[2101].auction == 500 and mod.sessionMetrics[2102].auction == 400)
assert(mod.sessionValueTotals.auction == 400 and mod.sessionValueTotals.auctionMissing == 6)
assert(mod.db.sessionMinimized and mod.activityAuctionProviderChecks.tsm_min_buyout:GetChecked())
mod:SetActivityAuctionProvider("auctionator")
mod.sessionMinimizeToggle.scripts.OnClick()
TSM_API = nil
local missing = Row(2104)
missing.scripts.OnClick(missing, "RightButton")
assert(mod.sessionValueTotals.vendorMissing == 0 and mod.sessionValueTotals.auctionMissing == 5)
local savedSessionDB = m_utilsDB
mod, addon = test.reload(savedSessionDB)
session = mod.activitySession
assert(session.paused and session.excludedItemIDs[2101] and session.excludedItemIDs[2104])
assert(not session.sortColumn and mod:ActivityElapsed() == 1800)
row = Row(2101)
row.scripts.OnClick(row, "RightButton")
assert(not session.excludedItemIDs[2101] and row.name.textColor[1] == 1 and not row.icon.desaturated)
mod:ResumeActivitySession()
mod:CollectActivityItem(2104, Link(2104), 2)
assert(session.byID[2104].quantity == 3 and session.excludedItemIDs[2104]
    and mod.sessionValueTotals.includedTotal == 11)
Row(2104).scripts.OnClick(Row(2104), "RightButton")
assert(not session.excludedItemIDs[2104] and mod.sessionValueTotals.includedTotal == 14)
for _, item in ipairs(session.items) do
    local current = Row(item.id)
    if not session.excludedItemIDs[item.id] then current.scripts.OnClick(current, "RightButton") end
end
assert(mod.sessionValueTotals.includedTotal == 0 and mod.sessionValueTotals.vendor == 0
    and mod.sessionValueTotals.vendorMissing == 0 and mod.sessionValueTotals.auction == 0
    and mod.sessionValueTotals.auctionMissing == 0)
mod:EndActivitySession()

-- A removed trunk keeps its exclusion if the same item ID is acquired again.
unitValues[20708], unitValues[2996] = 2, 40
mod:StartActivitySession()
session = mod.activitySession
mod:CollectActivityItem(20708, Link(20708), 1)
Row(20708).scripts.OnClick(Row(20708), "RightButton")
session.trunks["Item-TestTrunk"] = { replaced = false }
mod:CollectActivityItem(2996, Link(2996), 2, { source = "Item-TestTrunk" })
assert(not session.byID[20708] and session.excludedItemIDs[20708]
    and session.total == 2 and mod.sessionValueTotals.includedTotal == 2)
mod:CollectActivityItem(20708, Link(20708), 1)
assert(session.excludedItemIDs[20708] and Row(20708).icon.desaturated
    and session.total == 3 and mod.sessionValueTotals.includedTotal == 2)
mod:EndActivitySession()

-- New receipts and changed quantities rebind sorted rows without stale tooltips.
mod:StartActivitySession()
session = mod.activitySession
mod:CollectActivityItem(2101, Link(2101), 1)
mod:CollectActivityItem(2102, Link(2102), 2)
Header(mod.sessionItemHeaderButton)
assert(Order() == "2102,2101")
local hovered = mod.sessionRows[1]
hovered.scripts.OnEnter(hovered)
mod:CollectActivityItem(2103, Link(2103), 5)
assert(Order() == "2103,2102,2101" and not GameTooltip.shown)
mod:CollectActivityItem(2101, Link(2101), 10)
assert(Order() == "2101,2103,2102" and mod.sessionRows[1].quantity.text == "11")
mod:EndActivitySession()

-- Legacy flags migrate without overwriting explicit new preferences.
mod, addon = test.reload({ version = 1, modules = { m_professions = {
    enabled = false, sessionHourlyRates = true } } })
assert(addon:EnableModule(mod))
assert(not mod.db.sessionShowTotals and mod.db.sessionShowRates and mod.db.sessionHourlyRates)
mod, addon = test.reload({ version = 1, modules = { m_professions = {
    enabled = false, sessionHourlyRates = false } } })
assert(addon:EnableModule(mod))
assert(mod.db.sessionShowTotals and not mod.db.sessionShowRates)
mod, addon = test.reload({ version = 1, modules = { m_professions = {
    enabled = false, sessionShowTotals = false, sessionShowRates = false } } })
assert(addon:EnableModule(mod))
assert(not mod.db.sessionShowTotals and not mod.db.sessionShowRates)
local bothOffDB = m_utilsDB
mod, addon = test.reload(bothOffDB)
assert(not mod.db.sessionShowTotals and not mod.db.sessionShowRates)
mod, addon = test.reload({ version = 1, modules = { m_professions = {
    enabled = false, sessionShowTotals = true, sessionShowRates = true } } })
assert(addon:EnableModule(mod))
local bothOnDB = m_utilsDB
mod, addon = test.reload(bothOnDB)
assert(mod.db.sessionShowTotals and mod.db.sessionShowRates)
mod, addon = test.reload({ version = 1, modules = { m_professions = {
    enabled = false, sessionShowTotals = false, sessionShowRates = "invalid", sessionHourlyRates = true } } })
assert(addon:EnableModule(mod))
assert(not mod.db.sessionShowTotals and mod.db.sessionShowRates)
for _, name in ipairs(globals) do _G[name] = saved[name] end
