local addon = _G.m_utils
if not addon then return end
local mod = addon:GetModule("m_macro")

-- Canonical gameplay commands for Classic Era, not chat/emotes or Lua/console
-- execution. Arguments (spell/item names, slot numbers, etc.) stay editable.
local groups = {
    { name = "Spells and items", kind = "command", blocks = {
        "#showtooltip", "#show", "/cast", "/castsequence", "/castrandom", "/use", "/userandom",
        "/stopcasting", "/stopspelltarget", "/cancelaura", "/cancelform", "/stopmacro", "/cqs",
    } },
    { name = "Attacking and targeting", kind = "command", blocks = {
        "/startattack", "/stopattack", "/target", "/targetexact", "/cleartarget",
        "/targetlasttarget", "/targetlastenemy", "/targetlastfriend", "/targetenemy",
        "/targetenemyplayer", "/targetfriend", "/targetfriendplayer", "/targetparty", "/targetraid", "/assist",
    } },
    { name = "Pet commands", kind = "command", blocks = {
        "/petattack", "/petfollow", "/petstay", "/petpassive", "/petdefensive", "/petaggressive",
        "/petautocaston", "/petautocastoff", "/petautocasttoggle", "/petdismiss",
    } },
    { name = "Equipment, action bars, and movement", kind = "command", blocks = {
        "/equip", "/equipslot", "/changeactionbar", "/swapactionbar", "/click",
        "/dismount", "/follow", "/ping", "/sit", "/stand",
    } },
    { name = "Target conditions", kind = "condition", blocks = {
        "[@target]", "[@mouseover]", "[@player]", "[@pet]", "[@targettarget]", "[@cursor]",
        "[@party1]", "[@party2]", "[@party3]", "[@party4]",
    } },
    { name = "Conditions", kind = "condition", blocks = {
        "[help]", "[harm]", "[exists]", "[noexists]", "[dead]", "[nodead]", "[combat]", "[nocombat]",
        "[mod:shift]", "[mod:ctrl]", "[mod:alt]", "[nomod]", "[btn:1]", "[btn:2]",
        "[stance:1]", "[nostance]", "[stealth]", "[nostealth]", "[channeling]", "[nochanneling]",
        "[mounted]", "[nomounted]", "[swimming]", "[noswimming]",
        "[pet]", "[nopet]", "[group:party]", "[group:raid]", "[nogroup]",
        "[equipped:Shields]", "[equipped:Two-Hand]", "[indoors]", "[outdoors]",
    } },
    { name = "Sequence and fallback syntax", kind = "text", blocks = {
        "reset=target", "reset=combat", "reset=target/combat", "reset=5", ",", ";", "[]", "!",
    } },
}

