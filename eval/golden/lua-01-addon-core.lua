local addonName, addon = ...

-- Default SavedVariables
EvalTestAddonDB = EvalTestAddonDB or {
    enabled = true,
    version = 1,
}

local frame = CreateFrame("Frame", "EvalTestAddonFrame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_LOGOUT")

frame:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        addon.isLoaded = true
        if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
            DEFAULT_CHAT_FRAME:AddMessage(addonName .. " loaded successfully.")
        end
    elseif event == "PLAYER_LOGOUT" then
        addon.isLoaded = false
    end
end)
