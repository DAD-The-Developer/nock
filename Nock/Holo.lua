--[[
  Nock 3.14.0: the holographic HUD kit, the Holo theme and the boot-up.

  Shared pieces for every 3.14 panel (transport timers, radar, fight
  forecast, zone brief, swing coach, session report), all drawn with the
  holographic asset pack in Media\Holo\ (tools/holo_media.py makes the TGAs
  from art/holo/*.png):

    H.Tex(name)                      full texture path
    H.Font(fs, size, flags)          one type scale: H.SIZE.big / title / body / small
    H.Panel(opts)                    a framed panel (small or tall art),
                                     icon + title, body lines, square close button,
                                     movable through /nock unlock
    H.Bar(parent, w, h)              tintable bar (fill #11, background #12, spark #13)
    H.PlayerWorld()                  player world yards (nil in instances)
    H.Fade(frame, to, seconds)       calm alpha fades (no bounce, no flashing)

  Module "holo" (/nock holo): the Holo look for alerts. Alert toasts use the
  holographic banner (#27) and the danger banner (#28) for critical alerts.
  Module "boot" (/nock boot): a calm 2.6 second start-up on login that checks
  ammo, pet, pet food, bag space and durability, then says Ready to hunt.
  Click it to skip. Never in combat.
]]

local Nock = _G.Nock
local Core = Nock and Nock.Core
if not Core then
  return
end

local H = {}
Nock.Holo = H

H.PATH = "Interface\\AddOns\\Nock\\Media\\Holo\\"
function H.Tex(name)
  return H.PATH .. name
end

-- One type and spacing scale for every holo panel.
H.SIZE = { big = 22, title = 16, body = 14, small = 12 }
H.PAD, H.GAP, H.LINE = 14, 6, 18
H.C = {
  teal = { 0.30, 0.92, 0.82 },
  text = { 0.92, 0.97, 0.95 },
  dim = { 0.62, 0.74, 0.72 },
  good = { 0.36, 0.90, 0.58 },
  warn = { 0.98, 0.74, 0.28 },
  bad = { 1.00, 0.40, 0.34 },
}

local function Try(o, method, ...)
  local f = o and o[method]
  if type(f) == "function" then
    local ok, a, b = pcall(f, o, ...)
    if ok then
      return a, b
    end
  end
  return nil
end
H.Try = Try

function H.Font(fs, size, flags)
  local T = _G.NockTheme
  local ok = false
  if T and T.EnsureFont then
    ok = pcall(T.EnsureFont, fs, size or H.SIZE.body, flags or "")
  end
  if not ok then
    Try(fs, "SetFont", "Fonts\\FRIZQT__.TTF", size or H.SIZE.body, flags or "")
  end
  Try(fs, "SetShadowOffset", 1, -1)
  Try(fs, "SetShadowColor", 0, 0, 0, 0.9)
end

function H.Color(fs, c, a)
  c = c or H.C.text
  Try(fs, "SetTextColor", c[1], c[2], c[3], a or 1)
end

function H.Texture(parent, name, layer, sub)
  local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
  t:SetTexture(H.Tex(name))
  return t
end

function H.Text(parent, size, justify, color)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  H.Font(fs, size)
  Try(fs, "SetJustifyH", justify or "LEFT")
  Try(fs, "SetWordWrap", false)
  H.Color(fs, color)
  return fs
end

-- World position of the player in yards; nil inside instances.
function H.PlayerWorld()
  if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition and C_Map.GetWorldPosFromMapPos) then
    return nil
  end
  local map = Core.Number(Core.Call(C_Map.GetBestMapForUnit, "player"))
  if not map then
    return nil
  end
  local pos = Core.Call(C_Map.GetPlayerMapPosition, map, "player")
  if not pos then
    return nil
  end
  local inst, world = Core.Call(C_Map.GetWorldPosFromMapPos, map, pos)
  if not (inst and world and world.GetXY) then
    return nil
  end
  local x, y = world:GetXY()
  return Core.Number(x), Core.Number(y), inst, map
end

-- Player position on the zone map (0-1) and the uiMapID.
function H.PlayerMapPos()
  if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then
    return nil
  end
  local map = Core.Number(Core.Call(C_Map.GetBestMapForUnit, "player"))
  if not map then
    return nil
  end
  local pos = Core.Call(C_Map.GetPlayerMapPosition, map, "player")
  if not (pos and pos.GetXY) then
    return nil
  end
  local x, y = pos:GetXY()
  x, y = Core.Number(x), Core.Number(y)
  if not (x and y) or (x == 0 and y == 0) then
    return nil
  end
  return map, x, y
end

function H.MapName(map)
  if map and C_Map and C_Map.GetMapInfo then
    local info = Core.Call(C_Map.GetMapInfo, map)
    if type(info) == "table" and type(info.name) == "string" then
      return info.name
    end
  end
  return nil
end

function H.Clock(sec)
  sec = math.max(0, math.floor((tonumber(sec) or 0) + 0.5))
  return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

-- Calm fades ------------------------------------------------------------------------

local fading = {}
local fader = CreateFrame("Frame")
local function FadeStep(_, elapsed)
  local any = false
  for f, s in pairs(fading) do
    s.t = s.t + (elapsed or 0)
    local p = s.dur > 0 and math.min(1, s.t / s.dur) or 1
    local a = s.from + (s.to - s.from) * p
    Try(f, "SetAlpha", a)
    if p >= 1 then
      fading[f] = nil
      if s.to <= 0 then
        f:Hide()
      end
      if s.done then
        pcall(s.done)
      end
    else
      any = true
    end
  end
  if not any and not next(fading) then
    fader:SetScript("OnUpdate", nil)
  end
end
function H.Fade(f, to, dur, done)
  if not f then
    return
  end
  local from = Try(f, "GetAlpha") or (to > 0 and 0 or 1)
  if to > 0 then
    f:Show()
  end
  fading[f] = { from = from, to = to, dur = dur or 0.25, t = 0, done = done }
  fader:SetScript("OnUpdate", FadeStep)
end

-- Panels ------------------------------------------------------------------------------
-- art: "small" (#2, 256x128) or "tall" (#3, 256x512).
-- Content sits inside the carved border (insets below), so text never touches the frame.
local ART = {
  small = { tex = "panel_small", ix = 0.075, iy = 0.13 },
  tall = { tex = "panel_tall", ix = 0.085, iy = 0.055 },
}

function H.Panel(o)
  local art = ART[o.art or "small"] or ART.small
  local f = CreateFrame("Frame", o.name, UIParent)
  f:SetSize(o.w or 300, o.h or 150)
  Try(f, "SetFrameStrata", o.strata or "MEDIUM")
  f.bg = f:CreateTexture(nil, "BACKGROUND")
  f.bg:SetAllPoints()
  f.bg:SetTexture(H.Tex(art.tex))
  local ix = math.floor((o.w or 300) * art.ix + 0.5)
  local iy = math.floor((o.h or 150) * art.iy + 0.5)
  f.ix, f.iy = ix, iy
  f.innerW = (o.w or 300) - ix * 2
  local x = ix
  if o.icon then
    f.icon = H.Texture(f, o.icon, "ARTWORK")
    f.icon:SetSize(28, 28)
    f.icon:SetPoint("TOPLEFT", ix - 2, -iy + 4)
    x = ix + 28 + 6
  end
  f.title = H.Text(f, H.SIZE.title, "LEFT", H.C.teal)
  f.title:SetPoint("TOPLEFT", x, -iy)
  f.title:SetWidth(f.innerW - (x - ix) - (o.close and 24 or 0))
  f.title:SetText(o.title or "")
  if o.close then
    local b = CreateFrame("Button", nil, f)
    b:SetSize(20, 20)
    b:SetPoint("TOPRIGHT", -ix + 4, -iy + 2)
    local t = H.Text(b, H.SIZE.title, "CENTER", H.C.dim)
    t:SetPoint("CENTER", 0, 0)
    t:SetText("x")
    b.label = t
    b:SetScript("OnEnter", function() H.Color(t, H.C.text) end)
    b:SetScript("OnLeave", function() H.Color(t, H.C.dim) end)
    b:SetScript("OnClick", function()
      if o.onClose then
        pcall(o.onClose)
      end
      H.Fade(f, 0, 0.2)
    end)
    f.close = b
  end
  -- Divider under the title (#5).
  f.div = H.Texture(f, "divider", "ARTWORK")
  f.div:SetSize(f.innerW, 8)
  f.div:SetPoint("TOPLEFT", ix, -iy - H.LINE - 4)
  f.top = iy + H.LINE + 12 -- first body line starts here
  f.lines = {}
  f:Hide()
  if o.move and Core.MakeMovable then
    Core.MakeMovable(f, o.move, o.label or o.title or o.move, o.default or { "CENTER", "CENTER", 0, 0 },
      { strata = o.strata or "MEDIUM", level = 10, mouse = o.mouse, preview = o.preview })
  end
  return f
end

-- Body line i of a panel (created on demand, one height, never overlapping).
function H.Line(f, i, size)
  local fs = f.lines[i]
  if not fs then
    fs = H.Text(f, size or H.SIZE.body, "LEFT", H.C.text)
    fs:SetPoint("TOPLEFT", f.ix, -(f.top + (i - 1) * (H.LINE + 2)))
    fs:SetWidth(f.innerW)
    f.lines[i] = fs
  end
  return fs
end

function H.SetLines(f, list, from)
  from = from or 1
  local n = 0
  for i, row in ipairs(list or {}) do
    local fs = H.Line(f, from + i - 1)
    if type(row) == "table" then
      fs:SetText(row[1] or "")
      H.Color(fs, row[2])
    else
      fs:SetText(row or "")
      H.Color(fs, H.C.text)
    end
    fs:Show()
    n = i
  end
  for i = from + n, #f.lines do
    f.lines[i]:SetText("")
    f.lines[i]:Hide()
  end
  return n
end

-- Bars (#11 fill tinted, #12 background, #13 spark) -------------------------------------

function H.Bar(parent, w, h)
  local b = CreateFrame("Frame", nil, parent)
  b:SetSize(w, h)
  b.bg = H.Texture(b, "bar_bg", "BACKGROUND")
  b.bg:SetAllPoints()
  b.fill = H.Texture(b, "bar_fill", "ARTWORK")
  b.fill:SetPoint("TOPLEFT", 2, -2)
  b.fill:SetPoint("BOTTOMLEFT", 2, 2)
  b.fill:SetWidth(1)
  b.spark = H.Texture(b, "bar_spark", "OVERLAY")
  b.spark:SetSize(h + 8, h + 8)
  Try(b.spark, "SetBlendMode", "ADD")
  b.w = w
  function b:SetValue(v)
    v = math.max(0, math.min(1, tonumber(v) or 0))
    local px = math.max(1, (self.w - 4) * v)
    self.fill:SetWidth(px)
    Try(self.fill, "SetTexCoord", 0, math.max(0.004, v), 0, 1)
    self.spark:ClearAllPoints()
    self.spark:SetPoint("CENTER", self, "LEFT", 2 + px, 0)
    if v <= 0.001 or v >= 0.999 then
      self.spark:Hide()
    else
      self.spark:Show()
    end
  end
  function b:SetColor(c)
    Try(self.fill, "SetVertexColor", c[1], c[2], c[3], 0.95)
  end
  b:SetColor(H.C.teal)
  b:SetValue(0)
  return b
end

-- Module: Holo look for alerts ------------------------------------------------------------

local M = Core.Register({
  id = "holo",
  name = "Holo look",
  desc = "Holographic banners for Nock alerts (the 3.14 panels always use the holo frames).",
  cmd = { "holo" },
  defaults = { on = true, alerts = true },
  options = {
    { key = "alerts", label = "Holo alert banners (teal banner, red danger banner for critical alerts)" },
  },
  help = { "/nock holo — holo alert banners on or off   /nock holo test" },
})

function H.AlertsOn()
  return Core.Enabled("holo") and Core.Get("holo", "alerts") ~= false
end

function M:Slash(rest)
  if rest == "test" then
    if Nock.Alerts then
      Nock.Alerts:Test()
    end
    return
  elseif rest == "alerts" then
    Core.Set("holo", "alerts", not (Core.Get("holo", "alerts") ~= false))
  end
  Core.Say("Holo alert banners: " .. (H.AlertsOn() and "on" or "off") .. ".  /nock holo alerts | test | off")
end

function M:Report()
  return { H.AlertsOn() and "Alerts use the holographic banners." or "Alerts use the HUD style's plain toast." }
end

-- Module: boot-up ---------------------------------------------------------------------------

local B = Core.Register({
  id = "boot",
  name = "Holo boot-up",
  desc = "A calm 2-3 second start-up on login: ammo, pet, food, bags and repairs, then Ready to hunt.",
  cmd = { "boot", "bootup" },
  defaults = { on = true },
  help = { "/nock boot — play the holo boot-up now   /nock boot on | off" },
})

-- Checks (pure parts tested). Each returns { label, ok (true/false/nil), detail }.
function B.AmmoCheck(count)
  if count == nil then
    return { "Ammo", nil, "not readable" }
  end
  return { "Ammo", count >= 200, string.format("%d", count) }
end

function B.BagsCheck(free)
  if free == nil then
    return { "Bags", nil, "not readable" }
  end
  return { "Bags", free >= 4, string.format("%d free", free) }
end

function B.DurabilityCheck(lowest)
  if lowest == nil then
    return { "Repairs", nil, "not readable" }
  end
  return { "Repairs", lowest >= 0.25, string.format("lowest %d%%", math.floor(lowest * 100 + 0.5)) }
end

local function AmmoCount()
  if not GetInventoryItemCount then
    return nil
  end
  local slot = (GetInventorySlotInfo and Core.Number(Core.Call(GetInventorySlotInfo, "AmmoSlot"))) or 0
  if slot and slot > 0 then
    local id = GetInventoryItemID and Core.Number(Core.Call(GetInventoryItemID, "player", slot))
    if not id then
      return 0
    end
    return Core.Number(Core.Call(GetInventoryItemCount, "player", slot))
  end
  return nil
end

local function FreeSlots()
  local free, any = 0, false
  for bag = 0, 4 do
    local n
    if C_Container and C_Container.GetContainerNumFreeSlots then
      n = Core.Number(Core.Call(C_Container.GetContainerNumFreeSlots, bag))
    elseif GetContainerNumFreeSlots then
      n = Core.Number(Core.Call(GetContainerNumFreeSlots, bag))
    end
    if n then
      free, any = free + n, true
    end
  end
  return any and free or nil
end

local function LowestDurability()
  if not GetInventoryItemDurability then
    return nil
  end
  local low
  for slot = 1, 18 do
    local cur, max = Core.Call(GetInventoryItemDurability, slot)
    cur, max = Core.Number(cur), Core.Number(max)
    if cur and max and max > 0 then
      local p = cur / max
      if not low or p < low then
        low = p
      end
    end
  end
  return low or 1
end

local function PetCheck()
  if Core.UnitFlag(UnitExists, "pet") ~= true then
    if Core.Knows("Call Pet") then
      return { "Pet", false, "not out" }
    end
    return { "Pet", nil, "none yet" }
  end
  local h = GetPetHappiness and Core.Number(Core.Call(GetPetHappiness))
  local name = Core.Call(UnitName, "pet")
  name = (type(name) == "string" and not Core.IsSecret(name)) and name or "Pet"
  if h then
    return { "Pet", h >= 2, name .. (h == 3 and ", happy" or (h == 2 and ", content" or ", unhappy")) }
  end
  return { "Pet", true, name }
end

local function FoodCheck()
  if Core.UnitFlag(UnitExists, "pet") ~= true then
    return { "Pet food", nil, "no pet out" }
  end
  local n = 0
  local ok = pcall(function()
    for _, it in ipairs(Core.Bags() or {}) do
      if Core.FoodDiet and Core.FoodDiet(it) then
        n = n + (it.count or 1)
      end
    end
  end)
  if not ok then
    return { "Pet food", nil, "not readable" }
  end
  return { "Pet food", n >= 5, string.format("%d", n) }
end

function B.Checks()
  local list = {}
  list[#list + 1] = B.AmmoCheck(AmmoCount())
  list[#list + 1] = PetCheck()
  list[#list + 1] = FoodCheck()
  list[#list + 1] = B.BagsCheck(FreeSlots())
  list[#list + 1] = B.DurabilityCheck(LowestDurability())
  return list
end

local boot
local DURATION = 2.6

local function MakeBoot()
  if boot then
    return boot
  end
  local f = CreateFrame("Button", "NockHoloBoot", UIParent)
  f:SetSize(420, 420)
  f:SetPoint("CENTER", 0, 60)
  Try(f, "SetFrameStrata", "DIALOG")
  f.glow = H.Texture(f, "glow", "BACKGROUND")
  f.glow:SetSize(300, 300)
  f.glow:SetPoint("CENTER", 0, 60)
  Try(f.glow, "SetBlendMode", "ADD")
  f.ring = H.Texture(f, "boot_ring", "ARTWORK")
  f.ring:SetSize(220, 220)
  f.ring:SetPoint("CENTER", 0, 60)
  f.emblem = H.Texture(f, "emblem", "ARTWORK", 1)
  f.emblem:SetSize(150, 150)
  f.emblem:SetPoint("CENTER", 0, 60)
  f.rows = {}
  for i = 1, 5 do
    local l = H.Text(f, H.SIZE.body, "LEFT", H.C.dim)
    l:SetPoint("TOPLEFT", f, "CENTER", -110, -64 - (i - 1) * (H.LINE + 2))
    l:SetWidth(110)
    local r = H.Text(f, H.SIZE.body, "RIGHT", H.C.text)
    r:SetPoint("TOPRIGHT", f, "CENTER", 110, -64 - (i - 1) * (H.LINE + 2))
    r:SetWidth(110)
    f.rows[i] = { l = l, r = r }
  end
  f.ready = H.Texture(f, "icon_ready", "ARTWORK")
  f.ready:SetSize(32, 32)
  f.readyText = H.Text(f, H.SIZE.big, "LEFT", H.C.teal)
  f.readyText:SetPoint("TOP", f, "CENTER", 18, -64 - 5 * (H.LINE + 2) - 8)
  f.ready:SetPoint("RIGHT", f.readyText, "LEFT", -8, 0)
  f.hint = H.Text(f, H.SIZE.small, "CENTER", H.C.dim)
  f.hint:SetPoint("BOTTOM", 0, 6)
  f.hint:SetText("Click to skip   /nock boot off")
  f:SetScript("OnClick", function(self)
    self:SetScript("OnUpdate", nil)
    H.Fade(self, 0, 0.2)
  end)
  f:Hide()
  boot = f
  B.frame = f
  return f
end

function B.Play(force)
  if Core.InCombat() and not force then
    return false
  end
  local f = MakeBoot()
  local checks = B.Checks()
  B.last = checks
  local allOk = true
  for _, c in ipairs(checks) do
    if c[2] == false then
      allOk = false
    end
  end
  for i, row in ipairs(f.rows) do
    row.l:SetText("")
    row.r:SetText("")
  end
  f.ready:Hide()
  f.readyText:SetText("")
  Try(f, "SetAlpha", 0)
  H.Fade(f, 1, 0.3)
  local t = 0
  local shown = 0
  f:SetScript("OnUpdate", function(self, elapsed)
    t = t + (elapsed or 0)
    -- Slow ring turn (one turn every 8 s) and a gentle glow breath.
    Try(self.ring, "SetRotation", -t * (math.pi / 4))
    Try(self.glow, "SetAlpha", 0.35 + 0.25 * math.sin(t * 2.4))
    local want = math.min(#checks, math.floor((t - 0.3) / 0.32) + 1)
    while shown < want do
      shown = shown + 1
      local c, row = checks[shown], self.rows[shown]
      row.l:SetText(c[1])
      row.r:SetText(c[3] or "")
      H.Color(row.r, c[2] == true and H.C.good or (c[2] == false and H.C.warn or H.C.dim))
    end
    if t >= 2.0 and not self.ready:IsShown() then
      -- #24 when every check passed, the amber warning triangle when one needs you.
      self.ready:SetTexture(H.Tex(allOk and "icon_ready" or "warn_amber"))
      self.ready:Show()
      self.readyText:SetText(allOk and "Ready to hunt" or "Ready, with notes")
      H.Color(self.readyText, allOk and H.C.teal or H.C.warn)
    end
    if t >= DURATION + (allOk and 0 or 1.4) then
      self:SetScript("OnUpdate", nil)
      H.Fade(self, 0, 0.45)
    end
  end)
  return true
end

Core.On("PLAYER_ENTERING_WORLD", "boot", function(_, isLogin, isReload)
  if isLogin == true and not B.played then
    B.played = true
    if C_Timer and C_Timer.After then
      C_Timer.After(1.5, function()
        if Core.Enabled("boot") then
          pcall(B.Play)
        end
      end)
    end
  end
end)

function B:Slash(rest)
  if B.Play(true) then
    return
  end
  Core.Say("The boot-up waits until you leave combat.")
end

function B:Report()
  local out = {}
  for _, c in ipairs(B.last or B.Checks()) do
    out[#out + 1] = string.format("%s: %s", c[1], c[3] or "?")
  end
  return out
end
