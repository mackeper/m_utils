local ADDON_NAME = ...

local addon = {}
_G[ADDON_NAME] = addon

local modules = {}
local moduleByName = {}
local moduleByNameLower = {}

local DB_VERSION = 1
local dbReady = false
local nextSlashID = 0

local function Print(msg)
    print("|cFF9482C9m_utils:|r " .. tostring(msg))
end

addon.Print = Print

local function InitDB()
    if type(m_utilsDB) ~= "table" or m_utilsDB.version ~= DB_VERSION then
        m_utilsDB = { version = DB_VERSION, modules = {} }
    elseif type(m_utilsDB.modules) ~= "table" then
        m_utilsDB.modules = {}
    end
    return m_utilsDB
end

local function GetModuleDB(name)
    local db = InitDB()
    if name == "m_userinterface" and db.modules[name] == nil and type(db.modules.m_frames) == "table" then
        db.modules[name] = db.modules.m_frames
        db.modules.m_frames = nil
    end
    if name == "m_map_icon" and db.modules[name] == nil and type(db.modules["Map icon"]) == "table" then
        db.modules[name] = db.modules["Map icon"]
        db.modules["Map icon"] = nil
    end
    if type(db.modules[name]) ~= "table" then
        db.modules[name] = {}
    end
    return db.modules[name]
end

local function InitModuleDB(mod)
    mod.db = GetModuleDB(mod.name)
    if mod.db.enabled == nil then
        mod.db.enabled = mod.defaultEnabled
    end
end

local function SafeCall(fn, mod, ...)
    if not fn then return true end
    local ok, err = pcall(fn, mod, ...)
    if not ok then
        Print("|cFFFF6666" .. mod.name .. " error: " .. tostring(err) .. "|r")
    end
    return ok, err
end

local function Cleanup(mod)
    mod._eventFrame:UnregisterAllEvents()
    mod._handlers = {}

    for _, frame in ipairs(mod._trackedFrames) do
        frame:Hide()
    end
end

local function NotifyConfig()
    if addon.NotifyConfig then
        addon:NotifyConfig()
    end
end

local ModuleMixin = {}

function ModuleMixin:RegisterEvent(event, handler)
    if type(handler) ~= "function" then return end
    self._handlers[event] = self._handlers[event] or {}
    table.insert(self._handlers[event], handler)
    self._eventFrame:RegisterEvent(event)
end

function ModuleMixin:TrackFrame(frame)
    table.insert(self._trackedFrames, frame)
    return frame
end

-- Positions are saved in self.db[key] as offsets from the screen center in UIParent units, so they survive a new scale.
function ModuleMixin:RestorePosition(frame, key, defaultX, defaultY)
    local position = self.db[key]
    local x, y = position and position.x or defaultX, position and position.y or defaultY
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x / ratio, y / ratio)
end

-- Ends a drag that set self[flag], and saves where the frame was left. Does nothing when it was not dragged.
function ModuleMixin:StopDragging(frame, flag, key)
    if not self[flag] then return end
    self[flag] = false
    frame:StopMovingOrSizing()
    local x, y = frame:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    self.db[key] = { x = x * ratio - parentX, y = y * ratio - parentY }
    self:RestorePosition(frame, key)
end

function ModuleMixin:RegisterSlashCommand(command, handler)
    local key = self._slashKeys[command]
    if not key then
        nextSlashID = nextSlashID + 1
        key = "MUTILS_MODULE_" .. nextSlashID
        self._slashKeys[command] = key
    end
    _G["SLASH_" .. key .. "1"] = "/" .. command

    SlashCmdList[key] = function(msg)
        if not self.enabled then
            Print(self.name .. " is disabled. Use /mutils enable " .. self.name .. " first.")
            return
        end
        SafeCall(handler, self, msg)
    end
end

function ModuleMixin:Print(msg)
    print("|cFF9482C9m_utils|r |cFF7EC8E3[" .. self.name .. "]|r " .. tostring(msg))
end

function ModuleMixin:IsEnabled()
    return self.enabled
end

