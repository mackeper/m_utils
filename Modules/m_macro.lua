local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_macro",
    description = "Create account or character macros. Managed consumables and bound-equipment presets update automatically.",
    defaultEnabled = true,
})

local presets = {
    { name = "Skull", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8",
        description = "Marks your mouseover or current target with a skull, subject to normal marking permissions.",
        body = "/tm [@mouseover,exists][@target,exists] 8" },
    { name = "Ping", icon = "Interface\\Minimap\\UI-Minimap-Ping-Center",
        description = "Pings your mouseover or current target, or sends a normal cursor ping if neither exists.",
        body = "/ping [@mouseover,exists][@target,exists] Ping\n/stopmacro [@mouseover,exists][@target,exists]\n/ping" },
    { name = "Spell", description = "Casts the spell entered below, or previews an editable SPELL_NAME placeholder.",
        argument = "SPELL_NAME", body = "#showtooltip\n/cast " },
    { name = "Mouseover (friendly)", argument = "SPELL_NAME", tooltipSpell = true,
        description = "Casts on a living friendly mouseover, then a friendly target, then yourself.",
        body = "#showtooltip\n/cast [@mouseover,help,nodead][@target,help,nodead][@player] " },
    { name = "Interrupt spell", argument = "SPELL_NAME",
        description = "Stops your current cast, then casts the entered interrupt using the target priorities shown in the preview.",
        body = "#showtooltip\n/stopcasting\n/cast [@mouseover,harm,nodead][@focus,harm,nodead][] " },
    { name = "Cancel aura", description = "Removes the named buff if it can be canceled.",
        argument = "SPELL_NAME", body = "#showtooltip\n/cancelaura " },
    { name = "Use item", description = "Uses the item entered below, following normal WoW item-use rules.",
        argument = "ITEM_NAME", body = "#showtooltip\n/use " },
    { name = "Pet attack spell", description = "Orders your pet to attack and casts the entered spell.",
        argument = "SPELL_NAME", body = "#showtooltip\n/petattack\n/cast " },
    { name = "Cursor spell", description = "Places a ground-targeted spell at the cursor without a separate targeting click.",
        argument = "SPELL_NAME", body = "#showtooltip\n/cast [@cursor] " },
    { name = "BestFood", consumable = true,
        description = "Managed macro: prefers Well Fed food when not Well Fed, then health restoration. Updates outside combat." },
    { name = "BestDrink", consumable = true,
        description = "Managed macro: prefers Well Fed drink when not Well Fed, then mana restoration. Updates outside combat." },
    { name = "Sit", description = "Makes your character sit down.",
        icon = "Interface\\Icons\\Spell_Nature_Sleep", body = "/sit" },
    { name = "Best1HandShield", equipment = true,
        description = "Equips the highest-DPS usable one-hander and highest-armor shield. Confirmed-bound items only; outside combat." },
    { name = "Best2Hand", equipment = true,
        description = "Equips the highest-DPS usable two-handed weapon. Confirmed-bound items only; outside combat." },
    { name = "Best1HandOffhand", equipment = true,
        description = "Equips a healing-ranked one-hander and caster-held off-hand. Confirmed-bound items only; outside combat." },
    { name = "BestStaff", equipment = true,
        description = "Equips a healing-ranked usable staff. Confirmed-bound items only; outside combat. Paladins cannot use staves." },
    { name = "BestHpPotion", consumable = true,
        description = "Managed macro: selects the healing potion or Healthstone with the greatest average healing. Updates outside combat." },
    { name = "BestManaPotion", consumable = true,
        description = "Managed macro: selects the mana potion with the greatest average mana restoration. Updates outside combat." },
    { name = "BestHealthstone", consumable = true,
        description = "Managed macro: selects the usable Healthstone with the greatest healing. Never selects healing potions. Updates outside combat." },
    { name = "petattack", icon = "Interface\\Icons\\Ability_GhoulFrenzy",
        description = "Orders your pet to attack your target.", body = "/petattack" },
    { name = "petassist", icon = "Interface\\Icons\\Ability_Hunter_Pet_Assist",
        description = "Sets your pet to assist stance.", body = "/petassist" },
    { name = "petpassive", icon = "Interface\\Icons\\Ability_Seal",
        description = "Sets your pet to passive and orders it to follow you.", body = "/petpassive\n/petfollow" },
    { name = "petmoveto", icon = "Interface\\Icons\\Ability_Hunter_Pet_Goto",
        description = "Orders your pet to move to a chosen location.", body = "/petmoveto" },
    { name = "petfollow", icon = "Interface\\Icons\\Ability_Hunter_Pet_Follow",
        description = "Orders your pet to follow you without changing its stance.", body = "/petfollow" },
    { name = "petstay", icon = "Interface\\Icons\\Spell_Nature_TimeStop",
        description = "Orders your pet to stay at its current position.", body = "/petstay" },
    { name = "petdefensive", icon = "Interface\\Icons\\Ability_Defend",
        description = "Sets your pet to defensive stance.", body = "/petdefensive" },
    { name = "petmouseover", icon = "Interface\\Icons\\Ability_GhoulFrenzy",
        description = "Orders your pet to attack a living hostile mouseover, otherwise a living hostile target.",
        body = "/petattack [@mouseover,harm,nodead][@target,harm,nodead]" },
    { name = "View 1", icon = "Interface\\Icons\\INV_Misc_Spyglass_01",
        description = "Switches to saved camera view 1.", body = "/run SetView(1)" },
    { name = "View 2", icon = "Interface\\Icons\\INV_Misc_Spyglass_01",
        description = "Switches to saved camera view 2.", body = "/run SetView(2)" },
    { name = "View 3", icon = "Interface\\Icons\\INV_Misc_Spyglass_01",
        description = "Switches to saved camera view 3.", body = "/run SetView(3)" },
    { name = "View 4", icon = "Interface\\Icons\\INV_Misc_Spyglass_01",
        description = "Switches to saved camera view 4.", body = "/run SetView(4)" },
    { name = "View 5", icon = "Interface\\Icons\\INV_Misc_Spyglass_01",
        description = "Switches to saved camera view 5.", body = "/run SetView(5)" },
    { name = "Zoom in", icon = "Interface\\Buttons\\UI-PlusButton-Up",
        description = "Zooms the camera in by five increments.", body = "/run CameraZoomIn(5)" },
    { name = "Zoom out", icon = "Interface\\Buttons\\UI-MinusButton-Up",
        description = "Zooms the camera out by five increments.", body = "/run CameraZoomOut(5)" },
    { name = "Mouseover (hostile)", argument = "SPELL_NAME", tooltipSpell = true,
        description = "Casts on a living hostile mouseover, then a living hostile target.",
        body = "#showtooltip\n/cast [@mouseover,harm,nodead][@target,harm,nodead] " },
    { name = "Mouseover (any)", argument = "SPELL_NAME", tooltipSpell = true,
        description = "Casts on any living mouseover, friendly or hostile, then uses normal targeting.",
        body = "#showtooltip\n/cast [@mouseover,exists,nodead][] " },
    { name = "Spell (no toggle)", argument = "SPELL_NAME",
        description = "Casts the spell without toggling it off when pressed again, for spells that support this.",
        body = "#showtooltip\n/cast !" },
    { name = "Spell (pet attack)", argument = "SPELL_NAME", tooltipSpell = true,
        description = "Orders your pet to attack if it has no target, then casts the spell.",
        body = "#showtooltip\n/petattack [@pettarget,noexists]\n/cast " },
    { name = "Spell (pet attack, mouseover)", argument = "SPELL_NAME", tooltipSpell = true,
        description = "Orders your pet to attack if it has no target, then casts on a living hostile mouseover or target.",
        body = "#showtooltip\n/petattack [@pettarget,noexists]\n/cast [@mouseover,harm,nodead][@target,harm,nodead] " },
    { name = "Star", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1",
        description = "Marks your mouseover or current target with a star, subject to normal marking permissions.",
        body = "/tm [@mouseover,exists][@target,exists] 1" },
    { name = "Circle", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_2",
        description = "Marks your mouseover or current target with a circle, subject to normal marking permissions.",
        body = "/tm [@mouseover,exists][@target,exists] 2" },
    { name = "Diamond", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_3",
        description = "Marks your mouseover or current target with a diamond, subject to normal marking permissions.",
        body = "/tm [@mouseover,exists][@target,exists] 3" },
    { name = "Triangle", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_4",
        description = "Marks your mouseover or current target with a triangle, subject to normal marking permissions.",
        body = "/tm [@mouseover,exists][@target,exists] 4" },
    { name = "Moon", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_5",
        description = "Marks your mouseover or current target with a moon, subject to normal marking permissions.",
        body = "/tm [@mouseover,exists][@target,exists] 5" },
    { name = "Square", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_6",
        description = "Marks your mouseover or current target with a square, subject to normal marking permissions.",
        body = "/tm [@mouseover,exists][@target,exists] 6" },
    { name = "Cross", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7",
        description = "Marks your mouseover or current target with a cross, subject to normal marking permissions.",
        body = "/tm [@mouseover,exists][@target,exists] 7" },
    { name = "Layer Swap", description = "Swaps layers using LayerSwap or LayerAnarchy.",
        body = "/run local swap = LayerSwap_SwapKey or LayerAnarchy_Swap; if swap then swap() end" },
    { name = "Activity Start", description = "Starts an activity session if none is active. Requires m_professions enabled.",
        body = '/run m_utils:GetModule("m_professions"):StartActivitySession()' },
    { name = "Activity Stop", description = "Ends and archives the current activity session.",
        body = '/run m_utils:GetModule("m_professions"):EndActivitySession()' },
    { name = "Activity Pause", description = "Pauses or resumes the current activity session.",
        body = '/run m_utils:GetModule("m_professions"):ToggleActivityPause()' },
    { name = "Pet Care", description = "Revives a dead pet, calls an absent pet, or casts Mend Pet on an active pet.",
        body = "#showtooltip\n/cast [@pet,dead] Revive Pet; [nopet] Call Pet; Mend Pet" },
    { name = "Raptor Strike", description = "Starts attacking and attempts Mongoose Bite, then Raptor Strike.",
        body = "#showtooltip Raptor Strike\n/startattack\n/cast Mongoose Bite\n/cast Raptor Strike" },
    { name = "Arcane Shot", description = "Orders an idle pet to attack, starts attacking, and casts Arcane Shot.",
        body = "#showtooltip\n/petattack [@pettarget,noexists]\n/startattack\n/cast Arcane Shot" },
    { name = "Aimed Shot", description = "Starts attacking and casts Aimed Shot.",
        body = "#showtooltip\n/startattack\n/cast Aimed Shot" },
    { name = "Protection", description = "Stops casting, then uses Blessing of Protection on a friendly mouseover or target, otherwise Divine Protection.",
        body = "#showtooltip\n/stopcasting\n/cast [@mouseover,help,nodead][help,nodead] Blessing of Protection; Divine Protection" },
    { name = "Buff self", description = "Cycles self buffs; the sequence resets on target change or after leaving combat.",
        body = "#showtooltip\n/castsequence [@player] reset=target/combat Blessing of Might, !Devotion Aura, Righteous Fury, nop" },
    { name = "Judgement", description = "Stops casting and judges a hostile mouseover or target.",
        body = "#showtooltip Judgement\n/stopcasting\n/cast [@mouseover,harm,nodead][harm,nodead] Judgement" },
    { name = "Lay on Hands", description = "Stops casting and uses Lay on Hands on a friendly mouseover or normal target.",
        body = "#showtooltip\n/stopcasting\n/cast [@mouseover,help,nodead][] Lay on Hands" },
    { name = "Seal", description = "Casts Seal of the Crusader with Shift, Seal of Fury with Ctrl, or Seal of Righteousness otherwise.",
        body = "#showtooltip\n/cast [mod:shift] Seal of the Crusader; [mod:ctrl] Seal of Fury; Seal of Righteousness" },
    { name = "Enable m_utils", description = "Enables the m_utils addon and reloads the UI.",
        body = '/run C_AddOns.EnableAddOn("m_utils")\n/reload' },
    { name = "Campfire", description = "Places a Basic Campfire Kit at the cursor without a separate targeting click.",
        body = "#showtooltip Basic Campfire Kit\n/use [@cursor] Basic Campfire Kit" },
    { name = "Sleeping Bag", description = "Places a Cozy Sleeping Bag at your own position.",
        body = "#showtooltip Cozy Sleeping Bag\n/use [@player] Cozy Sleeping Bag" },
}

