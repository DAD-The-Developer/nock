--[[
  Nock 3.14.0: farm meter (gold per hour).

  A farming session you start, pause and end. While it runs it counts
    Coin      money you loot (not vendor sales, mail or trades)
    Vendor    what the items you loot sell for at a vendor
    Auction   what they would fetch on the auction house after the 5% cut,
              from Nock's price memory or Auctionator (Tool_Prices)
  as separate lines. The headline gold per hour is coin plus the better of
  vendor and auction for each item, so nothing is counted twice. Time only
  runs while the session runs; it is split per zone (or per subzone with
  /nock gph sub on), so you see where the gold actually came from.

  Ending a session saves each zone you spent at least 5 minutes in to the
  history; /nock gph best ranks your zones by gold per hour. The end-of-session
  summary names the top loot and, for what is still in your bags, what to post
  and what to vendor (Tool_Sell).

  /nock gph               show the panel and a status line
  /nock gph start | pause | resume | stop | reset
  /nock gph best          your zones ranked by gold per hour
  /nock gph last          the last summary again
  /nock gph show | hide   the panel   /nock gph sub on|off
  Drag the panel with /nock unlock.
]]

local Nock = _G.Nock
local Core = Nock and Nock.Core
if not Core then
  return
end

local M = Core.Register({
  id = "gph",
  name = "Farm meter",
  desc = "Gold per hour for a farming session: coin, vendor value and auction value of loot, per zone, with a best spots history.",
  cmd = { "gph" },
  defaults = { on = true, shown = false, sub = false, summary = true },
  options = {
    { key = "shown", label = "Show the farm meter panel (drag it with /nock unlock)" },
    { key = "sub", label = "Track subzones separately" },
    { key = "summary", label = "End-of-session summary: top loot, what to post or vendor" },
  },
  help = {
    "/nock gph — farm meter panel   /nock gph start | pause | resume | stop | reset   /nock gph best | last | show | hide | sub on|off",
  },
})
Nock.Gph = M

M.MIN_SEGMENT = 300   -- seconds in a zone before it counts for the history
M.HIST_MAX = 200
M.SEEN_MAX = 60
M.AWAY = 600          -- a session saved this long ago comes back paused
local PAUSED, RUNNING = "paused", "running"

local function Short(c)
  return Nock.Gold and Nock.Gold.Short(c) or Core.Money(c)
end

local function Clock()
  return Core.Now()
end

local function Wall()
  return (Nock.Prices and Nock.Prices.Now()) or (time and time()) or 0
end

-- Storage ----------------------------------------------------------------------------

local function CharDB()
  _G.NockCharDB = _G.NockCharDB or {}
  return _G.NockCharDB
end

local function Farm()
  _G.NockDB = _G.NockDB or {}
  local f = _G.NockDB.farm
  if type(f) ~= "table" then
    f = {}
    _G.NockDB.farm = f
  end
  f.hist = f.hist or {}
  f.seen = f.seen or {}
  return f
end

function M.Session()
  return CharDB().gphSession
end

-- Math (pure, tested) ----------------------------------------------------------------------

-- Copper per hour; nil until a minute has run.
function M.Rate(copper, seconds)
  seconds = tonumber(seconds) or 0
  if seconds < 60 then
    return nil
  end
  return math.floor((tonumber(copper) or 0) * 3600 / seconds + 0.5)
end

function M.Clock(sec)
  sec = math.max(0, math.floor(tonumber(sec) or 0))
  return string.format("%d:%02d:%02d", math.floor(sec / 3600), math.floor(sec % 3600 / 60), sec % 60)
end

-- Totals of a session or one zone segment: coin + the better price per item.
function M.Total(t)
  return (t.coin or 0) + (t.best or 0)
end

