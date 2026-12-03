#!/usr/bin/env python3
"""Nock 3.14.0: the holographic HUD (Holo.lua and the 3.14 tools) on the Forever mock (Lua 5.1 via lupa)."""
import re, sys, struct
from pathlib import Path
sys.path.insert(0, __import__("os").path.dirname(__file__))
from forever_env import *

fails = []
def check(ok, what):
    print(("ok   " if ok else "FAIL ") + what)
    if not ok:
        fails.append(what)

# Textures: every Holo texture referenced in Lua exists as a 32-bit power-of-two TGA.
holo = ROOT / "Media" / "Holo"
NEW = ["Holo.lua", "Tool_Transport.lua", "Tool_Radar.lua", "Tool_Forecast.lua", "Tool_RareLog.lua", "Tool_ZoneIntel.lua", "Tool_Swing.lua", "Tool_Report.lua"]
src = "\n".join((ROOT / f).read_text() for f in NEW)
names = set(re.findall(r'H\.Tex(?:ture)?\((?:[a-z.]+, )?"([a-z_]+)"', src)) | set(re.findall(r'"((?:icon|blip|pin|banner|ring|warn)_[a-z]+)"', src))
missing = [n for n in sorted(names) if not (holo / (n + ".tga")).exists()]
check(not missing, "every referenced holo texture exists (%d names) %s" % (len(names), missing))
bad = []
for t in holo.glob("*.tga"):
    h = t.read_bytes()[:18]
    w, hh = struct.unpack("<HH", h[12:16])
    if not (h[2] == 2 and h[16] == 32 and h[17] & 8 and w & (w - 1) == 0 and hh & (hh - 1) == 0):
        bad.append(t.name)
check(len(list(holo.glob("*.tga"))) == 42 and not bad, "42 holo TGAs (32 used from the pack + 10 supplemental), all 32-bit uncompressed, power-of-two %s" % bad)
check("Holo.lua" in files and files.index("Holo.lua") < files.index("Tool_Transport.lua"), "Holo.lua loads before the 3.14 tools")
toc2 = (ROOT / "Nock.toc").read_text()
check(all(f in toc2 for f in ["Holo.lua", "Data_Transport.lua", "Tool_Transport.lua", "Tool_Radar.lua", "Tool_Forecast.lua",
    "Tool_RareLog.lua", "Tool_ZoneIntel.lua", "Tool_Swing.lua", "Tool_Report.lua"]), "both TOCs list the 3.14 files")

for e in ["ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD"]:
    ev(e)
timers()
L = lambda s: lua.eval(s)
def run(s): lua.execute(s)

run(r'''
Core = Nock.Core
H = Nock.Holo
FIRED = {}
local fire = Nock.Alerts.Fire
Nock.Alerts.Fire = function(self, id, vars, opts) FIRED[#FIRED + 1] = { id = id, vars = vars }; return fire(self, id, vars, opts) end
function fired(id) for _, f in ipairs(FIRED) do if f.id == id then return f end end end
function ErrCount() local n = 0; for k, v in pairs(Core.errors or {}) do print("tool error", k, v); n = n + 1 end; return n end
''')
check(L("ErrCount()") == 0, "no hunter tool errors after login")
for id in ["holo", "boot", "transport", "radar", "forecast", "rarelog", "hostiles", "intel", "swing", "report"]:
    check(L('Core.Module("%s") ~= nil and Core.Enabled("%s")' % (id, id)), "tool %s registered and on" % id)
    check(L('#(Core.Module("%s").help or {}) > 0' % id), "tool %s has /nock help" % id)