local descriptions = {
    ["#showtooltip"] = "Shows the spell/item tooltip and icon. Leave the name empty to infer it from the macro.\nExample: #showtooltip Holy Light",
    ["#show"] = "Chooses the macro's spell/item icon without requesting its full tooltip.\nExample: #show Holy Light",
    ["/cast"] = "Casts the named spell, subject to normal targeting, cooldown, and resource rules.\nExample: /cast Holy Light",
    ["/castsequence"] = "Advances through a spell/item list, one successful step per press. An unusable step can stop progress; it is not a one-click rotation.\nExample: /castsequence reset=target Seal of Righteousness, Judgement",
    ["/castrandom"] = "Chooses from a comma-separated spell list. Does not intelligently select an available spell or bypass cooldowns.\nExample: /castrandom Spell One, Spell Two",
    ["/use"] = "Uses an item by name or an equipment slot number.\nExample: /use 13 (top trinket slot)",
    ["/userandom"] = "Chooses from a comma-separated item list. Does not select the best usable item.\nExample: /userandom Item One, Item Two",
    ["/stopcasting"] = "Stops your current cast or channel. Often placed before an urgent spell.",
    ["/stopspelltarget"] = "Cancels a pending spell-targeting cursor without casting it.",
    ["/cancelaura"] = "Removes a named buff that you are allowed to cancel.\nExample: /cancelaura Blessing of Protection",
    ["/cancelform"] = "Leaves your current shapeshift form when it can be canceled.",
    ["/stopmacro"] = "Stops processing the remaining macro lines when its conditions match.\nExample: /stopmacro [dead]",
    ["/cqs"] = "Cancels a spell queued to cast next. Unlike /stopcasting, this does not stop the spell already being cast.",
    ["/startattack"] = "Starts your melee auto-attack against the selected enemy. Does not cast a spell.",
    ["/stopattack"] = "Stops your auto-attack.",
    ["/target"] = "Selects a unit by name; partial name matches may be accepted.\nExample: /target Hogger",
    ["/targetexact"] = "Selects a unit using its exact name rather than a partial match.\nExample: /targetexact Hogger",
    ["/cleartarget"] = "Clears your current target.",
    ["/targetlasttarget"] = "Returns to your previous target.",
    ["/targetlastenemy"] = "Selects your last enemy target.",
    ["/targetlastfriend"] = "Selects your last friendly target.",
    ["/targetenemy"] = "Cycles through nearby enemy targets, like Tab targeting.",
    ["/targetenemyplayer"] = "Cycles through nearby enemy player targets rather than enemy NPCs.",
    ["/targetfriend"] = "Cycles through nearby friendly targets.",
    ["/targetfriendplayer"] = "Cycles through nearby friendly player targets.",
    ["/targetparty"] = "Cycles through party-member targets.",
    ["/targetraid"] = "Cycles through raid-member targets.",
    ["/assist"] = "Targets the target of the named unit, or your current target if no name is given.\nExample: /assist Tankname",
    ["/petattack"] = "Orders your pet to attack the target. Requires an active pet and a valid enemy.",
    ["/petfollow"] = "Orders your pet to return and follow you.",
    ["/petstay"] = "Orders your pet to stay at its current position.",
    ["/petpassive"] = "Sets your pet to passive so it does not automatically retaliate.",
    ["/petdefensive"] = "Sets your pet to defensive so it retaliates when you or the pet are attacked.",
    ["/petaggressive"] = "Sets your pet to aggressive so it can attack nearby enemies automatically. Use carefully.",
    ["/petautocaston"] = "Enables autocasting for a named pet ability that supports it.\nExample: /petautocaston Firebolt",
    ["/petautocastoff"] = "Disables autocasting for a named pet ability.\nExample: /petautocastoff Firebolt",
    ["/petautocasttoggle"] = "Toggles autocasting for a named pet ability.\nExample: /petautocasttoggle Firebolt",
    ["/petdismiss"] = "Dismisses your current pet. You may need to call or summon it again afterward.",
    ["/equip"] = "Equips a named item using normal WoW rules. Can bind an unbound item; this is NOT a bound-only Best-equipment macro.\nExample: /equip Item Name",
    ["/equipslot"] = "Equips a named item into a numbered equipment slot (16 = main hand, 17 = off hand). Can bind unbound items.\nExample: /equipslot 16 Item Name",
    ["/changeactionbar"] = "Switches your main action bar to the specified page.\nExample: /changeactionbar 2",
    ["/swapactionbar"] = "Toggles your main action bar between two specified pages.\nExample: /swapactionbar 1 2",
    ["/click"] = "Clicks a named UI button, subject to WoW's protected-action and macro restrictions.\nExample: /click ActionButton1",
    ["/dismount"] = "Dismounts you. Does not choose or summon a mount.",
    ["/follow"] = "Follows a named player, or your current target if no name is given.\nExample: /follow Playername",
    ["/ping"] = "Sends a gameplay ping, subject to the client's ping rules.\nExample: /ping [@target,exists] Ping",
    ["/sit"] = "Makes your character sit down.",
    ["/stand"] = "Makes your character stand up.",
    ["[@target]"] = "Directs the action at your current target without changing it.",
    ["[@mouseover]"] = "Directs the action at the unit under your mouse, including supported unit frames, without changing your target.",
    ["[@player]"] = "Directs the action at yourself.",
    ["[@pet]"] = "Directs the action at your own pet; this does not order the pet to cast.",
    ["[@targettarget]"] = "Directs the action at your current target's target.",
    ["[@cursor]"] = "Places a ground-targeted spell at the cursor position without a separate targeting click. Does not select the unit under the cursor.",
    ["[@party1]"] = "Directs the action at the first other party member. Party numbering does not include you.",
    ["[@party2]"] = "Directs the action at the second other party member. Party numbering does not include you.",
    ["[@party3]"] = "Directs the action at the third other party member. Party numbering does not include you.",
    ["[@party4]"] = "Directs the action at the fourth other party member. Party numbering does not include you.",
    ["[help]"] = "Matches when the selected unit is friendly and can be assisted. Does not check health or spell range.",
    ["[harm]"] = "Matches when the selected unit is an enemy you can attack. Does not check spell range.",
    ["[exists]"] = "Matches when the selected unit exists.",
    ["[noexists]"] = "Matches when the selected unit does not exist.",
    ["[dead]"] = "Matches when the selected unit is dead.",
    ["[nodead]"] = "Matches when the selected unit is not dead. Combine with exists, help, or harm when a real unit is required.",
    ["[combat]"] = "Matches while you are in combat.",
    ["[nocombat]"] = "Matches while you are out of combat.",
    ["[mod:shift]"] = "Matches while Shift is held when pressing the macro. A conflicting keybind can intercept the key first.",
    ["[mod:ctrl]"] = "Matches while Ctrl is held when pressing the macro. A conflicting keybind can intercept the key first.",
    ["[mod:alt]"] = "Matches while Alt is held when pressing the macro. A conflicting keybind can intercept the key first.",
    ["[nomod]"] = "Matches when none of Shift, Ctrl, or Alt is held.",
    ["[btn:1]"] = "Matches a left-click activation. Normal action-bar key activation generally uses button 1.",
    ["[btn:2]"] = "Matches a right-click activation.",
    ["[stance:1]"] = "Matches stance or shapeshift form number 1. Edit the number for your class; it is not a spell ID.",
    ["[nostance]"] = "Matches when you are not in a stance or shapeshift form.",
    ["[stealth]"] = "Matches while you are stealthed.",
    ["[nostealth]"] = "Matches while you are not stealthed.",
    ["[channeling]"] = "Matches while you are channeling a spell. Add a spell name after a colon to check a particular channel.",
    ["[nochanneling]"] = "Matches while you are not channeling a spell. Useful for avoiding an interrupted channel.",
    ["[mounted]"] = "Matches while you are mounted.",
    ["[nomounted]"] = "Matches while you are not mounted.",
    ["[swimming]"] = "Matches while you are swimming.",
    ["[noswimming]"] = "Matches while you are not swimming.",
    ["[pet]"] = "Matches when you have an active pet. Unlike [@pet], this checks a condition rather than selecting the pet as a target.",
    ["[nopet]"] = "Matches when you do not have an active pet.",
    ["[group:party]"] = "Matches while you are in a party.",
    ["[group:raid]"] = "Matches while you are in a raid.",
    ["[nogroup]"] = "Matches while you are not in a party or raid.",
    ["[equipped:Shields]"] = "Matches when you have a shield equipped. Checks equipped gear, not items in your bags.",
    ["[equipped:Two-Hand]"] = "Matches when you have a two-handed weapon equipped. Checks equipped gear, not items in your bags.",
    ["[indoors]"] = "Matches when the game considers your location indoors.",
    ["[outdoors]"] = "Matches when the game considers your location outdoors.",
    ["reset=target"] = "For /castsequence: returns to the first step when you change targets. Put reset=... before the spell list.",
    ["reset=combat"] = "For /castsequence: returns to the first step when you leave combat. Put reset=... before the spell list.",
    ["reset=target/combat"] = "For /castsequence: resets when you change targets OR leave combat. Slashes combine reset triggers.",
    ["reset=5"] = "For /castsequence: resets after 5 seconds of inactivity (not pressing the macro), not 5 seconds after the first cast. Edit the number as needed.",
    [","] = "Separates steps in a sequence/list, or AND conditions inside one bracket group.\nExample: /castsequence Spell One, Spell Two",
    [";"] = "Separates conditional alternatives. WoW uses the first matching alternative, not a spell chosen by availability.\nExample: /cast [help] Holy Light; Judgement",
    ["[]"] = "Adds an always-matching fallback condition group using normal targeting. Adjacent bracket groups are alternatives (OR).\nExample: /cast [@mouseover,help,nodead] [] Holy Light",
    ["!"] = "Goes directly before a toggleable spell's name to prevent repeated presses from toggling it off. Does not bypass cooldowns.\nExample: /cast !Auto Shot",
}

