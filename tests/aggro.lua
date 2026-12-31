local test = ...
local mod, addon = test.mod, test.addon
-- Events are combined, so each one here is followed by the redraw it asked for.
local function fire(...)
    test.fire(...)
    local update = mod.updater and mod.updater.scripts.OnUpdate
    if update then update(mod.updater, 0.1) end
end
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
-- Per-mob threat fixtures. Status reflects whichever unit currently has aggro
-- so the old unconditional "the player tanks everything" fixture cannot mask a
-- handoff. threatByGuid feeds the detailed threat mock below.
local threatByGuid, threatReads = {}, {}
local function AggroHolder(enemy)
    return enemy ~= nil and enemy.target == units.player
end
UnitThreatSituation = function(unit, mob)
    if unit ~= "player" then return nil end
    local enemy = Resolve(mob)
    if not enemy then return nil end
    return AggroHolder(enemy) and 3 or 0
end
UnitThreatLeadSituation = function(unit, mob)
    if unit ~= "player" then return nil end
    local enemy = Resolve(mob)
    if not enemy then return nil end
    return AggroHolder(enemy) and 0 or 2
end
UnitThreatPercentageOfLead = function(unit, mob)
    if unit ~= "player" or not Resolve(mob) then return nil end
    return 0
end
UnitDetailedThreatSituation = function(subject, mob)
    local enemy = Resolve(mob)
    threatReads[#threatReads + 1] = { subject = subject, mob = mob, guid = enemy and enemy.guid }
    local data = enemy and threatByGuid[enemy.guid]
    local segment = data and data[subject]
    if not segment then return nil end
    return segment.tanking, segment.status, segment.scaled, segment.raw
end
local function Segment(tanking, status, scaled, raw)
    return { tanking = tanking, status = status, scaled = scaled, raw = raw }
end
local function SetThreat(enemy, player, pet)
    threatByGuid[enemy.guid] = { player = player, pet = pet }
end
local function ThreatRead(guid, subject)
    local found
    for _, read in ipairs(threatReads) do
        if read.guid == guid and read.subject == subject then found = read end
    end
    return found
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
do
    local originalGUID, originalSecret = UnitGUID, issecretvalue
    local secret = {}
    issecretvalue = function(value) return value == secret end
    UnitGUID = function(unit)
        if unit == "party2" or unit == "nameplate3target" then return secret end
        if unit == "nameplate4" then return secret end
        if unit == "nameplate4target" then return originalGUID("party1") end
        return originalGUID(unit)
    end
    local entries = mod:CollectTargets()
    for _, entry in ipairs(entries) do
        assert(entry.guid ~= secret and entry.targetGUID ~= secret,
            "Restricted GUID entered the portrait collection")
    end
    assert(#entries == 2, "Restricted GUID suppressed readable entries")
    fire("UNIT_TARGET", "nameplate3")
    assert(#mod.entries == 2, "Restricted GUID interrupted the shared refresh")
    assert(mod.threatMarkers[Plate("nameplate2")]:IsShown(),
        "Restricted GUID interrupted nameplate threat refresh")
    UnitGUID, issecretvalue = originalGUID, originalSecret
end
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
    and mod.threatMarkers[Plate("nameplate1")].label.text == "Hold 100%",
    "Recovering aggro did not show your hold on your target")
local pctLookup = UnitThreatPercentageOfLead
UnitThreatPercentageOfLead = function(unit, mob)
    if unit ~= "player" or not Resolve(mob) then return nil end
    return 125
end
fire("UNIT_THREAT_LIST_UPDATE")
assert(mod.threatMarkers[Plate("nameplate1")].label.text == "Hold 27%", "Hold percentage was not estimated")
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
assert(not mod.threatMarkers[Plate("nameplate1")]:IsShown(),
    "Threat label lingered after the mob retargeted with no usable player threat")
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

-- Focused threat scenarios (FR-01 to FR-06). The module is enabled here with
-- portraits, party highlights, and Include yourself disabled, matching the
-- default threat-only configuration.
threat:SetChecked(true)
threat.scripts.OnClick(threat)
assert(mod.db.showThreat == true)

local function Refresh(event, unit)
    threatReads = {}
    fire(event or "UNIT_THREAT_SITUATION_UPDATE", unit)
end
local function Text(unit)
    local marker = mod.threatMarkers[Plate(unit)]
    if marker and marker:IsShown() then return marker.label.text end
end
local function Marker(unit)
    local marker = mod.threatMarkers[Plate(unit)]
    assert(marker and marker:IsShown(), "Missing threat badge for " .. unit)
    return marker
end
local function PetReads()
    local total = 0
    for _, read in ipairs(threatReads) do
        if read.subject == "pet" then total = total + 1 end
    end
    return total
end
local function AssertWhite(marker)
    local color = marker.label.textColor
    assert(color[1] == 1 and color[2] == 1 and color[3] == 1, "Numeric threat was not neutral white")
end
local function AssertDefaultAnchor(marker, unit)
    assert(marker.point[1] == "BOTTOM" and marker.point[2] == Plate(unit).UnitFrame
        and marker.point[3] == "TOP" and marker.point[4] == 0 and marker.point[5] == 0,
        "Threat badge was not centered above the nameplate")
end

local petFixture = units.pet
local function ResetThreatFixture()
    threatByGuid = {}
    threatReads = {}
    units.player.dead = false
    units.party1.dead = false
    units.party2.dead = false
    units.pet = petFixture
    units.pet.dead = false
    units.pet.target = units.nameplate2
    for _, enemy in ipairs({ units.nameplate1, units.nameplate2, units.nameplate3, units.nameplate4 }) do
        enemy.dead, enemy.hostile, enemy.combat = false, true, true
    end
    units.nameplate1.target = units.player
    units.nameplate2.target = units.party1
    units.nameplate3.target = units.pet
    units.nameplate4.target = units.party1
    units.target = units.nameplate1
    plates = { Plate("nameplate1"), Plate("nameplate2"), Plate("nameplate3"), Plate("nameplate4") }
    fire("PLAYER_ENTERING_WORLD")
end

-- FR-01/FR-02: numeric threat on enemies attacking another player or the pet
-- while both optional views are off, using the badge's own mob token.
ResetThreatFixture()
assert(not mod.db.showPortraits and not mod.db.highlightOthers)
SetThreat(units.nameplate1, Segment(false, 0, 62, 99))
SetThreat(units.nameplate2, Segment(false, 1, 41, 5))
SetThreat(units.nameplate3, Segment(false, 0, 0, 0))
SetThreat(units.nameplate4, Segment(false, 1, 15, 15))
Refresh()
local numeric = Marker("nameplate1")
assert(numeric.label.text == "You 62%", "Non-tanking threat did not use the third detailed return")
AssertWhite(numeric)
assert(numeric.width == 76 and numeric.height == 18 and numeric.label.width == 72
    and numeric.label.height == 16, "One numeric segment used the wrong badge size")
assert(numeric.mouseEnabled == false, "Threat badge intercepted nameplate clicks")
AssertDefaultAnchor(numeric, "nameplate1")
assert(ThreatRead(units.nameplate1.guid, "player").mob == "target",
    "Selected enemy was not read through the target unit")
assert(ThreatRead(units.nameplate2.guid, "player").mob == "nameplate2",
    "Off-target enemy was not read through its nameplate token")
assert(Text("nameplate2") == "You 41%", "Status 1 did not show the scaled threat")
assert(Text("nameplate3") == "You 0%", "Genuine 0% threat was hidden or substituted")
assert(Text("nameplate4") == "You 15%")
units.nameplate3.hostile = false
Refresh()
assert(not Text("nameplate3"), "Friendly unit received a threat badge")
units.nameplate3.hostile = true
units.nameplate3.dead = true
Refresh()
assert(not Text("nameplate3"), "Dead unit received a threat badge")
units.nameplate3.dead = false
units.nameplate3.combat = false
Refresh()
assert(not Text("nameplate3"), "Out-of-combat unit received a threat badge")
units.nameplate3.combat = true
units.player.dead = true
Refresh()
assert(not Text("nameplate1") and not Text("nameplate2"), "Dead player kept a threat badge")
units.player.dead = false
Refresh()
assert(Text("nameplate1") == "You 62%")
fire("NAME_PLATE_UNIT_REMOVED", "nameplate4")
assert(not Text("nameplate4"), "Untracked plate kept a threat badge")

-- FR-02: hold estimate, color thresholds, and aggro handoff.
ResetThreatFixture()
SetThreat(units.nameplate1, Segment(true, 3, 80, 80))
local holdLead = UnitThreatPercentageOfLead
UnitThreatPercentageOfLead = function(unit, mob)
    if unit == "player" and Resolve(mob) then return 125 end
end
Refresh()
local hold = Marker("nameplate1")
assert(hold.label.text == "Hold 27%", "Hold estimate was not converted with the existing formula")
local color = hold.label.textColor
assert(color[1] == 1 and color[2] == 1 and color[3] == 0.25, "Hold 27% did not use the yellow threshold")
UnitThreatPercentageOfLead = function(unit, mob)
    if unit == "player" and Resolve(mob) then return 0 end
end
Refresh()
assert(Text("nameplate1") == "Hold 100%", "Lead 0 did not show a secure hold")
color = Marker("nameplate1").label.textColor
assert(color[1] == 0.4 and color[2] == 1 and color[3] == 0.4, "Hold 100% did not use the green threshold")
UnitThreatPercentageOfLead = function(unit, mob)
    if unit == "player" and Resolve(mob) then return 40 end
end
Refresh()
assert(Text("nameplate1") == "Hold 0%", "Low lead did not clamp to the bottom of the hold scale")
color = Marker("nameplate1").label.textColor
assert(color[1] == 1 and color[2] == 0.2 and color[3] == 0.2, "Hold 0% did not use the red threshold")
SetThreat(units.nameplate1, Segment(false, 0, 50, 100))
UnitThreatPercentageOfLead = holdLead
Refresh()
assert(Text("nameplate1") == "You 50%", "Losing aggro did not switch from hold to scaled threat")
SetThreat(units.nameplate1, Segment(true, 3, 90, 90))
UnitThreatPercentageOfLead = function(unit, mob)
    if unit == "player" and Resolve(mob) then return 125 end
end
Refresh()
assert(Text("nameplate1") == "Hold 27%", "Gaining aggro did not switch back to the hold estimate")
UnitThreatPercentageOfLead = holdLead
Refresh()
assert(Text("nameplate1") == "Hold 100%", "Restored lead API did not recover the hold estimate")

-- FR-03: pet threat on the same mob, including an independent pet target.
ResetThreatFixture()
units.pet.target = units.nameplate4
SetThreat(units.nameplate2, Segment(false, 0, 62, 62), Segment(false, 0, 100, 100))
SetThreat(units.nameplate1, Segment(true, 3, 80, 80), Segment(false, 0, 35, 35))
local petLead = UnitThreatPercentageOfLead
UnitThreatPercentageOfLead = function(unit, mob)
    if unit == "player" and Resolve(mob) then return 125 end
end
Refresh()
assert(Text("nameplate2") == "You 62% · Pet 100%", "Player and pet threat were not joined")
assert(Marker("nameplate2").width == 132 and Marker("nameplate2").label.width == 128,
    "Two segments used the wrong badge size")
assert(ThreatRead(units.nameplate2.guid, "pet").mob == "nameplate2",
    "Pet threat used the pet's own target instead of the badge's mob token")
assert(Text("nameplate1") == "Hold 27% · Pet 35%", "Hold and pet threat were not joined")
assert(ThreatRead(units.nameplate1.guid, "pet").mob == "target",
    "Selected enemy pet threat did not use the target unit")
SetThreat(units.nameplate2, nil, Segment(false, 0, 100, 100))
Refresh()
local petOnly = Marker("nameplate2")
assert(petOnly.label.text == "Pet 100%", "Missing player threat did not leave pet-only text")
AssertWhite(petOnly)
assert(petOnly.width == 76 and petOnly.label.width == 72, "Pet-only badge used the wrong size")
SetThreat(units.nameplate2, nil, Segment(false, 0, 0, 0))
Refresh()
assert(Text("nameplate2") == "Pet 0%", "Genuine 0% pet threat was omitted")
SetThreat(units.nameplate2, Segment(false, 0, 62, 62), nil)
Refresh()
assert(Text("nameplate2") == "You 62%", "Missing pet value did not leave player-only text")
units.pet.dead = true
SetThreat(units.nameplate2, Segment(false, 0, 62, 62), Segment(false, 0, 100, 100))
Refresh()
assert(Text("nameplate2") == "You 62%", "Dead pet threat was still displayed")
assert(PetReads() == 0, "Dead pet threat was queried")
units.pet = nil
Refresh()
assert(Text("nameplate2") == "You 62%", "Missing pet threat was still displayed")
assert(PetReads() == 0, "Missing pet threat was queried")
units.pet = petFixture
UnitThreatPercentageOfLead = petLead

-- FR-04: missing, restricted, and invalid data.
ResetThreatFixture()
local secret = {}
local savedIsSecret = issecretvalue
issecretvalue = function(value) return value == secret end
local savedStatus = UnitThreatSituation
UnitThreatSituation = function() return nil end
for _, scaled in ipairs({ 150, -1, math.huge, 0 / 0, "50" }) do
    SetThreat(units.nameplate2, Segment(false, nil, scaled, scaled))
    Refresh()
    assert(not Text("nameplate2"), "Out-of-range threat was displayed")
end
SetThreat(units.nameplate2, Segment(false, nil, secret, 50))
Refresh()
assert(not Text("nameplate2"), "Secret threat number was displayed")
SetThreat(units.nameplate2, Segment(false, nil, nil, 50))
Refresh()
assert(not Text("nameplate2"), "Missing threat number was substituted")
SetThreat(units.nameplate2, Segment(secret, secret, 25, 50), Segment(false, 0, secret, 50))
Refresh()
assert(Text("nameplate2") == "You 25%", "Secret status or pet threat suppressed readable player threat")
units.nameplate1.target = units.player
SetThreat(units.nameplate1, Segment(false, nil, secret, 50))
Refresh()
assert(Text("nameplate1") == "OK", "Victim match lost the coarse fallback for restricted data")
UnitThreatSituation = savedStatus
local savedDetailed = UnitDetailedThreatSituation
UnitDetailedThreatSituation = nil
units.target = units.nameplate2
units.nameplate1.target = units.player
Refresh()
assert(Text("nameplate1") == "OK", "Missing detailed API lost the coarse fallback")
UnitDetailedThreatSituation = savedDetailed
units.target = units.nameplate1
local savedLead, savedPct = UnitThreatLeadSituation, UnitThreatPercentageOfLead
UnitThreatLeadSituation, UnitThreatPercentageOfLead = nil, nil
SetThreat(units.nameplate1, Segment(true, 3, 44, 44))
Refresh()
assert(Text("nameplate1") == "You 44%", "Missing lead APIs suppressed a readable scaled number")
UnitThreatLeadSituation, UnitThreatPercentageOfLead = savedLead, savedPct
local savedGUID = UnitGUID
UnitGUID = function() return secret end
SetThreat(units.nameplate1, Segment(false, 0, 62, 62))
Refresh()
assert(Text("nameplate1") == "You 62%", "Restricted GUIDs suppressed numeric threat")
UnitGUID = savedGUID
local savedIsUnit = UnitIsUnit
UnitIsUnit = function() return secret end
SetThreat(units.nameplate1, Segment(false, 0, 33, 33))
Refresh()
assert(Text("nameplate1") == "You 33%", "Secret target match suppressed numeric threat")
assert(ThreatRead(units.nameplate1.guid, "player").mob == "nameplate1",
    "Secret target match did not fall back to the nameplate token")
UnitIsUnit = savedIsUnit
issecretvalue = savedIsSecret

-- FR-05: refresh events, pet lifecycle, deaths, combat exit, target switches,
-- and plate removal or reuse.
ResetThreatFixture()
SetThreat(units.nameplate1, Segment(false, 0, 10, 10))
SetThreat(units.nameplate2, Segment(false, 0, 20, 20))
Refresh("UNIT_THREAT_LIST_UPDATE")
assert(Text("nameplate1") == "You 10%" and Text("nameplate2") == "You 20%")
fire("UNIT_HEALTH", "nameplate1")
assert(Text("nameplate1") == "You 10%")
fire("UNIT_TARGET", "nameplate2")
assert(Text("nameplate2") == "You 20%")
fire("UNIT_FLAGS", "player")
assert(Text("nameplate1") == "You 10%")
SetThreat(units.nameplate1, Segment(false, 0, 12, 12))
mod.updater.scripts.OnUpdate(mod.updater, 0.25)
assert(Text("nameplate1") == "You 12%", "Fallback poll did not refresh threat")
threat:SetChecked(false)
threat.scripts.OnClick(threat)
assert(not Text("nameplate1"), "Disabling nameplate threat left a badge")
threat:SetChecked(true)
threat.scripts.OnClick(threat)
assert(Text("nameplate1") == "You 12%", "Re-enabling nameplate threat did not refresh the badge")
units.pet = nil
Refresh("UNIT_PET", "player")
assert(Text("nameplate1") == "You 12%" and PetReads() == 0)
SetThreat(units.nameplate1, Segment(false, 0, 12, 12), Segment(false, 0, 40, 40))
units.pet = petFixture
Refresh("UNIT_PET", "player")
assert(Text("nameplate1") == "You 12% · Pet 40%", "Summoned pet threat was not shown")
units.pet = nil
fire("UNIT_PET", "party1")
assert(Text("nameplate1") == "You 12% · Pet 40%", "UNIT_PET for another unit refreshed the badge")
Refresh("UNIT_PET", "player")
assert(Text("nameplate1") == "You 12%", "Dismissed pet text lingered")
SetThreat(units.nameplate1, Segment(false, 0, 12, 12))
units.nameplate1.dead = true
Refresh("UNIT_HEALTH", "nameplate1")
assert(not Text("nameplate1"), "Dead enemy kept a threat badge")
units.nameplate1.dead = false
Refresh("UNIT_HEALTH", "nameplate1")
assert(Text("nameplate1") == "You 12%")
units.player.dead = true
Refresh("UNIT_FLAGS", "player")
assert(not Text("nameplate1") and not Text("nameplate2"), "Dead player kept threat badges")
units.player.dead = false
units.nameplate1.combat = false
Refresh("PLAYER_REGEN_ENABLED")
assert(not Text("nameplate1"), "Combat exit kept a threat badge")
units.nameplate1.combat = true
Refresh("PLAYER_REGEN_DISABLED")
assert(Text("nameplate1") == "You 12%")
SetThreat(units.nameplate1, Segment(false, 0, 13, 13))
SetThreat(units.nameplate2, Segment(false, 0, 23, 23))
units.target = units.nameplate2
Refresh("PLAYER_TARGET_CHANGED")
assert(Text("nameplate1") == "You 13%", "Former target lost its own threat data")
assert(Text("nameplate2") == "You 23%", "New target did not show its own threat data")
assert(ThreatRead(units.nameplate1.guid, "player").mob == "nameplate1",
    "Former target was not read through its nameplate token")
assert(ThreatRead(units.nameplate2.guid, "player").mob == "target",
    "New target was not read through the target unit")
units.target = units.nameplate1
Refresh("PLAYER_TARGET_CHANGED")
assert(ThreatRead(units.nameplate1.guid, "player").mob == "target")
units.pet = petFixture
SetThreat(units.nameplate1, Segment(false, 0, 12, 12), Segment(false, 0, 40, 40))
SetThreat(units.nameplate2, Segment(false, 0, 20, 20), Segment(false, 0, 50, 50))
Refresh()
assert(Text("nameplate2") == "You 20% · Pet 50%")
fire("NAME_PLATE_UNIT_REMOVED", "nameplate2")
assert(not Text("nameplate2"), "Removed plate kept a threat badge")
local recycled = Plate("nameplate2")
plateByUnit["nameplate5"] = recycled
recycled.namePlateUnitToken = "nameplate5"
units.nameplate5.dead, units.nameplate5.hostile, units.nameplate5.combat = false, true, true
units.nameplate5.target = units.party1
SetThreat(units.nameplate5, Segment(false, 0, 25, 25), nil)
plates = { Plate("nameplate1"), Plate("nameplate5") }
fire("NAME_PLATE_UNIT_ADDED", "nameplate5")
assert(Text("nameplate5") == "You 25%", "Recycled plate did not show the new mob's threat")
assert(not Text("nameplate5"):find("Pet", 1, true), "Recycled plate kept the old mob's pet text")
plateByUnit["nameplate5"] = nil
recycled.namePlateUnitToken = "nameplate2"
units.nameplate5.combat = false

-- FR-06: layout, coexistence with the party warning, and reanchoring.
ResetThreatFixture()
SetThreat(units.nameplate2, Segment(false, 0, 62, 62), Segment(false, 0, 100, 100))
highlights:SetChecked(true)
highlights.scripts.OnClick(highlights)
assert(not mod.db.showPortraits and mod.db.highlightOthers == true)
local warning = mod.markers[Plate("nameplate2")]
assert(warning and warning:IsShown(), "Party warning was not shown for coexistence")
local stacked = Marker("nameplate2")
assert(stacked.label.text == "You 62% · Pet 100%")
assert(stacked.point[1] == "BOTTOM" and stacked.point[2] == warning.arrow
    and stacked.point[3] == "TOP" and stacked.point[4] == 0 and stacked.point[5] == 2,
    "Threat badge was not stacked above the party warning arrow")
units.party1.dead = true
Refresh("GROUP_ROSTER_UPDATE")
assert(not warning:IsShown(), "Cleared party warning stayed visible")
AssertDefaultAnchor(Marker("nameplate2"), "nameplate2")
units.party1.dead = false
highlights:SetChecked(false)
highlights.scripts.OnClick(highlights)
local coarseDetailed, coarsePct = UnitDetailedThreatSituation, UnitThreatPercentageOfLead
UnitDetailedThreatSituation, UnitThreatPercentageOfLead = nil, nil
units.target = units.nameplate1
units.nameplate1.target = units.player
Refresh()
local coarse = Marker("nameplate1")
assert(coarse.label.text == "OK", "Coarse fallback was not shown without numeric data")
assert(coarse.width == 52 and coarse.height == 18 and coarse.label.width == 48
    and coarse.label.height == 16, "Coarse badge used the wrong size")
AssertDefaultAnchor(coarse, "nameplate1")
UnitDetailedThreatSituation, UnitThreatPercentageOfLead = coarseDetailed, coarsePct

-- Restore the shared fixtures and the default threat-only configuration.
threat:SetChecked(false)
threat.scripts.OnClick(threat)
assert(mod.db.showThreat == false)
includeSelf:SetChecked(false)
includeSelf.scripts.OnClick(includeSelf)
portraits:SetChecked(false)
portraits.scripts.OnClick(portraits)
highlights:SetChecked(false)
highlights.scripts.OnClick(highlights)
threatByGuid = {}
threatReads = {}
units.player.dead = false
units.nameplate1.dead, units.nameplate1.hostile, units.nameplate1.combat = false, true, true
units.nameplate1.target = units.player
units.target = units.nameplate1
units.pet = petFixture
units.pet.dead = false
units.party1.dead = false
plates = { Plate("nameplate1") }
fire("PLAYER_ENTERING_WORLD")
assert(not mod.display:IsShown() and mod.db.includeSelf == false and mod.db.showPortraits == false
    and mod.db.highlightOthers == false and mod.db.showThreat == false)

-- A burst of events redraws once, and never more often than every 0.1 seconds.
assert(mod.enabled or addon:EnableModule("m_aggro"))
local updates, update = 0, mod.UpdateTargets
mod.UpdateTargets = function(...) updates = updates + 1; return update(...) end
local function Frame(seconds) mod.updater.scripts.OnUpdate(mod.updater, seconds) end
Frame(0.25)
updates = 0
for _ = 1, 50 do
    test.fire("UNIT_HEALTH", "nameplate1")
    test.fire("UNIT_THREAT_LIST_UPDATE")
    test.fire("UNIT_TARGET", "nameplate1")
end
assert(updates == 0, "An event redrew the display by itself")
Frame(0.05)
assert(updates == 0, "The display was redrawn too soon")
Frame(0.05)
assert(updates == 1, "A burst of events was not combined into one redraw")
Frame(0.1)
assert(updates == 1, "The display was redrawn again without a new event")
Frame(0.15)
assert(updates == 2, "The poll without events stopped")

-- A removed nameplate clears at once, because the client reuses it for another enemy.
local plate = {}
local markerShown, threatShown = true, true
local lookup = C_NamePlate.GetNamePlateForUnit
C_NamePlate.GetNamePlateForUnit = function(unit) return unit == "nameplate77" and plate or lookup(unit) end
mod.markers[plate] = { Hide = function() markerShown = false end }
mod.threatMarkers[plate] = { Hide = function() threatShown = false end }
test.fire("NAME_PLATE_UNIT_REMOVED", "nameplate77")
assert(not markerShown and not threatShown, "A reused nameplate could show the previous enemy")
mod.markers[plate], mod.threatMarkers[plate] = nil, nil
C_NamePlate.GetNamePlateForUnit = lookup
mod.UpdateTargets = nil
