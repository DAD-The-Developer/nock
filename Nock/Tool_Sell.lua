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
  local info = G and G.Info(ci.hyperlink or ci.itemID)
  if not info then
    return nil
  end
  local row = { id = ci.itemID, count = ci.stackCount or 1, quality = info.quality, classID = info.classID, price = info.price,
    noValue = ci.hasNoValue, locked = ci.isLocked, bound = ci.isBound == true, link = info.link, name = info.name }
  row.verdict, row.why, row.detail = S.Verdict(row)
  row.marked = row.detail.marked and row.verdict == "Vendor" or false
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

local function TagOf(btn)
  local t = btn.nockSellTag
  if t then
    return t
  end
  if not btn.CreateFontString then
    return nil
  end
  local ok, fs = pcall(btn.CreateFontString, btn, nil, "OVERLAY", nil, 7)
  if not (ok and fs) then
    ok, fs = pcall(btn.CreateFontString, btn, nil, "OVERLAY")
  end
  if not (ok and fs) then
    return nil
  end
  t = fs
  local T = _G.NockTheme
  if T and T.EnsureFont then
    T.EnsureFont(t, 10, "OUTLINE")
  elseif t.SetFont then
    pcall(t.SetFont, t, "Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
  end
  t:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -2, -2)
  btn.nockSellTag = t
  return t
end

function S.SetTag(btn, row)
  local def = Core.Enabled("sell") and Core.Get("sell", "tags") ~= false and S.TagFor(row)
  if not def then
    if btn.nockSellTag then
      btn.nockSellTag:Hide()
    end
    return false
  end
  local t = TagOf(btn)
  if not t then
    return false
  end
  t:SetText(def[1])
  t:SetTextColor(def[2], def[3], def[4], 1)
  t:Show()
  return true
end

-- Bag id for a container item button. Forever's modern buttons have
-- GetBagID; Classic-style ContainerFrameNItemM buttons do not, and use the
-- parent frame's id (the bag) and the button's id (the slot).
function S.BagOf(btn, frame)
  if not btn then
    return nil
  end
  if type(btn.GetBagID) == "function" then
    local ok, bag = pcall(btn.GetBagID, btn)
    if ok and tonumber(bag) then
      return tonumber(bag)
    end
  end
  if type(btn.bagID) == "number" then
    return btn.bagID
  end
  local parent = btn.GetParent and btn:GetParent()
  if parent and parent ~= btn and type(parent.GetID) == "function" then
    local ok, id = pcall(parent.GetID, parent)
    if ok and tonumber(id) then
      return tonumber(id)
    end
  end
  if parent and parent ~= btn and type(parent.GetBagID) == "function" then
    local ok, id = pcall(parent.GetBagID, parent)
    if ok and tonumber(id) then
      return tonumber(id)
    end
  end
  if frame and frame ~= btn and type(frame.GetID) == "function" then
    local ok, id = pcall(frame.GetID, frame)
    if ok and tonumber(id) then
      return tonumber(id)
    end
  end
  if frame and frame ~= btn and type(frame.GetBagID) == "function" then
    local ok, id = pcall(frame.GetBagID, frame)
    if ok and tonumber(id) then
      return tonumber(id)
    end
  end
end

function S.SlotOf(btn)
  if not (btn and type(btn.GetID) == "function") then
    return nil
  end
  local ok, id = pcall(btn.GetID, btn)
  if ok and tonumber(id) then
    return tonumber(id)
  end
end

local MAX_BAG_FRAMES, MAX_BAG_SLOTS, MAX_COMBINED_SLOTS = 13, 36, 144

