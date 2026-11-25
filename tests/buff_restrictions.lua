local test = ...
local mod, addon, fire, partyAuras = test.mod, test.addon, test.fire, test.partyAuras
local oldAuras, oldSecrets = C_UnitAuras, C_Secrets
local restricted, reads = false, 0
C_Secrets = { ShouldAurasBeSecret = function() return restricted end }
C_UnitAuras = {
    GetBuffDataByIndex = function(unit)
        assert(unit == "player" or unit:match("^party[1-4]$"), "Unexpected unit: " .. tostring(unit))
        assert(not restricted, "Attempted to read secret auras")
        reads = reads + 1
    end,
}
partyAuras.party1 = { { name = "Blessing of Might", icon = 19740, spellId = 19740 } }
mod:SetBuffTracked(19740, true, true)
assert(addon:EnableModule("m_buffs"))
assert(mod.display:IsShown() and mod.partyDisplay:IsShown())
local before = reads
restricted = true
fire("PLAYER_REGEN_DISABLED")
fire("UNIT_AURA", "player")
assert(reads == before, "Secret aura scan was not skipped")
assert(not mod.display:IsShown(), "Unknown buffs were displayed as missing")
assert(not mod.partyDisplay:IsShown(), "Unknown party buffs were displayed as missing")
mod:RefreshConfigBuffs()
assert(#mod:SearchSpells("fortitude") > 0, "Restricted auras broke spell search")
local matches, err = mod:EvaluateConditions(21562, nil, nil,
    { enabled = true, expression = "not HasBuff(1459)" })
assert(not matches and err, "Unavailable buff data was treated as an absent buff")
assert(reads == before, "A configuration action queried secret auras")
assert(addon:DisableModule("m_buffs"))
assert(addon:EnableModule("m_buffs"), "Enabling during aura restrictions failed")
assert(not mod.display:IsShown())
assert(not mod.partyDisplay:IsShown())
restricted = false
fire("PLAYER_REGEN_ENABLED")
assert(reads > before and mod.display:IsShown(), "Reminders did not resume after restrictions")
assert(mod.partyDisplay:IsShown(), "Party reminders did not resume after restrictions")
assert(addon:DisableModule("m_buffs"))
mod:SetBuffTracked(19740, false, true)
partyAuras.party1 = nil
C_UnitAuras, C_Secrets = oldAuras, oldSecrets
