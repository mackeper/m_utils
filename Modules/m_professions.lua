local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_professions",
    description = "Fishing and Enchanting helpers, with one-button fishing and expected disenchant values in item tooltips.",
    defaultEnabled = false,
})

function mod:FormatProfessionMoney(copper, unpriced)
    copper = math.floor(copper + 0.5)
    local gold, silver = math.floor(copper / 10000), math.floor(copper / 100) % 100
    local text = (copper % 100) .. "|TInterface\\MoneyFrame\\UI-CopperIcon:12:12|t"
    if silver > 0 or gold > 0 then
        text = silver .. "|TInterface\\MoneyFrame\\UI-SilverIcon:12:12|t " .. text
    end
    if gold > 0 then text = gold .. "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12|t " .. text end
    if unpriced and unpriced > 0 then text = text .. "*" end
    return text
end

local fishingIDs = { 7620, 7731, 7732, 18248, 131474, 158743 }
local interactCVars = {
    SoftTargetInteract = "3",
    SoftTargetInteractArc = "2",
    SoftTargetInteractRange = "60",
}

local function FishingSpell()
    for _, id in ipairs(fishingIDs) do
        local known = C_SpellBook and C_SpellBook.IsSpellKnown or IsSpellKnown
        if known(id) then
            local info = C_Spell.GetSpellInfo(id)
            if info then return info.name end
        end
    end
end

local function PoleEquipped()
    local id = GetInventoryItemID("player", 16)
    if not id then return false end
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(id)
    return classID == 2 and subclassID == 20
end

function mod:RestoreFishingCVars()
    for name, held in pairs(self.db.fishingCVars or {}) do
        -- Leave a setting alone if the player/another addon changed it.
        if C_CVar.GetCVar(name) == held.applied then C_CVar.SetCVar(name, held.original) end
    end
    self.db.fishingCVars = nil
end

function mod:HoldFishingCVars()
    if self.db.fishingCVars then return end
    self.db.fishingCVars = {}
    for name, value in pairs(interactCVars) do
        local original = C_CVar.GetCVar(name)
        if original ~= nil then
            local held = { original = original }
            self.db.fishingCVars[name] = held
            C_CVar.SetCVar(name, value)
            held.applied = C_CVar.GetCVar(name)
        end
    end
end

-- Core unregisters a disabled module's events. This frame only retains the
-- out-of-combat cleanup notification when protected changes must wait.
local cleanup = CreateFrame("Frame")
cleanup:SetScript("OnEvent", function() mod:SyncFishing() end)

function mod:SyncFishing()
    if not self.db then return end
    if InCombatLockdown() then
        cleanup:RegisterEvent("PLAYER_REGEN_ENABLED")
        if self.fishingStatus then self.fishingStatus:SetText("Fishing paused in combat; settings cleanup waits until afterward.") end
        return
    end
    cleanup:UnregisterEvent("PLAYER_REGEN_ENABLED")

    local key, action, spell
    local status = "Enable the module to use one-button fishing."
    if self.active then
        if self.capturing then
            status = "Press a keyboard key or modifier combination. Escape cancels."
        elseif not self.db.fishingKey then
            status = "Choose a fishing key. No key is assigned by default."
        elseif GetCurrentKeyBoardFocus() then
            status = "Fishing key released while typing."
        else
            spell = FishingSpell()
            if not spell then
                status = "Learn Fishing to activate the fishing key."
            elseif self.lootOpen then
                status = "Finish looting before casting again."
            else
                key = self.db.fishingKey
                local channel = UnitChannelInfo("player")
                if channel == spell and PoleEquipped() then
                    action = "reel"
                    status = "Press the fishing key when the bobber splashes to reel in."
                elseif self.bestFishingRod and self.bestFishingRod.bag then
                    action = "equip"
                    status = "Press the fishing key to equip your best safe rod; press again to cast."
                elseif PoleEquipped() then
                    action = "cast"
                    status = "Ready: press the fishing key to cast."
                else
                    key = nil
                    status = "Carry a usable bound or non-bindable fishing rod, or equip a rod manually."
                end
            end
        end
    end

    if key and not self.fishingOwner then
        self.fishingOwner = CreateFrame("Frame", "m_utilsFishingBindings", UIParent, "SecureHandlerStateTemplate")
        -- The secure driver releases the borrowed key immediately on entering
        -- combat, even though Lua must defer protected cleanup until afterward.
        self.fishingOwner:SetAttribute("_onstate-combat", [[
            if newstate == "combat" then self:ClearBindings() end
        ]])
        RegisterStateDriver(self.fishingOwner, "combat", "[combat] combat; safe")
        self.fishingButton = CreateFrame("Button", "m_utilsFishingAction", UIParent, "SecureActionButtonTemplate")
        self.fishingButton:RegisterForClicks("AnyDown", "AnyUp")
        self.fishingButton:SetAttribute("useOnKeyDown", true)
        self.fishingButton:SetAttribute("type", "macro")
    end
    if self.boundKey ~= key or self.fishingAction ~= action or self.fishingSpell ~= spell then
        if self.fishingOwner then
            ClearOverrideBindings(self.fishingOwner)
            local body = action == "equip" and '/run m_utils:GetModule("m_professions"):EquipFishingRod()'
                or (key and ("/cast [nocombat] " .. spell) or nil)
            self.fishingButton:SetAttribute("macrotext", body)
            if action == "cast" or action == "equip" then
                SetOverrideBindingClick(self.fishingOwner, true, key, "m_utilsFishingAction", "LeftButton")
            elseif action == "reel" then
                SetOverrideBinding(self.fishingOwner, true, key, "INTERACTTARGET")
            end
        end
        self.boundKey, self.fishingAction, self.fishingSpell = key, action, spell
    end
    if action == "reel" then self:HoldFishingCVars() else self:RestoreFishingCVars() end
    if self.fishingStatus then self.fishingStatus:SetText(status) end
    if self.bindButton and not self.capturing then
        self.bindButton:SetText(self.db.fishingKey or "Click to bind a fishing key")
    end
