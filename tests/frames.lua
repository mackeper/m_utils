local context = ...
local mod, addon, fire = context.mod, context.addon, context.fire
local setClass, setNPC, hookCount = context.setClass, context.setNPC, context.hookCount
local player, target = PlayerFrame.healthbar, TargetFrame.healthbar

local function assertColor(bar, r, g, b, a)
    local red, green, blue, alpha = bar:GetStatusBarColor()
    assert(math.abs(red - r) < 0.00001 and math.abs(green - g) < 0.00001
        and math.abs(blue - b) < 0.00001 and math.abs(alpha - (a or 1)) < 0.00001,
        "Unexpected health bar color")
end

local function assertClass(bar, token)
    local color = RAID_CLASS_COLORS[token]
    assertColor(bar, color.r, color.g, color.b, color.a)
    assert(bar:IsStatusBarDesaturated(), "Class-colored texture must be desaturated")
end

local function assertDefault(bar, r, g, b, a)
    assertColor(bar, r, g, b, a)
    assert(not bar:IsStatusBarDesaturated(), "Default texture desaturation was not restored")
end

local function toggle(check, value)
    check:SetChecked(value)
    check.scripts.OnClick(check)
end

-- Login and direct client color writes: only the two health bars are hooked.
assert(mod.enabled and mod.db.enabled)
assertClass(player, "WARRIOR")
setClass("target", "Mage", "MAGE")
fire("PLAYER_TARGET_CHANGED")
assertClass(target, "MAGE")
UnitFrameHealthBar_Update(player, "player")
UnitFrameHealthBar_Update(target, "target")
assertClass(player, "WARRIOR")
assertClass(target, "MAGE")
assert(hookCount(player, "SetStatusBarColor") == 1)
assert(hookCount(target, "SetStatusBarColor") == 1)
assert(hookCount("UnitFrameHealthBar_Update") == 0, "Do not hook the full health updater")
assert(hookCount(TargetFrame, "CheckFaction") == 0, "Faction updates do not color health bars")

local other = CreateFrame("Frame", "OtherHealthBar", UIParent)
other.unit = "player"
UnitFrameHealthBar_Update(other, "player")
assertDefault(other, 0, 1, 0)
assert(hookCount(other, "SetStatusBarColor") == 0)

-- NPCs DO have class tokens. Switching without a client repaint must still
-- remove our old player tint and restore the last real client color.
target:SetStatusBarColor(0.12, 0.73, 0.24, 0.8)
assertClass(target, "MAGE")
setNPC("target")
fire("PLAYER_TARGET_CHANGED")
assertDefault(target, 0.12, 0.73, 0.24, 0.8)
assertClass(player, "WARRIOR")

-- Native NPC writes pass through unchanged, including alpha and gray states.
target:SetStatusBarColor(0.5, 0.5, 0.5, 0.6)
assertDefault(target, 0.5, 0.5, 0.5, 0.6)
mod:Refresh()
assertDefault(target, 0.5, 0.5, 0.5, 0.6)
UnitFrameHealthBar_Update(target, "target")
assertDefault(target, 0, 1, 0)

-- NPC -> player -> NPC, and both event orderings around Blizzard's repaint.
setClass("target", "Priest", "PRIEST")
fire("PLAYER_TARGET_CHANGED")
assertClass(target, "PRIEST")
setNPC("target")
UnitFrameHealthBar_Update(target, "target")
fire("PLAYER_TARGET_CHANGED")
assertDefault(target, 0, 1, 0)
setClass("target", "Mage", "MAGE")
UnitFrameHealthBar_Update(target, "target")
fire("PLAYER_TARGET_CHANGED")
assertClass(target, "MAGE")

-- A no-op health update must not mistake our class color for the native color.
target:SetStatusBarColor(0.2, 0.6, 0.3, 0.9)
target.lockColor = true
UnitFrameHealthBar_Update(target, "target")
target.lockColor = nil
setNPC("target")
fire("PLAYER_TARGET_CHANGED")
assertDefault(target, 0.2, 0.6, 0.3, 0.9)
setClass("target", "Priest", "PRIEST")
fire("PLAYER_TARGET_CHANGED")

