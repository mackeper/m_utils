local mod = ...
local names = { "C_QuestLog", "C_Container", "C_Item", "GetQuestLogSpecialItemInfo", "Questie", "QuestieLoader",
    "NUM_BAG_SLOTS", "issecretvalue" }
local saved = {}
for _, name in ipairs(names) do saved[name] = _G[name] or false end

local ok, err = pcall(function()
    NUM_BAG_SLOTS, issecretvalue = 1, nil
    local squared = { [11] = 90000, [12] = 100, [13] = 2500, [14] = 1 }
    local complete = { [14] = true }
    local log = {
        { title = "Zone", isHeader = true, questID = 0 },
        { title = "Far", questID = 11 }, { title = "Near", questID = 12 },
        { title = "Middle", questID = 13 }, { title = "Finished", questID = 14 },
    }
    C_QuestLog = {
        GetNumQuestLogEntries = function() return #log end,
        GetInfo = function(i) return log[i] end,
        IsComplete = function(id) return complete[id] or false end,
        GetDistanceSqToQuest = function(id) return squared[id], true end,
    }
    local whenComplete = false
    local special = { [2] = 101, [5] = 104 }
    GetQuestLogSpecialItemInfo = function(i)
        if special[i] then return "|Hitem:" .. special[i] .. ":0|h[x]|h", 1, 0, whenComplete end
    end
    local bags, info, noUse, class = {}, {}, {}, {}
    C_Container = {
        GetContainerNumSlots = function(bag) return #(bags[bag] or {}) end,
        GetContainerItemID = function(bag, slot) return bags[bag][slot] end,
        GetContainerItemQuestInfo = function(bag, slot) return info[bags[bag][slot]] or {} end,
    }
    C_Item = {
        GetItemSpell = function(id) return not noUse[id] and "Use" or nil end,
        GetItemNameByID = function(id) return "Item " .. id end,
        GetItemInfoInstant = function(id) return id, "", "", "", 1, class[id] or 0 end,
    }
    local function Expect(expected, context)
        local found = {}
        for i, entry in ipairs(mod:CollectQuestItems()) do
            found[i] = entry.id .. ":" .. (entry.quest or "-") .. ":" .. (entry.distance or "-")
        end
        local text = table.concat(found, " "):gsub("%.0", "")
        assert(text == expected, context .. ": " .. text)
    end

    Expect("", "Empty bags")
    -- 101 far, 102 near, 103 quest class, 104 finished, 105 starts a quest, 106 ordinary, 107 no use, 101 twice.
    bags = { [0] = { 101, 106, 103, 104 }, { 105, 102, 107, 101 } }
    info[102] = { isQuestItem = true, questID = 12 }
    info[105] = { isQuestItem = false, questID = 99 }
    info[107] = { isQuestItem = true }
    class[103] = 12
    noUse[107], noUse[101] = true, true
    Expect("102:Near:10 101:Far:300 103:-:- 104:Finished:- 105:-:-", "Game data")
    local usable = {}
    for i, entry in ipairs(mod:CollectUsableItems()) do usable[i] = entry.id .. entry.name end
    assert(table.concat(usable, " ") == "106Item 106 103Item 103 104Item 104 105Item 105 102Item 102",
        "Usable items are not in bag order: " .. table.concat(usable, " "))
    whenComplete = true
    Expect("104:Finished:1 102:Near:10 101:Far:300 103:-:- 105:-:-", "Item shown when complete")
    whenComplete = false

    -- Questie adds items, and an item of two quests follows the nearest one.
    local data = {
        [11] = { sourceItemId = 0, requiredSourceItems = { 103 } },
        [12] = { objectives = { nil, nil, { { 101 } } } },
        [13] = { sourceItemId = 103, objectives = { nil, nil, nil, nil, nil, { { 5, "text", 106 } } } },
    }
    Questie = { API = { isReady = false } }
    QuestieLoader = { ImportModule = function() return {
        QueryQuestSingle = function(id, key) return data[id] and data[id][key] end } end }
    Expect("102:Near:10 101:Far:300 103:-:- 104:Finished:- 105:-:-", "Questie not ready")
    Questie.API.isReady = true
    Expect("101:Near:10 102:Near:10 103:Middle:50 106:Middle:50 104:Finished:- 105:-:-", "Questie data")
    QuestieLoader.ImportModule = function() error("changed") end
    Expect("102:Near:10 101:Far:300 103:-:- 104:Finished:- 105:-:-", "Questie error")
    C_QuestLog.GetDistanceSqToQuest = nil
    Expect("101:Far:- 102:Near:- 103:-:- 104:Finished:- 105:-:-", "No distances")
end)
for _, name in ipairs(names) do _G[name] = saved[name] or nil end
assert(ok, err)
