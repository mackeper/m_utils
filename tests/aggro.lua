local test = ...
local mod, addon, fire = test.mod, test.addon, test.fire
local units = {
    player = { guid = "Player-Me", name = "Me" },
    party1 = { guid = "Player-Tank", name = "Tank" },
    party2 = { guid = "Player-Healer", name = "Healer" },
    pet = { guid = "Pet-Me", name = "Pet" },
    raid1 = { guid = "Player-Outsider", name = "Outsider" },
}
local function Resolve(token)
    if units[token] then return units[token] end
    if token:sub(-6) == "target" then
        local owner = Resolve(token:sub(1, -7))
        return owner and owner.target
    end
end
UnitExists = function(token) return Resolve(token) ~= nil end
UnitGUID = function(token) local unit = Resolve(token); return unit and unit.guid end
SetPortraitTexture = function(texture, token)
    assert(UnitExists(token), "Portrait requested for an unavailable unit")
    texture.portraitGUID, texture.portraitUnit = UnitGUID(token), token
end
UnitName = function(token) local unit = Resolve(token); return unit and unit.name end
UnitIsDeadOrGhost = function(token) local unit = Resolve(token); return unit and unit.dead or false end
UnitCanAttack = function(player, token)
    assert(player == "player")
    local unit = Resolve(token)
    return unit and unit.hostile or false
end
UnitAffectingCombat = function(token) local unit = Resolve(token); return unit and unit.combat or false end
local function Enemy(guid, target)
    return { guid = guid, name = "Raider", hostile = true, combat = true, target = target }
end
units.nameplate1 = Enemy("Creature-1", units.party1)
units.nameplate2 = Enemy("Creature-2", units.player)
units.nameplate3 = Enemy("Creature-3", units.raid1)
units.nameplate4 = Enemy("Creature-4", units.pet)
units.nameplate5 = Enemy("Creature-5", units.party1)
units.nameplate5.combat = false
units.nameplate6 = Enemy("Creature-6", units.party1)
units.nameplate6.hostile = false
units.nameplate7 = Enemy("Creature-7", units.party1)
units.nameplate7.dead = true
units.nameplate8 = Enemy("Creature-8", nil)
units.target = units.nameplate1
units.party1.target = units.nameplate2
local plates = {}
local plateByUnit = {}
local function Plate(unit)
    if not plateByUnit[unit] then
        local plate = CreateFrame("Frame", nil, UIParent)
        plate.namePlateUnitToken = unit
        plate.UnitFrame = CreateFrame("Frame", nil, plate)
        plateByUnit[unit] = plate
    end
    return plateByUnit[unit]
end
for i = 1, 8 do plates[i] = Plate("nameplate" .. i) end
C_NamePlate = { GetNamePlates = function() return plates end, GetNamePlateForUnit = Plate }