-- Independent options and exact restoration of the most recent native writes.
player:SetStatusBarColor(0.1, 0.7, 0.2, 0.75)
toggle(m_utilsFramesPlayer, false)
assertDefault(player, 0.1, 0.7, 0.2, 0.75)
assertClass(target, "PRIEST")
toggle(m_utilsFramesPlayer, true)
assertClass(player, "WARRIOR")
toggle(m_utilsFramesTarget, false)
assertDefault(target, 0.2, 0.6, 0.3, 0.9)
assertClass(player, "WARRIOR")
toggle(m_utilsFramesTarget, true)
assertClass(target, "PRIEST")
assert(mod.db.colorPlayer and mod.db.colorTarget)

-- Disable restores immediately. Passive hooks track subsequent client writes,
-- so re-enabling does not later restore an outdated color.
assert(addon:DisableModule("m_userinterface", true))
assertDefault(player, 0.1, 0.7, 0.2, 0.75)
assertDefault(target, 0.2, 0.6, 0.3, 0.9)
target:SetStatusBarColor(0.3, 0.8, 0.1, 0.7)
toggle(m_utilsFramesTarget, false)
assertDefault(target, 0.3, 0.8, 0.1, 0.7)
assert(addon:EnableModule("m_userinterface", true))
assertClass(player, "WARRIOR")
assertDefault(target, 0.3, 0.8, 0.1, 0.7)
toggle(m_utilsFramesTarget, true)
assertClass(target, "PRIEST")
assert(addon:DisableModule("m_userinterface", true))
assertDefault(target, 0.3, 0.8, 0.1, 0.7)
assert(addon:EnableModule("m_userinterface", true))
assert(hookCount(player, "SetStatusBarColor") == 1)
assert(hookCount(target, "SetStatusBarColor") == 1)

-- Disconnected players retain native gray instead of being class-colored.
local connectedAPI = UnitIsConnected
UnitIsConnected = function(unit) return unit ~= "target" end
UnitFrameHealthBar_Update(target, "target")
assertDefault(target, 0.5, 0.5, 0.5)
UnitIsConnected = function() return true end
fire("UNIT_CONNECTION", "target")
assertClass(target, "PRIEST")
UnitIsConnected = connectedAPI

-- Missing class data clears stale tint; a later unit-data event reapplies it.
local baseAPI, classAPI = UnitClassBase, UnitClass
UnitClassBase = function() end
UnitClass = function() end
fire("UNIT_NAME_UPDATE", "target")
assertDefault(target, 0.5, 0.5, 0.5)
UnitClassBase, UnitClass = baseAPI, classAPI
fire("UNIT_NAME_UPDATE", "target")
assertClass(target, "PRIEST")

-- Token and color API fallbacks; localized class names are never table keys.
UnitClassBase = nil
mod:Refresh()
assertClass(player, "WARRIOR")
UnitClassBase = baseAPI
local colors, colorAPI = RAID_CLASS_COLORS, C_ClassColor
C_ClassColor = { GetClassColor = function(token) return colors[token] end }
RAID_CLASS_COLORS = nil
mod:Refresh()
assertColor(player, colors.WARRIOR.r, colors.WARRIOR.g, colors.WARRIOR.b)
RAID_CLASS_COLORS = colors
C_ClassColor = { GetClassColor = function() error("Use the custom color table first") end }
mod:Refresh()
assertClass(player, "WARRIOR")
C_ClassColor = colorAPI

-- A vehicle displayed in the player bar is not a player character.
setNPC("vehicle")
player.unit = "vehicle"
fire("UNIT_ENTERED_VEHICLE", "player")
assertDefault(player, 0.1, 0.7, 0.2, 0.75)
player.unit = "player"
fire("UNIT_EXITED_VEHICLE", "player")
assertClass(player, "WARRIOR")

