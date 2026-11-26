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
assert(addon:DisableModule("m_frames", true))
assertDefault(player, 0.1, 0.7, 0.2, 0.75)
assertDefault(target, 0.2, 0.6, 0.3, 0.9)
target:SetStatusBarColor(0.3, 0.8, 0.1, 0.7)
toggle(m_utilsFramesTarget, false)
assertDefault(target, 0.3, 0.8, 0.1, 0.7)
assert(addon:EnableModule("m_frames", true))
assertClass(player, "WARRIOR")
assertDefault(target, 0.3, 0.8, 0.1, 0.7)
toggle(m_utilsFramesTarget, true)
assertClass(target, "PRIEST")
assert(addon:DisableModule("m_frames", true))
assertDefault(target, 0.3, 0.8, 0.1, 0.7)
assert(addon:EnableModule("m_frames", true))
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
assert(addon:DisableModule("m_frames", true))
assertColor(alternate, 0.3, 0.6, 0.9, 0.5)
assert(alternate:IsStatusBarDesaturated())
assert(alternate.unit == "player" and nested.unit == "target")
assert(addon:EnableModule("m_frames", true))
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