-- Icons in the lists, for presets that have none of their own. Others show their group's icon.
local listIcons = {
    BestFood = "INV_Misc_Food_15", BestDrink = "INV_Drink_07", BestHpPotion = "INV_Potion_54",
    BestManaPotion = "INV_Potion_76", BestHealthstone = "INV_Stone_04",
    Best1HandShield = "INV_Shield_04", Best2Hand = "INV_Axe_09", Best1HandOffhand = "INV_Misc_Orb_01",
    BestStaff = "INV_Staff_13", Campfire = "Spell_Fire_Fire", ["Sleeping Bag"] = "INV_Misc_Bag_10",
}

local presetGroups = {
    { name = "Util", icon = "INV_Misc_Wrench_01", presets = { 12, 40, 41, 42, 43, 44, 45, 46, 1, 2, 61, 62 } },
    { name = "Spell", icon = "INV_Misc_Book_09", presets = { 3, 37, 4, 35, 36, 5, 6, 8, 9, 38, 39 } },
    { name = "Consumables", icon = "INV_Potion_54", presets = { 7, 10, 11, 17, 18, 19 } },
    { name = "Equipment", icon = "INV_Sword_04", presets = { 13, 14, 15, 16 } },
    { name = "Pet", icon = "Ability_Hunter_BeastCall", presets = { 20, 21, 22, 23, 24, 25, 26, 27, 38, 39 } },
    { name = "Camera", icon = "INV_Misc_Spyglass_01", presets = { 28, 29, 30, 31, 32, 33, 34 } },
    { name = "AddOns", icon = "INV_Misc_Gear_01", presets = { 47, 48, 49, 50, 60 } },
}

