--[[
  Nock 3.14.0: Auction House price memory.

  Nock keeps its own prices, so item values work without Auctionator.
  Open the Auction House and press Scan prices (or let it scan by itself,
  /nock scan auto). Nock stores, per item, the lowest buyout it saw and a
  recent median of those lows, with the time, in NockDB.prices[realm-faction].
  Prices age out: older than 7 days they are not used and are deleted; the
  tooltip says how old a price is. With Auctionator installed Nock reads its
  price too (Auctionator.API.v1) and uses whichever is fresher. Every value
  Nock shows (tooltips, bag value, keep tag, the farm meter, the sell
  advisor) comes from Prices.Price.

  WoW Forever has only the modern auction house (C_AuctionHouse). The legacy
  QueryAuctionItems / CanSendAuctionQuery calls are missing there, so the scan
  is an empty browse query paged with RequestMoreBrowseResults, one request at
  a time and only when IsThrottledMessageSystemReady() says so, never while
  Blizzard's own search is running or the Sell tab is open. If a client has
  only the legacy API, Nock queries one item at a time and waits for
  CanSendAuctionQuery() before each.

  /nock scan         scan now (Auction House must be open); /nock scan stop
  /nock scan auto    scan your bag items and tracked items when it opens
  /nock scan all     scan and keep every item's price (up to 2500)
  /nock prices       stats: how many prices, how old, last scan
]]

local Nock = _G.Nock
local Core = Nock and Nock.Core
if not Core then
  return
end

-- Small UI kit shared by the 3.14 panels (Nock's square, quiet style) ---------------------

local Kit = {}
Nock.UIKit = Kit

function Kit.Theme()
  local A = Nock.Alerts
  local th = A and A.Theme and Core.Call(A.Theme, A)
  if type(th) == "table" then
    return th
  end
  return {
    bgTop = { 0.075, 0.085, 0.075, 0.94 }, bgBottom = { 0.035, 0.042, 0.038, 0.94 },
    trim = { 0.74, 0.68, 0.50, 0.85 }, inner = { 0, 0, 0, 0.65 },
    title = { 0.96, 0.95, 0.90 }, sub = { 0.70, 0.76, 0.72 }, accent = { info = { 0.30, 0.85, 0.58 } },
  }
end

function Kit.Font(fs, size)
  local T = _G.NockTheme
  if T and T.EnsureFont then
    T.EnsureFont(fs, size, "")
  elseif fs.SetFont then
    pcall(fs.SetFont, fs, "Fonts\\FRIZQT__.TTF", size, "")
  end
  if fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.9)
  end
  if fs.SetWordWrap then
    fs:SetWordWrap(false)
  end
end

function Kit.Solid(parent, layer, sub)
  local t = parent:CreateTexture(nil, layer, nil, sub or 0)
  if t.SetSnapToPixelGrid then
    t:SetSnapToPixelGrid(true)
    t:SetTexelSnappingBias(0)
  end
  return t
end

