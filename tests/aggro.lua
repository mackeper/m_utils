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
UnitIsUnit = function(a, b)
    if a == b then return true end
    local ua, ub = Resolve(a), Resolve(b)
    return ua ~= nil and ua == ub
end
UnitThreatSituation = function(unit, mob)
    if unit ~= "player" or not Resolve(mob) then return nil end
    return 3
end
UnitThreatLeadSituation = function(unit, mob)
    if unit ~= "player" or not Resolve(mob) then return nil end
    return 0
end
UnitThreatPercentageOfLead = function(unit, mob)
    if unit ~= "player" or not Resolve(mob) then return nil end
    return 0
end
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
        plate.UnitFrame.healthBar = CreateFrame("StatusBar", nil, plate.UnitFrame)
        plateByUnit[unit] = plate
    end
    return plateByUnit[unit]
end
for i = 1, 8 do plates[i] = Plate("nameplate" .. i) end
C_NamePlate = { GetNamePlates = function() return plates end, GetNamePlateForUnit = Plate }

assert(not mod.enabled and not mod.display, "Saved aggro opt-out was ignored")
local includeSelf = m_utilsAggroIncludeSelf
local portraits, highlights = m_utilsAggroShowPortraits, m_utilsAggroHighlightOthers
local threat = m_utilsAggroShowThreat
assert(not includeSelf:GetChecked(), "Include yourself should default to disabled")
assert(not portraits:GetChecked() and not highlights:GetChecked(), "Portraits and highlights should default to disabled")
assert(threat:GetChecked(), "Nameplate threat should default to enabled")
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
assert(mod.display.template == nil and mod.display.backdrop == nil,
    "Party aggro panel should have no background or border")
local firstMarker = assert(mod.markers[Plate("nameplate1")])
assert(firstMarker:IsShown() and firstMarker.label.text == "! Attacking Tank")
assert(firstMarker.template == nil, "Party aggro highlight should be text-only without a backdrop")
assert(firstMarker.point[2] == Plate("nameplate1").UnitFrame and firstMarker.mouseEnabled == false)
assert(not mod.markers[Plate("nameplate2")], "An enemy attacking you was flagged")
assert(firstMarker.width == 140 and firstMarker.label.width == 132, "Warning marker was not narrowed")
assert(firstMarker.point[5] == 0, "Warning marker was not moved down to the nameplate")
assert(firstMarker.arrow.textureID == "Interface\\AddOns\\m_utils\\Textures\\AggroChevron",
    "Party warning did not use the custom chevron")
assert(firstMarker.arrow.width == 48 and firstMarker.arrow.height == 24)
assert(firstMarker.arrow.point[1] == "BOTTOM" and firstMarker.arrow.point[2] == firstMarker
    and firstMarker.arrow.point[3] == "TOP", "Chevron was not above the attacking text")
firstMarker.scripts.OnUpdate(firstMarker, 0.25)
assert(math.abs(firstMarker.arrow.alpha - 0.55) < 0.00001, "New party warning did not pulse")
mod:UpdateTargets()
assert(firstMarker.pulseElapsed == 0.25, "Polling restarted the chevron pulse")
firstMarker.scripts.OnUpdate(firstMarker, 0.75)
assert(firstMarker.arrow.alpha == 1 and not firstMarker.scripts.OnUpdate,
    "Chevron did not settle after its brief pulse")
local firstThreat = assert(mod.threatMarkers[Plate("nameplate2")])
assert(firstThreat:IsShown() and firstThreat.label.text == "OK", "Safe lead badge was missing")
assert(firstThreat.point[1] == "BOTTOM" and firstThreat.point[2] == Plate("nameplate2").UnitFrame
    and firstThreat.point[3] == "TOP" and firstThreat.point[4] == 0 and firstThreat.point[5] == 0,
    "Threat label was not centered above the nameplate at the party warning position")
assert(firstThreat.mouseEnabled == false, "Threat label intercepted nameplate clicks")
threat:SetChecked(false)
threat.scripts.OnClick(threat)
assert(mod.db.showThreat == false and not firstThreat:IsShown(), "Disabling nameplate threat left its badge visible")
fire("UNIT_THREAT_SITUATION_UPDATE")
assert(not firstThreat:IsShown() and firstMarker:IsShown() and mod.display:IsShown(),
    "Threat toggle affected party highlights/portraits or polling restored a disabled badge")
