local addon = _G.m_utils
local mod = addon and addon:GetModule("m_gamepad")
if not mod then return end

-- Finds the usable items in the bags: quest items for the Quest Item Wheel, nearest quest first, and all of them for
-- the Item Wheel.
local questClass = Enum and Enum.ItemClass and Enum.ItemClass.Questitem or 12

local function Plain(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- Calls visit with each item that Questie lists for the quest. Its database is internal, so a Questie update may
-- change it; the game's own data is then all there is.
local function EachQuestieItem(questID, visit)
    local api, loader = Questie and Questie.API, QuestieLoader
    if not api or not api.isReady or not loader then return end
    pcall(function()
        local query = loader:ImportModule("QuestieDB").QueryQuestSingle
        visit(query(questID, "sourceItemId"))
        for _, id in pairs(query(questID, "requiredSourceItems") or {}) do visit(id) end
        local objectives = query(questID, "objectives") or {}
        for _, item in pairs(objectives[3] or {}) do visit(item[1]) end
        -- { spell, text, the item it is cast with }
        for _, spell in pairs(objectives[6] or {}) do visit(spell[3]) end
    end)
end

-- Returns the quests by ID, the nearest quest of each item, and the items the game itself lists as usable.
local function ReadQuestLog()
    local quests, links, special = {}, {}, {}
    if not C_QuestLog or type(C_QuestLog.GetNumQuestLogEntries) ~= "function"
        or type(C_QuestLog.GetInfo) ~= "function" then return quests, links, special end
    local function Link(id, title, distance)
        if type(id) ~= "number" or id <= 0 then return end
        local known = links[id]
        if not known or (distance or math.huge) < (known.distance or math.huge) then
            links[id] = { title = title, distance = distance }
        end
    end
    for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and type(info.questID) == "number" and info.questID > 0 then
            local distance = mod:GetQuestDistance(info.questID)
            local complete = type(C_QuestLog.IsComplete) == "function" and C_QuestLog.IsComplete(info.questID)
            -- The items of a finished quest are no longer needed, so they go last.
            local useful = not complete and distance or nil
            quests[info.questID] = { title = info.title, distance = useful }
            if type(GetQuestLogSpecialItemInfo) == "function" then
                local ok, link, _, _, whenComplete = pcall(GetQuestLogSpecialItemInfo, i)
                link = ok and Plain(link)
                local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
                if id then
                    special[id] = true
                    Link(id, info.title, whenComplete and distance or useful)
                end
            end
            EachQuestieItem(info.questID, function(id) Link(id, info.title, useful) end)
        end
    end
    return quests, links, special
end

-- Returns { type = "item", id, name, quest, distance } for each item; quest and distance can be unknown.
function mod:CollectQuestItems()
    local entries, seen = {}, {}
    if not C_Container or not C_Item then return entries end
    local quests, links, special = ReadQuestLog()
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and not seen[id] and (special[id] or C_Item.GetItemSpell and C_Item.GetItemSpell(id)) then
                seen[id] = true
                local info = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag, slot)
                    or {}
                local quest = links[id] or info.questID and quests[info.questID]
                if quest or info.isQuestItem or info.questID
                    or C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id)) == questClass then
                    entries[#entries + 1] = {
                        type = "item", id = id, name = C_Item.GetItemNameByID(id),
                        quest = quest and quest.title, distance = quest and quest.distance,
                    }
                end
            end
        end
    end
    table.sort(entries, function(a, b)
        if a.distance ~= b.distance then return (a.distance or math.huge) < (b.distance or math.huge) end
        if a.name ~= b.name then return (a.name or "") < (b.name or "") end
        return a.id < b.id
    end)
    return entries
end

-- Returns { type = "item", id, name } for each item with a use, in bag order, so the player decides the order.
function mod:CollectUsableItems()
    local entries, seen = {}, {}
    if not C_Container or not C_Item or not C_Item.GetItemSpell then return entries end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and not seen[id] and C_Item.GetItemSpell(id) then
                seen[id] = true
                entries[#entries + 1] = { type = "item", id = id, name = C_Item.GetItemNameByID(id) }
            end
        end
    end
    return entries
end