function Kit.Text(parent, size, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  Kit.Font(fs, size)
  fs:SetJustifyH(justify or "LEFT")
  if fs.SetJustifyV then
    fs:SetJustifyV("MIDDLE")
  end
  return fs
end

function Kit.Color(fs, c, a)
  fs:SetTextColor(c[1], c[2], c[3], a or 1)
end

-- A square card: background, 1px trim, accent bar on the left.
function Kit.Box(f)
  f.bg = Kit.Solid(f, "BACKGROUND")
  f.bg:SetPoint("TOPLEFT", 1, -1)
  f.bg:SetPoint("BOTTOMRIGHT", -1, 1)
  f.edges = {}
  for i, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
    { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
    local e = Kit.Solid(f, "BORDER")
    e:SetPoint(spec[1])
    e:SetPoint(spec[2])
    if spec[3] then e:SetHeight(1) else e:SetWidth(1) end
    f.edges[i] = e
  end
  f.accent = Kit.Solid(f, "ARTWORK")
  f.accent:SetPoint("TOPLEFT", 1, -1)
  f.accent:SetPoint("BOTTOMLEFT", 1, 1)
  f.accent:SetWidth(3)
  return f
end

function Kit.PaintBox(f, th)
  th = th or Kit.Theme()
  local top = th.bgTop
  f.bg:SetColorTexture(top[1], top[2], top[3], top[4] or 0.94)
  for _, e in ipairs(f.edges) do
    e:SetColorTexture(th.trim[1], th.trim[2], th.trim[3], th.trim[4] or 1)
  end
  local acc = (th.accent and th.accent.info) or { 0.4, 0.92, 0.62 }
  f.accent:SetColorTexture(acc[1], acc[2], acc[3], 1)
end

-- A flat square button.
function Kit.Button(parent, w, h, label, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.nockBg = Kit.Solid(b, "BACKGROUND")
  b.nockBg:SetAllPoints()
  b.nockEdges = {}
  for i, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
    { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
    local e = Kit.Solid(b, "BORDER")
    e:SetPoint(spec[1])
    e:SetPoint(spec[2])
    if spec[3] then e:SetHeight(1) else e:SetWidth(1) end
    b.nockEdges[i] = e
  end
  b.nockText = Kit.Text(b, 11, "CENTER")
  b.nockText:SetPoint("CENTER", b, "CENTER", 0, 0)
  b.nockText:SetText(label or "")
  b.nockEnabled = true
  function b:SetLabel(t) self.nockText:SetText(t) end
  function b:SetOn(on)
    self.nockEnabled = on and true or false
    Kit.PaintButton(self, false)
  end
  b:SetScript("OnEnter", function(self) Kit.PaintButton(self, true) end)
  b:SetScript("OnLeave", function(self) Kit.PaintButton(self, false) end)
  b:SetScript("OnClick", function(self)
    if self.nockEnabled and onClick then
      onClick(self)
    end
  end)
  Kit.PaintButton(b, false)
  return b
end

function Kit.PaintButton(b, hot)
  local th = Kit.Theme()
  local t = th.trim
  b.nockBg:SetColorTexture(t[1], t[2], t[3], (hot and b.nockEnabled) and 0.30 or 0.14)
  for _, e in ipairs(b.nockEdges) do
    e:SetColorTexture(t[1], t[2], t[3], b.nockEnabled and 0.75 or 0.30)
  end
  local c = b.nockEnabled and th.title or th.sub
  b.nockText:SetTextColor(c[1], c[2], c[3], b.nockEnabled and 1 or 0.6)
end

-- Module ---------------------------------------------------------------------------------

local P = Core.Register({
  id = "prices",
  name = "Auction price memory",
  desc = "Scan the Auction House for prices Nock remembers (per realm and faction). Works without Auctionator.",
  cmd = { "prices" },
  defaults = { on = true, auto = false, button = true, all = false },
  options = {
    { key = "button", label = "Scan prices button under the Auction House window" },
    { key = "auto", label = "Scan my bag items and tracked items automatically when the Auction House opens" },
  },
  help = {
    "/nock scan — scan prices now (Auction House open)   /nock scan stop | auto | all   /nock prices — price memory stats",
  },
})
Nock.Prices = P

P.STALE_AGE = 7 * 86400      -- older than this a price is not used and is deleted
P.OLD_LABEL = 86400          -- the tooltip says "d old" from here
P.ADVISOR_AGE = 3 * 86400    -- the sell advisor only trusts prices this fresh
P.ASSUME_AUCTIONATOR = 86400 -- Auctionator without an age API is treated as this old
P.HIST = 5                   -- scans kept for the recent median
P.MEDIAN_MIN = 3             -- scans needed before the median replaces the latest low
P.CUT = 0.05                 -- the auction house cut
P.OTHER_QUIET = 2            -- seconds to leave Blizzard's own queries alone
P.LEGACY_GAP = 0.6           -- seconds between legacy queries, on top of CanSendAuctionQuery
P.STALL = 25                 -- seconds without progress before a scan gives up
P.WATCH_MAX = 60             -- most items a legacy (one query per item) scan will ask for
P.STORE_MAX = 2500

function P.Now()
  return (GetServerTime and GetServerTime()) or (time and time()) or 0
end

local function Clock()
  return Core.Now()
end

-- Storage ------------------------------------------------------------------------------------

function P.Key()
  local realm = (GetRealmName and GetRealmName()) or "?"
  local fac = (UnitFactionGroup and UnitFactionGroup("player")) or "?"
  return tostring(realm) .. "-" .. tostring(fac)
end

function P.DB()
  _G.NockDB = _G.NockDB or {}
  local db = _G.NockDB
  if type(db.prices) ~= "table" then
    db.prices = {}
  end
  local k = P.Key()
  local t = db.prices[k]
  if type(t) ~= "table" then
    t = {}
    db.prices[k] = t
  end
  if type(t.items) ~= "table" then
    t.items = {}
  end
  return t
end

function P.Median(list)
  local n = #list
  if n == 0 then
    return nil
  end
  local t = {}
  for i = 1, n do
    t[i] = list[i]
  end
  table.sort(t)
  if n % 2 == 1 then
    return t[(n + 1) / 2]
  end
  return math.floor((t[n / 2] + t[n / 2 + 1]) / 2 + 0.5)
end

-- One scan's lowest buyout for an item. `stamp` is the scan time; a second
-- reading in the same scan only lowers the low.
function P.Record(id, minBuyout, stamp)
  id, minBuyout = tonumber(id), tonumber(minBuyout)
  if not id or not minBuyout or minBuyout <= 0 then
    return nil
  end
  stamp = stamp or P.Now()
  local items = P.DB().items
  local r = items[id]
  if type(r) ~= "table" then
    r = { h = {} }
    items[id] = r
  end
  if type(r.h) ~= "table" then
    r.h = {}
  end
  local last = r.h[#r.h]
  if last and last[1] == stamp then
    last[2] = math.min(last[2], math.floor(minBuyout))
  else
    r.h[#r.h + 1] = { stamp, math.floor(minBuyout) }
  end
  -- keep the recent scans only, and nothing past the age limit
  local keep = {}
  for _, e in ipairs(r.h) do
    if stamp - e[1] <= P.STALE_AGE then
      keep[#keep + 1] = e
    end
  end
  while #keep > P.HIST do
    table.remove(keep, 1)
  end
  r.h = keep
  local mins = {}
  for _, e in ipairs(keep) do
    mins[#mins + 1] = e[2]
  end
  r.min = keep[#keep][2]
  r.med = P.Median(mins)
  r.n = #keep
  r.t = keep[#keep][1]
  return r
end

-- Delete prices past the age limit. -> how many went.
function P.Purge(now)
  now = now or P.Now()
  local items, gone = P.DB().items, 0
  for id, r in pairs(items) do
    if type(r) ~= "table" or not r.t or now - r.t > P.STALE_AGE then
      items[id] = nil
      gone = gone + 1
    end
  end
  return gone
end

function P.Count(now)
  now = now or P.Now()
  local n, fresh, day, old = 0, 0, 0, 0
  for _, r in pairs(P.DB().items) do
    if type(r) == "table" and r.t then
      n = n + 1
      local age = now - r.t
      if age <= P.OLD_LABEL then fresh = fresh + 1 elseif age <= P.ADVISOR_AGE then day = day + 1 else old = old + 1 end
    end
  end
  return n, fresh, day, old
end

-- Auctionator ---------------------------------------------------------------------------------

function P.HasAuctionator()
  local A = _G.Auctionator
  return type(A) == "table" and type(A.API) == "table" and type(A.API.v1) == "table" and true or false
end

-- -> copper, age in seconds or nil. Every call guarded.
function P.ReadAuctionator(link, id)
  if not P.HasAuctionator() then
    return nil
  end
  local api = _G.Auctionator.API.v1
  local v
  if not link and id and GetItemInfo then
    local _, l = GetItemInfo(id)
    link = l
  end
  if link and type(api.GetAuctionPriceByItemLink) == "function" then
    local ok, p = pcall(api.GetAuctionPriceByItemLink, "Nock", link)
    v = ok and tonumber(p) or nil
  end
  if not v and id and type(api.GetAuctionPriceByItemID) == "function" then
    local ok, p = pcall(api.GetAuctionPriceByItemID, "Nock", id)
    v = ok and tonumber(p) or nil
  end
  if not v or v <= 0 then
    return nil
  end
  local age
  if id and type(api.GetAuctionAgeByItemID) == "function" then
    local ok, d = pcall(api.GetAuctionAgeByItemID, "Nock", id)
    d = ok and tonumber(d) or nil
    if d then
      age = d * 86400
    end
  end
  return v, age
end

function P.Describe(src, age)
  if src == "Nock scan" then
    if not age or age < 3600 then
      return "Nock scan, just now"
    elseif age < 86400 then
      return string.format("Nock scan, %dh ago", math.floor(age / 3600))
    end
    return string.format("Nock scan, %dd old", math.floor(age / 86400))
  end
  if src == "Auctionator" and age and age >= 86400 then
    return string.format("Auctionator, %dd old", math.floor(age / 86400))
  end
  return src
end

-- The price Nock shows: the fresher of its own scan and Auctionator.
-- -> copper, label, age (seconds, may be nil), source ("Nock scan" | "Auctionator")
function P.Price(id, link)
  id = tonumber(id) or (link and tonumber(tostring(link):match("item:(%d+)")))
  local own, ownAge
  local r = id and P.DB().items[id]
  if type(r) == "table" and r.t then
    local age = P.Now() - r.t
    if age >= 0 and age <= P.STALE_AGE then
      own = ((r.n or 1) >= P.MEDIAN_MIN and r.med) or r.min
      ownAge = age
    end
  end
  local auc, aucAge = P.ReadAuctionator(link, id)
  if own and auc then
    if ownAge <= (aucAge or P.ASSUME_AUCTIONATOR) then
      auc = nil
    else
      own = nil
    end
  end
  if own then
    return own, P.Describe("Nock scan", ownAge), ownAge, "Nock scan"
  elseif auc then
    return auc, P.Describe("Auctionator", aucAge), aucAge, "Auctionator"
  end
  return nil
end

-- Items to look for -------------------------------------------------------------------------

-- Bag items, items Nock tracks (looted on farm sessions, already priced). -> set, ordered list
function P.Watch()
  local want, list = {}, {}
  local function add(id)
    id = tonumber(id)
    if id and not want[id] then
      want[id] = true
      list[#list + 1] = id
    end
  end
  for _, it in ipairs(Core.Bags() or {}) do
    if (it.quality or 1) > 0 and it.classID ~= 12 and not it.noValue then
      add(it.id)
    end
  end
  local farm = _G.NockDB and _G.NockDB.farm
  for _, id in ipairs((farm and farm.seen) or {}) do
    add(id)
  end
  local mine = {}
  for id, r in pairs(P.DB().items) do
    if type(r) == "table" and r.t then
      mine[#mine + 1] = { id = id, t = r.t }
    end
  end
  table.sort(mine, function(a, b) return a.t < b.t end) -- stalest first
  for _, e in ipairs(mine) do
    add(e.id)
  end
  return want, list
end

-- Scanning ----------------------------------------------------------------------------------------

P.lastOther = -100
function P.NoteOther()
  if not P.sending then
    P.lastOther = Clock()
  end
end

function P.Backend()
  local AH = _G.C_AuctionHouse
  if type(AH) == "table" and type(AH.SendBrowseQuery) == "function" then
    return "browse"
  end
  if type(_G.QueryAuctionItems) == "function" and type(_G.CanSendAuctionQuery) == "function" then
    return "legacy"
  end
  return nil
end

local function SellTabBusy()
  local f = _G.AuctionHouseFrame
  if not (f and f.GetDisplayMode) then
    return false
  end
  local ok, mode = pcall(f.GetDisplayMode, f)
  local E = _G.AuctionHouseFrameDisplayMode
  if not (ok and type(E) == "table") then
    return false
  end
  return mode == E.ItemSell or mode == E.CommoditiesSell or mode == E.Auctions
end
P.SellTabBusy = SellTabBusy

-- Is it polite to send a query right now? (the throttle check)
function P.CanQuery()
  local s = P.scan
  local now = Clock()
  if s and s.mode == "legacy" then
    local ok, can = pcall(_G.CanSendAuctionQuery)
    if not ok or can ~= true then
      return false
    end
    return now - (s.lastQuery or -100) >= P.LEGACY_GAP and now - P.lastOther >= P.OTHER_QUIET
  end
  local f = _G.C_AuctionHouse and _G.C_AuctionHouse.IsThrottledMessageSystemReady
  if type(f) == "function" then
    local ok, ready = pcall(f)
    if ok and ready == false then
      return false
    end
  end
  if now - P.lastOther < P.OTHER_QUIET then
    return false
  end
  return not SellTabBusy()
end

local function Later(sec, force)
  local s = P.scan
  if not s or (s.timer and not force) then
    return
  end
  s.timer = true
  if C_Timer and C_Timer.After then
    C_Timer.After(sec, function()
      local cur = P.scan
      if cur == s then
        s.timer = nil
        P.Pump()
      end
    end)
  end
end

function P.Absorb(s, id, price)
  s.seen = s.seen + 1
  if (s.all or s.want[id]) and price and price > 0 then
    local old = s.mins[id]
    s.mins[id] = old and math.min(old, price) or price
  end
end

function P.Start(opts)
  opts = opts or {}
  if not P.ahOpen then
    return false, "Open the Auction House first."
  end
  if P.scan then
    return false, "A scan is already running."
  end
  local mode = P.Backend()
  if not mode then
    return false, "This client has no Auction House query Nock can use."
  end
  local all = opts.all or Core.Get("prices", "all") == true
  local want, list = P.Watch()
  if not all and #list == 0 then
    return false, "Nothing to look for: no sellable items in your bags and none tracked. /nock scan all keeps every price."
  end
  if mode == "legacy" and #list > P.WATCH_MAX then
    for i = #list, P.WATCH_MAX + 1, -1 do
      want[list[i]] = nil
      list[i] = nil
    end
  end
  P.scan = { mode = mode, want = want, list = list, all = all, mins = {}, seen = 0, consumed = 0, queries = 0,
    state = "ready", started = Clock(), stamp = P.Now(), lastProgress = Clock(), idx = 0, auto = opts.auto }
  P.Status()
  P.Pump()
  return true
end

function P.Cancel(why)
  if P.scan then
    P.Finish(why or "cancel")
  end
end

function P.Pump()
  local s = P.scan
  if not s then
    return
  end
  if not P.ahOpen then
    return P.Finish("closed")
  end
  if Clock() - s.lastProgress > P.STALL then
    return P.Finish("timeout")
  end
  if s.state ~= "ready" or not P.CanQuery() then
    return Later(0.5)
  end
  P.sending = true
  local ok, err
  if s.mode == "browse" then
    local AH = _G.C_AuctionHouse
    if s.queries == 0 then
      ok, err = pcall(AH.SendBrowseQuery, { searchString = "", sorts = {}, filters = {}, itemClassFilters = {} })
    else
      ok, err = pcall(AH.RequestMoreBrowseResults)
    end
    s.queries = s.queries + 1
    s.state = "wait"
    s.lastProgress = Clock()
  else
    s.idx = s.idx + 1
    local id = s.list[s.idx]
    if not id then
      P.sending = false
      return P.Finish("done")
    end
    local name = (C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(id)) or (GetItemInfo and GetItemInfo(id))
    if type(name) ~= "string" then
      P.sending = false
      return Later(0.05) -- not cached: next item
    end
    s.cur = id
    s.lastQuery = Clock()
    ok, err = pcall(_G.QueryAuctionItems, name, nil, nil, 0, false, 0, false, true)
    s.queries = s.queries + 1
    s.state = "wait"
    s.lastProgress = Clock()
  end
  P.sending = false
  if not ok then
    Core.errors = Core.errors or {}
    Core.errors.prices = tostring(err)
    return P.Finish("error")
  end
  P.Status()
  Later(0.5)
end

-- Modern: the browse list grows page by page.
function P.OnBrowse()
  local s = P.scan
  if not s or s.mode ~= "browse" then
    return
  end
  local AH = _G.C_AuctionHouse
  local ok, results = pcall(AH.GetBrowseResults)
  if not ok or type(results) ~= "table" then
    return
  end
  local before = s.consumed
  for i = s.consumed + 1, #results do
    local r = results[i]
    local id = r and r.itemKey and r.itemKey.itemID
    if id then
      P.Absorb(s, id, tonumber(r.minPrice))
    end
  end
  s.consumed = #results
  local progressed = s.consumed > before
  if progressed then
    s.lastProgress = Clock()
  end
  local full = false
  if AH.HasFullBrowseResults then
    local okf, f = pcall(AH.HasFullBrowseResults)
    full = okf and f == true
  end
  if full then
    return P.Finish("done")
  end
  if s.state == "wait" and progressed then
    s.state = "ready"
    P.Status()
    Later(0.1, true)
  end
end

-- Legacy: one item's listing page.
function P.OnLegacyList()
  local s = P.scan
  if not s or s.mode ~= "legacy" or s.state ~= "wait" or not s.cur then
    return
  end
  local n = tonumber(_G.GetNumAuctionItems and _G.GetNumAuctionItems("list")) or 0
  local best
  for i = 1, n do
    local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemId = _G.GetAuctionItemInfo("list", i)
    count, buyout = tonumber(count) or 1, tonumber(buyout) or 0
    if tonumber(itemId) == s.cur and buyout > 0 then
      local unit = math.floor(buyout / math.max(1, count))
      best = best and math.min(best, unit) or unit
    end
  end
  P.Absorb(s, s.cur, best)
  s.cur = nil
  s.state = "ready"
  s.lastProgress = Clock()
  P.Status()
  Later(0.1, true)
end

local REASON = { done = "Scan finished", closed = "Scan stopped (Auction House closed)", cancel = "Scan stopped",
  timeout = "Scan stopped (no answer from the Auction House)", error = "Scan stopped (the Auction House refused the query)" }

function P.Finish(reason)
  local s = P.scan
  if not s then
    return
  end
  P.scan = nil
  local stored, missing = 0, 0
  for id, price in pairs(s.mins) do
    if stored < P.STORE_MAX and P.Record(id, price, s.stamp) then
      stored = stored + 1
    end
  end
  if not s.all then
    for id in pairs(s.want) do
      if not s.mins[id] then
        missing = missing + 1
      end
    end
  end
  local gone = P.Purge()
  local db = P.DB()
  if stored > 0 or reason == "done" then
    db.lastScan = { t = s.stamp, stored = stored, wanted = s.all and nil or #s.list, mode = s.mode, reason = reason,
      secs = math.floor(Clock() - s.started), seen = s.seen }
    db.scans = (db.scans or 0) + 1
  end
  P.lastResult = { reason = reason, stored = stored, missing = missing, gone = gone, seen = s.seen }
  local line = string.format("%s: %d price%s stored", REASON[reason] or reason, stored, stored == 1 and "" or "s")
  if missing > 0 then
    line = line .. string.format(", %d of your items have no listing", missing)
  end
  if not s.auto or reason ~= "done" then
    Core.Say(line .. ".")
  end
  P.Status()
  if Nock.Dash and Nock.Dash.Soon then
    Nock.Dash.Soon()
  end
end

-- Panel under the Auction House -----------------------------------------------------------------

local panel
function P.StatusText()
  local s = P.scan
  if s then
    if s.mode == "browse" then
      return string.format("Scanning… %d item%s read", s.seen, s.seen == 1 and "" or "s")
    end
    return string.format("Scanning… %d of %d", math.min(s.idx, #s.list), #s.list)
  end
  local db = P.DB()
  local n = P.Count()
  if db.lastScan and db.lastScan.t then
    local age = math.max(0, P.Now() - db.lastScan.t)
    local when = age < 90 and "just now" or (age < 5400 and string.format("%d min ago", math.floor(age / 60 + 0.5))
      or (age < 129600 and string.format("%d h ago", math.floor(age / 3600 + 0.5)) or string.format("%d d ago", math.floor(age / 86400 + 0.5))))
    return string.format("%d prices  ·  last scan %s", n, when)
  end
  return n > 0 and string.format("%d prices  ·  no scan yet", n) or "No prices yet"
end

function P.Status()
  if panel then
    panel.status:SetText(P.StatusText())
    panel.button:SetLabel(P.scan and "STOP" or "SCAN PRICES")
  end
end

function P.EnsurePanel()
  if panel or Core.Get("prices", "button") == false then
    return panel
  end
  local host = _G.AuctionHouseFrame
  if not host then
    return nil
  end
  local f = CreateFrame("Frame", "NockPricesPanel", host)
  f:SetSize(330, 30)
  f:SetPoint("TOPLEFT", host, "BOTTOMLEFT", 0, -4)
  Kit.Box(f)
  f.button = Kit.Button(f, 96, 20, "SCAN PRICES", function()
    if P.scan then
      P.Cancel("cancel")
    else
      local ok, msg = P.Start({})
      if not ok then
        Core.Say(msg)
      end
    end
  end)
  f.button:SetPoint("LEFT", f, "LEFT", 10, 0)
  f.status = Kit.Text(f, 12)
  f.status:SetPoint("LEFT", f.button, "RIGHT", 10, 0)
  f.status:SetPoint("RIGHT", f, "RIGHT", -8, 0)
  panel = f
  P.panel = f
  P.Repaint()
  return f
end

function P.Repaint()
  if not panel then
    return
  end
  local th = Kit.Theme()
  Kit.PaintBox(panel, th)
  Kit.Color(panel.status, th.sub)
  Kit.PaintButton(panel.button, false)
  P.Status()
end

local AUTO_EVERY = 15 * 60
function P.OnOpen()
  P.ahOpen = true
  P.EnsurePanel()
  if panel then
    panel:SetShown(Core.Get("prices", "button") ~= false)
  end
  P.Status()
  if Core.Get("prices", "auto") == true then
    local last = P.DB().lastScan
    if not (last and last.t and P.Now() - last.t < AUTO_EVERY) and C_Timer and C_Timer.After then
      C_Timer.After(1.5, function()
        if P.ahOpen and not P.scan then
          P.Start({ auto = true })
        end
      end)
    end
  end
end

Core.On("AUCTION_HOUSE_SHOW", "prices", function()
  P.OnOpen()
end)
Core.On("AUCTION_HOUSE_CLOSED", "prices", function()
  P.ahOpen = false
  P.Cancel("closed")
end)
Core.On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "prices", function() P.OnBrowse() end)
Core.On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "prices", function() P.OnBrowse() end)
Core.On("AUCTION_ITEM_LIST_UPDATE", "prices", function() P.OnLegacyList() end)
Core.On("PLAYER_LOGIN", "prices", function()
  P.Purge()
  local AH = _G.C_AuctionHouse
  if type(AH) == "table" and hooksecurefunc then
    for _, fn in ipairs({ "SendBrowseQuery", "SendSearchQuery", "SendSellSearchQuery", "ReplicateItems", "RequestMoreBrowseResults" }) do
      if type(AH[fn]) == "function" then
        pcall(hooksecurefunc, AH, fn, P.NoteOther)
      end
    end
  end
  if type(_G.QueryAuctionItems) == "function" and hooksecurefunc then
    pcall(hooksecurefunc, "QueryAuctionItems", P.NoteOther)
  end
end)

-- Slash and Field Kit ---------------------------------------------------------------------------------

function P.StatsLines()
  local out = {}
  local n, fresh, day, old = P.Count()
  local db = P.DB()
  out[#out + 1] = string.format("Price memory for %s: %d item%s (%d under a day old, %d up to 3 days, %d older).", P.Key(), n, n == 1 and "" or "s", fresh, day, old)
  if db.lastScan and db.lastScan.t then
    out[#out + 1] = string.format("Last scan: %s, %d price%s stored in %ds (%s). %d scan%s so far.", P.StatusText():match("last scan (.+)$") or "?",
      db.lastScan.stored or 0, (db.lastScan.stored or 0) == 1 and "" or "s", db.lastScan.secs or 0, db.lastScan.mode == "legacy" and "one query per item" or "browse", db.scans or 1, (db.scans or 1) == 1 and "" or "s")
  else
    out[#out + 1] = "No scan yet. Open the Auction House and press Scan prices, or /nock scan."
  end
  out[#out + 1] = string.format("Auctionator: %s. Auto scan: %s. Prices older than %d days are dropped; the sell advisor uses prices up to %d days old.",
    P.HasAuctionator() and "found (the fresher price wins)" or "not installed (Nock's own prices only)",
    Core.Get("prices", "auto") == true and "on" or "off", P.STALE_AGE / 86400, P.ADVISOR_AGE / 86400)
  local b = P.Backend()
  out[#out + 1] = "Auction query: " .. (b == "browse" and "modern Auction House (browse query, paged, one request at a time)" or
    (b == "legacy" and "legacy (one item per query, waits for CanSendAuctionQuery)" or "none found on this client")) .. "."
  return out
end

function P:Slash(rest)
  rest = rest or ""
  local word = rest:match("^(%S*)")
  if word == "" or word == "stats" then
    for _, l in ipairs(P.StatsLines()) do
      Core.Say(l)
    end
    return
  end
  if word == "scan" then
    return P.ScanCommand(rest:match("^%S+%s*(.*)$") or "")
  end
  Core.Say("/nock prices — stats   /nock scan — scan now   /nock scan stop | auto | all")
end

function P.ScanCommand(arg)
  arg = arg or ""
  if arg == "stop" then
    if P.scan then
      P.Cancel("cancel")
    else
      Core.Say("No scan is running.")
    end
    return
  elseif arg == "auto" then
    local v = Core.Get("prices", "auto") ~= true
    Core.Set("prices", "auto", v)
    return Core.Say("Scan my items when the Auction House opens: " .. (v and "on" or "off"))
  elseif arg == "all" then
    local v = Core.Get("prices", "all") ~= true
    Core.Set("prices", "all", v)
    return Core.Say("Keep every item's price when scanning: " .. (v and "on (up to 2500)" or "off (your items and tracked items only)"))
  end
  local ok, msg = P.Start({})
  if ok then
    Core.Say("Scanning the Auction House…")
  else
    Core.Say(msg)
  end
end

-- /nock scan is a second word for this tool.
do
  local base = SlashCmdList and SlashCmdList.NOCK
  if base then
    SlashCmdList.NOCK = function(msg)
      local m = string.lower(strtrim and strtrim(msg or "") or (msg or ""))
      local cmd, rest = m:match("^(%S+)%s*(.*)$")
      if cmd == "scan" then
        if not Core.Enabled("prices") then
          return Core.Say("Auction price memory is off. /nock prices on")
        end
        return P.ScanCommand(rest)
      end
      return base(msg)
    end
  end
end

function P:Report()
  return P.StatsLines()
end
