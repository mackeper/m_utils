local addon = _G.m_utils
local mod = addon and addon:GetModule("m_supplies")
if not mod then return end

-- Opens containers that came from a loot window. Those you already had, bought, or got by mail are left alone.
local OPEN_DELAY = 0.5   -- after a loot window closes
local GAIN_WAIT = 2      -- looted items can reach the bags after the window has closed
local OPEN_TIMEOUT = 3   -- when an opened container shows no loot window

-- While one of these is open, using an item sells, stores, attaches or trades it instead of opening it.
local WINDOWS = {
    { "MERCHANT_SHOW", "MERCHANT_CLOSED" },
    { "BANKFRAME_OPENED", "BANKFRAME_CLOSED" },
    { "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED" },
    { "MAIL_SHOW", "MAIL_CLOSED" },
    { "TRADE_SHOW", "TRADE_CLOSED" },
    { "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" },
}

local windows, counts, pending = {}, {}, {}
local looting, gainUntil, openAt = false, 0, 0

local function EachContainer(visit)
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.hasLoot and visit(bag, slot, info) then return end
        end
    end
end

local function CountContainers()
    local found = {}
    EachContainer(function(_, _, info)
        found[info.itemID] = (found[info.itemID] or 0) + (info.stackCount or 1)
    end)
    return found
end

local function IsLockedBox(bag, slot)
    local tooltip = C_TooltipInfo.GetBagItem(bag, slot)
    for _, line in ipairs(tooltip and tooltip.lines or {}) do
        if line.leftText == LOCKED then return true end
    end
    return false
end

local function HasFreeSlot()
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        -- Quivers and other special bags cannot hold the contents.
        if free and free > 0 and (family or 0) == 0 then return true end
    end
    return false
end

local function IsBusy()
    return looting or next(windows) ~= nil or InCombatLockdown() or UnitIsDeadOrGhost("player")
        or UnitCastingInfo("player") or UnitChannelInfo("player")
        or GetCursorInfo() or SpellIsTargeting() or not HasFreeSlot()
end

function mod:HasContainersToOpen()
    return next(pending) ~= nil
end

function mod:OnContainersChanged()
    local current = CountContainers()
    if self.db.openContainers ~= false and (looting or GetTime() < gainUntil) and not next(windows) then
        for id, count in pairs(current) do
            local gained = count - (counts[id] or 0)
            if gained > 0 then
                pending[id] = (pending[id] or 0) + gained
                self.updater:Show()
            end
        end
    end
    counts = current
end

function mod:UpdateOpener(now)
    if not next(pending) then return end
    if self.db.openContainers == false then pending = {}; return end
    if now < openAt or IsBusy() then return end
    local id = next(pending)
    local bag, slot, moving
    EachContainer(function(b, s, info)
        if info.itemID ~= id then return end
        if info.isLocked then moving = true
        elseif not IsLockedBox(b, s) then bag, slot = b, s; return true end
    end)
    if not bag and moving then return end
    -- One try each, so a container that cannot be emptied is not opened over and over.
    pending[id] = bag and pending[id] > 1 and pending[id] - 1 or nil
    if not bag then return end
    openAt = now + OPEN_TIMEOUT
    C_Container.UseContainerItem(bag, slot)
end

function mod:EnableOpener()
    windows, pending, looting, gainUntil, openAt = {}, {}, false, 0, 0
    counts = CountContainers()
    for _, events in ipairs(WINDOWS) do
        if C_EventUtils.IsEventValid(events[1]) and C_EventUtils.IsEventValid(events[2]) then
            self:RegisterEvent(events[1], function() windows[events[1]] = true end)
            self:RegisterEvent(events[2], function() windows[events[1]] = nil end)
        end
    end
    local function StartLooting() looting = true end
    self:RegisterEvent("LOOT_READY", StartLooting)
    self:RegisterEvent("LOOT_OPENED", StartLooting)
    self:RegisterEvent("LOOT_CLOSED", function()
        looting = false
        gainUntil, openAt = GetTime() + GAIN_WAIT, GetTime() + OPEN_DELAY
    end)
    self:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        windows, looting, gainUntil = {}, false, 0
        counts = CountContainers()
    end)
    self:RegisterEvent("BAG_UPDATE_DELAYED", self.OnContainersChanged)
end

function mod:DisableOpener()
    pending = {}
end
