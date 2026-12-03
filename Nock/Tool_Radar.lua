--[[
  Nock 3.14.0 hunter tool: threat radar.

  A round holo radar (#6, slow sweep #7) of the units around you that have
  a nameplate: hostile red, neutral amber, rare white with a glint, your pet
  green (#8a-d). Your target wears the lock reticle (#9).

  What Forever lets an addon see, and how the radar copes:
    * Other units have no readable position (UnitPosition is party only),
      so a blip's direction comes from where its nameplate sits on your
      screen. Up on the radar is where your camera looks. Units behind the
      camera have no nameplate, so they are not on the radar.
    * Distance comes from range checks Forever keeps readable: melee (Raptor
      Strike / Wing Clip), 10 yards, 28 yards and Auto Shot range. That gives
      bands (about 4, 7, 9, 18, 31, 40+ yards), not exact yards.
    * Your pet's blip uses real positions when the client hands them over
      (UnitPosition for you and your pet); otherwise the pet is not drawn.

  Aggro switch: when a mob that was hitting your pet turns to you, a big
  critical alert (#15 icon on the danger banner #28): "Boar is on you", with
  "about 3 s to contact" when its distance band and run speed are readable.

  Needs nameplates on (V, or Interface > Names) to see units.
  /nock radar  on | off | show | hide | size <0.7-1.4>
]]

local Nock = _G.Nock
local Core = Nock and Nock.Core
local H = Nock and Nock.Holo
if not (Core and H) then
  return
end

local M = Core.Register({
  id = "radar",
  name = "Threat radar",
  desc = "Radar of nearby nameplated units, and a big warning when a mob turns from your pet to you.",
  cmd = { "radar" },
  defaults = { on = true, show = true, combatOnly = false, aggro = true, scale = 1 },
  options = {
    { key = "show", label = "Show the radar" },
    { key = "combatOnly", label = "Only show the radar in combat or with a hostile target" },
    { key = "aggro", label = "Big warning when a mob turns from your pet to you" },
  },
  help = { "/nock radar — threat radar   /nock radar show | hide | size 0.7-1.4 | test" },
})

if Nock.Alerts then
  Nock.Alerts:Register({ id = "radar.aggro", category = "radar", priority = "critical", icon = H.Tex("icon_threat"),
    title = "{mob} is on you", sub = "{eta}", cooldown = 4, label = "A mob turns from your pet to you" })
end

local SIZE = 200
local RANGE = 42 -- yards at the rim
local HALF_FOV = math.rad(48) -- half the horizontal camera view at the default field of view

-- Pure helpers (tested) -----------------------------------------------------------------

-- Distance band from range readings (true / false / nil each).
function M.Band(melee, close10, near28, shot)
  if melee == true then
    return 4
  end
  if close10 == true then
    return shot == true and 9 or 7
  end
  if shot == true then
    if near28 == true then
      return 18
    elseif near28 == false then
      return 31
    end
    return 22
  end
  if shot == false and close10 == false then
    return 42
  end
  if near28 == true then
    return 18
  elseif near28 == false then
    return 36
  end
  return nil
end

-- Bearing (radians, 0 = straight ahead, + = right) from a nameplate's screen x.
function M.Bearing(plateX, screenCenterX, screenHalfWidth)
  if not (plateX and screenCenterX and screenHalfWidth and screenHalfWidth > 0) then
    return nil
  end
  local f = (plateX - screenCenterX) / screenHalfWidth
  f = math.max(-1, math.min(1, f))
  return f * HALF_FOV
end

-- Radar x, y (pixels from centre) for a bearing and yards.
function M.Place(bearing, yards, radius)
  local r = math.min(1, (yards or RANGE) / RANGE) * radius
  return math.sin(bearing) * r, math.cos(bearing) * r
end

-- Seconds until contact: yards to melee (5) at the mob's run speed.
function M.ETA(yards, speed)
  if not (yards and speed and speed > 0.5) then
    return nil
  end
  return math.max(0, (yards - 5) / speed)
end

-- Readers ---------------------------------------------------------------------------------

local function InRange(spell, unit)
  local r
  if C_Spell and C_Spell.IsSpellInRange then
    r = Core.Call(C_Spell.IsSpellInRange, spell, unit)
  elseif IsSpellInRange then
    r = Core.Call(IsSpellInRange, spell, unit)
  end
  return Core.Flag(r)
end

local function Interact(unit, i)
  if not CheckInteractDistance then
    return nil
  end
  return Core.Flag(Core.Call(CheckInteractDistance, unit, i))
end

function M.Yards(unit)
  local melee
  for _, s in ipairs({ "Raptor Strike", "Wing Clip" }) do
    if Core.Knows(s) then
      melee = InRange(s, unit)
      if melee ~= nil then
        break
      end
    end
  end
  local shot = InRange("Auto Shot", unit)
  return M.Band(melee, Interact(unit, 3), Interact(unit, 4), shot)
end

local function Str(v)
  if type(v) == "string" and not Core.IsSecret(v) then
    return v
  end
  return nil
end

-- "hostile" | "neutral" | "rare" | nil (friendly or unreadable)
function M.Kind(unit)
  if Core.UnitFlag(UnitIsUnit, unit, "pet") == true then
    return "pet"
  end
  if Core.UnitFlag(UnitIsDead, unit) == true then
    return nil
  end
  local class = Str(UnitClassification and Core.Call(UnitClassification, unit))
  local attack = Core.UnitFlag(UnitCanAttack, "player", unit)
  if attack ~= true then
    return nil
  end
  if class == "rare" or class == "rareelite" then
    return "rare"
  end
  local reaction = UnitReaction and Core.Number(Core.Call(UnitReaction, unit, "player"))
  if reaction and reaction >= 4 then
    return "neutral"
  end
  return "hostile"
end

local function Plates()
  if not (C_NamePlate and C_NamePlate.GetNamePlates) then
    return {}
  end
  local list = Core.Call(C_NamePlate.GetNamePlates)
  return type(list) == "table" and list or {}
end

local function PlateUnit(p)
  local u = p and (p.namePlateUnitToken or (p.UnitFrame and p.UnitFrame.unit))
  return Str(u)
end

-- Aggro watch ------------------------------------------------------------------------------

local onPet = {} -- unit GUID -> true while its target was the pet

local function GUID(unit)
  return Str(UnitGUID and Core.Call(UnitGUID, unit))
end

function M.CheckAggro(unit)
  local g = GUID(unit)
  if not g then
    return
  end
  local tgt = unit .. "target"
  local onMe = Core.UnitFlag(UnitIsUnit, tgt, "player")
  local onPetNow = Core.UnitFlag(UnitIsUnit, tgt, "pet")
  if onPetNow == true then
    onPet[g] = true
    return
  end
  if onMe == true and onPet[g] then
    onPet[g] = nil
    if Core.Get("radar", "aggro") ~= false and Nock.Alerts then
      local name = Str(UnitName and Core.Call(UnitName, unit)) or "A mob"
      local yards = M.Yards(unit)
      local speed = GetUnitSpeed and Core.Number(Core.Call(GetUnitSpeed, unit))
      local eta = M.ETA(yards, speed)
      local sub
      if yards and yards <= 5 then
        sub = "In melee now: Wing Clip, Disengage or Feign Death"
      elseif eta then
        sub = string.format("About %d s to contact: Concussive Shot or step back", math.floor(eta + 0.5))
      else
        sub = "It left your pet: Growl, Concussive Shot or step back"
      end
      Nock.Alerts:Fire("radar.aggro", { mob = name, eta = sub })
    end
  elseif onMe == false or onPetNow == false then
    -- targeting someone else: keep the pet memory only while it targets the pet
    if onPetNow == false then
      onPet[g] = nil
    end
  end
end

-- Frame -------------------------------------------------------------------------------------

local frame
local blips = {}
local TEX = { hostile = "blip_hostile", neutral = "blip_neutral", rare = "blip_rare", pet = "blip_pet" }

local function Make()
  if frame then
    return frame
  end
  local f = CreateFrame("Frame", "NockRadar", UIParent)
  f:SetSize(SIZE, SIZE)
  f.disc = H.Texture(f, "radar_disc", "BACKGROUND")
  f.disc:SetAllPoints()
  f.sweep = H.Texture(f, "radar_sweep", "ARTWORK")
  f.sweep:SetAllPoints()
  H.Try(f.sweep, "SetBlendMode", "ADD")
  H.Try(f.sweep, "SetAlpha", 0.55)
  f.reticle = H.Texture(f, "reticle", "OVERLAY", 2)
  f.reticle:SetSize(30, 30)
  f.reticle:Hide()
  f.note = H.Text(f, H.SIZE.small, "CENTER", H.C.dim)
  f.note:SetPoint("TOP", f, "BOTTOM", 0, -4)
  f.note:SetWidth(SIZE + 40)
  f.angle = 0
  f:SetScript("OnUpdate", function(self, elapsed)
    -- One calm turn every 6 seconds.
    self.angle = (self.angle - (elapsed or 0) * (2 * math.pi / 6)) % (2 * math.pi)
    H.Try(self.sweep, "SetRotation", self.angle)
  end)
  f:Hide()
  if Core.MakeMovable then
    Core.MakeMovable(f, "radar", "Threat radar", { "RIGHT", "RIGHT", -40, -70 }, { strata = "MEDIUM", level = 8 })
  end
  frame = f
  M.frame = f
  return f
end

local function Blip(i)
  local b = blips[i]
  if not b then
    b = frame:CreateTexture(nil, "OVERLAY", nil, 1)
    b:SetSize(18, 18)
    blips[i] = b
  end
  return b
end

function M.Scan()
  local cx = UIParent and UIParent.GetCenter and select(1, UIParent:GetCenter())
  local w = UIParent and UIParent.GetWidth and UIParent:GetWidth()
  local list = {}
  for _, p in ipairs(Plates()) do
    local unit = PlateUnit(p)
    if unit then
      local kind = M.Kind(unit)
      if kind then
        M.CheckAggro(unit)
        local px = p.GetCenter and select(1, Core.Call(p.GetCenter, p))
        local scale = (p.GetEffectiveScale and Core.Number(Core.Call(p.GetEffectiveScale, p))) or 1
        local uiScale = (UIParent.GetEffectiveScale and Core.Number(UIParent:GetEffectiveScale())) or 1
        if px then
          px = px * scale / uiScale
        end
        local bearing = M.Bearing(Core.Number(px), Core.Number(cx), w and w / 2)
        if bearing then
          local yards = M.Yards(unit)
          list[#list + 1] = { kind = kind, bearing = bearing, yards = yards, target = Core.UnitFlag(UnitIsUnit, unit, "target") == true }
        end
      end
    end
  end
  -- The pet from real positions, when readable.
  if Core.UnitFlag(UnitExists, "pet") == true and UnitPosition and GetPlayerFacing then
    local py, px = Core.Call(UnitPosition, "player")
    local ey, ex = Core.Call(UnitPosition, "pet")
    local facing = Core.Number(Core.Call(GetPlayerFacing))
    py, px, ey, ex = Core.Number(py), Core.Number(px), Core.Number(ey), Core.Number(ex)
    if py and px and ey and ex and facing then
      -- UnitPosition: y grows north, x grows west... returns (y, x) in WoW order.
      local north, west = ey - py, ex - px
      local d = math.sqrt(north * north + west * west)
      local ang = math.atan2(-west, north) -- 0 = north, + = east
      list[#list + 1] = { kind = "pet", bearing = ang + facing, yards = d, exact = true }
    end
  end
  return list
end

function M.Paint()
  local on = Core.Enabled("radar") and Core.Get("radar", "show") ~= false
  if on and Core.Get("radar", "combatOnly") == true and not (Core.InCombat() or Core.HasHostileTarget()) then
    on = false
  end
  if not on and not (Core.Unlocked and Core.Unlocked() and Core.Enabled("radar")) then
    if frame and frame:IsShown() then
      H.Fade(frame, 0, 0.3)
    end
    return
  end
  local f = Make()
  H.Try(f, "SetScale", tonumber(Core.Get("radar", "scale")) or 1)
  local list = M.Scan()
  local radius = SIZE / 2 - 14
  local used = 0
  f.reticle:Hide()
  for _, u in ipairs(list) do
    used = used + 1
    local b = Blip(used)
    b:SetTexture(H.Tex(TEX[u.kind] or "blip_hostile"))
    local x, y = M.Place(u.bearing, u.yards, radius)
    b:ClearAllPoints()
    b:SetPoint("CENTER", f, "CENTER", x, y)
    H.Try(b, "SetAlpha", u.yards and 1 or 0.5)
    b:Show()
    if u.target then
      f.reticle:ClearAllPoints()
      f.reticle:SetPoint("CENTER", f, "CENTER", x, y)
      f.reticle:Show()
    end
  end
  for i = used + 1, #blips do
    blips[i]:Hide()
  end
  if #Plates() == 0 and Core.InCombat() then
    f.note:SetText("No nameplates: press V to show them")
  else
    f.note:SetText("")
  end
  if not f:IsShown() then
    H.Fade(f, 1, 0.3)
  end
end

Core.Every("radar", 0.2, function()
  M.Paint()
end)

Core.On("PLAYER_REGEN_ENABLED", "radar", function()
  for k in pairs(onPet) do
    onPet[k] = nil
  end
end)

function M:Refresh()
  M.Paint()
end

function M:Slash(rest)
  local word, more = (rest or ""):match("^(%S*)%s*(.*)$")
  if word == "show" or word == "hide" then
    Core.Set("radar", "show", word == "show")
    return Core.Say("Radar " .. (word == "show" and "shown." or "hidden."))
  elseif word == "size" or word == "scale" then
    local v = tonumber(more)
    if v and v >= 0.7 and v <= 1.4 then
      Core.Set("radar", "scale", v)
    end
    return Core.Say(string.format("Radar size %.2f (/nock radar size 0.7-1.4)", tonumber(Core.Get("radar", "scale")) or 1))
  elseif word == "test" then
    if Nock.Alerts then
      Nock.Alerts:Fire("radar.aggro", { mob = "Plainstrider", eta = "About 3 s to contact: Concussive Shot or step back" }, { force = true })
    end
    return
  end
  for _, l in ipairs(M:Report()) do
    Core.Say(l)
  end
end

function M:Report()
  return {
    "Up on the radar is where your camera looks. Blips are units with a nameplate; distance is a range band, not exact yards.",
    "Red hostile, amber neutral, white rare, green your pet. /nock radar show | hide | size | test",
  }
end
