--[[
  Nock 3.4.0 hunter tool: pre-departure supply check.

  Counts ammo (from the quiver counter), pet food your pet eats, and your own
  food and water. When something is low it tells you:
    * while you are in town or within ~150 yards of an ammo vendor (from the
      built-in map pin list), and
    * loudly the moment you leave a town (rested area) still short.

  Endgame mode raises the targets to raid-night amounts (/nock supplies raid
  shows the full consumable checklist). Thresholds are settings, so you can
  tune them as content grows: /nock supplies ammo 2000.
]]

local Nock = _G.Nock
local Core = Nock and Nock.Core
if not Core then
  return
end

local M = Core.Register({
  id = "supplies",
  name = "Supply warnings",
  desc = "Low ammo, pet food, food or water: told in town and when you leave.",
  cmd = { "supplies", "supply" },
  defaults = {
    on = true, leave = true, vendor = true, water = true,
    ammo = 600, petfood = 10, food = 5, drink = 5,
    raidAmmo = 2000, raidPetfood = 30, raidFood = 20, raidDrink = 20,
  },
  options = {
    { key = "leave", label = "Big warning when you leave town short on supplies" },
    { key = "vendor", label = "Remind me near ammo vendors and in town" },
    { key = "water", label = "Count my food and water too" },
  },
  help = { "/nock supplies — what you carry vs. what you need   /nock supplies ammo|petfood|food|drink <number>   /nock supplies raid" },
})

local NEAR_VENDOR_YARDS = 150

local function Targets()
  local raid = Core.IsEndgame()
  local g = function(k)
    return tonumber(Core.Get("supplies", k)) or 0
  end
  if raid then
    return { ammo = g("raidAmmo"), petfood = g("raidPetfood"), food = g("raidFood"), drink = g("raidDrink") }, true
  end
  return { ammo = g("ammo"), petfood = g("petfood"), food = g("food"), drink = g("drink") }, false
end

-- Stock now. Pure function of the bag list and ammo state (tested).
function M.Stock(bags, ammoCount, diets)
  local s = { ammo = ammoCount or 0, petfood = 0, food = 0, drink = 0 }
  for _, it in ipairs(bags or {}) do
    if Core.IsDrink(it) then
      s.drink = s.drink + (it.count or 1)
    end
    if Core.IsFood(it) then
      s.food = s.food + (it.count or 1)
    end
    local diet = diets and Core.FoodDiet(it)
    if diet and diets[diet] then
      s.petfood = s.petfood + (it.count or 1)
    end
  end
  return s
end

