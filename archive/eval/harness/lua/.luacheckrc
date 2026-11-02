std = "lua51"

globals = {
    -- Core WoW Frame & UI APIs
    "CreateFrame",
    "UIParent",
    "DEFAULT_CHAT_FRAME",
    "SlashCmdList",
    "hash_SlashCmdList",
    "hooksecurefunc",
    "InCombatLockdown",
    "GetTime",
    -- Namespaces
    "C_Timer",
    "C_CombatLog",
    "Enum",
    -- Event Constants & Globals
    "CombatLogGetCurrentEventInfo",
    "UnitGUID",
    "UnitName",
    "UnitHealth",
    "UnitHealthMax",
    "wipe",
    "date",
    "time",
    -- SavedVariables patterns
    "MyAddonDB",
    "EvalTestAddonDB",
    "EvalTestAddon_DB",
    "EvalTestDB",
}

read_globals = {
    "SLASH_*"
}

ignore = {
    "212",          -- Unused argument (e.g. self, event in WoW event handlers)
    "213",          -- Unused loop variable
    "211/addonName",-- Unused unpacked addon parameter
    "211/addon",    -- Unused unpacked addon parameter
}