local classPresets = {
    HUNTER = { 51, 52, 53, 54 },
    PALADIN = { 55, 56, 57, 58, 59 },
}

function mod:GetExistingMacros()
    local macros = {}
    local accountLimit = MAX_ACCOUNT_MACROS or 120
    for index = 1, accountLimit + (MAX_CHARACTER_MACROS or 18) do
        local name, icon, body = GetMacroInfo(index)
        if name then
            local isAccount = index <= accountLimit
            local slot = isAccount and index or index - accountLimit
            macros[#macros + 1] = {
                index = index, name = name, icon = icon, body = body or "",
                scope = isAccount and "account" or "character",
                label = (isAccount and "Account " or "Character ") .. slot .. ": " .. name,
            }
        end
    end
    return macros
end

local function CreateScopedMacro(scope, name, body, icon, reuseExisting)
    local accountLimit = MAX_ACCOUNT_MACROS or 120
    local limit = scope == "account" and accountLimit or (MAX_CHARACTER_MACROS or 18)
    local offset = scope == "account" and 0 or accountLimit
    for index = offset + 1, offset + limit do
        local existingName, existingIcon, existingBody = GetMacroInfo(index)
        if existingName == name then
            if reuseExisting and existingBody == body then
                if icon and existingIcon == 134400 then EditMacro(index, nil, icon) end
                return index, name .. " already exists in " .. scope .. " macros."
            end
            return nil, name .. " already exists in " .. scope .. " macros; nothing was overwritten."
        end
    end
    local accountCount, characterCount = GetNumMacros()
    local count = scope == "account" and accountCount or characterCount
    if count >= limit then return nil, "No free " .. scope .. " macro slots." end

    -- Use nil, not false: older clients interpret any non-nil value as character scope.
    local perCharacter
    if scope == "character" then perCharacter = true end
    local ok, index = pcall(CreateMacro, name, icon or 134400, body, perCharacter)
    if not ok or type(index) ~= "number" or index <= 0 then
        return nil, "Unable to create macro. Check available slots and try again."
    end
    return index, "Added " .. name .. " to " .. scope .. " macros."
