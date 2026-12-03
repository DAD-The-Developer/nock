--[[
  Nock 3.14.0: sell advisor.

  Each item in your bags is marked AH, Vendor or Keep from Nock's price
  memory (Tool_Prices) and the item itself:

    AH      the auction price after the 5% cut and an estimated deposit beats
            the vendor price by the margin (15%, at least 50c)
    Vendor  the vendor is the better buyer, or it is junk
    Keep    quest items, ammo, containers, food and drink, soulbound gear above
            green, anything that needs a price and has none, anything you
            marked Keep

  Bag tooltips get one line with the verdict and the numbers. A small AH / V /
  K tag sits in the top-right corner of default bag slots. At a merchant a
  button under the window sells every Vendor-marked item, on your click only.
  It never sells Keep items, quest items, or soulbound gear above green unless
  you marked that item Vendor yourself; each slot is checked again right
  before it is sold.

  /nock sell                        what the advisor says about your bags
  /nock sell ah|vendor|keep <item>  mark an item (shift-click it into the line)
  /nock sell clear <item>           back to the advisor
  /nock sell margin <percent>       how much better the auction must be
  /nock sell tags | button on|off
  /nock sell debug                 how many bag buttons and tags it can see
]]

local Nock = _G.Nock
local Core = Nock and Nock.Core
if not Core then
  return
end

local S = Core.Register({
  id = "sell",
  name = "Sell advisor",
  desc = "Marks bag items AH, Vendor or Keep from your auction prices, and sells Vendor-marked items at a merchant on your click.",
  cmd = { "sell" },
  defaults = { on = true, tags = true, tip = true, button = true, margin = 15 },
  options = {
    { key = "tip", label = "Sell advice line in bag item tooltips" },
    { key = "tags", label = "AH / V / K tags on bag slots" },
    { key = "button", label = "Sell Vendor-marked button at merchants (your click only)" },
  },
  help = {
    "/nock sell — what to post, vendor or keep   /nock sell ah | vendor | keep | clear <item>   /nock sell margin <percent>   /nock sell debug",
  },
})
Nock.Sell = S

S.MARGIN_ABS = 50       -- copper: the auction must beat the vendor by at least this
S.DEPOSIT = 0.15        -- estimated deposit: this share of the vendor value (refunded when it sells)
S.BATCH = 8

local GEAR = { [2] = true, [4] = true }
local NEVER = { [1] = true, [6] = true, [11] = true, [12] = true, [13] = true } -- containers, ammo, quivers, quest, keys
local NEEDS_PRICE = { [3] = true, [5] = true, [7] = true, [9] = true, [16] = true }

-- Marks you set ---------------------------------------------------------------------------

function S.Marks()
  _G.NockDB = _G.NockDB or {}
  if type(_G.NockDB.sellMarks) ~= "table" then
    _G.NockDB.sellMarks = {}
  end
  return _G.NockDB.sellMarks
end

function S.Mark(id, what)
  id = tonumber(id)
  if not id then
    return false
  end
  S.Marks()[id] = what
  return true
end

function S.Margin(vendorTotal)
  local pct = (tonumber(Core.Get("sell", "margin")) or 15) / 100
  return math.max(S.MARGIN_ABS, math.floor((vendorTotal or 0) * pct))
end

-- What you get from the auction house for `count` at `price` each, after the
-- cut and the estimated deposit. Pure (tested).
function S.NetAH(price, count, vendorEach)
  count = tonumber(count) or 1
  local gross = (tonumber(price) or 0) * count
  local deposit = math.floor((tonumber(vendorEach) or 0) * count * S.DEPOSIT)
  return math.floor(gross * (1 - (Nock.Prices and Nock.Prices.CUT or 0.05))) - deposit, deposit
end

-- The verdict --------------------------------------------------------------------------------

--[[ item = { id, count, quality, classID, bound, noValue, price (vendor each), link, name }
  -> "AH" | "Vendor" | "Keep", reason, detail { vendor, ah, net, margin, src, age }
  A mark you set wins over everything. Pure apart from the price lookup (tested). ]]
function S.Verdict(item)
  local count = tonumber(item.count) or 1
  local vendorEach = tonumber(item.price) or 0
  local vendor = vendorEach * count
  local q = tonumber(item.quality) or 1
  local class = tonumber(item.classID)
  local d = { vendor = vendor }
  local mark = S.Marks()[tonumber(item.id) or -1]
  if mark == "AH" or mark == "Vendor" or mark == "Keep" then
    d.marked = true
    return mark, "marked by you", d
  end
  if class == nil then
    return "Keep", "unknown item type", d
  end
  if NEVER[class] then
    return "Keep", (class == 12 and "quest item") or (class == 6 and "ammo") or (class == 1 and "container") or "kept", d
  end
  local ahPrice, label, age
  local P = Nock.Prices
  if P and P.Price and not item.bound then
    local p, l, a = P.Price(item.id, item.link)
    if p and (not a or a <= P.ADVISOR_AGE) then
      ahPrice, label, age = p, l, a
    end
  end
  if ahPrice then
    d.ah, d.src, d.age = ahPrice, label, age
    d.net, d.deposit = S.NetAH(ahPrice, count, vendorEach)
    d.margin = S.Margin(vendor)
    if d.net - vendor >= d.margin then
      return "AH", string.format("%s after the cut vs %s at a vendor", Nock.Gold and Nock.Gold.Short(d.net) or d.net, Nock.Gold and Nock.Gold.Short(vendor) or vendor), d
    end
  end
  if q == 0 then
    return "Vendor", "junk", d
  end
  if item.noValue or vendorEach <= 0 then
    return "Keep", "no vendor price", d
  end
  if GEAR[class] then
    if item.bound and q >= 3 then
      return "Keep", "soulbound, above green", d
    end
    if q >= 2 and not ahPrice then
      return "Keep", "no auction price yet", d
    end
    return "Vendor", ahPrice and "the auction does not beat the vendor by the margin" or "vendor price", d
  end
  if class == 0 then
    return "Keep", "food, drink or potion", d
  end
  if item.bound and q >= 3 then
    return "Keep", "soulbound, above green", d
  end
  if (NEEDS_PRICE[class] or q >= 2) and not ahPrice then
    return "Keep", "no auction price yet", d
  end
  return "Vendor", ahPrice and "the auction does not beat the vendor by the margin" or "vendor price", d
