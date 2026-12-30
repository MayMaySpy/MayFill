-- MayFill window (/fill) and the quick bar.
--
-- The quick bar shows the Warplate, how many slots are free and whether the
-- buff is up, with Make room, Restack, Loot and Auto buttons. Click the icon: fill.
-- Shift-click: restack. Right-click: window.
-- The window holds the list of items to split and the settings.

local _, ns = ...
local TAG = ns.TAG
local DB = function() return ns.DB() end
local CDB = function() return ns.CDB() end

local ACCENT = { 0.27, 0.63, 1.00 }
local GREEN = { 0.30, 0.85, 0.40 }
local ORANGE = { 1.00, 0.60, 0.15 }
local RED = { 0.95, 0.30, 0.30 }
local GREY = { 0.55, 0.57, 0.62 }
local LOOT_TIP = "When you are the master looter and a boss dies, free some slots as soon as combat ends. "
  .. "Wait for \"Ready to loot\" before you open the corpse. Your bags are filled again "
  .. "20 seconds after you close the loot window, or after 3 minutes if you don't open one."
local FALLBACK_ICON = "Interface\\Icons\\INV_Chest_Plate16"

local function label(parent, text, template)
  local fs = parent:CreateFontString(nil, "ARTWORK", template or "GameFontHighlightSmall")
  fs:SetText(text or "")
  fs:SetJustifyH("LEFT")
  return fs
end

local function button(parent, text, width)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(text)
  return b
end

local function color(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end
local function hex(c)
  local function b(v) return math.floor(v * 255 + 0.5) end
  return string.format("|cff%02x%02x%02x", b(c[1]), b(c[2]), b(c[3]))
end

-- The item on the cursor, if it is one.
local function cursorItem()
  local kind, id = GetCursorInfo()
  if kind == "item" then return id end
end

-- One sentence on where things stand, shared by the icon and the window.
local function statusText(s)
  local mode, done, total = ns.Running()
  if mode == "fill" then return hex(ACCENT) .. "Filling... " .. done .. " / " .. total .. "|r" end
  if mode == "restack" then return hex(ACCENT) .. "Restacking... " .. done .. "|r" end
  if mode == "room" then return hex(ACCENT) .. "Making room... " .. done .. "|r" end
  if ns.LootReady() then return hex(GREEN) .. "Ready to loot|r" end
  local buff
  if not s.wearing then buff = hex(GREY) .. "Warplate of Burden not equipped|r"
  elseif s.buff == nil then buff = hex(GREY) .. "Buff: can't be read|r"
  elseif s.buff then buff = hex(GREEN) .. "Weight of Duty active|r"
  elseif s.waiting then buff = hex(ACCENT) .. "Bags full, waiting for Weight of Duty...|r"
  else buff = hex(ORANGE) .. "Weight of Duty missing|r" end
  return buff
end

---------------------------------------------------------------------------
-- Quick bar: the Warplate icon (click to fill), what's going on, and
-- Make room / Restack / Loot / Auto buttons, without opening the window.
---------------------------------------------------------------------------

local bar

local function barState(s)
  local mode, done, total = ns.Running()
  if mode == "fill" then return ACCENT, "Filling " .. done .. "/" .. total, false end
  if mode == "restack" then return ACCENT, "Restacking", false end
  if mode == "room" then return ACCENT, "Making room...", false end
  if ns.LootReady() then return GREEN, "Ready to loot", false end
  if not s.wearing then return GREY, "No Warplate", false end
  if s.buff then return GREEN, "Buff active", false end
  if s.waiting then return ACCENT, "Waiting for buff", false end
  if s.canFill > 0 then return ORANGE, "Fill (" .. s.canFill .. ")", true end
  if s.free == 0 then return RED, "Full, no buff", false end
  return RED, s.free .. " free", false
end

local function barWanted()
  local d = DB()
  return d.pill and (not d.pillOnlyWarplate or ns.Wearing() or ns.Running() ~= nil)
end

local function refreshBar(s)
  if not bar then return end
  local d = DB()
  local c, text, pulse = barState(s)
  bar.edge:SetColorTexture(c[1], c[2], c[3], 1)
  bar.text:SetText(text)
  color(bar.text, c)
  local sub = s.free .. " free"
  if s.special > 0 then sub = sub .. ", " .. s.special .. " special" end
  if not s.hasSources then sub = "pick an item: /fill" end
  bar.sub:SetText(sub)
  bar.icon:SetDesaturated(not s.wearing)
  if pulse then
    if not bar.anim:IsPlaying() then bar.anim:Play() end
  else
    bar.anim:Stop()
    bar.edge:SetAlpha(1)
  end

  local mode = ns.Running()
  bar.restack:SetText(mode == "restack" and "Stop" or "Restack")
  bar.room:SetText(mode == "room" and "Stop" or "Make room")
  bar.loot:SetText(d.lootMode and hex(GREEN) .. "Loot: on|r" or hex(GREY) .. "Loot: off|r")
  if d.autoRefill and ns.AutoPaused() then
    bar.auto:SetText(hex(ORANGE) .. "Auto: paused|r")
  elseif d.autoRefill then
    bar.auto:SetText(hex(GREEN) .. "Auto: on|r")
  else
    bar.auto:SetText(hex(GREY) .. "Auto: off|r")
  end
  if GameTooltip:IsOwned(bar.button) then bar.button:showTooltip() end
end

local function saveBarPos()
  local point, _, relPoint, x, y = bar:GetPoint()
  DB().pillPos = { point, relPoint, x, y }
end

function ns.ResetBar()
  DB().pillPos = nil
  if bar then
    bar:ClearAllPoints()
    bar:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
  end
  DB().pill = true
  ns.Changed()
end

local function smallButton(parent, width)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 18)
  b:SetNormalFontObject("GameFontHighlightSmall")
  b:SetHighlightFontObject("GameFontHighlightSmall")
  return b