# 1. Boats
run('T = Core.Module("transport")')
check(L('select(1, T.Phase(300, 60, 1000, 1030)) == "docked" and math.abs(select(2, T.Phase(300, 60, 1000, 1030)) - 30) < 0.01'), "boat: docked 30 s after it arrived, 30 s left")
check(L('select(1, T.Phase(300, 60, 1000, 1100)) == "coming" and math.abs(select(2, T.Phase(300, 60, 1000, 1100)) - 200) < 0.01'), "boat: 100 s after arrival, next in 200 s")
check(L('select(1, T.Phase(300, 60, 1000, 1000 + 300 * 7 + 10)) == "docked"'), "boat: counts whole loops forward")
check(L('T.Phase(nil, 60, 1000, 1100) == nil'), "boat: no loop, no guess")
check(L('T.Learn(1000, 1486) == 486 and T.Learn(1000, 1050) == nil and T.Learn(1000, 3000) == nil'), "boat: learns a loop from two syncs 2-15 min apart only")
run('R1 = nil; for _, r in ipairs(Nock.Data.Transports) do if r.id == "mehley" then R1 = r end end')
check(L('select(2, T.RowText(R1, "menethil", NOW)):find("Not synced") ~= nil'), "boat: unsynced route says so")
run('T.Sync(R1, "menethil", NOW - 100)')
check(L('select(2, T.RowText(R1, "menethil", NOW)):find("Arrives in 3:49") ~= nil'), "boat: synced route counts down (5:29 loop)")
check(L('T.Ring(R1, "menethil", NOW) == "ring_quarter" and T.Ring(R1, "menethil", NOW + 120) == "ring_half" and T.Ring(R1, "menethil", NOW + 170) == "ring_three"'), "boat: ring fills as the ship comes (quarter, half, three quarters)")
check(L('T.Ring(R1, "menethil", NOW + 200) == "ring_soon" and T.Ring(R1, "menethil", NOW + 240) == "ring_docked" and T.Ring(R1, "theramore", NOW) == "ring_empty"'), "boat: amber ring when close, green docked, empty unsynced")
check(L('T.NextStop(R1, "menethil") == "theramore" and T.NextStop(R1, "theramore") == "menethil"'), "boat: next stop")
run('B1 = nil; for _, r in ipairs(Nock.Data.Transports) do if r.id == "bravery" then B1 = r end end')
check(L('B1.cycle == nil and select(2, T.RowText(B1, "menethil", NOW)):find("Loop not known") ~= nil'), "boat: Forever-changed route is honest (no loop)")
run('T.Sync(B1, "menethil", NOW - 600); T.Sync(B1, "menethil", NOW - 114)')
check(L('math.abs(T.Cycle(B1) - 486) < 0.01 and select(2, T.RowText(B1, "menethil", NOW)):find("Arrives in 6:12") ~= nil'), "boat: learned loop then counts down")
run('GetSubZoneText = function() return "Menethil Harbor" end; UnitFactionGroup = function() return "Alliance" end')
check(L('T.CurrentDock() == "menethil" and #T.RoutesAt("menethil") == 2'), "boat: sub-zone finds Menethil, two ships call there")
run('UnitFactionGroup = function() return "Horde" end')
check(L('T.CurrentDock() == nil'), "boat: Alliance dock ignored for Horde")
run('GetSubZoneText = function() return "Ratchet" end')
check(L('T.CurrentDock() == "ratchet"'), "boat: neutral Ratchet dock for Horde")
run('T.Paint()')
check(L('T.panel ~= nil and T.panel.title:GetText() == "Ratchet docks"'), "boat: panel shows at the dock with its name")
check(L('Nock.Pins and Nock.Pins.KINDS[#Nock.Pins.KINDS] ~= nil and (function() for _, k in ipairs(Nock.Pins.KINDS) do if k.id == "zeptower" then return k.tex:find("pin_zeppelin") ~= nil end end end)()'), "boat: zeppelin tower pin kind uses #31")
run('GetSubZoneText = function() return "" end')

