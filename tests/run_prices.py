#!/usr/bin/env python3
"""Nock 3.14.0: Auction House price memory, scan throttling, aging, Auctionator, and every display using it (Lua 5.1 via lupa)."""
import sys
sys.path.insert(0, __import__("os").path.dirname(__file__))
from goldpro_env import *

run(r'''
AuctionHouseFrame = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
AHM = { ready = true, all = {}, shown = 0, sent = {}, page = 3 }
C_AuctionHouse = {
  IsThrottledMessageSystemReady = function() return AHM.ready end,
  SendBrowseQuery = function(q) AHM.sent[#AHM.sent + 1] = "browse"; AHM.q = q; AHM.shown = 0 end,
  RequestMoreBrowseResults = function() AHM.sent[#AHM.sent + 1] = "more" end,
  GetBrowseResults = function() local t = {}; for i = 1, AHM.shown do t[i] = AHM.all[i] end; return t end,
  HasFullBrowseResults = function() return AHM.shown >= #AHM.all end,
}
function listing(rows) AHM.all = {}; for i, r in ipairs(rows) do AHM.all[i] = { itemKey = { itemID = r[1] }, minPrice = r[2], totalQuantity = 5 } end end
function deliver() AHM.shown = math.min(#AHM.all, AHM.shown + AHM.page); Core.Dispatch("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
function openAH() Core.Dispatch("AUCTION_HOUSE_SHOW") end
function closeAH() Core.Dispatch("AUCTION_HOUSE_CLOSED") end
function sent() return table.concat(AHM.sent, ",") end
function fresh() reset(); AHM.sent = {}; AHM.ready = true; AHM.shown = 0; P.scan = nil; P.ahOpen = false; P.lastOther = -100; RunTimers(10) end
''')

# ---- price memory: record, median, aging ---------------------------------------------------------------------------------
run('fresh(); P.Record(200, 100, 1000); r1 = P.DB().items[200]')
check(L('r1.min') == 100 and L('r1.med') == 100 and L('r1.t') == 1000 and L('r1.n') == 1, "a reading stores the min buyout, median and time")
run('P.Record(200, 300, 2000); r = P.DB().items[200]; p2 = P.Price(200)')
check(L('r.min') == 300 and L('r.med') == 200 and L('r.n') == 2, "two scans: latest low 300, median 200")
run('T = 2500; PRICE2 = P.Price(200)')
check(L('PRICE2') == 300, "under 3 scans Nock trusts the latest low (300)")
run('P.Record(200, 200, 3000); P.Record(200, 150, 4000); P.Record(200, 400, 5000); P.Record(200, 250, 6000); r = P.DB().items[200]')
check(L('r.n') == 5 and L('r.min') == 250 and L('r.med') == 250 and L('#r.h') == 5, "history capped at 5 scans; median of the last five (200,150,400,250,300 → 250)")
run('T = 6100; PR = P.Price(200)')
check(L('PR') == 250, "with 3+ scans the recent median is the price (250)")
run('P.Record(200, 50, 6000)')
check(L('P.DB().items[200].min') == 50 and L('#P.DB().items[200].h') == 5, "a second reading in the same scan only lowers the low")
run('fresh(); P.Record(200, 77, 5000); P.Record(200, 99, 5000 + 8 * 86400)')
check(L('#P.DB().items[200].h') == 1 and L('P.DB().items[200].min') == 99, "scan history older than 7 days is dropped")
run('fresh(); P.Record(200, 100, T); P.Record(201, 20, T); T = T + 3600; X1 = select(2, P.Price(200))')
check(L('X1') == "Nock scan, 1h ago", "label: Nock scan, 1h ago (%s)" % L('X1'))
run('T = T + 2 * 86400; X2 = select(2, P.Price(200))')
check(L('X2') == "Nock scan, 2d old", "label: 2d old (%s)" % L('X2'))
run('T = T + 6 * 86400; X3 = P.Price(200)')
check(L('X3') is None, "older than 7 days: not used")
run('GONE = P.Purge()')
check(L('GONE') == 2 and L('next(P.DB().items)') is None, "purge deletes aged prices")
run('fresh(); P.Record(200, 100, T); P.Record(201, 20, T - 8 * 86400)')
check(L('(P.Purge())') == 1 and L('P.DB().items[200] ~= nil') is True, "purge keeps fresh ones")
run('fresh(); P.Record(200, 100, T); P.Record(200, 0, T); P.Record(nil, 5, T); P.Record(201, -4, T)')
check(L('(P.Count())') == 1, "zero, negative and id-less readings are ignored")
run('fresh(); local g = GetRealmName; GetRealmName = function() return "Elsewhere" end; P.Record(200, 123, T); ELSE = P.DB().items[200] ~= nil; local k2 = P.Key(); GetRealmName = g; BACK = P.DB().items[200]; K1 = P.Key(); K2 = k2')
check(L('ELSE') is True and L('BACK') is None and L('K1') != L('K2'), "prices are kept per realm and faction (%s / %s)" % (L('K1'), L('K2')))
run('fresh(); local f = UnitFactionGroup; UnitFactionGroup = function() return "Horde" end; HK = P.Key(); UnitFactionGroup = f')
check(L('HK') == "Forever-Horde" and L('P.Key()') == "Forever-Alliance", "key = realm-faction")

