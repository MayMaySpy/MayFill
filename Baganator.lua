-- Optional Baganator support: a small blue marker in the corner of every item
-- that is on your split list. MayFill works with Baganator without this (it
-- only uses the game's own bag functions); the marker is just a hint.
--
-- Baganator lets you move or switch off the marker in its settings, under
-- "Icon Corners" (entry "MayFill: split list").

local _, ns = ...

local registered = false

function ns.SetupBaganator()
  local api = Baganator and Baganator.API
  if registered or not api or type(api.RegisterCornerWidget) ~= "function" then return end

  local function onUpdate(corner, details)
    local c = ns.CDB()
    local id = details and details.itemID
    if not (c and id) then return false end
    for _, have in ipairs(c.items) do
      if have == id then return true end
    end
    return false
  end

  local function onInit(itemButton)
    local f = CreateFrame("Frame", nil, itemButton)
    f:SetSize(10, 10)
    local edge = f:CreateTexture(nil, "ARTWORK")
    edge:SetAllPoints()
    edge:SetColorTexture(0, 0, 0, 0.9)
    local dot = f:CreateTexture(nil, "OVERLAY")
    dot:SetPoint("TOPLEFT", 1, -1)
    dot:SetPoint("BOTTOMRIGHT", -1, 1)
    dot:SetColorTexture(0.27, 0.63, 1.00, 1)
    return f
  end

  local ok, err = pcall(api.RegisterCornerWidget, "MayFill: split list", "mayfill_split",
    onUpdate, onInit, { corner = "top_left", priority = 1 }, true)
  if not ok then
    if ns.DB() and ns.DB().debug then print(ns.TAG .. "Baganator marker not added: " .. tostring(err)) end
    return
  end
  registered = true

  -- Redraw Baganator's icons when the list changes.
  local last
  ns.OnChange(function()
    local key = table.concat(ns.CDB().items, ",")
    if key == last then return end
    last = key
    if type(api.RequestItemButtonsRefresh) == "function" then pcall(api.RequestItemButtonsRefresh) end
  end)
end