-- Late-created nested bars are discovered on refresh. Replaced bars are
-- restored and their old hooks no longer apply class tinting.
local nested = CreateFrame("Frame", "NestedTargetHealthBar", UIParent)
nested.unit = "target"
nested:SetStatusBarColor(0.05, 0.65, 0.1, 0.85)
TargetFrame.healthbar = nil
TargetFrame.TargetFrameContent = {
    TargetFrameContentMain = { HealthBarsContainer = { HealthBar = nested } },
}
fire("PLAYER_TARGET_CHANGED")
assertClass(nested, "PRIEST")
assertDefault(target, 0.5, 0.5, 0.5)
target:SetStatusBarColor(0.2, 0.4, 0.6)
assertDefault(target, 0.2, 0.4, 0.6)
setNPC("target")
fire("PLAYER_TARGET_CHANGED")
assertDefault(nested, 0.05, 0.65, 0.1, 0.85)
setClass("target", "Mage", "MAGE")
fire("PLAYER_TARGET_CHANGED")
assertClass(nested, "MAGE")
nested:SetStatusBarColor(0.1, 0.8, 0.2)
setNPC("target")
fire("PLAYER_TARGET_CHANGED")
assertDefault(nested, 0.1, 0.8, 0.2)
assert(hookCount(nested, "SetStatusBarColor") == 1)

-- Preserve a pre-existing desaturation state, not an assumed false.
local alternate = CreateFrame("Frame", "AlternatePlayerHealthBar", UIParent)
alternate.unit = "player"
alternate:SetStatusBarColor(0.3, 0.6, 0.9, 0.5)
alternate:SetStatusBarDesaturated(true)
PlayerFrame.healthbar = nil
PlayerFrame.HealthBar = alternate
fire("PLAYER_ENTERING_WORLD")
assertClass(alternate, "WARRIOR")
toggle(m_utilsFramesPlayer, false)
assertColor(alternate, 0.3, 0.6, 0.9, 0.5)
assert(alternate:IsStatusBarDesaturated())
toggle(m_utilsFramesPlayer, true)

-- The module must never run the full updater or change geometry, texture,
-- values, ranges, units, or visibility. Color/desaturation are its only writes.
local updater = UnitFrameHealthBar_Update
UnitFrameHealthBar_Update = function() error("Module called the health updater") end
local function forbidden() error("Module changed more than color/desaturation") end
for _, bar in ipairs({ alternate, nested }) do
    for _, method in ipairs({ "SetValue", "SetMinMaxValues", "SetPoint", "ClearAllPoints",
        "SetSize", "SetWidth", "SetHeight", "SetStatusBarTexture", "SetTexture", "Show", "Hide" }) do
        bar[method] = forbidden
    end
end
mod:Refresh()
setClass("target", "Priest", "PRIEST")
fire("PLAYER_TARGET_CHANGED")
assertClass(nested, "PRIEST")
setNPC("target")
fire("PLAYER_TARGET_CHANGED")
assertDefault(nested, 0.1, 0.8, 0.2)
assert(addon:DisableModule("m_userinterface", true))
assertColor(alternate, 0.3, 0.6, 0.9, 0.5)
assert(alternate:IsStatusBarDesaturated())
assert(alternate.unit == "player" and nested.unit == "target")
assert(addon:EnableModule("m_userinterface", true))
assertClass(alternate, "WARRIOR")
assertDefault(nested, 0.1, 0.8, 0.2)
UnitFrameHealthBar_Update = updater

-- Frames can be missing temporarily; never treat the target bar as the player
-- bar, and do not duplicate hooks when frames reappear.
local playerFrame, targetFrame = PlayerFrame, TargetFrame
PlayerFrame = nil
mod:Refresh()
assertColor(alternate, 0.3, 0.6, 0.9, 0.5)
assertDefault(nested, 0.1, 0.8, 0.2)
PlayerFrame = playerFrame
TargetFrame = nil
mod:Refresh()
assertClass(alternate, "WARRIOR")
TargetFrame = targetFrame
setClass("target", "Mage", "MAGE")
nested.unit = nil
mod:Refresh()
assertClass(nested, "MAGE")
assert(nested.unit == nil, "Module must not assign bar.unit")
setClass("target", nil)
fire("PLAYER_TARGET_CHANGED")
assertDefault(nested, 0.1, 0.8, 0.2)
assert(hookCount(alternate, "SetStatusBarColor") == 1)
assert(hookCount(nested, "SetStatusBarColor") == 1)

