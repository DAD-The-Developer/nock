--[[
  Nock 3.14.0 hunter tool: zone intel brief.

  When you enter a new zone, a one-screen holo brief (tall panel #3, icon
  #17) slides in with what Nock already knows about it:
    * the level band Nock's route gives this zone
    * hunter trainer, pet trainer, stable master, ammo and pet food vendors,
      flight paths (from the Hunter map pin data, your faction)
    * rare tameable beasts here, and rares you have logged here yourself
    * docks and zeppelin towers
  It closes by itself after 25 seconds or when a fight starts, never more
  than once per zone per session. Click x to close; /nock intel shows it again.
]]

local Nock = _G.Nock
local Core = Nock and Nock.Core
local H = Nock and Nock.Holo
if not (Core and H) then
  return
end

local M = Core.Register({
  id = "intel",
  name = "Zone intel brief",
  desc = "A dismissible one-screen brief on zone entry: levels, hunter NPCs, flight paths, rare beasts, docks.",
  cmd = { "intel", "brief", "zoneintel" },
  pvpQuiet = true,
  defaults = { on = true, auto = true },
  options = {
    { key = "auto", label = "Show the brief by itself when you enter a new zone" },
  },
  help = { "/nock intel — this zone's brief now   /nock intel on | off" },
})

local SHOW_FOR = 25
local seen = {}

local function Fac()
  local f = UnitFactionGroup and Core.Call(UnitFactionGroup, "player")
  return f == "Horde" and "H" or "A", f == "Horde" and "Horde" or "Alliance"
end

-- Level band for a zone name from the route data (pure, tested).
function M.LevelBand(route, zone)
  if type(route) ~= "table" or type(zone) ~= "string" or zone == "" then
    return nil
  end
  local lo, hi
  for _, row in ipairs(route) do
    if type(row[3]) == "string" and row[3]:find(zone, 1, true) then
      lo = lo and math.min(lo, row[1]) or row[1]
      hi = hi and math.max(hi, row[2]) or row[2]
    end
  end
  return lo, hi
end

local KIND_LABEL = { [1] = "Hunter trainer", [2] = "Pet trainer", [3] = "Stable master", [4] = "Ammo", [7] = "Pet food" }

-- Lines for a uiMapID (pure on the data tables; tested).
function M.Lines(map, zone, letter, factionName, level)
  local D = Nock.Data or {}
  local out = {}
  local lo, hi = M.LevelBand(D.Route and D.Route[factionName], zone)
  if lo then
    local note = ""
    if level then
      if level < lo then
        note = "  (you are under it)"
      elseif level > hi then
        note = "  (you are past it)"
      end
    end
    out[#out + 1] = { string.format("Levels %d-%d on Nock's route%s", lo, hi, note), H.C.teal }
  end
  -- Hunter NPCs on this map.
  local names = {}
  for _, row in ipairs(Nock.PinData or {}) do
    if row[3] == map and (row[2] == "AH" or row[2]:find(letter, 1, true)) and KIND_LABEL[row[1]] then
      local k = row[1]
      names[k] = names[k] or {}
      if #names[k] < 2 then
        names[k][#names[k] + 1] = row[6]
      end
    end
  end
  for _, k in ipairs({ 1, 2, 3, 4, 7 }) do
    if names[k] then
      out[#out + 1] = KIND_LABEL[k] .. ": " .. table.concat(names[k], ", ")
    end
  end
  -- Flight paths.
  local fps = {}
  local FD = Nock.FlightData
  for _, n in pairs(FD and FD.nodes or {}) do
    if n[3] == map and (n[2] == "AH" or n[2]:find(letter, 1, true)) then
      fps[#fps + 1] = (n[1]:match("^([^,]+)") or n[1])
    end
  end
  table.sort(fps)
  if #fps > 0 then
    out[#out + 1] = "Flight paths: " .. table.concat(fps, ", ", 1, math.min(3, #fps))
  end
  -- Rare tameable beasts.
  local rares = {}
  for _, r in ipairs(D.TameRares or {}) do
    for _, p in ipairs(r[7] or {}) do
      if p[1] == map then
        rares[#rares + 1] = string.format("%s (%s %s)", r[1], r[3], string.lower(r[2]))
        break
      end
    end
  end
  if #rares > 0 then
    out[#out + 1] = { "Rare beasts to tame:", H.C.teal }
    for i = 1, math.min(4, #rares) do
      out[#out + 1] = "  " .. rares[i]
    end
    if #rares > 4 then
      out[#out + 1] = string.format("  and %d more (/nock tame)", #rares - 4)
    end
  end
  -- Rares you logged here.
  local log = Nock.RareLog and Nock.RareLog.InMap and Nock.RareLog.InMap(map) or {}
  if #log > 0 then
    out[#out + 1] = string.format("Rares you have seen here: %d (/nock rarelog)", #log)
  end
  -- Docks.
  for _, d in pairs(D.Docks or {}) do
    if d.map == map and (d.fac == "AH" or d.fac:find(letter, 1, true)) then
      out[#out + 1] = d.name .. " (timers: /nock boat)"
    end
  end
  return out
end

local panel
local LINES = 20
local function Make()
  if panel then
    return panel
  end
  local f = H.Panel({ name = "NockZoneIntel", art = "tall", w = 270, h = 520, icon = "icon_zone",
    title = "Zone intel", move = "intel", label = "Zone intel brief", default = { "LEFT", "LEFT", 30, 60 },
    close = true, mouse = true })
  for i = 1, LINES do
    local fs = H.Line(f, i, H.SIZE.small)
    H.Try(fs, "SetWordWrap", false)
  end
  panel = f
  M.panel = f
  return f
end

function M.Show(force)
  local map = H.PlayerMapPos and select(1, H.PlayerMapPos())
  if not map and C_Map and C_Map.GetBestMapForUnit then
    map = Core.Number(Core.Call(C_Map.GetBestMapForUnit, "player"))
  end
  if not map then
    if force then
      Core.Say("No zone map here (instances have no brief).")
    end
    return false
  end
  local zone = H.MapName(map) or (GetZoneText and Core.Call(GetZoneText)) or "This zone"
  local letter, facName = Fac()
  local lines = M.Lines(map, zone, letter, facName, Core.P.level)
  if #lines == 0 then
    lines = { { "Nock has no notes for this zone yet.", H.C.dim } }
  end
  local f = Make()
  f.title:SetText(zone)
  local list = {}
  for i = 1, math.min(LINES, #lines) do
    list[i] = lines[i]
  end
  H.SetLines(f, list)
  M.shownAt = Core.Now()
  H.Fade(f, 1, 0.35)
  return true
end

local function Hide()
  if panel and panel:IsShown() then
    H.Fade(panel, 0, 0.35)
  end
end
M.Hide = Hide

local function OnZone()
  if Core.Get("intel", "auto") == false or Core.InCombat() then
    return
  end
  local map = C_Map and C_Map.GetBestMapForUnit and Core.Number(Core.Call(C_Map.GetBestMapForUnit, "player"))
  if not map or seen[map] then
    return
  end
  local info = C_Map.GetMapInfo and Core.Call(C_Map.GetMapInfo, map)
  -- Zone maps only (mapType 3); no brief for cities' sub-maps changes or instances.
  if type(info) == "table" and info.mapType and info.mapType ~= 3 then
    return
  end
  seen[map] = true
  M.Show()
end

Core.On("ZONE_CHANGED_NEW_AREA", "intel", function()
  if C_Timer and C_Timer.After then
    C_Timer.After(2, function()
      if Core.Enabled("intel") then
        pcall(OnZone)
      end
    end)
  else
    OnZone()
  end
end)
Core.On("PLAYER_ENTERING_WORLD", "intel", function(_, isLogin)
  -- Remember the zone you log in to, so the brief waits for a real zone change.
  local map = C_Map and C_Map.GetBestMapForUnit and Core.Number(Core.Call(C_Map.GetBestMapForUnit, "player"))
  if map then
    seen[map] = true
  end
end)
Core.On("PLAYER_REGEN_DISABLED", "intel", Hide)
Core.Every("intel", 1, function()
  if panel and panel:IsShown() and M.shownAt and Core.Now() - M.shownAt > SHOW_FOR and not (Core.Unlocked and Core.Unlocked()) then
    Hide()
  end
end)

function M:Slash(rest)
  if rest == "hide" then
    return Hide()
  end
  M.Show(true)
end

function M:Report()
  return { "A one-screen brief on each new zone: levels, hunter NPCs, flight paths, rare beasts and docks. /nock intel shows it now." }
end
