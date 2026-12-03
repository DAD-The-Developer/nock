--[[
  Nock 3.14.0 hunter tool: Auto Shot clipping coach.

  While Auto Shot is on, a slim holo swing bar (#11/#12) fills toward your
  next shot. The marker (#14) sits half a second before the shot: from
  there on, stand still and do not start a cast, or the shot waits.

  After each shot the coach compares the gap with your ranged speed
  (UnitRangedDamage). A gap more than 0.15 s late counts as clipped:
  "Clipped 0.4 s (Aimed Shot)" when a cast ran over the shot, "Late 0.6 s:
  you moved" when you were moving. The session total (time lost and the
  share of your Auto Shot damage it cost) is on /nock swing and the session
  report.

  Forever gives addons no combat log; Nock times shots from your own Auto
  Shot casts (UNIT_SPELLCAST_SUCCEEDED, spell 75). If the client does not
  report them, the bar stays hidden.

  /nock swing  on | off | show | hide | reset
]]

local Nock = _G.Nock
local Core = Nock and Nock.Core
local H = Nock and Nock.Holo
if not (Core and H) then
  return
end

local M = Core.Register({
  id = "swing",
  name = "Auto Shot clipping coach",
  desc = "Swing bar with a stand-still marker, and how much Auto Shot time your casts and movement cost.",
  cmd = { "swing", "autoshot", "coach" },
  defaults = { on = true, show = true },
  options = {
    { key = "show", label = "Show the Auto Shot swing bar while shooting" },
  },
  help = { "/nock swing — Auto Shot clipping coach   /nock swing show | hide | reset" },
})

local AUTO = 75
local WIND = 0.5
local SLACK = 0.15
local S = { shooting = false, last = nil, shots = 0, lost = 0, clips = 0, moved = 0, castName = nil, wasMoving = false, total = 0 }
M.state = S

-- Pure (tested): what a gap between two shots means.
-- returns "ok" | "clip" | "moved" | nil (a break, not a clip), late seconds
function M.Judge(gap, speed, casted, moved)
  if not (gap and speed and speed > 0) then
    return nil
  end
  local late = gap - speed
  if late <= SLACK then
    return "ok", math.max(0, late)
  end
  if gap > speed * 2.5 then
    return nil, late
  end
  if casted then
    return "clip", late
  end
  if moved then
    return "moved", late
  end
  return "clip", late
end

-- Share of Auto Shot time lost (0-1).
function M.LostShare(lost, shots, speed)
  if not (shots and shots > 0 and speed and speed > 0) then
    return 0
  end
  local ideal = shots * speed
  return lost / (ideal + lost)
end

local function Speed()
  return UnitRangedDamage and Core.Number(Core.Call(UnitRangedDamage, "player")) or nil
end

local bar
local function Make()
  if bar then
    return bar
  end
  local f = CreateFrame("Frame", "NockSwingBar", UIParent)
  f:SetSize(280, 42)
  f.bar = H.Bar(f, 280, 18)
  f.bar:SetPoint("TOP", 0, 0)
  f.icon = H.Texture(f, "icon_stopwatch", "ARTWORK")
  f.icon:SetSize(24, 24)
  f.icon:SetPoint("RIGHT", f.bar, "LEFT", -6, 0)
  f.marker = H.Texture(f.bar, "swing_marker", "OVERLAY", 2)
  f.marker:SetSize(12, 28)
  f.time = H.Text(f.bar, H.SIZE.small, "RIGHT", H.C.text)
  f.time:SetPoint("RIGHT", -6, 0)
  f.note = H.Text(f, H.SIZE.small, "CENTER", H.C.dim)
  f.note:SetPoint("TOP", f.bar, "BOTTOM", 0, -5)
  f.note:SetWidth(280)
  f:Hide()
  if Core.MakeMovable then
    Core.MakeMovable(f, "swing", "Auto Shot swing bar", { "CENTER", "CENTER", 0, -130 }, { strata = "MEDIUM", level = 8 })
  end
  f:SetScript("OnUpdate", function(self)
    local sp = Speed()
    if not (S.last and sp) then
      return
    end
    local p = (Core.Now() - S.last) / sp
    self.bar:SetValue(math.min(1, p))
    local left = math.max(0, sp - (Core.Now() - S.last))
    self.time:SetText(string.format("%.1f s", left))
    self.bar:SetColor(left <= WIND and H.C.warn or H.C.teal)
    self.marker:ClearAllPoints()
    self.marker:SetPoint("CENTER", self.bar, "LEFT", 2 + (280 - 4) * math.max(0, (sp - WIND) / sp), 0)
    local moving = GetUnitSpeed and Core.Number(Core.Call(GetUnitSpeed, "player"))
    if moving and moving > 0 then
      S.wasMoving = true
    end
  end)
  bar = f
  M.frame = f
  return f
end

local function ShowBar(on)
  if on and Core.Get("swing", "show") ~= false then
    H.Fade(Make(), 1, 0.2)
  elseif bar and bar:IsShown() and not (Core.Unlocked and Core.Unlocked()) then
    H.Fade(bar, 0, 0.4)
  end
end

Core.On("START_AUTOREPEAT_SPELL", "swing", function()
  S.shooting = true
  S.startAt = Core.Now()
  ShowBar(true)
end)
Core.On("STOP_AUTOREPEAT_SPELL", "swing", function()
  S.shooting = false
  S.last = nil
  ShowBar(false)
end)

Core.On("UNIT_SPELLCAST_START", "swing", function(_, unit, _, spellID)
  if unit ~= "player" or Core.IsSecret(spellID) then
    return
  end
  local n = C_Spell and C_Spell.GetSpellName and Core.Call(C_Spell.GetSpellName, spellID)
  if type(n) == "string" and not Core.IsSecret(n) then
    S.castName = n
  end
end)

Core.On("UNIT_SPELLCAST_SUCCEEDED", "swing", function(_, unit, _, spellID)
  if unit ~= "player" or Core.IsSecret(spellID) or spellID ~= AUTO then
    return
  end
  local now = Core.Now()
  local sp = Speed()
  if S.last and sp then
    local verdict, late = M.Judge(now - S.last, sp, S.castName ~= nil, S.wasMoving)
    if verdict then
      S.shots = S.shots + 1
      if verdict == "clip" or verdict == "moved" then
        S.lost = S.lost + late
        if verdict == "clip" then
          S.clips = S.clips + 1
        else
          S.moved = S.moved + 1
        end
      end
      if bar then
        if verdict == "clip" then
          bar.note:SetText(string.format("Clipped %.1f s%s", late, S.castName and (" (" .. S.castName .. ")") or ""))
          H.Color(bar.note, H.C.warn)
        elseif verdict == "moved" then
          bar.note:SetText(string.format("Late %.1f s: you moved", late))
          H.Color(bar.note, H.C.warn)
        else
          bar.note:SetText(string.format("Clean shot  ·  lost this session %.1f s", S.lost))
          H.Color(bar.note, H.C.dim)
        end
      end
    end
  end
  S.last = now
  S.castName = nil
  S.wasMoving = false
  if S.shooting then
    ShowBar(true)
  end
end)

function M.Summary()
  local sp = Speed()
  local share = M.LostShare(S.lost, S.shots, sp)
  if S.shots == 0 then
    return "No Auto Shots timed yet this session."
  end
  return string.format("%d Auto Shots, %d clipped by casts, %d late from moving: %.1f s lost (%d%% of Auto Shot damage)",
    S.shots, S.clips, S.moved, S.lost, math.floor(share * 100 + 0.5))
end

function M:Slash(rest)
  if rest == "show" or rest == "hide" then
    Core.Set("swing", "show", rest == "show")
    return Core.Say("Swing bar " .. (rest == "show" and "shown while shooting." or "hidden."))
  elseif rest == "reset" then
    S.shots, S.lost, S.clips, S.moved = 0, 0, 0, 0
    return Core.Say("Clipping coach session reset.")
  end
  Core.Say(M.Summary())
end

function M:Report()
  return { M.Summary(), "The marker is half a second before the shot: stand still and do not start a cast past it." }
end