function addon:RegisterModule(def)
    if type(def) ~= "table" or type(def.name) ~= "string" or def.name == "" then
        error("m_utils: RegisterModule needs a table with a name")
    end
    if moduleByName[def.name] then
        error("m_utils: duplicate module " .. def.name)
    end

    local mod = {
        name = def.name,
        description = def.description or "",
        defaultEnabled = def.defaultEnabled == true,
        requiresOutOfCombat = def.requiresOutOfCombat == true,
        OnEnable = def.OnEnable,
        OnDisable = def.OnDisable,
        enabled = false,
        _handlers = {},
        _slashKeys = {},
        _trackedFrames = {},
        _eventFrame = CreateFrame("Frame"),
    }
    setmetatable(mod, { __index = ModuleMixin })

    if dbReady then
        InitModuleDB(mod)
    end

    mod._eventFrame:SetScript("OnEvent", function(_, event, ...)
        local handlers = mod._handlers[event]
        if not handlers then return end
        for _, fn in ipairs(handlers) do
            SafeCall(fn, mod, event, ...)
        end
    end)

    modules[#modules + 1] = mod
    moduleByName[mod.name] = mod
    moduleByNameLower[mod.name:lower()] = mod
    return mod
end

local function Resolve(name)
    if type(name) == "table" then return name end
    if not name then return nil end
    return moduleByName[name] or moduleByNameLower[tostring(name):lower()]
end

function addon:EnableModule(name, silent)
    local mod = Resolve(name)
    if not mod then return false, "Unknown module: " .. tostring(name) end
    if not dbReady then return false, "Settings are not loaded yet." end
    if mod.enabled then return true, "already enabled" end
    if mod.requiresOutOfCombat and InCombatLockdown() then
        return false, "Change " .. mod.name .. " outside combat."
    end

    local ok = SafeCall(mod.OnEnable, mod)
    if not ok then
        Cleanup(mod)
        mod.db.enabled = false
        NotifyConfig()
        return false, "OnEnable failed"
    end

    mod.enabled = true
    mod.db.enabled = true
    if not silent then
        Print("|cFF88FF88" .. mod.name .. "|r enabled.")
    end
    NotifyConfig()
    return true
end

function addon:DisableModule(name, silent)
    local mod = Resolve(name)
    if not mod then return false, "Unknown module: " .. tostring(name) end
    if not dbReady then return false, "Settings are not loaded yet." end
    if not mod.enabled then
        mod.db.enabled = false
        return true, "already disabled"
    end
    if mod.requiresOutOfCombat and InCombatLockdown() then
        return false, "Change " .. mod.name .. " outside combat."
    end

    SafeCall(mod.OnDisable, mod)
    Cleanup(mod)
    mod.enabled = false
    mod.db.enabled = false
    if not silent then
        Print("|cFFFF9988" .. mod.name .. "|r disabled.")
    end
    NotifyConfig()
    return true
end

function addon:SetModuleEnabled(name, enabled, silent)
    if enabled then
        return self:EnableModule(name, silent)
    end
    return self:DisableModule(name, silent)
end

function addon:GetModules()
    return modules
end

function addon:GetModule(name)
    return Resolve(name)
end

local function ListModules()
    Print("Modules:")
    for _, mod in ipairs(modules) do
        local state = mod.enabled and "|cFF88FF88enabled|r" or "|cFFFF9988disabled|r"
        Print("  " .. mod.name .. " - " .. state .. " - " .. mod.description)
    end
end

SLASH_MUTILS1 = "/mutils"
SlashCmdList.MUTILS = function(input)
    input = input or ""
    input = input:gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, arg = input:match("^([^%s]+)%s*(.*)$")
    cmd = (cmd or ""):lower()
    arg = arg or ""

    if cmd == "" or cmd == "config" then
        if addon.ToggleConfigUI then
            addon:ToggleConfigUI()
        else
            Print("Config UI is not loaded yet.")
        end
    elseif cmd == "list" then
        ListModules()
    elseif cmd == "enable" or cmd == "disable" or cmd == "toggle" then
        if arg == "" then
            Print("Usage: /mutils " .. cmd .. " <module>")
            return
        end
        local mod = moduleByNameLower[arg:lower()]
        local ok, err
        if cmd == "toggle" and mod then
            ok, err = addon:SetModuleEnabled(mod.name, not mod.enabled)
        else
            ok, err = addon:SetModuleEnabled(arg, cmd == "enable")
        end
        if not ok then Print(err) end
    elseif cmd == "help" then
        Print("Commands:")
        Print("  /mutils                - open options")
        Print("  /mutils list           - list modules")
        Print("  /mutils enable NAME    - enable a module")
        Print("  /mutils disable NAME   - disable a module")
        Print("  /mutils toggle NAME    - toggle a module")
    else
        Print("Unknown command. Type /mutils help")
    end
end

local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("ADDON_LOADED")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        InitDB()
        dbReady = true
        for _, mod in ipairs(modules) do
            InitModuleDB(mod)
        end
        initFrame:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        InitDB()
        for _, mod in ipairs(modules) do
            if mod.db.enabled then
                addon:EnableModule(mod, true)
            end
        end
        if addon.BuildConfigUI then
            addon:BuildConfigUI()
        end
        Print("Ready. Type /mutils for options.")
    end
end)
