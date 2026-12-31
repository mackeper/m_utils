local test = ...
local addon, mod, fire = test.addon, test.mod, test.fire
local saved = {}
local globals = { "C_Timer", "AcceptGroup", "StaticPopup_FindVisible", "StaticPopup_Hide",
    "LayerSwap_SwapKey", "LayerSwapPanelSwapButton", "GetTime", "IsInGroup", "C_PartyInfo",
    "C_CVar", "InCombatLockdown", "ForeverControllerTweaks" }
for _, key in ipairs(globals) do saved[key] = _G[key] end

local now, timers, attempts, dialog, inGroup, leaveCalls = 100, {}, 0, nil, false, 0
GetTime = function() return now end
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
StaticPopup_FindVisible = function(which)
    assert(which == "PARTY_INVITE")
    return dialog
end
-- Blizzard's popup must stay untouched: hiding or changing it taints the Gamepad UI.
StaticPopup_Hide = function() error("The invite popup was hidden") end
AcceptGroup = function() attempts = attempts + 1 end
IsInGroup = function() return inGroup end
C_PartyInfo = {
    LeaveParty = function()
        leaveCalls = leaveCalls + 1
        error("LeaveParty must not be called")
    end,
}
local function Flush()
    local pending = timers
    timers = {}
    for _, fn in ipairs(pending) do fn() end
end
local check = m_utilsExtenderLayerSwapAutoAccept
local function SetOption(value)
    check:SetChecked(value)
    check.scripts.OnClick(check)
end
local function Invite(name)
    dialog = setmetatable({}, { __newindex = function() error("The invite popup was changed") end })
    fire("PARTY_INVITE_REQUEST", name or "Host")
end
assert(mod.enabled and mod.db.layerSwapAutoAccept == false and not check:GetChecked())
assert(mod.layerSwapStatus.text:find("Unavailable", 1, true))

-- LayerSwap can load after m_utils; its panel is created even later.
LayerSwap_SwapKey = function() end
fire("ADDON_LOADED", "Unrelated")
assert(not mod.layerSwapKeyHooked)
fire("ADDON_LOADED", "LayerSwap")
assert(mod.layerSwapKeyHooked and mod.layerSwapHookFrame.scripts.OnUpdate)
LayerSwap_SwapKey()
Invite(); Flush()
assert(attempts == 0 and not mod.layerSwapAcceptUntil, "Default accepted an invite")
SetOption(true)
Invite(); Flush()
assert(attempts == 0, "Invite without a swap action was accepted")

