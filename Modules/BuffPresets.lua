local addon = _G.m_utils
if not addon then return end

-- One representative ID per localized spell name; reminder groups accept all ranks.
-- Forever-specific spells:
-- https://www.wowhead.com/forever/spell=408510/water-shield
-- https://www.wowhead.com/forever/spell=20163/seal-of-fury
local presets = {
    { name = "Mage armor", ids = { 168, 7302, 6117 },
        description = "Frost Armor, Ice Armor, or Mage Armor." },
    { name = "Hunter aspects", ids = { 13163, 13165, 5118, 13159, 13161, 20043 },
        description = "Any listed aspect. Remove aspects you do not want to accept." },
    { name = "Paladin seals", ids = { 20154, 21082, 20164, 20165, 20166, 20375, 20163 },
        description = "Any listed seal, including Forever's Seal of Fury. Does not check seal twisting." },
    { name = "Shaman elemental shield", ids = { 324, 408510 },
        -- Forever Water Shield, not the TBC spell or its mana-restoration proc.
        description = "Lightning Shield or Water Shield." },
    { name = "Intellect", ids = { 1459, 23028 },
        description = "Arcane Intellect or Arcane Brilliance." },
    { name = "Fortitude", ids = { 1243, 21562 },
        description = "Power Word: Fortitude or Prayer of Fortitude." },
    { name = "Spirit", ids = { 14752, 27681 },
        description = "Divine Spirit or Prayer of Spirit." },
    { name = "Shadow protection", ids = { 976, 27683 },
        description = "Shadow Protection or Prayer of Shadow Protection." },
    { name = "Mark of the Wild", ids = { 1126, 21849 },
        description = "Mark of the Wild or Gift of the Wild." },
    -- https://www.wowhead.com/forever/spell=19705/well-fed
    { name = "Well Fed", ids = { 19705 },
        description = "Any food buff with the same localized name as Well Fed, regardless of spell ID or stat bonus." },
}

local catalog = {}
addon.BuffPresets = catalog

function catalog.GetPresets()
    local result = {}
    for _, preset in ipairs(presets) do
        local ids = {}
        for i, id in ipairs(preset.ids) do ids[i] = id end
        result[#result + 1] = { name = preset.name, ids = ids, description = preset.description }
    end
    return result
end

local function Public(value)
    return not issecretvalue or not issecretvalue(value)
end

local function ValidID(id)
    return Public(id) and type(id) == "number" and id > 0 and id <= 2147483647 and id == math.floor(id)
end

function catalog.GetBlizzardBuffs()
    if InCombatLockdown and InCombatLockdown() then
        return {}, "Browse Blizzard buffs out of combat. Close and reopen this window afterward."
    end
    local viewer = C_CooldownViewer
    if not viewer then return {}, "Blizzard buff discovery is unavailable on this client." end
    local results, seen, read = {}, {}, false
    local function Add(id, fallbackName)
        if not ValidID(id) then return end
        local name = fallbackName
        if C_Spell and C_Spell.GetSpellInfo then
            local info = C_Spell.GetSpellInfo(id)
            if info then name = info.name end
        elseif GetSpellInfo then
            name = GetSpellInfo(id) or name
        end
        if not Public(name) or type(name) ~= "string" or name == "" or seen[name] then return end
        seen[name] = true
        -- A linked spell is a separate suggestion, not an assumed equivalent.
        results[#results + 1] = {
            name = name, ids = { id },
            description = "One Blizzard spell (all ranks). Review before saving; linked spells are listed separately.",
        }
    end
    if type(viewer.GetGroupBuffItems) == "function" then
        local ok, items = pcall(viewer.GetGroupBuffItems)
        if ok and Public(items) and type(items) == "table" then
            read = true
            for _, item in ipairs(items) do
                if Public(item) and type(item) == "table" then Add(item.spellID, item.name) end
            end
        end
    end
    local categories = Enum and Enum.CooldownViewerCategory
    if categories and type(viewer.GetCooldownViewerCategorySet) == "function"
        and type(viewer.GetCooldownViewerCooldownInfo) == "function" then
        local visited = {}
        for _, categoryName in ipairs({ "TrackedBuff", "TrackedBar", "SpecAgnosticTracked" }) do
            local category = categories[categoryName]
            if category ~= nil then
                local ok, ids = pcall(viewer.GetCooldownViewerCategorySet, category, true)
                if ok and Public(ids) and type(ids) == "table" then
                    read = true
                    for _, id in ipairs(ids) do
                        if ValidID(id) and not visited[id] then
                            visited[id] = true
                            local infoOK, info = pcall(viewer.GetCooldownViewerCooldownInfo, id)
                            if infoOK and Public(info) and type(info) == "table"
                                and Public(info.hasAura) and info.hasAura == true
                                and Public(info.selfAura) and info.selfAura == true then
                                Add(info.spellID)
                                Add(info.overrideSpellID)
                                if Public(info.linkedSpellIDs) and type(info.linkedSpellIDs) == "table" then
                                    for _, spellID in ipairs(info.linkedSpellIDs) do Add(spellID) end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(results, function(a, b) return a.name < b.name end)
    local message
    if #results == 0 then
        message = read and "Blizzard returned no buff entries. Its data may not be loaded yet; reopen this window later."
            or "Blizzard buff discovery is unavailable or its data could not be read."
    else
        message = "Each entry starts a separate draft. Display categories and linked spells are not equivalent-buff groups."
    end
    return results, message
end
