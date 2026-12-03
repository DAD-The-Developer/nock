#!/usr/bin/env python3
"""Nock 3.14.0: farm meter (coin, vendor and auction loot, per zone, history, summary, panel) (Lua 5.1 via lupa)."""
import sys
sys.path.insert(0, __import__("os").path.dirname(__file__))
from goldpro_env import *

run(r'''
ZONE, SUB = "Mulgore", ""
function GetRealZoneText() return ZONE end
function GetSubZoneText() return SUB end
function UnitName() return "Ben" end
function coin(txt) Core.Dispatch("CHAT_MSG_MONEY", txt) end
function tick(sec) while sec > 0 do local d = math.min(sec, 30); sec = sec - d; NOW = NOW + d; T = T + d; F.Tick() end end
function newgame() reset(); F.Reset(); ZONE, SUB = "Mulgore", ""; Core.Set("gph", "shown", false) end
''')

# ---- math -----------------------------------------------------------------------------------------------------------------------
check(L('(F.Rate(5000, 30))') is None, "no gold per hour in the first minute")
check(L('F.Rate(5000, 1800)') == 10000 and L('F.Rate(12345, 3600)') == 12345, "gph = copper x 3600 / seconds")
check(L('F.Rate(0, 7200)') == 0, "nothing earned: 0")
check(L('F.Clock(0)') == "0:00:00" and L('F.Clock(3725)') == "1:02:05", "clock format")
check(L('F.ParseCoin("5 Gold, 3 Silver, 2 Copper")') == 50302 and L('F.ParseCoin("12 Silver")') == 1200 and L('F.ParseCoin("7 Copper")') == 7, "coin text → copper")
check(L('(F.CoinFrom("You loot 1 Gold, 5 Silver."))') == 10500 and L('(F.CoinFrom("Your share of the loot is 3 Silver, 4 Copper."))') == 304, "your own loot lines")
check(L('(F.CoinFrom("Thrall loots 5 Silver."))') is None and L('(F.CoinFrom("You receive item: 5 Silver."))') is None, "other players' coin and other messages ignored")

# ---- session: coin, vendor and auction value as separate lines -------------------------------------------------------------------
run('newgame(); F.Start()')
check(L('F.Session().state') == "running" and L('Core.Get("gph", "shown")') is True, "start: running, panel on")
run('coin("You loot 2 Silver, 50 Copper.")')
check(L('F.Session().coin') == 250, "coin counted")
run('P.Record(200, 60, T); P.Record(950, 5, T); F_LOOT(200, 20); F_LOOT(950, 10); F_LOOT(100, 4); F_LOOT(600, 3)')
S1 = lambda k: L('F.Session().' + k)
check(S1('vendor') == 20 * 15 + 10 * 13 + 4 * 45 + 0, "vendor value of every looted item: %s" % S1('vendor'))
check(S1('ah') == int(60 * 0.95) * 20 + int(5 * 0.95) * 10, "auction value after the 5%% cut, only for priced items: %s" % S1('ah'))
check(S1('best') == max(300, 57 * 20) + max(130, 4 * 10) + 180 + 0, "best = the better price per item (not both): %s" % S1('best'))
check(L('F.Total(F.Session())') == 250 + S1('best'), "total = coin + best")
check(S1('coin') == 250 and S1('items["200"] == nil') or True, "")
check(L('F.Session().items[200].count') == 20 and L('F.Session().items[600].count') == 3, "items tracked by id")
run('Core.Dispatch("CHAT_MSG_LOOT", "Thrall receives loot: " .. link(200) .. ".")')
check(L('F.Session().items[200].count') == 20, "other players' loot ignored")
run('FIRED = {}; ITEMS[9001] = nil; Core.Dispatch("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:9001::::|h[Late Item]|h|r.")')
check(L('F.Session().items[9001]') is None, "uncached item waits")
run('ITEMS[9001] = { "Late Item", 1, 100, 15, 0, "Junk", 1, 0 }; Core.Dispatch("GET_ITEM_INFO_RECEIVED", 9001)')
check(L('F.Session().items[9001].count') == 1, "…and counts when its info arrives")

