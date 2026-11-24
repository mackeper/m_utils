local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "Example",
    description = "Template feature (level-up notice + /example test command)",
    defaultEnabled = false,
})

-- Called when the module is enabled (on login or via /mutils enable Example).
function mod:OnEnable()
    self:Print("enabled. Events and commands are now active.")

    -- Events registered here are unregistered automatically on disable.
    self:RegisterEvent("PLAYER_LEVEL_UP", function(self, event, level)
        self:Print("You reached level " .. tostring(level) .. "!")
    end)

    -- Slash commands stay registered but do nothing while the module is off.
    self:RegisterSlashCommand("example", function(self, msg)
        if msg and msg ~= "" then
            self:Print("You said: " .. msg)
        else
            self:Print("Try /example hello")
        end
    end)
end

-- Called when the module is disabled. Optional if you only use the helpers above.
function mod:OnDisable()
    self:Print("disabled. Events cleaned up.")
end
