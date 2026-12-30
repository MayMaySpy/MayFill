-- MayFill: fills your empty bag slots by splitting stacks, so Warplate of
-- Burden keeps its buff (the server only gives it while every slot is used).
--
-- /fill            open the window
-- /fill go         fill your bags now
-- /fill restack    merge the split stacks back together
-- /fill room       merge just enough split stacks to free a few slots
-- /fill loot       switch Master loot mode on or off
-- /fill stop       stop a fill or restack that is running
-- /fill auto       switch automatic refill on or off
-- /fill reset      move the quick bar back to the middle of the screen
-- /fill status     print what the addon sees
-- /fill debug      print each move in chat
--
-- How a fill works: one move at a time, split 1 item off a stack you chose
-- and drop it into an empty slot, then wait until the server has confirmed
-- the move (the slots unlock) before the next one. Never in combat.
--
-- Master loot mode: items you assign to yourself go straight into your bags,
-- and loot addons assign them the moment the corpse opens. So the room is made
-- before that, when a boss dies, and filled again once you have looted.

local ADDON, ns = ...
local TAG = "|cff45a0ffMayFill:|r "
ns.TAG = TAG

local WARPLATE = 278452       -- Warplate of Burden (chest)
local BUFF = 1307762          -- Weight of Duty: the buff, up while your bags are full
local BUFF_NAME = "Weight of Duty"
local MAX_ITEMS = 8           -- items in the split list
local STEP_TIMEOUT = 3        -- seconds to wait for one move before giving up
local BUFF_WAIT = 30          -- the server takes a while to give the buff once bags are full
local AUTO_RETRY = 10         -- seconds before auto-refill tries again after a failed run
local LOOT_REFILL = 20        -- seconds after the loot window closes before bags are filled again
local LOOT_UNOPENED = 180     -- ... or after making room, when no loot window was opened at all
local LOOT_TRIES = 3          -- attempts at making room or refilling when a move goes wrong
local MAX_ROOM = 20           -- most slots "Make room" can be set to
local TICK = 0.05             -- seconds between looks while a fill runs
ns.WARPLATE, ns.BUFF, ns.MAX_ITEMS = WARPLATE, BUFF, MAX_ITEMS

local DEFAULTS = {
  pill = true,              -- show the status icon
  pillOnlyWarplate = true,  -- ... only while wearing the Warplate
  pillLocked = false,
  chat = true,              -- chat lines: fill results, buff lost
  autoRefill = false,       -- refill on its own when the buff drops
  lootMode = false,         -- master looter: make room after a boss kill, refill after looting
  roomSlots = 5,            -- how many slots "Make room" frees
  debug = false,
}
local CHAR_DEFAULTS = {
  items = {},     -- itemIDs to split, in order
  useAny = false, -- then any other stackable item
  touched = {},   -- [itemID] = true for items MayFill has split (for Restack)
}

local DB, CDB
ns.DB = function() return DB end
ns.CDB = function() return CDB end

local function say(msg) if not DB or DB.chat then print(TAG .. msg) end end
local function dbg(...)
  if DB and DB.debug then print(TAG .. "|cff999999" .. strjoin(" ", tostringall(...)) .. "|r") end
end
ns.say = say

---------------------------------------------------------------------------
-- Game API (C_Container / C_Item on newer clients, globals on older ones)
---------------------------------------------------------------------------

local C = C_Container
local LAST_BAG = type(NUM_BAG_SLOTS) == "number" and NUM_BAG_SLOTS or 4

local function numSlots(bag)
  local f = (C and C.GetContainerNumSlots) or GetContainerNumSlots
  return f and f(bag) or 0
end