local function addButton(out, seen, btn, frame)
  if not btn or seen[btn] then
    return
  end
  local bag, slot = S.BagOf(btn, frame), S.SlotOf(btn)
  if bag and slot then
    seen[btn] = true
    out[#out + 1] = { btn = btn, bag = bag, slot = slot }
  end
end

local function buttonsOn(frame, out, seen)
  if not frame then
    return
  end
  local items = {}
  if type(frame.EnumerateValidItems) == "function" then
    local ok = pcall(function()
      for _, b in frame:EnumerateValidItems() do
        items[#items + 1] = b
      end
    end)
    if not ok then
      items = {}
    end
  end
  if #items == 0 then
    local list = frame.Items or frame.items
    if type(list) == "table" then
      for _, b in ipairs(list) do
        items[#items + 1] = b
      end
    end
  end
  local name = frame.GetName and frame:GetName()
  if type(name) == "string" and name ~= "" then
    local n = tonumber(frame.size) or MAX_BAG_SLOTS
    if name:find("Combined", 1, true) then
      n = math.max(n, MAX_COMBINED_SLOTS)
    end
    for j = 1, n do
      local b = _G[name .. "Item" .. j]
      if b then
        items[#items + 1] = b
      end
    end
  end
  for _, b in ipairs(items) do
    addButton(out, seen, b, frame)
  end
end

-- Default bag frames: combined bags, ContainerFrame1–13, and named
-- ContainerFrameNItemM buttons (Forever may have any of these).
function S.BagButtons()
  local out, seen = {}, {}
  buttonsOn(_G.ContainerFrameCombinedBags, out, seen)
  for i = 1, MAX_BAG_FRAMES do
    local frame = _G["ContainerFrame" .. i]
    buttonsOn(frame, out, seen)
    for j = 1, MAX_BAG_SLOTS do
      addButton(out, seen, _G["ContainerFrame" .. i .. "Item" .. j], frame)
    end
  end
  return out
end

function S.PaintTags()
  S.HookBags()
  if not Core.Enabled("sell") then
    return 0
  end
  local n = 0
  for _, e in ipairs(S.BagButtons()) do
    if S.SetTag(e.btn, RowFor(e.bag, e.slot)) then
      n = n + 1
    end
  end
  return n
end

-- One line for /nock sell debug: what the bag frames and the advisor see.
function S.DebugLine()
  local painted = S.PaintTags() or 0
  local buttons = S.BagButtons()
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
  return string.format(
    "Sell tags: %d bag buttons found, %d tags painted (AH %d, V %d, K %d, ? %d). Bag verdicts: AH %d, Vendor %d, Keep %d.",
    #buttons, painted, ah, v, k, q, sah, sv, sk)
end

local pendingTags
local function SoonTags()
  if pendingTags then
    if C_Timer and C_Timer.After then
      -- already queued; still try a hook in case frames appeared
      S.HookBags()
    end
    return
  end
  S.HookBags()
  if not (C_Timer and C_Timer.After) then
    pcall(S.PaintTags)
    return
  end
  pendingTags = true
  C_Timer.After(0.3, function()
    pendingTags = false
    pcall(S.PaintTags)
  end)
end
S.SoonTags = SoonTags

local hookedNames, hookedFrames = {}, {}

local function AfterBagUpdate()
  pcall(S.PaintTags)
end

function S.HookBags()
  if hooksecurefunc then
    for _, name in ipairs({
      "ContainerFrame_Update", "ContainerFrame_UpdateAll",
      "OpenAllBags", "ToggleAllBags", "OpenBackpack", "ToggleBackpack", "ToggleBag",
    }) do
      if not hookedNames[name] and type(_G[name]) == "function" then
        hookedNames[name] = true
        pcall(hooksecurefunc, name, AfterBagUpdate)
      end
    end
  end
  local function hookFrame(frame)
    if not frame or hookedFrames[frame] then
      return
    end
    hookedFrames[frame] = true
    if hooksecurefunc then
      if type(frame.UpdateItems) == "function" then
        pcall(hooksecurefunc, frame, "UpdateItems", AfterBagUpdate)
      end
      if type(frame.Update) == "function" then
        pcall(hooksecurefunc, frame, "Update", AfterBagUpdate)
      end
    end
    if frame.HookScript then
      pcall(frame.HookScript, frame, "OnShow", AfterBagUpdate)
    end
  end
  hookFrame(_G.ContainerFrameCombinedBags)
  for i = 1, MAX_BAG_FRAMES do
    hookFrame(_G["ContainerFrame" .. i])
  end
end

Core.On("BAG_UPDATE", "sell", SoonTags)
Core.On("BAG_UPDATE_DELAYED", "sell", SoonTags)
Core.On("PLAYER_LOGIN", "sell", function()
  S.HookBags()
  SoonTags()
end)
Core.On("PLAYER_ENTERING_WORLD", "sell", function()
  S.HookBags()
  SoonTags()
end)
Core.On("AUCTION_HOUSE_CLOSED", "sell", SoonTags)
S.HookBags()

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
    return Core.Say(S.DebugLine())
  end
  for _, l in ipairs(S.StatusLines()) do
    Core.Say(l)
  end
end

function S:Report()
  return S.StatusLines()
end