-- What one looted item is worth: vendor each, auction each after the cut (nil: no price or bound).
function M.ItemValue(info, bound)
  local vendor = (info.price or 0)
  local ah
  if not bound and info.bind ~= 1 and info.bind ~= 4 and info.classID ~= 12 and Nock.Prices and Nock.Prices.Price then
    local p = Nock.Prices.Price(info.id, info.link)
    if p and p > 0 then
      ah = math.floor(p * (1 - Nock.Prices.CUT))
    end
  end
  return vendor, ah
end

-- Zone ---------------------------------------------------------------------------------------

function M.ZoneKey()
  local z = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
  if z == "" then
    z = "Unknown"
  end
  local sub = GetSubZoneText and GetSubZoneText() or ""
  if Core.Get("gph", "sub") == true and sub ~= "" and sub ~= z then
    return z .. " — " .. sub
  end
  return z
end

local function Seg(s, key)
  local z = s.zones[key]
  if not z then
    z = { secs = 0, coin = 0, vendor = 0, ah = 0, best = 0, items = 0 }
    s.zones[key] = z
  end
  return z
end

-- Session control ---------------------------------------------------------------------------------

local function Rebuild() end

function M.Running()
  local s = M.Session()
  return s ~= nil and s.state == RUNNING
end

function M.Start()
  local s = M.Session()
  if s then
    if s.state == PAUSED then
      return M.Resume()
    end
    return false, "A farm session is already running."
  end
  s = { state = RUNNING, secs = 0, coin = 0, vendor = 0, ah = 0, best = 0, items = {}, zones = {}, started = Wall(),
    level = Core.P and Core.P.level or 1, saved = Wall() }
  s.zone = M.ZoneKey()
  Seg(s, s.zone)
  s.lastTick = Clock()
  CharDB().gphSession = s
  Core.Set("gph", "shown", true)
  M.Refresh()
  return true
end

function M.Pause()
  local s = M.Session()
  if not s or s.state ~= RUNNING then
    return false, "No farm session is running."
  end
  M.Tick()
  s.state = PAUSED
  M.Refresh()
  return true
end

function M.Resume()
  local s = M.Session()
  if not s or s.state ~= PAUSED then
    return false, "Nothing is paused."
  end
  s.state = RUNNING
  s.lastTick = Clock()
  M.Refresh()
  return true
end

function M.Toggle()
  local s = M.Session()
  if not s then
    return M.Start()
  elseif s.state == RUNNING then
    return M.Pause()
  end
  return M.Resume()
end

function M.Reset()
  if not M.Session() then
    return false, "No farm session."
  end
  CharDB().gphSession = nil
  M.Refresh()
  return true
end

-- Time, split by zone. Called every second and before any change.
function M.Tick()
  local s = M.Session()
  if not s or s.state ~= RUNNING then
    return
  end
  local now = Clock()
  local dt = now - (s.lastTick or now)
  s.lastTick = now
  if dt < 0 or dt > 120 then
    dt = 0 -- a stall or a clock jump is not farming time
  end
  s.zone = M.ZoneKey()
  local z = Seg(s, s.zone)
  s.secs = s.secs + dt
  z.secs = z.secs + dt
  s.saved = Wall()
end

-- Loot ---------------------------------------------------------------------------------------------------

function M.Add(kind, amount, info, count, bound)
  local s = M.Session()
  if not s or s.state ~= RUNNING then
    return
  end
  M.Tick()
  local z = Seg(s, s.zone)
  if kind == "coin" then
    s.coin = s.coin + amount
    z.coin = z.coin + amount
  else
    local vendor, ah = M.ItemValue(info, bound)
    local v, a = vendor * count, (ah or 0) * count
    local b = math.max(v, a)
    s.vendor, s.ah, s.best = s.vendor + v, s.ah + a, s.best + b
    z.vendor, z.ah, z.best, z.items = z.vendor + v, z.ah + a, z.best + b, z.items + count
    local it = s.items[info.id]
    if not it then
      it = { name = info.name, link = info.link, count = 0, value = 0, vendor = 0, ah = 0, quality = info.quality }
      s.items[info.id] = it
    end
    it.count, it.vendor, it.ah, it.value = it.count + count, it.vendor + v, it.ah + a, it.value + b
    local seen = Farm().seen
    for i = #seen, 1, -1 do
      if seen[i] == info.id then
        table.remove(seen, i)
      end
    end
    table.insert(seen, 1, info.id)
    while #seen > M.SEEN_MAX do
      table.remove(seen)
    end
  end
  s.saved = Wall()
  M.Refresh()