# 2. Radar
run('RD = Core.Module("radar")')
check(L('RD.Band(true) == 4 and RD.Band(false, true, true, false) == 7 and RD.Band(false, false, true, true) == 18 and RD.Band(false, false, false, true) == 31 and RD.Band(false, false, nil, false) == 42'), "radar: range bands")
check(L('RD.Band(nil, nil, nil, nil) == nil'), "radar: unknown range is unknown")
check(L('RD.Bearing(960, 960, 960) == 0 and RD.Bearing(1920, 960, 960) > 0.8 and RD.Bearing(0, 960, 960) < -0.8'), "radar: bearing from nameplate x")
check(L('math.abs(select(2, RD.Place(0, 21, 100)) - 50) < 0.01'), "radar: 21 yd straight ahead is half way up")
check(L('math.abs(RD.ETA(19, 7) - 2) < 0.01 and RD.ETA(nil, 7) == nil'), "radar: seconds to contact")
run(r'''
UNITS = { nameplate1 = { name = "Plainstrider", guid = "Creature-1", attack = true, reaction = 2, class = "normal", target = "pet" } }
local oldExists, oldIsUnit = UnitExists, UnitIsUnit
function UnitGUID(u) local t = UNITS[u]; return t and t.guid end
function UnitName(u) local t = UNITS[u]; if t then return t.name end; if u == "pet" then return PET.present and PET.name or nil end; return "Ben" end
function UnitCanAttack(a, u) local t = UNITS[u]; return t and t.attack or false end
function UnitReaction(u) local t = UNITS[u]; return t and t.reaction end
function UnitClassification(u) local t = UNITS[u]; return t and t.class or "normal" end
function UnitIsUnit(a, b)
  local base = a:match("^(.-)target$")
  if base and UNITS[base] then return UNITS[base].target == b end
  return a == b
end
function UnitIsDead() return false end
function GetUnitSpeed() return 7 end
function CheckInteractDistance() return false end
C_Spell.IsSpellInRange = function(s, u) if s == "Auto Shot" then return true end return false end
''')
run('RD.CheckAggro("nameplate1")')
check(L('fired("radar.aggro") == nil'), "radar: no warning while the mob hits the pet")
run('UNITS.nameplate1.target = "player"; RD.CheckAggro("nameplate1")')
f = L('fired("radar.aggro")')
check(f is not None and "Plainstrider" == f.vars.mob and "s to contact" in f.vars.eta, "radar: pet-to-you switch fires the big warning with time to contact")
check(L('Nock.Alerts:Get("radar.aggro").priority == "critical" and Nock.Alerts:Get("radar.aggro").icon:find("icon_threat")'), "radar: critical alert with #15 icon")
run('FIRED = {}; RD.CheckAggro("nameplate1")')
check(L('fired("radar.aggro") == nil'), "radar: one warning per switch")
run('UNITS.nameplate1.class = "rare"')
check(L('RD.Kind("nameplate1") == "rare"'), "radar: rare is white")
run('UNITS.nameplate1.class = "normal"; UNITS.nameplate1.reaction = 4')
check(L('RD.Kind("nameplate1") == "neutral"'), "radar: neutral is amber")

# 3. Fight forecast
run('FC = Core.Module("forecast")')
check(L('math.abs(FC.Rate({ {0, 100}, {4, 80} }) - 5) < 0.01 and FC.Rate({ {0, 100} }) == nil'), "forecast: health rate")
check(L('FC.TimeLeft(80, 5) == 16 and FC.TimeLeft(80, 0) == nil'), "forecast: time left")
check(L('FC.Verdict(10, 20) == "win" and FC.Verdict(10, 12) == "close" and FC.Verdict(10, 6) == "lose" and FC.Verdict(nil, 6) == nil'), "forecast: verdicts")
run('FC.Paint(60, 30, 8, 4, "lose")')
check(L('FC.panel.verdict:GetText():find("Losing") ~= nil'), "forecast: losing panel says Feign Death or run")
check(L('FC.panel.badge:GetTexture():find("warn_red") ~= nil'), "forecast: red badge when losing")