local function Append(text, block, kind)
    if kind == "command" then
        return text:gsub("%s+$", "") .. (text:find("%S") and "\n" or "") .. block .. " "
    end
    if kind == "condition" then
        local start, conditions = text:match("()%[([^%[%]]*)%][ \t]*$")
        if start then
            local value = (conditions ~= "" and conditions .. "," or "") .. block:sub(2, -2)
            return text:sub(1, start - 1) .. "[" .. value .. "] "
        end
        return text .. (text ~= "" and not text:match("%s$") and " " or "") .. block .. " "
    end
    if block == "," or block == ";" then return text:gsub("%s+$", "") .. block .. " " end
    if block == "!" then return text .. block end
    return text .. (text ~= "" and not text:match("%s$") and " " or "") .. block .. " "
end

function mod:BuildMacroBuilderUI(page, offset)
    local width = page:GetWidth() - 30
    local height = page:GetHeight() + offset - 10
    local builder = CreateFrame("Frame", "m_utilsMacroBuilder", page)
    builder:SetPoint("TOPLEFT", 0, offset)
    builder:SetSize(width, height)
    local function Label(name, text, y)
        local label = builder:CreateFontString(name, "ARTWORK", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", 24, y)
        label:SetWidth(width - 48)
        label:SetJustifyH("LEFT")
        label:SetText(text)
        return label
    end
    Label(nil, "Choose entries from the categories to append commands and conditions; type spell/item names in the body.", 0)
    local categoryHeight = math.ceil(#groups / 2) * 40
    local categories = CreateFrame("Frame", "m_utilsMacroBuilderCategories", builder)
    categories:SetPoint("TOPLEFT", 24, -28)
    categories:SetSize(width - 48, categoryHeight)
    Label(nil, "Name (up to 16 characters)", -categoryHeight - 40)
    local name = CreateFrame("EditBox", "m_utilsMacroBuilderName", builder, "InputBoxTemplate")
    name:SetPoint("TOPLEFT", 28, -categoryHeight - 58)
    name:SetSize(width - 52, 24)
    name:SetAutoFocus(false)
    name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    Label(nil, "Macro body", -categoryHeight - 94)
    local counter = builder:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    counter:SetPoint("TOPRIGHT", -24, -categoryHeight - 94)
    local scroll = CreateFrame("ScrollFrame", "m_utilsMacroBuilderBodyScroll", builder, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 28, -categoryHeight - 112)
    scroll:SetSize(width - 72, height - categoryHeight - 188)
    local body = CreateFrame("EditBox", "m_utilsMacroBuilderBody", scroll)
    body:SetMultiLine(true)
    body:SetAutoFocus(false)
    body:SetFontObject("GameFontHighlightSmall")
    body:SetSize(scroll:GetWidth(), scroll:GetHeight())
    body:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(body)
    local function UpdateCount()
        local count = #body:GetText()
        counter:SetText(count .. "/255 bytes")
        counter:SetTextColor(count > 255 and 1 or 0.8, count > 255 and 0.2 or 0.8, count > 255 and 0.2 or 0.8)
    end
    body:SetScript("OnTextChanged", UpdateCount)
    local status = Label(nil, "Draft only. Commands obey normal WoW rules; one click cannot bypass the global cooldown.", -height + 30)
    local dropdownWidth = (categories:GetWidth() - 12) / 2
    for index, group in ipairs(groups) do
        local dropdown = CreateFrame("DropdownButton", "m_utilsMacroBuilderCategory" .. index,
            categories, "WowStyle1DropdownTemplate")
        dropdown:SetPoint("TOPLEFT", (index - 1) % 2 * (dropdownWidth + 12), -math.floor((index - 1) / 2) * 40)
        dropdown:SetSize(dropdownWidth, 28)
        dropdown:SetDefaultText(group.name)
        dropdown:SetupMenu(function(_, root)
            root:SetScrollMode(260)
            for _, block in ipairs(group.blocks) do
                local entry = root:CreateButton(block, function()
                    local text = Append(body:GetText(), block, group.kind)
                    if #text > 255 then
                        status:SetText("That block would exceed 255 bytes. Edit the body before appending more.")
                        return
                    end
                    body:SetText(text)
                    body:SetCursorPosition(#text)
                    body:SetFocus()
                    UpdateCount()
                    status:SetText((block == "/equip" or block == "/equipslot")
                        and "Manual equipment commands can bind items. Only predefined Best equipment macros enforce bound-only selection."
                        or "Appended " .. block .. ". Edit arguments in the body before adding the macro.")
                end)
                entry:SetTooltip(function(tooltip)
                    tooltip:SetText(block)
                    tooltip:AddLine(descriptions[block], 1, 1, 1, true)
                    tooltip:AddLine(group.kind == "command" and "Select to append on a new line."
                        or group.kind == "condition" and "Select to append inline. Consecutive conditions combine with AND."
                        or "Select to append inline. Edit arguments in the macro body.", 0.7, 0.7, 0.7, true)
                end)
            end
        end)
    end
    local addWidth = (width - 64) / 2
    for i, scope in ipairs({ "account", "character" }) do
        local button = CreateFrame("Button", "m_utilsMacroBuilderAdd" .. (i == 1 and "Account" or "Character"),
            builder, "UIPanelButtonTemplate")
        button:SetPoint("TOPLEFT", 28 + (i - 1) * (addWidth + 12), -height + 64)
        button:SetSize(addWidth, 24)
        button:SetText("Add to " .. scope)
        button:SetScript("OnClick", function()
            local _, message = self:AddMacroToCursor(scope, name:GetText(), body:GetText())
            status:SetText(message)
            self:Print(message)
        end)
    end
    name:SetText("")
    body:SetText("")
    UpdateCount()
    return builder
end
