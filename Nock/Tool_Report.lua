--[[
  Nock 3.14.0 hunter tool: session after-action report.

  A one-screen holo report (tall panel #3, icon #23): how long you played,
  XP and XP per hour, kills, gold made, deaths, rares seen, hostile players
  met, and your Auto Shot clipping. It opens by itself when you start to
  log out or quit (the 20 second countdown), and any time with
  /nock report. The last one is kept (NockCharDB.lastReport), so
  /nock report last shows it after you log back in.
]]

local Nock = _G.Nock
local Core = Nock and Nock.Core
local H = Nock and Nock.Holo
if not (Core and H) then
  return
end

local M = Core.Register({
  id = "report",
  name = "Session report",
  desc = "After-action report on logout and with /nock report: time, XP, kills, gold, deaths, rares, clipping.",
  cmd = { "report", "aar", "session" },
  defaults = { on = true, onLogout = true },
  options = {
    { key = "onLogout", label = "Show the report when you log out or quit" },
  },
  help = { "/nock report — this session's report   /nock report last" },
})

local S = { start = nil, money0 = nil, deaths = 0 }
M.state = S

local function Reset()
  S.start = Core.Now()
  S.money0 = Core.Number(GetMoney and Core.Call(GetMoney))
  S.deaths = 0
  if Nock.RareLog then
    Nock.RareLog.session, Nock.RareLog.hostileSession = 0, 0
  end
end

function M:Init()
  Reset()
end

Core.On("PLAYER_DEAD", "report", function()
  S.deaths = S.deaths + 1
end)

-- Lines for the report (pure on its inputs; tested).
function M.Build(d)
  local out = {}
  out[#out + 1] = { "Played " .. Core.Duration(d.seconds or 0), H.C.teal }
  if d.xp and d.xp > 0 then
    local perHour = (d.seconds or 0) >= 60 and d.xp / d.seconds * 3600 or nil
    out[#out + 1] = string.format("XP %s%s", Core.Short(d.xp), perHour and ("  ·  " .. Core.Short(perHour) .. " per hour") or "")
  elseif d.max then
    out[#out + 1] = "Level 60"
  end
  out[#out + 1] = string.format("Kills %d", d.kills or 0)
  if d.money then
    local gph = (d.seconds or 0) >= 60 and d.money / d.seconds * 3600 or nil
    out[#out + 1] = string.format("Gold %s%s%s", d.money < 0 and "-" or "+", Core.Money(math.abs(d.money)),
      (gph and d.money > 0) and ("  ·  " .. Core.Money(gph) .. " per hour") or "")
  end
  out[#out + 1] = { string.format("Deaths %d", d.deaths or 0), (d.deaths or 0) > 0 and H.C.warn or H.C.text }
  out[#out + 1] = string.format("Rares seen %d", d.rares or 0)
  if (d.hostiles or 0) > 0 then
    out[#out + 1] = { string.format("Logged gankers met again %d", d.hostiles), H.C.warn }
  end
  if d.swing then
    out[#out + 1] = { "Auto Shot", H.C.teal }
    out[#out + 1] = d.swing
  end
  return out
end

function M.Collect()
  local secs = Core.Now() - (S.start or Core.Now())
  local tr = Core.Module("tracker")
  local ts = tr and tr.session or {}
  local kills = tr and tr.Kills and Core.Call(tr.Kills) or 0
  local money = Core.Number(GetMoney and Core.Call(GetMoney))
  local sw = Core.Module("swing")
  return {
    seconds = secs, xp = ts.xp, kills = kills, max = Core.P.isMax,
    money = (money and S.money0) and (money - S.money0) or nil,
    deaths = S.deaths, rares = (Nock.RareLog and Nock.RareLog.session) or 0,
    hostiles = (Nock.RareLog and Nock.RareLog.hostileSession) or 0,
    swing = sw and sw.Summary and Core.Call(sw.Summary) or nil,
  }
end

local panel
local function Make()
  if panel then
    return panel
  end
  local f = H.Panel({ name = "NockReport", art = "tall", w = 270, h = 520, icon = "icon_mission",
    title = "Session report", move = "report", label = "Session report", default = { "CENTER", "CENTER", 0, 40 },
    close = true, mouse = true, strata = "DIALOG" })
  for i = 1, 20 do
    local fs = H.Line(f, i, H.SIZE.body)
    H.Try(fs, "SetWordWrap", false)
  end
  panel = f
  M.panel = f
  return f
end

local function Wrap(text, width)
  -- Keep long lines readable on a narrow panel: split at spaces.
  local out, line = {}, ""
  for word in tostring(text):gmatch("%S+") do
    if #line + #word + 1 > width then
      out[#out + 1] = line
      line = word
    else
      line = line == "" and word or (line .. " " .. word)
    end
  end
  if line ~= "" then
    out[#out + 1] = line
  end
  return out
end

function M.Show(lines, title)
  local f = Make()
  f.title:SetText(title or "Session report")
  local list = {}
  for _, row in ipairs(lines) do
    local text, color = row, nil
    if type(row) == "table" then
      text, color = row[1], row[2]
    end
    for _, part in ipairs(Wrap(text, 30)) do
      list[#list + 1] = { part, color }
    end
  end
  while #list > 20 do
    table.remove(list)
  end
  H.SetLines(f, list)
  H.Fade(f, 1, 0.3)
end

Core.On("PLAYER_CAMPING", "report", function()
  if Core.Get("report", "onLogout") ~= false then
    M.Show(M.Build(M.Collect()))
  end
end)
Core.On("PLAYER_QUITING", "report", function()
  if Core.Get("report", "onLogout") ~= false then
    M.Show(M.Build(M.Collect()))
  end
end)
Core.On("PLAYER_LOGOUT", "report", function()
  _G.NockCharDB = _G.NockCharDB or {}
  local d = M.Collect()
  d.at = time and time() or 0
  _G.NockCharDB.lastReport = d
end)

function M:Slash(rest)
  if rest == "last" then
    local d = _G.NockCharDB and _G.NockCharDB.lastReport
    if type(d) ~= "table" then
      return Core.Say("No saved report yet. One is saved each time you log out.")
    end
    return M.Show(M.Build(d), "Last session")
  elseif rest == "reset" then
    Reset()
    return Core.Say("Session report reset.")
  end
  M.Show(M.Build(M.Collect()))
end

function M:Report()
  local out = {}
  for _, row in ipairs(M.Build(M.Collect())) do
    out[#out + 1] = type(row) == "table" and row[1] or row
  end
  return out
end