end

local function CoinWord(fmt, default)
  local w = tostring(fmt or ""):gsub("%%d%s*", ""):gsub("^%s+", ""):gsub("%s+$", "")
  return (w ~= "" and w) or default
end

-- "5 Gold, 3 Silver, 2 Copper" -> copper
function M.ParseCoin(text)
  local gw, sw, cw = CoinWord(_G.GOLD_AMOUNT, "Gold"), CoinWord(_G.SILVER_AMOUNT, "Silver"), CoinWord(_G.COPPER_AMOUNT, "Copper")
  local g = tonumber(text:match("(%d+)%s*" .. gw)) or 0
  local sv = tonumber(text:match("(%d+)%s*" .. sw)) or 0
  local c = tonumber(text:match("(%d+)%s*" .. cw)) or 0
  return g * 10000 + sv * 100 + c
end

-- Your own looted coin only (not other players' share lines). -> copper or nil
function M.CoinFrom(msg)
  if type(msg) ~= "string" then
    return nil
  end
  local G = Nock.Gold
  for _, fmt in ipairs({ _G.YOU_LOOT_MONEY or "You loot %s.", _G.LOOT_MONEY_SPLIT or "Your share of the loot is %s." }) do
    local amount = msg:match(G.LootPattern(fmt))
    if amount then
      local c = M.ParseCoin(amount)
      return c > 0 and c or nil
    end
  end
  return nil
end

local waiting = {}
function M.OnLoot(msg)
  if not M.Running() then
    return
  end
  local G = Nock.Gold
  local link, count = G.ParseLoot(msg)
  if not link then
    return
  end
  local info = G.Info(link)
  if not info then
    waiting[#waiting + 1] = { msg = msg, at = Clock() }
    return
  end
  info.id = info.id or tonumber(tostring(link):match("item:(%d+)"))
  if info.id then
    M.Add("item", nil, info, count)
  end
end

Core.On("CHAT_MSG_LOOT", "gph", function(_, msg) M.OnLoot(msg) end)
Core.On("CHAT_MSG_MONEY", "gph", function(_, msg)
  if M.Running() then
    local c = M.CoinFrom(msg)
    if c then
      M.Add("coin", c)
    end
  end
end)
Core.On("GET_ITEM_INFO_RECEIVED", "gph", function()
  if #waiting == 0 then
    return
  end
  local list = waiting
  waiting = {}
  for _, w in ipairs(list) do
    if Clock() - w.at < 30 then
      M.OnLoot(w.msg)
    end
  end
end)

-- Ending: history, ranking, summary -----------------------------------------------------------------------

function M.History()
  return Farm().hist
end

function M.Stop()
  local s = M.Session()
  if not s then
    return false, "No farm session."
  end
  M.Tick()
  local summary = M.Summary(s)
  local hist = Farm().hist
  local keys = {}
  for key in pairs(s.zones) do
    keys[#keys + 1] = key
  end
  table.sort(keys)
  for _, key in ipairs(keys) do
    local z = s.zones[key]
    local total = M.Total(z)
    if z.secs >= M.MIN_SEGMENT and total > 0 then
      hist[#hist + 1] = { zone = key, secs = math.floor(z.secs), coin = z.coin, vendor = z.vendor, ah = z.ah, best = z.best,
        gph = M.Rate(total, z.secs), at = Wall(), level = s.level, who = UnitName and UnitName("player") or nil }
    end
  end
  while #hist > M.HIST_MAX do
    table.remove(hist, 1)
  end
  CharDB().gphSession = nil
  M.last = summary
  Farm().last = summary
  M.Refresh()
  if Core.Get("gph", "summary") ~= false then
    for _, l in ipairs(summary.lines) do
      Core.Say(l)
    end
    if Nock.Alerts and summary.total > 0 then
      Nock.Alerts:Fire("gph.summary", { title = summary.title, sub = summary.sub }, { key = "gph.summary" })
    end
  end
  return true, summary
end

-- Zones ranked by gold per hour over the sessions you ended. -> list
function M.Ranking()
  local by = {}
  for _, h in ipairs(M.History()) do
    local z = by[h.zone]
    if not z then
      z = { zone = h.zone, secs = 0, total = 0, sessions = 0, best = 0, bestLevel = nil, last = 0 }
      by[h.zone] = z
    end
    z.secs = z.secs + (h.secs or 0)
    z.total = z.total + (h.coin or 0) + (h.best or 0)
    z.sessions = z.sessions + 1
    z.last = math.max(z.last, h.at or 0)
    if (h.gph or 0) > z.best then
      z.best, z.bestLevel = h.gph, h.level
    end
  end
  local out = {}
  for _, z in pairs(by) do
    z.gph = M.Rate(z.total, z.secs) or 0
    out[#out + 1] = z
  end
  table.sort(out, function(a, b)
    if a.gph ~= b.gph then return a.gph > b.gph end
    return a.zone < b.zone
  end)
  return out
end

-- Summary of a session: totals, top loot, what to post or vendor. Pure apart from price and bag reads.
function M.Summary(s)
  local total = M.Total(s)
  local rate = M.Rate(total, s.secs)
  local lines = {}
  local title = string.format("Farm session: %s in %s", Short(total), M.Clock(s.secs))
  lines[#lines + 1] = string.format("%s%s (coin %s, items %s at their best price).", title,
    rate and (", " .. Short(rate) .. " per hour") or "", Short(s.coin), Short(s.best))
  local top = {}
  for id, it in pairs(s.items) do
    top[#top + 1] = { id = id, name = it.name, count = it.count, value = it.value, link = it.link, quality = it.quality }
  end
  table.sort(top, function(a, b)
    if a.value ~= b.value then return a.value > b.value end
    return (a.name or "") < (b.name or "")
  end)
  local parts = {}
  for i = 1, math.min(5, #top) do
    parts[#parts + 1] = string.format("%s%s %s", top[i].name or "?", top[i].count > 1 and (" x" .. top[i].count) or "", Short(top[i].value))
  end
  if #parts > 0 then
    lines[#lines + 1] = "Top loot: " .. table.concat(parts, ", ")
  end
  -- What to do with it: only what is still in your bags.
  local inBags = {}
  for _, it in ipairs(Core.Bags() or {}) do
    inBags[it.id] = (inBags[it.id] or 0) + (it.count or 1)
  end
  local post, vend = {}, {}
  local Sell, G = Nock.Sell, Nock.Gold
  if Sell and G then
    for _, row in ipairs(Sell.Scan()) do
      if s.items[row.id] and row.quality ~= 0 and not row.seen then
        row.seen = true
        local own = math.min(inBags[row.id] or 0, s.items[row.id].count)
        if own > 0 then
          if row.verdict == "AH" then
            local net = Sell.NetAH(row.detail.ah, own, row.price)
            post[#post + 1] = { name = row.name, count = own, v = net }
          elseif row.verdict == "Vendor" and (row.price or 0) > 0 then
            vend[#vend + 1] = { name = row.name, count = own, v = row.price * own }
          end
        end
      end
    end
  end
  local function list(t)
    table.sort(t, function(a, b) return a.v > b.v end)
    local p = {}
    for i = 1, math.min(4, #t) do
      p[#p + 1] = string.format("%s%s %s", t[i].name or "?", t[i].count > 1 and (" x" .. t[i].count) or "", Short(t[i].v))
    end
    return table.concat(p, ", ")
  end
  if #post > 0 then
    lines[#lines + 1] = "Post on the AH: " .. list(post)
  end
  if #vend > 0 then
    lines[#lines + 1] = "Vendor: " .. list(vend)
  end
  local sub = #parts > 0 and ("Top: " .. parts[1]) or "No loot recorded"
  if #post > 0 then
    sub = sub .. string.format("  ·  %d to post, %d to vendor", #post, #vend)
  end
  return { lines = lines, title = (rate and (Short(rate) .. " per hour") or Short(total)), sub = sub, total = total, rate = rate,
    secs = s.secs, top = top, post = post, vend = vend }
end

-- Panel ------------------------------------------------------------------------------------------------------------

local panel
local W, PAD = 262, 12
local DEFAULT = { "TOPRIGHT", "TOPRIGHT", -24, -420 }

local function Create()
  if panel then
    return panel
  end
  local Kit = Nock.UIKit
  if not Kit then
    return nil
  end
  local f = CreateFrame("Frame", "NockGphFrame", UIParent)
  f:SetSize(W, 200)
  Kit.Box(f)
  f.title = Kit.Text(f, 11)
  f.title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 4, -10)
  f.title:SetText("FARM METER")
  f.state = Kit.Text(f, 11, "RIGHT")
  f.state:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -10)
  f.state:SetWidth(100)
  f.zone = Kit.Text(f, 12)
  f.zone:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 4, -28)
  f.zone:SetWidth(W - PAD * 2 - 66)
  f.time = Kit.Text(f, 12, "RIGHT")
  f.time:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -28)
  f.time:SetWidth(60)
  f.rate = Kit.Text(f, 17)
  f.rate:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 4, -48)
  f.rate:SetWidth(W - PAD * 2 - 4)
  f.line = Kit.Solid(f, "ARTWORK")
  f.line:SetHeight(1)
  f.line:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 4, -76)
  f.line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -76)
  f.rows = {}
  local labels = { "Coin looted", "Loot at vendor", "Loot at auction, after cut", "Total, best price per item" }
  for i, label in ipairs(labels) do
    local y = -84 - (i - 1) * 17
    local l = Kit.Text(f, 12)
    l:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 4, y)
    l:SetWidth(150)
    l:SetText(label)
    local v = Kit.Text(f, 12, "RIGHT")
    v:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, y)
    v:SetWidth(W - PAD * 2 - 154)
    f.rows[i] = { label = l, value = v }
  end
  local by = -84 - 4 * 17 - 6
  local bw = math.floor((W - PAD * 2 - 4 - 3 * 4) / 4)
  f.start = Kit.Button(f, bw, 20, "START", function() M.ButtonStart() end)
  f.end_ = Kit.Button(f, bw, 20, "END", function() M.Stop() end)
  f.reset = Kit.Button(f, bw, 20, "RESET", function() M.ButtonReset() end)
  f.hide = Kit.Button(f, bw, 20, "HIDE", function() Core.Set("gph", "shown", false); M.Refresh() end)
  f.start:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 4, by)
  f.end_:SetPoint("LEFT", f.start, "RIGHT", 4, 0)
  f.reset:SetPoint("LEFT", f.end_, "RIGHT", 4, 0)
  f.hide:SetPoint("LEFT", f.reset, "RIGHT", 4, 0)
  f:SetHeight(-by + 20 + PAD)
  if Core.MakeMovable then
    Core.MakeMovable(f, "gph", "Farm meter", DEFAULT, { strata = "MEDIUM", level = 20, mouse = true })
  else
    f:SetPoint(DEFAULT[1], UIParent, DEFAULT[2], DEFAULT[3], DEFAULT[4])
  end
  panel = f
  M.frame = f
  return f
end

function M.ButtonStart()
  local ok, msg = M.Toggle()
  if not ok and msg then
    Core.Say(msg)
  end
end

local armed
function M.ButtonReset()
  if not M.Session() then
    return
  end
  if armed and Clock() - armed < 3 then
    armed = nil
    M.Reset()
    return
  end
  armed = Clock()
  if panel then
    panel.reset:SetLabel("SURE?")
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(3.1, function()
      if panel and armed and Clock() - armed >= 3 then
        armed = nil
        panel.reset:SetLabel("RESET")
      end
    end)
  end
end

function M.Visible()
  return Core.Enabled("gph") and Core.Get("gph", "shown") == true
end

function M.Paint()
  local Kit = Nock.UIKit
  local f = panel
  if not f then
    return
  end
  local th = Kit.Theme()
  Kit.PaintBox(f, th)
  f.line:SetColorTexture(th.trim[1], th.trim[2], th.trim[3], 0.35)
  local s = M.Session()
  Kit.Color(f.title, th.trim)
  Kit.Color(f.state, th.sub)
  Kit.Color(f.zone, th.title)
  Kit.Color(f.time, th.sub)
  Kit.Color(f.rate, th.title)
  for i, r in ipairs(f.rows) do
    Kit.Color(r.label, th.sub)
    Kit.Color(r.value, i == 4 and th.title or th.sub)
  end
  if s then
    f.state:SetText(s.state == RUNNING and "RUNNING" or "PAUSED")
    f.zone:SetText(s.zone or M.ZoneKey())
    f.time:SetText(M.Clock(s.secs))
    local total = M.Total(s)
    local rate = M.Rate(total, s.secs)
    f.rate:SetText(rate and (Short(rate) .. " / hr") or "-- / hr")
    f.rows[1].value:SetText(Short(s.coin))
    f.rows[2].value:SetText(Short(s.vendor))
    f.rows[3].value:SetText(Short(s.ah))
    f.rows[4].value:SetText(Short(total))
    f.start:SetLabel(s.state == RUNNING and "PAUSE" or "RESUME")
  else
    f.state:SetText("NOT STARTED")
    local best = M.Ranking()[1]
    f.zone:SetText(best and ("Best: " .. best.zone) or M.ZoneKey())
    f.time:SetText(best and (Short(best.gph) .. "/hr") or "")
    f.rate:SetText("-- / hr")
    for _, r in ipairs(f.rows) do
      r.value:SetText("--")
    end
    f.start:SetLabel("START")
  end
  f.end_:SetOn(s ~= nil)
  f.reset:SetOn(s ~= nil)
  if not armed then
    f.reset:SetLabel("RESET")
  end
  Kit.PaintButton(f.start, false)
end

function M.Refresh()
  if M.Visible() then
    Create()
    if panel then
      panel:Show()
      M.Paint()
    end
  elseif panel then
    panel:Hide()
  end
end

Core.Every("gph", 1, function()
  M.Tick()
  if M.Visible() then
    M.Refresh()
  end
end)

Core.On("PLAYER_LOGIN", "gph", function()
  local s = M.Session()
  if s then
    s.lastTick = Clock()
    if s.state == RUNNING and Wall() - (s.saved or 0) > M.AWAY then
      s.state = PAUSED
      Core.Say("Your farm session was paused while you were away. /nock gph resume")
    end
  end
  M.Refresh()
end)
Core.On("PLAYER_ENTERING_WORLD", "gph", function()
  M.Refresh()
end)

-- Slash and Field Kit ----------------------------------------------------------------------------------------------

function M.StatusLines()
  local out = {}
  local s = M.Session()
  if s then
    M.Tick()
    local total = M.Total(s)
    local rate = M.Rate(total, s.secs)
    out[#out + 1] = string.format("Farm session %s, %s: %s total%s. Coin %s, loot at vendor %s, loot at auction %s (after cut).",
      s.state == RUNNING and "running" or "paused", M.Clock(s.secs), Short(total), rate and (", " .. Short(rate) .. " per hour") or "",
      Short(s.coin), Short(s.vendor), Short(s.ah))
    local zs = {}
    for k, z in pairs(s.zones) do
      if z.secs >= 30 then
        zs[#zs + 1] = { k = k, z = z }
      end
    end
    table.sort(zs, function(a, b) return a.z.secs > b.z.secs end)
    for i = 1, math.min(3, #zs) do
      local z = zs[i].z
      local r = M.Rate(M.Total(z), z.secs)
      out[#out + 1] = string.format("  %s: %s%s", zs[i].k, M.Clock(z.secs), r and (", " .. Short(r) .. " per hour") or "")
    end
  else
    out[#out + 1] = "No farm session. /nock gph start (the panel has a Start button too)."
  end
  local best = M.Ranking()[1]
  if best then
    out[#out + 1] = string.format("Best zone so far: %s, %s per hour over %d session%s.", best.zone, Short(best.gph), best.sessions, best.sessions == 1 and "" or "s")
  end
  return out
end

function M.BestLines(n)
  local out = {}
  local rank = M.Ranking()
  if #rank == 0 then
    return { "No history yet. End a farm session (/nock gph stop) after at least 5 minutes in a zone." }
  end
  out[#out + 1] = "Best farming spots, by gold per hour:"
  for i = 1, math.min(n or 5, #rank) do
    local z = rank[i]
    out[#out + 1] = string.format("  %d. %s: %s per hour (best %s%s), %d session%s, %s farmed", i, z.zone, Short(z.gph), Short(z.best),
      z.bestLevel and (" at level " .. z.bestLevel) or "", z.sessions, z.sessions == 1 and "" or "s", M.Clock(z.secs))
  end
  return out
end

function M:Slash(rest)
  rest = rest or ""
  local word, arg = rest:match("^(%S+)%s*(.*)$")
  word = word or ""
  local function done(ok, msg)
    if not ok and msg then
      Core.Say(msg)
    end
    return ok
  end
  if word == "start" then
    if done(M.Start()) then Core.Say("Farm session started.") end
  elseif word == "pause" then
    if done(M.Pause()) then Core.Say("Farm session paused.") end
  elseif word == "resume" then
    if done(M.Resume()) then Core.Say("Farm session resumed.") end
  elseif word == "stop" or word == "end" then
    done(M.Stop())
  elseif word == "reset" then
    if done(M.Reset()) then Core.Say("Farm session discarded (nothing saved).") end
  elseif word == "best" then
    for _, l in ipairs(M.BestLines(8)) do Core.Say(l) end
  elseif word == "last" then
    local last = M.last or Farm().last
    if not last then
      return Core.Say("No finished session yet.")
    end
    for _, l in ipairs(last.lines) do Core.Say(l) end
  elseif word == "show" or word == "hide" then
    Core.Set("gph", "shown", word == "show")
    M.Refresh()
    Core.Say("Farm meter panel: " .. (word == "show" and "shown. /nock unlock to move it." or "hidden."))
  elseif word == "sub" then
    local v
    if arg == "on" then v = true elseif arg == "off" then v = false else v = Core.Get("gph", "sub") ~= true end
    Core.Set("gph", "sub", v)
    Core.Say("Track subzones separately: " .. (v and "on" or "off"))
  else
    Core.Set("gph", "shown", true)
    M.Refresh()
    for _, l in ipairs(M.StatusLines()) do Core.Say(l) end
  end
end

function M:Report()
  local out = M.StatusLines()
  for _, l in ipairs(M.BestLines(5)) do
    out[#out + 1] = l
  end
  return out
end
