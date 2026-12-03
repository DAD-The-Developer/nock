--[[
  Nock 3.14.0 hunter tools: rares seen, and hostile players who killed you.

  Rares seen (/nock rarelog): every rare or rare elite you target or that
  shows a nameplate is logged once per sighting (name, level, zone, where
  you stood, when). A calm toast (#18) on a new sighting, and a pin (#32)
  on the maps where you saw it. Kept per character (NockCharDB.rarelog,
  last 100), so you can learn rare timers over days.

  Hostile players (/nock hostiles): when you die, any hostile player who
  was targeting you or was your target is logged (name, level, class,
  zone, time, count). Forever gives addons no combat log, so this is "who
  was on you when you died", not a proven killing blow. When one of them
  shows up again on a nameplate or as your target, a critical warning
  (#19) says so, at most once a minute each. Death spots get a pin (#33).
  Kept per character (NockCharDB.hostiles, last 60).
]]

local Nock = _G.Nock
local Core = Nock and Nock.Core
local H = Nock and Nock.Holo
if not (Core and H) then
  return
end

local R = Core.Register({
  id = "rarelog",
  name = "Rares seen",
  desc = "Logs every rare you see with zone, spot and time; toast and map pins.",
  cmd = { "rarelog", "seen" },
  defaults = { on = true, toast = true, pins = true },
  options = {
    { key = "toast", label = "Toast when you see a rare" },
    { key = "pins", label = "Pins where you saw rares" },
  },
  help = { "/nock rarelog — rares you have seen   /nock rarelog clear" },
})

local P = Core.Register({
  id = "hostiles",
  name = "Hostile player log",
  desc = "Logs hostile players on you when you die; warns when one is near again.",
  cmd = { "hostiles", "ganks", "ganker" },
  defaults = { on = true, warn = true, pins = true },
  options = {
    { key = "warn", label = "Warn when a logged player is near again" },
    { key = "pins", label = "Pins where you died to players" },
  },
  help = { "/nock hostiles — players who were on you when you died   /nock hostiles clear" },
})

Nock.RareLog = R

if Nock.Alerts then
  Nock.Alerts:Register({ id = "rarelog.seen", category = "rarelog", priority = "info", icon = H.Tex("icon_rare"),
    title = "Rare: {name}", sub = "{sub}", cooldown = 3, label = "A rare is in sight" })
  Nock.Alerts:Register({ id = "hostiles.seen", category = "hostiles", priority = "critical", icon = H.Tex("icon_hostile"),
    title = "{name} is near", sub = "{sub}", cooldown = 3, label = "A player who killed you is near" })
end

local function Str(v)
  if type(v) == "string" and not Core.IsSecret(v) and v ~= "" then
    return v
  end
  return nil
end

local function DB(key, cap)
  _G.NockCharDB = _G.NockCharDB or {}
  local db = _G.NockCharDB
  if type(db[key]) ~= "table" then
    db[key] = {}
  end
  return db[key]
end

local function Clock()
  return (time and time()) or 0
end

function R.Ago(sec)
  sec = tonumber(sec) or 0
  if sec < 90 then
    return "just now"
  elseif sec < 5400 then
    return string.format("%d min ago", math.floor(sec / 60 + 0.5))
  elseif sec < 129600 then
    return string.format("%d h ago", math.floor(sec / 3600 + 0.5))
  end
  return string.format("%d days ago", math.floor(sec / 86400 + 0.5))
end

local function Where()
  local map, x, y = H.PlayerMapPos()
  return map, x, y
end

-- Rares ----------------------------------------------------------------------------------

local lastSeen = {} -- name -> GetTime of the last log this session
local rareKind, hostileKind

-- Record one sighting (pure apart from the DB; tested). Returns the entry, or nil when
-- it is the same rare seen again within 10 minutes.
function R.Log(list, name, level, map, x, y, now, clock)
  if lastSeen[name] and now - lastSeen[name] < 600 then
    return nil
  end
  lastSeen[name] = now
  local e = { name = name, level = level, map = map, x = x, y = y, at = clock }
  table.insert(list, 1, e)
  while #list > 100 do
    table.remove(list)
  end
  return e
end

function R.InMap(map)
  local out = {}
  for _, e in ipairs(DB("rarelog")) do
    if e.map == map then
      out[#out + 1] = e
    end
  end
  return out
end

local function PinRow(kind, e, title)
  return { kind = kind, fac = "AH", map = e.map, x = e.x, y = e.y, name = e.name, title = title, data = e }
end

local function AddPin(kind, e, title)
  local Pins = Nock.Pins
  if kind and e.map and e.x and Pins and Pins.AddEntries then
    Pins.AddEntries({ PinRow(kind, e, title) })
    if Pins.Refresh then
      pcall(Pins.Refresh)
    end
  end
end

local function CheckRare(unit)
  if Core.UnitFlag(UnitExists, unit) ~= true or Core.UnitFlag(UnitIsDead, unit) == true then
    return
  end
  if Core.UnitFlag(UnitIsPlayer, unit) == true then
    return
  end
  local class = Str(UnitClassification and Core.Call(UnitClassification, unit))
  if class ~= "rare" and class ~= "rareelite" then
    return
  end
  local name = Str(UnitName and Core.Call(UnitName, unit))
  if not name then
    return
  end
  local level = Core.Number(Core.Call(UnitLevel, unit))
  local map, x, y = Where()
  local e = R.Log(DB("rarelog"), name, level, map, x, y, Core.Now(), Clock())
  if not e then
    return
  end
  e.elite = class == "rareelite" or nil
  R.session = (R.session or 0) + 1
  if Core.Get("rarelog", "pins") ~= false then
    AddPin(rareKind, e, "Rare seen")
  end
  if Core.Get("rarelog", "toast") ~= false and Nock.Alerts then
    local zone = map and H.MapName(map) or "here"
    local sub = string.format("Level %s%s, %s%s", level and level > 0 and tostring(level) or "??", e.elite and " elite" or "",
      zone, x and string.format(" %.0f, %.0f", x * 100, y * 100) or "")
    Nock.Alerts:Fire("rarelog.seen", { name = name, sub = sub })
  end
end
R.Check = CheckRare

-- Hostile players -------------------------------------------------------------------------

local warnedAt = {}

local function Find(list, name)
  for i, e in ipairs(list) do
    if e.name == name then
      return e, i
    end
  end
  return nil
end
P.Find = Find

-- Note one player who was on you when you died (pure apart from list; tested).
function P.Note(list, name, level, class, map, x, y, clock)
  local e = Find(list, name)
  if e then
    e.count = (e.count or 1) + 1
    e.level, e.class = level or e.level, class or e.class
    e.map, e.x, e.y, e.at = map, x, y, clock
  else
    e = { name = name, level = level, class = class, map = map, x = x, y = y, at = clock, count = 1 }
    table.insert(list, 1, e)
    while #list > 60 do
      table.remove(list)
    end
  end
  return e
end

local function EnemyPlayer(unit)
  return Core.UnitFlag(UnitExists, unit) == true and Core.UnitFlag(UnitIsPlayer, unit) == true
    and Core.UnitFlag(UnitCanAttack, "player", unit) == true
end

local function PlayerInfo(unit)
  local name = Str(UnitName and Core.Call(UnitName, unit))
  if not name then
    return nil
  end
  local level = Core.Number(Core.Call(UnitLevel, unit))
  local class = Str(UnitClass and Core.Call(UnitClass, unit))
  return name, level, class
end

local function OnDeath()
  if not Core.Enabled("hostiles") then
    return
  end
  local units = { "target" }
  if C_NamePlate and C_NamePlate.GetNamePlates then
    for _, p in ipairs(Core.Call(C_NamePlate.GetNamePlates) or {}) do
      local u = Str(p.namePlateUnitToken or (p.UnitFrame and p.UnitFrame.unit))
      if u then
        units[#units + 1] = u
      end
    end
  end
  local map, x, y = Where()
  local done = {}
  for _, u in ipairs(units) do
    if EnemyPlayer(u) and (u == "target" or Core.UnitFlag(UnitIsUnit, u .. "target", "player") == true) then
      local name, level, class = PlayerInfo(u)
      if name and not done[name] then
        done[name] = true
        local e = P.Note(DB("hostiles"), name, level, class, map, x, y, Clock())
        if Core.Get("hostiles", "pins") ~= false then
          AddPin(hostileKind, e, "Died to a player here")
        end
        Core.Say(string.format("Logged %s (%s %s) — on you when you died. /nock hostiles", name, level and level > 0 and level or "??", class or ""))
      end
    end
  end
end

local function CheckHostile(unit)
  if Core.Get("hostiles", "warn") == false or not EnemyPlayer(unit) then
    return
  end
  local name = PlayerInfo(unit)
  local e = name and Find(DB("hostiles"), name)
  if not e then
    return
  end
  local now = Core.Now()
  if warnedAt[name] and now - warnedAt[name] < 60 then
    return
  end
  warnedAt[name] = now
  R.hostileSession = (R.hostileSession or 0) + 1
  if Nock.Alerts then
    local sub = string.format("On you when you died %d time%s, last %s", e.count or 1, (e.count or 1) == 1 and "" or "s", R.Ago(Clock() - (e.at or 0)))
    Nock.Alerts:Fire("hostiles.seen", { name = name, sub = sub })
  end
end
P.Check = CheckHostile

local function OnUnit(unit)
  if Core.Enabled("rarelog") then
    pcall(CheckRare, unit)
  end
  if Core.Enabled("hostiles") then
    pcall(CheckHostile, unit)
  end
end

Core.On("NAME_PLATE_UNIT_ADDED", "core", function(_, unit)
  if type(unit) == "string" and not Core.IsSecret(unit) then
    OnUnit(unit)
  end
end)
Core.On("PLAYER_TARGET_CHANGED", "core", function()
  OnUnit("target")
end)
Core.On("PLAYER_DEAD", "hostiles", OnDeath)

-- Pins -----------------------------------------------------------------------------------

local function AddKinds()
  local Pins = Nock.Pins
  if rareKind or not (Pins and Pins.AddKind) then
    return
  end
  rareKind = Pins.AddKind({ id = "rareseen", label = "Rares you have seen", role = "Rare seen", tex = H.Tex("pin_rare"),
    color = H.C.text, edge = false, perMini = 2,
    filter = function() return Core.Enabled("rarelog") and Core.Get("rarelog", "pins") ~= false end,
    tip = function(e)
      local d = e.data or {}
      return { string.format("Level %s%s, seen %s", d.level or "??", d.elite and " elite" or "", R.Ago(Clock() - (d.at or 0))) }
    end })
  hostileKind = Pins.AddKind({ id = "deathspot", label = "Where players killed you", role = "Killed by a player", tex = H.Tex("pin_danger"),
    color = H.C.bad, edge = false, perMini = 2,
    filter = function() return Core.Enabled("hostiles") and Core.Get("hostiles", "pins") ~= false end,
    tip = function(e)
      local d = e.data or {}
      return { string.format("%s, level %s %s", d.name or "?", d.level or "??", d.class or ""),
        string.format("%d time%s, last %s", d.count or 1, (d.count or 1) == 1 and "" or "s", R.Ago(Clock() - (d.at or 0))) }
    end })
  local rows = {}
  local seenName = {}
  for _, e in ipairs(DB("rarelog")) do
    -- One pin per rare and spot (the newest sighting).
    local key = (e.name or "") .. ":" .. tostring(e.map) .. string.format(":%.2f:%.2f", e.x or 0, e.y or 0)
    if e.map and e.x and not seenName[key] then
      seenName[key] = true
      rows[#rows + 1] = PinRow(rareKind, e, "Rare seen")
    end
  end
  for _, e in ipairs(DB("hostiles")) do
    if e.map and e.x then
      rows[#rows + 1] = PinRow(hostileKind, e, "Died to a player here")
    end
  end
  if #rows > 0 then
    Pins.AddEntries(rows)
  end
end

function R:Init()
  AddKinds()
end

function R:Refresh()
  if Nock.Pins and Nock.Pins.Refresh then
    pcall(Nock.Pins.Refresh)
  end
end
P.Refresh = R.Refresh

function R:Slash(rest)
  if rest == "clear" then
    _G.NockCharDB.rarelog = {}
    return Core.Say("Rare log cleared (pins go after /reload).")
  end
  for _, l in ipairs(R:Report()) do
    Core.Say(l)
  end
end

function R:Report()
  local list = DB("rarelog")
  if #list == 0 then
    return { "No rares seen yet. Target one, or let its nameplate show, and Nock logs it." }
  end
  local out = { string.format("%d rare sighting%s (newest first):", #list, #list == 1 and "" or "s") }
  for i = 1, math.min(8, #list) do
    local e = list[i]
    out[#out + 1] = string.format("%s, level %s — %s%s, %s", e.name, e.level or "??", e.map and H.MapName(e.map) or "?",
      e.x and string.format(" %.0f, %.0f", e.x * 100, e.y * 100) or "", R.Ago(Clock() - (e.at or 0)))
  end
  return out
end

function P:Slash(rest)
  if rest == "clear" then
    _G.NockCharDB.hostiles = {}
    return Core.Say("Hostile player log cleared.")
  end
  for _, l in ipairs(P:Report()) do
    Core.Say(l)
  end
end

function P:Report()
  local list = DB("hostiles")
  if #list == 0 then
    return { "No hostile players logged. When you die, players on you are logged (Forever has no combat log, so it is who was on you)." }
  end
  local out = {}
  for i = 1, math.min(8, #list) do
    local e = list[i]
    out[#out + 1] = string.format("%s, level %s %s — %d time%s, last %s", e.name, e.level or "??", e.class or "", e.count or 1,
      (e.count or 1) == 1 and "" or "s", R.Ago(Clock() - (e.at or 0)))
  end
  return out
end