function M.Short(stock, targets, opts)
  opts = opts or {}
  local out = {}
  if stock.ammo < targets.ammo then
    out[#out + 1] = string.format("ammo %d/%d", stock.ammo, targets.ammo)
  end
  if opts.hasPet and stock.petfood < targets.petfood then
    out[#out + 1] = string.format("pet food %d/%d", stock.petfood, targets.petfood)
  end
  if opts.own then
    if stock.food < targets.food then
      out[#out + 1] = string.format("food %d/%d", stock.food, targets.food)
    end
    if opts.drink and stock.drink < targets.drink then
      out[#out + 1] = string.format("water %d/%d", stock.drink, targets.drink)
    end
  end
  return out
end

local function Current()
  local ammo = 0
  if Nock.Quiver and Nock.Quiver.State then
    local ok, st = pcall(Nock.Quiver.State)
    if ok and st then
      ammo = st.count or 0
    end
  end
  local pet = Core.Module("pet")
  local hasPet = Core.UnitFlag(UnitExists, "pet") == true
  local diets = (pet and pet.Diets and hasPet) and pet.Diets() or nil
  local stock = M.Stock(Core.Bags(), ammo, diets)
  local targets, raid = Targets()
  -- Water matters once you have a mana pool worth refilling.
  local short = M.Short(stock, targets, {
    hasPet = hasPet, own = Core.Get("supplies", "water") ~= false, drink = Core.P.level >= 10,
  })
  return stock, targets, short, raid
end

local function Tell(loud, why)
  local _, _, short = Current()
  if #short == 0 then
    return false
  end
  local list = table.concat(short, "  ·  ")
  local id = (why == "queue" and "supplies.queue") or (loud and "supplies.leave") or "supplies.town"
  return Nock.Alerts:Fire(id, { list = list }, { force = why == "key" }) and true or false
end
M.Tell = Tell

local wasResting
function M:Init()
  wasResting = Core.P.resting
end

Core.On("PLAYER_UPDATE_RESTING", "supplies", function()
  local now = Core.UnitFlag(IsResting) == true
  if wasResting and not now and Core.Get("supplies", "leave") ~= false then
    Tell(true, "leave")
  elseif now and not wasResting and Core.Get("supplies", "vendor") ~= false and Core.Throttle("supplies:town", 300) then
    Tell(false, "town")
  end
  wasResting = now
end)

-- Near an ammo vendor outside town: a quiet reminder every 5 minutes at most.
Core.Every("supplies", 5, function()
  if Core.Get("supplies", "vendor") == false or Core.InCombat() or Core.P.instance ~= "none" then
    return
  end
  local _, yd = Core.NearestPin(4)
  if yd and yd < NEAR_VENDOR_YARDS and Core.Throttle("supplies:vendor", 300) then
    if not Tell(false, "vendor") then
      Core.ResetThrottle("supplies:vendor")
    end
  end
end)

-- Battleground queue popped: check ammo before you click Enter.
function M:OnProfile(what)
  if what == "queuepop" then
    Tell(true, "queue")
  end
end

local KEYS = { ammo = "ammo", petfood = "petfood", pet = "petfood", food = "food", drink = "drink", water = "drink" }

function M:Slash(rest)
  local word, num = rest:match("^(%S+)%s+(%d+)$")
  if word and KEYS[word] then
    local key = KEYS[word]
    if Core.IsEndgame() then
      key = "raid" .. key:sub(1, 1):upper() .. key:sub(2)
    end
    Core.Set("supplies", key, tonumber(num))
    return Core.Say(string.format("Supply target %s: %s", key, num))
  end
  if rest == "raid" or rest == "checklist" then
    local ctx = Core.P.context
    local key = (ctx == "raidinstance" or ctx == "raid") and "raid" or (ctx == "dungeon" and "dungeon" or (ctx == "pvp" and "pvp" or "raid"))
    Core.Say("Checklist (" .. key .. "):")
    for _, line in ipairs((Nock.Data.Checklists or {})[key] or {}) do
      Core.Say("  [ ] " .. line)
    end
    return
  end
  for _, line in ipairs(M:Report()) do
    Core.Say(line)
  end
end

function M:Report()
  local stock, targets, short, raid = Current()
  local out = {}
  out[#out + 1] = string.format("Ammo %d / %d   Pet food %d / %d   Food %d / %d   Water %d / %d%s",
    stock.ammo, targets.ammo, stock.petfood, targets.petfood, stock.food, targets.food, stock.drink, targets.drink,
    raid and "   (raid-night targets)" or "")
  out[#out + 1] = #short == 0 and "Stocked. Good hunting." or ("Short: " .. table.concat(short, ", "))
  local e, yd = Core.NearestPin(4)
  if e then
    out[#out + 1] = "Nearest ammo vendor: " .. Core.PinText(e, yd)
  end
  return out
end

function _G.Nock_SupplyCheck()
  if not Core.Enabled("supplies") then
    return Core.Say("Supply warnings are off. /nock supplies on")
  end
  if not M.Tell(false, "key") then
    local stock, targets = Current()
    Nock.Alerts:Fire("supplies.ok", { list = string.format("Ammo %d  ·  pet food %d  ·  food %d  ·  water %d", stock.ammo, stock.petfood, stock.food, stock.drink) }, { force = true })
  end
end

-- Food bar ---------------------------------------------------------------------------------
--[[
  Nock 3.16.0: food bar.

  A row of square tiles above the mount button: your own food, then your
  water, from your bags. Click a tile to eat or drink it. Each tile shows how
  many you carry and updates when your bags change. Only food and drink your
  level can use is shown (item required level).

  Tiles are SecureActionButtonTemplate buttons with type "item", so the click
  uses the item straight from your bags. Attributes, tile count and Show /
  Hide change only out of combat; in combat the change waits for
  PLAYER_REGEN_ENABLED. Counts and dimming are display only.

  Drag it with /nock unlock. /nock food on | off. Options > Hunter tools.
]]

local FB = Core.Register({
  id = "foodbar",
  name = "Food bar",
  desc = "Clickable tiles for the food and water in your bags, with counts. Only what your level can use.",
  cmd = { "food", "foodbar", "drink" },
  defaults = { on = true },
  help = { "/nock food — food bar: the food and water shown   /nock food on | off" },
})
Nock.FoodBar = FB

local FSIZE, GAP, PAD, MAXB = 36, 4, 3, 12
-- Above the mount button (BOTTOM 420, 160; 40 tall), clear of the quiver counter.
local FDEFAULT = { "BOTTOM", "BOTTOM", 420, 208 }

local fholder, fbuttons = nil, {}
local fitems = {}
local fpending = false
local appliedSig, appliedShown

local function FCombat()
  return InCombatLockdown and InCombatLockdown() and true or false
end

local function PlayerLevel()
  local l = Core.Number(UnitLevel and UnitLevel("player"))
  return l or 1
end

-- Pure-ish: food and drink in the bags, grouped by item, usable at this level.
-- Food first (best required level first), then drink.
function FB.Collect(bags, level)
  local byID, order = {}, {}
  for _, it in ipairs(bags or {}) do
    local food = Core.IsFood(it)
    local drink = Core.IsDrink(it)
    if it.id and (food or drink) and (tonumber(it.minLevel) or 0) <= (level or 1) then
      local e = byID[it.id]
      if not e then
        e = { id = it.id, name = it.name or ("item:" .. it.id), count = 0,
          kind = (food and drink) and "both" or (food and "food" or "drink"),
          minLevel = tonumber(it.minLevel) or 0 }
        byID[it.id] = e
        order[#order + 1] = e
      end
      e.count = e.count + (tonumber(it.count) or 1)
    end
  end
  local rank = { food = 1, both = 2, drink = 3 }
  table.sort(order, function(a, b)
    if rank[a.kind] ~= rank[b.kind] then
      return rank[a.kind] < rank[b.kind]
    end
    if a.minLevel ~= b.minLevel then
      return a.minLevel > b.minLevel
    end
    return tostring(a.name) < tostring(b.name)
  end)
  while #order > MAXB do
    table.remove(order)
  end
  return order
end

local function FFont(fs, size)
  local T = _G.NockTheme
  if T and T.EnsureFont then
    T.EnsureFont(fs, size, "OUTLINE")
  elseif fs.SetFont then
    pcall(fs.SetFont, fs, "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
  end
end

local function FIcon(id)
  if C_Item and C_Item.GetItemIconByID then
    local ok, t = pcall(C_Item.GetItemIconByID, id)
    if ok and t then
      return t
    end
  end
  if GetItemIcon then
    local ok, t = pcall(GetItemIcon, id)
    if ok and t then
      return t
    end
  end
  return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function MakeTile(i)
  local ok, b = pcall(CreateFrame, "Button", "NockFoodButton" .. i, fholder, "SecureActionButtonTemplate")
  if not ok or not b then
    b = CreateFrame("Button", "NockFoodButton" .. i, fholder)
  end
  b:SetSize(FSIZE, FSIZE)
  if b.RegisterForClicks then
    b:RegisterForClicks("AnyUp", "AnyDown")
  end
  local back = b:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints()
  back:SetColorTexture(0.02, 0.05, 0.04, 1)
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", 3, -3)
  icon:SetPoint("BOTTOMRIGHT", -3, 3)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.icon = icon
  b.border = {}
  local function edge(p1, p2, w, h)
    local t = b:CreateTexture(nil, "OVERLAY", nil, 4)
    t:SetColorTexture(0.32, 0.28, 0.16, 0.85)
    t:SetPoint(p1)
    t:SetPoint(p2)
    if w then t:SetWidth(w) end
    if h then t:SetHeight(h) end
    b.border[#b.border + 1] = t
  end
  edge("TOPLEFT", "TOPRIGHT", nil, 2)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2)
  edge("TOPLEFT", "BOTTOMLEFT", 2, nil)
  edge("TOPRIGHT", "BOTTOMRIGHT", 2, nil)
  local count = b:CreateFontString(nil, "OVERLAY")
  FFont(count, 11)
  count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
  count:SetTextColor(1, 0.96, 0.82)
  b.count = count
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(icon)
  hl:SetColorTexture(0.5, 1, 0.75, 0.15)
  b:SetScript("OnEnter", function(self)
    if not GameTooltip then
      return
    end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if self.itemID and GameTooltip.SetItemByID then
      pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID)
    else
      GameTooltip:SetText("Food bar", 0.95, 0.88, 0.55)
      GameTooltip:AddLine("No food or water in your bags that you can use.", 0.8, 0.8, 0.8, true)
    end
    if self.itemID then
      GameTooltip:AddLine(self.kind == "drink" and "Click to drink." or "Click to eat.", 1, 0.95, 0.6)
    end
    if Core.Unlocked and Core.Unlocked() then
      GameTooltip:AddLine("Unlocked: drag to move.", 0.79, 1, 0.88)
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  b:SetScript("OnDragStart", function()
    if FCombat() or not (Core.Unlocked and Core.Unlocked()) then
      return
    end
    fholder.nockMoving = true
    fholder:StartMoving()
  end)
  b:SetScript("OnDragStop", function()
    if fholder.nockMoving then
      local dg = fholder:GetScript("OnDragStop")
      if dg then
        dg(fholder)
      else
        fholder.nockMoving = nil
        fholder:StopMovingOrSizing()
      end
    end
  end)
  if b.RegisterForDrag then
    b:RegisterForDrag("LeftButton")
  end
  b:Hide()
  return b
end

local function FBuild()
  if fholder or not CreateFrame then
    return fholder
  end
  fholder = CreateFrame("Frame", "NockFoodBar", UIParent)
  fholder:SetSize(FSIZE + PAD * 2, FSIZE + PAD * 2)
  if fholder.SetFrameStrata then
    fholder:SetFrameStrata("MEDIUM")
  end
  if fholder.SetClampedToScreen then
    fholder:SetClampedToScreen(true)
  end
  local bg = fholder:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.03, 0.05, 0.04, 0.72)
  fholder.bg = bg
  local empty = fholder:CreateFontString(nil, "OVERLAY")
  FFont(empty, 10)
  empty:SetPoint("CENTER")
  empty:SetText("Food")
  empty:SetTextColor(0.7, 0.76, 0.68)
  empty:Hide()
  fholder.empty = empty
  if Core.MakeMovable then
    Core.MakeMovable(fholder, "foodbar", "Food bar", FDEFAULT, {
      strata = "MEDIUM", level = 20,
      preview = function() FB.Refresh() end,
    })
  else
    fholder:SetPoint(FDEFAULT[1], UIParent, FDEFAULT[2], FDEFAULT[3], FDEFAULT[4])
  end
  fholder:Hide()
  FB.holder = fholder
  FB.buttons = fbuttons
  return fholder
end

local function FApplySecure()
  if not fholder then
    return
  end
  if FCombat() then
    fpending = true
    return
  end
  fpending = false
  local n = #fitems
  for i = 1, math.max(n, #fbuttons) do
    local b = fbuttons[i]
    if not b and i <= n then
      b = MakeTile(i)
      fbuttons[i] = b
    end
    if b then
      local e = fitems[i]
      if e then
        b:ClearAllPoints()
        b:SetPoint("LEFT", fholder, "LEFT", PAD + (i - 1) * (FSIZE + GAP), 0)
        if b.itemID ~= e.id then
          b:SetAttribute("type", "item")
          b:SetAttribute("item", "item:" .. e.id)
          b.itemID = e.id
        end
        b.kind = e.kind
        b:Show()
      else
        b:SetAttribute("type", nil)
        b:SetAttribute("item", nil)
        b.itemID = nil
        b:Hide()
      end
    end
  end
  local shown = math.max(1, n)
  fholder:SetWidth(PAD * 2 + shown * FSIZE + (shown - 1) * GAP)
  fholder:SetHeight(FSIZE + PAD * 2)
  local on = Core.Enabled("foodbar")
  local unlocked = Core.Unlocked and Core.Unlocked() or false
  local show = on and (n > 0 or unlocked)
  if show then fholder:Show() else fholder:Hide() end
  appliedShown = show
  appliedSig = n
end

local function FPaint()
  if not fholder then
    return
  end
  -- Match by the item the button actually uses, so a change waiting for the
  -- end of combat never puts one item's count on another item's tile.
  local byID = {}
  for _, e in ipairs(fitems) do byID[e.id] = e end
  for _, b in ipairs(fbuttons) do
    local e = b.itemID and byID[b.itemID]
    if b.itemID and b:IsShown() then
      if not e then
        e = { id = b.itemID, count = 0, kind = b.kind }
      end
      b.icon:SetTexture(FIcon(e.id))
      b.count:SetText(tostring(e.count))
      if b.icon.SetDesaturated then b.icon:SetDesaturated(e.count == 0) end
      -- Drink tiles get a cool edge so food and water read apart at a glance.
      for _, t in ipairs(b.border) do
        if e.kind == "drink" then
          t:SetColorTexture(0.30, 0.52, 0.72, 0.9)
        else
          t:SetColorTexture(0.32, 0.28, 0.16, 0.85)
        end
      end
    end
  end
  if fholder.empty then
    fholder.empty:SetShown(#fitems == 0)
  end
end

function FB.Refresh()
  if not CreateFrame then
    return
  end
  FBuild()
  fitems = FB.Collect(Core.Bags() or {}, PlayerLevel())
  FB.items = fitems
  FApplySecure()
  FPaint()
end

function FB:Init()
  FB.Refresh()
end

function FB:Report()
  FB.Refresh()
  local parts = {}
  for _, e in ipairs(fitems) do
    parts[#parts + 1] = string.format("%s x%d", e.name, e.count)
  end
  return { #parts > 0 and ("Food bar: " .. table.concat(parts, ", ")) or "Food bar: no food or water in your bags that your level can use." }
end

function FB:Slash(rest)
  FB.Refresh()
  if #fitems == 0 then
    Core.Say("Food bar: no food or water in your bags that your level can use.")
  else
    local parts = {}
    for _, e in ipairs(fitems) do
      parts[#parts + 1] = string.format("%s x%d", e.name, e.count)
    end
    Core.Say("Food bar: " .. table.concat(parts, ", "))
  end
  Core.Say("Click a tile to eat or drink. Drag it with /nock unlock. /nock food off hides it.")
end

local fdirty
local function FSoon()
  if fdirty then
    return
  end
  fdirty = true
  if C_Timer and C_Timer.After then
    C_Timer.After(0.15, function()
      fdirty = nil
      FB.Refresh()
    end)
  else
    fdirty = nil
    FB.Refresh()
  end
end

for _, ev in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "BAG_UPDATE",
  "PLAYER_LEVEL_UP", "GET_ITEM_INFO_RECEIVED" }) do
  Core.On(ev, "foodbar", FSoon)
end
Core.On("PLAYER_REGEN_ENABLED", "core", function()
  if fpending or fholder then
    FB.Refresh()
  end
end)
