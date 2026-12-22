-- Filling and restacking, with moves applied at once and with a server delay.
local T = dofile("tests/check.lua")
local function run(defer)
local S = assert(loadfile("tests/bagsim.lua"))(defer)
local ns, reset, pump = S.ns, S.reset, S.pump
local CDB = ns.CDB()
local function check(ok, what) T.check(ok, what .. (defer and " (delayed)" or "")) end

-- 1. Fill general bags from one item; a quiver stays empty.
reset({
  [0] = { type = 0, size = 4, slots = { [1] = { id = 100, count = 20 }, [2] = { id = 300, count = 3 } } },
  [1] = { type = 0, size = 3, slots = {} },
  [2] = { type = 1, size = 2, slots = {} }, -- quiver
})
CDB.items = { 100 }
ns.Fill()
pump(5)
local s = ns.Summary()
check(s.fillable == 0, "no fillable general slot left")
check(s.special == 2, "quiver's 2 slots reported as special")
check(S.bag(0).slots[1].count == 20 - 5, "source stack went from 20 to 15")
pump(2)

-- 2. Restack merges back.
ns.Restack()
pump(5)
local n = 0
for b = 0, 4 do if S.bag(b) then for _, sl in pairs(S.bag(b).slots) do if sl.id == 100 then n = n + 1 end end end end
check(n == 1, "item 100 back to one stack")

-- 3. Mixed list, first item runs out, arrows fill the quiver.
reset({
  [0] = { type = 0, size = 4, slots = { [1] = { id = 100, count = 3 }, [2] = { id = 300, count = 20 } } },
  [1] = { type = 0, size = 3, slots = {} },
  [2] = { type = 1, size = 3, slots = { [1] = { id = 200, count = 100 } } },
})
CDB.items = { 100, 300, 200 }
ns.Fill()
pump(8)
s = ns.Summary()
check(s.free == 0, "every slot filled")
check(ns.HasBuff() == true, "buff active")
check(S.bag(0).slots[1].count == 1, "item 100 split down to 1")

-- 4. Not enough items.
reset({
  [0] = { type = 0, size = 6, slots = { [1] = { id = 100, count = 3 } } },
})
CDB.items = { 100 }
ns.Fill()
pump(5)
check(ns.Summary().free == 3, "3 slots stay free")

-- 5. useAny fallback, no list.
reset({
  [0] = { type = 0, size = 4, slots = { [1] = { id = 300, count = 5 } } },
})
CDB.items = {}
CDB.useAny = true
ns.Fill()
pump(5)
check(ns.Summary().free == 0, "filled from any item")

-- 6. Restack where stacks would overflow (20 max): 15 + 10 + 1.
reset({
  [0] = { type = 0, size = 4, slots = { [1] = { id = 100, count = 15 }, [2] = { id = 100, count = 10 }, [3] = { id = 100, count = 1 } } },
})
CDB.items = { 100 }
CDB.useAny = false
ns.Restack()
pump(5)
local counts = {}
for _, sl in pairs(S.bag(0).slots) do counts[#counts + 1] = sl.count end
table.sort(counts)
check(#counts == 2 and counts[1] == 6 and counts[2] == 20, "ends as 20 + 6")


-- 7. Abort: combat mid-run.
reset({ [0] = { type = 0, size = 6, slots = { [1] = { id = 100, count = 20 } } } })
CDB.items = { 100 }
ns.Fill()
pump(0.3)
S.combat = true
pump(1)
check(not ns.Running(), "stopped in combat")
check(GetCursorInfo() == nil, "cursor empty after abort")
S.combat = false

-- 8. Abort: something on the cursor before a move.
reset({ [0] = { type = 0, size = 6, slots = { [1] = { id = 100, count = 20 }, [2] = { id = 300, count = 5 } } } })
ns.Fill()
pump(0.3)
S.setCursor({ b = 0, s = 2, id = 300, count = 5, whole = true, saved = S.bag(0).slots[2] })
pump(1)
check(not ns.Running(), "stopped when cursor was used")
end
run(false)
run(true)
T.done()