-- Optional low-mana warning: exact threshold, resource changes, death, and cleanup.
local oldPower, oldMax, oldType, oldDead = UnitPower, UnitPowerMax, UnitPowerType, UnitIsDeadOrGhost
local mana, maximum, powerType, dead = 19, 100, 0, false
UnitPower = function(unit, power) assert(unit == "player" and power == 0) return mana end
UnitPowerMax = function(unit, power) assert(unit == "player" and power == 0) return maximum end
UnitPowerType = function(unit) assert(unit == "player") return powerType end
UnitIsDeadOrGhost = function(unit) assert(unit == "player") return dead end
assert(not mod.manaWarning and not m_utilsLowManaEnabled:GetChecked(), "Mana warning must default off")
assert(mod.db.lowManaThreshold == 20)
toggle(m_utilsLowManaEnabled, true)
local warning = assert(mod.manaWarning)
assert(warning:IsShown() and warning.mouseEnabled == false)
assert(warning.texture.textureID == "Interface\\FullScreenTextures\\LowHealth" and warning.texture.desaturated)
assert(warning.texture.vertexColor[1] == 0 and warning.texture.vertexColor[3] == 1)
assert(warning.alpha == 1 and warning.texture.alpha == 0.35)
assert(warning.texture.blendMode == "ADD")
warning.scripts.OnUpdate(warning, 0.7)
assert(math.abs(warning.texture.alpha - 0.9) < 0.00001, "Mana warning did not pulse")
mana = 20
fire("UNIT_POWER_UPDATE", "player", "MANA")
assert(not warning:IsShown(), "Warning continued at threshold")
mana = 19
fire("UNIT_POWER_UPDATE", "target", "MANA")
assert(not warning:IsShown(), "Target mana triggered player warning")
fire("UNIT_POWER_UPDATE", "player", "MANA")
assert(warning:IsShown() and warning.texture.alpha == 0.35)
-- Restricted mana values must not be compared or used in arithmetic.
local oldSecret = issecretvalue
local secret = setmetatable({}, {
    __div = function() error("Arithmetic on secret mana") end,
    __lt = function() error("Comparison on secret mana") end,
})
issecretvalue = function(value) return rawequal(value, secret) end
mana = secret
fire("UNIT_POWER_UPDATE", "player", "MANA")
assert(not warning:IsShown(), "Warning remained visible with secret mana")
mana = 19
fire("UNIT_POWER_UPDATE", "player", "MANA")
assert(warning:IsShown(), "Warning did not recover when mana became readable")
maximum = secret
fire("UNIT_MAXPOWER", "player")
assert(not warning:IsShown(), "Warning remained visible with secret maximum mana")
maximum = 100
fire("UNIT_MAXPOWER", "player")
assert(warning:IsShown(), "Warning did not recover when maximum mana became readable")
-- Forever's native curve evaluation can drive opacity even with secret mana.
local oldPercent, oldCurve, oldEnum = UnitPowerPercent, C_CurveUtil, Enum
local curveCount, percent = 0, 0.69
local secretOpacity
Enum = { LuaCurveType = { Step = 1 } }
C_CurveUtil = { CreateCurve = function()
    curveCount = curveCount + 1
    return {
        SetType = function(self, kind) assert(kind == Enum.LuaCurveType.Step) end,
        AddPoint = function(self, x, y)
            if y == 0 then self.threshold = x end
        end,
    }
end }
UnitPowerPercent = function(unit, power, unmodified, curve)
    assert(unit == "player" and power == 0 and unmodified == false)
    secretOpacity = setmetatable({ value = percent < curve.threshold and 1 or 0 }, getmetatable(secret))
    return secretOpacity
end
mana = secret
m_utilsLowManaThreshold:SetValue(70)
assert(warning:IsShown() and rawequal(warning.alpha, secretOpacity) and secretOpacity.value == 1,
    "Restricted mana below 70% did not drive the warning opacity")
warning.scripts.OnUpdate(warning, 0.7)
assert(rawequal(warning.alpha, secretOpacity), "Pulse overwrote secret opacity")
percent = 0.70
fire("UNIT_POWER_UPDATE", "player", "MANA")
assert(rawequal(warning.alpha, secretOpacity) and secretOpacity.value == 0,
    "Warning opacity did not clear at the threshold")
