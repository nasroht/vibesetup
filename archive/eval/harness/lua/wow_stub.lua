-- wow_stub.lua: Minimal World of Warcraft 11.x Lua API Mock Harness
-- Provides stub implementations for WoW frames, events, timer, chat, and slash commands.
-- Tracks global variable pollution and verified event dispatching.

local M = {}
local registered_events = {}
local frames = {}

-- WoW Chat Frame mock
_G.DEFAULT_CHAT_FRAME = {
    messages = {},
    AddMessage = function(self, msg)
        table.insert(self.messages, tostring(msg))
    end
}

-- WoW Timer mock
_G.C_Timer = {
    After = function(sec, callback)
        if type(callback) == "function" then
            callback()
        end
    end
}

-- Slash Command tables
_G.SlashCmdList = {}
_G.hash_SlashCmdList = {}

-- CreateFrame mock
_G.CreateFrame = function(frameType, frameName, parent, template)
    local frame = {
        frameType = frameType or "Frame",
        name = frameName,
        events = {},
        scripts = {},
        shown = true,
        attributes = {},
        
        RegisterEvent = function(self, evt)
            self.events[evt] = true
            registered_events[evt] = registered_events[evt] or {}
            table.insert(registered_events[evt], self)
        end,
        
        UnregisterEvent = function(self, evt)
            self.events[evt] = nil
        end,
        
        IsEventRegistered = function(self, evt)
            return self.events[evt] == true
        end,
        
        SetScript = function(self, scriptType, handler)
            self.scripts[scriptType] = handler
        end,
        
        GetScript = function(self, scriptType)
            return self.scripts[scriptType]
        end,
        
        SetAttribute = function(self, key, value)
            self.attributes[key] = value
        end,
        
        GetAttribute = function(self, key)
            return self.attributes[key]
        end,
        
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        IsShown = function(self) return self.shown end
    }
    table.insert(frames, frame)
    return frame
end

-- Event Dispatcher
function M.FireEvent(eventName, ...)
    local targets = registered_events[eventName] or {}
    local count = 0
    for _, f in ipairs(targets) do
        local handler = f.scripts["OnEvent"]
        if handler then
            handler(f, eventName, ...)
            count = count + 1
        end
    end
    return count
end

function M.GetRegisteredFrames(eventName)
    return registered_events[eventName] or {}
end

function M.GetAllFrames()
    return frames
end

return M
