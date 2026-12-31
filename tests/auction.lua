-- The temporary controller check of m_auction: it records on its own, and its commands never buy or post.
local context = ...
local mod, fire = context.mod, context.fire
local names = { "AuctionHouseFrame", "SmartNavigation", "SmartNavigation_IsFrameIgnored", "GamepadMode", "InputUtil",
    "C_Container", "C_Item", "C_AuctionHouse", "ItemLocation", "C_Timer", "InCombatLockdown", "date", "C_AddOns" }
local saved = {}
for _, name in ipairs(names) do saved[name] = _G[name] end

local timers, calls, combat, open = {}, {}, false, true
local function runTimers()
    while timers[1] do table.remove(timers, 1)() end
end
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
InCombatLockdown = function() return combat end
date = function() return "12:00:00" end
C_AddOns = { IsAddOnLoaded = function(name) return name == "Baganator" end }
InputUtil = { IsGamepadUIEnabled = function() return true end }
SmartNavigation_IsFrameIgnored = function() return false end

local bags = { GetDebugName = function() return "Bags" end }
local button = { GetDebugName = function() error("restricted") end }
AuctionHouseFrame = {
    IsShown = function() return open end, GetDebugName = function() return "AuctionHouseFrame" end,
    SetPostItem = function(_, location) calls[#calls + 1] = "item " .. location.bag .. "/" .. location.slot end,
}
local manager = { shownFrames = { bags }, focusedFrame = bags, isUIFocused = true }
function manager:FrameHidden(frame) calls[#calls + 1] = "hidden " .. frame.GetDebugName() end
function manager:FrameShown(frame)
    calls[#calls + 1] = "shown " .. frame.GetDebugName()
    self.focusedFrame = frame
end
GamepadMode = { FrameControlsManager = manager }
SmartNavigation = { enabled = true, bindingActive = true, activeInfo = { frame = bags }, currentButton = button,
    GetActiveGroup = function() return { buttons = { 1, 2, 3 } } end, IsCursorHidden = function() return false end }
C_Container = { GetContainerNumSlots = function(bag) return bag == 1 and 3 or 0 end }
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
C_Item = { DoesItemExist = function(location) return location.slot > 1 end }
C_AuctionHouse = { IsSellItemValid = function(location) return location.slot == 3 end }
for _, name in ipairs({ "PostItem", "PostCommodity", "PlaceBid", "StartCommoditiesPurchase" }) do
    C_AuctionHouse[name] = function() error("the check used " .. name) end
end

local function command(text) SlashCmdList[context.commandKey("ahpad")](text) end
local function last() return mod.db.padLog[#mod.db.padLog] end

-- Opening the window records by itself, and changes nothing.
mod.db.padLog = nil
fire("AUCTION_HOUSE_SHOW")
runTimers()
assert(#mod.db.padLog == 4 and mod.db.padLog[1]:find("Baganator=true", 1, true) and #calls == 0)
for _, text in ipairs({ "open+2", "focused=Bags", "listed=[Bags]", "navFrame=Bags", "button=error", "buttons=3", "ignored=false" }) do
    assert(last():find(text, 1, true), "The log misses " .. text .. ": " .. last())
end

-- Focus takes the window off the list first, because Blizzard ignores one that is already there.
command("focus")
assert(#calls == 0, "The command ran while the chat box was open")
runTimers()
assert(table.concat(calls, ",") == "hidden AuctionHouseFrame,shown AuctionHouseFrame")
assert(last():find("after focus: ", 1, true) and last():find("focused=AuctionHouseFrame", 1, true))

-- Sell loads the first item the auction house accepts.
calls = {}
command(" SELL ")
runTimers()
assert(table.concat(calls, ",") == "item 1/3" and last():find("after sell", 1, true))

fire("ADDON_ACTION_BLOCKED", "m_utils", "UNKNOWN()")
assert(last():find("ADDON_ACTION_BLOCKED: m_utils UNKNOWN()", 1, true))

-- Nothing is touched in combat, or once the window has closed.
calls, combat = {}, true
command("focus") runTimers()
command("sell") runTimers()
assert(#calls == 0, "The check touched the window in combat")
combat = false
command("focus")
open = false
runTimers()
command("focus")
context.lastMessageContains("Open the auction house first")
local count = #mod.db.padLog
fire("ADDON_ACTION_BLOCKED", "Other", "x")
assert(#calls == 0 and #timers == 0 and #mod.db.padLog == count)

-- The log stays short, and clears.
open = true
for _ = 1, 40 do command("") runTimers() end
assert(#mod.db.padLog == 60)
command("nonsense")
context.lastMessageContains("/ahpad focus")
command("clear")
assert(mod.db.padLog == nil)

for _, name in ipairs(names) do _G[name] = saved[name] end