local buttonHooks = {}
LayerSwapPanelSwapButton = {
    HookScript = function(_, script, fn)
        assert(script == "OnClick")
        buttonHooks[#buttonHooks + 1] = fn
    end,
}
mod.layerSwapHookFrame.scripts.OnUpdate()
assert(mod.layerSwapButtonHooked and not mod.layerSwapHookFrame.scripts.OnUpdate)
fire("ADDON_LOADED", "LayerSwap")
assert(#buttonHooks == 1, "Button hook installed twice")
local function Click()
    for _, fn in ipairs(buttonHooks) do fn() end
end

LayerSwap_SwapKey()
assert(mod.layerSwapAcceptUntil == 110)
now = 110
Invite(); Flush()
assert(attempts == 0, "Invite at the deadline was accepted")
now = 120
Click()
assert(mod.layerSwapAcceptUntil == 130)
Invite()
now = 130
Flush()
assert(attempts == 0, "Window was not rechecked after deferring")
Click()
Invite()
dialog = nil
Flush()
assert(attempts == 0, "Invite without a visible popup was accepted")

-- Popup may appear after event delivery; any inviter qualifies in the window.
fire("PARTY_INVITE_REQUEST", "Stranger")
dialog = {}
assert(attempts == 0)
Flush()
assert(attempts == 1)
fire("GROUP_JOINED")
assert(dialog and not mod.layerSwapAcceptUntil)
Invite(); Flush()
assert(attempts == 1, "Joined group left the window open")

Click()
Invite()
fire("PARTY_INVITE_REQUEST", "Replacement")
Flush()
assert(attempts == 2, "Replacement invite did not supersede the stale callback")
fire("GROUP_JOINED")
Click()
Invite()
fire("PARTY_INVITE_CANCEL")
Flush()
assert(attempts == 2, "Cancelled invite was accepted")
Invite()
SetOption(false)
Flush()
assert(attempts == 2 and not mod.layerSwapAcceptUntil, "Option change did not cancel acceptance")
Click()
assert(not mod.layerSwapAcceptUntil, "Disabled option opened a window")
SetOption(true)
Click()
Invite()
assert(addon:DisableModule(mod, true))
Flush()
assert(attempts == 2 and not mod.layerSwapAcceptUntil, "Disabled module accepted a pending invite")
LayerSwap_SwapKey()
Click()
assert(not mod.layerSwapAcceptUntil, "Disabled module opened a window")
assert(addon:EnableModule(mod, true))
assert(mod.db.layerSwapAutoAccept and mod.layerSwapStatus.text:find("Ready", 1, true))
assert(#buttonHooks == 1, "Re-enable duplicated the button hook")

AcceptGroup = function() error("blocked by client") end
Click()
Invite(); Flush()
assert(dialog, "API error removed the manual invite")
AcceptGroup = function() attempts = attempts + 1 end
Invite(); Flush()
assert(attempts == 3 and dialog)
fire("PARTY_INVITE_CANCEL")
fire("GROUP_JOINED")

-- Existing hooks survive re-enable without another ADDON_LOADED event.
assert(addon:DisableModule(mod, true))
assert(addon:EnableModule(mod, true))
LayerSwap_SwapKey()
assert(mod.layerSwapAcceptUntil == now + 10)
Invite(); Flush()
assert(attempts == 4, "Key hook stopped working after re-enable")
fire("GROUP_JOINED")

-- Leave-party automation is gone: swaps never call LeaveParty, grouped or not.
leaveCalls = 0
inGroup = false
mod.layerSwapAcceptUntil = nil
LayerSwap_SwapKey()
assert(mod.layerSwapAcceptUntil == now + 10, "Ungrouped swap did not open the accept window")
assert(leaveCalls == 0, "Ungrouped swap called LeaveParty")

inGroup = true
mod.layerSwapAcceptUntil = nil
LayerSwap_SwapKey()
assert(mod.layerSwapAcceptUntil == now + 10, "Grouped swap did not open the accept window")
assert(not mod.layerSwapLeaving, "Grouped swap tracked a pending leave")
assert(leaveCalls == 0, "Grouped swap called LeaveParty")

-- GROUP_LEFT neither retries the swap nor reopens the accept window.
mod.layerSwapAcceptUntil = nil
inGroup = false
fire("GROUP_LEFT")
Flush()
assert(not mod.layerSwapAcceptUntil, "GROUP_LEFT reopened the accept window")
assert(leaveCalls == 0, "GROUP_LEFT triggered LeaveParty")

-- Auto-accept still works and joining never schedules a leave.
mod.layerSwapAcceptUntil = now + 10
Invite(); Flush()
assert(attempts == 5, "Invite was not accepted")
fire("GROUP_JOINED")
assert(not mod.layerSwapAcceptUntil, "Successful join did not close the accept window")
assert(not mod.layerSwapLeaveToken, "Successful join scheduled a leave")
inGroup = true
Flush()
assert(leaveCalls == 0, "Successful join left the accepted group")

-- A later group join is not left automatically either.
fire("GROUP_JOINED")
Flush()
assert(leaveCalls == 0, "Later group join left the group")

-- A temporary stick setting left by another character is cleared at login, unless this character needs it.
local stored, temporary, writes, combat, cells
C_CVar = {
    GetCVar = function(name) assert(name == "GamePadStickAxisButtons"); return temporary or stored end,
    SetCVar = function(_, value) assert(not combat); writes[#writes + 1] = value; stored = value end,
    RemoveTempCVar = function() assert(not combat); temporary = nil end,
}
InCombatLockdown = function() return combat end
local function EachCell(rows, fn)
    for code, row in pairs(rows or {}) do
        for layer, entry in pairs(row) do fn(code, layer, entry) end
    end
end
local function Login(savedValue, tempValue, initial, reloading)
    stored, temporary, writes = savedValue, tempValue, {}
    fire("PLAYER_ENTERING_WORLD", initial ~= false, reloading or false)
    Flush()
end
local function Cleaned() return temporary == nil and stored == "0" and table.concat(writes) == "10" end
local function Untouched() return temporary == "1" and #writes == 0 end
combat, ForeverControllerTweaks = false, nil
Login("0", "1")
assert(Cleaned(), "The stick setting was not cleared without the other addon")
Login("0", "1", false, true)
assert(Cleaned(), "The stick setting was not cleared after a reload")
Login("0", "1", false)
assert(Untouched(), "Zoning changed the stick setting")
Login("1", nil)
assert(stored == "1" and #writes == 0, "The player's own stick setting was turned off")
Login("0", nil)
assert(#writes == 0, "The controller layout was dropped for nothing")

ForeverControllerTweaks = {
    Rings = {},
    Face = { CharDB = function() return { cells = { p1 = cells, p2 = { L3 = { B = { id = "ring:1" } } } } } end },
    Profile = { CurrentId = function() return "p1" end },
    Cells = { EachCell = EachCell },
}
cells = { L3 = { B = { id = "bind:autorun" } } }
Login("0", "1")
assert(Cleaned(), "A character without a ring kept the stick setting")
cells = { FL = { R = { id = "spell:635", healer = true } } }
Login("0", "1")
assert(Untouched(), "Healer mode lost its stick setting")
cells = { FL = { R = { id = "ring:2" } } }
Login("0", "1")
assert(Untouched(), "A ring lost its stick setting")
ForeverControllerTweaks.Cells = nil
Login("0", "1")
assert(Untouched(), "An unreadable addon lost its stick setting")
ForeverControllerTweaks.Cells = { EachCell = EachCell }

-- A reload in combat waits for the fight to end, and the cleanup runs once.
cells, combat = {}, true
Login("0", "1", false, true)
assert(Untouched())
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(Cleaned(), "The stick setting was not cleared after combat")
temporary, writes = "1", {}
fire("PLAYER_REGEN_ENABLED")
assert(Untouched(), "The cleanup ran again during play")

SetOption(false)
for _, key in ipairs(globals) do _G[key] = saved[key] end
