-- Simulated WoW bags, cursor, timers and buff, with MayFill.lua loaded on top.
-- defer: the server applies a move only after a delay (the game does either).
local DEFER = ...
local unpack = unpack or table.unpack
local now, timers, frames = 1000, {}, {}
local S = { printed = {}, combat = false }
local LAG = 0.15 -- server confirm delay

-- bag -> { type, size, slots[slot] = {id,count,locked} }
local bags
local cursor
local pendingUnlock = {}
local MAX = { [100] = 20, [200] = 200, [300] = 20 }
local FAMILY = { [100] = 0, [200] = 1, [300] = 0 }

local function reset(layout)
  bags = layout
  cursor = nil
  pendingUnlock = {}
end

local function lockFor(b, s)
  bags[b].slots[s].locked = true
  pendingUnlock[#pendingUnlock + 1] = { t = now + LAG, b = b, s = s }
end

_G.NUM_BAG_SLOTS = 4
_G.SlashCmdList = {}
local function band(a, b)
  local r, p = 0, 1
  while a > 0 and b > 0 do
    if a % 2 == 1 and b % 2 == 1 then r = r + p end
    a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
  end
  return r
end
_G.bit = { band = band }
_G.print = function(...) local t = {} for i = 1, select("#", ...) do t[#t+1] = tostring(select(i, ...)) end S.printed[#S.printed + 1] = table.concat(t, " ") end
_G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
_G.strjoin = function(sep, ...) return table.concat({...}, sep) end
_G.tostringall = function(...) local t = {} for i = 1, select("#", ...) do t[i] = tostring(select(i, ...)) end return unpack(t) end
_G.GetTime = function() return now end
_G.InCombatLockdown = function() return S.combat end
_G.INVSLOT_CHEST = 5
_G.GetInventoryItemID = function() return 278452 end
_G.C_Timer = { After = function(d, fn) timers[#timers + 1] = { t = now + d, fn = fn } end }
_G.CreateFrame = function()
  local f = { scripts = {}, shown = true }
  function f:SetScript(k, fn) self.scripts[k] = fn end
  function f:Show() self.shown = true end
  function f:Hide() self.shown = false end
  function f:RegisterEvent() end
  frames[#frames + 1] = f
  return f
end
_G.GetCursorInfo = function() if cursor then return "item", cursor.id end end
_G.ClearCursor = function()
  if cursor then
    local sl = bags[cursor.b].slots[cursor.s]
    if sl then sl.locked = false end
    if cursor.whole then bags[cursor.b].slots[cursor.s] = cursor.saved end
    cursor = nil
  end
end
local free = function(b)
  local bag = bags[b]; if not bag then return 0, 0 end
  local n = 0
  for s = 1, bag.size do if not bag.slots[s] then n = n + 1 end end
  return n, bag.type
end
_G.C_Container = {
  GetContainerNumSlots = function(b) return bags[b] and bags[b].size or 0 end,
  GetContainerNumFreeSlots = free,
  GetContainerItemInfo = function(b, s)
    local sl = bags[b] and bags[b].slots[s]
    if not sl then return nil end
    return { itemID = sl.id, stackCount = sl.count, isLocked = sl.locked }
  end,
  SplitContainerItem = function(b, s, n)
    local sl = bags[b].slots[s]
    if cursor or not sl or sl.locked or n >= sl.count then return end
    cursor = { b = b, s = s, id = sl.id, count = n }
    sl.locked = true
  end,
  PickupContainerItem = function(b, s)
    local sl = bags[b].slots[s]
    if not cursor then
      if not sl or sl.locked then return end
      cursor = { b = b, s = s, id = sl.id, count = sl.count, whole = true, saved = sl }
      sl.locked = true
      return
    end
    -- place
    if DEFER then
      local c = cursor
      cursor = nil
      if sl and (sl.id ~= c.id or sl.locked) then cursor = c return end
      if not sl and bags[b].type ~= 0 and band(bags[b].type, FAMILY[c.id]) == 0 then cursor = c return end
      bags[c.b].slots[c.s].locked = true
      if sl then sl.locked = true end
      timers[#timers + 1] = { t = now + LAG, fn = function()
        local src = bags[c.b].slots[c.s]
        if c.whole then bags[c.b].slots[c.s] = nil else src.count = src.count - c.count; src.locked = false end
        local d = bags[b].slots[s]
        if d then d.count = d.count + c.count; d.locked = false else bags[b].slots[s] = { id = c.id, count = c.count } end
      end }
      return
    end
    if not sl then
      if bags[b].type ~= 0 and band(bags[b].type, FAMILY[cursor.id]) == 0 then return end
      bags[b].slots[s] = { id = cursor.id, count = cursor.count }
    elseif sl.id == cursor.id and sl.count + cursor.count <= MAX[sl.id] and not sl.locked then
      sl.count = sl.count + cursor.count
    else
      return -- refused, stays on cursor
    end
    local src = bags[cursor.b].slots[cursor.s]
    if cursor.whole then bags[cursor.b].slots[cursor.s] = nil
    else src.count = src.count - cursor.count; lockFor(cursor.b, cursor.s) end
    lockFor(b, s)
    cursor = nil
  end,
}
_G.C_Item = {
  GetItemMaxStackSizeByID = function(id) return MAX[id] end,
  GetItemFamily = function(id) return FAMILY[id] end,
  GetItemNameByID = function(id) return "Item" .. id end,
  GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, 0 end,
  GetItemIconByID = function() return 1 end,
}
_G.C_UnitAuras = { GetPlayerAuraBySpellID = function(id)
  for b = 0, 4 do if bags[b] and free(b) > 0 then return nil end end
  return { spellId = id }
end }

local ns = {}
assert(loadfile("MayFill.lua"))("MayFill", ns)
local f = frames[#frames] -- event frame
local driver = frames[1]
f.scripts.OnEvent(f, "ADDON_LOADED", "MayFill")

local function pump(sec)
  local stop = now + sec
  while now < stop do
    now = now + 0.05
    for i = #pendingUnlock, 1, -1 do
      local u = pendingUnlock[i]
      if u.t <= now then
        local sl = bags[u.b].slots[u.s]; if sl then sl.locked = false end
        table.remove(pendingUnlock, i)
      end
    end
    for i = #timers, 1, -1 do
      local t = timers[i]
      if t.t <= now then table.remove(timers, i); t.fn() end
    end
    if driver.shown and driver.scripts.OnUpdate then driver.scripts.OnUpdate(driver, 0.05) end
  end
end

S.ns, S.reset, S.pump = ns, reset, pump
function S.bag(b) return bags[b] end
function S.setCursor(c) cursor = c end
function S.event(e, ...) f.scripts.OnEvent(f, e, ...) end
function S.said(text)
  for _, l in ipairs(S.printed) do if l:find(text, 1, true) then return true end end
  return false
end
return S
