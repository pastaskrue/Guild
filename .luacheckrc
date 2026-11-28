-- luacheck settings. Every game global the addon uses is listed below, so a misspelled name or an
-- accidental global fails the check instead of erroring in the game.
std = "lua51"
max_line_length = false
self = false -- widget scripts and mixin methods often don't need self
exclude_files = { ".luacheckrc" }

-- Globals the addon defines or changes
globals = {
  "GuildDB",
  "SLASH_GUILDADDON1",
  "SlashCmdList",
  "StaticPopupDialogs",
  "ToggleGuildFrame",
}

-- Globals the addon only reads
read_globals = {
  -- Lua additions of the game
  "date", "issecretvalue", "wipe",

  -- API namespaces and enums
  "C_AccountServices", "C_AddOns", "C_ChatInfo", "C_Club", "C_CreatureInfo", "C_CurrencyInfo", "C_GuildBank", "C_GuildInfo", "C_Item",
  "C_PartyInfo", "C_SkillInfo", "C_Spell", "C_Timer", "C_TradeSkillUI", "Enum",

  -- Functions
  "BreakUpLargeNumbers", "CanEditGuildInfo", "CanInspect", "ClearAchievementComparisonUnit", "ClearInspectPlayer", "CanEditMOTD", "CanEditPublicNote", "CanGuildDemote", "CanGuildInvite", "CanGuildPromote",
  "CanGuildRemove", "CreateColor", "CreateDataProvider", "CreateFrame", "CreateScrollBoxListLinearView",
  "GetAchievementInfo", "GetCategoryInfo", "GetCategoryNumAchievements", "GetClassInfo", "GetComparisonStatistic", "GetGuildBankItemInfo", "GetGuildBankMoney",
  "GetGuildBankMoneyTransaction", "GetGuildBankTabCost", "GetGuildBankTabInfo", "GetGuildBankTransaction",
  "GetGuildBankWithdrawMoney", "GetGuildEventInfo", "GetGuildInfo", "GetGuildRosterInfo",
  "GetGuildRosterLastOnline", "GetInventoryItemLink", "GetNormalizedRealmName", "GetNumClasses", "GetNumGuildBankMoneyTransactions", "GetNumGuildBankTabs",
  "GetNumGuildBankTransactions", "GetNumGuildEvents", "GetNumGuildMembers",
  "GetPlayerLink", "GetProfessionInfo", "GetProfessions", "GetPVPLifetimeStats", "GetServerTime",
  "GetStatistic", "GetStatisticsCategoryList", "GetTime", "GuildControlGetNumRanks", "GuildControlGetRankName",
  "GuildControlSaveRank", "GuildControlSetRank", "GuildControlSetRankFlag", "InCombatLockdown", "IsGuildLeader", "IsInGuild", "IsInRaid", "NotifyInspect",
  "PanelTemplates_SetNumTabs", "PanelTemplates_SetTab", "PanelTemplates_TabResize", "PlaySound", "QueryGuildBankLog", "QueryGuildBankTab", "QueryGuildEventLog",
  "SetAchievementComparisonUnit", "SetItemRef", "SetLargeGuildTabardTextures", "StaticPopup_Show", "UnitClass", "UnitGUID", "UnitIsUnit", "UnitIsVisible", "UnitName",

  -- Frames, mixins and utilities
  "ChatFontNormal", "ChatFrameUtil", "GameFontDisableSmall", "GameFontHighlight", "GameFontHighlightSmall",
  "GameFontNormalSmall", "GameTooltip", "InspectFrame", "Item", "MenuUtil", "PlayerSpellsUtil", "ScrollBoxConstants", "ScrollUtil",
  "UIErrorsFrame", "UIParent", "UISpecialFrames",

  -- Constants and strings
  "ACCEPT", "CANCEL", "CLASS_ICON_TCOORDS", "ChatTypeInfo", "DISABLED_FONT_COLOR", "ERR_GUILD_PERMISSIONS",
  "HIGHLIGHT_FONT_COLOR", "LOCALIZED_CLASS_NAMES_MALE", "MAX_GUILDBANK_TABS", "NO", "NORMAL_FONT_COLOR", "RAID_CLASS_COLORS", "SOUNDKIT", "YES",
}

-- The tests run outside the game with a few stand-ins for its API.
files["tests/"] = {
  globals = { "CreateFrame", "GameTooltip", "GuildDB" },
}