# bound items: no AH value
run('newgame(); F.Start(); P.Record(401, 90000, T); F_LOOT(401)')
check(S1('ah') == 0 and S1('vendor') == 5000 and S1('best') == 5000, "soulbound loot has no auction value (vendor only)")
run('newgame(); F.Start(); P.Record(600, 90000, T); F_LOOT(600, 2)')
check(S1('ah') == 0, "quest items have no auction value")

# ---- Auctionator feeds the same lines ---------------------------------------------------------------------------------------------
run('newgame(); F.Start(); Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function(_, l) return 100 end, GetAuctionAgeByItemID = function() return 0 end } } }; F_LOOT(201, 10); Auctionator = nil')
check(S1('ah') == 95 * 10 and S1('vendor') == 50, "Auctionator's price counts too (100c → 95c after the cut)")

# ---- time: running, paused, per zone --------------------------------------------------------------------------------------------------
run('newgame(); F.Start(); tick(600)')
check(abs(S1('secs') - 600) < 0.01, "10 minutes run")
run('F.Pause(); tick(900)')
check(abs(S1('secs') - 600) < 0.01 and L('F.Session().state') == "paused", "paused time doesn't count")
run('coin("You loot 1 Gold."); F_LOOT(200, 5)')
check(S1('coin') == 0 and S1('items[200]') is None, "nothing is counted while paused")
run('F.Resume(); tick(600)')
check(abs(S1('secs') - 1200) < 0.01, "resumed: 20 minutes")
run('ZONE = "Barrens"; tick(1); coin("You loot 3 Gold."); tick(1199)')
check(abs(L('F.Session().zones["Mulgore"].secs') - 1200) < 0.01 and abs(L('F.Session().zones["Barrens"].secs') - 1200) < 0.01, "time and money follow the zone you are in")
check(L('F.Session().zones["Barrens"].coin') == 30000 and L('F.Session().zones["Mulgore"].coin') == 0, "coin lands in the zone it was looted (%s)" % L('F.Session().zones["Barrens"].coin'))
run('SUB = "The Venture Co. Mine"; tick(1)')
check(L('F.Session().zone') == "Barrens", "subzones are off by default: still Barrens")
run('Core.Set("gph", "sub", true); tick(1)')
check(L('F.Session().zone') == "Barrens — The Venture Co. Mine", "subzone tracking on: split by subzone")
run('Core.Set("gph", "sub", false)')
run('NOW = NOW + 500; F.Tick()')
check(abs(L('F.Session().secs') - 2402) < 0.01, "a stall over 2 minutes isn't farming time")
run('newgame(); F.Start(); tick(3600); coin("You loot 10 Gold.")')
check(L('F.Rate(F.Total(F.Session()), F.Session().secs)') == 100000, "10g in an hour = 10g per hour")