assert(curveCount == 1, "Power events recreated the threshold curve")
m_utilsLowManaThreshold:SetValue(80)
assert(curveCount == 2 and secretOpacity.value == 1, "Threshold change did not update the curve")
mana = 19
maximum = secret
fire("UNIT_MAXPOWER", "player")
assert(rawequal(warning.alpha, secretOpacity), "Secret maximum mana did not use the curve")
UnitPowerPercent, C_CurveUtil, Enum = oldPercent, oldCurve, oldEnum
maximum = 100
m_utilsLowManaThreshold:SetValue(20)
assert(warning.alpha == 1, "Readable mana did not restore ordinary opacity")
issecretvalue = oldSecret
maximum = 0
fire("UNIT_MAXPOWER", "player")
assert(not warning:IsShown())
maximum = 100
powerType = 1
fire("UNIT_DISPLAYPOWER", "player")
assert(not warning:IsShown(), "Warning appeared while using rage")
powerType = 0
fire("UNIT_DISPLAYPOWER", "player")
assert(warning:IsShown())
dead = true
fire("PLAYER_DEAD")
assert(not warning:IsShown())
fire("PLAYER_ENTERING_WORLD")
assert(not warning:IsShown())
dead = false
fire("PLAYER_UNGHOST")
assert(warning:IsShown())
mana = 25
fire("UNIT_POWER_UPDATE", "player")
assert(not warning:IsShown())
m_utilsLowManaThreshold:SetValue(30)
assert(mod.db.lowManaThreshold == 30 and warning:IsShown(), "Threshold change did not apply immediately")
toggle(m_utilsLowManaEnabled, false)
assert(not warning:IsShown())
toggle(m_utilsLowManaEnabled, true)
assert(warning:IsShown())
assert(addon:DisableModule("m_userinterface", true))
assert(not warning:IsShown() and next(mod._eventFrame.events) == nil)
assert(addon:EnableModule("m_userinterface", true))
assert(mod.manaWarning == warning and warning:IsShown(), "Re-enable duplicated or lost the warning")
toggle(m_utilsLowManaEnabled, false)
-- Automatic /oom works without the overlay, once per episode and at most every 30 seconds.
local oldEmote, oldTime = DoEmote, GetTime
local emotes, now = 0, 0
DoEmote = function(token)
    assert(token == "OOM")
    emotes = emotes + 1
end
GetTime = function() return now end
assert(not m_utilsLowManaEmote:GetChecked(), "Automatic /oom must default off")
fire("UNIT_POWER_UPDATE", "player")
assert(emotes == 0)
mana = 30
toggle(m_utilsLowManaEmote, true)
assert(mod.db.lowManaEmote and emotes == 0, "Emote fired at the exact threshold")
mana = 29
fire("UNIT_POWER_UPDATE", "target")
assert(emotes == 0, "Target mana triggered /oom")
fire("UNIT_POWER_UPDATE", "player")
assert(emotes == 1 and not warning:IsShown(), "Emote required or enabled the overlay")
now = 31
fire("UNIT_POWER_UPDATE", "player")
assert(emotes == 1, "Emote repeated while mana remained low")
mana = 30
fire("UNIT_POWER_UPDATE", "player")
mana = 29
fire("UNIT_POWER_UPDATE", "player")
assert(emotes == 2, "Emote did not rearm after mana recovered")
mana = 30
fire("UNIT_POWER_UPDATE", "player")
now = 40
mana = 29
fire("UNIT_POWER_UPDATE", "player")
assert(emotes == 2, "Emote ignored the cooldown")
now = 61
fire("UNIT_POWER_UPDATE", "player")
assert(emotes == 2, "Cooldown expiry repeated the same low-mana episode")
mana = 30
fire("UNIT_POWER_UPDATE", "player")
mana = 29
fire("UNIT_POWER_UPDATE", "player")
assert(emotes == 3, "Emote failed at the cooldown boundary")

