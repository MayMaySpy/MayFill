-- The quick bar, the window and the Baganator marker in every state.
local T = dofile("tests/check.lua")
local U = dofile("tests/uistub.lua")
GetCursorInfo = function() end
ClearCursor = function() end
local corner
Baganator = { API = {
  RegisterCornerWidget = function(...) corner = select("#", ...) end,
  RequestItemButtonsRefresh = function() end,
} }

local sums = {
  { wearing = true, buff = false, free = 0, fillable = 0, special = 0, spare = 10, canFill = 0, hasSources = true, counts = { [100] = 20 } },
  { wearing = true, buff = true, free = 0, fillable = 0, special = 0, spare = 10, canFill = 0, hasSources = true, counts = {} },
  { wearing = true, buff = false, waiting = true, free = 0, fillable = 0, special = 0, spare = 10, canFill = 0, hasSources = true, counts = {} },
  { wearing = true, buff = false, free = 3, fillable = 2, special = 1, spare = 1, canFill = 1, hasSources = true, counts = { [100] = 1 } },
  { wearing = false, buff = nil, free = 3, fillable = 3, special = 0, spare = 0, canFill = 0, hasSources = false, counts = {} },
}
local cur = 1
local db = { pill = true, pillOnlyWarplate = true, autoRefill = true, chat = true, lootMode = false, roomSlots = 5 }
local cdb = { items = { 100, 200 }, useAny = false, touched = {} }
local running, ready
local ns = {
  TAG = "T: ", WARPLATE = 278452, MAX_ITEMS = 8,
  DB = function() return db end, CDB = function() return cdb end,
  ItemIcon = function() return 1 end, ItemName = function(id) return "Item" .. id end,
  MaxStack = function() return 20 end,
  Wearing = function() return sums[cur].wearing end,
  Running = function() if running then return running, 2, 5 end end,
  AutoPaused = function() return true end,
  SetAuto = function(v) db.autoRefill = v end,
  Fill = function() end, Restack = function() end, AddItem = function() end, RemoveItem = function() end,
  MakeRoom = function() end, SetLootMode = function(v) db.lootMode = v end, LootReady = function() return ready end,
  SetRoomSlots = function(n) db.roomSlots = n end,
  MoveToFront = function() end, SetUseAny = function() end,
  BagStackables = function() return { { id = 300, count = 5, spare = 4 } } end,
}
local listeners = {}
ns.OnChange = function(fn) listeners[#listeners + 1] = fn end
ns.Changed = function() for _, fn in ipairs(listeners) do fn() end end
ns.Summary = function() return sums[cur] end

assert(loadfile("UI.lua"))("MayFill", ns)
assert(loadfile("Baganator.lua"))("MayFill", ns)
ns.SetupUI()
ns.SetupBaganator()
T.check(corner == 6, "Baganator corner marker registered")
ns.ToggleWindow()
T.check(MayFillFrame:IsShown(), "/fill opens the window")
local function settle() ns.Changed() U.pump(1) end
for i = 1, #sums do
  cur = i
  settle()
  T.check(U.overlaps(MayFillFrame, "window") == 0, "window state " .. i .. ": nothing overlaps")
end
T.check(not MayFillBar:IsShown(), "no quick bar without the Warplate")
cur = 1
settle()
T.check(MayFillBar:IsShown(), "quick bar while wearing the Warplate")
running = "fill" settle()
running = "restack" settle()
running = "room" settle()
T.check(U.find(MayFillBar, "Stop") ~= nil, "Make room turns into Stop while it runs")
running = nil
ready = true settle()
T.check(U.plain(MayFillBar.text.text) == "Ready to loot", "quick bar says when it is ready to loot")
T.check(U.overlaps(MayFillBar, "bar") == 0, "quick bar: nothing overlaps")
ready = false
ns.ResetBar()
T.check(U.clickAll(MayFillBar) >= 5, "every quick bar button clicks")
MayFillFrame:Show()
T.check(U.clickAll(MayFillFrame) > 10, "every window control clicks")
db.pillOnlyWarplate, db.pill, cur = false, true, 5
settle()
local before = db.roomSlots
U.find(MayFillFrame, "+"):Click()
T.check(db.roomSlots == before + 1, "the + button adds a slot to free")
T.check(MayFillBar:IsShown(), "quick bar without the Warplate when set to always show")
T.done()