# 4. Zone intel
run('ZI = Core.Module("intel")')
check(L('select(1, ZI.LevelBand(Nock.Data.Route.Horde, "Durotar")) == 1 and select(2, ZI.LevelBand(Nock.Data.Route.Horde, "Durotar")) == 10'), "intel: level band from the route")
run('ZL = ZI.Lines(1411, "Durotar", "H", "Horde", 6)')
check(L('(function() local s = ""; for _, l in ipairs(ZL) do s = s .. (type(l) == "table" and l[1] or l) .. "\\n" end; ZS = s; return s:find("Hunter trainer") and s:find("Levels 1%-10") and s:find("Death Flayer") and s:find("Orgrimmar zeppelin tower") end)()'), "intel: Durotar brief has trainer, levels, rare beast and the zeppelin tower")
print(L('ZS'))

# 5/6. Rare log and hostile players
run('RL = Nock.RareLog; LIST = {}')
check(L('RL.Log(LIST, "Death Flayer", 11, 1411, 0.36, 0.49, 100, 5000) ~= nil and RL.Log(LIST, "Death Flayer", 11, 1411, 0.36, 0.49, 200, 5100) == nil and #LIST == 1'), "rarelog: logs once per 10 minutes")
check(L('RL.Ago(30) == "just now" and RL.Ago(600) == "10 min ago" and RL.Ago(7200) == "2 h ago"'), "rarelog: ages")
run('UNITS.target = { name = "Death Flayer", guid = "Creature-9", attack = true, reaction = 2, class = "rare" }; function UnitExists(u) return UNITS[u] ~= nil or u == "player" or (u == "pet" and PET.present) end; function UnitIsPlayer(u) local t = UNITS[u]; return t and t.player or false end; FIRED = {}; RL.Check("target")')
check(L('fired("rarelog.seen") ~= nil and #NockCharDB.rarelog >= 1 and NockCharDB.rarelog[1].name == "Death Flayer"'), "rarelog: rare target is logged and toasted")
HP = 'Core.Module("hostiles")'
run('HP = %s; HL = {}' % HP)
run('HP.Note(HL, "Gankz", 60, "Rogue", 1434, 0.3, 0.3, 100); HP.Note(HL, "Gankz", 60, "Rogue", 1434, 0.3, 0.3, 200)')
check(L('#HL == 1 and HL[1].count == 2 and HL[1].at == 200'), "hostiles: same player counted, not duplicated")
run('UNITS.target = { name = "Gankz", guid = "Player-1", attack = true, reaction = 1, player = true }; NockCharDB.hostiles = nil; Core.Dispatch("PLAYER_DEAD")')
check(L('NockCharDB.hostiles and NockCharDB.hostiles[1] and NockCharDB.hostiles[1].name == "Gankz"'), "hostiles: the player on you when you died is logged")
run('FIRED = {}; HP.Check("target")')
check(L('fired("hostiles.seen") ~= nil and fired("hostiles.seen").vars.sub:find("1 time") ~= nil'), "hostiles: warns when seen again")
run('FIRED = {}; HP.Check("target")')
check(L('fired("hostiles.seen") == nil'), "hostiles: at most once a minute")

# 7. Swing coach
run('SW = Core.Module("swing")')
check(L('SW.Judge(3.0, 3.0, false, false) == "ok" and SW.Judge(3.5, 3.0, true, false) == "clip" and SW.Judge(3.6, 3.0, false, true) == "moved" and SW.Judge(9, 3.0, false, false) == nil'), "swing: clean, clipped, moved, break")
check(L('math.abs(SW.LostShare(3, 9, 3) - 0.1) < 0.001'), "swing: share lost")
run(r'''
function UnitRangedDamage() return 3.0 end
Core.Dispatch("START_AUTOREPEAT_SPELL")
Core.Dispatch("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 75)
NOW = NOW + 3.0; Core.Dispatch("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 75)
Core.Dispatch("UNIT_SPELLCAST_START", "player", "x", 19434)
NOW = NOW + 3.6; Core.Dispatch("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 75)
''')
check(L('SW.state.shots == 2 and SW.state.clips == 1 and math.abs(SW.state.lost - 0.6) < 0.01'), "swing: a cast over the shot counts as a 0.6 s clip")
check(L('SW.frame ~= nil and SW.frame.note:GetText():find("Clipped 0.6 s %(Aimed Shot%)") ~= nil'), "swing: bar note names the cast")
run('Core.Dispatch("STOP_AUTOREPEAT_SPELL")')