-- Death, non-mana resources, restricted values, and disabled settings stay silent.
now = 100
dead = true
fire("PLAYER_DEAD")
assert(emotes == 3)
dead = false
powerType = 1
fire("UNIT_DISPLAYPOWER", "player")
assert(emotes == 3)
powerType = 0
issecretvalue = function(value) return rawequal(value, secret) end
mana = secret
fire("UNIT_POWER_UPDATE", "player")
assert(emotes == 3, "Restricted mana triggered /oom")
mana, maximum = 29, secret
fire("UNIT_MAXPOWER", "player")
assert(emotes == 3, "Restricted maximum mana triggered /oom")
maximum = 100
issecretvalue = oldSecret
assert(addon:DisableModule("m_userinterface", true))
mod:UpdateManaWarning()
assert(emotes == 3, "Disabled module triggered /oom")
toggle(m_utilsLowManaEmote, false)
assert(addon:EnableModule("m_userinterface", true))
fire("UNIT_POWER_UPDATE", "player")
assert(emotes == 3 and mod.db.lowManaEmote == false, "Disabled option triggered /oom")

-- Intensity scales the pulse, and hovering previews it without low mana or /oom.
local intensity = m_utilsLowManaIntensity
assert(mod.db.lowManaIntensity == 100, "Intensity must preserve the existing warning by default")
mana = 100
intensity.scripts.OnEnter(intensity)
assert(warning:IsShown() and warning.alpha == 1, "Intensity preview required low mana or an enabled warning")
intensity:SetValue(25)
assert(mod.db.lowManaIntensity == 50)
assert(math.abs(warning.texture.alpha - 0.175) < 0.00001, "Intensity did not update the preview immediately")
warning.scripts.OnUpdate(warning, 0.7)
assert(math.abs(warning.texture.alpha - 0.45) < 0.00001, "Intensity did not scale the pulse peak")
intensity:SetValue(0)
assert(warning.texture.alpha == 0, "Zero intensity was not transparent")
intensity:SetValue(100)
assert(mod.db.lowManaIntensity == 200 and warning.texture.alpha == 1,
    "Maximum intensity did not double the old strength and clamp opacity")
warning.scripts.OnUpdate(warning, 0.7)
assert(math.abs(warning.texture.alpha - 0.7) < 0.00001, "Maximum intensity did not double the pulse minimum")
intensity:SetValue(50)
assert(mod.db.lowManaIntensity == 100, "Midpoint did not preserve the original strength")
intensity.scripts.OnLeave(intensity)
assert(not warning:IsShown() and not mod.previewManaWarning, "Leaving the slider did not stop the preview")
assert(emotes == 3, "Preview triggered /oom")
intensity.scripts.OnEnter(intensity)
intensity.scripts.OnHide(intensity)
assert(not warning:IsShown() and not mod.previewManaWarning, "Closing settings did not stop the preview")

-- Leaving the preview restores the real warning, including restricted opacity.
mana = 29
toggle(m_utilsLowManaEnabled, true)
intensity:SetValue(25)
assert(math.abs(warning.texture.alpha - 0.175) < 0.00001)
intensity.scripts.OnEnter(intensity)
intensity.scripts.OnLeave(intensity)
assert(warning:IsShown(), "Ending preview hid the real low-mana warning")
issecretvalue = function(value) return rawequal(value, secret) end
UnitPowerPercent, C_CurveUtil, Enum = function() return secret end, {
    CreateCurve = function()
        return { SetType = function() end, AddPoint = function() end }
    end,
}, { LuaCurveType = { Step = 1 } }
mana = secret
fire("UNIT_POWER_UPDATE", "player")
assert(rawequal(warning.alpha, secret), "Intensity overwrote restricted opacity")
intensity.scripts.OnEnter(intensity)
assert(warning.alpha == 1, "Restricted mana prevented the preview")
intensity.scripts.OnLeave(intensity)
assert(rawequal(warning.alpha, secret), "Ending preview did not restore restricted opacity")
UnitPowerPercent, C_CurveUtil, Enum = oldPercent, oldCurve, oldEnum
issecretvalue = oldSecret
mana = 100
intensity.scripts.OnEnter(intensity)
assert(addon:DisableModule("m_userinterface", true))
assert(not warning:IsShown() and not mod.previewManaWarning, "Disabling left the preview visible")
toggle(m_utilsLowManaEnabled, false)
intensity:SetValue(50)
assert(addon:EnableModule("m_userinterface", true))
DoEmote, GetTime = oldEmote, oldTime
UnitPower, UnitPowerMax, UnitPowerType, UnitIsDeadOrGhost = oldPower, oldMax, oldType, oldDead