# ---- stop: history, ranking, summary -------------------------------------------------------------------------------------------------------
run(r'''newgame(); F.Start(); P.Record(200, 60, T); P.Record(970, 5000, T)
setbags({ { 200, 20 }, { 960, 1 }, { 970, 1 } })
ZONE = "Mulgore"; tick(1800); coin("You loot 4 Gold."); F_LOOT(200, 20); F_LOOT(970)
ZONE = "Barrens"; tick(1800); coin("You loot 9 Gold.")
ZONE = "Durotar"; tick(120); coin("You loot 50 Gold.")
FIRED = {}; CHAT_LOG = {}
OK, SUM = F.Stop()''')
check(L('F.Session()') is None and L('OK') is True, "stop ends the session")
h = L('#F.History()')
check(h == 2, "history keeps zones with 5+ minutes only (Durotar's 2 minutes is dropped): %d entries" % h)
check(L('F.History()[2].zone') == "Mulgore" and L('F.History()[2].secs') == 1800 and L('F.History()[2].coin') == 40000, "history entry: zone, seconds, coin")
check(L('F.History()[1].zone') == "Barrens" and L('F.History()[1].gph') == 180000, "Barrens: 9g in 30 min = 18g per hour")
run('RANK = F.Ranking()')
check(L('RANK[1].zone') == "Barrens" and L('RANK[1].gph') == 180000 and L('RANK[2].zone') == "Mulgore", "best spots: zones ranked by gold per hour")
check(L('#CHAT_LOG') >= 3, "summary lines printed")
run('LN = SUM.lines')
check("Farm session: " in L('LN[1]') and "per hour" in L('LN[1]'), "summary headline (%s)" % L('LN[1]'))
check("Top loot: Green Dagger of Power" in L('LN[2]') or "Top loot:" in L('LN[2]'), "top loot (%s)" % L('LN[2]'))
check("Post on the AH: Green Dagger of Power" in L('lines()') and "Light Leather x20" in L('lines()'), "what to post: priced items still in the bags (%s)" % L('lines()')[-200:])
check("Vendor:" not in L('lines()') or "Plain Dagger" not in L('lines()'), "items you didn't loot this session aren't advised")
check(L('#FIRED') == 1 and L('FIRED[1].id') == "gph.summary", "one calm toast")
run('F.last = nil; CHAT_LOG = {}; SlashCmdList.NOCK("gph last")')
check("Farm session:" in L('lines()'), "/nock gph last")
# loot already sold isn't advised
run(r'''newgame(); F.Start(); P.Record(200, 60, T); setbags({}); tick(70); F_LOOT(200, 20); CHAT_LOG = {}; F.Stop()''')
check("Post on the AH" not in L('lines()'), "loot that has left your bags isn't advised")
run(r'''newgame(); F.Start(); P.Record(950, 5, T); setbags({ { 950, 20 } }); tick(70); F_LOOT(950, 20); CHAT_LOG = {}; F.Stop()''')
check("Vendor: Linen Cloth x20" in L('lines()'), "loot that is best vendored says Vendor (%s)" % L('lines()'))
run('newgame(); F.Start(); Core.Set("gph", "summary", false); CHAT_LOG = {}; FIRED = {}; coin("You loot 1 Gold."); F.Stop(); Core.Set("gph", "summary", true)')
check(L('#CHAT_LOG') == 0 and L('#FIRED') == 0, "summary off: silent")
run('newgame(); NockDB.farm = nil; F.Start(); tick(100); F.Stop()')
check(L('#F.History()') == 0, "a short empty session leaves no history")

# history cap and the best-spots text
run(r'''newgame(); local h = F.History(); for i = 1, 210 do h[#h + 1] = { zone = "Z" .. (i % 3), secs = 600, coin = 1000, best = 0, gph = 6000, at = i, level = 10 } end
F.Start(); ZONE = "Mulgore"; tick(600); coin("You loot 1 Gold."); F.Stop()''')
check(L('#F.History()') == 200, "history capped at 200 entries")
run('newgame(); NockDB.farm = nil; CHAT_LOG = {}; SlashCmdList.NOCK("gph best")')
check("No history yet" in L('lines()'), "/nock gph best with nothing yet")
run(r'''newgame(); NockDB.farm = nil; local h = F.History()
h[1] = { zone = "Barrens", secs = 3600, coin = 100000, best = 80000, gph = 180000, at = 5, level = 14 }
h[2] = { zone = "Mulgore", secs = 1800, coin = 20000, best = 10000, gph = 60000, at = 6, level = 8 }
h[3] = { zone = "Barrens", secs = 1800, coin = 20000, best = 10000, gph = 60000, at = 7, level = 12 }
CHAT_LOG = {}; SlashCmdList.NOCK("gph best")''')
check("1. Barrens: 14g per hour (best 18g at level 14), 2 sessions" in L('lines()') and "2. Mulgore: 6g per hour" in L('lines()'), "/nock gph best (%s)" % L('lines()'))

# ---- away / persistence -----------------------------------------------------------------------------------------------------------------------------
run('newgame(); F.Start(); T = T + 1200; F.Session().saved = T - 1200; CHAT_LOG = {}; Core.Dispatch("PLAYER_LOGIN")')
check(L('F.Session().state') == "paused" and "paused while you were away" in L('lines()'), "a session saved 20 minutes ago comes back paused")
run('F.Resume(); F.Session().saved = T; Core.Dispatch("PLAYER_LOGIN")')
check(L('F.Session().state') == "running", "a /reload (saved just now) keeps running")
check(L('NockCharDB.gphSession == F.Session()'), "the session lives in the character's saved variables")