end

function mod:OnEnable()
    self.active = true
    self.lootOpen = GetNumLootItems() > 0
    self:RefreshFishingRod()
    if not InCombatLockdown() then self:RestoreFishingCVars() end
    for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD",
        "PLAYER_REGEN_ENABLED", "PLAYER_LEVEL_UP", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do
        self:RegisterEvent(event, function(self) self:RefreshFishingRod(); self:SyncFishing() end)
    end
    self:RegisterEvent("PLAYER_REGEN_DISABLED", function(self)
        self.capturing = false
        if self.bindButton then self.bindButton:EnableKeyboard(false) end
        self.fishingAction = nil -- the secure combat driver clears the binding
        self:SyncFishing()
    end)
    for _, event in ipairs({ "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
        "UNIT_SPELLCAST_CHANNEL_UPDATE" }) do
        self:RegisterEvent(event, function(self, event, unit)
            if not InCombatLockdown() and unit == "player" then
                if event == "UNIT_SPELLCAST_CHANNEL_START" then
                    local spell = FishingSpell()
                    if spell and UnitChannelInfo("player") == spell then self:StartFishingSession() end
                end
                self:SyncFishing()
            end
        end)
    end
    self:RegisterEvent("LOOT_READY", self.CaptureFishingLoot)
    self:RegisterEvent("BAG_UPDATE_DELAYED", function(self)
        self:TrackFishingTrunks()
        self:RefreshFishingRod()
        self:SyncFishing()
    end)
    self:RegisterEvent("SKILL_LINES_CHANGED", function(self)
        self:RefreshFishingSkill()
        self:RefreshFishingRod()
        self:SyncFishing()
    end)
    self:RegisterEvent("LOOT_OPENED", function(self)
        self:CaptureFishingLoot()
        self.lootOpen = true
        self:SyncFishing()
    end)
    self:RegisterEvent("LOOT_SLOT_CLEARED", function(self, _, slot) self:CollectFishingLoot(slot) end)
    self:RegisterEvent("LOOT_CLOSED", function(self)
        self.fishingLoot = nil
        self.lootOpen = false
        self:SyncFishing()
    end)
    self:RegisterEvent("PLAYER_LOGOUT", function(self)
        self.active = false
        self:SyncFishing()
    end)
    if not self.updater then self.updater = self:TrackFrame(CreateFrame("Frame")) end
    local elapsed = 0
    self.updater:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed >= 0.1 then
            elapsed = 0
            self:SyncFishing() -- keyboard focus has no general change event
            self:UpdateFishingSession()
        end
    end)
    self.updater:Show()
    self:SyncFishing()
    self:UpdateFishingSession()
    self:EnableEnchantingTooltips()
end

function mod:OnDisable()
    self.active = false
    self.capturing = false
    if self.bindButton then self.bindButton:EnableKeyboard(false) end
    if self.updater then self.updater:SetScript("OnUpdate", nil) end
    self.fishingLoot = nil
    self:SyncFishing()
    self:UpdateFishingSession()
end