threat:SetChecked(true)
threat.scripts.OnClick(threat)
assert(firstThreat:IsShown(), "Re-enabling nameplate threat did not refresh its badge")
local unitFrame = Plate("nameplate2").UnitFrame
local healthBar = unitFrame.healthBar
unitFrame.healthBar = nil
fire("UNIT_THREAT_SITUATION_UPDATE")
assert(firstThreat.point[2] == unitFrame, "Missing health bar changed the unit frame anchor")
Plate("nameplate2").UnitFrame = nil
fire("UNIT_THREAT_SITUATION_UPDATE")
assert(firstThreat.point[2] == Plate("nameplate2"), "Missing unit frame did not fall back to the nameplate")
Plate("nameplate2").UnitFrame, unitFrame.healthBar = unitFrame, healthBar
fire("UNIT_THREAT_SITUATION_UPDATE")
assert(firstThreat.point[2] == unitFrame, "Restored health bar changed the unit frame anchor")
local leadState = UnitThreatLeadSituation
UnitThreatLeadSituation = function() return 2 end
fire("UNIT_THREAT_SITUATION_UPDATE")
assert(firstThreat.label.text == "!!", "Dangerous lead state was not shown")
UnitThreatLeadSituation = function() return 3 end
fire("UNIT_THREAT_SITUATION_UPDATE")
assert(firstThreat.label.text == "OK", "Secure threat status should override a fresh-pull lead")
UnitThreatLeadSituation = leadState
fire("UNIT_THREAT_SITUATION_UPDATE")
assert(firstThreat.label.text == "OK", "Lead badge did not recover")
portraits:SetChecked(false)
portraits.scripts.OnClick(portraits)
assert(not mod.display:IsShown() and firstMarker:IsShown() and mod.updater:IsShown(),
    "Nameplate-only mode stopped tracking or hid the marker")
highlights:SetChecked(false)
highlights.scripts.OnClick(highlights)
assert(not firstMarker:IsShown(), "Disabling nameplate highlights left a marker")
assert(firstThreat:IsShown(), "Disabling other-party highlights removed your threat label")
includeSelf:SetChecked(false)
includeSelf.scripts.OnClick(includeSelf)
assert(firstThreat:IsShown() and not firstMarker:IsShown() and not mod.display:IsShown(),
    "Threat-only tracking depended on Include yourself, highlights or portraits")
