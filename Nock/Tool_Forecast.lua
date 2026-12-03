--[[
  Nock 3.14.0 hunter tool: fight forecast.

  In a fight with a hostile target, a small holo panel (#2, icon #16) shows
  two bars (#11 tinted fill, #12 background, #13 spark): the target's health
  and yours, and a verdict: "Winning: kill in about 8 s, you last 30 s",
  "Close", or "Losing: Feign Death or run". When it turns into a loss you
  will not survive, a critical alert says so once per fight.

  Forever gives addons no combat log, so the forecast cannot add up damage
  events. It watches how fast the target's health and yours actually fall
  (the last 6 seconds of readings) and projects that forward. If the client
  hides a health value (secret), that side shows "—" and the verdict waits.

  /nock forecast  on | off | show | hide | test
]]

local Nock = _G.Nock
local Core = Nock and Nock.Core
local H = Nock and Nock.Holo
if not (Core and H) then
  return
end

local M = Core.Register({
  id = "forecast",
  name = "Fight forecast",
  desc = "Time to kill against how long you last, from how fast health is falling; Feign Death or run warning.",
  cmd = { "forecast", "ttk" },
  defaults = { on = true, show = true, warn = true },
  options = {
    { key = "show", label = "Show the forecast panel in fights" },
    { key = "warn", label = "Alert when you are losing a fight" },
  },
  help = { "/nock forecast — time to kill vs how long you last   /nock forecast show | hide | test" },
})

if Nock.Alerts then
  Nock.Alerts:Register({ id = "forecast.lose", category = "forecast", priority = "critical", icon = H.Tex("icon_forecast"),
    title = "Losing this fight", sub = "{advice}", cooldown = 12, label = "You are losing a fight" })
end

local WINDOW = 6

-- Pure maths (tested) ---------------------------------------------------------------

-- samples: { {t, pct}, ... } oldest first. Returns pct lost per second (> 0 when falling).
function M.Rate(samples)
  local n = #samples
  if n < 2 then
    return nil
  end
  local a, b = samples[1], samples[n]
  local dt = b[1] - a[1]
  if dt < 1.5 then
    return nil
  end
  return (a[2] - b[2]) / dt
end

function M.TimeLeft(pct, rate)
  if not (pct and rate) or rate <= 0.05 then
    return nil
  end
  return pct / rate
end

-- "win" | "close" | "lose" | nil
function M.Verdict(ttk, ttd)
  if not ttk then
    return nil
  end
  if not ttd then
    return "win"
  end
  if ttd >= ttk * 1.4 then
    return "win"
  elseif ttd >= ttk then
    return "close"
  end
  return "lose"
end

-- Sampling ---------------------------------------------------------------------------

local S = { target = {}, me = {}, guid = nil, warned = false }
M.state = S

local function Pct(unit)
  local h = Core.Number(Core.Call(UnitHealth, unit))
  local m = Core.Number(Core.Call(UnitHealthMax, unit))
  if not (h and m) or m <= 0 then
    return nil
  end
  return h / m * 100
end

local function Push(list, t, v)
  if not v then
    return
  end
  list[#list + 1] = { t, v }
  while #list > 1 and t - list[1][1] > WINDOW do
    table.remove(list, 1)
  end
end

local function Reset()
  S.target, S.me, S.warned = {}, {}, false
end
M.Reset = Reset

function M.Advice()
  if Core.Knows("Feign Death") then
    return "Feign Death now, or run (Aspect of the Cheetah after you break away)"
  end
  return "Run, or Concussive Shot and get away"
end

function M.Read()
  local tp, mp = Pct("target"), Pct("player")
  local ttk = M.TimeLeft(tp, M.Rate(S.target))
  local ttd = M.TimeLeft(mp, M.Rate(S.me))
  return tp, mp, ttk, ttd, M.Verdict(ttk, ttd)
end

-- Panel -----------------------------------------------------------------------------

local panel
local function Make()
  if panel then
    return panel
  end
  local f = H.Panel({ name = "NockForecast", art = "small", w = 320, h = 170, icon = "icon_forecast",
    title = "Fight forecast", move = "forecast", label = "Fight forecast", default = { "LEFT", "LEFT", 30, 80 } })
  local barW = f.innerW - 64
  local function row(i, label)
    local y = -(f.top + (i - 1) * 24)
    local l = H.Text(f, H.SIZE.small, "LEFT", H.C.dim)
    l:SetPoint("TOPLEFT", f.ix, y - 1)
    l:SetWidth(56)
    l:SetText(label)
    local b = H.Bar(f, barW, 16)
    b:SetPoint("TOPLEFT", f.ix + 60, y)
    local v = H.Text(b, H.SIZE.small, "RIGHT", H.C.text)
    v:SetPoint("RIGHT", -6, 0)
    v:SetWidth(barW - 12)
    b.value = v
    return b
  end
  f.target = row(1, "Target")
  f.me = row(2, "You")
  f.badge = H.Texture(f, "warn_green", "ARTWORK")
  f.badge:SetSize(20, 20)
  f.badge:SetPoint("TOPLEFT", f.ix, -(f.top + 2 * 24 + 2))
  f.badge:Hide()
  f.verdict = H.Text(f, H.SIZE.body, "LEFT", H.C.text)
  f.verdict:SetPoint("TOPLEFT", f.ix + 26, -(f.top + 2 * 24 + 4))
  f.verdict:SetWidth(f.innerW - 26)
  panel = f
  M.panel = f
  return f
end

local function Secs(v)
  return v and string.format("%d s", math.floor(v + 0.5)) or "—"
end

function M.Paint(tp, mp, ttk, ttd, verdict)
  local f = Make()
  f.target:SetValue((tp or 0) / 100)
  f.target:SetColor(H.C.teal)
  f.target.value:SetText(tp and string.format("%d%%  kill in %s", math.floor(tp + 0.5), Secs(ttk)) or "—")
  f.me:SetValue((mp or 0) / 100)
  f.me:SetColor(verdict == "lose" and H.C.bad or (verdict == "close" and H.C.warn or H.C.good))
  f.me.value:SetText(mp and string.format("%d%%  last %s", math.floor(mp + 0.5), ttd and Secs(ttd) or "the fight") or "—")
  local badge = ({ win = "warn_green", close = "warn_amber", lose = "warn_red" })[verdict or ""]
  if badge then
    f.badge:SetTexture(H.Tex(badge))
    f.badge:Show()
  else
    f.badge:Hide()
  end
  if verdict == "win" then
    f.verdict:SetText("Winning")
    H.Color(f.verdict, H.C.good)
  elseif verdict == "close" then
    f.verdict:SetText("Close: keep your pet on it, Mend Pet if it drops")
    H.Color(f.verdict, H.C.warn)
  elseif verdict == "lose" then
    f.verdict:SetText("Losing: " .. (Core.Knows("Feign Death") and "Feign Death or run" or "run"))
    H.Color(f.verdict, H.C.bad)
  else
    f.verdict:SetText((tp and mp) and "Reading the fight..." or "Health hidden by the client")
    H.Color(f.verdict, H.C.dim)
  end
  if not f:IsShown() then
    H.Fade(f, 1, 0.25)
  end
end

local function Hide()
  if panel and panel:IsShown() and not (Core.Unlocked and Core.Unlocked()) then
    H.Fade(panel, 0, 0.4)
  end
end

Core.Every("forecast", 0.25, function()
  local fighting = Core.InCombat() and Core.HasHostileTarget()
  if not fighting then
    if S.guid then
      S.guid = nil
      Reset()
    end
    return Hide()
  end
  local g = UnitGUID and Core.Call(UnitGUID, "target")
  if Core.IsSecret(g) then
    g = "secret"
  end
  if g ~= S.guid then
    S.guid = g
    S.target = {}
  end
  local now = Core.Now()
  Push(S.target, now, Pct("target"))
  Push(S.me, now, Pct("player"))
  local tp, mp, ttk, ttd, verdict = M.Read()
  if verdict == "lose" and ttd and ttd < 8 and not S.warned and Core.Get("forecast", "warn") ~= false and Nock.Alerts then
    S.warned = true
    Nock.Alerts:Fire("forecast.lose", { advice = M.Advice() })
  end
  if Core.Get("forecast", "show") ~= false then
    M.Paint(tp, mp, ttk, ttd, verdict)
  else
    Hide()
  end
end)

function M:Slash(rest)
  if rest == "show" or rest == "hide" then
    Core.Set("forecast", "show", rest == "show")
    return Core.Say("Fight forecast panel " .. (rest == "show" and "shown in fights." or "hidden (the losing alert still works)."))
  elseif rest == "test" then
    M.Paint(62, 35, 9, 6, "lose")
    if Nock.Alerts then
      Nock.Alerts:Fire("forecast.lose", { advice = M.Advice() }, { force = true })
    end
    if C_Timer and C_Timer.After then
      C_Timer.After(6, Hide)
    end
    return
  end
  for _, l in ipairs(M:Report()) do
    Core.Say(l)
  end
end

function M:Report()
  return { "In a fight: target health and yours, how long each lasts at the current pace, and a verdict.",
    "Forever has no combat log for addons, so it reads how fast health falls. /nock forecast show | hide | test" }
end