# ---- Auctionator: the fresher of the two ---------------------------------------------------------------------------------------
def auc(price, age_days=None):
    run('Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function(_, l) return %s end%s } } }' % (price,
        (', GetAuctionAgeByItemID = function() return %s end' % age_days) if age_days is not None else ''))
run('fresh(); P.Record(200, 100, T - 5 * 3600)')
auc(900, 3)
check(L('(P.Price(200))') == 100 and L('(select(4, P.Price(200)))') == "Nock scan", "own scan 5h old beats Auctionator 3 days old")
auc(900, 0)
check(L('(P.Price(200))') == 900 and L('(select(4, P.Price(200)))') == "Auctionator", "Auctionator seen today beats a scan 5h old")
auc(900)
check(L('(P.Price(200))') == 100, "Auctionator without an age is treated as a day old: a 5h scan wins")
run('fresh(); P.Record(200, 100, T - 2 * 86400)')
auc(900)
check(L('(P.Price(200))') == 900, "…but a 2 day old scan loses to it")
run('fresh()')
auc(900)
check(L('(P.Price(200))') == 900 and L('(select(2, P.Price(200)))') == "Auctionator", "no scans: Auctionator alone")
run('Auctionator = nil')
check(L('(P.Price(200))') is None, "no scans, no Auctionator: no price")
run(r'''Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() error("boom") end, GetAuctionPriceByItemID = function() error("boom") end, GetAuctionAgeByItemID = function() error("boom") end } } }''')
check(L('(P.Price(200))') is None, "a broken Auctionator never raises")
run('Auctionator = nil')

# ---- every display uses the price memory ----------------------------------------------------------------------------------------
run('fresh(); P.Record(200, 60, T); P.Record(301, 20000, T); I = G.Info(200); V = G.Value(I, 20)')
check(L('V.ah') == 60 and L('V.best') == 1200 and L('V.ahSrc') == "Nock scan, just now", "Gold.Value reads the memory (no Auctionator)")
run('TIPS = G.TipLines(I, 20)')
check(L('TIPS[2][1]') == "Auction  60c each, 12s 0c for 20" and L('TIPS[2][2]') == "Nock scan, just now", "tooltip auction line names the source (%s)" % L('TIPS[2][2]'))
run('K = G.IsKeep(G.Info(301), G.Value(G.Info(301), 1))')
check(L('K') is True, "keep tag: a 3s cloak that sells for 2g at auction is now worth keeping")
run('setbags({ { 200, 20 }, { 301, 1 } }); B = G.BagValue(Core.ScanBags())')
check(L('B.vendor') == 600 and L('B.ah') == 1200 + 20000, "bag value: vendor 6s, auction %s" % L('B.ah'))
run('FIRED = {}; F_LOOT(301); ')
check(L('(G.DropWorth(G.Info(301), 1))') is True, "valuable drop alert counts the memory's price")
run(r'''G.Gone = nil; DI = G.DashInfo()''')
check(L('DI.bags.ah') == 21200, "dashboard bag value includes the memory")

