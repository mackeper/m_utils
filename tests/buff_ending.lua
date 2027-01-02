local test = ...
local mod, addon, fire, partyAuras = test.mod, test.addon, test.fire, test.partyAuras
local names = { "GetTime", "C_UnitAuras", "C_Secrets", "C_Spell", "issecretvalue" }
local old = {}
for _, name in ipairs(names) do old[name] = _G[name] or false end
local db = mod.db
local saved = { buffs = db.buffs, groups = db.groups, party = db.party, buffConditions = db.buffConditions,
    expiryWarning = db.expiryWarning or 60 }
local now, auras, scans = 1000, { player = {} }, 0
local spellNames = { [1] = "Fortitude", [2] = "Kings", [3] = "Might", [4] = "Might", [5] = "Aspect" }
local function Aura(id, duration, remaining)
    return { name = spellNames[id], icon = id * 10, spellId = id, duration = duration,
        expirationTime = duration > 0 and now + remaining or 0 }
end
GetTime = function() return now end
C_Secrets, issecretvalue = nil, nil
C_Spell = { GetSpellInfo = function(id) return spellNames[id] and { name = spellNames[id], iconID = id * 10 } end }
C_UnitAuras = { GetBuffDataByIndex = function(unit, index)
    if index == 1 then scans = scans + 1 end
    return (auras[unit] or {})[index]
end }
partyAuras.party1, partyAuras.party2 = {}, {}
db.buffs, db.groups, db.buffConditions, db.party = { 1 }, {}, {}, { buffs = {}, groups = {} }
db.expiryWarning = nil

local function Tick() mod._eventFrame.scripts.OnUpdate(mod._eventFrame, 0.1) end
local function Set(unit, list)
    auras[unit] = list
    fire("UNIT_AURA", unit)
end
assert(not mod.enabled and addon:EnableModule("m_buffs"))
local function Watch(icon)
    icon.sweep.SetCooldown = function(self, start, duration) self.start, self.duration = start, duration end
    icon.sweep.Clear = function(self) self.start, self.duration = nil, nil end
end
Watch(mod.icons[1])
local function Expect(id, start, duration, context)
    local icon = mod.icons[1]
    assert(mod.display:IsShown() and icon:IsShown() and icon.spellID == id, context .. ": wrong icon")
    assert(icon.sweep.start == start and icon.sweep.duration == duration,
        context .. ": sweep is " .. tostring(icon.sweep.start) .. ", " .. tostring(icon.sweep.duration))
end

