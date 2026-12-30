-- Make room and Master loot mode: boss dies, make room, loot, fill again.
local T = dofile("tests/check.lua")
local function suite(defer)
local S = assert(loadfile("tests/bagsim.lua"))(defer)
local ns, pump, ev = S.ns, S.pump, S.event
local DB, CDB = ns.DB(), ns.CDB()
local function check(ok, what) T.check(ok, what .. (defer and " (delayed)" or "")) end

-- A raid with master loot; ml is the raid member who is the master looter.
local ml, dead, inRaid, method, party = 3, false, true, 2, nil
Enum = { LootMethod = { Masterlooter = 2, Group = 3 } }
IsInGroup = function() return true end
IsInRaid = function() return inRaid end
UnitIsUnit = function(a, b) return a == "raid3" and b == "player" end
UnitIsDeadOrGhost = function() return dead end
C_PartyInfo = { GetLootMethod = function() return method, party, ml end }

local function free(b)
  local n = 0
  for s = 1, S.bag(b).size do if not S.bag(b).slots[s] then n = n + 1 end end
  return n
end
local function total(id)
  local n = 0
  for b = 0, 4 do if S.bag(b) then for _, sl in pairs(S.bag(b).slots) do if sl.id == id then n = n + sl.count end end end end
  return n
end
-- 12 slots, full: a stack of 8, ten singles, one other item.
local function full()
  local slots = { { id = 100, count = 8 }, { id = 300, count = 20 } }
  for i = 3, 12 do slots[i] = { id = 100, count = 1 } end
  S.reset({ [0] = { type = 0, size = 12, slots = slots } })
  CDB.items, CDB.useAny = { 100 }, false
  S.printed, S.combat, dead = {}, false, false
end
local function kill(success) ev("ENCOUNTER_END", 1, "Boss", 9, 40, success or 1) end
local function clean() ev("LOOT_CLOSED") pump(200) end -- ends whatever round is left

-- 1. The button.
full()
ns.MakeRoom() pump(5)
check(free(0) == 5 and total(100) == 18, "Make room frees 5 slots and loses nothing")
DB.autoRefill = true
ev("BAG_UPDATE_DELAYED") pump(200)
check(free(0) == 5, "they stay free until Fill, even with Auto on")
DB.autoRefill = false
ns.Fill() pump(5)
check(free(0) == 0 and not ns.AutoPaused(), "Fill fills them again")
ns.SetRoomSlots(2) ns.MakeRoom() pump(5)
check(free(0) == 2, "frees the number of slots you set")
ns.SetRoomSlots(0) check(DB.roomSlots == 1, "at least 1 slot")
ns.SetRoomSlots(99) check(DB.roomSlots == 20, "at most 20 slots")
ns.SetRoomSlots(5)

-- 2. Empty slots in a quiver are no room for loot.
full()
S.bag(0).slots[12] = nil
S.reset({ [0] = S.bag(0), [1] = { type = 1, size = 6, slots = {} } })
ns.MakeRoom() pump(5)
check(free(0) == 5, "free quiver slots don't count as room")

-- 3. Not enough to merge.
S.reset({ [0] = { type = 0, size = 3, slots = { { id = 100, count = 19 }, { id = 100, count = 19 }, { id = 100, count = 1 } } } })
S.printed = {}
ns.MakeRoom() pump(5)
check(free(0) == 1 and total(100) == 39 and S.said("only 1 free slot"), "says so when it can't free enough")
S.reset({ [0] = { type = 0, size = 2, slots = { { id = 100, count = 15 }, { id = 100, count = 10 } } } })
ns.MakeRoom() pump(5)
check(S.bag(0).slots[1].count == 15 and S.bag(0).slots[2].count == 10, "leaves stacks alone when merging frees nothing")
S.reset({ [0] = { type = 0, size = 4, slots = { { id = 100, count = 16 }, { id = 100, count = 16 }, { id = 100, count = 7 }, { id = 100, count = 20 } } } })
ns.MakeRoom() pump(5)
check(free(0) == 1 and total(100) == 59, "spreads a stack over two others when it has to")
ns.Fill() pump(5)

-- 4. The mode is off, a wipe, someone else is master looter.
full() kill() pump(5)
check(free(0) == 0, "mode off: a kill does nothing")
ns.SetLootMode(true)
kill(0) pump(5)
check(free(0) == 0, "a wipe does nothing")
ml = 5 kill() pump(5)
check(free(0) == 0, "not the master looter: nothing")
ml = 3 method = 3 kill() pump(5)
check(free(0) == 0, "group loot: nothing")
method = 2
inRaid, party, ml = false, 0, nil
check(ns.IsMasterLooter() == true, "master looter in a party")
party = 1 check(ns.IsMasterLooter() == false, "a party member is master looter")
inRaid, party, ml = true, nil, 3

