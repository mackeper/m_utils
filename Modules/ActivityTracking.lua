local addon = _G.m_utils
if not addon then return end
local mod = addon:GetModule("m_professions")

-- Configure propagation while the addon loads, never from a combat-time
-- callback. This observes keys without consuming movement, bindings, or typing.
local input = mod:TrackFrame(CreateFrame("Frame", nil, UIParent))
input:SetFrameStrata("TOOLTIP")
input:EnableKeyboard(true)
input:SetPropagateKeyboardInput(true)
input:SetScript("OnKeyDown", function() mod:OnActivityInput() end)
input:Hide()
mod.activityInput = input

mod.activityKinds = {
    { key = "loot", name = "ordinary loot" },
    { key = "fishing", name = "Fishing", skillLine = 356, spell = 7620 },
    { key = "skinning", name = "Skinning", skillLine = 393, spell = 8613 },
    { key = "mining", name = "Mining", skillLine = 186, spell = 2575, crafting = true },
    { key = "herbalism", name = "Herbalism", skillLine = 182, spell = 2366 },
    { key = "alchemy", name = "Alchemy", skillLine = 171, crafting = true },
    { key = "blacksmithing", name = "Blacksmithing", skillLine = 164, crafting = true },
    { key = "enchanting", name = "Enchanting", skillLine = 333, crafting = true },
    { key = "engineering", name = "Engineering", skillLine = 202, crafting = true },
    { key = "leatherworking", name = "Leatherworking", skillLine = 165, crafting = true },
    { key = "tailoring", name = "Tailoring", skillLine = 197, crafting = true },
    { key = "cooking", name = "Cooking", skillLine = 185, crafting = true },
    { key = "firstAid", name = "First Aid", skillLine = 129, crafting = true },
    { key = "disenchanting", name = "Disenchanting", skillLine = 333, spell = 13262 },
}

function mod:ActivitySkillLine(key)
    for _, kind in ipairs(self.activityKinds) do
        if kind.key == key then return kind.skillLine end
    end
end

function mod:GetActivitySkills()
    local skills = {}
    if not GetProfessions or not GetProfessionInfo then return skills end
    for _, index in pairs({ GetProfessions() }) do
        local name, _, rank, maximum, _, _, id = GetProfessionInfo(index)
        if name and rank and maximum and id then
            skills[id] = { name = name, rank = rank, maximum = maximum }
        end
    end
    return skills
end

function mod:RefreshActivityRecipes()
    self.activityRecipes = self.activityRecipes or {}
    local skills = self:GetActivitySkills()
    local function Scan(name, count, getLink)
        if not name or not count or not getLink then return end
        local key
        for _, kind in ipairs(self.activityKinds) do
            if kind.crafting and skills[kind.skillLine] and skills[kind.skillLine].name == name then key = kind.key end
        end
        local smelting = C_Spell.GetSpellInfo(2656)
        if smelting and name == smelting.name then key = "mining" end
        if not key then return end
        for i = 1, count do
            local link = getLink(i)
            local spell = link and tonumber(link:match("enchant:(%d+)") or link:match("spell:(%d+)"))
            if spell then
                self.activityRecipes[spell] = key
            end
        end
    end
    if GetTradeSkillLine and GetNumTradeSkills then
        Scan(GetTradeSkillLine(), GetNumTradeSkills(), GetTradeSkillRecipeLink)
    end
    if GetCraftDisplaySkillLine and GetNumCrafts then
        Scan(GetCraftDisplaySkillLine(), GetNumCrafts(), GetCraftRecipeLink)
    end
end

function mod:ActivitySpellKind(spell)
    if (issecretvalue and issecretvalue(spell)) or type(spell) ~= "number" then return end
    if self.activityRecipes[spell] then return self.activityRecipes[spell] end
    local info = C_Spell.GetSpellInfo(spell)
    if not info then return end
    for _, kind in ipairs(self.activityKinds) do
        local reference = kind.spell and C_Spell.GetSpellInfo(kind.spell)
        if reference and reference.name == info.name then return kind.key end
    end
end

function mod:MaybeStartActivity(kind, baseline)
    self:CheckActivityInactivity()
    local session = self.activitySession
    if session and session.paused then
        if (session.autoPaused and self.db.sessionAutoPause ~= false)
            or (not session.autoPaused and kind and kind == session.kind) then self:ResumeActivitySession(kind)
        else return end
    end
    if not self.activitySession and kind and self.db.autoStart[kind] == true then
        self:StartActivitySession(kind, baseline)
    end
    local line = self:ActivitySkillLine(kind)
    if self.activitySession and kind then self.activitySession.kind = kind end
    if self.activitySession and line then self.activitySession.lastSkill = line end
    if self.activitySession then self.activitySession.lastActivityAt = GetTime() end