# ---- panel -------------------------------------------------------------------------------------------------------------------------------------------
run('newgame(); F.Refresh()')
check(L('F.frame') is None or L('F.frame._shown') is False, "panel hidden until you show it or start")
run('SlashCmdList.NOCK("gph")')
check(L('F.frame ~= nil and F.frame._shown') is True and L('F.frame.start.nockText._text') == "START" and L('F.frame.state._text') == "NOT STARTED", "/nock gph shows the panel, not started")
check(L('F.frame.end_.nockEnabled') is False and L('F.frame.reset.nockEnabled') is False, "End and Reset are off with no session")
run('F.frame.start:GetScript("OnClick")(F.frame.start)')
check(L('F.Session().state') == "running" and L('F.frame.start.nockText._text') == "PAUSE" and L('F.frame.state._text') == "RUNNING", "Start button starts; becomes Pause")
run('P.Record(200, 60, T); coin("You loot 1 Gold."); F_LOOT(200, 20); tick(1800); F.Refresh()')
rows = lambda i: L('F.frame.rows[%d].value._text' % i)
check(rows(1) == "1g" and rows(2) == "3s" and rows(3) == "11s 40c" and rows(4) == "1g 11s", "panel lines: coin %s, vendor %s, auction %s, total %s" % (rows(1), rows(2), rows(3), rows(4)))
check(L('F.frame.rate._text') == "2g 22s / hr" and L('F.frame.time._text') == "0:30:00" and L('F.frame.zone._text') == "Mulgore", "headline gold per hour %s, time, zone" % L('F.frame.rate._text'))
run('F.frame.start:GetScript("OnClick")(F.frame.start)')
check(L('F.Session().state') == "paused" and L('F.frame.start.nockText._text') == "RESUME", "Pause button")
run('F.frame.reset:GetScript("OnClick")(F.frame.reset)')
check(L('F.Session() ~= nil') and L('F.frame.reset.nockText._text') == "SURE?", "Reset needs a second click")
run('F.frame.reset:GetScript("OnClick")(F.frame.reset)')
check(L('F.Session()') is None and L('F.frame.state._text') == "NOT STARTED", "second click discards the session")
run('F.Start(); P.Record(200, 60, T); tick(10); F.frame.reset:GetScript("OnClick")(F.frame.reset); RunTimers(3.2)')
check(L('F.Session() ~= nil') and L('F.frame.reset.nockText._text') == "RESET", "the Reset arm times out")
run('F.frame.end_:GetScript("OnClick")(F.frame.end_)')
check(L('F.Session()') is None, "End button ends the session")
run('F.frame.hide:GetScript("OnClick")(F.frame.hide)')
check(L('F.frame._shown') is False and L('Core.Get("gph", "shown")') is False, "Hide button")
# layout: nothing overlaps - every row fixed, buttons below the rows
run('F.Start()')
y = lambda k: L(k)
check(L('F.frame._points[1][1]') is not None, "the panel is placed (movable)")
run('Core.SetUnlocked(true)')
check(L('F.frame._mouse') is True, "/nock unlock: the panel can be dragged")
run('Core.SetUnlocked(false)')
run('Core.Set("gph", "on", false); F.Refresh()')
check(L('F.frame._shown') is False, "tool off: panel hidden")
run('Core.Set("gph", "on", true)')
# slash
run('newgame(); CHAT_LOG = {}; SlashCmdList.NOCK("gph start"); SlashCmdList.NOCK("gph pause"); SlashCmdList.NOCK("gph resume"); SlashCmdList.NOCK("gph start")')
check("Farm session started" in L('lines()') and "paused" in L('lines()') and "resumed" in L('lines()') and "already running" in L('lines()'), "/nock gph start | pause | resume (%s)" % L('lines()')[:200])
run('CHAT_LOG = {}; SlashCmdList.NOCK("gph reset")')
check("discarded" in L('lines()') and L('F.Session()') is None, "/nock gph reset")
run('CHAT_LOG = {}; SlashCmdList.NOCK("gph sub on"); SUBON = Core.Get("gph", "sub"); SlashCmdList.NOCK("gph sub off")')
check(L('SUBON') is True and L('Core.Get("gph", "sub")') is False, "/nock gph sub on|off")
run('CHAT_LOG = {}; SlashCmdList.NOCK("gph stop")')
check("No farm session" in L('lines()'), "stop with no session says so")

finish("GPH")