-- Free slots and the bag's type: 0 is a normal bag, anything else a special
-- bag (quiver, ammo pouch, soul bag, herb bag ...) that only takes some items.
local function bagFree(bag)
  local f = (C and C.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
  if not f then return 0, 0 end
  local free, bagType = f(bag)
  return free or 0, bagType or 0
end

-- What is in a slot: { id, count, locked } or nil when it is empty.
local function slotInfo(bag, slot)
  if C and C.GetContainerItemInfo then
    local i = C.GetContainerItemInfo(bag, slot)
    if not i then return nil end
    return { id = i.itemID, count = i.stackCount or 1, locked = i.isLocked }
  elseif GetContainerItemInfo then
    local tex, count, locked, _, _, _, _, _, _, id = GetContainerItemInfo(bag, slot)
    if not tex then return nil end
    return { id = id, count = count or 1, locked = locked }
  end
end

local function split(bag, slot, n)
  local f = (C and C.SplitContainerItem) or SplitContainerItem
  f(bag, slot, n)
end

local function pickup(bag, slot)
  local f = (C and C.PickupContainerItem) or PickupContainerItem
  f(bag, slot)
end

local function itemInfoInstant(id)
  local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if f then return f(id) end
end

local function itemFamily(id)
  local f = (C_Item and C_Item.GetItemFamily) or GetItemFamily
  return (f and f(id)) or 0
end

local itemPending = false -- item data was missing: redraw when it arrives

-- Stack size, or nil while the game has not loaded the item yet.
local function maxStack(id)
  if C_Item and C_Item.GetItemMaxStackSizeByID then
    local n = C_Item.GetItemMaxStackSizeByID(id)
    if n then return n end
  end
  local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local n = f and select(8, f(id))
  if not n then
    itemPending = true
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
  end
  return n
end
ns.MaxStack = maxStack

function ns.ItemName(id)
  local f = (C_Item and C_Item.GetItemNameByID) or nil
  local n = f and f(id)
  if not n then
    local g = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    n = g and g(id)
  end
  if not n then itemPending = true end
  return n or ("item " .. id)
end

function ns.ItemIcon(id)
  if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
  return select(5, itemInfoInstant(id)) or (GetItemIcon and GetItemIcon(id))
end

-- Whether an item can go into a bag of this type.
local function fits(id, bagType)
  if bagType == 0 then return true end
  return bit.band(bagType, itemFamily(id)) ~= 0
end

---------------------------------------------------------------------------
-- Warplate and its buff
---------------------------------------------------------------------------

function ns.Wearing()
  return GetInventoryItemID("player", INVSLOT_CHEST or 5) == WARPLATE
end

local function buffName()
  local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(BUFF)
  if not n and GetSpellInfo then n = GetSpellInfo(BUFF) end
  return n or BUFF_NAME
end

-- Each buff on the player: fn(name, spellId); stops when fn returns true.
local function eachBuff(fn)
  for i = 1, 40 do
    local name, spellId
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
      local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
      if not a then return end
      name, spellId = a.name, a.spellId
    elseif UnitBuff then
      local _
      name, _, _, _, _, _, _, _, _, spellId = UnitBuff("player", i)
      if not name then return end
    else
      return
    end
    if fn(name, spellId) then return end
  end
end

-- true / false, or nil when the game won't tell us. Matches the buff by
-- spell ID, or by name in case the server uses another ID.
function ns.HasBuff()
  if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, BUFF)
    if ok and issecretvalue and issecretvalue(aura) then return nil end
    if ok and aura then return true end
  end
  local want, found = buffName(), false
  -- One lookup where the game has it, instead of walking every buff.
  if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
    local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", want, "HELPFUL")
    if not ok or (issecretvalue and issecretvalue(aura)) then return nil end
    return aura ~= nil
  end
  local ok = pcall(eachBuff, function(name, spellId)
    if spellId == BUFF or name == want then found = true return true end
  end)
  if not ok then return nil end
  return found
end

---------------------------------------------------------------------------
-- Master looter
---------------------------------------------------------------------------

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end

-- true / false, or nil when the game won't tell us.
function ns.IsMasterLooter()
  if not IsInGroup or not IsInGroup() then return false end
  local PI = C_PartyInfo
  local method, partyID, raidID
  if PI and PI.GetLootMethod and Enum and Enum.LootMethod then
    method, partyID, raidID = PI.GetLootMethod()
    if secret(method) or secret(partyID) or secret(raidID) then return nil end
    if method ~= Enum.LootMethod.Masterlooter then return false end
  elseif GetLootMethod then
    method, partyID, raidID = GetLootMethod()
    if method ~= "master" then return false end
  else
    return nil
  end
  if IsInRaid() and raidID then
    local me = UnitIsUnit("raid" .. raidID, "player")
    if secret(me) then return nil end
    return me and true or false
  end
  return partyID == 0
end

---------------------------------------------------------------------------
-- Looking at the bags
---------------------------------------------------------------------------

-- The last look at the bags, for everything that only displays or counts.
-- Dropped when the bags change; fills and restacks always look again.
local bagCache