end

function mod:OnActivitySpell(event, unit, castGUID, spell)
    if unit ~= "player" then return end
    if issecretvalue and issecretvalue(castGUID) then castGUID = nil end
    if issecretvalue and issecretvalue(spell) then return end
    local previous = self.activityAction
    local sameCast = previous and castGUID and previous.castGUID == castGUID
    if not sameCast then
        self.activityAction = { kind = self:ActivitySpellKind(spell), castGUID = castGUID, at = GetTime() }
    end
    local action = self.activityAction
    action.at = GetTime()
    if action.kind and not action.suppressed then self:MaybeStartActivity(action.kind) end
end

function mod:ActivityLootKind(source, action)
    if IsFishingLoot() then return "fishing", action and action.suppressed end
    if action and not action.lootConsumed and GetTime() - action.at <= 3 then
        local kind = action.kind
        local creature = type(source) == "string" and source:match("^Creature%-")
        local item = type(source) == "string" and source:match("^Item%-")
        local object = type(source) == "string" and source:match("^GameObject%-")
        if ((kind == "mining" or kind == "herbalism") and (not source or object))
            or (kind == "skinning" and (not source or creature))
            or (kind == "disenchanting" and (not source or item)) then
            return kind, action.suppressed
        end
    end
    return "loot", false
end