includeSelf:SetChecked(true)
includeSelf.scripts.OnClick(includeSelf)
highlights:SetChecked(true)
highlights.scripts.OnClick(highlights)
assert(firstMarker:IsShown())
portraits:SetChecked(true)
portraits.scripts.OnClick(portraits)
assert(mod.entries[1].guid == "Creature-2" and mod.entries[1].targetName == "Me")
assert(mod.entries[2].guid == "Creature-1" and mod.entries[2].targetName == "Tank")
assert(mod.icons[1].texture.portraitGUID == mod.entries[1].guid)
assert(mod.icons[1].entry.targetName == "Me")
assert(mod.icons[1].targetName.text == "Me" and mod.icons[2].targetName.text == "Tank",
    "Portraits did not show the targeted party member's name")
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
assert(firstThreat:IsShown(), "Excluding yourself hid the threat label for mobs attacking you")
includeSelf:SetChecked(true)
includeSelf.scripts.OnClick(includeSelf)
assert(#mod.entries == 2, "Including yourself did not update the panel immediately")
mod.icons[1].scripts.OnEnter(mod.icons[1])
assert(tooltipTitle == "Raider" and tooltipLine == "Target: Me")

units.nameplate1.target = units.party2
fire("UNIT_TARGET", "nameplate1")
assert(mod.entries[1].targetName == "Healer", "Enemy target changes were not reflected")
assert(mod.icons[1].targetName.text == "Healer", "Portrait retained a stale party member name")
assert(mod.icons[1].texture.portraitGUID == "Creature-1", "Reused portrait retained the previous mob")
assert(tooltipLine == "Target: Healer", "Hovered portrait retained a stale target")
assert(firstMarker.label.text == "! Attacking Healer")
assert(firstMarker.pulseElapsed == 0 and firstMarker.scripts.OnUpdate,
    "Switching party targets did not restart the chevron pulse")
mod.icons[1].scripts.OnLeave(mod.icons[1])
units.nameplate1.target = units.player
fire("UNIT_TARGET", "nameplate1")
assert(not firstMarker:IsShown(), "Recovering aggro did not clear the marker")
assert(not firstMarker.scripts.OnUpdate and firstMarker.arrow.alpha == 1,
    "Hidden chevron kept animating")
assert(mod.threatMarkers[Plate("nameplate1")]:IsShown()
    and mod.threatMarkers[Plate("nameplate1")].label.text == "100%",
    "Recovering aggro did not show your hold on your target")
local pctLookup = UnitThreatPercentageOfLead
UnitThreatPercentageOfLead = function(unit, mob)
    if unit ~= "player" or not Resolve(mob) then return nil end
    return 125
end
fire("UNIT_THREAT_LIST_UPDATE")
assert(mod.threatMarkers[Plate("nameplate1")].label.text == "27%", "Hold percentage was not estimated")
local percentage = mod.threatMarkers[Plate("nameplate1")]
assert(percentage.point[2] == Plate("nameplate1").UnitFrame
    and percentage.point[1] == "BOTTOM" and percentage.point[3] == "TOP"
    and percentage.point[4] == 0 and percentage.point[5] == 0,
    "Percentage text was not centered above the nameplate at the party warning position")
UnitThreatPercentageOfLead = pctLookup
fire("UNIT_THREAT_LIST_UPDATE")
units.nameplate1.target = units.party2
fire("UNIT_TARGET", "nameplate1")
assert(firstMarker:IsShown() and mod.markers[Plate("nameplate1")] == firstMarker)
assert(not mod.threatMarkers[Plate("nameplate1")]:IsShown(), "Threat label lingered after the mob retargeted")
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
assert(not firstThreat:IsShown(), "Threat label lingered after an enemy left your target")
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
assert(mod.threatMarkers[Plate("nameplate9")]:IsShown(), "New nameplate did not get a threat label")
local leadLookup = UnitThreatLeadSituation
UnitThreatLeadSituation = nil
fire("UNIT_THREAT_SITUATION_UPDATE")
assert(not mod.threatMarkers[Plate("nameplate9")]:IsShown(), "Missing lead API left a stale label")
UnitThreatLeadSituation = leadLookup
fire("UNIT_THREAT_SITUATION_UPDATE")
assert(mod.threatMarkers[Plate("nameplate9")]:IsShown(), "Lead badge did not return with the API")
local stateLookup = UnitThreatLeadSituation
local secretState = {}
issecretvalue = function(value) return value == secretState end
UnitThreatLeadSituation = function() return secretState end
fire("UNIT_THREAT_SITUATION_UPDATE")
assert(not mod.threatMarkers[Plate("nameplate9")]:IsShown(), "Secret lead state was used in Lua comparisons")
UnitThreatLeadSituation, issecretvalue = stateLookup, nil
fire("UNIT_THREAT_SITUATION_UPDATE")
assert(mod.threatMarkers[Plate("nameplate9")]:IsShown())
units.nameplate9.combat = false
fire("PLAYER_REGEN_ENABLED")
assert(not mod.display:IsShown(), "Out-of-combat enemies remained listed")
assert(not mod.threatMarkers[Plate("nameplate9")]:IsShown(), "Out-of-combat enemy kept a threat label")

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
assert(not mod.threatMarkers[Plate("nameplate1")]:IsShown(), "Dead player kept a threat label")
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
for _, threat in pairs(mod.threatMarkers) do assert(not threat:IsShown(), "Disabled module left a threat label") end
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
threat:SetChecked(false)
threat.scripts.OnClick(threat)
GameTooltip.SetText, GameTooltip.AddLine = oldTooltipText, oldTooltipLine