-- 5. A whole round, with Auto off: the refill comes all the same.
full()
S.combat = true
kill() pump(3)
check(free(0) == 0, "still in combat: waits")
S.combat = false ev("PLAYER_REGEN_ENABLED") pump(4)
check(free(0) == 5 and ns.LootReady(), "combat over: 5 slots free, ready to loot")
ev("LOOT_OPENED")
S.bag(0).slots[12] = S.bag(0).slots[12] or { id = 300, count = 20 }
pump(200)
check(ns.LootReady() and free(0) >= 4, "no refill while the loot window is open")
ev("LOOT_CLOSED") pump(15)
check(free(0) >= 4, "still free 15 seconds after closing it")
ev("LOOT_OPENED") pump(3) ev("LOOT_CLOSED") pump(15)
check(free(0) >= 4, "opening the corpse again restarts the wait")
pump(12)
check(free(0) == 0 and not ns.LootReady() and not ns.AutoPaused(), "filled again 20 seconds after looting")
pump(200)
check(free(0) == 0, "and that's the end of the round")

-- 6. The wait runs out in combat.
full() kill() pump(4)
ev("LOOT_OPENED") ev("LOOT_CLOSED") pump(5)
S.combat = true ev("PLAYER_REGEN_DISABLED") pump(60)
check(free(0) == 5, "no refill in combat")
S.combat = false ev("PLAYER_REGEN_ENABLED") pump(5)
check(free(0) == 0, "refills when combat ends")

-- 7. Combat interrupts making room, then the refill.
full() kill() pump(0.3)
S.combat = true ev("PLAYER_REGEN_DISABLED") pump(3)
check(free(0) < 5, "making room was interrupted as set up")
S.combat = false ev("PLAYER_REGEN_ENABLED") pump(4)
check(free(0) == 5 and ns.LootReady(), "makes the rest of the room after combat")
ev("LOOT_OPENED") ev("LOOT_CLOSED") pump(20.3)
S.combat = true ev("PLAYER_REGEN_DISABLED") pump(3)
check(free(0) > 0, "refill was interrupted as set up")
S.combat = false ev("PLAYER_REGEN_ENABLED") pump(5)
check(free(0) == 0, "finishes the refill after combat")

-- 7b. A loot window opened after an interrupted or failed refill.
full() kill() pump(4)
ev("LOOT_OPENED") ev("LOOT_CLOSED") pump(20.3)
S.combat = true ev("PLAYER_REGEN_DISABLED") pump(1)
ev("LOOT_OPENED") S.combat = false ev("PLAYER_REGEN_ENABLED") pump(1) ev("LOOT_CLOSED") pump(26)
check(free(0) == 0, "refill stopped by combat, then another corpse: still refills")
full() kill() pump(4)
local split = C_Container.SplitContainerItem
C_Container.SplitContainerItem = function() end
ev("LOOT_OPENED") ev("LOOT_CLOSED") pump(21)
check(free(0) == 5 and S.said("refused"), "refill failed as set up")
C_Container.SplitContainerItem = split
ev("LOOT_OPENED") pump(8) ev("LOOT_CLOSED") pump(26)
check(free(0) == 0, "failed refill, then another corpse: still refills")

-- 8. Opened again while filling: room again.
full() kill() pump(4)
ev("LOOT_OPENED") ev("LOOT_CLOSED") pump(20.3)
check(ns.Running() == "fill", "filling as set up")
ev("LOOT_OPENED") pump(4)
check(free(0) == 5 and total(100) == 18, "corpse opened during the refill: makes room again")
ev("LOOT_CLOSED") pump(26)
check(free(0) == 0, "and fills again after it")

-- 9. The corpse is never opened.
full() kill() pump(170)
check(free(0) == 5, "waits for you to loot")
pump(20)
check(free(0) == 0, "fills again after 3 minutes without a loot window")

-- 10. A kill while an automatic refill is running.
full()
for s = 5, 12 do S.bag(0).slots[s] = nil end
S.bag(0).slots[1].count = 16
ns.Fill(true) pump(0.3)
kill() pump(4)
check(free(0) >= 5 and not ns.Running() and total(100) == 18, "takes over from a running refill")
clean()

-- 11. Dead when the boss dies: once you are alive.
full() dead = true kill() pump(3)
check(free(0) == 0, "dead: waits")
dead = false ev("PLAYER_ALIVE") pump(4)
check(free(0) == 5, "alive again: makes room")
clean()

-- 12. Your own choices win.
full() ns.MakeRoom() pump(4) kill() pump(4)
ev("LOOT_OPENED") ev("LOOT_CLOSED") pump(200)
check(free(0) == 5, "you made room yourself: stays free until you click Fill")
ns.Fill() pump(5)
kill() pump(4) ns.Fill() pump(5)
check(free(0) == 0 and not ns.LootReady(), "clicking Fill ends the round early")
kill() pump(0.3) S.combat = true ev("PLAYER_REGEN_DISABLED") ev("ENCOUNTER_START")
ns.SetLootMode(false) S.combat = false ev("PLAYER_REGEN_ENABLED") pump(5)
check(not ns.Running(), "switched off: nothing new starts")
end
suite(false)
suite(true)
T.done()
