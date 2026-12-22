-- What MayFill does (and leaves alone) when the game reports changes.
local T = dofile("tests/check.lua")
local S = assert(loadfile("tests/bagsim.lua"))(true)
local ns, reset, pump, check = S.ns, S.reset, S.pump, T.check
local CDB = ns.CDB()

local wearing, buffOn, redraws, reads = true, true, 0, 0
GetInventoryItemID = function() return wearing and 278452 or 1 end
C_UnitAuras.GetPlayerAuraBySpellID = function(id) if buffOn then return { spellId = id } end end
C_UnitAuras.GetAuraDataBySpellName = function() if buffOn then return {} end end
local gi = C_Container.GetContainerItemInfo
C_Container.GetContainerItemInfo = function(...) reads = reads + 1 return gi(...) end
local last
ns.OnChange(function() redraws = redraws + 1 last = ns.Summary() end)
local ev, chat = S.event, S.said
local function full() return { [0] = { type = 0, size = 4, slots = { {id=100,count=20}, {id=300,count=1}, {id=300,count=1}, {id=300,count=1} } } } end
CDB.items = { 100 } local DB = ns.DB()

reset(full()) ev("BAG_UPDATE_DELAYED") pump(1)
check(last.free == 0 and last.buff == true, "full, buff active")
redraws, reads = 0, 0
for _ = 1, 100 do ev("UNIT_AURA", "player") pump(0.05) end
check(redraws == 0 and reads == 0, "unrelated buffs: no redraw, no bag reads")

S.bag(0).slots[3] = nil ev("BAG_UPDATE_DELAYED") pump(1)
check(last.free == 1, "freed slot seen after bag event")
S.printed = {} buffOn = false ev("UNIT_AURA", "player") pump(1)
check(last.buff == false, "buff loss redraws")
check(chat("Weight of Duty lost"), "buff loss is announced")

reads = 0 buffOn = true ev("UNIT_AURA", "player") pump(1)
check(last.buff == true and reads == 0, "buff gain redraws without reading bags")

DB.autoRefill = true buffOn = false ev("UNIT_AURA", "player") pump(3)
check(S.bag(0).slots[3] ~= nil, "auto-refill fills after buff loss")

-- a failed auto run retries by itself, with no further events
buffOn = true ev("UNIT_AURA", "player") pump(1)
S.bag(0).slots[4] = nil ev("BAG_UPDATE_DELAYED") pump(1)
local sp = C_Container.SplitContainerItem
C_Container.SplitContainerItem = function() end
buffOn = false ev("UNIT_AURA", "player") pump(2)
check(S.bag(0).slots[4] == nil and chat("refused"), "auto run failed as set up")
C_Container.SplitContainerItem = sp
pump(14)
check(S.bag(0).slots[4] ~= nil, "auto-refill retries by itself after a failure")

DB.autoRefill = false wearing = false ev("PLAYER_EQUIPMENT_CHANGED") pump(1)
redraws, reads = 0, 0
for _ = 1, 100 do ev("UNIT_AURA", "player") ev("GET_ITEM_INFO_RECEIVED") pump(0.05) end
check(redraws == 0 and reads == 0, "Warplate off: nothing runs")
wearing, buffOn = true, true ev("PLAYER_EQUIPMENT_CHANGED") pump(1)
check(last.wearing and last.buff, "Warplate back on is picked up")
S.bag(0).slots[2] = nil ns.Fill() pump(2)
check(S.bag(0).slots[2] ~= nil, "clicking Fill looks at the bags again without an event")
T.done()