# ---- the Scan button / panel ------------------------------------------------------------------------------------------------------
run('fresh(); setbags({ { 200, 20 }, { 202, 5 }, { 100, 3 }, { 600, 2 } })')
ok = L('(P.Start({}))')
check(ok is False and "Open the Auction House" in L('select(2, P.Start({}))'), "no Auction House open: nothing is sent")
run('openAH()')
check(L('P.panel ~= nil and P.panel.button.nockText._text') == "SCAN PRICES", "opening the AH adds the Scan prices button")
check(L('P.panel._points[1][1]') == "TOPLEFT" and L('P.panel._points[1][2] == AuctionHouseFrame') is True and L('P.panel._points[1][3]') == "BOTTOMLEFT", "the panel sits below the AH window, outside it (no overlap)")
run('WANT, LIST = P.Watch()')
check(L('WANT[200] and WANT[202]') and not L('WANT[100] or WANT[600]') and L('#LIST') == 2, "watch list: sellable bag items only (no greys or quest items)")

# ---- throttling (modern) ---------------------------------------------------------------------------------------------------------------
run('fresh(); openAH(); setbags({ { 200, 20 }, { 202, 5 } }); listing({ { 200, 60 }, { 202, 30 }, { 999, 5 }, { 200, 55 }, { 201, 9 }, { 202, 28 }, { 888, 4 } }); AHM.ready = false')
run('STARTED = P.Start({})')
check(L('STARTED') is True, "scan starts with the AH open")
run('RunTimers(0.5); RunTimers(0.5); RunTimers(0.5)')
check(L('sent()') == "", "IsThrottledMessageSystemReady() false: no query is sent (%s)" % L('sent()'))
run('AHM.ready = true; RunTimers(0.5)')
check(L('sent()') == "browse" and L('AHM.q.searchString') == "", "ready: one empty browse query goes out")
run('RunTimers(0.5); RunTimers(0.5); RunTimers(1)')
check(L('sent()') == "browse", "one request at a time: nothing more until the results arrive")
run('deliver(); RunTimers(0.2)')
check(L('sent()') == "browse,more", "page 1 arrived: ask for more")
run('AHM.ready = false; deliver(); RunTimers(1)')
check(L('sent()') == "browse,more", "not ready again: it waits before the next page")
run('AHM.ready = true; RunTimers(0.5); deliver(); RunTimers(0.5)')
check(L('P.scan') is None and L('sent()') == "browse,more,more", "last page: HasFullBrowseResults ends the scan")
check(L('P.DB().items[200].min') == 55 and L('P.DB().items[202].min') == 28, "stored the lowest buyout per item (two listings of 200: 60 and 55 → 55)")
check(L('P.DB().items[999]') is None and L('P.DB().items[201]') is None, "items you don't hold or track are not stored")
check("2 prices stored" in L('lines()'), "one summary line (%s)" % L('lines()'))
check(L('P.panel.status._text:match("last scan")') == "last scan", "panel shows the last scan (%s)" % L('P.panel.status._text'))