assert(not mod.enabled and not mod.display, "Aggro tracking should be opt-in")
local includeSelf = m_utilsAggroIncludeSelf
local portraits, highlights = m_utilsAggroShowPortraits, m_utilsAggroHighlightOthers
assert(includeSelf:GetChecked(), "Include yourself should default to enabled")
assert(portraits:GetChecked() and highlights:GetChecked(), "Portraits and highlights should default to enabled")
portraits:SetChecked(false)
portraits.scripts.OnClick(portraits)
highlights:SetChecked(false)
highlights.scripts.OnClick(highlights)
assert(not mod.enabled and not mod.display, "Configuring markers enabled the module")
portraits:SetChecked(true)
portraits.scripts.OnClick(portraits)
highlights:SetChecked(true)
highlights.scripts.OnClick(highlights)
includeSelf:SetChecked(false)
includeSelf.scripts.OnClick(includeSelf)
assert(mod.db.includeSelf == false and not mod.enabled and not mod.display)
includeSelf:SetChecked(true)
includeSelf.scripts.OnClick(includeSelf)
assert(addon:EnableModule("m_aggro"))
assert(mod.display:IsShown() and #mod.entries == 2)
local firstMarker = assert(mod.markers[Plate("nameplate1")])
assert(firstMarker:IsShown() and firstMarker.label.text == "! Attacking Tank")
assert(firstMarker.point[2] == Plate("nameplate1").UnitFrame and firstMarker.mouseEnabled == false)
assert(not mod.markers[Plate("nameplate2")], "An enemy attacking you was flagged")
portraits:SetChecked(false)
portraits.scripts.OnClick(portraits)
assert(not mod.display:IsShown() and firstMarker:IsShown() and mod.updater:IsShown(),
    "Nameplate-only mode stopped tracking or hid the marker")
highlights:SetChecked(false)
highlights.scripts.OnClick(highlights)
assert(not firstMarker:IsShown(), "Disabling nameplate highlights left a marker")
highlights:SetChecked(true)
highlights.scripts.OnClick(highlights)
assert(firstMarker:IsShown())
portraits:SetChecked(true)
portraits.scripts.OnClick(portraits)
assert(mod.entries[1].guid == "Creature-2" and mod.entries[1].targetName == "Me")
assert(mod.entries[2].guid == "Creature-1" and mod.entries[2].targetName == "Tank")
assert(mod.icons[1].texture.portraitGUID == mod.entries[1].guid)
assert(mod.icons[1].entry.targetName == "Me")
assert(mod.icons[1].width == 48 and mod.icons[1].height == 48)
local tooltipTitle, tooltipLine
local oldTooltipText, oldTooltipLine = GameTooltip.SetText, GameTooltip.AddLine
GameTooltip.SetText = function(_, text) tooltipTitle = text end
GameTooltip.AddLine = function(_, text) tooltipLine = text end
assert(mod.title.text == "Party aggro (2)")
assert(mod.display.movable and mod.display.clamped)
includeSelf:SetChecked(false)
includeSelf.scripts.OnClick(includeSelf)
assert(#mod.entries == 1 and mod.entries[1].targetName == "Tank",
    "Excluding yourself removed party aggro or retained player aggro")
includeSelf:SetChecked(true)
includeSelf.scripts.OnClick(includeSelf)
assert(#mod.entries == 2, "Including yourself did not update the panel immediately")
mod.icons[1].scripts.OnEnter(mod.icons[1])
assert(tooltipTitle == "Raider" and tooltipLine == "Target: Me")

units.nameplate1.target = units.party2
fire("UNIT_TARGET", "nameplate1")
assert(mod.entries[1].targetName == "Healer", "Enemy target changes were not reflected")
assert(mod.icons[1].texture.portraitGUID == "Creature-1", "Reused portrait retained the previous mob")
assert(tooltipLine == "Target: Healer", "Hovered portrait retained a stale target")
assert(firstMarker.label.text == "! Attacking Healer")
mod.icons[1].scripts.OnLeave(mod.icons[1])
units.nameplate1.target = units.player
fire("UNIT_TARGET", "nameplate1")
assert(not firstMarker:IsShown(), "Recovering aggro did not clear the marker")
units.nameplate1.target = units.party2
fire("UNIT_TARGET", "nameplate1")
assert(firstMarker:IsShown() and mod.markers[Plate("nameplate1")] == firstMarker)
local plateLookup = C_NamePlate.GetNamePlateForUnit
C_NamePlate.GetNamePlateForUnit = nil
fire("UNIT_TARGET", "nameplate1")
assert(not firstMarker:IsShown(), "Missing nameplate API left stale markers")
C_NamePlate.GetNamePlateForUnit = plateLookup
fire("UNIT_TARGET", "nameplate1")
assert(firstMarker:IsShown())
units.nameplate2.target = units.raid1
fire("UNIT_TARGET", "nameplate2")
assert(#mod.entries == 1 and not mod.icons[2]:IsShown(), "Outsider target left a stale portrait")
units.party2.dead = true
fire("GROUP_ROSTER_UPDATE")
assert(#mod.entries == 0 and not mod.display:IsShown(), "Dead party members were still listed")
assert(not firstMarker:IsShown(), "Dead target left a stale marker")
assert(mod.updater:IsShown(), "Empty panel stopped its discovery updater")
units.party2.dead = false
mod.updater.scripts.OnUpdate(mod.updater, 0.1)
assert(not mod.display:IsShown())
mod.updater.scripts.OnUpdate(mod.updater, 0.15)
assert(mod.display:IsShown(), "Polling did not discover targets while the panel was hidden")

fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
assert(not firstMarker:IsShown(), "Removed nameplate left a marker despite target alias still existing")
assert(#mod.entries == 1, "Removing a plate lost an enemy still exposed as your target")
units.target = nil
mod.updater.scripts.OnUpdate(mod.updater, 0.25)
assert(#mod.entries == 0, "An enemy without an available unit reference stayed visible")
units.nameplate9 = Enemy("Creature-9", units.player)
fire("NAME_PLATE_UNIT_ADDED", "nameplate9")
assert(#mod.entries == 1 and mod.entries[1].guid == "Creature-9")
units.nameplate9.combat = false
fire("PLAYER_REGEN_ENABLED")
assert(not mod.display:IsShown(), "Out-of-combat enemies remained listed")

-- Party targets work even when no nameplates are visible.
plates = {}
units.nameplate2.target = units.party1
fire("PLAYER_ENTERING_WORLD")
assert(#mod.entries == 1 and mod.entries[1].guid == "Creature-2")
units.party1.target = nil
units.focus = units.party2
units.party2.target = units.nameplate2
fire("PLAYER_TARGET_CHANGED")
assert(#mod.entries == 1, "A focused party member's target was not inspected")
units.focus, units.party2.target = nil, nil
units.mouseover = units.nameplate2
fire("UPDATE_MOUSEOVER_UNIT")
assert(#mod.entries == 1)
units.mouseover = nil
units.boss1 = units.nameplate2
fire("UNIT_TARGET", "boss1")
assert(#mod.entries == 1)
units.boss1 = nil
fire("UNIT_TARGET", "boss1")
assert(#mod.entries == 0)

-- Long lists scroll; distinct same-name mobs are not merged.
for i = 1, 24 do
    units["nameplate" .. i] = Enemy("Creature-Pack-" .. i, units.player)
    fire("NAME_PLATE_UNIT_ADDED", "nameplate" .. i)
end
assert(#mod.entries == 24 and mod.content.height == 204 and mod.scroll.height == 152)
assert(mod.icons[24]:IsShown())
assert(not firstMarker:IsShown(), "Recycled nameplate retained a previous enemy's warning")
units.nameplate1.target = units.party1
fire("UNIT_TARGET", "nameplate1")
assert(firstMarker:IsShown() and firstMarker.guid == "Creature-Pack-1")
units.nameplate1.target = units.player
fire("UNIT_TARGET", "nameplate1")
assert(not firstMarker:IsShown())
assert(mod.icons[7].point[2] == 0 and mod.icons[7].point[3] == -52, "Portraits did not wrap after six columns")
for i = 3, 24 do units["nameplate" .. i].dead = true end
fire("UNIT_HEALTH", "nameplate3")
assert(#mod.entries == 2 and not mod.icons[3]:IsShown() and mod.content.height == 48)
units.player.dead = true
fire("UNIT_FLAGS", "player")
assert(#mod.entries == 0, "Enemies targeting a dead player remained listed")
units.player.dead = false
fire("UNIT_FLAGS", "player")
assert(#mod.entries == 2)

mod.handle.scripts.OnDragStart()
assert(mod.dragging and mod.display.moving)
mod.display.centerX, mod.display.centerY = 1100, 700
mod.handle.scripts.OnDragStop()
assert(not mod.dragging and not mod.display.moving)
assert(mod.db.position.x == 140 and mod.db.position.y == 160)
assert(mod.display.point[4] == 140 and mod.display.point[5] == 160)
mod.handle.scripts.OnDragStart()
units.nameplate1.dead, units.nameplate2.dead = true, true
fire("UNIT_HEALTH", "nameplate1")
assert(not mod.display:IsShown() and not mod.dragging and not mod.display.moving)

local originalDisplay, originalUpdater = mod.display, mod.updater
assert(addon:DisableModule("m_aggro"))
assert(not mod.display:IsShown() and not mod.updater:IsShown())
assert(not mod.updater.scripts.OnUpdate and next(mod._handlers) == nil)
for _, marker in pairs(mod.markers) do assert(not marker:IsShown(), "Disabled module left a nameplate marker") end
units.nameplate1.dead = false
plates = { Plate("nameplate1") }
fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(#mod.entries == 0, "Disabled module processed nameplates")
assert(addon:EnableModule("m_aggro"))
assert(mod.display == originalDisplay and mod.updater == originalUpdater)
assert(mod.display:IsShown() and #mod.entries == 1, "Re-enable failed to seed existing nameplates")
assert(mod.display.point[4] == 140 and mod.display.point[5] == 160)
includeSelf:SetChecked(false)
includeSelf.scripts.OnClick(includeSelf)
assert(not mod.display:IsShown() and #mod.entries == 0)
portraits:SetChecked(false)
portraits.scripts.OnClick(portraits)
highlights:SetChecked(false)
highlights.scripts.OnClick(highlights)
GameTooltip.SetText, GameTooltip.AddLine = oldTooltipText, oldTooltipLine
