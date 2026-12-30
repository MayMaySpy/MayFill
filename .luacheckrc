-- luacheck settings (https://luacheck.readthedocs.io). WoW runs Lua 5.1.
-- A name missing from these lists is reported: a typo, a forgotten "local",
-- or a game function used for the first time (then add it below).
std = "lua51"
max_line_length = 140
exclude_files = { "tests" }
ignore = { "212" } -- unused arguments: the game decides what callbacks get

-- Names the addon creates: saved settings, key bindings, slash commands.
globals = {
  "BINDING_HEADER_MAYFILL", "BINDING_NAME_MAYFILL_FILL", "BINDING_NAME_MAYFILL_RESTACK",
  "BINDING_NAME_MAYFILL_ROOM",
  "MayFillCharDB", "MayFillDB", "MayFill_Fill", "MayFill_Restack", "MayFill_Room", "SLASH_MAYFILL1",
  "SLASH_MAYFILL2", "SlashCmdList",
}

-- What it uses from the game.
read_globals = {
  "Baganator", "C_Container", "C_Item", "C_PartyInfo", "C_Spell", "C_Timer", "C_UnitAuras", "ClearCursor",
  "CreateFrame", "Enum", "GameTooltip", "GameTooltip_Hide", "GetContainerItemInfo",
  "GetContainerNumFreeSlots", "GetContainerNumSlots", "GetCursorInfo", "GetInventoryItemID",
  "GetItemFamily", "GetItemIcon", "GetItemInfo", "GetItemInfoInstant", "GetLootMethod", "GetSpellInfo", "GetTime",
  "HideUIPanel", "INVSLOT_CHEST", "InCombatLockdown", "InterfaceOptionsFrame",
  "InterfaceOptions_AddCategory", "IsInGroup", "IsInRaid", "IsShiftKeyDown", "NUM_BAG_SLOTS", "PickupContainerItem",
  "Settings", "SettingsPanel", "SplitContainerItem", "UIParent", "UISpecialFrames", "UnitBuff",
  "UnitIsDeadOrGhost", "UnitIsUnit",
  "bit", "issecretvalue", "strjoin", "strtrim", "tinsert", "tostringall",
}