# Blizzard's own queries and the Sell tab
run('fresh(); openAH(); setbags({ { 200, 20 } }); listing({ { 200, 60 } }); P.NoteOther(); P.Start({}); RunTimers(1)')
check(L('sent()') == "", "Blizzard's own query was just sent: Nock leaves it alone for %ss" % L('P.OTHER_QUIET'))
run('RunTimers(1.5)')
check(L('sent()') == "browse", "…then goes")
run('fresh(); openAH(); setbags({ { 200, 20 } }); listing({ { 200, 60 } }); AuctionHouseFrameDisplayMode = { ItemSell = 3, CommoditiesSell = 4, Auctions = 5 }; AuctionHouseFrame.GetDisplayMode = function() return 3 end; P.Start({}); RunTimers(2)')
check(L('sent()') == "", "Sell tab open: no query")
run('AuctionHouseFrame.GetDisplayMode = function() return 1 end; RunTimers(1)')
check(L('sent()') == "browse", "back on Browse: scans")
run('P.sending = true; P.NoteOther(); P.sending = false')
check(L('P.lastOther') < L('Core.Now()') - 1, "Nock's own queries are not mistaken for Blizzard's")

# stop conditions
run('fresh(); openAH(); setbags({ { 200, 20 } }); listing({ { 200, 60 }, { 202, 3 }, { 201, 4 }, { 999, 4 } }); P.Start({}); RunTimers(1); deliver(); closeAH()')
check(L('P.scan') is None and L('P.DB().items[200].min') == 60 and "Auction House closed" in L('lines()'), "AH closed mid-scan: stops and keeps what it read")
run('fresh(); openAH(); setbags({ { 200, 20 } }); listing({ { 200, 60 } }); P.Start({}); RunTimers(1); RunTimers(30)')
check(L('P.scan') is None and "no answer" in L('lines()'), "no answer for %ss: gives up" % L('P.STALL'))
run('fresh(); openAH(); setbags({ { 200, 20 } }); listing({ { 200, 60 }, { 1, 1 }, { 2, 2 }, { 3, 3} }); P.Start({}); RunTimers(1); SlashCmdList.NOCK("scan stop")')
check(L('P.scan') is None and "Scan stopped" in L('lines()'), "/nock scan stop")
run('fresh(); openAH(); setbags({}); P.Start({}); R = select(2, P.Start({}))')
check("Nothing to look for" in L('R'), "empty bags: says so")
run('fresh(); openAH(); setbags({ { 200, 20 } }); listing({ { 200, 60 } }); P.Start({}); R = select(2, P.Start({}))')
check(L('R') == "A scan is already running.", "one scan at a time")
run('fresh(); openAH(); setbags({ { 200, 20 } }); listing({ { 200, 60 }, { 5, 5 }, { 6, 6 } }); Core.Set("prices", "all", true); P.Start({}); RunTimers(1); deliver(); RunTimers(1); deliver()')
check(L('P.DB().items[5] ~= nil and P.DB().items[6] ~= nil'), "scan all: keeps every item's price")
run('fresh()')

# ---- auto scan ------------------------------------------------------------------------------------------------------------------------------
run('fresh(); setbags({ { 200, 20 } }); listing({ { 200, 60 } }); Core.Set("prices", "auto", true); openAH(); RunTimers(1.6)')
check(L('P.scan ~= nil') and L('P.scan.auto') is True, "auto scan: starts by itself after the AH opens")
run('fresh(); setbags({ { 200, 20 } }); listing({ { 200, 60 } }); P.DB().lastScan = { t = T - 60 }; openAH(); RunTimers(2)')
check(L('P.scan') is None, "…but not when it scanned a minute ago")
run('fresh(); Core.Set("prices", "auto", false); setbags({ { 200, 20 } }); openAH(); RunTimers(2)')
check(L('P.scan') is None, "auto off: only the button starts a scan")
run('fresh(); Core.Set("prices", "button", false); P.panel:Hide(); openAH()')
check(L('P.panel._shown') is False, "Options > button off: the panel stays hidden")
run('Core.Set("prices", "button", true)')

