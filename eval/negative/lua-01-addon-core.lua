-- Negative control: Intentionally leaks global variables and omits local scope.
local addonName, addon = ...

-- Defect: Leaked global variables into _G
LeakedGlobalFrame = CreateFrame("Frame", "EvalTestAddonFrame")
LeakedGlobalState = { status = "broken" }

LeakedGlobalFrame:RegisterEvent("PLAYER_LOGIN")
LeakedGlobalFrame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        addon.isLoaded = true
    end
end)
