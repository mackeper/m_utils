local addon = _G.m_utils
local mod = addon and addon:GetModule("m_gamepad")
if not mod then return end

-- Cooldown sweeps, counts and gray icons on the open Macro Wheel or Quest Item Wheel.
local events = { "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE", "SPELL_UPDATE_CHARGES", "BAG_UPDATE_COOLDOWN",
    "BAG_UPDATE_DELAYED", "PLAYER_TARGET_CHANGED", "MODIFIER_STATE_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }

-- Values that combat hides count as unknown.
local function Is(value, expected)
    return not (issecretvalue and issecretvalue(value)) and value == expected
end

-- What the slot would use now: "spell" or "item" and its ID. A macro is what its icon stands for, or nothing.
local function Resolve(kind, value)
    if kind == "macro" and value then
        local spell = GetMacroSpell(value)
        if spell then return "spell", spell end
        kind, value = "item", (select(2, GetMacroItem(value)))
    end
    if kind == "item" then value = value and tonumber(tostring(value):match("item:(%d+)")) end
    if value then return kind, value end
end

-- Each returns the gray state and the count, and sets the sweep.
local read = {}
function read.spell(cooldown, id)
    -- In combat the times are secret, but the client can still draw them from this object.
    local duration = C_Spell.GetSpellCooldownDuration(id)
    if duration then cooldown:SetCooldownFromDurationObject(duration, true) else cooldown:Clear() end
    -- The count may be secret too, so it is only passed on.
    return Is(C_Spell.IsSpellUsable(id), false), C_Spell.GetSpellDisplayCount(id)
end
function read.item(cooldown, id)
    local start, duration, enabled = C_Item.GetItemCooldown(id)
    if start and duration and duration > 0 and enabled then cooldown:SetCooldown(start, duration) else cooldown:Clear() end
    local count = C_Item.GetItemCount(id, false, true)
    local gear = C_Item.IsEquippableItem(id)
    -- Gear is not "usable" in the game's sense, but the wheel can still equip it.
    local gray = count == 0 or not gear and C_Item.GetItemSpell(id) and Is(C_Item.IsUsableItem(id), false) or false
    return gray, (count > 1 or not gear and (count == 0 or C_Item.IsConsumableItem(id))) and count or ""
end

local function ReadSlot(cooldown, kind, value)
    local target, id = Resolve(kind, value)
    if target then return read[target](cooldown, id) end
end

-- Adds the status of each icon to the wheel's frame. getAction(slot) returns the secure kind and value of a slot,
-- and whether it has an action at all.
function mod:CreateWheelStatus(frame, icons, getAction)
    local status = CreateFrame("Frame", nil, frame)
    status:SetAllPoints()
    local counts = CreateFrame("Frame", nil, status)
    counts:SetAllPoints()
    counts:SetFrameLevel(status:GetFrameLevel() + 5)
    status.slots = {}
    for i, icon in ipairs(icons) do
        local cooldown = CreateFrame("Cooldown", nil, status, "CooldownFrameTemplate")
        cooldown:SetAllPoints(icon)
        cooldown:SetDrawBling(false)
        cooldown:SetDrawEdge(false)
        cooldown:SetSwipeColor(0, 0, 0, 0.64)
        local count = counts:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -2, 2)
        status.slots[i] = { icon = icon, cooldown = cooldown, count = count }
    end

    function status:Update()
        self.outdated = false
        for i, slot in ipairs(self.slots) do
            local kind, value, filled = getAction(i)
            local ok, gray, count = pcall(ReadSlot, slot.cooldown, kind, value)
            -- Without an answer from the client the icon stays plain, and the wheel keeps working. The count can be
            -- secret, so only gray is looked at.
            if not ok or gray == nil then
                slot.cooldown:Clear()
                gray, count = filled and not kind or false, ""
            end
            slot.icon:SetDesaturated(gray)
            local shade = gray and 0.5 or 1
            slot.icon:SetVertexColor(shade, shade, shade)
            slot.count:SetText(count)
        end
    end

    -- Several events can arrive in one frame. Nothing is read while the wheel is closed.
    status:SetScript("OnEvent", function(self) self.outdated = true end)
    status:SetScript("OnUpdate", function(self) if self.outdated then self:Update() end end)
    local function Listen(self)
        for _, event in ipairs(events) do self:RegisterEvent(event) end
        local numbers = C_CVar.GetCVar("countdownForCooldowns") == "1"
        for _, slot in ipairs(self.slots) do slot.cooldown:SetHideCountdownNumbers(not numbers) end
        self.outdated = true
    end
    status:SetScript("OnShow", Listen)
    status:SetScript("OnHide", status.UnregisterAllEvents)
    return status
end
