local test = ...
local mod, addon, fire = test.mod, test.addon, test.fire
local oldClass, oldKnown, oldPlayerSpell = UnitClass, IsSpellKnown, IsPlayerSpell
local oldSpell, oldTime, oldSecret = C_Spell, GetTime, issecretvalue
local oldUsable, oldCooldown = IsUsableSpell, GetSpellCooldown
local oldSpellBook = C_SpellBook
local tracked, size = mod.db.mongooseTracked, mod.db.iconSize
local class, known, usable, start, duration, enabled = "HUNTER", 14271, false, 0, 0, true
local secret = {}
UnitClass = function() return class, class end
IsPlayerSpell = nil
IsSpellKnown = function(id) return id == known end
C_SpellBook = nil
GetTime = function() return 100 end
issecretvalue = function(value) return value == secret end
C_Spell = {
    GetSpellInfo = function(id)
        if id == 1495 or id == 14271 then return { name = "Mongoose Bite", iconID = 132215 } end
        return oldSpell.GetSpellInfo(id)
    end,
    IsSpellUsable = function(id)
        assert(id == known, "Proc did not query the learned rank")
        return usable, not usable
    end,
    GetSpellCooldown = function(id)
        assert(id == known)
        return { startTime = start, duration = duration, isEnabled = enabled }
    end,
}
mod.db.mongooseTracked = nil
assert(addon:EnableModule("m_buffs"))
assert(mod.mongooseSpellID == 14271, "Highest learned rank was not detected")
assert(not mod.procDisplay:IsShown(), "Alert appeared before the reactive window")

usable = true
fire("SPELL_UPDATE_USABLE")
assert(mod.procDisplay:IsShown() and mod.procIcon.spellID == 14271)
assert(mod.procIcon.texture.textureID == 132215 and mod.procIcon.parent == mod.procDisplay)
assert(mod.procIcon.glow.textureID == "Interface\\Buttons\\UI-ActionButton-Border"
    and mod.procIcon.glow.blendMode == "ADD", "Proc icon has no glow")
assert(mod.procIcon.glow.width == mod.procIcon.width * 1.8, "Glow did not match the proc icon size")
assert(mod.procIcon.scale == 0.5, "New proc did not start small")
mod.procIcon.scripts.OnUpdate(mod.procIcon, 0.125)
assert(mod.procIcon.scale > 0.5 and mod.procIcon.scale < 3, "Proc did not rise smoothly")
local midScale = mod.procIcon.scale
fire("SPELL_UPDATE_USABLE")
assert(mod.procIcon.scale == midScale, "Usability refresh restarted the pop-in")
mod.procIcon.scripts.OnUpdate(mod.procIcon, 0.125)
assert(mod.procIcon.scale == 3, "Proc did not reach full scale at 0.25 seconds")
mod.procIcon.scripts.OnUpdate(mod.procIcon, 0.125)
assert(mod.procIcon.scale > 1 and mod.procIcon.scale < 3, "Proc did not fall smoothly")
mod.procIcon.scripts.OnUpdate(mod.procIcon, 0.125)
assert(mod.procIcon.scale == 1 and not mod.procIcon.scripts.OnUpdate,
    "Proc did not settle at normal size by 0.5 seconds")
start, duration = 99, 5
fire("SPELL_UPDATE_COOLDOWN")
assert(not mod.procDisplay:IsShown(), "Alert appeared during its own cooldown")
assert(mod.procIcon.scale == 1 and not mod.procIcon.scripts.OnUpdate)
start, duration = 90, 5
fire("SPELL_UPDATE_COOLDOWN")
assert(mod.procDisplay:IsShown(), "Expired cooldown suppressed the alert")
assert(mod.procIcon.scale == 0.5, "Next proc did not start small")
start, duration = 99, 5
fire("SPELL_UPDATE_COOLDOWN")
assert(mod.procIcon.scale == 1 and not mod.procIcon.scripts.OnUpdate,
    "Hiding the proc mid-animation did not reset it")
start, duration = 100, 1.5
fire("SPELL_UPDATE_COOLDOWN")
assert(mod.procDisplay:IsShown(), "Global cooldown suppressed the reactive alert")

-- Polling clears a window even without another usability event.
usable = false
mod._eventFrame.scripts.OnUpdate(mod._eventFrame, 0.1)
assert(not mod.procDisplay:IsShown(), "Expired/consumed window left a stale alert")
usable = true
fire("SPELL_UPDATE_USABLE")
assert(mod.procDisplay:IsShown())
usable = secret
fire("SPELL_UPDATE_USABLE")
assert(not mod.procDisplay:IsShown(), "Secret usability was treated as ready")
usable, duration = true, secret
fire("SPELL_UPDATE_COOLDOWN")
assert(not mod.procDisplay:IsShown(), "Secret cooldown was treated as ready")
duration, enabled = 0, false
fire("SPELL_UPDATE_COOLDOWN")
assert(not mod.procDisplay:IsShown(), "Disabled cooldown was treated as ready")
enabled = true
C_Spell.IsSpellUsable = function() error("restricted") end
fire("SPELL_UPDATE_USABLE")
assert(not mod.procDisplay:IsShown(), "Restricted query left an alert")
C_Spell.IsSpellUsable = function() return usable end
fire("SPELL_UPDATE_USABLE")
assert(mod.procDisplay:IsShown())
local timedCooldown = C_Spell.GetSpellCooldown
local active, gcd = false, false
C_Spell.GetSpellCooldown = function()
    return { startTime = secret, duration = secret, isActive = active, isOnGCD = gcd }