-- A 30-minute buff warns for its last 60 seconds. Nothing happens in between, not even a scan.
Set("player", { Aura(1, 1800, 1800) })
assert(not mod.display:IsShown(), "A fresh buff was shown")
scans = 0
now = 1000 + 1739
Tick()
assert(scans == 0 and not mod.display:IsShown(), "Buffs were scanned before the warning is due")
now = 1000 + 1740
Tick()
Expect(1, 2740, 60, "Long buff")
assert(scans == 1)
Tick()
assert(scans == 1, "Buffs are scanned all through the warning")
local lines = {}
local addLine = GameTooltip.AddLine
GameTooltip.AddLine = function(_, text) lines[#lines + 1] = text end
mod.icons[1].scripts.OnEnter(mod.icons[1])
assert(lines[1] == "About to end")
GameTooltip.AddLine = addLine
-- When it ends, the icon stays without a sweep; a new cast hides it.
now = 2800
Set("player", {})
Expect(1, nil, nil, "Ended buff")
Set("player", { Aura(1, 1800, 1800) })
assert(not mod.display:IsShown(), "A renewed buff was still shown")

-- A short buff warns for a tenth of its duration.
Set("player", { Aura(1, 120, 120) })
now = now + 107
Tick()
assert(not mod.display:IsShown())
now = now + 1
Tick()
Expect(1, now, 12, "Short buff")
-- Seen late, for example after a reload, the sweep is already under way.
Set("player", { Aura(1, 1800, 20) })
Expect(1, now - 40, 60, "Buff seen late")

-- Buffs without an end never warn.
Set("player", { Aura(1, 0, 0) })
assert(not mod.display:IsShown() and not mod.buffWake)
-- The same buff twice: the longer one counts.
Set("player", { Aura(1, 1800, 1500), Aura(1, 1800, 10) })
assert(not mod.display:IsShown(), "The shorter of two equal buffs was used")
-- An untracked buff does not warn or wake the scan.
Set("player", { Aura(1, 1800, 1500), Aura(2, 300, 5) })
assert(not mod.display:IsShown())

-- The setting: a longer limit, still at most a tenth, and off.
m_utilsBuffWarningSlider:SetValue(180)
Set("player", { Aura(1, 1800, 170) })
Expect(1, now - 10, 180, "Longer limit")
m_utilsBuffWarningSlider:SetValue(300)
Expect(1, now - 10, 180, "A tenth is the most")
m_utilsBuffWarningSlider:SetValue(0)
assert(db.expiryWarning == 0 and not mod.display:IsShown() and not mod.buffWake, "Off still warns")
m_utilsBuffWarningSlider:SetValue(60)

-- Conditions hold for these too.
Set("player", { Aura(1, 1800, 10) })
assert(mod:SaveConditionSettings(1, nil, { enabled = true, expression = "HasBuff(2)" }))
assert(not mod.display:IsShown(), "A condition was ignored")
assert(mod:SaveConditionSettings(1, nil, { enabled = false, expression = "" }))

-- A group warns when its longest-lasting buff is about to end, and shows that buff. Another rank counts by name.
db.buffs = {}
db.groups = { { name = "Blessings", ids = { 2, 3 }, tracked = true } }
Set("player", { Aura(2, 300, 5), Aura(4, 300, 200) })
assert(not mod.display:IsShown(), "A group warned while another of its buffs lasts")
Set("player", { Aura(2, 300, 5), Aura(4, 300, 20) })
Expect(4, now - 10, 30, "Group")
assert(mod.icons[1].groupName == "Blessings" and mod.icons[1].texture.textureID == 40)
Set("player", {})
Expect(2, nil, nil, "Missing group")

-- Party members have their own warning time and name.
db.groups = {}
Set("player", {})
auras.party1, auras.party2 = { Aura(1, 1800, 100) }, {}
mod:SetBuffTracked(1, true, true)
local icons = mod.partyIcons
assert(icons[1].member == "Party Two" and not icons[1].ending and not (icons[2] and icons[2]:IsShown()))
now = now + 40
Tick()
assert(icons[1].member == "Party One" and icons[1].ending and icons[2].member == "Party Two" and not icons[2].ending)

-- A reminder pops in once, around its own center, wherever its icon ends up.
do
    local function Frame(icon) if icon.scripts.OnUpdate then icon.scripts.OnUpdate(icon) end end
    Set("player", { Aura(1, 0, 0), Aura(2, 0, 0) })
    db.buffs = { 1, 2 }
    Set("player", { Aura(1, 0, 0) })
    local icon = mod.icons[1]
    assert(icon.spellID == 2 and icon.scale == 0.5, "A missing buff did not start small")
    now = now + 0.25
    Frame(icon)
    assert(icon.scale == 3, "A missing buff did not reach full scale")
    assert(math.abs(icon.point[4] * 3 - icon.width / 2) < 0.001, "The pop-in moved the icon's center")
    Set("player", { Aura(1, 0, 0) })
    assert(icon.scale == 3, "An aura update restarted the pop-in")
    -- Another buff takes the first icon while this one is still popping.
    Set("player", {})
    assert(icon.spellID == 1 and icon.scale == 0.5, "The new reminder did not pop in")
    assert(mod.icons[2].spellID == 2 and mod.icons[2].scale == 3, "The pop-in did not follow its reminder")
    now = now + 0.5
    Frame(icon)
    Frame(mod.icons[2])
    assert(icon.scale == 1 and not icon.scripts.OnUpdate and mod.icons[2].scale == 1, "The pop-in did not settle")
    Set("player", {})
    assert(icon.scale == 1 and not icon.scripts.OnUpdate, "A settled reminder popped in again")
    Set("player", { Aura(1, 0, 0), Aura(2, 0, 0) })
    Set("player", { Aura(1, 0, 0) })
    assert(icon.scale == 0.5, "A buff missing again did not pop in")
    Set("player", { Aura(1, 0, 0), Aura(2, 1800, 30) })
    now = now + 31
    Set("player", { Aura(1, 0, 0) })
    assert(icon.spellID == 2 and not icon.ending and icon.scale == 1, "The end of a warning popped in again")
    Frame(icons[1])
    assert(icons[1].scale == 1)
    Set("party1", { Aura(1, 0, 0) })
    Set("party1", {})
    assert(icons[1].member == "Party One" and icons[1].scale == 0.5, "A missing party buff did not pop in")
    assert(icons[2].member == "Party Two" and icons[2].scale == 1, "Another member's reminder popped in")
end

-- Hidden buff data in combat hides the warning, and it comes back afterwards.
Set("party2", { Aura(1, 0, 0) })
db.buffs = { 1 }
Set("player", { Aura(1, 1800, 30) })
assert(mod.display:IsShown() and mod.partyDisplay:IsShown())
C_Secrets = { ShouldAurasBeSecret = function() return true end }
fire("PLAYER_REGEN_DISABLED")
assert(not mod.display:IsShown() and not mod.partyDisplay:IsShown() and not mod.buffWake and not mod.partyWake)
Tick()
C_Secrets = nil
now = now + 10
fire("PLAYER_REGEN_ENABLED")
Expect(1, now - 40, 60, "After combat")
-- A hidden end time is not compared.
local secret = {}
issecretvalue = function(value) return value == secret end
Set("player", { { name = "Fortitude", icon = 10, spellId = 1, duration = secret, expirationTime = secret } })
assert(not mod.display:IsShown(), "A buff with a hidden end time was shown as ending")

assert(addon:DisableModule("m_buffs"))
mod.icons[1].sweep.SetCooldown, mod.icons[1].sweep.Clear = nil, nil
for _, name in ipairs(names) do _G[name] = old[name] or nil end
partyAuras.party1, partyAuras.party2 = nil, nil
m_utilsBuffWarningSlider:SetValue(saved.expiryWarning)
db.buffs, db.groups, db.party, db.buffConditions = saved.buffs, saved.groups, saved.party, saved.buffConditions
