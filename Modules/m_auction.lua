local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_auction",
    description = "Controller support for the auction house. So far it only records what the controller cursor does there.",
    defaultEnabled = true,
})

-- Temporary: records why Blizzard's controller cursor does not reach the auction house. Every line goes to
-- db.padLog, so nothing has to be copied from chat. Remove it with /ahpad once the real controller support is in.
local MAX_LINES = 60
-- A command typed in chat moves the cursor to the chat box. Its checks wait until the box is closed.
local COMMAND_DELAY = 1.5
local USAGE = "/ahpad records the cursor, /ahpad focus tries to move it here, /ahpad sell loads an item, /ahpad clear empties the log."

local function Read(fn, ...)
    local ok, value = pcall(fn, ...)
    if not ok then return "error" end
    if issecretvalue and issecretvalue(value) then return "secret" end
    return value
end

local function FrameName(frame)
    if type(frame) ~= "table" then return "none" end
    local name = frame.GetDebugName and Read(frame.GetDebugName, frame) or frame.GetName and Read(frame.GetName, frame)
    return type(name) == "string" and name ~= "" and name:sub(1, 90) or "unnamed"
end

local function Window()
    local window = _G.AuctionHouseFrame
    return window and window:IsShown() and window or nil
end

local function FrameManager()
    return GamepadMode and GamepadMode.FrameControlsManager
end

local function CursorState()
    local nav, manager, window = SmartNavigation, FrameManager(), Window()
    local shown = {}
    for _, frame in ipairs(manager and manager.shownFrames or {}) do shown[#shown + 1] = FrameName(frame) end
    local info = nav and nav.activeInfo
    local group = info and nav.GetActiveGroup and Read(nav.GetActiveGroup, nav, info)
    local values = {
        "window=" .. tostring(window ~= nil),
        "padUI=" .. tostring(InputUtil and InputUtil.IsGamepadUIEnabled and Read(InputUtil.IsGamepadUIEnabled)),
        "combat=" .. tostring(InCombatLockdown()),
        "uiFocused=" .. tostring(manager and manager.isUIFocused),
        "focused=" .. FrameName(manager and manager.focusedFrame),
        "listed=[" .. table.concat(shown, ", ") .. "]",
        "navOn=" .. tostring(nav and nav.enabled) .. "/" .. tostring(nav and nav.bindingActive),
        "navFrame=" .. FrameName(info and info.frame),
        "button=" .. FrameName(nav and nav.currentButton),
        "buttons=" .. tostring(type(group) == "table" and group.buttons and #group.buttons or 0),
        "hidden=" .. tostring(nav and nav.IsCursorHidden and Read(nav.IsCursorHidden, nav)),
        "ignored=" .. tostring(window and SmartNavigation_IsFrameIgnored and Read(SmartNavigation_IsFrameIgnored, window)),
    }
    return table.concat(values, " ")
end

function mod:Record(label, text)
    local log = self.db.padLog
    if type(log) ~= "table" then
        log = {}
        self.db.padLog = log
    end
    log[#log + 1] = date("%H:%M:%S") .. " " .. label .. ": " .. text
    while #log > MAX_LINES do table.remove(log, 1) end
end

-- Runs later, and only if the module is still on and the auction house is still open.
function mod:Later(seconds, fn)
    C_Timer.After(seconds, function()
        if self.enabled and Window() then fn() end
    end)
end

-- Both calls are the ones Blizzard opened to addons outside combat. A window already on the list ignores FrameShown,
-- so it is taken off first.
function mod:FocusWindow()
    local manager = FrameManager()
    if not manager or InCombatLockdown() then return false end
    manager:FrameHidden(Window())
    manager:FrameShown(Window())
    return true
end

-- Puts the first sellable bag item in Blizzard's sell form. Nothing is posted.
function mod:LoadFirstItem()
    if InCombatLockdown() then return end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
            if C_Item.DoesItemExist(location) and C_AuctionHouse.IsSellItemValid(location, false) then
                Window():SetPostItem(location)
                return bag, slot
            end
        end
    end
end

function mod:OnEnable()
    self:RegisterEvent("AUCTION_HOUSE_SHOW", function(self)
        local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
        self:Record("open", "Baganator=" .. tostring(loaded and loaded("Baganator")))
        for _, seconds in ipairs({ 0, 0.5, 2 }) do
            self:Later(seconds, function() self:Record("open+" .. seconds, CursorState()) end)
        end
    end)

    local function Blocked(self, event, name, action)
        if Window() then self:Record(event, tostring(name) .. " " .. tostring(action)) end
    end
    self:RegisterEvent("ADDON_ACTION_BLOCKED", Blocked)
    self:RegisterEvent("ADDON_ACTION_FORBIDDEN", Blocked)
    self:RegisterEvent("AUCTION_HOUSE_AUCTION_CREATED", function(self) self:Record("posted", "ok") end)

    self:RegisterSlashCommand("ahpad", function(self, msg)
        msg = (msg or ""):lower():match("^%s*(.-)%s*$")
        if msg == "clear" then
            self.db.padLog = nil
            return self:Print("Log cleared.")
        elseif msg ~= "" and msg ~= "focus" and msg ~= "sell" then
            return self:Print(USAGE)
        elseif not Window() then
            return self:Print("Open the auction house first.")
        end
        self:Print("Close the chat box. Checking in a moment...")
        self:Later(COMMAND_DELAY, function()
            self:Record("before " .. msg, CursorState())
            if msg == "focus" then
                if not self:FocusWindow() then return self:Print("Not possible in combat or without the controller UI.") end
            elseif msg == "sell" then
                local bag, slot = self:LoadFirstItem()
                if not bag then return self:Print("Found nothing to sell in your bags, or you are in combat.") end
                self:Record("sell", "bag " .. bag .. " slot " .. slot)
            end
            self:Later(0.5, function()
                self:Record("after " .. msg, CursorState())
                self:Print("Recorded. Cursor is on: " .. FrameName(SmartNavigation and SmartNavigation.currentButton))
            end)
        end)
    end)
end