# 8. Boot-up
run('BT = Core.Module("boot")')
check(L('BT.AmmoCheck(150)[2] == false and BT.AmmoCheck(800)[2] == true and BT.AmmoCheck(nil)[2] == nil'), "boot: ammo check")
check(L('BT.BagsCheck(2)[2] == false and BT.DurabilityCheck(0.1)[2] == false and BT.DurabilityCheck(0.9)[2] == true'), "boot: bags and repairs")
run('PLAYED = BT.Play(true)')
check(L('PLAYED == true and BT.frame ~= nil and #BT.last == 5'), "boot: plays with five checks")
run('COMBAT = true; PLAYED2 = BT.Play(false); COMBAT = false')
check(L('PLAYED2 == false'), "boot: never starts in combat")

# 9. Report
run('RP = Core.Module("report")')
run('RPL = RP.Build({ seconds = 3600, xp = 12000, kills = 40, money = 25000, deaths = 1, rares = 2, hostiles = 0, swing = "x" })')
check(L('(function() local s = ""; for _, l in ipairs(RPL) do s = s .. (type(l) == "table" and l[1] or l) .. "|" end; return s:find("Played 1h 00m") and s:find("12.0k per hour") and s:find("Kills 40") and s:find("Deaths 1") and s:find("Rares seen 2") end)()'), "report: lines")
print(L('(function() local s = ""; for _, l in ipairs(RPL) do s = s .. (type(l) == "table" and l[1] or l) .. " | " end; return s end)()'))
run('RP:Slash("")')
check(L('RP.panel ~= nil and RP.panel:IsShown()'), "report: /nock report opens the panel")
run('Core.Dispatch("PLAYER_LOGOUT")')
check(L('type(NockCharDB.lastReport) == "table" and NockCharDB.lastReport.seconds ~= nil'), "report: saved on logout for /nock report last")

# 10. Holo alert theme
run('Nock.Alerts:Test()')
check(L('ErrCount()') == 0, "alerts paint with the holo banner without errors")
run('Core.Set("holo", "alerts", false); Nock.Alerts:Test(); Core.Set("holo", "alerts", true)')
check(L('ErrCount()') == 0, "alerts paint the plain theme without errors")
check(L('H.AlertsOn() == true'), "holo alerts on by default")

# Every 3.14 tool can be switched off with /nock <word> off and back on.
for word, id in [("boat", "transport"), ("radar", "radar"), ("forecast", "forecast"), ("intel", "intel"), ("rarelog", "rarelog"),
                 ("hostiles", "hostiles"), ("swing", "swing"), ("boot", "boot"), ("report", "report"), ("holo", "holo")]:
    run('SlashCmdList.NOCK("%s off")' % word)
    off = L('Core.Enabled("%s")' % id)
    run('SlashCmdList.NOCK("%s on")' % word)
    check(off is False and L('Core.Enabled("%s")' % id), "/nock %s off | on" % word)

# Ticks run cleanly for a while (panels, radar, forecast).
run('COMBAT = true; function UnitAffectingCombat() return true end')
for _ in range(40):
    run('NOW = NOW + 0.25; Core._Tick(nil, 0.25)')
run('COMBAT = false; function UnitAffectingCombat() return false end')
check(L("ErrCount()") == 0, "no tool errors after ticking in combat")

print("\n%d failures" % len(fails))
sys.exit(1 if fails else 0)
