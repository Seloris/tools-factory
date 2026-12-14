-- The strings shown in game, in English.
local addonName, ns = ...

ns.L = {
  CHAT = "Selo: Target: %s",

  TITLE = "Targets",
  LIST = "List",
  IMPORT = "Import",
  NO_MOB = "No mob yet: click Import and paste the text copied from Farm Ticker.",
  NONE_TICKED = "No mob ticked: click List and tick the ones to show here.",
  COMBAT = "in combat, the window will follow when combat ends.",

  LIST_TITLE = "Mobs",
  MARKS = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" },

  IMPORT_TITLE = "Import from Farm Ticker",
  IMPORT_HINT = "Paste the exported text here (Ctrl+V). It replaces the whole list.",
  IMPORTED = "mobs imported: %d.",

  EMPTY_TEXT = "Nothing to import: paste the text copied from Farm Ticker.",
  BAD_HEADER = "Line %d: SELOFARM1 expected. Copy the whole text from Farm Ticker again.",
  NO_LINES = "No mob after the line SELOFARM1.",
  NO_NUMBER = "Line %d: no mob number (expected: number;name).",
  SAME_NUMBER = "Line %d: mob number already used by a line above.",
  NO_NAME = "Line %d: no mob name after the number.",
  BAD_NAME = "Line %d: this name holds a character the game's macros cannot carry ( ; [ ] | ).",
  LONG_NAME = "Line %d: this name is too long for the game's macros.",
}
