local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_professions",
    description = "Profession helpers and shared Activity sessions for loot, gathering, crafting, and skill gains.",
    defaultEnabled = true,
})

function mod:GetActivityAuctionProvider()
    return self.db.activityAuctionProvider == "auctionator" and "auctionator" or "tsm_min_buyout"
end

function mod:SetActivityAuctionProvider(provider)
    if provider ~= "tsm_min_buyout" and provider ~= "auctionator" then return end
    local changed = self:GetActivityAuctionProvider() ~= provider
    self.db.activityAuctionProvider = provider
    if self.activityAuctionProviderChecks then
        for key, check in pairs(self.activityAuctionProviderChecks) do
            check:SetChecked(key == provider)
        end
    end
    if changed and self.activitySession and self.sessionFrame then
        self:RefreshActivityValues()
        self:RefreshActivityRates()
        self.activitySession.valuesUpdatedAt = GetTime()
    end
end

function mod:GetActivityAuctionPriceLookup()
    local lookup
    if self:GetActivityAuctionProvider() == "auctionator" then
        local api = Auctionator and Auctionator.API and Auctionator.API.v1
        local getPrice = api and api.GetAuctionPriceByItemID
        if type(getPrice) ~= "function" then return nil end
        lookup = function(item) return getPrice("m_utils", item.id) end
    else
        local api = TSM_API
        if type(api) ~= "table" or type(api.ToItemString) ~= "function"
            or type(api.GetCustomPriceValue) ~= "function" then return nil end
        lookup = function(item)
            if type(item.link) ~= "string" then return nil end
            local itemString = api.ToItemString(item.link)
            if type(itemString) ~= "string" then return nil end
            return api.GetCustomPriceValue("DBMinBuyout", itemString)
        end
    end
    return function(item)
        local ok, price = pcall(lookup, item)
        if ok and type(price) == "number" and price > 0 and price < math.huge then return price end
    end
end

function mod:FormatProfessionMoney(copper, unpriced)
    copper = math.floor(copper + 0.5)
    local gold, silver = math.floor(copper / 10000), math.floor(copper / 100) % 100
    local text
    if gold > 0 then
        text = gold .. "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12|t "
            .. silver .. "|TInterface\\MoneyFrame\\UI-SilverIcon:12:12|t"
    else
        text = (copper % 100) .. "|TInterface\\MoneyFrame\\UI-CopperIcon:12:12|t"
        if silver > 0 then text = silver .. "|TInterface\\MoneyFrame\\UI-SilverIcon:12:12|t " .. text end
    end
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
    self:EnableActivityTracking()
    self:RestoreActivitySession()
    self:SeedActivityXP()
    self:RefreshActivityZone()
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
        self:RegisterEvent(event, function(self, _, unit)
            if not InCombatLockdown() and unit == "player" then
                self:SyncFishing()
            end
        end)
    end
    self:RegisterEvent("LOOT_READY", self.CaptureActivityLoot)
    self:RegisterEvent("PLAYER_XP_UPDATE", function(self, _, unit)
        if issecretvalue and issecretvalue(unit) or unit and unit ~= "player" then return end
        self:NoteActivityXP()
    end)
    self:RegisterEvent("PLAYER_LEVEL_UP", function(self)
        local session = self.activitySession
        if not session or not UnitXP or type(session.lastXP) ~= "number" then return end
        local xp = UnitXP("player")
        if issecretvalue and issecretvalue(xp) or type(xp) ~= "number" then return end
        -- The level event can arrive before the XP bar has reset.
        if xp < session.lastXP then self:NoteActivityXP() end
    end)
    self:RegisterEvent("BAG_UPDATE_DELAYED", function(self)
        self:TrackSessionTrunks()
        self:RefreshFishingRod()
        self:SyncFishing()
    end)
    self:RegisterEvent("SKILL_LINES_CHANGED", function(self)
        self:RefreshActivitySkills()
        self:RefreshFishingRod()
        self:SyncFishing()
    end)
    self:RegisterEvent("LOOT_OPENED", function(self)
        self:CaptureActivityLoot()
        self.lootOpen = true
        self:SyncFishing()
    end)
    self:RegisterEvent("LOOT_SLOT_CLEARED", self.ClearActivityLootSlot)
    self:RegisterEvent("LOOT_CLOSED", function(self)
        self:CloseActivityLoot()
        self.lootOpen = false
        self:SyncFishing()
    end)
    self:RegisterEvent("PLAYER_LOGOUT", function(self)
        self:PauseActivitySession()
        self:SaveActivitySession()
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
            self:UpdateActivitySession()
        end
    end)
    self.updater:Show()
    self:SyncFishing()
    self:UpdateActivitySession()
end

function mod:OnDisable()
    self:SaveActivitySession()
    self.active = false
    self.capturing = false
    if self.bindButton then self.bindButton:EnableKeyboard(false) end
    if self.updater then self.updater:SetScript("OnUpdate", nil) end
    self.activityLoot, self.activityAction, self.pendingActivityLoot = nil, nil, {}
    self:SyncFishing()
    self:UpdateActivitySession()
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
        .. "Use the Activity session tab to start shared loot/profession tracking, or enable Auto-start on Fishing there. "
        .. "The session includes collected items, elapsed time, skill gains, vendor value and optional AH estimates. "
        .. "Trunks acquired this session are replaced by their collected contents without double-counting value.\n\n"
        .. "Equipment only changes on your keypress outside combat; original weapons are not restored automatically. "
        .. "No automatic lures, sound changes, or extra slash commands.")
    self:SyncFishing() -- also restores saved CVar leftovers when the module is off
end

function mod:BuildConfigUI(parent, offset)
    local definitions = {
        { id = "Fishing", name = "Fishing", build = self.BuildFishingConfigUI },
        { id = "Activity", name = "Activity session", build = self.BuildActivityConfigUI },
        { id = "ActivityHistory", name = "Activity history", build = self.BuildActivityHistoryConfigUI },
    }
    local tabs, pages = {}, {}
    local function SelectPage(selected)
        for i, page in ipairs(pages) do
            if i == selected then page:Show(); tabs[i]:LockHighlight()
            else page:Hide(); tabs[i]:UnlockHighlight() end
        end
    end
    for i, definition in ipairs(definitions) do
        local tab = CreateFrame("Button", "m_utilsProfessions" .. definition.id .. "Tab", parent, "UIPanelButtonTemplate")
        tab:SetPoint("TOPLEFT", 24 + (i - 1) * 188, offset)
        tab:SetSize(180, 28)
        tab:SetText(definition.name)
        tab:SetScript("OnClick", function() SelectPage(i) end)
        local page = CreateFrame("Frame", "m_utilsProfessions" .. definition.id, parent)
        page:SetPoint("TOPLEFT", 0, offset - 38)
        page:SetSize(parent:GetWidth(), parent:GetHeight() + offset - 48)
        definition.build(self, page, 0)
        tabs[i], pages[i] = tab, page
    end
    SelectPage(1)
end