function mod:BuildFishingConfigUI(parent, offset)
    local title = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 24, offset)
    title:SetText("One-button fishing")
    local bind = CreateFrame("Button", "m_utilsFishingBind", parent, "UIPanelButtonTemplate")
    bind:SetPoint("TOPLEFT", 24, offset - 30)
    bind:SetSize(290, 28)
    bind:EnableKeyboard(false)
    self.bindButton = bind
    self.fishingStatus = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.fishingStatus:SetPoint("TOPLEFT", 24, offset - 76)
    self.fishingStatus:SetWidth(parent:GetWidth() - 48)
    self.fishingStatus:SetJustifyH("LEFT")
    local function StopCapture()
        self.capturing = false
        bind:EnableKeyboard(false)
        self:SyncFishing()
    end
    bind:SetScript("OnClick", function()
        if InCombatLockdown() then self:Print("Change the fishing key outside combat."); return end
        self.capturing = true
        bind:EnableKeyboard(true)
        bind:SetPropagateKeyboardInput(false)
        bind:SetText("Press a key (Escape cancels)")
        self:SyncFishing()
    end)
    local modifiers = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true }
    bind:SetScript("OnKeyDown", function(_, key)
        if not self.capturing then return end
        if key == "ESCAPE" or InCombatLockdown() then StopCapture(); return end
        if modifiers[key] then return end
        self.db.fishingKey = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
            .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
        StopCapture()
    end)
    bind:SetScript("OnHide", function() if self.capturing then StopCapture() end end)
    local clear = CreateFrame("Button", "m_utilsFishingClear", parent, "UIPanelButtonTemplate")
    clear:SetPoint("TOPLEFT", 326, offset - 30)
    clear:SetSize(110, 28)
    clear:SetText("Clear key")
    clear:SetScript("OnClick", function()
        if InCombatLockdown() then self:Print("Change the fishing key outside combat."); return end
        self.db.fishingKey = nil
        StopCapture()
    end)
    local help = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    help:SetPoint("TOPLEFT", 24, offset - 126)
    help:SetWidth(parent:GetWidth() - 48)
    help:SetJustifyH("LEFT")
    help:SetText("Your key equips the usable bound or non-bindable rod with the highest permanent Fishing bonus, then casts on the next press. "
        .. "Ties keep your equipped rod. Equipment bonuses are read from English tooltips; temporary lures do not affect ranking. "
        .. "Unbound rods that can become soulbound must be equipped manually. The key is borrowed while Fishing is learned and a rod is equipped or eligible in your bags. "
        .. "Press again when you hear or see the splash to reel in. Nothing fishes automatically.\n\n"
        .. "Soft-interact settings are adjusted while your line is out, then restored. Face your bobber: "
        .. "another nearby object can be selected by the game's interact targeting. Normal interaction range and loot settings apply.\n\n"
        .. "Your first cast opens a draggable session frame with caught items and elapsed time, including breaks. "
        .. "It shows total vendor value and, when available, an Auctionator estimate; missing prices are marked. "
        .. "Looting a Tightly Sealed Trunk caught this session replaces the trunk with its collected contents. "
        .. "Click End session to clear it; your next cast starts fresh. Sessions reset on reload or logout.\n\n"
        .. "Equipment only changes on your keypress outside combat; original weapons are not restored automatically. "
        .. "No automatic lures, sound changes, or extra slash commands.")
    self:SyncFishing() -- also restores saved CVar leftovers when the module is off
end

function mod:BuildConfigUI(parent, offset)
    local fishingTab = CreateFrame("Button", "m_utilsProfessionsFishingTab", parent, "UIPanelButtonTemplate")
    fishingTab:SetPoint("TOPLEFT", 24, offset)
    fishingTab:SetSize(180, 28)
    fishingTab:SetText("Fishing")
    local enchantingTab = CreateFrame("Button", "m_utilsProfessionsEnchantingTab", parent, "UIPanelButtonTemplate")
    enchantingTab:SetPoint("TOPLEFT", 212, offset)
    enchantingTab:SetSize(180, 28)
    enchantingTab:SetText("Enchanting")
    local fishing = CreateFrame("Frame", "m_utilsProfessionsFishing", parent)
    fishing:SetPoint("TOPLEFT", 0, offset - 38)
    fishing:SetSize(parent:GetWidth(), parent:GetHeight() + offset - 48)
    local enchanting = CreateFrame("Frame", "m_utilsProfessionsEnchanting", parent)
    enchanting:SetPoint("TOPLEFT", 0, offset - 38)
    enchanting:SetSize(fishing:GetWidth(), fishing:GetHeight())
    self:BuildFishingConfigUI(fishing, 0)
    self:BuildEnchantingConfigUI(enchanting, 0)
    local function SelectPage(isFishing)
        if isFishing then
            enchanting:Hide()
            fishing:Show()
            fishingTab:LockHighlight()
            enchantingTab:UnlockHighlight()
        else
            fishing:Hide()
            enchanting:Show()
            fishingTab:UnlockHighlight()
            enchantingTab:LockHighlight()
        end
    end
    fishingTab:SetScript("OnClick", function() SelectPage(true) end)
    enchantingTab:SetScript("OnClick", function() SelectPage(false) end)
    SelectPage(true)
end