end

function mod:AddMacro(scope, name, body, iconPath)
    if not self.enabled then return nil, "Enable m_macro first." end
    if scope ~= "account" and scope ~= "character" then
        return nil, "Choose account or character."
    end
    name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
    local nameLength = strlenutf8 and strlenutf8(name) or #name
    if name == "" or nameLength > 16 or name:find("%c") then
        return nil, "Macro names must contain 1-16 characters and no line breaks."
    end
    if type(body) ~= "string" or not body:find("%S") then
        return nil, "Enter a macro body."
    end
    if #body > 255 then return nil, "Macro bodies cannot exceed 255 bytes." end
    if InCombatLockdown() then return nil, "Cannot create macros in combat. Try again afterward." end

    local icon = iconPath and GetFileIDFromPath(iconPath)
    return CreateScopedMacro(scope, name, body, icon, true)
end

function mod:ImportMacros(macros)
    if not self.enabled then return nil, "Enable m_macro first." end
    if InCombatLockdown() then return nil, "Cannot import macros in combat. Try again afterward." end

    local added, failures = {}, {}
    for _, macro in ipairs(macros) do
        local index, message = CreateScopedMacro(macro.scope, macro.name, macro.body, macro.icon, false)
        if index then
            added[macro] = true
        else
            failures[#failures + 1] = message
        end
    end
    if next(added) then
        self:RefreshConsumableMacros()
        self:RefreshEquipmentMacros()
    end
    return added, failures
end

function mod:SaveExistingMacro(snapshot, draftName, draftBody)
    if not self.enabled then return nil, "Enable m_macro first.", "blocked" end
    if InCombatLockdown() then return nil, "Cannot edit macros in combat. Try again afterward.", "blocked" end
    local stale = "Macro changed. Cancel and select it again."
    local accountLimit = MAX_ACCOUNT_MACROS or 120
    local characterLimit = MAX_CHARACTER_MACROS or 18
    local index = type(snapshot) == "table" and snapshot.index
    if type(index) ~= "number" or index ~= math.floor(index) or index < 1
        or index > accountLimit + characterLimit then return nil, stale, "stale" end
    local name, icon, body = GetMacroInfo(index)
    if not name or name ~= snapshot.name or icon ~= snapshot.icon or (body or "") ~= snapshot.body then
        return nil, stale, "stale"
    end
    local newName = draftName
    if newName ~= name then
        newName = type(newName) == "string" and newName:match("^%s*(.-)%s*$") or ""
    end
    local renamed = newName ~= name
    if renamed then
        local length = strlenutf8 and strlenutf8(newName) or #newName
        if newName == "" or length > 16 or newName:find("%c") then
            return nil, "Macro names must contain 1-16 characters and no line breaks.", "blocked"
        end
        local first = index <= accountLimit and 1 or accountLimit + 1
        local last = index <= accountLimit and accountLimit or accountLimit + characterLimit
        local scope = index <= accountLimit and "account" or "character"
        for i = first, last do
            if i ~= index and GetMacroInfo(i) == newName then
                return nil, newName .. " already exists in " .. scope .. " macros.", "blocked"
            end
        end
    end
    local changedBody = draftBody ~= (body or "")
    if changedBody then
        if type(draftBody) ~= "string" or not draftBody:find("%S") then
            return nil, "Enter a macro body.", "blocked"
        end
        if #draftBody > 255 then return nil, "Macro bodies cannot exceed 255 bytes.", "blocked" end
        if self:GetManagedConsumableMacroKind(draftBody) or self:GetManagedEquipmentMacroKind(draftBody) then
            return nil, "Remove the # m_utils: marker before saving a custom body.", "blocked"
        end
    end
    if not renamed and not changedBody then return index, "No changes to save.", "unchanged" end
    local consumable = self:GetManagedConsumableMacroKind(body)
    local equipment = self:GetManagedEquipmentMacroKind(body)
    local ok, result = pcall(EditMacro, index, renamed and newName or nil, nil, changedBody and draftBody or nil)
    local unverified = "Could not verify the save. Changes may have applied. Cancel and select the macro again."
    local first = index <= accountLimit and 1 or accountLimit + 1
    local last = index <= accountLimit and accountLimit or accountLimit + characterLimit
    if not ok or type(result) ~= "number" or result ~= math.floor(result) or result < first or result > last then
        return nil, unverified, "unverified"
    end
    local actualName, actualIcon, actualBody = GetMacroInfo(result)
    actualBody = actualBody or ""
    local expectedBody = changedBody and draftBody or (body or "")
    local bodyMatches = actualBody == expectedBody or (changedBody and actualBody == expectedBody .. "\n")
    if not changedBody and renamed and not bodyMatches then
        bodyMatches = (consumable and self:GetManagedConsumableMacroKind(actualBody) == consumable)
            or (equipment and self:GetManagedEquipmentMacroKind(actualBody) == equipment)
    end
    if actualName ~= newName or actualIcon ~= icon or not bodyMatches then
        return nil, unverified, "unverified"
    end
    return result, "Saved changes to " .. newName .. ".", "saved"
end

function mod:AddMacroToCursor(scope, name, body, iconPath)
    local index, message = self:AddMacro(scope, name, body, iconPath)
    if index then
        self:RefreshConsumableMacros()
        self:RefreshEquipmentMacros()
        PickupMacro(index)
        message = message .. " Macro on cursor: click an action-bar slot to place it."
    end
    return index, message
end

-- The controller's way to add a macro: saves it, then asks which button to put it on.
function mod:AddMacroToButton(scope, name, body, iconPath)
    local index, message = self:AddMacro(scope, name, body, iconPath)
    if not index then return nil, message end
    self:RefreshConsumableMacros()
    self:RefreshEquipmentMacros()
    local added = GetMacroInfo(index)
    local ok, problem = addon:AssignToButton(added, function()
        -- Slots are sorted by name, so the macro can have moved. A name is used once per scope when added here.
        for _, macro in ipairs(self:GetExistingMacros()) do
            if macro.scope == scope and macro.name == added then PickupMacro(macro.index); return end
        end
        return added .. " is no longer in your " .. scope .. " macros."
    end)
    return index, message .. " " .. (ok and "Choose a button for it, or close to only keep the macro." or problem)
end

function mod:BuildConfigUI(parent, offset)
    local page = parent
    local openMacros = addon:CreateButton("action", "m_utilsMacroOpenWoW", page)
    openMacros:SetPoint("TOPRIGHT", page, "TOPRIGHT", -16, offset)
    openMacros:SetSize(160, 24)
    openMacros:SetText("Open WoW macros")
    openMacros:SetScript("OnClick", function() ShowMacroFrame() end)

    local predefinedTab = addon:CreateTab("m_utilsMacroPredefinedTab", page)
    predefinedTab:SetPoint("TOPLEFT", 24, offset)
    predefinedTab:SetSize(166, 28)
    predefinedTab:SetText("Predefined macros")
    local builderTab = addon:CreateTab("m_utilsMacroBuilderTab", page)
    builderTab:SetPoint("TOPLEFT", 196, offset)
    builderTab:SetSize(166, 28)
    builderTab:SetText("Macro builder")
    local transferTab = addon:CreateTab("m_utilsMacroTransferTab", page)
    transferTab:SetPoint("TOPLEFT", 368, offset)
    transferTab:SetSize(166, 28)
    transferTab:SetText("Import / Export")
    addon:PlaceTabLine(page, offset - 28)
    local contentOffset = offset - 38
    offset = contentOffset

    local groups = {}
    for _, group in ipairs(presetGroups) do groups[#groups + 1] = group end
    local className, class = UnitClass("player")
    if classPresets[class] then groups[#groups + 1] = { name = className, icon = "INV_Misc_Book_11", presets = classPresets[class] } end
    local categoryHeight = math.ceil(#groups / 2) * 40
    local presetHeight = 28 + categoryHeight
    local width = page:GetWidth() - 30
    local inputWidth = width - 52
    local bodyHeight = math.max(120, page:GetHeight() + offset - presetHeight - 244)
    local settingsScroll = CreateFrame("ScrollFrame", "m_utilsMacroSettingsScroll", page, "UIPanelScrollFrameTemplate")
    settingsScroll:SetPoint("TOPLEFT", 0, offset)
    settingsScroll:SetSize(width, page:GetHeight() + offset - 10)
    parent = CreateFrame("Frame", "m_utilsMacroSettings", settingsScroll)
    parent:SetSize(width, presetHeight + bodyHeight + 220)
    settingsScroll:SetScrollChild(parent)
    offset = 0
    local fieldOffset = offset - presetHeight
    local function Label(text, y)
        local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", 24, y)
        label:SetWidth(width - 48)
        label:SetJustifyH("LEFT")
        label:SetText(text)
        return label
    end
    local function Button(name, text, x, y, width, callback, look)
        local button = addon:CreateButton(look or "action", name, parent)
        button:SetPoint("TOPLEFT", x, y)
        button:SetSize(width, 24)
        button:SetText(text)
        button:SetScript("OnClick", callback)
        return button
    end

    Label("Open a list and choose a macro to preview it. Spell or item name is optional.", offset)
    Label("Spell or item name", fieldOffset - 24)
    local spell = CreateFrame("EditBox", "m_utilsMacroSpell", parent, "InputBoxTemplate")
    spell:SetPoint("TOPLEFT", 28, fieldOffset - 40)
    spell:SetSize(inputWidth - 140, 24)
    spell:SetAutoFocus(false)
    spell:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    Label("Name (up to 16 characters)", fieldOffset - 70)
    local name = CreateFrame("EditBox", "m_utilsMacroName", parent, "InputBoxTemplate")
    name:SetPoint("TOPLEFT", 28, fieldOffset - 86)
    name:SetSize(inputWidth, 24)
    name:SetAutoFocus(false)
    name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    Label("Macro body (up to 255 bytes)", fieldOffset - 116)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 28, fieldOffset - 134)
    scroll:SetSize(width - 72, bodyHeight)
    local body = CreateFrame("EditBox", "m_utilsMacroBody", scroll)
    body:SetMultiLine(true)
    body:SetAutoFocus(false)
    body:SetFontObject("GameFontHighlightSmall")
    body:SetSize(width - 72, bodyHeight)
    body:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(body)
    local status = Label("Account macros are shared by your characters; character macros belong only to this character.",
        fieldOffset - bodyHeight - 176)
    local selectedPreset
    local function UpdatePreview()
        local text = selectedPreset.body
        local macroName = selectedPreset.name
        if selectedPreset.consumable then text = self:GetConsumableMacroBody(macroName) end
        if selectedPreset.equipment then text = self:GetEquipmentMacroBody(macroName) end
        if selectedPreset.argument then
            local argument = spell:GetText():match("^%s*(.-)%s*$")
            if argument:find("%c") then
                local message = "Enter a spell or item name on a single line."
                status:SetText(message)
                self:Print(message)
                spell:SetFocus()
                return
            end
            if argument == "" then argument = selectedPreset.argument end
            text = text .. argument
            if selectedPreset.tooltipSpell then
                text = text:gsub("^#showtooltip\n", function() return "#showtooltip " .. argument .. "\n" end)
            end
            macroName = argument
            -- Count UTF-8 characters without splitting a localized name.
            local letters = 0
            for position in argument:gmatch("()[^\128-\191]") do
                letters = letters + 1
                if letters > 16 then
                    macroName = argument:sub(1, position - 1)
                    break
                end
            end
        end
        name:SetText(macroName)
        body:SetText(text)
        scroll:SetVerticalScroll(0)
        status:SetText(selectedPreset.equipment
            and "Bound items only; equips on press outside combat. Healing: +healing > Intellect > spell crit > MP5 > item level > rarity."
            or selectedPreset.consumable
            and "Managed macro: automatically selects carried consumables outside combat. Choose where to add it."
            or "Preview only. Replace any placeholders, then choose where to add it.")
    end
    spell:SetScript("OnTextChanged", function()
        if selectedPreset and selectedPreset.argument then UpdatePreview() end
    end)
    local finder
    finder = addon.SpellSearch.CreatePicker(addon.configDialogs, "m_utilsMacroSpell", addon.SpellSearch.Search, function(_, spellName)
        spell:SetText(spellName)
        finder:Hide()
        status:SetText("Selected " .. spellName .. ".")
        return "Selected " .. spellName .. "."
    end)
    Button("m_utilsMacroFindSpells", "Find spells", width - 144, fieldOffset - 40, 120, function() finder:Show() end)

    local categories = CreateFrame("Frame", "m_utilsMacroPresetCategories", parent)
    categories:SetPoint("TOPLEFT", 24, -28)
    categories:SetSize(width - 48, categoryHeight)
    local buttonWidth = (categories:GetWidth() - 12) / 2
    local presetLists, presetRows = {}, {}
    local function HidePresetLists()
        for _, list in ipairs(presetLists) do list:Hide() end
    end
    settingsScroll:HookScript("OnHide", HidePresetLists)
    local function ChoosePreset(group, preset)
        HidePresetLists()
        selectedPreset = preset
        for _, row in ipairs(presetRows) do row:SetPicked(row.group == group and row.preset == preset) end
        for _, list in ipairs(presetLists) do
            list.dropdown.choice:SetText(list.group == group and preset.name or "")
        end
        UpdatePreview()
    end
    for groupIndex, group in ipairs(groups) do
        local dropdown = addon:CreateDropdown("m_utilsMacroPresetCategory" .. groupIndex, categories, presetLists)
        dropdown:SetPoint("TOPLEFT", (groupIndex - 1) % 2 * (buttonWidth + 12),
            -math.floor((groupIndex - 1) / 2) * 40)
        dropdown:SetSize(buttonWidth, 30)
        dropdown:SetText(group.name)
        dropdown.icon:SetTexture("Interface\\Icons\\" .. group.icon)
        local list = dropdown.list
        list.dropdown, list.group = dropdown, group
        list:SetSize(buttonWidth, #group.presets * 26 + 10)
        for position, index in ipairs(group.presets) do
            local preset = presets[index]
            local entry = addon:CreateListRow("m_utilsMacroPreset" .. groupIndex .. "_" .. position, list)
            entry.group, entry.preset = group, preset
            entry:SetPoint("TOPLEFT", 5, -5 - (position - 1) * 26)
            entry:SetSize(buttonWidth - 10, 26)
            entry:SetText(preset.name)
            entry.icon:SetTexture(preset.icon or "Interface\\Icons\\" .. (listIcons[preset.name] or group.icon))
            entry:SetScript("OnClick", function() ChoosePreset(group, preset) end)
            entry:SetScript("OnEnter", function(button)
                GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                GameTooltip:SetText(preset.name)
                GameTooltip:AddLine(preset.description, 1, 1, 1, true)
                GameTooltip:AddLine("Select to preview only. Then choose Add to account or Add to character.",
                    0.7, 0.7, 0.7, true)
                GameTooltip:Show()
            end)
            entry:SetScript("OnLeave", function() GameTooltip:Hide() end)
            presetRows[#presetRows + 1] = entry
        end
    end
    local function Add(scope, toButton)
        local text = body:GetText()
        local iconPath = selectedPreset and text == selectedPreset.body and selectedPreset.icon
        local add = toButton and self.AddMacroToButton or self.AddMacroToCursor
        local _, message = add(self, scope, name:GetText(), text, iconPath)
        status:SetText(message)
        self:Print(message)
    end
    local addWidth = (inputWidth - 12) / 2
    local addAccount = Button("m_utilsMacroAddAccount", "Add to account", 28, fieldOffset - bodyHeight - 144,
        addWidth, function() Add("account") end, "primary")
    local addCharacter = Button("m_utilsMacroAddCharacter", "Add to character", 40 + addWidth,
        fieldOffset - bodyHeight - 144, addWidth, function() Add("character") end, "primary")
    addAccount.configHint, addCharacter.configHint = "Add and put on a button", "Add and put on a button"
    addAccount.configActivate = function() Add("account", true) end
    addCharacter.configActivate = function() Add("character", true) end
    spell:SetText("")
    name:SetText("")
    body:SetText("")

    local builder = self:BuildMacroBuilderUI(page, contentOffset)
    local transfer = self:BuildMacroTransferUI(page, contentOffset)
    local tabs = {
        { button = predefinedTab, content = settingsScroll },
        { button = builderTab, content = builder },
        { button = transferTab, content = transfer },
    }
    local function SelectTab(selected)
        finder:Hide()
        for _, tab in ipairs(tabs) do
            if tab == selected then
                tab.content:Show()
                tab.button:LockHighlight()
            else
                tab.content:Hide()
                tab.button:UnlockHighlight()
            end
        end
    end
    for _, tab in ipairs(tabs) do
        tab.button:SetScript("OnClick", function() SelectTab(tab) end)
    end
    SelectTab(tabs[1])
end
