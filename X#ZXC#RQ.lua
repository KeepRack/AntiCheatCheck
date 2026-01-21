-- _G.Config = {
--     Max_Warnings = 20,
--     Time_Window = 15,
--     Enable_Debug = false
-- }

local Collection = {} ; Collection.__index = Collection

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer
local LogService = game:GetService("LogService")

local InternalConfig = {
    Max_Warnings = _G.Config["Max_Warnings"] or 10,
    Time_Window = _G.Config["Time_Window"] or 15,
    Enable_Debug = _G.Config["Enable_Debug"] or false,
    Warning_Messages = {
        "Anti noclip triggered",
        "Teleport detected"
    }
}

local DebugLogs = function(...) if InternalConfig.Enable_Debug then warn("[AntiSystem]", ...) end end

local System_State = {
    Warning_Count = 0,
    Window_Start_Time = 0,
    Net_Module = nil,
    Is_Monitoring = false
}

function Collection:LoadRequiredModules()
    xpcall(function()
        System_State.Net_Module = require(ReplicatedStorage.Modules.Core.Net)
        DebugLogs("Net Module loaded successfully")
    end, function(error_msg)
        DebugLogs("Failed to load Net Module:", error_msg)
    end)
    
    return System_State.Net_Module ~= nil
end

function Collection:GetCharacterHealth()
    local health = 0
    
    xpcall(function()
        if LocalPlayer.Character then
            local humanoid = LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
            if humanoid then
                health = humanoid.Health
            end
        end
    end, DebugLogs)
    
    return health
end

function Collection:SendDeathRequest()
    spawn(function()
        xpcall(function()
            DebugLogs("Sending death request...")
            if System_State.Net_Module then
                System_State.Net_Module.send("request_respawn")
                DebugLogs("Death request sent successfully")
            else
                error("Net Module not available")
            end
        end, DebugLogs)
    end)
end

function Collection:WaitForFullHealth()
    DebugLogs("Waiting for character health to reach 100...")
    local wait_timeout = 0
    local max_timeout = 60
    
    while wait_timeout < max_timeout do
        task.wait(1)
        wait_timeout = wait_timeout + 1
        local current_health = self:GetCharacterHealth()
        
        if current_health >= 100 then
            DebugLogs("Health restored to 100! (took " .. wait_timeout .. " seconds)")
            return true
        end
        
        if wait_timeout % 5 == 0 then
            DebugLogs("Current health: " .. current_health .. "/100")
        end
    end
    
    DebugLogs("WARNING: Health timeout - waited " .. max_timeout .. " seconds")
    return false
end

function Collection:ResetWarningWindow()
    System_State.Warning_Count = 0
    System_State.Window_Start_Time = os.clock()
    DebugLogs("Warning window reset - Starting new " .. InternalConfig.Time_Window .. "s window")
end

function Collection:CheckWarningMessage(message)
    for _, warning_text in ipairs(InternalConfig.Warning_Messages) do
        if string.find(message, warning_text) then
            return true
        end
    end
    return false
end

function Collection:HandleWarningDetected()
    local current_time = os.clock()
    local elapsed_time = current_time - System_State.Window_Start_Time
    
    if elapsed_time > InternalConfig.Time_Window then
        DebugLogs("Time window expired (" .. math.floor(elapsed_time) .. "s) - Resetting count")
        self:ResetWarningWindow()
    end
    
    System_State.Warning_Count = System_State.Warning_Count + 1
    local remaining_time = InternalConfig.Time_Window - (os.clock() - System_State.Window_Start_Time)
    
    DebugLogs("Warning detected! Count: " .. System_State.Warning_Count .. "/" .. InternalConfig.Max_Warnings .. " (Window: " .. math.floor(remaining_time) .. "s remaining)")
    
    if System_State.Warning_Count >= InternalConfig.Max_Warnings then
        DebugLogs("WARNING THRESHOLD REACHED! Triggering respawn...")
        self:SendDeathRequest()
        
        local health_restored = self:WaitForFullHealth()
        
        if health_restored then
            DebugLogs("Respawn completed - Resetting warning counter")
        else
            DebugLogs("WARNING: Failed to restore health, but continuing...")
        end
        
        self:ResetWarningWindow()
    end
end

function Collection:StartWarningMonitor()
    spawn(function()
        xpcall(function()
            DebugLogs("Starting warning monitor...")
            System_State.Is_Monitoring = true
            self:ResetWarningWindow()
            
            local NotificationRemote = ReplicatedStorage.Remotes.Send
            
            NotificationRemote.OnClientEvent:Connect(function(event_type, _, message)
                if not System_State.Is_Monitoring then
                    return
                end
                
                if event_type == "notification" and message then
                    DebugLogs("Received notification: " .. tostring(message))
                    if self:CheckWarningMessage(message) then
                        self:HandleWarningDetected()
                    end
                end
            end)
            
            LogService.MessageOut:Connect(function(message, message_type)
                if not System_State.Is_Monitoring then
                    return
                end
                
                if message_type == Enum.MessageType.MessageWarning then
                    if self:CheckWarningMessage(message) then
                        self:HandleWarningDetected()
                    end
                end
            end)
            
            DebugLogs("Warning monitor started successfully")
            
        end, DebugLogs)
    end)
end

function Collection:InitializeSystem()
    spawn(function()
        xpcall(function()
            repeat task.wait() until LocalPlayer.Character
            
            local modules_loaded = self:LoadRequiredModules()
            if not modules_loaded then
                error("Cannot load required modules - System disabled")
                return
            end
            
            DebugLogs("System initialized successfully")
            self:StartWarningMonitor()
            
        end, DebugLogs)
    end)
end

Collection:InitializeSystem()

DebugLogs("Anti-Cheat Protection System started successfully")