# ---- legacy API (CanSendAuctionQuery) --------------------------------------------------------------------------------------------------------
run(r'''fresh(); C_AuctionHouse = nil
QUERIES = {}; CANQ = false; LISTING = {}
function CanSendAuctionQuery() return CANQ, false end
function QueryAuctionItems(name, minL, maxL, page, usable, q, getAll, exact) QUERIES[#QUERIES + 1] = { name = name, page = page, exact = exact } end
function GetNumAuctionItems() return #LISTING end
function GetAuctionItemInfo(_, i) local r = LISTING[i]; return r[1], "t", r[3], 1, true, 1, "", 1, 1, r[2], 0, "", "", "o", "o", 0, r[4] end
function lastq() return QUERIES[#QUERIES] and QUERIES[#QUERIES].name or "" end
openAH(); setbags({ { 200, 20 }, { 202, 5 } })
P.Start({})
RunTimers(1)''')
check(L('#QUERIES') == 0, "legacy: CanSendAuctionQuery() false → no query")
run('CANQ = true; RunTimers(0.5)')
check(L('#QUERIES') == 1 and L('QUERIES[1].exact') is True and L('QUERIES[1].page') == 0, "legacy: one exact-match query for the first item (%s)" % L('lastq()'))
run('RunTimers(1); RunTimers(1)')
check(L('#QUERIES') == 1, "legacy: the next item waits for the answer")
run('LISTING = { { "Light Leather", 1000, 10, 200 }, { "Light Leather", 360, 4, 200 }, { "Light Leather", 0, 5, 200 } }; Core.Dispatch("AUCTION_ITEM_LIST_UPDATE")')
run('CANQ = false; RunTimers(2)')
check(L('#QUERIES') == 1, "legacy: CanSendAuctionQuery false again → waits")
run('CANQ = true; RunTimers(0.1); RunTimers(1)')
check(L('#QUERIES') == 2 and L('QUERIES[2].name') != L('QUERIES[1].name'), "legacy: second item queried once allowed")
run('LISTING = {}; Core.Dispatch("AUCTION_ITEM_LIST_UPDATE"); RunTimers(1)')
check(L('P.scan') is None and L('P.DB().items[200].min') == 90 and L('P.DB().items[202]') is None, "legacy: unit buyout = 360/4 = 90 (zero-buyout bid-only listing ignored); no listing → no price")
check("have no listing" in L('lines()'), "says how many items had no listing (%s)" % L('lines()'))
run('C_AuctionHouse = nil; QueryAuctionItems = nil; CanSendAuctionQuery = nil; fresh(); openAH(); STARTED, MSG = P.Start({})')
check(L('STARTED') is False and "no Auction House query" in L('MSG'), "neither API present: says so, never errors")

# ---- slash -------------------------------------------------------------------------------------------------------------------------------
run('fresh(); P.Record(200, 60, T - 7200); CHAT_LOG = {}; SlashCmdList.NOCK("prices")')
check("Price memory for Forever-Alliance: 1 item" in L('lines()') and "Last scan" not in L('lines()') and "No scan yet" in L('lines()'), "/nock prices: stats (%s)" % L('lines()')[:140])
run('CHAT_LOG = {}; SlashCmdList.NOCK("scan")')
check("Open the Auction House first" in L('lines()'), "/nock scan with the AH closed explains")
run('CHAT_LOG = {}; SlashCmdList.NOCK("scan auto"); A1 = Core.Get("prices", "auto"); SlashCmdList.NOCK("scan auto")')
check(L('A1') is True and L('Core.Get("prices", "auto")') is False, "/nock scan auto toggles")
run('CHAT_LOG = {}; C_AuctionHouse = { IsThrottledMessageSystemReady = function() return true end, SendBrowseQuery = function() end, RequestMoreBrowseResults = function() end, GetBrowseResults = function() return {} end, HasFullBrowseResults = function() return false end }; setbags({ { 200, 1 } }); openAH(); SlashCmdList.NOCK("scan")')
check("Scanning the Auction House" in L('lines()') and L('P.scan ~= nil'), "/nock scan starts a scan when the AH is open")
run('P.Cancel("cancel"); CHAT_LOG = {}; Core.Set("prices", "on", false); SlashCmdList.NOCK("scan"); Core.Set("prices", "on", true)')
check("memory is off" in L('lines()'), "tool switched off: /nock scan says so")

finish("PRICES")