end

-- May the one-click button sell this? Independent of the verdict so a bug in
-- the rules can never sell a protected item. `marked` is a Vendor mark from you.
function S.CanSell(item, verdict, marked)
  if marked and verdict == "Vendor" then
    return not item.locked and not item.noValue and (tonumber(item.price) or 0) > 0
  end
  if verdict ~= "Vendor" or item.locked or item.noValue then
    return false
  end
  local q, class = tonumber(item.quality) or 1, tonumber(item.classID)
  if class == nil or class == 12 or NEVER[class] and q > 0 then
    return false
  end
  if item.bound and GEAR[class] and q >= 3 then
    return false
  end
  return (tonumber(item.price) or 0) > 0
end

-- Bags with the bound flag -----------------------------------------------------------------------

function S.Scan()
  local out = {}
  local G = Nock.Gold
  for _, it in ipairs(Core.ScanBags() or {}) do
    local bound = false
    if C_Container and C_Container.GetContainerItemInfo then
      local ok, ci = pcall(C_Container.GetContainerItemInfo, it.bag, it.slot)
      if ok and type(ci) == "table" then
        bound = ci.isBound == true
        it.link = ci.hyperlink
      end
    end
    local info = G and G.Info(it.id)
    local row = {
      bag = it.bag, slot = it.slot, id = it.id, count = it.count, quality = it.quality,
      classID = (info and info.classID) or it.classID, price = (info and info.price) or it.price,
      noValue = it.noValue, locked = it.locked, bound = bound, link = (info and info.link) or it.link,
      name = (info and info.name) or it.name,
    }
    local v, why, d = S.Verdict(row)
    row.verdict, row.why, row.detail = v, why, d
    row.marked = d.marked and v == "Vendor" or false
    out[#out + 1] = row
  end
  return out
end

-- Items the button would sell. -> list, total copper
function S.VendorList(rows)
  local list, total = {}, 0
  for _, r in ipairs(rows or S.Scan()) do
    if r.verdict == "Vendor" and S.CanSell(r, r.verdict, r.marked) then
      list[#list + 1] = r
      total = total + (r.price or 0) * (r.count or 1)
    end
  end
  return list, total
end

-- Tooltip --------------------------------------------------------------------------------------------

function S.TipLine(row)
  if row.quality == 0 then
    return nil
  end
  local G = Nock.Gold
  local short = G and G.Short or tostring
  local v, why, d = row.verdict, row.why, row.detail
  if v == "AH" then
    if d.marked then
      return "Sell: post on the Auction House", "marked by you", { 1, 0.83, 0.3 }
    end
    return "Sell: post on the Auction House", string.format("%s after cut (vendor %s)", short(d.net), short(d.vendor)), { 1, 0.83, 0.3 }
  elseif v == "Vendor" then
    return "Sell: vendor", d.ah and string.format("%s (auction %s after cut)", short(d.vendor), short(d.net or 0)) or why, { 0.78, 0.82, 0.78 }
  end
  return "Keep", why, { 0.62, 0.72, 0.9 }
end

local function RowFor(bag, slot)
  local G = Nock.Gold
  if not (C_Container and C_Container.GetContainerItemInfo) then
    return nil
  end
  local ok, ci = pcall(C_Container.GetContainerItemInfo, bag, slot)
  if not ok or type(ci) ~= "table" or not ci.itemID then
    return nil
  end
  -- Prefer the numeric id. A hyperlink that GetItemInfo rejects would
  -- previously make every slot untaggable even when Scan() (which uses
  -- the id) still produced verdicts.
  local info = G and (G.Info(ci.itemID) or (ci.hyperlink and G.Info(ci.hyperlink))) or nil
  if not info and Core.ItemInfo then
    local name, quality, _, _, _, _, price, classID = Core.ItemInfo(ci.itemID)
    if name then
      info = { name = name, quality = quality, price = tonumber(price) or 0, classID = classID, link = ci.hyperlink }
    end
  end
  local row = {
    id = ci.itemID, count = ci.stackCount or 1,
    quality = (info and info.quality) or ci.quality or 1,
    classID = info and info.classID,
    price = (info and info.price) or 0,
    noValue = ci.hasNoValue, locked = ci.isLocked, bound = ci.isBound == true,
    link = (info and info.link) or ci.hyperlink, name = (info and info.name),
  }
  row.verdict, row.why, row.detail = S.Verdict(row)
  row.marked = row.detail and row.detail.marked and row.verdict == "Vendor" or false
  return row
end
S.RowFor = RowFor

function S.OnBagTip(tt, bag, slot)
  if not (Core.Enabled("sell") and Core.Get("sell", "tip") ~= false and tt and tt.AddDoubleLine) then
    return
  end
  local row = RowFor(bag, slot)
  local left, right, c
  if row then
    left, right, c = S.TipLine(row)
  end
  if not left then
    return
  end
  -- The 3.13 tooltip already says "Keep — worth selling" for these.
  local G = Nock.Gold
  if row.verdict == "Keep" and not row.detail.marked and G and G.On("value") then
    local info = G.Info(row.id)
    if info and G.IsKeep(info, G.Value(info, row.count)) then
      return
    end
  end
  tt:AddDoubleLine(left, right, c[1], c[2], c[3], 0.6, 0.6, 0.6)
  if tt.Show then
    tt:Show()
  end
end

if hooksecurefunc and type(GameTooltip) == "table" then
  pcall(hooksecurefunc, GameTooltip, "SetBagItem", S.OnBagTip)
end

-- Tags on bag slots -----------------------------------------------------------------------------------

local TAG = { AH = { "AH", 1, 0.83, 0.3 }, Vendor = { "V", 0.78, 0.82, 0.78 }, Keep = { "K", 0.62, 0.72, 0.9 }, Need = { "?", 0.55, 0.55, 0.55 } }

-- Which tag a row shows. Greys show V. Items with a vendor price but no
-- auction price yet show V when the advisor already says Vendor, or a dim
-- "?" when they are tradeable and waiting on a scan, so the tags are visible
-- before the first Auction House visit. Keep only appears when you marked it
-- or it is worth keeping.
function S.TagFor(row)
  if not row then
    return nil
  end
  if row.quality == 0 then
    return TAG.Vendor
  end
  if row.verdict == "Keep" and not (row.detail and row.detail.marked) then
    if row.why == "no auction price yet" then
      return TAG.Need
    end
    if (row.detail and row.detail.vendor or 0) < (Nock.Gold and Nock.Gold.Threshold() or 10000) then
      return nil
    end
  end
  return TAG[row.verdict]
end

-- Bag id for a container item button. Forever's modern buttons have
-- GetBagID (often via the "bagid" attribute). Classic-style
-- ContainerFrameNItemM buttons do not, and use the parent frame's id
-- (the bag) and the button's id (the slot). Bag 0 is the backpack.
local function Num(v)
  local n = tonumber(v)
  if n ~= nil then
    return n
  end
end

local function Forbidden(f)
  if f == nil then
    return true
  end
  local ok, yes = pcall(function()
    return f.IsForbidden and f:IsForbidden()
  end)
  if not ok then
    return true
  end
  return yes and true or false
end

-- Never call a widget method without pcall; forbidden frames throw on GetParent etc.
local function Call(f, method, ...)
  if not f or Forbidden(f) then
    return nil
  end
  local okGet, fn = pcall(function()
    return f[method]
  end)
  if not okGet or type(fn) ~= "function" then
    return nil
  end
  local ok, a, b, c, d, e = pcall(fn, f, ...)
  if ok then
    return a, b, c, d, e
  end
end

-- Mixin methods are copied onto the frame. Do not read missing Capitalized
-- keys; the test stub returns a noop function for those.
local function HasMethod(f, name)
  if f == nil or type(name) ~= "string" then
    return false
  end
  local ty = type(f)
  if ty == "table" then
    local v = rawget(f, name)
    if type(v) == "function" then
      return true
    end
    local mt = getmetatable(f)
    local idx = mt and mt.__index
    if type(idx) == "table" then
      v = rawget(idx, name)
      if v == nil then
        v = idx[name]
      end
      return type(v) == "function"
    end
    -- Do not call f[name] on tables: the test stub returns a noop for any
    -- Capitalized key, which would make every method look real.
    return false
  end
  -- Live WoW frames are userdata; methods live on a C __index.
  if ty == "userdata" then
    local ok, fn = pcall(function()
      return f[name]
    end)
    return ok and type(fn) == "function"
  end
  return false
end

local function Field(o, name)
  if o == nil then
    return nil
  end
  local ok, v = pcall(function()
    return o[name]
  end)
  if ok then
    return v
  end
end

-- Combined-bag IconBorder is an OVERLAY texture over the whole slot, so a
-- FontString parented to the button is drawn underneath and never seen.
-- A child frame with a higher frame level sits above those regions.
local function RaiseHolder(btn, holder)
  if not holder or Forbidden(holder) then
    return
  end
  local lvl = Num(Call(btn, "GetFrameLevel")) or 0
  pcall(function()
    holder:SetFrameLevel(lvl + 8)
    holder:Show()
  end)
end

local function HideTag(btn)
  if not btn then
    return
  end
  if btn.nockSellTag then
    pcall(function()
      btn.nockSellTag:Hide()
    end)
  end
  if btn.nockSellHolder then
    pcall(function()
      btn.nockSellHolder:Hide()
    end)
  end
end

local function TagOf(btn)
  if not btn or Forbidden(btn) then
    return nil
  end
  local t = btn.nockSellTag
  if t and not Forbidden(t) then
    RaiseHolder(btn, btn.nockSellHolder)
    return t
  end
  local holder = btn.nockSellHolder
  if not holder or Forbidden(holder) then
    local ok, f = pcall(CreateFrame, "Frame", nil, btn)
    if not (ok and f) then
      return nil
    end
    holder = f
    pcall(function()
      if holder.SetParent then
        holder:SetParent(btn)
      end
      holder:SetAllPoints(btn)
      if holder.EnableMouse then
        holder:EnableMouse(false)
      end
    end)
    btn.nockSellHolder = holder
  end
  RaiseHolder(btn, holder)
  if not holder.CreateFontString then
    return nil
  end
  local ok, fs = pcall(holder.CreateFontString, holder, nil, "OVERLAY", "NumberFontNormalSmall", 7)
  if not (ok and fs) then
    ok, fs = pcall(holder.CreateFontString, holder, nil, "OVERLAY")
  end
  if not (ok and fs) then
    return nil
  end
  -- Forever errors on SetText when no font is set.
  local T = _G.NockTheme
  if T and T.EnsureFont then
    T.EnsureFont(fs, 10, "OUTLINE")
  end
  if fs.SetFont then
    local path = (T and T.DefaultFontPath and T.DefaultFontPath()) or "Fonts\\FRIZQT__.TTF"
    pcall(fs.SetFont, fs, path, 10, "OUTLINE")
  end
  pcall(function()
    if fs.SetDrawLayer then
      fs:SetDrawLayer("OVERLAY", 7)
    end
    fs:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -2, -2)
    if fs.SetJustifyH then
      fs:SetJustifyH("RIGHT")
    end
    if fs.SetJustifyV then
      fs:SetJustifyV("TOP")
    end
  end)
  btn.nockSellTag = fs
  return fs
end

function S.SetTag(btn, row)
  if not btn or Forbidden(btn) then
    return false
  end
  local def = Core.Enabled("sell") and Core.Get("sell", "tags") ~= false and S.TagFor(row)
  if not def then
    HideTag(btn)
    return false
  end
  local t = TagOf(btn)
  if not t then
    return false
  end
  local ok = pcall(function()
    t:SetText(def[1])
    t:SetTextColor(def[2], def[3], def[4], 1)
    t:Show()
  end)
  RaiseHolder(btn, btn.nockSellHolder)
  if not ok then
    HideTag(btn)
    return false
  end
  return true
end
local function FrameName(f)
  local n = Call(f, "GetName")
  if type(n) == "string" and n ~= "" then
    return n
  end
end

local function ObjectType(f)
  local t = Call(f, "GetObjectType")
  if type(t) == "string" then
    return t
  end
end

local function IsShown(f)
  return Call(f, "IsShown") and true or false
end

local function ChildrenOf(f)
  if not f or Forbidden(f) then
    return {}
  end
  local ok, list = pcall(function()
    return { f:GetChildren() }
  end)
  if ok and type(list) == "table" then
    return list
  end
  return {}
end

local function IsBagFrame(f)
  if not f or Forbidden(f) then
    return false
  end
  if HasMethod(f, "EnumerateValidItems") or HasMethod(f, "EnumerateItems") then
    return true
  end
  local items
  pcall(function()
    items = rawget(f, "Items") or rawget(f, "items")
  end)
  if type(items) == "table" then
    return true
  end
  if HasMethod(f, "UpdateItems") or HasMethod(f, "UpdateItemSlots") then
    return true
  end
  local n = FrameName(f)
  if n and (n:find("ContainerFrame", 1, true) or n:find("CombinedBags", 1, true)) then
    return true
  end
  return false
end

-- The always-shown box that holds bag windows. Its GetID is not a bag id,
-- and it being visible does not mean a bag is open.
local function IsContainerBox(f)
  return FrameName(f) == "ContainerFrameContainer"
end

local function IsRealBagFrame(f)
  return f and not Forbidden(f) and not IsContainerBox(f) and IsBagFrame(f)
end

local function ValidBag(n)
  n = Num(n)
  if n and n >= -4 and n <= 16 then
    return n
  end
end

-- Slots are 1-based. Pooled Forever buttons sit at slot 0 when unused.
local function ValidSlot(n)
  n = Num(n)
  if n and n >= 1 and n <= 128 then
    return n
  end
end

local function LocationBagSlot(loc)
  if not loc or type(loc) ~= "table" and type(loc) ~= "userdata" then
    return nil, nil
  end
  if type(loc) == "userdata" or type(loc) == "table" then
    local bag, slot = Call(loc, "GetBagAndSlot")
    if ValidBag(bag) and ValidSlot(slot) then
      return ValidBag(bag), ValidSlot(slot)
    end
    bag = ValidBag(Field(loc, "bagID") or Field(loc, "bag"))
    slot = ValidSlot(Field(loc, "slotIndex") or Field(loc, "slot"))
    if bag and slot then
      return bag, slot
    end
  end
end

-- bag, slot, how. Never treats slot 0 as a real slot, and never uses
-- ContainerFrameContainer's id as a bag. Tries the Forever pooled-button
-- APIs first so a stub GetBagID() of 0 does not hide the real location.
function S.Resolve(btn, frame)
  if not btn or Forbidden(btn) then
    return nil, nil, nil
  end

  local function take(bag, slot, how)
    bag, slot = ValidBag(bag), ValidSlot(slot)
    if bag and slot then
      return bag, slot, how
    end
  end

  do
    local slot, bag = Call(btn, "GetSlotAndBagID")
    local a, b, h = take(bag, slot, "GetSlotAndBagID")
    if a then
      return a, b, h
    end
  end

  do
    local loc = Call(btn, "GetItemLocation") or Field(btn, "itemLocation")
    local bag, slot = LocationBagSlot(loc)
    local a, b, h = take(bag, slot, "GetItemLocation")
    if a then
      return a, b, h
    end
  end

  do
    local bag = Field(btn, "bagID")
    if type(bag) ~= "number" then
      bag = Num(Call(btn, "GetAttribute", "bagid")) or Num(Call(btn, "GetAttribute", "bagID"))
    end
    local slot = ValidSlot(Call(btn, "GetID"))
      or ValidSlot(Field(btn, "slot"))
      or ValidSlot(Field(btn, "slotIndex"))
      or ValidSlot(Call(btn, "GetAttribute", "slot"))
    local a, b, h = take(bag, slot, "bagID")
    if a then
      return a, b, h
    end
  end

  do
    local a, b, h = take(Call(btn, "GetBagID"), Call(btn, "GetID"), "GetBagID")
    if a then
      return a, b, h
    end
  end

  local function BagFromFrame(f)
    if not f or Forbidden(f) or IsContainerBox(f) then
      return nil
    end
    local bag = ValidBag(Call(f, "GetBagID")) or ValidBag(Field(f, "bagID"))
    if bag then
      return bag
    end
    local n = FrameName(f)
    if n and n:find("CombinedBags", 1, true) then
      return nil
    end
    if IsBagFrame(f) or (n and n:find("ContainerFrame", 1, true)) then
      return ValidBag(Call(f, "GetID"))
    end
  end

  local slot = ValidSlot(Call(btn, "GetID"))
    or ValidSlot(Field(btn, "slot"))
    or ValidSlot(Field(btn, "slotIndex"))
  local p, n = Call(btn, "GetParent"), 0
  while p and p ~= btn and not Forbidden(p) and n < 8 do
    local a, b, h = take(BagFromFrame(p), slot, "parent:GetID")
    if a then
      return a, b, h
    end
    local nxt = Call(p, "GetParent")
    if not nxt or nxt == p then
      break
    end
    p, n = nxt, n + 1
  end
  if frame and frame ~= btn then
    local a, b, h = take(BagFromFrame(frame), slot, "parent:GetID")
    if a then
      return a, b, h
    end
  end
end

function S.BagOf(btn, frame)
  local bag = S.Resolve(btn, frame)
  return bag
end

function S.SlotOf(btn, frame)
  local _, slot = S.Resolve(btn, frame)
  return slot
end

-- A button counts only when its bag window is shown. ContainerFrameContainer
-- stays visible with the bags closed, so it does not count.
local function ContainerShown(btn, frame)
  if frame and IsRealBagFrame(frame) then
    return IsShown(frame)
  end
  local f, n = btn, 0
  while f and n < 8 do
    if IsRealBagFrame(f) then
      return IsShown(f)
    end
    local parent = Call(f, "GetParent")
    if not parent or parent == f then
      break
    end
    f, n = parent, n + 1
  end
  if frame and not IsContainerBox(frame) and IsShown(frame) then
    return true
  end
  return false
end

-- A bag-slot button, not the bag window itself.
local function IsItemButton(btn)
  if not btn or Forbidden(btn) then
    return false
  end
  if HasMethod(btn, "EnumerateValidItems") or HasMethod(btn, "UpdateItemSlots") then
    return false
  end
  local typ = ObjectType(btn)
  if typ == "ItemButton" then
    return true
  end
  local n = FrameName(btn) or ""
  if n:match("ContainerFrame%d+Item%d+") or n:match("CombinedBagsItem%d+") then
    return true
  end
  if typ == "Frame" then
    return false
  end
  if HasMethod(btn, "GetBagID") and HasMethod(btn, "GetID") then
    return true
  end
  if typ == "Button" or typ == nil then
    if HasMethod(btn, "GetSlotAndBagID") or HasMethod(btn, "GetItemLocation") or type(Field(btn, "bagID")) == "number" then
      return true
    end
    if ValidSlot(S.SlotOf(btn, Call(btn, "GetParent"))) then
      return true
    end
    local parent = Call(btn, "GetParent")
    local bag = parent and parent ~= btn and not Forbidden(parent) and (Num(Call(parent, "GetBagID")) or Num(Call(parent, "GetID")))
    local slot = ValidSlot(Call(btn, "GetID"))
    if slot and bag and bag >= 0 and bag <= 4 then
      return true
    end
  end
  return false
end

local function AddPath(used, path)
  if path and not used[path] then
    used[#used + 1] = path
    used[path] = true
  end
end

local function AddButton(out, seen, used, btn, frame, path)
  if not btn or seen[btn] or Forbidden(btn) or not IsItemButton(btn) then
    return
  end
  if not ContainerShown(btn, frame) then
    return
  end
  local bag, slot, how = S.Resolve(btn, frame)
  if bag ~= nil and slot ~= nil then
    seen[btn] = true
    out[#out + 1] = { btn = btn, bag = bag, slot = slot, path = path, how = how }
    AddPath(used, path)
  end
end

local function EnumerateOnto(frame, out, seen, used)
  if not frame or Forbidden(frame) then
    return
  end
  if HasMethod(frame, "EnumerateValidItems") then
    local ok = pcall(function()
      for _, b in frame:EnumerateValidItems() do
        AddButton(out, seen, used, b, frame, "enumerate")
      end
    end)
    if not ok then
      pcall(function()
        for i, b in frame:EnumerateValidItems() do
          AddButton(out, seen, used, b, frame, "enumerate")
        end
      end)
    end
  end
  if HasMethod(frame, "EnumerateItems") then
    pcall(function()
      for _, b in frame:EnumerateItems() do
        AddButton(out, seen, used, b, frame, "enumerate")
      end
    end)
  end
  local list
  pcall(function()
    list = rawget(frame, "Items") or rawget(frame, "items")
  end)
  if type(list) == "table" then
    for _, b in ipairs(list) do
      AddButton(out, seen, used, b, frame, "items")
    end
  end
end

local function WalkButtons(frame, out, seen, used, walked, depth)
  if not frame or walked[frame] or Forbidden(frame) or (depth or 0) > 8 then
    return
  end
  -- Closed bag windows still have pooled buttons; do not walk them.
  if IsRealBagFrame(frame) and not IsShown(frame) then
    walked[frame] = true
    return
  end
  walked[frame] = true
  EnumerateOnto(frame, out, seen, used)
  local name = FrameName(frame)
  if name then
    local n = 36
    pcall(function()
      n = tonumber(frame.size) or 36
    end)
    if name:find("Combined", 1, true) then
      n = math.max(n, 144)
    end
    for j = 1, n do
      AddButton(out, seen, used, _G[name .. "Item" .. j], frame, "named")
    end
  end
  for _, child in ipairs(ChildrenOf(frame)) do
    if Forbidden(child) then
      -- skip protected frames
    elseif IsItemButton(child) then
      AddButton(out, seen, used, child, frame, "children")
    elseif IsBagFrame(child) or (depth or 0) < 6 then
      WalkButtons(child, out, seen, used, walked, (depth or 0) + 1)
    end
  end
end

local function CallEnumerator(fn, add)
  if type(fn) ~= "function" then
    return
  end
  pcall(function()
    for _, f in fn() do
      add(f, "util")
    end
  end)
end

-- Default bag windows only. Never walk UIParent: its children include
-- protected frames (CommunitiesAddDialog and others) that error when
-- an addon calls GetParent / GetID.
function S.CollectBagFrames()
  local frames, seen, origins = {}, {}, {}
  local function add(f, path)
    if not f or seen[f] or Forbidden(f) then
      return
    end
    seen[f] = true
    frames[#frames + 1] = f
    origins[f] = path
  end

  CallEnumerator(_G.ContainerFrameUtil_EnumerateContainerFrames, add)
  CallEnumerator(_G.ContainerFrameUtil_EnumerateBagFrames, add)

  local box = _G.ContainerFrameContainer
  if box and not Forbidden(box) then
    add(box, "container")
    local list
    pcall(function()
      list = box.ContainerFrames
    end)
    if type(list) == "table" then
      for _, f in pairs(list) do
        add(f, "container")
      end
    end
  end

  add(_G.ContainerFrameCombinedBags, "combined")
  for i = 1, 13 do
    add(_G["ContainerFrame" .. i], "named")
  end

  return frames, origins
end

function S.BagButtons()
  local out, seen, used, walked = {}, {}, {}, {}
  local frames, origins = S.CollectBagFrames()
  for _, frame in ipairs(frames) do
    WalkButtons(frame, out, seen, used, walked, 0)
  end
  for i = 1, 13 do
    for j = 1, 36 do
      AddButton(out, seen, used, _G["ContainerFrame" .. i .. "Item" .. j], _G["ContainerFrame" .. i], "named")
    end
  end
  local paths = {}
  for _, e in ipairs(out) do
    AddPath(paths, e.path)
  end
  S.lastDiscover = { frames = frames, origins = origins, paths = paths, buttons = out }
  return out
end

function S.PaintTags()
  S.HookBags()
  if not Core.Enabled("sell") then
    S.lastPaint = { n = 0, skips = {} }
    return 0
  end
  local n, skips = 0, {}
  for _, e in ipairs(S.BagButtons()) do
    local row
    pcall(function()
      row = RowFor(e.bag, e.slot)
    end)
    local ok, painted = pcall(S.SetTag, e.btn, row)
    if ok and painted then
      n = n + 1
    else
      local item = "none"
      if C_Container and C_Container.GetContainerItemInfo then
        local cok, ci = pcall(C_Container.GetContainerItemInfo, e.bag, e.slot)
        if cok and type(ci) == "table" and ci.itemID then
          item = tostring(ci.itemID)
        end
      end
      if item ~= "none" and #skips < 3 then
        local why = "fontstring failed"
        if not (Core.Enabled("sell") and Core.Get("sell", "tags") ~= false) then
          why = "tags off"
        elseif not row then
          why = "no item info"
        elseif not S.TagFor(row) then
          why = (row.verdict or "?") .. "/" .. (row.why or "hidden")
        elseif not ok then
          why = "paint error"
        end
        skips[#skips + 1] = string.format("bag=%s slot=%s item=%s %s", tostring(e.bag), tostring(e.slot), item, why)
      end
    end
  end
  S.lastPaint = { n = n, skips = skips }
  return n
end
local function PathText(paths)
  if not paths or #paths == 0 then
    return "none"
  end
  return table.concat(paths, "+")
end

local function FrameListText(frames)
  if not frames or #frames == 0 then
    return "none", "none"
  end
  local vis, hid = {}, {}
  for _, f in ipairs(frames) do
    if not Forbidden(f) then
      local n = FrameName(f) or ObjectType(f) or "(unnamed)"
      if IsShown(f) then
        vis[#vis + 1] = n
      else
        hid[#hid + 1] = n
      end
    end
  end
  return (#vis > 0 and table.concat(vis, ", ") or "none"),
         (#hid > 0 and table.concat(hid, ", ") or "none")
end

local function ItemIdOf(e)
  if not e or e.bag == nil or e.slot == nil then
    return "none"
  end
  if not (C_Container and C_Container.GetContainerItemInfo) then
    return "none"
  end
  local ok, ci = pcall(C_Container.GetContainerItemInfo, e.bag, e.slot)
  if ok and type(ci) == "table" and ci.itemID then
    return tostring(ci.itemID)
  end
  return "none"
end

local function ButtonText(e)
  if not e then
    return "none"
  end
  local b = e.btn
  local name = FrameName(b) or "(unnamed)"
  local typ = ObjectType(b) or "unknown"
  local has = HasMethod(b, "GetBagID") and "yes" or "no"
  return string.format("%s %s GetBagID=%s how=%s bag=%s slot=%s item=%s",
    name, typ, has, e.how or "?", tostring(e.bag), tostring(e.slot), ItemIdOf(e))
end

local function FirstButtonText(buttons)
  if not buttons or #buttons == 0 then
    return "none"
  end
  local parts = {}
  for i = 1, math.min(3, #buttons) do
    parts[#parts + 1] = ButtonText(buttons[i])
  end
  return table.concat(parts, "; ")
end

-- Two chat lines: details first, counts last, so the chat frame does not
-- cut off the numbers. A small copy window also holds the full text.
function S.DebugLines()
  local painted = S.PaintTags() or 0
  local info = S.lastDiscover or {}
  local buttons = info.buttons or S.BagButtons()
  info = S.lastDiscover or info
  local ah, v, k, q = 0, 0, 0, 0
  for _, e in ipairs(buttons) do
    local t = e.btn.nockSellTag
    local text = t and t.IsShown and t:IsShown() and t.GetText and t:GetText()
    if text == "AH" then
      ah = ah + 1
    elseif text == "V" then
      v = v + 1
    elseif text == "K" then
      k = k + 1
    elseif text == "?" then
      q = q + 1
    end
  end
  local rows = S.Scan()
  local sah, sv, sk = 0, 0, 0
  for _, r in ipairs(rows) do
    if r.verdict == "AH" then
      sah = sah + 1
    elseif r.verdict == "Vendor" then
      sv = sv + 1
    else
      sk = sk + 1
    end
  end
  local vis, hid = FrameListText(info.frames)
  local line1 = string.format(
    "Sell tags: Path: %s. Visible: %s. Hidden: %s. First button: %s.",
    PathText(info.paths), vis, hid, FirstButtonText(buttons))
  local skips = S.lastPaint and S.lastPaint.skips
  if skips and #skips > 0 then
    line1 = line1 .. " Untagged: " .. table.concat(skips, "; ") .. "."
  end
  local line2 = string.format(
    "Sell tags: %d bag buttons found, %d tags painted (AH %d, V %d, K %d, ? %d). Bag verdicts: AH %d, Vendor %d, Keep %d.",
    #buttons, painted, ah, v, k, q, sah, sv, sk)
  return line1, line2
end

function S.DebugLine()
  local a, b = S.DebugLines()
  return a .. " " .. b
end

local function FontOn(fs, size)
  local T = _G.NockTheme
  if T and T.EnsureFont then
    T.EnsureFont(fs, size or 12, "OUTLINE")
  elseif fs and fs.SetFont then
    pcall(fs.SetFont, fs, (T and T.DefaultFontPath and T.DefaultFontPath()) or "Fonts\\FRIZQT__.TTF", size or 12, "OUTLINE")
  end
end

function S.EnsureDebugCopy()
  local f = S.debugCopy
  if f then
    return f
  end
  local ok, frame = pcall(CreateFrame, "Frame", "NockSellDebug", UIParent)
  if not (ok and frame) then
    return nil
  end
  f = frame
  pcall(function()
    f:SetSize(560, 210)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    if f.SetToplevel then
      f:SetToplevel(true)
    end
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
  end)
  local bg = f.CreateTexture and f:CreateTexture(nil, "BACKGROUND")
  if bg then
    pcall(function()
      bg:SetAllPoints()
      if bg.SetColorTexture then
        bg:SetColorTexture(0.05, 0.06, 0.07, 0.94)
      end
    end)
  end
  local title = f.CreateFontString and f:CreateFontString(nil, "OVERLAY")
  if title then
    FontOn(title, 12)
    pcall(function()
      title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -8)
      title:SetText("Sell debug  —  Ctrl+C to copy")
    end)
  end
  local close = CreateFrame("Button", nil, f)
  if close then
    pcall(function()
      close:SetSize(54, 20)
      close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -6)
      local ct = close:CreateFontString(nil, "OVERLAY")
      FontOn(ct, 12)
      if ct then
        ct:SetPoint("CENTER")
        ct:SetText("Close")
        close.text = ct
      end
      close:SetScript("OnClick", function()
        f:Hide()
      end)
    end)
  end
  local edit = CreateFrame("EditBox", nil, f)
  if not edit then
    return nil
  end
  pcall(function()
    edit:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -28)
    edit:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 12)
    if edit.SetMultiLine then
      edit:SetMultiLine(true)
    end
    if edit.SetAutoFocus then
      edit:SetAutoFocus(true)
    end
    if edit.SetJustifyH then
      edit:SetJustifyH("LEFT")
    end
    if edit.SetJustifyV then
      edit:SetJustifyV("TOP")
    end
    FontOn(edit, 12)
    if edit.SetTextColor then
      edit:SetTextColor(0.9, 0.9, 0.88, 1)
    end
    if edit.SetMaxLetters then
      edit:SetMaxLetters(0)
    end
    edit:SetScript("OnEscapePressed", function()
      f:Hide()
    end)
    edit:SetScript("OnTextChanged", function(self, user)
      local want = f._nockText
      if user and want and self.GetText and self:GetText() ~= want then
        self:SetText(want)
        if self.HighlightText then
          self:HighlightText()
        end
      end
    end)
  end)
  f.edit = edit
  S.debugCopy = f
  return f
end

function S.OpenDebugCopy(text)
  local f = S.EnsureDebugCopy()
  if not f then
    return
  end
  f._nockText = text or ""
  local edit = f.edit
  pcall(function()
    f:Show()
    f:Raise()
    if edit then
      edit:SetText(f._nockText)
      if edit.HighlightText then
        edit:HighlightText()
      end
      if edit.SetFocus then
        edit:SetFocus()
      end
    end
  end)
end

function S.ShowDebug()
  local a, b = S.DebugLines()
  Core.Say(a)
  Core.Say(b)
  S.OpenDebugCopy(a .. "\n" .. b)
end
local pendingLate

-- Paint now, and again shortly after Blizzard finishes creating pooled slots.
local function PaintSoon()
  S.HookBags()
  pcall(S.PaintTags)
  if pendingLate or not (C_Timer and C_Timer.After) then
    return
  end
  pendingLate = true
  C_Timer.After(0.2, function()
    pendingLate = false
    S.HookBags()
    pcall(S.PaintTags)
  end)
end
S.SoonTags = PaintSoon

local hookedNames, hookedFrames = {}, {}

local function HookOneFrame(frame)
  if not frame or hookedFrames[frame] or Forbidden(frame) then
    return
  end
  hookedFrames[frame] = true
  if hooksecurefunc then
    for _, method in ipairs({ "UpdateItems", "Update", "UpdateItemSlots", "UpdateItemLayout", "RefreshItems" }) do
      if HasMethod(frame, method) then
        pcall(hooksecurefunc, frame, method, PaintSoon)
      end
    end
  end
  if not Forbidden(frame) then
    pcall(function()
      if frame.HookScript then
        frame:HookScript("OnShow", PaintSoon)
      end
    end)
  end
end

-- hooksecurefunc only; never replace a Blizzard function. Safe at load
-- because it does not walk frames.
local function HookGlobals()
  if not hooksecurefunc then
    return
  end
  for _, name in ipairs({
    "ContainerFrame_Update", "ContainerFrame_UpdateAll", "ContainerFrame_GenerateFrame",
    "ContainerFrame_OnShow", "ContainerFrameItemButton_Update", "ContainerFrame_UpdateItem",
    "OpenAllBags", "ToggleAllBags", "OpenBackpack", "ToggleBackpack", "ToggleBag",
    "OpenBag", "CloseBag", "CloseAllBags",
  }) do
    if not hookedNames[name] and type(_G[name]) == "function" then
      hookedNames[name] = true
      pcall(hooksecurefunc, name, function(frame)
        if type(frame) == "table" then
          HookOneFrame(frame)
        end
        PaintSoon()
      end)
    end
  end
end

function S.HookBags()
  HookGlobals()
  local frames = S.CollectBagFrames()
  for _, frame in ipairs(frames) do
    HookOneFrame(frame)
  end
end

Core.On("BAG_UPDATE", "sell", PaintSoon)
Core.On("BAG_UPDATE_DELAYED", "sell", PaintSoon)
Core.On("BAG_OPEN", "sell", PaintSoon)
Core.On("BAG_CLOSED", "sell", PaintSoon)
Core.On("PLAYER_LOGIN", "sell", function()
  S.HookBags()
  PaintSoon()
end)
Core.On("PLAYER_ENTERING_WORLD", "sell", function()
  S.HookBags()
  PaintSoon()
end)
Core.On("AUCTION_HOUSE_CLOSED", "sell", PaintSoon)
HookGlobals()

-- Merchant button ----------------------------------------------------------------------------------------

local panel
local queue, soldN, soldCopper = {}, 0, 0
local atMerchant = false

function S.Refresh()
  if not panel then
    return
  end
  local list, total = S.VendorList()
  panel.list = list
  local th = Nock.UIKit.Theme()
  if soldN > 0 and #queue > 0 then
    panel.text:SetText(string.format("Selling… %d left", #queue))
    panel.button:SetOn(false)
  elseif #list == 0 then
    panel.text:SetText("Nothing marked Vendor")
    panel.button:SetOn(false)
  else
    panel.text:SetText(string.format("%d item%s marked Vendor  ·  %s", #list, #list == 1 and "" or "s", Nock.Gold.Short(total)))
    panel.button:SetOn(true)
  end
  Nock.UIKit.Color(panel.text, th.sub)
end

function S.StillSame(it)
  if not (C_Container and C_Container.GetContainerItemInfo) then
    return false
  end
  local ok, ci = pcall(C_Container.GetContainerItemInfo, it.bag, it.slot)
  if not ok or type(ci) ~= "table" then
    return false
  end
  if ci.itemID ~= it.id or ci.isLocked or ci.hasNoValue then
    return false
  end
  -- still the same verdict? (a mark or a price may have changed)
  local row = RowFor(it.bag, it.slot)
  return row ~= nil and row.verdict == "Vendor" and S.CanSell(row, row.verdict, row.marked)
end

local function Batch()
  if not atMerchant then
    queue = {}
    return
  end
  local n = 0
  while #queue > 0 and n < S.BATCH do
    local it = table.remove(queue, 1)
    if S.StillSame(it) then
      local f = (C_Container and C_Container.UseContainerItem) or UseContainerItem
      if f then
        pcall(f, it.bag, it.slot)
        soldN = soldN + 1
        soldCopper = soldCopper + (it.price or 0) * (it.count or 1)
        n = n + 1
      end
    end
  end
  if #queue > 0 and C_Timer and C_Timer.After then
    C_Timer.After(0.3, Batch)
  else
    queue = {}
    if soldN > 0 then
      Core.Say(string.format("Sold %d item%s for %s (Vendor-marked).", soldN, soldN == 1 and "" or "s", Nock.Gold.Short(soldCopper)))
    end
    soldN, soldCopper = 0, 0
    S.Refresh()
  end
end

-- Called by the button; also tested directly. Only ever from a click.
function S.SellMarked()
  if not atMerchant then
    return false, "Open a merchant first."
  end
  if #queue > 0 then
    return false, "Already selling."
  end
  local list = S.VendorList()
  if #list == 0 then
    return false, "Nothing is marked Vendor."
  end
  queue, soldN, soldCopper = list, 0, 0
  Batch()
  return true
end

function S.EnsurePanel()
  if panel or Core.Get("sell", "button") == false then
    return panel
  end
  local host = _G.MerchantFrame
  local Kit = Nock.UIKit
  if not (host and Kit) then
    return nil
  end
  local f = CreateFrame("Frame", "NockSellPanel", host)
  f:SetSize(330, 30)
  f:SetPoint("TOPLEFT", host, "BOTTOMLEFT", 0, -4)
  Kit.Box(f)
  f.button = Kit.Button(f, 120, 20, "SELL VENDOR-MARKED", function()
    local ok, msg = S.SellMarked()
    if not ok then
      Core.Say(msg)
    end
  end)
  f.button:SetSize(150, 20)
  f.button:SetPoint("RIGHT", f, "RIGHT", -8, 0)
  f.text = Kit.Text(f, 12)
  f.text:SetPoint("LEFT", f, "LEFT", 12, 0)
  f.text:SetPoint("RIGHT", f.button, "LEFT", -8, 0)
  panel = f
  S.panel = f
  Kit.PaintBox(f)
  Kit.PaintButton(f.button, false)
  return f
end

Core.On("MERCHANT_SHOW", "sell", function()
  atMerchant = true
  local f = S.EnsurePanel()
  if f then
    f:SetShown(Core.Get("sell", "button") ~= false)
    S.Refresh()
  end
  S.SoonTags()
end)
Core.On("MERCHANT_CLOSED", "sell", function()
  atMerchant = false
  queue = {}
  S.SoonTags()
end)
Core.On("BAG_UPDATE_DELAYED", "sell", function()
  if atMerchant then
    S.Refresh()
  end
end)

-- Slash and Field Kit -------------------------------------------------------------------------------------------

local function ItemIdFrom(text)
  return tonumber(tostring(text or ""):match("item:(%d+)"))
end

function S.Summary()
  local rows = S.Scan()
  local ah, vend, keep = { n = 0, v = 0 }, { n = 0, v = 0 }, { n = 0, v = 0 }
  for _, r in ipairs(rows) do
    if r.quality ~= 0 then
      local b = r.verdict == "AH" and ah or (r.verdict == "Vendor" and vend or keep)
      b.n = b.n + 1
      b.v = b.v + ((r.verdict == "AH" and r.detail.net) or (r.price or 0) * (r.count or 1))
    end
  end
  return rows, ah, vend, keep
end

function S.StatusLines()
  local rows, ah, vend, keep = S.Summary()
  local short = Nock.Gold.Short
  local out = {}
  out[#out + 1] = string.format("Post on the AH: %d item%s, about %s after the cut.", ah.n, ah.n == 1 and "" or "s", short(ah.v))
  out[#out + 1] = string.format("Vendor: %d item%s, %s (greys sell by themselves).", vend.n, vend.n == 1 and "" or "s", short(vend.v))
  out[#out + 1] = string.format("Keep: %d item%s.", keep.n, keep.n == 1 and "" or "s")
  local top = {}
  for _, r in ipairs(rows) do
    if r.verdict == "AH" then
      top[#top + 1] = r
    end
  end
  table.sort(top, function(a, b) return a.detail.net > b.detail.net end)
  if #top > 0 then
    local parts = {}
    for i = 1, math.min(4, #top) do
      parts[#parts + 1] = string.format("%s%s %s", top[i].name or "?", top[i].count > 1 and (" x" .. top[i].count) or "", short(top[i].detail.net))
    end
    out[#out + 1] = "Best to post: " .. table.concat(parts, ", ")
  end
  if not (Nock.Prices and Nock.Prices.Count() > 0) and not (Nock.Prices and Nock.Prices.HasAuctionator()) then
    out[#out + 1] = "No auction prices yet: scan the Auction House (/nock scan) so Nock can compare."
  end
  return out
end

function S:Slash(rest)
  rest = rest or ""
  local word, arg = rest:match("^(%S+)%s*(.*)$")
  if word == "ah" or word == "vendor" or word == "keep" or word == "clear" then
    local id = ItemIdFrom(arg)
    if not id then
      return Core.Say("Shift-click an item into the line: /nock sell " .. word .. " [item]")
    end
    local name = (Nock.Gold.Info(id) or {}).name or ("item " .. id)
    if word == "clear" then
      S.Marks()[id] = nil
      Core.Say(name .. ": back to the advisor.")
    else
      local v = ({ ah = "AH", vendor = "Vendor", keep = "Keep" })[word]
      S.Mark(id, v)
      Core.Say(name .. ": marked " .. v .. ".")
    end
    S.SoonTags()
    return
  elseif word == "margin" then
    local n = tonumber(arg)
    if n and n >= 0 and n <= 500 then
      Core.Set("sell", "margin", n)
    end
    return Core.Say(string.format("The auction must beat the vendor by %d%% (at least %s).", Core.Get("sell", "margin"), Nock.Gold.Short(S.MARGIN_ABS)))
  elseif word == "tags" or word == "button" or word == "tip" then
    local v
    if arg == "on" then v = true elseif arg == "off" then v = false else v = Core.Get("sell", word) == false end
    Core.Set("sell", word, v)
    S.SoonTags()
    return Core.Say("Sell advisor " .. word .. ": " .. (v and "on" or "off"))
  elseif word == "debug" then
    return S.ShowDebug()
  end
  for _, l in ipairs(S.StatusLines()) do
    Core.Say(l)
  end
end

function S:Report()
  return S.StatusLines()
end