end
fire("SPELL_UPDATE_COOLDOWN")
assert(mod.procDisplay:IsShown(), "Public ready flag was ignored when combat hid the times")
active = true
fire("SPELL_UPDATE_COOLDOWN")
assert(not mod.procDisplay:IsShown(), "Public active-cooldown flag was ignored")
gcd = true
fire("SPELL_UPDATE_COOLDOWN")
assert(mod.procDisplay:IsShown(), "Public GCD flag was treated as the ability cooldown")
C_Spell.GetSpellCooldown = timedCooldown

m_utilsBuffScopeProcs.scripts.OnClick()
assert(m_utilsBuffScopeProcs.highlighted and not m_utilsBuffScopeSelf.highlighted)
local check = m_utilsBuffMongoose
assert(check:IsVisible() and check:GetChecked())
check:SetChecked(false)
check.scripts.OnClick(check)
assert(mod.db.mongooseTracked == false and not mod.procDisplay:IsShown())
check:SetChecked(true)
check.scripts.OnClick(check)
assert(mod.procDisplay:IsShown())
m_utilsBuffSizeSlider:SetValue(48)
assert(mod.procIcon.width == 48)
assert(mod.procIcon.glow.width == 48 * 1.8, "Resizing the proc icon did not resize its glow")
m_utilsBuffLockButton.scripts.OnClick()
assert(mod.db.procPositionLocked and not mod.procDisplay.movable)
mod.procIcon.scripts.OnDragStart()
assert(not mod.procDragging)
m_utilsBuffLockButton.scripts.OnClick()
mod.procIcon.scripts.OnDragStart()
assert(mod.procDragging)
mod.procDisplay.centerX, mod.procDisplay.centerY = 1000, 600
mod.procIcon.scripts.OnDragStop()
assert(mod.db.procPosition.x == 40 and mod.db.procPosition.y == 60)
m_utilsBuffScopeSelf.scripts.OnClick()
assert(not check:IsVisible() and not m_utilsBuffScopeProcs.highlighted)
assert(mod.procDisplay:IsShown(), "Switching tabs hid the alert")

known = nil
fire("SPELLS_CHANGED")
assert(not mod.procDisplay:IsShown(), "Unlearned ability alerted")
known, class = 1495, "WARRIOR"
fire("SPELLS_CHANGED")
assert(not mod.procDisplay:IsShown(), "Non-hunter alerted")
class = "HUNTER"
fire("SPELLS_CHANGED")
assert(mod.procDisplay:IsShown() and mod.procIcon.spellID == 1495)

-- Classic API fallback obeys the same window and cooldown checks.
C_Spell.IsSpellUsable, C_Spell.GetSpellCooldown = nil, nil
IsUsableSpell = function() return usable end
GetSpellCooldown = function() return start, duration, 1 end
fire("SPELL_UPDATE_USABLE")
assert(mod.procDisplay:IsShown())
usable = false
fire("SPELL_UPDATE_USABLE")
assert(not mod.procDisplay:IsShown())
usable = true
fire("SPELL_UPDATE_USABLE")
assert(addon:DisableModule("m_buffs"))
assert(not mod.procDisplay:IsShown() and not mod._eventFrame.scripts.OnUpdate)
assert(addon:EnableModule("m_buffs"))
assert(mod.procDisplay:IsShown(), "Re-enabling did not recheck usability")
assert(addon:DisableModule("m_buffs"))

-- Forever can expose spell knowledge only through the namespaced API.
IsSpellKnown, IsPlayerSpell = nil, nil
C_SpellBook = { IsSpellKnown = function(id) return id == known end }
assert(addon:EnableModule("m_buffs"))
assert(mod.mongooseSpellID == 1495 and mod.procDisplay:IsShown(),
    "Forever spellbook API did not detect the learned Mongoose Bite")
known = 14271
fire("SPELLS_CHANGED")
assert(mod.mongooseSpellID == 14271 and mod.procDisplay:IsShown(),
    "Learning a new rank through the Forever spellbook API was ignored")
assert(addon:DisableModule("m_buffs"))

UnitClass, IsSpellKnown, IsPlayerSpell = oldClass, oldKnown, oldPlayerSpell
C_SpellBook = oldSpellBook
C_Spell, GetTime, issecretvalue = oldSpell, oldTime, oldSecret
IsUsableSpell, GetSpellCooldown = oldUsable, oldCooldown
mod.db.mongooseTracked, mod.db.iconSize = tracked, size
mod.db.procPosition, mod.db.procPositionLocked = nil, nil
m_utilsBuffSizeSlider:SetValue(size or 36)
