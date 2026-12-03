--[[
  Nock 3.14.0 hunter tool: boat and zeppelin timers.

  Standing at a dock or zeppelin tower shows a small holo panel with every
  ship that calls there: "Arrives in 2:41", or "Docked, leaves in 0:34".

  Honest about what it knows. Forever gives addons no way to see a ship
  (they are not units and have no nameplate), so each timer starts
  unsynced. When the ship docks, click its Sync button (or /nock boat sync).
  From then on Nock counts its fixed loop (Data_Transport.lua). Syncs last
  for this session only; a server restart can shift a ship, so sync again
  if it looks off. A route whose loop no second source confirms says
  "loop not known" until you sync it twice at the same dock.

  Pins: zeppelin towers and the Ratchet / Booty Bay piers on the zone map
  and minimap (#30 boat dock, #31 zeppelin tower).

  /nock boat                 status of every route at this dock
  /nock boat sync [n]        the ship (n = row on the panel, default 1) is docked now
  /nock boat list            every route and its sync
  /nock boat panel           show or hide the dock panel
]]

local Nock = _G.Nock
local Core = Nock and Nock.Core
local H = Nock and Nock.Holo
if not (Core and H) then
  return
end

local M = Core.Register({
  id = "transport",
  name = "Boat and zeppelin timers",
  desc = "Countdown panel at docks and zeppelin towers, synced when you see the ship dock; dock pins.",
  cmd = { "boat", "boats", "zeppelin", "zep", "transport" },
  defaults = { on = true, panel = true, pins = true },
  options = {
    { key = "panel", label = "Show the dock panel at docks and zeppelin towers" },
    { key = "pins", label = "Dock and zeppelin tower pins on the maps" },
  },
  help = { "/nock boat — boat and zeppelin timers   /nock boat sync [n] | list | panel" },
})

local D = Nock.Data or {}
local DOCKS = D.Docks or {}
local ROUTES = D.Transports or {}
local RADIUS = 70 -- yards around a tower's zeppelin master

-- Session-only sync state: S.sync[routeID][dockID] = arrival time (GetTime).
local S = { sync = {}, learned = {} }
M.state = S

-- Pure timing (tested) ------------------------------------------------------------

-- cycle, wait, syncAt, now -> "docked", seconds left | "coming", seconds | nil
function M.Phase(cycle, wait, syncAt, now)
  if not (cycle and cycle > 0 and syncAt and now) then
    return nil
  end
  local phase = (now - syncAt) % cycle
  if phase < (wait or 60) then
    return "docked", (wait or 60) - phase
  end
  return "coming", cycle - phase
end

-- A second sync at the same dock learns the loop (2 to 15 minutes apart).
function M.Learn(prevAt, newAt)
  if not (prevAt and newAt) then
    return nil
  end
  local d = newAt - prevAt
  if d >= 120 and d <= 900 then
    return d
  end
  return nil
end

function M.Cycle(r)
  return r.cycle or S.learned[r.id]
end

local function DockName(id)
  local d = DOCKS[id]
  return d and d.name or id
end

-- Where the ship goes next from this dock.
function M.NextStop(r, dockID)
  for i, d in ipairs(r.docks) do
    if d == dockID then
      return r.docks[i + 1] or r.docks[1]
    end
  end
  return r.docks[1]
end

function M.RowText(r, dockID, now)
  local name = string.format("%s to %s", r.ship, DockName(M.NextStop(r, dockID)))
  local at = S.sync[r.id] and S.sync[r.id][dockID]
  local cycle = M.Cycle(r)
  if not at then
    return name, (cycle and "Not synced: press Sync when it docks" or "Loop not known: sync it twice"), H.C.dim
  end
  if not cycle then
    return name, "Synced once; sync again next time it docks", H.C.dim
  end
  local st, left = M.Phase(cycle, r.wait, at, now)
  if st == "docked" then
    return name, "Docked, leaves in " .. H.Clock(left), H.C.good
  end
  return name, "Arrives in " .. H.Clock(left), left <= 45 and H.C.warn or H.C.text
end

-- Countdown ring for a row (pure, tested): empty = not synced or no loop, then a
-- quarter / half / three-quarter ring as the ship comes, amber in the last 45
-- seconds, green while it is docked.
function M.Ring(r, dockID, now)
  local at = S.sync[r.id] and S.sync[r.id][dockID]
  local cycle = M.Cycle(r)
  if not (at and cycle) then
    return "ring_empty"
  end
  local st, left = M.Phase(cycle, r.wait, at, now)
  if st == "docked" then
    return "ring_docked"
  elseif left <= 45 then
    return "ring_soon"
  end
  local travel = math.max(1, cycle - (r.wait or 60))
  local p = 1 - left / travel
  if p < 0.34 then
    return "ring_quarter"
  elseif p < 0.67 then
    return "ring_half"
  end
  return "ring_three"
end

-- Where am I? --------------------------------------------------------------------

local function Faction()
  local f = UnitFactionGroup and Core.Call(UnitFactionGroup, "player")
  return f == "Horde" and "H" or (f == "Alliance" and "A" or nil)
end

local function FacOK(fac)
  local me = Faction()
  return not me or fac == "AH" or fac == me
end

local worldOf = {}
local function DockWorld(id, d)
  if worldOf[id] ~= nil then
    return worldOf[id]
  end
  worldOf[id] = false
  if d.map and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
    local inst, pos = Core.Call(C_Map.GetWorldPosFromMapPos, d.map, CreateVector2D(d.x / 100, d.y / 100))
    if inst and pos and pos.GetXY then
      local x, y = pos:GetXY()
      worldOf[id] = { x = x, y = y, inst = inst }
    end
  end
  return worldOf[id]
end

function M.CurrentDock()
  local sub = GetSubZoneText and Core.Call(GetSubZoneText)
  if type(sub) ~= "string" or Core.IsSecret(sub) then
    sub = nil
  end
  local px, py, inst = H.PlayerWorld()
  for id, d in pairs(DOCKS) do
    if FacOK(d.fac) then
      for _, s in ipairs(d.sub or {}) do
        if sub == s then
          return id
        end
      end
      if px and d.map then
        local w = DockWorld(id, d)
        if w and w.inst == inst then
          local dx, dy = w.x - px, w.y - py
          if dx * dx + dy * dy <= RADIUS * RADIUS then
            return id
          end
        end
      end
    end
  end
  return nil
end

function M.RoutesAt(dockID)
  local out = {}
  for _, r in ipairs(ROUTES) do
    if FacOK(r.fac) then
      for _, d in ipairs(r.docks) do
        if d == dockID then
          out[#out + 1] = r
        end
      end
    end
  end
  return out
end

function M.Sync(r, dockID, now)
  now = now or Core.Now()
  S.sync[r.id] = S.sync[r.id] or {}
  local prev = S.sync[r.id][dockID]
  if not r.cycle then
    local c = M.Learn(prev, now)
    if c then
      S.learned[r.id] = c
    end
  end
  S.sync[r.id][dockID] = now
end

-- Panel ------------------------------------------------------------------------------

local panel
local ROWS = 3
local function Make()
  if panel then
    return panel
  end
  local f = H.Panel({ name = "NockBoatPanel", art = "small", w = 340, h = 200, icon = "icon_boat",
    title = "Boats", move = "transport", label = "Boat and zeppelin timers",
    default = { "RIGHT", "RIGHT", -24, 170 }, close = true, mouse = true,
    onClose = function() S.hiddenAt = M.dock end })
  f.rows = {}
  for i = 1, ROWS do
    local y = -(f.top + (i - 1) * 36)
    local row = {}
    row.icon = H.Texture(f, "ring_empty", "ARTWORK")
    row.icon:SetSize(30, 30)
    row.icon:SetPoint("TOPLEFT", f.ix - 2, y + 1)
    row.name = H.Text(f, H.SIZE.small, "LEFT", H.C.dim)
    row.name:SetPoint("TOPLEFT", f.ix + 34, y)
    row.name:SetWidth(f.innerW - 34 - 58)
    row.time = H.Text(f, H.SIZE.body, "LEFT", H.C.text)
    row.time:SetPoint("TOPLEFT", f.ix + 34, y - 16)
    row.time:SetWidth(f.innerW - 34 - 58)
    local b = CreateFrame("Button", nil, f)
    b:SetSize(52, 22)
    b:SetPoint("TOPRIGHT", -f.ix, y - 4)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetTexture(H.Tex("bar_bg"))
    b.text = H.Text(b, H.SIZE.small, "CENTER", H.C.teal)
    b.text:SetPoint("CENTER", 0, 0)
    b.text:SetText("Sync")
    b:SetScript("OnClick", function()
      if row.route and M.dock then
        M.Sync(row.route, M.dock)
        M.Paint()
      end
    end)
    b:SetScript("OnEnter", function(self)
      H.Color(self.text, H.C.text)
      if GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Press when the ship docks", 1, 1, 1)
        GameTooltip:AddLine("Nock counts its loop from this moment, for this session.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function(self)
      H.Color(self.text, H.C.teal)
      if GameTooltip then
        GameTooltip:Hide()
      end
    end)
    row.button = b
    f.rows[i] = row
  end
  panel = f
  M.panel = f
  return f
end

function M.Paint()
  local want = Core.Enabled("transport") and Core.Get("transport", "panel") ~= false
  local dock = want and M.CurrentDock() or nil
  M.dock = dock
  if S.hiddenAt and S.hiddenAt ~= dock then
    S.hiddenAt = nil
  end
  if not dock or S.hiddenAt == dock then
    if panel and panel:IsShown() and not (Core.Unlocked and Core.Unlocked()) then
      H.Fade(panel, 0, 0.3)
    end
    return
  end
  local f = Make()
  local list = M.RoutesAt(dock)
  local d = DOCKS[dock]
  f.title:SetText(d.name)
  f.icon:SetTexture(H.Tex(d.kind == "zep" and "icon_zeppelin" or "icon_boat"))
  local now = Core.Now()
  for i, row in ipairs(f.rows) do
    local r = list[i]
    row.route = r
    if r then
      local name, line, color = M.RowText(r, dock, now)
      row.name:SetText(name)
      row.time:SetText(line)
      H.Color(row.time, color)
      row.icon:SetTexture(H.Tex(M.Ring(r, dock, now)))
      row.icon:Show()
      row.name:Show()
      row.time:Show()
      row.button:Show()
    else
      row.icon:Hide()
      row.name:Hide()
      row.time:Hide()
      row.button:Hide()
    end
  end
  if not f:IsShown() then
    H.Fade(f, 1, 0.3)
  end
end

Core.Every("transport", 0.5, function()
  M.Paint()
end)

-- Pins -------------------------------------------------------------------------------

local function AddPins()
  local P = Nock.Pins
  if M.pinsAdded or not (P and P.AddKind and P.AddEntries) then
    return
  end
  M.pinsAdded = true
  local function tip(e)
    local lines = {}
    for _, r in ipairs(M.RoutesAt(e.data)) do
      local name, line = M.RowText(r, e.data, Core.Now())
      lines[#lines + 1] = name .. ": " .. line
    end
    return lines
  end
  local function filter()
    return Core.Enabled("transport") and Core.Get("transport", "pins") ~= false
  end
  local kb = P.AddKind({ id = "boatdock", label = "Boat docks", role = "Boat dock", tex = H.Tex("pin_boat"),
    color = H.C.teal, edge = false, perMini = 1, filter = filter, tip = tip })
  local kz = P.AddKind({ id = "zeptower", label = "Zeppelin towers", role = "Zeppelin tower", tex = H.Tex("pin_zeppelin"),
    color = H.C.teal, edge = false, perMini = 1, filter = filter, tip = tip })
  local rows = {}
  for id, d in pairs(DOCKS) do
    if d.map then
      rows[#rows + 1] = { kind = d.kind == "zep" and kz or kb, fac = d.fac, map = d.map, x = d.x / 100, y = d.y / 100,
        name = d.name, title = d.kind == "zep" and "Zeppelin tower" or "Boat dock", data = id }
    end
  end
  table.sort(rows, function(a, b) return a.data < b.data end)
  P.AddEntries(rows)
  if P.Refresh then
    pcall(P.Refresh)
  end
end
M.AddPins = AddPins

function M:Init()
  AddPins()
end

function M:Refresh()
  if Nock.Pins and Nock.Pins.Refresh then
    pcall(Nock.Pins.Refresh)
  end
  M.Paint()
end

function M:Slash(rest)
  local word, n = (rest or ""):match("^(%S*)%s*(%d*)$")
  word = word or rest
  if word == "sync" then
    local dock = M.CurrentDock()
    if not dock then
      return Core.Say("Stand at the dock or zeppelin tower when the ship docks, then /nock boat sync.")
    end
    local list = M.RoutesAt(dock)
    local r = list[tonumber(n) or 1]
    if not r then
      return Core.Say("No ship on that row here.")
    end
    M.Sync(r, dock)
    M.Paint()
    return Core.Say(string.format("%s synced at %s for this session.", r.ship, DockName(dock)))
  elseif word == "list" then
    local now = Core.Now()
    for _, r in ipairs(ROUTES) do
      if FacOK(r.fac) then
        local parts = {}
        for _, dock in ipairs(r.docks) do
          local _, line = M.RowText(r, dock, now)
          parts[#parts + 1] = DockName(dock) .. ": " .. line
        end
        Core.Say(r.ship .. " — " .. table.concat(parts, "; "))
      end
    end
    return
  elseif word == "panel" then
    Core.Set("transport", "panel", Core.Get("transport", "panel") == false)
    return Core.Say("Dock panel " .. (Core.Get("transport", "panel") ~= false and "on." or "off."))
  end
  for _, line in ipairs(M:Report()) do
    Core.Say(line)
  end
end

function M:Report()
  local dock = M.CurrentDock()
  if not dock then
    return { "Not at a dock. The panel shows by itself at docks and zeppelin towers. /nock boat list for every route." }
  end
  local out = { DockName(dock) .. ":" }
  for i, r in ipairs(M.RoutesAt(dock)) do
    local name, line = M.RowText(r, dock, Core.Now())
    out[#out + 1] = string.format("%d. %s — %s", i, name, line)
  end
  return out
end
