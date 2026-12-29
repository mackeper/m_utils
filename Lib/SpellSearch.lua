local addon = _G.m_utils
if not addon then return end

local search = {}
addon.SpellSearch = search

function search.SpellInfo(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(id)
        if info then return info.name, info.iconID end
    elseif GetSpellInfo then
        local name, _, icon = GetSpellInfo(id)
        return name, icon
    end
end

function search.SpellbookIDs()
    local ids = {}
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
        local bank = Enum.SpellBookSpellBank.Player
        for tab = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local line = C_SpellBook.GetSpellBookSkillLineInfo(tab)
            for slot = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
                local info = C_SpellBook.GetSpellBookItemInfo(slot, bank)
                if info and info.spellID and (not Enum.SpellBookItemType or info.itemType == Enum.SpellBookItemType.Spell) then
                    ids[#ids + 1] = info.spellID
                end
            end
        end
    elseif GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo then
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, count = GetSpellTabInfo(tab)
            for slot = offset + 1, offset + count do
                local kind, id = GetSpellBookItemInfo(slot, BOOKTYPE_SPELL or "spell")
                if kind == "SPELL" then ids[#ids + 1] = id end
            end
        end
    end
    return ids
end

-- Callers can add their own sources; the common search always includes the
-- spellbook and exact name/ID lookup, without scanning arbitrary spell IDs.
function search.Search(query, addSources)
    query = query:match("^%s*(.-)%s*$")
    if query == "" then return {} end
    local candidates = {}
    local function Add(id, name, icon)
        if type(id) ~= "number" or id < 1 then return end
        if not name then name, icon = search.SpellInfo(id) end
        if name then candidates[id] = { id = id, name = name, icon = icon } end
    end
    if addSources then addSources(Add) end
    for _, id in ipairs(search.SpellbookIDs()) do Add(id) end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(tonumber(query) or query)
        if info then Add(info.spellID, info.name, info.iconID) end
    elseif GetSpellInfo then
        local name, _, icon, _, _, _, id = GetSpellInfo(tonumber(query) or query)
        Add(id, name, icon)
    end
    local results = {}
    for id, entry in pairs(candidates) do
        if entry.name:lower():find(query:lower(), 1, true) or tostring(id) == query then
            results[#results + 1] = entry
        end
    end
    table.sort(results, function(a, b)
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
    end)
    local unique, seen = {}, {}
    for _, entry in ipairs(results) do
        if not seen[entry.name] then
            unique[#unique + 1] = entry
            seen[entry.name] = true
        end
    end
    return unique
end

-- selectSpell receives the ID and localized name, and returns a status message.
function search.CreatePicker(parent, prefix, searchSpells, selectSpell)
    local width, height = parent:GetWidth() - 40, parent:GetHeight() - 40
    local listWidth = width - 60
    local finder = CreateFrame("Frame", prefix .. "Search", parent, "BackdropTemplate")
    finder:SetFrameStrata("FULLSCREEN_DIALOG")
    finder:SetSize(width, height)
    finder:SetPoint("CENTER", parent, "CENTER")
    finder:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    finder:SetBackdropColor(0.06, 0.06, 0.10, 1)
    finder:EnableMouse(true)
    finder:Hide()
    addon:RegisterConfigDialog(finder)
    local title = finder:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 20, -18)
    title:SetText("Find spells by name — click a result to select it")
    local query = CreateFrame("EditBox", prefix .. "Query", finder, "InputBoxTemplate")
    query:SetPoint("TOPLEFT", 26, -48)
    query:SetSize(listWidth, 28)
    query:SetAutoFocus(false)
    local scroll = CreateFrame("ScrollFrame", nil, finder, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 20, -82)
    scroll:SetSize(listWidth, height - 160)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(listWidth, 1)
    scroll:SetScrollChild(content)
    local status = finder:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    status:SetPoint("TOPLEFT", 20, -height + 66)
    status:SetWidth(width - 40)
    status:SetJustifyH("LEFT")
    local rows = {}
    local function Refresh()
        local results = searchSpells(query:GetText())
        for i, spell in ipairs(results) do
            local row = rows[i]
            if not row then
                row = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
                row:SetSize(listWidth - 10, 28)
                row:SetPoint("TOPLEFT", 0, -(i - 1) * 32)
                row:SetScript("OnClick", function(button)
                    status:SetText(selectSpell(button.spellID, button.spellName))
                end)
                row:SetScript("OnEnter", function(button)
                    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                    GameTooltip:SetSpellByID(button.spellID)
                    GameTooltip:Show()
                end)
                row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                rows[i] = row
            end
            row.spellID, row.spellName = spell.id, spell.name
            row:SetText(spell.name .. " (all ranks)")
            row:Show()
        end
        for i = #results + 1, #rows do rows[i]:Hide() end
        content:SetSize(listWidth, math.max(1, #results * 32))
        status:SetText(#results > 0 and (#results .. " results. Each entry includes all ranks.")
            or "Search by name or spell ID. Results depend on available spell data.")
    end
    local close = CreateFrame("Button", prefix .. "SearchClose", finder, "UIPanelButtonTemplate")
    close:SetPoint("BOTTOMRIGHT", -20, 14)
    close:SetSize(140, 28)
    close:SetText("Done")
    close:SetScript("OnClick", function() finder:Hide() end)
    query:SetScript("OnTextChanged", Refresh)
    query:SetScript("OnEscapePressed", function() finder:Hide() end)
    finder:SetScript("OnShow", function()
        query:SetText("")
        Refresh()
    end)
    finder:SetScript("OnHide", function()
        query:ClearFocus()
        GameTooltip:Hide()
    end)
    return finder
end
