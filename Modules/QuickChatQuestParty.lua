local addon = _G.m_utils
local mod = addon and addon:GetModule("m_gamepad")
if not mod then return end

-- Who in the party has a quest, and how far they are. Both come from the client, so nobody else needs an addon.
local green, gray = "|cff7fe07f", "|cff909090"

local function IsSecret(value)
    return issecretvalue and issecretvalue(value) or false
end

local function HasQuest(unit, questID)
    if type(C_QuestLog.IsUnitOnQuest) ~= "function" then return false end
    local ok, on = pcall(C_QuestLog.IsUnitOnQuest, unit, questID)
    return ok and not IsSecret(on) and on and true or false
end

-- How many party members have the quest, and how many there are besides you.
function mod:GetQuestPartyCount(questID)
    local having, members = 0, 0
    for i = 1, 4 do
        if UnitExists("party" .. i) then
            members = members + 1
            if HasQuest("party" .. i, questID) then having = having + 1 end
        end
    end
    return having, members
end

-- Reads the data behind the game's own party progress tooltip: a row per member, then a row per objective.
-- Returns the objective lines by member GUID, without members whose data cannot be read.
local function GetPartyProgress(questID)
    local types, progress = Enum and Enum.TooltipDataLineType, {}
    if not types or not C_TooltipInfo or type(C_TooltipInfo.GetQuestPartyProgress) ~= "function" then return progress end
    local ok, data = pcall(C_TooltipInfo.GetQuestPartyProgress, questID, true, true)
    if not ok or IsSecret(data) or type(data) ~= "table" or IsSecret(data.lines) or type(data.lines) ~= "table" then
        return progress
    end
    local member
    for _, line in ipairs(data.lines) do
        if IsSecret(line) or IsSecret(line.type) then
            member = nil
        elseif line.type == types.QuestPlayer then
            member = nil
            if not IsSecret(line.guid) and type(line.guid) == "string" then
                member = {}
                progress[line.guid] = member
            end
        elseif line.type == types.QuestObjective and member then
            local text, have, need, completed = line.leftText, line.numFulfilled, line.numRequired, line.completed
            if not (IsSecret(text) or IsSecret(have) or IsSecret(need) or IsSecret(completed)) and type(text) == "string" then
                local done = completed or type(have) == "number" and type(need) == "number" and need > 0 and have >= need
                text = text:gsub("^[%s%-]+", "")
                member[#member + 1] = done and green .. text .. "|r" or text
            end
        end
    end
    return progress
end

function mod:GetQuestPartyText(questID)
    local progress, lines = nil, {}
    for i = 1, 4 do
        local unit = "party" .. i
        if UnitExists(unit) then
            progress = progress or GetPartyProgress(questID)
            local name, guid = UnitName(unit), UnitGUID and UnitGUID(unit)
            local class = UnitClass and select(2, UnitClass(unit))
            local color = not IsSecret(class) and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
            local objectives = not IsSecret(guid) and guid and progress[guid]
            if IsSecret(name) or not name then name = "Party member " .. i end
            if color and color.colorStr then name = "|c" .. color.colorStr .. name .. "|r" end
            if objectives and #objectives > 0 then
                lines[#lines + 1] = name
                for _, objective in ipairs(objectives) do lines[#lines + 1] = "    " .. objective end
            else
                lines[#lines + 1] = name .. ": " .. ((objectives or HasQuest(unit, questID)) and "Has this quest"
                    or gray .. "Does not have this quest|r")
            end
        end
    end
    return #lines > 0 and "|cffffd100Party|r\n" .. table.concat(lines, "\n") or ""
end