end

local function buildBar()
  bar = CreateFrame("Frame", "MayFillBar", UIParent)
  bar:SetSize(300, 44)
  bar:SetFrameStrata("HIGH")
  bar:SetClampedToScreen(true)
  bar:SetMovable(true)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  local pos = DB().pillPos
  if pos then bar:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else bar:SetPoint("CENTER", UIParent, "CENTER", 0, 120) end

  local border = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
  border:SetAllPoints()
  border:SetColorTexture(1, 1, 1, 0.12)
  local bg = bar:CreateTexture(nil, "BACKGROUND", nil, -7)
  bg:SetPoint("TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", -1, 1)
  bg:SetColorTexture(0.067, 0.071, 0.086, 0.92)

  local function startMove()
    if DB().pillLocked then return end
    bar.moving = true
    bar:StartMoving()
  end
  local function stopMove()
    if not bar.moving then return end
    bar:StopMovingOrSizing()
    saveBarPos()
    C_Timer.After(0, function() bar.moving = false end)
  end
  bar:SetScript("OnDragStart", startMove)
  bar:SetScript("OnDragStop", stopMove)

  -- The Warplate icon: the main button.
  local b = CreateFrame("Button", nil, bar)
  b:SetSize(34, 34)
  b:SetPoint("LEFT", 5, 0)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  bar.edge = b:CreateTexture(nil, "BACKGROUND")
  bar.edge:SetPoint("TOPLEFT", -2, 2)
  bar.edge:SetPoint("BOTTOMRIGHT", 2, -2)
  bar.icon = b:CreateTexture(nil, "ARTWORK")
  bar.icon:SetAllPoints()
  bar.icon:SetTexture(ns.ItemIcon(ns.WARPLATE) or FALLBACK_ICON)
  bar.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  bar.anim = bar.edge:CreateAnimationGroup()
  bar.anim:SetLooping("BOUNCE")
  local a = bar.anim:CreateAnimation("Alpha")
  a:SetFromAlpha(1)
  a:SetToAlpha(0.25)
  a:SetDuration(0.7)
  b:SetScript("OnDragStart", startMove)
  b:SetScript("OnDragStop", stopMove)
  b:SetScript("OnClick", function(_, btn)
    if bar.moving then return end
    if btn == "RightButton" then ns.ToggleWindow()
    elseif IsShiftKeyDown() then ns.Restack()
    else ns.Fill() end
  end)
  function b:showTooltip()
    local s = ns.Summary()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("MayFill")
    GameTooltip:AddLine(statusText(s))
    GameTooltip:AddLine(s.free .. " free slot(s), " .. s.canFill .. " can be filled", 1, 1, 1)
    if s.special > 0 then
      GameTooltip:AddLine(s.special .. " in special bags your items don't fit", RED[1], RED[2], RED[3])
    end
    if not s.hasSources then
      GameTooltip:AddLine("No item to split yet: right-click to pick one", ORANGE[1], ORANGE[2], ORANGE[3])
    elseif s.spare < s.fillable then
      GameTooltip:AddLine("Only " .. s.spare .. " item(s) to split", ORANGE[1], ORANGE[2], ORANGE[3])
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: fill bags (click again to stop)", 0.8, 0.8, 0.8)
    GameTooltip:AddLine("Shift-click: restack", 0.8, 0.8, 0.8)
    GameTooltip:AddLine("Right-click: open MayFill", 0.8, 0.8, 0.8)
    if not DB().pillLocked then GameTooltip:AddLine("Drag: move the bar", 0.8, 0.8, 0.8) end
    GameTooltip:Show()
  end
  b:SetScript("OnEnter", b.showTooltip)
  b:SetScript("OnLeave", GameTooltip_Hide)
  bar.button = b

  -- Status text
  bar.text = label(bar, "", "GameFontNormal")
  bar.text:SetPoint("TOPLEFT", b, "TOPRIGHT", 8, -2)
  bar.text:SetWidth(96)
  bar.text:SetWordWrap(false)
  bar.sub = label(bar, "")
  bar.sub:SetPoint("TOPLEFT", bar.text, "BOTTOMLEFT", 0, -3)
  bar.sub:SetWidth(96)
  bar.sub:SetWordWrap(false)
  color(bar.sub, GREY)

  -- Make room and Loot on the left, Restack and Auto on the right
  bar.restack = smallButton(bar, 68)
  bar.restack:SetPoint("TOPRIGHT", -5, -4)
  bar.restack:SetScript("OnClick", function() ns.Restack() end)
  bar.auto = smallButton(bar, 68)
  bar.auto:SetPoint("TOPRIGHT", bar.restack, "BOTTOMRIGHT", 0, -2)
  bar.auto:SetScript("OnClick", function() ns.SetAuto(not DB().autoRefill) end)
  bar.auto:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Refill automatically")
    GameTooltip:AddLine("When Weight of Duty drops and you have items to split, fill again on its "
      .. "own (out of combat). Pauses after a Restack or Make room until you fill again.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  bar.auto:SetScript("OnLeave", GameTooltip_Hide)
  bar.room = smallButton(bar, 76)
  bar.room:SetPoint("TOPRIGHT", bar.restack, "TOPLEFT", -2, 0)
  bar.room:SetScript("OnClick", function() ns.MakeRoom() end)
  bar.room:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Make room")
    GameTooltip:AddLine("Merge just enough split stacks to free " .. DB().roomSlots
      .. " slot(s) for loot. They stay free until you click Fill.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  bar.room:SetScript("OnLeave", GameTooltip_Hide)
  bar.loot = smallButton(bar, 76)
  bar.loot:SetPoint("TOPRIGHT", bar.room, "BOTTOMRIGHT", 0, -2)
  bar.loot:SetScript("OnClick", function() ns.SetLootMode(not DB().lootMode) end)
  bar.loot:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Master loot mode")
    GameTooltip:AddLine(LOOT_TIP, 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  bar.loot:SetScript("OnLeave", GameTooltip_Hide)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local win
local PAD, SLOT, GAP = 16, 38, 6
local W = PAD * 2 + ns.MAX_ITEMS * SLOT + (ns.MAX_ITEMS - 1) * GAP + 8
local PICK_ROWS = 10

local function itemTooltip(self, id, extra)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if GameTooltip.SetItemByID then GameTooltip:SetItemByID(id)
  else GameTooltip:SetHyperlink("item:" .. id) end
  for _, l in ipairs(extra or {}) do GameTooltip:AddLine(l, 0.8, 0.8, 0.8) end
  GameTooltip:Show()
end

local function refreshWindow(s)
  if not win or not win:IsShown() then return end
  local c = CDB()
  local d = DB()

  win.status:SetText(statusText(s))
  local line = s.free .. " free slot(s), " .. s.canFill .. " can be filled"
  if s.special > 0 then line = line .. hex(RED) .. "  (" .. s.special .. " in special bags)|r" end
  win.counts:SetText(line)

  for i, b in ipairs(win.slots) do
    local id = c.items[i]
    b.id = id
    if id then
      b.icon:SetTexture(ns.ItemIcon(id))
      b.icon:Show()
      local n = s.counts[id] or 0
      b.count:SetText(n)
      if n < 2 then b.icon:SetVertexColor(1, 0.4, 0.4) else b.icon:SetVertexColor(1, 1, 1) end
      b.plus:Hide()
    else
      b.icon:Hide()
      b.count:SetText("")
      b.plus:SetShown(i == #c.items + 1)
    end
  end

  win.any:SetChecked(c.useAny)
  local mode = ns.Running()
  win.fill:SetText(mode == "fill" and "Stop" or "Fill bags")
  win.restack:SetText(mode == "restack" and "Stop" or "Restack")
  win.room:SetText(mode == "room" and "Stop" or "Make room")
  win.fill:SetEnabled(mode == nil or mode == "fill")
  win.restack:SetEnabled(mode == nil or mode == "restack")
  win.room:SetEnabled(mode == nil or mode == "room")

  win.opt.pill:SetChecked(d.pill)
  win.opt.only:SetChecked(d.pillOnlyWarplate)
  win.opt.lock:SetChecked(d.pillLocked)
  win.opt.chat:SetChecked(d.chat)
  win.opt.auto:SetChecked(d.autoRefill)
  win.opt.loot:SetChecked(d.lootMode)
  win.slotCount:SetText(d.roomSlots)

  if win.picker:IsShown() then win.picker:refresh() end
end

local function buildPicker()
  -- A small list of stackable items in your bags, for adding without dragging.
  local p = CreateFrame("Frame", nil, win, "BasicFrameTemplateWithInset")
  p:SetSize(260, 40 + PICK_ROWS * 24)
  p:SetPoint("TOPLEFT", win, "TOPRIGHT", 2, 0)
  p:SetFrameStrata("DIALOG")
  p:Hide()
  local t = label(p, "Add from bags", "GameFontHighlight")
  t:SetPoint("TOP", p, "TOP", 0, -5)
  p.empty = label(p, "No stackable items in your bags.")
  p.empty:SetPoint("TOPLEFT", PAD - 4, -34)
  color(p.empty, GREY)
  p.rows = {}
  for i = 1, PICK_ROWS do
    local r = CreateFrame("Button", nil, p)
    r:SetSize(236, 22)
    r:SetPoint("TOPLEFT", PAD - 6, -30 - (i - 1) * 24)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 2, 0)
    r.name = label(r, "")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetPoint("RIGHT", -40, 0)
    r.name:SetWordWrap(false)
    r.count = label(r, "")
    r.count:SetPoint("RIGHT", -4, 0)
    r:SetScript("OnClick", function(self)
      if self.id then ns.AddItem(self.id) end
    end)
    r:SetScript("OnEnter", function(self)
      if self.id then itemTooltip(self, self.id, { "Click to add to the split list" }) end
    end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    p.rows[i] = r
  end
  function p:refresh()
    local list = ns.BagStackables()
    for i, r in ipairs(self.rows) do
      local e = list[i]
      r.id = e and e.id
      if e then
        r.icon:SetTexture(ns.ItemIcon(e.id))
        r.name:SetText(ns.ItemName(e.id))
        r.count:SetText("x" .. e.count)
        r:Show()
      else
        r:Hide()
      end
    end
    self.empty:SetShown(#list == 0)
  end
  p:SetScript("OnShow", p.refresh)
  return p
end

local function buildWindow()
  win = CreateFrame("Frame", "MayFillFrame", UIParent, "BasicFrameTemplateWithInset")
  win:SetSize(W, 562)
  win:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
  win:SetFrameStrata("DIALOG")
  win:SetToplevel(true)
  win:SetClampedToScreen(true)
  win:EnableMouse(true)
  win:SetMovable(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  tinsert(UISpecialFrames, "MayFillFrame") -- Esc closes it
  win:Hide()

  local title = label(win, "MayFill", "GameFontHighlight")
  title:SetPoint("TOP", win, "TOP", 0, -5)

  -- Status
  win.status = label(win, "", "GameFontNormal")
  win.status:SetPoint("TOPLEFT", PAD, -36)
  win.counts = label(win, "")
  win.counts:SetPoint("TOPLEFT", win.status, "BOTTOMLEFT", 0, -6)

  -- Split list
  local head = label(win, "Items to split, in order", "GameFontNormal")
  head:SetPoint("TOPLEFT", win.counts, "BOTTOMLEFT", 0, -18)
  local hint = label(win, "Drag an item from your bags onto a slot. Right-click removes it, "
    .. "Shift-click moves it to the front.")
  hint:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
  hint:SetPoint("RIGHT", win, "RIGHT", -PAD, 0)
  color(hint, GREY)

  win.slots = {}
  for i = 1, ns.MAX_ITEMS do
    local b = CreateFrame("Button", nil, win)
    b:SetSize(SLOT, SLOT)
    b:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", (i - 1) * (SLOT + GAP), -10)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.08)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.plus = label(b, "+", "GameFontNormalLarge")
    b.plus:SetPoint("CENTER")
    color(b.plus, GREY)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

    local function drop()
      local id = cursorItem()
      if not id then return false end
      ClearCursor() -- the item goes back to its bag slot
      if ns.MaxStack(id) == 1 then
        print(TAG .. ns.ItemName(id) .. " doesn't stack, so it can't be split.")
        return true
      end
      -- Dropped on a filled slot: the new item takes its place. On an empty
      -- slot: it goes to the end of the list.
      local c = CDB()
      for j, have in ipairs(c.items) do
        if have == id then table.remove(c.items, j) break end
      end
      if c.items[i] then c.items[i] = id
      elseif #c.items < ns.MAX_ITEMS then c.items[#c.items + 1] = id end
      ns.Changed()
      return true
    end
    b:SetScript("OnReceiveDrag", drop)
    b:SetScript("OnClick", function(self, btn)
      if drop() then return end
      if btn == "RightButton" then ns.RemoveItem(i)
      elseif IsShiftKeyDown() then ns.MoveToFront(i) end
    end)
    b:SetScript("OnEnter", function(self)
      if self.id then
        itemTooltip(self, self.id, { " ", "Right-click: remove", "Shift-click: move to the front" })
      else
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Drop an item here")
        GameTooltip:AddLine("Pick up a stackable item in your bags and click this slot.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    win.slots[i] = b
  end

  local add = button(win, "Add from bags...", 130)
  add:SetPoint("TOPLEFT", win.slots[1], "BOTTOMLEFT", 0, -12)
  add:SetScript("OnClick", function() win.picker:SetShown(not win.picker:IsShown()) end)

  win.any = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
  win.any:SetPoint("TOPLEFT", add, "BOTTOMLEFT", -4, -6)
  win.any:SetScript("OnClick", function(self) ns.SetUseAny(self:GetChecked()) end)
  local anyText = label(win, "When these run out, split any other stackable item", "GameFontHighlight")
  anyText:SetPoint("LEFT", win.any, "RIGHT", 2, 1)

  -- Actions
  win.fill = button(win, "Fill bags", 110)
  win.fill:SetPoint("TOPLEFT", win.any, "BOTTOMLEFT", 4, -12)
  win.fill:SetScript("OnClick", function() ns.Fill() end)
  win.restack = button(win, "Restack", 110)
  win.restack:SetPoint("LEFT", win.fill, "RIGHT", 8, 0)
  win.restack:SetScript("OnClick", function() ns.Restack() end)
  win.room = button(win, "Make room", 110)
  win.room:SetPoint("LEFT", win.restack, "RIGHT", 8, 0)
  win.room:SetScript("OnClick", function() ns.MakeRoom() end)
  local actHint = label(win, "Restack merges all split stacks, Make room only a few to loot.")
  actHint:SetPoint("TOPLEFT", win.fill, "BOTTOMLEFT", 0, -6)
  color(actHint, GREY)

  -- Settings
  local sHead = label(win, "Settings", "GameFontNormal")
  sHead:SetPoint("TOPLEFT", actHint, "BOTTOMLEFT", 0, -20)
  local line = win:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(1, 1, 1, 0.15)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", sHead, "BOTTOMLEFT", 0, -4)
  line:SetPoint("RIGHT", win, "RIGHT", -PAD, 0)

  win.opt = {}
  local prev = line
  local function check(key, text, tip, onClick)
    local cb = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", prev == line and -4 or 0, prev == line and -6 or 2)
    local l = label(win, text, "GameFontHighlight")
    l:SetPoint("LEFT", cb, "RIGHT", 2, 1)
    cb:SetScript("OnClick", function(self)
      onClick(self:GetChecked() and true or false)
      ns.Changed()
    end)
    cb:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(text)
      GameTooltip:AddLine(tip, 0.8, 0.8, 0.8, true)
      GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", GameTooltip_Hide)
    win.opt[key] = cb
    prev = cb
  end
  check("pill", "Show quick bar", "A small bar with the Warplate icon (click it to fill), free slots, "
    .. "buff state, and buttons for the rest. /fill reset brings it back to the middle.",
    function(v) DB().pill = v end)
  check("only", "Only while wearing Warplate of Burden", "Hide the quick bar when you don't wear it.",
    function(v) DB().pillOnlyWarplate = v end)
  check("lock", "Lock quick bar", "Stop the quick bar from being dragged.",
    function(v) DB().pillLocked = v end)
  check("chat", "Chat messages", "Fill results, and a line when Weight of Duty drops.",
    function(v) DB().chat = v end)
  check("auto", "Refill automatically (out of combat)",
    "When the buff drops and you have items to split, fill again on its own. "
    .. "Pauses after you Restack or Make room until you click Fill again.",
    function(v) ns.SetAuto(v) end)
  check("loot", "Master loot mode: make room after a boss kill", LOOT_TIP,
    function(v) ns.SetLootMode(v) end)

  local slotText = label(win, "Slots to free", "GameFontHighlight")
  slotText:SetPoint("TOPLEFT", win.opt.loot, "BOTTOMLEFT", 34, -4)
  local less = button(win, "-", 24)
  less:SetPoint("LEFT", slotText, "RIGHT", 10, 0)
  less:SetScript("OnClick", function() ns.SetRoomSlots(DB().roomSlots - 1) end)
  win.slotCount = label(win, "", "GameFontHighlight")
  win.slotCount:SetWidth(24)
  win.slotCount:SetJustifyH("CENTER")
  win.slotCount:SetPoint("LEFT", less, "RIGHT", 2, 0)
  local more = button(win, "+", 24)
  more:SetPoint("LEFT", win.slotCount, "RIGHT", 2, 0)
  more:SetScript("OnClick", function() ns.SetRoomSlots(DB().roomSlots + 1) end)

  win.picker = buildPicker()
  win:SetScript("OnShow", function() refreshWindow(ns.Summary()) end)
  win:SetScript("OnHide", function() win.picker:Hide() end)
end

function ns.ToggleWindow()
  if not win then buildWindow() end
  win:SetShown(not win:IsShown())
end

---------------------------------------------------------------------------
-- Options -> AddOns entry (opens the window)
---------------------------------------------------------------------------

local function registerOptions()
  local opt = CreateFrame("Frame")
  opt.name = "MayFill"
  local t = label(opt, "MayFill", "GameFontNormalLarge")
  t:SetPoint("TOPLEFT", PAD, -PAD)
  local d = label(opt, "Fills your empty bag slots by splitting stacks, so Warplate of Burden keeps its Weight of Duty buff. "
    .. "Settings are in their own window, also with /fill.")
  d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
  d:SetPoint("RIGHT", opt, "RIGHT", -PAD, 0)
  local b = button(opt, "Open MayFill", 160)
  b:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -14)
  b:SetScript("OnClick", function()
    if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
    if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
    if not win then buildWindow() end
    win:Show()
  end)
  if Settings and Settings.RegisterCanvasLayoutCategory then
    local category = Settings.RegisterCanvasLayoutCategory(opt, opt.name)
    Settings.RegisterAddOnCategory(category)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(opt)
  end
end

---------------------------------------------------------------------------

function ns.SetupUI()
  ns.OnChange(function()
    local showBar = bar ~= nil and barWanted()
    if bar then bar:SetShown(showBar) end
    local showWindow = win ~= nil and win:IsShown()
    if not showBar and not showWindow then return end -- nothing on screen
    local s = ns.Summary()
    if showBar then refreshBar(s) end
    if showWindow then refreshWindow(s) end
  end)
  buildBar()
  registerOptions()
end