-- One look at the bags: the stacks of each item and every empty slot.
local function scan()
  local s = { empty = {}, byItem = {}, ids = {} }
  for bag = 0, LAST_BAG do
    local _, bagType = bagFree(bag)
    for slot = 1, numSlots(bag) do
      local info = slotInfo(bag, slot)
      if info and info.id then
        local list = s.byItem[info.id]
        if not list then
          list = {}
          s.byItem[info.id] = list
          s.ids[#s.ids + 1] = info.id
        end
        list[#list + 1] = { bag = bag, slot = slot, count = info.count, locked = info.locked }
      elseif not info then
        s.empty[#s.empty + 1] = { bag = bag, slot = slot, bagType = bagType }
      end
    end
  end
  bagCache = s
  return s
end

local function bags() return bagCache or scan() end

-- Items that could be split off: stacks of 2 or more, minus 1 per stack.
local function spareOf(stacks)
  local n = 0
  for _, p in ipairs(stacks or {}) do n = n + math.max((p.count or 1) - 1, 0) end
  return n
end

local function totalOf(stacks)
  local n = 0
  for _, p in ipairs(stacks or {}) do n = n + (p.count or 1) end
  return n
end

-- May "any stackable item" use this one? Not quest items, and not items
-- that do not stack.
local function anyOK(id)
  local classID = select(6, itemInfoInstant(id))
  if classID == 12 then return false end -- quest items
  local m = maxStack(id)
  return m ~= nil and m > 1
end

-- The items a fill uses, in order: your list, then (if switched on) every
-- other stackable item in the bags, most spare first.
local function sourceOrder(s)
  local order, seen = {}, {}
  for _, id in ipairs(CDB.items) do
    if not seen[id] then seen[id] = true; order[#order + 1] = id end
  end
  if CDB.useAny then
    local extra = {}
    for _, id in ipairs(s.ids) do
      if not seen[id] and spareOf(s.byItem[id]) > 0 and anyOK(id) then extra[#extra + 1] = id end
    end
    table.sort(extra, function(a, b) return spareOf(s.byItem[a]) > spareOf(s.byItem[b]) end)
    for _, id in ipairs(extra) do order[#order + 1] = id end
  end
  return order
end

-- Bags full, Warplate on, buff not there yet: for BUFF_WAIT seconds that is
-- just the server being slow, not a problem.
local fullSince
local function waitingForBuff(wearing, buff, free)
  if not (wearing and buff == false and free == 0) then
    fullSince = nil
    return false
  end
  if not fullSince then
    fullSince = GetTime()
    C_Timer.After(BUFF_WAIT + 0.1, function() ns.Changed() end) -- redraw when the wait is over
  end
  return GetTime() - fullSince < BUFF_WAIT
end

-- What the window and the quick bar show.
function ns.Summary()
  local s = bags()
  local order = sourceOrder(s)
  local fillable, special, spare = 0, 0, 0
  for _, e in ipairs(s.empty) do
    local ok = (#order == 0 and e.bagType == 0)
    for _, id in ipairs(order) do
      if fits(id, e.bagType) then ok = true break end
    end
    if ok then fillable = fillable + 1 else special = special + 1 end
  end
  local counts = {}
  for _, id in ipairs(order) do spare = spare + spareOf(s.byItem[id]) end
  for _, id in ipairs(CDB.items) do counts[id] = totalOf(s.byItem[id]) end
  local wearing, buff = ns.Wearing(), ns.HasBuff()
  return {
    free = #s.empty, fillable = fillable, special = special, spare = spare,
    canFill = math.min(fillable, spare), counts = counts, scan = s,
    wearing = wearing, buff = buff, hasSources = #order > 0,
    waiting = waitingForBuff(wearing, buff, #s.empty),
  }
end

-- Stackable items in the bags that are not in the list yet, most first
-- (for the window's "Add from bags" list).
function ns.BagStackables()
  local s, inList, out = bags(), {}, {}
  for _, id in ipairs(CDB.items) do inList[id] = true end
  for _, id in ipairs(s.ids) do
    local m = maxStack(id)
    if not inList[id] and m and m > 1 then
      out[#out + 1] = { id = id, count = totalOf(s.byItem[id]), spare = spareOf(s.byItem[id]) }
    end
  end
  table.sort(out, function(a, b) return a.count > b.count end)
  return out
end

---------------------------------------------------------------------------
-- The split list
---------------------------------------------------------------------------

-- Add an item (at position pos, default the end). Returns true when added.
function ns.AddItem(id, pos)
  if not id then return false end
  for _, have in ipairs(CDB.items) do
    if have == id then return false end
  end
  local m = maxStack(id)
  if m == 1 then
    print(TAG .. ns.ItemName(id) .. " doesn't stack, so it can't be split.")
    return false
  end
  if #CDB.items >= MAX_ITEMS then
    print(TAG .. "the list is full (" .. MAX_ITEMS .. " items). Remove one first.")
    return false
  end
  pos = math.min(pos or #CDB.items + 1, #CDB.items + 1)
  table.insert(CDB.items, pos, id)
  ns.Changed()
  return true
end

function ns.RemoveItem(i)
  if CDB.items[i] then table.remove(CDB.items, i) ns.Changed() end
end

function ns.MoveToFront(i)
  local id = CDB.items[i]
  if id and i > 1 then
    table.remove(CDB.items, i)
    table.insert(CDB.items, 1, id)
    ns.Changed()
  end
end

function ns.SetUseAny(v)
  CDB.useAny = v and true or false
  ns.Changed()
end

---------------------------------------------------------------------------
-- Fill and restack, one move at a time
---------------------------------------------------------------------------

local run            -- { mode, done, total, wait, since, auto }
local restackPause   -- after a Restack or Make room, auto-refill waits for your next Fill
local loot           -- Master loot mode, from boss kill to refill: { refill, moved, tries, ready, owed, due }
local lootRunEnded   -- set below: what Master loot mode does when its run ends
local lastAutoFail = 0
local driver = CreateFrame("Frame")
driver:Hide()

-- Free slots any item can go into (loot doesn't fit a quiver or soul bag).
local function normalFree(s)
  local n = 0
  for _, e in ipairs(s.empty) do if e.bagType == 0 then n = n + 1 end end
  return n
end

function ns.Running() return run and run.mode, run and run.done, run and run.total end

local function finish(reason)
  local r = run
  run = nil
  bagCache = nil
  driver:Hide()
  if GetCursorInfo() then ClearCursor() end
  dbg("finished", r.mode, reason, r.done .. " moves")
  if r.auto and reason ~= "done" then
    lastAutoFail = GetTime()
    C_Timer.After(AUTO_RETRY + 0.5, function() ns.RequestWatch() end)
  end

  if reason == "combat" then
    say("stopped: you entered combat. " .. r.done .. " moved so far.")
  elseif reason == "timeout" then
    say("stopped: a move didn't go through in time. Try again.")
  elseif reason == "cursor" then
    say("stopped: something was on your cursor.")
  elseif reason == "failed" then
    say("stopped: the game refused a move. Try again.")
  elseif reason == "user" then
    say("stopped.")
  elseif r.mode == "restack" then
    say(r.done > 0 and "restacked (" .. r.done .. " moves)." or "nothing to restack.")
  elseif r.mode == "room" then
    local free = normalFree(scan())
    if free < r.target then
      say("only " .. free .. " free slot(s): there are no more split stacks to merge.")
    else
      say(free .. " free slot(s), ready to loot." .. (r.loot and "" or " Click Fill when you're done."))
    end
  else
    local sum = ns.Summary()
    if sum.fillable > 0 then
      say("filled " .. r.done .. ", but ran out of items to split: " .. sum.fillable
        .. " slot(s) still free. Add another item in /fill.")
    elseif not r.auto or r.done > 0 then
      say("bags full (" .. r.done .. " filled)."
        .. ((ns.Wearing() and not ns.HasBuff() and sum.free == 0)
          and " Weight of Duty can take a few seconds to show." or ""))
    end
    -- Free slots in special bags: no buff for sure, say so now.
    local now = ns.Summary()
    if ns.Wearing() and now.special > 0 then
      say(now.special .. " free slot(s) are in special bags (quiver, ammo pouch, soul bag ...) "
        .. "and your items can't go there. Fill or swap those bags to get the buff.")
    elseif now.free == 0 then
      -- All full: the server gives the buff after a while. Only if it never
      -- comes is something off.
      C_Timer.After(BUFF_WAIT + 1, function()
        if run or not ns.Wearing() or ns.HasBuff() ~= false or ns.Summary().free > 0 then return end
        say("every bag slot is used but there's still no Weight of Duty buff. Type /fill status: "
          .. "it lists every container (keyring too) and any buff with a similar name.")
      end)
    end
  end
  if r.loot then lootRunEnded(r, reason) end
  ns.Changed()
end

-- Waiting for the last move: its slots are still locked, or the item has
-- not arrived in the empty slot yet.
local function busy(w)
  for _, p in ipairs(w.slots) do
    local i = slotInfo(p.bag, p.slot)
    if i and i.locked then return true end
  end
  if w.dst and not slotInfo(w.dst.bag, w.dst.slot) then return true end
  return false
end

local function moved(slots, dst)
  run.done = run.done + 1
  run.wait = { slots = slots, dst = dst }
  run.since = GetTime()
end

-- Split 1 off the biggest stack of the first item that has spare and an
-- empty slot it fits into. false when there is nothing left to do.
local function fillStep(s)
  for _, id in ipairs(sourceOrder(s)) do
    local src
    for _, p in ipairs(s.byItem[id] or {}) do
      if not p.locked and p.count >= 2 and (not src or p.count > src.count) then src = p end
    end
    if src then
      for _, e in ipairs(s.empty) do
        if fits(id, e.bagType) then
          split(src.bag, src.slot, 1)
          if not GetCursorInfo() then return "failed" end
          pickup(e.bag, e.slot)
          if GetCursorInfo() then return "failed" end
          CDB.touched[id] = true
          dbg("split 1", ns.ItemName(id), "from", src.bag .. ":" .. src.slot, "to", e.bag .. ":" .. e.slot)
          moved({ src, e }, e)
          return true
        end
      end
    end
  end
  return false
end

-- Merge the smallest part-stack of an item into its biggest part-stack.
-- Covers the items in your list and every item MayFill has split.
local function restackStep(s)
  local ids, seen = {}, {}
  for _, id in ipairs(CDB.items) do seen[id] = true; ids[#ids + 1] = id end
  for id in pairs(CDB.touched) do
    if not seen[id] then seen[id] = true; ids[#ids + 1] = id end
  end
  for _, id in ipairs(ids) do
    local m = maxStack(id)
    if m and m > 1 then
      local part = {}
      for _, p in ipairs(s.byItem[id] or {}) do
        if not p.locked and p.count < m then part[#part + 1] = p end
      end
      if #part >= 2 then
        table.sort(part, function(a, b) return a.count < b.count end)
        local src, dst = part[1], part[#part]
        local n = math.min(m - dst.count, src.count)
        if n == src.count then pickup(src.bag, src.slot) else split(src.bag, src.slot, n) end
        if not GetCursorInfo() then return "failed" end
        pickup(dst.bag, dst.slot)
        if GetCursorInfo() then return "failed" end
        dbg("moved", n, ns.ItemName(id), "from", src.bag .. ":" .. src.slot, "onto", dst.bag .. ":" .. dst.slot)
        moved({ src, dst })
        return true
      end
    end
  end
  return false
end

-- One move towards run.target free slots: empty the smallest stack that the
-- item's other stacks have room for. false when there is enough room, or
-- nothing left to merge.
local function roomStep(s)
  if normalFree(s) >= run.target then return false end
  local ids, seen = {}, {}
  for _, id in ipairs(CDB.items) do seen[id] = true; ids[#ids + 1] = id end
  for id in pairs(CDB.touched) do
    if not seen[id] then seen[id] = true; ids[#ids + 1] = id end
  end
  local src, dst, srcID, srcMax
  for _, id in ipairs(ids) do
    local m = maxStack(id)
    if m and m > 1 then
      local small, room = nil, 0
      for _, p in ipairs(s.byItem[id] or {}) do
        if not p.locked and p.count < m then
          room = room + m - p.count
          local _, bagType = bagFree(p.bag)
          if bagType == 0 and (not small or p.count < small.count) then small = p end
        end
      end
      -- Its own room doesn't count: the whole stack has to fit elsewhere.
      if small and room - (m - small.count) >= small.count and (not src or small.count < src.count) then
        src, srcID, srcMax, dst = small, id, m, nil
        for _, p in ipairs(s.byItem[id]) do
          if p ~= small and not p.locked and p.count < m then
            local fitsAll = m - p.count >= small.count
            local bestFits = dst and m - dst.count >= small.count
            if not dst or (fitsAll and not bestFits)
                or (fitsAll and p.count > dst.count) or (not bestFits and p.count < dst.count) then
              dst = p
            end
          end
        end
      end
    end
  end
  if not src then return false end
  local n = math.min(srcMax - dst.count, src.count)
  if n == src.count then pickup(src.bag, src.slot) else split(src.bag, src.slot, n) end
  if not GetCursorInfo() then return "failed" end
  pickup(dst.bag, dst.slot)
  if GetCursorInfo() then return "failed" end
  dbg("room: moved", n, ns.ItemName(srcID), "from", src.bag .. ":" .. src.slot, "onto", dst.bag .. ":" .. dst.slot)
  moved({ src, dst })
  return true
end

local function step()
  if not run then driver:Hide() return end
  if InCombatLockdown() then return finish("combat") end
  if run.wait then
    if busy(run.wait) then
      if GetTime() - run.since > STEP_TIMEOUT then finish("timeout") end
      return
    end
    run.wait = nil
    ns.Changed()
  end
  if GetCursorInfo() then return finish("cursor") end
  local s = scan()
  local r
  if run.mode == "fill" then r = fillStep(s)
  elseif run.mode == "room" then r = roomStep(s)
  else r = restackStep(s) end
  if r == "failed" then return finish("failed") end
  if not r then finish("done") end
end

local elapsed = 0
driver:SetScript("OnUpdate", function(_, dt)
  elapsed = elapsed + dt
  if elapsed < TICK then return end
  elapsed = 0
  step()
end)

local function start(mode, auto)
  if run then return end
  run = { mode = mode, done = 0, total = 0, auto = auto }
  if mode == "fill" then run.total = ns.Summary().canFill end
  if mode == "room" then run.target = DB.roomSlots end
  dbg("start", mode, auto and "(auto)" or "")
  elapsed = TICK -- first move right away
  driver:Show()
  ns.Changed()
end

-- Returns true when a fill started.
function ns.Fill(auto)
  if run then
    if not auto then ns.Stop() end
    return false
  end
  if InCombatLockdown() then
    if not auto then print(TAG .. "can't move items in combat.") end
    return false
  end
  if GetCursorInfo() then
    if not auto then print(TAG .. "put down the item on your cursor first.") end
    return false
  end
  bagCache = nil
  local sum = ns.Summary()
  if not sum.hasSources then
    if not auto then print(TAG .. "pick an item to split first: drag one onto the /fill window.") end
    return false
  end
  if sum.fillable == 0 then
    if not auto then
      if sum.special > 0 then
        print(TAG .. "the free slots are in special bags (quiver, soul bag ...) that your items don't fit.")
      else
        print(TAG .. "your bags are already full.")
      end
    end
    return false
  end
  if sum.spare == 0 then
    if not auto then print(TAG .. "nothing to split: your items need stacks of 2 or more.") end
    return false
  end
  if not auto then restackPause, loot = false, nil end
  start("fill", auto)
  return true
end

function ns.Restack()
  if run then ns.Stop() return end
  if InCombatLockdown() then print(TAG .. "can't move items in combat.") return end
  if GetCursorInfo() then print(TAG .. "put down the item on your cursor first.") return end
  restackPause, loot = true, nil
  start("restack")
end

-- Free DB.roomSlots slots and keep them free until the next Fill.
function ns.MakeRoom()
  if run then ns.Stop() return end
  if InCombatLockdown() then print(TAG .. "can't move items in combat.") return end
  if GetCursorInfo() then print(TAG .. "put down the item on your cursor first.") return end
  restackPause, loot = true, nil
  start("room")
end

function ns.SetRoomSlots(n)
  DB.roomSlots = math.max(1, math.min(MAX_ROOM, n))
  ns.Changed()
end

function ns.Stop()
  if run then finish("user") end
end

function ns.AutoPaused() return restackPause and true or false end

-- Switching Auto on also ends a pause from an earlier Restack.
function ns.SetAuto(v)
  DB.autoRefill = v and true or false
  if v then restackPause, loot = false, nil end
  print(TAG .. "refill automatically " .. (v and "on" or "off"))
  if ns.RequestWatch then ns.RequestWatch() end
  ns.Changed()
end

---------------------------------------------------------------------------
-- Master loot mode: boss dies -> make room -> you loot -> fill again
---------------------------------------------------------------------------

local bossDead = false -- a boss died while you were master looter: make room when possible
local lootOpen = false -- the loot window is open
local lootTimer = 0    -- only the newest refill countdown counts

-- Items can't be moved right now. The event that ends it tries again.
local function blocked()
  return InCombatLockdown() or (UnitIsDeadOrGhost ~= nil and UnitIsDeadOrGhost("player"))
end

local refillAfterLoot
local function refillIn(seconds)
  lootTimer = lootTimer + 1
  local mine = lootTimer
  C_Timer.After(seconds, function()
    if loot and mine == lootTimer then refillAfterLoot() end
  end)
end

function refillAfterLoot()
  if lootOpen then return end -- closing it starts the countdown again
  if blocked() then loot.due = true return end
  if run or GetCursorInfo() then refillIn(2) return end
  loot.due, loot.ready = false, false
  restackPause = false
  if ns.Fill(true) then run.loot = true else loot = nil end
  ns.Changed()
end

local function makeLootRoom()
  if blocked() then bossDead = true return end
  local last
  if run then
    if run.mode == "restack" then loot = nil return end -- your own Restack makes room already
    last, run = run.wait, nil -- a fill: take over, once its last move is through
  end
  restackPause = true
  loot.owed = false
  start("room")
  run.loot, run.wait, run.since = true, last, GetTime()
end

local function bossLoot()
  if not bossDead or blocked() then return end
  bossDead = false
  lootTimer = lootTimer + 1
  -- If you had paused refilling yourself, it stays paused after the loot.
  loot = loot or { refill = not restackPause }
  loot.tries, loot.ready, loot.due = 0, false, false
  makeLootRoom()
end

function lootRunEnded(r, reason)
  if not loot then return end
  local broke = reason == "timeout" or reason == "cursor" or reason == "failed"
  if broke then loot.tries = loot.tries + 1 end
  if r.mode == "fill" then
    if reason == "combat" then loot.due = true
    elseif broke and loot.tries < LOOT_TRIES then refillIn(5)
    else loot = nil end
    return
  end
  if r.done > 0 then loot.moved = true end
  if reason == "combat" then
    bossDead = true
  elseif broke and loot.tries < LOOT_TRIES then
    local this = loot
    C_Timer.After(1, function()
      if loot == this and not run then makeLootRoom() end
    end)
  elseif not loot.refill then
    loot = nil
  elseif loot.moved or (DB.autoRefill and ns.Wearing()) then
    loot.ready, loot.owed, loot.tries = true, true, 0 -- owed until a refill is through
    if not lootOpen then refillIn(LOOT_UNOPENED) end
  else -- nothing was moved, so there is nothing to put back
    loot, restackPause = nil, false
  end
end

local function lootEvent(event, ...)
  if event == "ENCOUNTER_START" then
    bossDead = false
  elseif event == "ENCOUNTER_END" then
    local success = select(5, ...)
    dbg("boss fight over, success:", success, "master looter:", ns.IsMasterLooter())
    if success == 1 and DB.lootMode and ns.IsMasterLooter() then
      bossDead = true
      bossLoot()
    end
  elseif event == "LOOT_OPENED" then
    lootOpen = true
    lootTimer = lootTimer + 1
    if loot then
      loot.due = false
      -- Opened again while the bags were being filled: make room once more.
      if run and run.loot and run.mode == "fill" then makeLootRoom() end
    end
  elseif event == "LOOT_CLOSED" then
    lootOpen = false
    if loot and loot.owed then refillIn(LOOT_REFILL) end
  end
end

-- Combat ended, or you are alive again.
local function lootUnblocked()
  if bossDead then bossLoot()
  elseif loot and loot.due and not blocked() then refillAfterLoot() end
end

function ns.LootReady() return loot ~= nil and loot.ready == true end

function ns.SetLootMode(v)
  DB.lootMode = v and true or false
  if not v then bossDead = false end
  print(TAG .. "Master loot mode " .. (v and "on: after a boss kill it frees " .. DB.roomSlots
    .. " slot(s) if you are the master looter" or "off"))
  ns.Changed()
end

-- Key bindings (Bindings.xml)
BINDING_HEADER_MAYFILL = "MayFill"
BINDING_NAME_MAYFILL_FILL = "Fill bags"
BINDING_NAME_MAYFILL_RESTACK = "Restack"
BINDING_NAME_MAYFILL_ROOM = "Make room"
function MayFill_Fill() ns.Fill() end
function MayFill_Restack() ns.Restack() end
function MayFill_Room() ns.MakeRoom() end

---------------------------------------------------------------------------
-- Watching the buff (chat line, auto-refill)
---------------------------------------------------------------------------

local hadBuff
local watchPending = false

local function watch()
  watchPending = false
  if not DB or run then return end
  local wearing, buff = ns.Wearing(), ns.HasBuff()
  if not wearing or buff == nil then hadBuff = nil return end

  if hadBuff and not buff and not restackPause then
    local sum = ns.Summary()
    if not DB.autoRefill and sum.canFill > 0 then
      say("Weight of Duty lost: " .. sum.free .. " free slot(s). Click the MayFill bar or /fill go to refill.")
    end
  end
  hadBuff = buff

  if DB.autoRefill and not buff and not restackPause and not InCombatLockdown()
      and GetTime() - lastAutoFail > AUTO_RETRY then
    local sum = ns.Summary()
    if sum.canFill > 0 then ns.Fill(true) end
  end
end

local function requestWatch()
  if watchPending then return end
  watchPending = true
  C_Timer.After(0.5, watch)
end
ns.RequestWatch = requestWatch

---------------------------------------------------------------------------
-- Change notifications (UI.lua and Baganator.lua listen)
---------------------------------------------------------------------------

local listeners = {}
function ns.OnChange(fn) listeners[#listeners + 1] = fn end

local changePending = false
local drawnBuff -- the buff state at the last redraw
function ns.Changed()
  if changePending then return end
  changePending = true
  C_Timer.After(0.1, function()
    changePending = false
    drawnBuff = ns.HasBuff()
    for _, fn in ipairs(listeners) do fn() end
  end)
end

-- Buffs change all the time in a fight. Only Weight of Duty matters here, so
-- look at that one and do nothing more unless it came or went.
local auraPending = false
local function auraChanged()
  if auraPending or not ns.Wearing() then return end
  auraPending = true
  C_Timer.After(0.2, function()
    auraPending = false
    if not ns.Wearing() then return end
    local buff = ns.HasBuff()
    if buff ~= hadBuff then requestWatch() end
    if buff ~= drawnBuff then ns.Changed() end
  end)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local function Merge(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      Merge(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
  return dst
end

local f = CreateFrame("Frame")
local function reg(event)
  if not pcall(f.RegisterEvent, f, event) then dbg("event not available on this client:", event) end
end
reg("ADDON_LOADED")
reg("PLAYER_LOGIN")
reg("BAG_UPDATE_DELAYED")
reg("UNIT_AURA")
reg("PLAYER_EQUIPMENT_CHANGED")
reg("PLAYER_REGEN_DISABLED")
reg("PLAYER_REGEN_ENABLED")
reg("GET_ITEM_INFO_RECEIVED")
reg("PLAYER_ALIVE")
reg("PLAYER_UNGHOST")
local LOOT_EVENTS = { ENCOUNTER_START = true, ENCOUNTER_END = true, LOOT_OPENED = true, LOOT_CLOSED = true }
for event in pairs(LOOT_EVENTS) do reg(event) end

f:SetScript("OnEvent", function(_, event, arg1, ...)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    MayFillDB = Merge(MayFillDB or {}, DEFAULTS)
    MayFillCharDB = Merge(MayFillCharDB or {}, CHAR_DEFAULTS)
    DB, CDB = MayFillDB, MayFillCharDB
    return
  end
  if not DB then return end

  if event == "PLAYER_LOGIN" then
    for _, name in ipairs({ "SetupUI", "SetupBaganator" }) do
      if ns[name] then
        local ok, err = pcall(ns[name])
        if not ok then print(TAG .. "|cffff5555error in " .. name .. ":|r " .. tostring(err)) end
      end
    end
    hadBuff = ns.Wearing() and ns.HasBuff() or nil
    ns.Changed()
  elseif LOOT_EVENTS[event] then
    lootEvent(event, arg1, ...)
  elseif event == "PLAYER_REGEN_DISABLED" then
    if run then finish("combat") end
    ns.Changed()
  elseif event == "UNIT_AURA" then
    if arg1 == "player" then auraChanged() end
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    if itemPending then
      itemPending = false
      ns.Changed()
    end
  else -- bags or equipment changed, or combat ended
    bagCache = nil
    if event == "PLAYER_EQUIPMENT_CHANGED" then fullSince = nil end
    if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
      lootUnblocked()
    end
    requestWatch()
    ns.Changed()
  end
end)

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------

SLASH_MAYFILL1 = "/fill"
SLASH_MAYFILL2 = "/mayfill"
SlashCmdList.MAYFILL = function(msg)
  if not DB then return end
  msg = strtrim(msg or ""):lower()
  if msg == "go" or msg == "fill" then
    ns.Fill()
  elseif msg == "restack" then
    ns.Restack()
  elseif msg == "room" then
    ns.MakeRoom()
  elseif msg == "loot" then
    ns.SetLootMode(not DB.lootMode)
  elseif msg == "stop" then
    ns.Stop()
  elseif msg == "reset" then
    if ns.ResetBar then ns.ResetBar() end
    print(TAG .. "quick bar moved back to the middle of the screen.")
  elseif msg == "auto" then
    ns.SetAuto(not DB.autoRefill)
  elseif msg == "debug" then
    DB.debug = not DB.debug
    print(TAG .. "debug " .. (DB.debug and "on - each move is printed in chat" or "off"))
  elseif msg == "status" then
    bagCache = nil
    local s = ns.Summary()
    print(TAG .. "Warplate " .. (s.wearing and "equipped" or "not equipped")
      .. ", buff " .. (s.buff == nil and "unknown" or s.buff and "active" or "missing")
      .. ", free " .. s.free .. " (fillable " .. s.fillable .. ", special bags " .. s.special .. ")"
      .. ", can split " .. s.spare)
    for i, id in ipairs(CDB.items) do
      print(TAG .. i .. ". " .. ns.ItemName(id) .. " x" .. (s.counts[id] or 0))
    end
    local ml = ns.IsMasterLooter()
    print(TAG .. "Master loot mode " .. (DB.lootMode and "on" or "off") .. " (" .. DB.roomSlots
      .. " slots), master looter: " .. (ml == nil and "can't be read" or ml and "you" or "not you"))
    if CDB.useAny then print(TAG .. "then any other stackable item") end
    -- Every container, so a slot the server counts but we skip shows up.
    for _, bag in ipairs({ 0, 1, 2, 3, 4, -2, 5 }) do
      local n = numSlots(bag)
      if n > 0 then
        local free, bagType = bagFree(bag)
        local name = bag == -2 and "keyring" or bag == 0 and "backpack" or ("bag " .. bag)
        print(TAG .. "  " .. name .. ": " .. n .. " slots, " .. free .. " free"
          .. (bagType ~= 0 and (", special (type " .. bagType .. ")") or "")
          .. ((bag < 0 or bag > LAST_BAG) and ", not filled by MayFill" or ""))
      end
    end
    local want, buffs = buffName(), {}
    pcall(eachBuff, function(name, spellId)
      local l = name and name:lower() or ""
      if spellId == BUFF or name == want or l:find("duty") or l:find("burden") or l:find("warplate") then
        buffs[#buffs + 1] = tostring(name) .. " (" .. tostring(spellId) .. ")"
      end
    end)
    print(TAG .. "  looking for buff '" .. want .. "' (" .. BUFF .. "): "
      .. (#buffs > 0 and table.concat(buffs, ", ") or "no buff with that name or ID"))
  elseif ns.ToggleWindow then
    ns.ToggleWindow()
  end
end
