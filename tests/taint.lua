local test = ...
local addon, mod, fire = test.addon, test.mod, test.fire
local globals = { "GetTime", "time", "date", "IsUsingGamepad", "InCombatLockdown", "debugstack", "UnitName", "C_AddOns" }
local saved = {}
for _, key in ipairs(globals) do saved[key] = _G[key] end

local now, inCombat, gamepad = 100, true, true
GetTime = function() return now end
time = function() return 1760000000 + now end
date = os.date
IsUsingGamepad = function() return gamepad end
InCombatLockdown = function() return inCombat end
debugstack = function() return "blocked call stack" end
local addonNames = { "Zulu", "m_utils", "Disabled", "Alpha" }
local addonStates = { Zulu = 2, m_utils = 2, Disabled = 0, Alpha = 2 }
UnitName = function(unit)
    if unit == "player" then return "TestCharacter" end
    return saved.UnitName(unit)
end
C_AddOns = {
    GetNumAddOns = function() return #addonNames end,
    GetAddOnInfo = function(index) return addonNames[index], nil, nil, false end,
    GetAddOnEnableState = function(name, character)
        assert(character == "TestCharacter", "Enabled state must use the current character")
        return addonStates[name]
    end,
}

assert(not mod.enabled)
fire("ADDON_ACTION_BLOCKED", "m_utils", "SetPreferredGamepadInteractTarget")
assert(not mod.db.incidents)
assert(addon:EnableModule(mod))

fire("LOOT_READY")
now = 101
fire("LOOT_OPENED")
now = 102
fire("ADDON_ACTION_BLOCKED", "m_utils", "SetPreferredGamepadInteractTarget")
local incidents = mod.db.incidents
local first = assert(incidents[1])
assert(first.event == "ADDON_ACTION_BLOCKED")
assert(first.attribution == "m_utils" and first.action == "SetPreferredGamepadInteractTarget")
assert(first.inCombat and first.input == "gamepad" and first.timestamp == time())
assert(first.stack == "blocked call stack")
assert(table.concat(first.enabledAddons, ",") == "Alpha,Zulu")
assert(#first.loot == 2 and first.loot[1].event == "LOOT_READY" and first.loot[1].secondsAgo == 2)
assert(first.loot[2].event == "LOOT_OPENED" and first.loot[2].secondsAgo == 1)

now = 103
fire("LOOT_CLOSED")
now, inCombat, gamepad = 112, false, false
addonStates.Zulu = 0
fire("ADDON_ACTION_FORBIDDEN", "m_utils", "InteractUnit")
local second = assert(incidents[1])
assert(second.event == "ADDON_ACTION_FORBIDDEN" and second.action == "InteractUnit")
assert(not second.inCombat and second.input == "keyboard/mouse")
assert(table.concat(second.enabledAddons, ",") == "Alpha")
assert(table.concat(first.enabledAddons, ",") == "Alpha,Zulu", "New settings changed an old addon snapshot")
assert(#second.loot == 1 and second.loot[1].event == "LOOT_CLOSED" and second.loot[1].secondsAgo == 9)
assert(incidents[2] == first and #first.loot == 2, "New events changed an existing snapshot")

local command = SlashCmdList[test.commandKey("mutilstaint")]
command(" 2 ")
test.lastMessageContains("blocked call stack")
command("mark")
test.lastMessageContains("Saved a manual mark")
assert(incidents[1].event == "MANUAL_MARK" and not incidents[1].stack)
assert(table.concat(incidents[1].enabledAddons, ",") == "Alpha")
command("")
test.lastMessageContains("LOOT_CLOSED (9.00s before)")

now = 114
for _ = 1, 12 do fire("LOOT_OPENED") end
assert(#mod.recentLoot == 10)
IsUsingGamepad = nil
debugstack = function() error("stack unavailable") end
C_AddOns.GetNumAddOns = function() error("addon list unavailable") end
for i = 1, 12 do
    fire("ADDON_ACTION_BLOCKED", "m_utils", "action" .. i)
end
assert(#incidents == 10 and incidents[1].action == "action12" and incidents[10].action == "action3")
assert(#incidents[1].loot == 10 and incidents[1].input == "unknown" and not incidents[1].stack)
assert(not incidents[1].enabledAddons, "An unavailable addon list must not appear empty")

-- A burst of one error counts up on a single entry, which keeps the first details and moves to the top.
local oldest = incidents[10]
local firstSeen = incidents[4].timestamp
now = 200
for _ = 1, 25 do fire("ADDON_ACTION_BLOCKED", "m_utils", "action9") end
assert(#incidents == 10 and incidents[10] == oldest, "A repeated error pushed out other entries")
local burst = incidents[1]
assert(burst.action == "action9" and burst.count == 26 and burst.timestamp == time()
    and burst.firstTimestamp == firstSeen and #burst.loot == 10)
local printed = {}
local originalPrint = mod.Print
mod.Print = function(_, text) printed[#printed + 1] = text end
command("")
assert(table.concat(printed, "\n"):find("Happened 26 times since " .. date("%Y-%m-%d %H:%M:%S", firstSeen), 1, true))
printed = {}
command("2")
assert(not table.concat(printed, "\n"):find("Happened", 1, true), "A single error looks repeated")
mod.Print = originalPrint
-- The same error in combat, from another addon, or a manual mark is its own entry.
inCombat = true
fire("ADDON_ACTION_BLOCKED", "m_utils", "action9")
fire("ADDON_ACTION_BLOCKED", "Other", "action9")
command("mark")
command("mark")
assert(incidents[1].event == "MANUAL_MARK" and incidents[2].event == "MANUAL_MARK"
    and incidents[3].attribution == "Other" and incidents[4].inCombat and incidents[5] == burst)
for i = 1, 4 do assert(not incidents[i].count) end
inCombat = false
fire("ADDON_ACTION_BLOCKED", "m_utils", "action12")

assert(addon:DisableModule(mod))
fire("ADDON_ACTION_BLOCKED", "m_utils", "ignored")
assert(incidents[1].action == "action12", "Disabled module still recorded events")
assert(addon:EnableModule(mod))
assert(mod.db.incidents == incidents and #mod.recentLoot == 0, "Enabling reset saved incidents or kept stale loot")
assert(addon:DisableModule(mod))

for _, key in ipairs(globals) do _G[key] = saved[key] end
