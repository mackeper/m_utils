local mod, addon, fire = ...
local unpack = unpack or table.unpack
local names = { "C_Spell", "C_Item", "GetMacroSpell", "GetMacroItem", "GetNumMacros", "GetMacroInfo", "InCombatLockdown", "issecretvalue" }
local saved = {}
for _, name in ipairs(names) do saved[name] = _G[name] or false end
local wasEnabled, savedOptIn, savedWheels, savedSlots = mod.enabled, mod.db.enabled, mod.db.macroWheels, mod.db.macroWheelSlots
if not wasEnabled then assert(addon:EnableModule(mod, true)) end
local owner, display = mod.bar8Owner, mod.bar8Display
local wheel, wasOpen, wasShown = owner:GetAttribute("wheel"), owner:GetAttribute("open"), display:IsShown()

local ok, err = pcall(function()
    local secret, reads = {}, 0
    issecretvalue = function(value) return value == secret end
    InCombatLockdown = function() return false end
    local running, unusable, spellCount = { [10] = "ten" }, { [11] = true }, { [12] = "3" }
    C_Spell = {
        GetSpellTexture = function(id) return id end, GetSpellName = function(id) return "Spell " .. id end,
        GetSpellCooldownDuration = function(id) reads = reads + 1; return running[id] end,
        IsSpellUsable = function(id) return not unusable[id], false end,
        GetSpellDisplayCount = function(id) return spellCount[id] or "" end,
    }
    local bags = { [20] = 5, [21] = 0, [22] = 1, [23] = 1, [24] = 1, [25] = 2, [26] = 0 }
    local consumable, gear, blocked = { [20] = true, [21] = true, [22] = true }, { [24] = true, [26] = true }, { [24] = true, [25] = true }
    local itemStart = { [20] = { 100, 120, true }, [22] = { 100, 120, false } }
    C_Item = {
        GetItemIconByID = function(id) return id end, GetItemNameByID = function(id) return "Item " .. id end,
        GetItemCooldown = function(id) return unpack(itemStart[id] or { 0, 0, true }) end,
        GetItemCount = function(id, bank, uses) assert(not bank and uses); return bags[id] end,
        IsEquippableItem = function(id) return gear[id] or false end,
        IsConsumableItem = function(id) return consumable[id] or false end,
        IsUsableItem = function(id) return not blocked[id], false end,
        GetItemSpell = function() return "Use" end,
    }
    local macros = { { "Spell", 1, "a" }, { "Item", 2, "b" }, { "Text", 3, "c" } }
    GetNumMacros = function() return #macros, 0 end
    GetMacroInfo = function(i) if macros[i] then return unpack(macros[i]) end end
    local macroSpell = 10
    GetMacroSpell = function(i) return i == 1 and macroSpell or nil end
    GetMacroItem = function(i) if i == 2 then return "Item 20", "|cffffffff|Hitem:20::::|h[Item 20]|h|r" end end

    local status = display.status
    for _, slot in ipairs(status.slots) do
        assert(slot.cooldown.template == "CooldownFrameTemplate")
        slot.cooldown.Clear = function(self) self.drawn = nil end
        slot.cooldown.SetCooldownFromDurationObject = function(self, object, clear) assert(clear); self.drawn = object end
        slot.cooldown.SetCooldown = function(self, start, duration)
            assert(start ~= secret and duration ~= secret, "A secret value was passed to SetCooldown")
            self.drawn = start .. "+" .. duration
        end
    end
    local function Spell(id) return { type = "spell", id = id } end
    local function Item(id) return { type = "item", id = id } end
    local function Macro(i, name, body) return { type = "macro", name = name or macros[i][1], body = body or macros[i][3] } end
    local function Show(entries, slots)
        display:Hide()
        mod.db.macroWheels, mod.db.macroWheelSlots = { entries }, { slots or 12 }
        mod:ApplyMacroWheel()
        owner:SetAttribute("wheel", 1)
        owner:SetAttribute("open", true)
        display:Refresh()
        display:Show()
    end
    local function Expect(i, drawn, gray, count, context)
        local slot = status.slots[i]
        assert(slot.cooldown.drawn == drawn, context .. ": sweep is " .. tostring(slot.cooldown.drawn))
        assert((slot.icon.desaturated or false) == gray and slot.icon.vertexColor[1] == (gray and 0.5 or 1), context .. ": wrong gray")
        assert(tostring(slot.count.text) == count, context .. ": count is " .. tostring(slot.count.text))
    end
    local function Tick() status.scripts.OnUpdate(status, 0) end

    Show({ Spell(10), Spell(11), Spell(12), Item(20), Item(21), Item(22), Item(23), Item(24), Item(25), Item(26) })
    Expect(1, "ten", false, "", "Spell on cooldown")
    Expect(2, nil, true, "", "Unusable spell")
    Expect(3, nil, false, "3", "Spell with a count")
    Expect(4, "100+120", false, "5", "Stack on cooldown")
    Expect(5, nil, true, "0", "Consumable that ran out")
    Expect(6, nil, false, "1", "Last consumable, cooldown not started")
    Expect(7, nil, false, "", "Single quest item")
    Expect(8, nil, false, "", "Gear that is not worn")
    Expect(9, nil, true, "2", "Item that cannot be used here")
    Expect(10, nil, true, "", "Gear that is gone")
    Expect(11, nil, false, "", "Empty slot")

    -- Updates come with events, once per frame, and only while the wheel is up.
    running[10], unusable[11], bags[20] = nil, nil, 4
    reads = 0
    for _ = 1, 20 do fire("SPELL_UPDATE_COOLDOWN"); fire("BAG_UPDATE_DELAYED") end
    assert(reads == 0, "Every event read all cooldowns")
    Tick()
    Expect(1, nil, false, "", "Finished cooldown")
    Expect(2, nil, false, "", "Usable again")
    Expect(4, "100+120", false, "4", "Used one")
    assert(reads == 3)
    Tick()
    assert(reads == 3, "The status was read without an event")
    display:Hide()
    assert(next(status.events) == nil, "A closed wheel still listens to events")

    -- Combat hides counts; they are passed on without being read. Sweeps come from the client's own object.
    InCombatLockdown = function() return true end
    spellCount[12], running[12] = secret, "hidden time"
    owner:SetAttribute("open", true)
    display:Refresh()
    display:Show()
    assert(status.slots[3].count.text == secret and status.slots[3].cooldown.drawn == "hidden time")
    C_Spell.IsSpellUsable = function() return secret, secret end
    status:Update()
    assert(status.slots[1].icon.desaturated == false, "An unknown state was shown as unusable")
    InCombatLockdown = function() return false end
    C_Spell.IsSpellUsable = function(id) return not unusable[id], false end

    -- A refused read leaves a plain icon and does not stop the other slots.
    local count = C_Item.GetItemCount
    C_Item.GetItemCount = function(id) if id == 20 then error("restricted") end return bags[id] end
    status:Update()
    Expect(4, nil, false, "", "Refused read")
    Expect(5, nil, true, "0", "Slot after a refused read")
    C_Item.GetItemCount = count

    -- Macros show what they would use now, and follow their conditions.
    running[10] = "ten"
    Show({ Macro(1), Macro(2), Macro(3), Macro(1, "Gone", "deleted") })
    Expect(1, "ten", false, "", "Spell macro")
    Expect(2, "100+120", false, "4", "Item macro")
    Expect(3, nil, false, "", "Macro without a spell or item")
    Expect(4, nil, true, "", "Deleted macro")
    macroSpell, unusable[11] = 11, true
    fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    Tick()
    Expect(1, nil, true, "", "Macro after its condition changed")

    -- Slots beyond the wheel's size, and slots of the previous wheel, keep nothing.
    Show({ Item(20), Item(20), Item(20), Item(20), Item(21) }, 4)
    Expect(4, "100+120", false, "4", "Last slot of a small wheel")
    Expect(5, nil, false, "", "Slot outside a small wheel")
    owner:SetAttribute("wheel", 2)
    display:Refresh()
    Expect(1, nil, false, "", "Slot after switching to an empty wheel")
end)

for _, name in ipairs(names) do _G[name] = saved[name] or nil end
mod.db.macroWheels, mod.db.macroWheelSlots = savedWheels, savedSlots
owner:SetAttribute("wheel", wheel)
owner:SetAttribute("open", wasOpen)
if wasShown then display:Show() else display:Hide() end
if mod.enabled and not wasEnabled then addon:DisableModule(mod, true) end
mod.db.enabled = savedOptIn
if not ok then error(err, 0) end