local function Escape(text)
    return (text:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

-- Match Blizzard's localized money formats, not arbitrary money receipts.
local function MatchMoneyFormat(message, format)
    if type(format) ~= "string" then return end
    local parts, fields, offset = { "^" }, {}, 1
    while true do
        local first, last = format:find("%%%d*%$?[sd]", offset)
        if not first then break end
        parts[#parts + 1] = Escape(format:sub(offset, first - 1))
        parts[#parts + 1] = format:sub(last, last) == "d" and "(%d+)" or "(.-)"
        fields[#fields + 1] = tonumber(format:sub(first, last):match("%%(%d+)%$")) or (#fields + 1)
        offset = last + 1
    end
    parts[#parts + 1] = Escape(format:sub(offset)) .. "$"
    local captures, values = { message:match(table.concat(parts)) }, {}
    for i, index in ipairs(fields) do
        values[index] = captures[i]
    end
    return values[1], values[2]
end

local function MoneyFormatVariants(format)
    local variants = { format }
    local function Expand(text)
        local first, last, words = text:find("|4([^;]*);")
        local a, b, one, two = text:find("|1([^;]*);([^;]*);")
        if a and (not first or a < first) then first, last, words = a, b, one .. ":" .. two end
        if not first then variants[#variants + 1] = text; return end
        for word in words:gmatch("[^:]+") do Expand(text:sub(1, first - 1) .. word .. text:sub(last + 1)) end
    end
    Expand(format)
    return variants
end

local function MoneyTextToCopper(money)
    local total, found = 0, false
    for _, coin in ipairs({ { GOLD_AMOUNT, 10000 }, { SILVER_AMOUNT, 100 }, { COPPER_AMOUNT, 1 } }) do
        local format = coin[1]
        if type(format) == "string" then
            for _, variant in ipairs(MoneyFormatVariants(format)) do
                local first, last = variant:find("%%%d*%$?d")
                if first then
                    local pattern = Escape(variant:sub(1, first - 1)) .. "(%d+)" .. Escape(variant:sub(last + 1))
                    local amount = money:match(pattern)
                    if amount then total, found = total + tonumber(amount) * coin[2], true; break end
                end
            end
        end
    end
    if not found then
        for _, coin in ipairs({ { "UI%-GoldIcon", 10000 }, { "UI%-SilverIcon", 100 }, { "UI%-CopperIcon", 1 } }) do
            local amount = money:match("(%d+)%s*|T[^|]*" .. coin[1])
            if amount then total, found = total + tonumber(amount) * coin[2], true end
        end
    end
    if found then return total end
end

local function ParseActivityMoney(message)
    for _, name in ipairs({ "YOU_LOOT_MONEY_GUILD", "YOU_LOOT_MONEY_MOD",
        "LOOT_MONEY_SPLIT_GUILD", "LOOT_MONEY_SPLIT_MOD", "YOU_LOOT_MONEY", "LOOT_MONEY_SPLIT" }) do
        local money, extra = MatchMoneyFormat(message, _G[name])
        if money then
            local total = MoneyTextToCopper(money)
            if total and name:match("_MOD$") and extra then total = total + (MoneyTextToCopper(extra) or 0) end
            if total and total > 0 then return total end
            return
        end
    end
end

function mod:OnActivityMoneyMessage(_, message)
    if (issecretvalue and issecretvalue(message)) or type(message) ~= "string" then return end
    local copper = ParseActivityMoney(message)
    if not copper then return end
    self:CollectActivityGold(copper)
end

-- Match the client's localized self-only formats, including positional printf
-- arguments; never accept another player's loot or infer gains from bag deltas.
local function ParseSelfLoot(message)
    local formats = {
        { LOOT_ITEM_SELF_MULTIPLE }, { LOOT_ITEM_SELF },
        { LOOT_ITEM_CREATED_SELF_MULTIPLE, true }, { LOOT_ITEM_CREATED_SELF, true },
    }
    for _, entry in ipairs(formats) do
        local format = entry[1]
        if format then
            local parts, fields, offset = { "^" }, {}, 1
            while true do
                local first, last = format:find("%%%d*%$?[sd]", offset)
                if not first then break end
                local kind = format:sub(last, last)
                parts[#parts + 1] = Escape(format:sub(offset, first - 1))
                parts[#parts + 1] = kind == "d" and "(%d+)" or "(.-)"
                fields[#fields + 1] = kind
                offset = last + 1
            end
            parts[#parts + 1] = Escape(format:sub(offset)) .. "$"
            local values = { message:match(table.concat(parts)) }
            if #values > 0 then
                local link, quantity = nil, 1
                for i, kind in ipairs(fields) do
                    if kind == "s" and values[i]:find("|Hitem:", 1, true) then link = values[i] end
                    if kind == "d" then quantity = tonumber(values[i]) end
                end
                if link then return link, quantity, entry[2] end
            end
        end
    end
end

function mod:PruneActivityLoot()
    local pending = {}
    for _, item in ipairs(self.pendingActivityLoot) do
        if item.remaining > 0 and (not item.closedAt or GetTime() - item.closedAt <= 2) then
            pending[#pending + 1] = item
        end
    end
    self.pendingActivityLoot = pending
end

function mod:OnActivityLootMessage(_, message)
    if (issecretvalue and issecretvalue(message)) or type(message) ~= "string" then return end
    local link, quantity, created = ParseSelfLoot(message)
    if not link or not quantity or quantity <= 0 then return end
    local id = tonumber(link:match("item:(%d+)"))
    if not id then return end
    self:PruneActivityLoot()
    if created then
        local action = self.activityAction
        local recent = action and GetTime() - action.at <= 3
        if recent and action.suppressed then return end
        self:MaybeStartActivity(recent and action.kind)
        self:CollectActivityItem(id, link, quantity)
        return
    end
    -- Ordinary receipts must match a real loot window, excluding purchases,
    -- mail, bank transfers, trades and quest grants without a loot source.
    -- Prefer the newest window over unclaimed slots from earlier group loot.
    for i = #self.pendingActivityLoot, 1, -1 do
        local item = self.pendingActivityLoot[i]
        if item.id == id and item.remaining > 0 then
            local count = math.min(quantity, item.remaining)
            item.remaining = item.remaining - count
            quantity = quantity - count
            if not item.suppressed then
                self:MaybeStartActivity(item.kind, item.baseline)
                self:CollectActivityItem(id, link, count, item)
            end
            if quantity == 0 then break end
        end
    end
end

function mod:ClearActivityLootSlot(_, slot)
    if self.activityLoot then self.activityLoot.slots[slot] = false end
end

function mod:CloseActivityLoot()
    if self.activityLoot and self.activityLoot.action then self.activityLoot.action.lootConsumed = true end
    for _, item in ipairs(self.pendingActivityLoot) do
        if not item.closedAt then item.closedAt = GetTime() end
    end
    self.activityLoot = nil
end

function mod:EnableActivityTracking()
    if type(self.db.autoStart) ~= "table" then self.db.autoStart = {} end
    if self.db.sessionAutoPause == nil then self.db.sessionAutoPause = true end
    if self.db.sessionShowTotals == nil and self.db.sessionShowRates == nil
        and type(self.db.sessionHourlyRates) == "boolean" then
        self.db.sessionShowTotals = not self.db.sessionHourlyRates
        self.db.sessionShowRates = self.db.sessionHourlyRates
    else
        if type(self.db.sessionShowTotals) ~= "boolean" then self.db.sessionShowTotals = true end
        if type(self.db.sessionShowRates) ~= "boolean" then self.db.sessionShowRates = true end
    end
    self.pendingActivityLoot, self.activityLoot, self.activityAction = {}, nil, nil
    self.activityInput:Show()
    self:RegisterEvent("GLOBAL_MOUSE_DOWN", self.OnActivityInput)
    -- Propagating keyboard frames may not receive standalone modifier presses.
    self:RegisterEvent("MODIFIER_STATE_CHANGED", function(self, _, _, down)
        if down == 1 then self:OnActivityInput() end
    end)
    self:RefreshActivityRecipes()
    for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_SUCCEEDED" }) do
        self:RegisterEvent(event, self.OnActivitySpell)
    end
    for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "CRAFT_SHOW", "CRAFT_UPDATE" }) do
        if C_EventUtils.IsEventValid(event) then
            self:RegisterEvent(event, self.RefreshActivityRecipes)
        end
    end
    self:RegisterEvent("CHAT_MSG_LOOT", self.OnActivityLootMessage)
    self:RegisterEvent("CHAT_MSG_MONEY", self.OnActivityMoneyMessage)
    for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
        self:RegisterEvent(event, self.RefreshActivityZone)
    end
end

function mod:RefreshActivityControls()
    if not self.activityStartButton then return end
    self.activityStartButton:SetEnabled(self.active == true and not self.activitySession)
    self.activityEndButton:SetEnabled(self.active == true and self.activitySession ~= nil)
    local paused = self.activitySession and self.activitySession.paused
    self.activityPauseButton:SetEnabled(self.active == true and self.activitySession ~= nil)
    self.activityPauseButton:SetText(paused and "Resume session" or "Pause session")
    self.activityStatus:SetText(not self.active and "Enable m_professions to track a session."
        or (self.activitySession and self.activitySession.autoPaused
            and "Session auto-paused after 60 seconds idle; input, loot, XP, or profession activity resumes it."
            or paused and "Session paused; resume manually or begin the same activity again."
            or self.activitySession and "Session running; all supported activities are tracked."
            or "No session running. Start manually, or enable an auto-start activity below."))
end

function mod:BuildActivityConfigUI(parent, offset)
    if type(self.db.autoStart) ~= "table" then self.db.autoStart = {} end
    local start = CreateFrame("Button", "m_utilsActivityStart", parent, "UIPanelButtonTemplate")
    start:SetPoint("TOPLEFT", 24, offset)
    start:SetSize(150, 28)
    start:SetText("Start session")
    start:SetScript("OnClick", function() self:StartActivitySession() end)
    local finish = CreateFrame("Button", "m_utilsActivityEnd", parent, "UIPanelButtonTemplate")
    finish:SetPoint("TOPLEFT", 182, offset)
    finish:SetSize(150, 28)
    finish:SetText("End session")
    finish:SetScript("OnClick", function() self:EndActivitySession() end)
    self.activityStartButton, self.activityEndButton = start, finish
    local pause = CreateFrame("Button", "m_utilsActivityPause", parent, "UIPanelButtonTemplate")
    pause:SetPoint("TOPLEFT", 24, offset - 40)
    pause:SetSize(150, 28)
    pause:SetScript("OnClick", function() self:ToggleActivityPause() end)
    self.activityPauseButton = pause
    local fontSlider = CreateFrame("Slider", "m_utilsActivityFontSize", parent, "OptionsSliderTemplate")
    fontSlider:SetPoint("TOPLEFT", 390, offset - 12)
    fontSlider:SetSize(260, 16)
    fontSlider:SetMinMaxValues(10, 18)
    fontSlider:SetValueStep(1)
    fontSlider:SetObeyStepOnDrag(true)
    _G.m_utilsActivityFontSizeLow:SetText("10")
    _G.m_utilsActivityFontSizeHigh:SetText("18")
    fontSlider:SetScript("OnValueChanged", function(_, value)
        local size = math.max(10, math.min(18, math.floor(value + 0.5)))
        self.db.sessionFontSize = size
        _G.m_utilsActivityFontSizeText:SetText("Session font size: " .. size)
        self:ApplyActivityFontSize()
    end)
    fontSlider:SetValue(self.db.sessionFontSize or 12)
    local scaleSlider = CreateFrame("Slider", "m_utilsActivityScale", parent, "OptionsSliderTemplate")
    scaleSlider:SetPoint("TOPLEFT", 680, offset - 12)
    scaleSlider:SetSize(150, 16)
    scaleSlider:SetMinMaxValues(50, 150)
    scaleSlider:SetValueStep(5)
    scaleSlider:SetObeyStepOnDrag(true)
    _G.m_utilsActivityScaleLow:SetText("50%")
    _G.m_utilsActivityScaleHigh:SetText("150%")
    scaleSlider:SetScript("OnValueChanged", function(_, value)
        local percent = math.max(50, math.min(150, math.floor(value / 5 + 0.5) * 5))
        self.db.sessionScale = percent / 100
        _G.m_utilsActivityScaleText:SetText("Session scale: " .. percent .. "%")
        self:ApplyActivityScale()
    end)
    local savedScale = self.db.sessionScale
    if type(savedScale) ~= "number" or savedScale ~= savedScale or savedScale == math.huge or savedScale == -math.huge then savedScale = 1 end
    scaleSlider:SetValue(savedScale * 100)
    self.activityStatus = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.activityStatus:SetPoint("TOPLEFT", 182, offset - 42)
    self.activityStatus:SetWidth(parent:GetWidth() - 206)
    self.activityStatus:SetJustifyH("LEFT")
    local title = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 24, offset - 82)
    title:SetText("Auto-start (per character; all off by default)")
    self.activityAutoChecks = {}
    for i, kind in ipairs(self.activityKinds) do
        local check = CreateFrame("CheckButton", "m_utilsActivityAuto" .. i, parent, "UICheckButtonTemplate")
        check:SetPoint("TOPLEFT", 24 + ((i - 1) % 2) * 390, offset - 108 - math.floor((i - 1) / 2) * 34)
        check:SetSize(28, 28)
        _G["m_utilsActivityAuto" .. i .. "Text"]:SetText("Auto-start on " .. kind.name)
        check:SetChecked(self.db.autoStart[kind.key] == true)
        check:SetScript("OnClick", function(button) self.db.autoStart[kind.key] = button:GetChecked() == true end)
        self.activityAutoChecks[kind.key] = check
    end
    local providerTitle = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    providerTitle:SetPoint("TOPLEFT", 24, offset - 350)
    providerTitle:SetText("AH price provider (per character)")
    self.activityAuctionProviderChecks = {}
    for i, provider in ipairs({
        { key = "tsm_min_buyout", name = "TSM Min Buyout" },
        { key = "auctionator", name = "Auctionator" },
    }) do
        local check = CreateFrame("CheckButton", "m_utilsActivityAuctionProvider" .. i, parent, "UICheckButtonTemplate")
        check:SetPoint("TOPLEFT", 24 + (i - 1) * 220, offset - 370)
        check:SetSize(28, 28)
        _G["m_utilsActivityAuctionProvider" .. i .. "Text"]:SetText(provider.name)
        check:SetChecked(self:GetActivityAuctionProvider() == provider.key)
        check:SetScript("OnClick", function() self:SetActivityAuctionProvider(provider.key) end)
        self.activityAuctionProviderChecks[provider.key] = check
    end
    local help = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    help:SetPoint("TOPLEFT", 24, offset - 404)
    help:SetWidth(parent:GetWidth() - 48)
    help:SetJustifyH("LEFT")
    help:SetText("TSM Min Buyout is the default and uses TSM's last available realm minimum buyout. "
        .. "The selected provider has no automatic fallback.\n\n"
        .. "Auto-start choices only start a session; they do not filter its items. Ordinary loot means mobs and containers, "
        .. "not profession loot. Crafting recipes are recognized from your opened profession windows.\n\n"
        .. "Items are counted only when received, using your own loot/crafting messages. Purchases, mail, trades, and bank transfers "
        .. "are excluded. Values are gross output values, not profit after materials. Hover the skill display for all profession gains.\n\n"
        .. "Use the Total and Rate/h icons independently. Click item, vendor, or AH headers to sort; right-click an item to exclude "
        .. "or include it in summaries. Exclusions stay with the session. History keeps excluded items in gray, read-only.\n\n"
        .. "After 60 seconds without input, loot, XP, or profession activity, sessions auto-pause. "
        .. "Any key/mouse press or tracked activity resumes them. "
        .. "Manual Pause freezes time and tracking; the same activity resumes it, or use Resume. Sessions are saved per character "
        .. "and restored paused after reload/logout. End session archives it in Activity history.")
    self:RefreshActivityControls()
end
