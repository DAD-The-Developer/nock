#!/usr/bin/env python3
"""Nock 3.14.0: sell advisor (AH / Vendor / Keep), the one-click Vendor-marked button and its safety rules (Lua 5.1 via lupa)."""
import sys
sys.path.insert(0, __import__("os").path.dirname(__file__))
from goldpro_env import *

run(r'''
function row(id, count, extra)
  local info = G.Info(id)
  local r = { id = id, count = count or 1, quality = info.quality, classID = info.classID, price = info.price, link = info.link, name = info.name,
    noValue = info.price == 0, bound = info.bind == 1 }
  for k, v in pairs(extra or {}) do r[k] = v end
  return r
end
function verdict(id, count, extra) local v, why, d = S.Verdict(row(id, count, extra)); VWHY, VD = why, d; return v end
function price(id, p, age) P.Record(id, p, T - (age or 0)) end
''')

# ---- AH vs vendor math --------------------------------------------------------------------------------------------------
run('reset(); NET, DEP = S.NetAH(60, 20, 15)')
check(L('NET') == 1095 and L('DEP') == 45, "net = 20 x 60c less the 5%% cut and a 15%% deposit estimate: 12s 0c → %s (deposit %s)" % (L('NET'), L('DEP')))
check(L('S.Margin(300)') == 50 and L('S.Margin(10000)') == 1500, "margin: 15% of the vendor value, never under 50c")
run('reset(); price(200, 60)')
check(L('verdict(200, 20)') == "AH" and L('VD.net') == 1095 and L('VD.vendor') == 300, "Light Leather x20: 60c at the AH beats 3s at the vendor → AH")
run('reset(); price(200, 17)')
check(L('verdict(200, 20)') == "Vendor", "…at 17c the auction doesn't beat the vendor by the margin → Vendor")
run('reset(); price(200, 18)')
check(L('verdict(200, 20)') == "Vendor", "…18c: net 307-45=262 < 300+50 → Vendor")
run('reset(); price(200, 40)')
check(L('verdict(200, 20)') == "AH", "…40c: net 760-45=715 ≥ 350 → AH")
run('reset(); price(200, 20)')
check(L('verdict(200, 20)') == "Vendor", "…20c: net 335 is under 3s + the 50c margin → Vendor")
run('reset(); price(200, 21)')
check(L('verdict(200, 20)') == "AH", "…21c: net 354 clears 3s + 50c → AH")
run('reset(); price(300, 16000)')
check(L('verdict(300, 1)') == "Vendor" and L('VD.net') == 13400, "Heavy Bracers: auction 13400 vs vendor 12000 is under the 15% margin (1800) → Vendor")
run('Core.Set("sell", "margin", 5)')
check(L('verdict(300, 1)') == "AH", "…with the margin at 5% it's AH")
run('Core.Set("sell", "margin", 15)')
run('reset()')
check(L('verdict(200, 20)') == "Keep" and L('VWHY') == "no auction price yet", "trade goods with no price: Keep, never vendored blind")
run('reset(); price(200, 500, 4 * 86400)')
check(L('verdict(200, 20)') == "Keep", "a 4 day old price is too old for the advisor")
run('reset(); price(200, 500, 2 * 86400)')
check(L('verdict(200, 20)') == "AH", "…2 days is fine")
run('reset(); price(950, 5)')
check(L('verdict(950, 20)') == "Vendor" and L('VD.ah') == 5, "Linen Cloth: priced but not worth posting → Vendor (a price that says so)")
run('reset()')
check(L('verdict(100, 5)') == "Vendor" and L('VWHY') == "junk", "grey: Vendor (junk)")
check(L('verdict(600, 3)') == "Keep" and L('VWHY') == "quest item", "quest item: Keep")
check(L('verdict(800, 200)') == "Keep" and L('VWHY') == "ammo", "ammo: Keep")
check(L('verdict(980, 1)') == "Keep", "bag: Keep")
check(L('verdict(900, 20)') == "Keep", "food and drink: Keep")
check(L('verdict(401, 1)') == "Keep" and L('VWHY') == "soulbound, above green", "soulbound blue gear: Keep")
check(L('verdict(402, 1)') == "Keep", "soulbound green gear with no price: Keep (needs a price)")
check(L('verdict(960, 1)') == "Vendor", "plain white gear, no price: Vendor")
check(L('verdict(970, 1)') == "Keep" and L('VWHY') == "no auction price yet", "unbound green gear, no price: Keep")
run('price(970, 5000)')
check(L('verdict(970, 1)') == "AH", "…priced at 50s: AH")
run('price(401, 90000)')
check(L('verdict(401, 1)') == "Keep", "soulbound gear can't be auctioned: the price is ignored, still Keep")
run('price(301, 5)')
check(L('verdict(301, 1)') == "Vendor", "cloak: Vendor")
run('reset(); price(500, 4000)')
check(L('verdict(500, 1)') == "AH", "recipe with an auction price: AH")
run('reset()')
check(L('verdict(500, 1)') == "Keep", "recipe without one: Keep")
run('reset(); price(600, 90000)')
check(L('verdict(600, 3)') == "Keep", "quest item never posted")

# ---- marks win ------------------------------------------------------------------------------------------------------------------------
run('reset(); price(200, 500); S.Mark(200, "Keep")')
check(L('verdict(200, 20)') == "Keep" and L('VWHY') == "marked by you", "marked Keep wins over a great auction price")
run('S.Mark(200, "Vendor")')
check(L('verdict(200, 20)') == "Vendor" and L('VD.marked') is True, "marked Vendor wins")
run('S.Mark(401, "Vendor")')
check(L('verdict(401, 1)') == "Vendor", "a soulbound blue marked Vendor by you is Vendor")
run('S.Mark(401, "AH")')
check(L('verdict(401, 1)') == "AH", "marked AH")

# ---- CanSell: the button's own guard, independent of the verdict ------------------------------------------------------------------------
run('reset()')
check(L('S.CanSell(row(600, 3), "Vendor", false)') is False, "quest item forced to Vendor: never sold")
check(L('S.CanSell(row(401, 1), "Vendor", false)') is False, "soulbound blue forced to Vendor: never sold")
check(L('S.CanSell(row(401, 1), "Vendor", true)') is True, "…unless you marked it")
check(L('S.CanSell(row(402, 1), "Vendor", false)') is True, "soulbound green may go (not above green)")
check(L('S.CanSell(row(200, 20), "Keep", false)') is False and L('S.CanSell(row(200, 20), "AH", false)') is False, "Keep and AH are never sold")
check(L('S.CanSell(row(800, 200), "Vendor", false)') is False, "ammo forced to Vendor: never sold")
check(L('S.CanSell(row(200, 20, { locked = true }), "Vendor", true)') is False, "locked slots never")
check(L('S.CanSell(row(600, 3, { price = 0, noValue = true }), "Vendor", true)') is False, "no vendor price: can't sell")

# ---- bags, the list, the merchant button ----------------------------------------------------------------------------------------------------
run(r'''reset(); price(200, 60); price(950, 5)
setbags({ { 100, 5 }, { 200, 20 }, { 950, 20 }, { 960, 1 }, { 600, 3 }, { 401, 1 }, { 402, 1 }, { 970, 1 }, { 800, 200 } })
ROWS = S.Scan()
LIST, TOTAL = S.VendorList(ROWS)
NAMES = {}; for _, r in ipairs(LIST) do NAMES[#NAMES + 1] = r.id end''')
check(L('table.concat(NAMES, ",")') == "100,950,960", "Vendor list: grey, linen, plain dagger — not the AH leather, quest, soulbound blue or green, green dagger or ammo (%s)" % L('table.concat(NAMES, ",")'))
check(L('TOTAL') == 5 * 45 + 20 * 13 + 400, "total = %s" % L('TOTAL'))
run('Core.Dispatch("MERCHANT_SHOW"); RunTimers(2)')
check(L('#USED') == 0, "opening a merchant sells nothing by itself")
run('MerchantFrame = MerchantFrame or CreateFrame("Frame", "MerchantFrame", UIParent); S.panel = nil; Core.Dispatch("MERCHANT_SHOW")')
check(L('S.panel ~= nil') and L('S.panel.button.nockText._text') == "SELL VENDOR-MARKED", "a Sell Vendor-marked button under the merchant window")
check("3 items marked Vendor" in L('S.panel.text._text'), "panel text: %s" % L('S.panel.text._text'))
check(L('S.panel._points[1][1]') == "TOPLEFT" and L('S.panel._points[1][3]') == "BOTTOMLEFT", "panel sits under the merchant window, not over it")
run('OKS, MSG = S.SellMarked(); RunTimers(1); RunTimers(1)')
check(L('table.concat(USED, ",")') == "100,950,960", "one click sells exactly the Vendor list (%s)" % L('table.concat(USED, ",")'))
check("Sold 3 items" in L('lines()'), "one summary line (%s)" % L('lines()'))
check(L('BAGS[2][1]') == 200 and L('BAGS[5][1]') == 600 and L('BAGS[6][1]') == 401 and L('BAGS[9][1]') == 800, "AH leather, quest item, soulbound blue and ammo are still in the bags")
run('Core.Dispatch("MERCHANT_CLOSED")')
check(L('(S.SellMarked())') is False, "no merchant open: the button does nothing")

# bags shift while selling
run(r'''reset(); price(950, 5)
setbags({ { 950, 20 }, { 960, 1 }, { 100, 2 } })
USED = {}; Core.Dispatch("MERCHANT_SHOW")
S.BATCH = 1
S.SellMarked()
BAGS[2] = { 401, 1 }   -- a soulbound blue moves into the next slot while the batch waits
RunTimers(1); RunTimers(1); RunTimers(1)
S.BATCH = 8''')
check(L('table.concat(USED, ",")') == "950,100" and L('BAGS[2][1]') == 401, "a slot that changed to a protected item mid-sale is skipped (%s)" % L('table.concat(USED, ",")'))
run('Core.Dispatch("MERCHANT_CLOSED")')
run(r'''reset(); setbags({ { 600, 3 }, { 401, 1 } }); Core.Dispatch("MERCHANT_SHOW")
S.Refresh()''')
check(L('S.panel.text._text') == "Nothing marked Vendor" and L('S.panel.button.nockEnabled') is False, "nothing to sell: says so and the button is off")
run('Core.Dispatch("MERCHANT_CLOSED")')
run('reset(); Core.Set("sell", "button", false); S.panel:Hide(); setbags({ { 950, 1 } }); Core.Dispatch("MERCHANT_SHOW")')
check(L('S.panel._shown') is False, "Options: button off → hidden")
run('Core.Set("sell", "button", true); Core.Dispatch("MERCHANT_CLOSED")')

# ---- the junk seller is untouched (greys only) and the button never fights it ---------------------------------------------------------------------
run(r'''reset(); Core.Set("vendor", "sell", true); setbags({ { 100, 5 }, { 960, 1 }, { 401, 1 } })
function IsShiftKeyDown() return false end; function CanMerchantRepair() return false end
USED = {}; Core.Dispatch("MERCHANT_SHOW"); RunTimers(2); Core.Dispatch("MERCHANT_CLOSED")
Core.Set("vendor", "sell", false)''')
check(L('table.concat(USED, ",")') == "100", "the existing junk seller still sells greys only")

# ---- tooltip line and bag tags ---------------------------------------------------------------------------------------------------------------------
run(r'''reset(); price(200, 60); setbags({ { 200, 20 }, { 960, 1 }, { 401, 1 }, { 100, 1 }, { 301, 1 }, { 202, 5 } })
TT = { added = {} }
function TT:AddLine(t) self.added[#self.added + 1] = t end
function TT:AddDoubleLine(a, b) self.added[#self.added + 1] = a .. " | " .. b end
function TT:Show() end
S.OnBagTip(TT, 0, 1)''')
check(L('TT.added[1]') == "Sell: post on the Auction House | 10s 95c after cut (vendor 3s)", "tooltip: AH line with the numbers (%s)" % L('TT.added[1]'))
run('TT.added = {}; S.OnBagTip(TT, 0, 2)')
check(L('TT.added[1]') == "Sell: vendor | vendor price", "tooltip: vendor line (%s)" % L('TT.added[1]'))
run('TT.added = {}; S.OnBagTip(TT, 0, 3)')
check(L('#TT.added') == 0, "tooltip: no second Keep line where the 3.13 tag already says Keep — worth selling")
run('TT.added = {}; S.OnBagTip(TT, 0, 6)')
check("Keep | no auction price yet" == L('TT.added[1]'), "tooltip: Keep with the reason (%s)" % L('TT.added[1]'))
run('TT.added = {}; S.OnBagTip(TT, 0, 4)')
check(L('#TT.added') == 0, "greys: no extra line (the junk line says it)")
run('TT.added = {}; Core.Set("sell", "tip", false); S.OnBagTip(TT, 0, 1); Core.Set("sell", "tip", true)')
check(L('#TT.added') == 0, "Options: tooltip line off")
run('TT.added = {}; S.OnBagTip(TT, 0, 5)')
check(L('TT.added[1]') == "Sell: vendor | vendor price", "cloak: vendor")
# tags on the default bag frames
run(r'''function bagbtn(bag, slot) local b = CreateFrame("Button", nil, UIParent); b.GetBagID = function() return bag end; b.GetID = function() return slot end; return b end
B1, B2, B3, B4 = bagbtn(0, 1), bagbtn(0, 2), bagbtn(0, 3), bagbtn(0, 4)
ContainerFrame1 = CreateFrame("Frame", nil, UIParent)
ContainerFrame1:Show()
ContainerFrame1.Items = { B1, B2, B3, B4 }
S.PaintTags()''')
tag = lambda b: L('%s.nockSellTag and %s.nockSellTag._shown and %s.nockSellTag._text or ""' % (b, b, b))
check(tag('B1') == "AH" and tag('B2') == "V", "tags: AH on the leather, V on the dagger (%s %s)" % (tag('B1'), tag('B2')))
check(tag('B3') == "" , "…no K on a soulbound blue (only Keep that you marked or that is worth a lot gets one)")
check(tag('B4') == "V", "grey junk shows V")
run('S.Mark(401, "Keep"); S.PaintTags()')
check(tag('B3') == "K", "marked Keep: K")
run('Core.Set("sell", "tags", false); S.PaintTags()')
check(tag('B1') == "", "Options: tags off hides them")
run('Core.Set("sell", "tags", true)')
check(L('B1.nockSellTag._points[1][1]') == "TOPRIGHT", "tag sits top-right, clear of the count (bottom-right) and the junk coin (top-left)")
check(L('B1.nockSellHolder ~= nil') is True, "the tag lives on a raised child frame, above the slot's IconBorder")
check(L('B1.nockSellHolder:GetFrameLevel()') > L('B1:GetFrameLevel()'), "the holder is above the bag button (holder %s, button %s)" % (L('B1.nockSellHolder:GetFrameLevel()'), L('B1:GetFrameLevel()')))

# before the first scan: tradeable unpriced items show "?", vendor-only items show V
run(r'''
reset(); setbags({ { 200, 20 }, { 960, 1 }, { 100, 1 }, { 600, 3 } })
B1, B2, B3, B4 = bagbtn(0, 1), bagbtn(0, 2), bagbtn(0, 3), bagbtn(0, 4)
ContainerFrame1 = CreateFrame("Frame", "ContainerFrame1", UIParent)
ContainerFrame1:Show()
ContainerFrame1.Items = { B1, B2, B3, B4 }
S.PaintTags()
''')
check(tag('B1') == "?" and tag('B2') == "V" and tag('B3') == "V" and tag('B4') == "", "no AH data: ? on unpriced leather, V on the white dagger and grey, none on the quest item (%s %s %s %s)" % (tag('B1'), tag('B2'), tag('B3'), tag('B4')))

# Classic-style named buttons with no GetBagID: bag = parent:GetID(), slot = btn:GetID()
run(r'''
reset(); price(200, 60); setbags({ { 200, 20 }, { 960, 1 } })
ContainerFrame1, ContainerFrameCombinedBags = nil, nil
local f = CreateFrame("Frame", "ContainerFrame2", UIParent)
f._id = 0
f:Show()
CF2B1 = CreateFrame("Button", "ContainerFrame2Item1", f)
CF2B2 = CreateFrame("Button", "ContainerFrame2Item2", f)
CF2B1._id, CF2B2._id = 1, 2
CF2B1._parent, CF2B2._parent = f, f
CF2B1.GetBagID, CF2B2.GetBagID = nil, nil
S.PaintTags()
''')
tag2 = lambda b: L('%s.nockSellTag and %s.nockSellTag._shown and %s.nockSellTag._text or ""' % (b, b, b))
check(L('#S.BagButtons()') == 2, "named ContainerFrameNItemM buttons are found without GetBagID or .Items (%s)" % L('#S.BagButtons()'))
check(tag2('CF2B1') == "AH" and tag2('CF2B2') == "V", "those named buttons get tags from parent:GetID() + btn:GetID() (%s %s)" % (tag2('CF2B1'), tag2('CF2B2')))

# ContainerFrame_Update hook paints immediately (not only after the 0.3s timer)
run(r'''
function hooksecurefunc(a, b, c)
  if type(a) == "string" then
    local orig = _G[a] or function() end
    _G[a] = function(...) orig(...); b(...) end
  else
    local orig = a[b] or function() end
    a[b] = function(self, ...) orig(self, ...); c(self, ...) end
  end
end
function ContainerFrame_Update(frame) end
S.HookBags()
CF2B1.nockSellTag = nil
ContainerFrame_Update(ContainerFrame2)
''')
check(tag2('CF2B1') == "AH", "hooking ContainerFrame_Update paints tags right away (%s)" % tag2('CF2B1'))

# /nock sell debug
run(r'''
reset(); setbags({ { 200, 20 }, { 960, 1 }, { 100, 1 }, { 600, 3 } })
ContainerFrame1 = CreateFrame("Frame", "ContainerFrame1", UIParent)
ContainerFrame1:Show()
D1, D2, D3, D4 = bagbtn(0, 1), bagbtn(0, 2), bagbtn(0, 3), bagbtn(0, 4)
ContainerFrame1.Items = { D1, D2, D3, D4 }
CHAT_LOG = {}; SlashCmdList.NOCK("sell debug")
''')
check("bag buttons found" in L('lines()') and "tags painted" in L('lines()') and "Bag verdicts:" in L('lines()'), "/nock sell debug prints counts (%s)" % L('lines()'))
check(L('lines()').find("First button:") < L('lines()').find("bag buttons found"), "debug counts come after the button details so the chat frame does not cut them off (%s)" % L('lines()'))
check("Vendor 2" in L('lines()') and "Keep 2" in L('lines()'), "debug verdict counts include the unpriced bags (%s)" % L('lines()'))
check("Path:" in L('lines()') and "Visible:" in L('lines()') and "Hidden:" in L('lines()') and "First button:" in L('lines()'), "debug also prints the discovery path, visible frames, and the first button (%s)" % L('lines()'))
check("GetBagID=yes" in L('lines()') and "bag=0" in L('lines()'), "debug first button mentions GetBagID and bag/slot (%s)" % L('lines()'))
check("how=GetBagID" in L('lines()'), "debug prints the resolution method (%s)" % L('lines()'))
check("item=200" in L('lines()') and "item=960" in L('lines()') and "item=100" in L('lines()'), "debug lists the first 3 buttons' itemIDs (%s)" % L('lines()'))
check("slot=1" in L('lines()') and "slot=2" in L('lines()') and "slot=3" in L('lines()'), "debug lists the first 3 buttons' slots (%s)" % L('lines()'))
check(L('NockSellDebug and NockSellDebug:IsShown()') is True, "debug also opens a copy window")
check("bag buttons found" in (L('NockSellDebug._nockText or ""')) and "First button:" in (L('NockSellDebug._nockText or ""')), "the copy window holds the full debug text")
run(r'''
if NockSellDebug and NockSellDebug.edit and NockSellDebug.edit.GetScript then
  local fn = NockSellDebug.edit:GetScript("OnEscapePressed")
  if fn then fn(NockSellDebug.edit) end
end
''')
check(L('NockSellDebug and NockSellDebug:IsShown()') is False, "Escape closes the debug copy window")

# Hidden bag frames (closed bags) are ignored; shown ones are tagged
run(r'''
reset(); price(200, 60); setbags({ { 200, 20 } })
ContainerFrame1, ContainerFrame2, ContainerFrameCombinedBags = nil, nil, nil
ContainerFrame2Item1, ContainerFrame2Item2 = nil, nil
ContainerFrameUtil_EnumerateContainerFrames = nil
ContainerFrame1 = CreateFrame("Frame", "ContainerFrame1", UIParent)
ContainerFrame1._id = 0
ContainerFrame1._shown = false
CHB = CreateFrame("Button", nil, ContainerFrame1)
CHB._id = 1
CHB._parent = ContainerFrame1
CHB.GetObjectType = function() return "ItemButton" end
ContainerFrame1.GetChildren = function() return CHB end
S.PaintTags()
''')
check(L('#S.BagButtons()') == 0, "hidden ContainerFrame1 is ignored while the bag is closed (%s)" % L('#S.BagButtons()'))
check(L('CHB.nockSellTag and CHB.nockSellTag._shown and CHB.nockSellTag._text or ""') == "", "no tag is painted on a closed bag's buttons")
run(r'''
ContainerFrame1:Show()
S.PaintTags()
''')
check(L('#S.BagButtons()') >= 1, "opening ContainerFrame1 finds child ItemButtons (%s)" % L('#S.BagButtons()'))
check(L('CHB.nockSellTag and CHB.nockSellTag._text or ""') == "AH", "those child ItemButtons get tags when the bag is shown (%s)" % L('CHB.nockSellTag and CHB.nockSellTag._text or ""'))
check("children" in "".join([L('S.lastDiscover.paths[%d] or ""' % i) for i in range(1,5)]), "path records the child walk")

# Forever pooled buttons: GetSlotAndBagID (slot, bag), bagID field, GetItemLocation
run(r'''
reset(); price(200, 60); setbags({ { 200, 20 }, { 960, 1 } })
ContainerFrame1, ContainerFrame2, ContainerFrameCombinedBags, ContainerFrameContainer = nil, nil, nil, nil
ContainerFrameUtil_EnumerateContainerFrames = nil
PF = CreateFrame("Frame", "ContainerFrame1", UIParent)
PF._id = 0
PF:Show()
SB = CreateFrame("Button", nil, PF)
SB._id = 0
SB._parent = PF
SB.GetBagID = nil
SB.GetObjectType = function() return "ItemButton" end
function SB:GetSlotAndBagID() return 1, 0 end
PF.GetChildren = function() return SB end
S.PaintTags()
B, SL, HOW = S.Resolve(SB, PF)
''')
check(L('#S.BagButtons()') == 1 and L('B') == 0 and L('SL') == 1 and L('HOW') == "GetSlotAndBagID", "GetSlotAndBagID resolves bag/slot when GetID is 0 (%s %s %s)" % (L('B'), L('SL'), L('HOW')))
check(L('SB.nockSellTag and SB.nockSellTag._text or ""') == "AH", "GetSlotAndBagID button is tagged")

run(r'''
reset(); price(200, 60); setbags({ { 200, 20 } })
ContainerFrame1, ContainerFrameUtil_EnumerateContainerFrames = nil, nil
PF = CreateFrame("Frame", "ContainerFrame1", UIParent)
PF._id = 99
PF:Show()
IDB = CreateFrame("Button", nil, PF)
IDB._id = 1
IDB._parent = PF
IDB.GetBagID = nil
IDB.bagID = 0
IDB.GetObjectType = function() return "ItemButton" end
PF.Items = { IDB }
S.PaintTags()
B, SL, HOW = S.Resolve(IDB, PF)
''')
check(L('B') == 0 and L('SL') == 1 and L('HOW') == "bagID", "btn.bagID is used when the parent GetID is not a bag (%s %s %s)" % (L('B'), L('SL'), L('HOW')))
check(L('IDB.nockSellTag and IDB.nockSellTag._text or ""') == "AH", "bagID field button is tagged")

run(r'''
reset(); price(200, 60); setbags({ { 200, 20 } })
ContainerFrame1, ContainerFrameUtil_EnumerateContainerFrames = nil, nil
CFB = CreateFrame("Frame", "ContainerFrameCombinedBags", UIParent)
CFB._id = 0
CFB:Show()
LB = CreateFrame("Button", nil, CFB)
LB._id = 0
LB._parent = CFB
LB.GetBagID = nil
LB.GetObjectType = function() return "ItemButton" end
LB.itemLocation = { bagID = 0, slotIndex = 1, GetBagAndSlot = function() return 0, 1 end }
function LB:GetItemLocation() return self.itemLocation end
CFB.Items = { LB }
S.PaintTags()
B, SL, HOW = S.Resolve(LB, CFB)
''')
check(L('B') == 0 and L('SL') == 1 and L('HOW') == "GetItemLocation", "combined bags use GetItemLocation when parent GetID is not a bag (%s %s %s)" % (L('B'), L('SL'), L('HOW')))
check(L('LB.nockSellTag and LB.nockSellTag._text or ""') == "AH", "GetItemLocation button is tagged")

# slot 0 buttons are ignored even on a shown bag
run(r'''
reset(); price(200, 60); setbags({ { 200, 20 } })
ContainerFrame1, ContainerFrameCombinedBags, ContainerFrameUtil_EnumerateContainerFrames = nil, nil, nil
ZF = CreateFrame("Frame", "ContainerFrame1", UIParent)
ZF._id = 0
ZF:Show()
Z0 = CreateFrame("Button", nil, ZF)
Z0._id = 0
Z0._parent = ZF
Z0.GetBagID = function() return 0 end
Z0.GetObjectType = function() return "ItemButton" end
Z1 = bagbtn(0, 1)
Z1._parent = ZF
ZF.Items = { Z0, Z1 }
S.PaintTags()
''')
check(L('#S.BagButtons()') == 1, "a shown bag ignores the slot-0 pooled button (%s)" % L('#S.BagButtons()'))
check(L('Z1.nockSellTag and Z1.nockSellTag._text or ""') == "AH" and L('Z0.nockSellTag') is None, "only the real slot is tagged")

# Ben's closed-bag case: ContainerFrameContainer is shown, bag frames are hidden, buttons are bag 0 / slot 0
run(r'''
reset(); price(200, 60); setbags({ { 200, 20 } })
ContainerFrame1, ContainerFrame2, ContainerFrameCombinedBags, ContainerFrameUtil_EnumerateContainerFrames = nil, nil, nil, nil
BOX = CreateFrame("Frame", "ContainerFrameContainer", UIParent)
BOX:Show()
HF = CreateFrame("Frame", "ContainerFrame1", BOX)
HF._id = 0
HF._shown = false
HF._parent = BOX
H0 = CreateFrame("Button", nil, HF)
H0._id = 0
H0._parent = HF
H0.GetBagID = nil
H0.GetObjectType = function() return "Button" end
HF.GetChildren = function() return H0 end
BOX.GetChildren = function() return HF end
ContainerFrameContainer = BOX
S.PaintTags()
''')
check(L('#S.BagButtons()') == 0, "closed bags under a visible ContainerFrameContainer yield no buttons (%s)" % L('#S.BagButtons()'))

# HookScript OnShow is registered on bag frames
run(r'''
S.HookBags()
''')
check(L('ContainerFrame1._hooks and ContainerFrame1._hooks.OnShow and #ContainerFrame1._hooks.OnShow > 0') is True, "bag frames get an OnShow hook to repaint tags")

# ContainerFrameUtil_EnumerateContainerFrames (Forever)
run(r'''
reset(); price(200, 60); setbags({ { 200, 20 } })
ContainerFrame1, ContainerFrame2, ContainerFrameCombinedBags = nil, nil, nil
ContainerFrame2Item1, ContainerFrame2Item2 = nil, nil
UF = CreateFrame("Frame", nil, UIParent)
UF._id = 0
UF._shown = true
UB = bagbtn(0, 1)
UF.Items = { UB }
function ContainerFrameUtil_EnumerateContainerFrames()
  return ipairs({ UF })
end
S.PaintTags()
''')
check(L('#S.BagButtons()') >= 1 and L('UB.nockSellTag and UB.nockSellTag._text or ""') == "AH", "ContainerFrameUtil_EnumerateContainerFrames is used (%s buttons)" % L('#S.BagButtons()'))

# ContainerFrameContainer.ContainerFrames
run(r'''
reset(); price(200, 60); setbags({ { 200, 20 } })
ContainerFrameUtil_EnumerateContainerFrames = nil
CF = CreateFrame("Frame", nil, UIParent)
CF._id = 0
CF:Show()
CB = bagbtn(0, 1)
CF.Items = { CB }
ContainerFrameContainer = CreateFrame("Frame", "ContainerFrameContainer", UIParent)
ContainerFrameContainer:Show()
ContainerFrameContainer.ContainerFrames = { CF }
S.PaintTags()
''')
check(L('CB.nockSellTag and CB.nockSellTag._text or ""') == "AH", "buttons on ContainerFrameContainer.ContainerFrames are found")

# ContainerFrame_GenerateFrame and OpenBag hook paint immediately and again at 0.2s
run(r'''
function hooksecurefunc(a, b, c)
  if type(a) == "string" then
    local orig = _G[a] or function() end
    _G[a] = function(...) orig(...); b(...) end
  else
    local orig = a[b] or function() end
    a[b] = function(self, ...) orig(self, ...); c(self, ...) end
  end
end
function ContainerFrame_GenerateFrame(frame, size, id)
  frame._shown = true
end
function OpenBag(id) end
S.HookBags()
CB.nockSellTag = nil
ContainerFrame_GenerateFrame(CF, 16, 0)
''')
check(L('CB.nockSellTag and CB.nockSellTag._text or ""') == "AH", "ContainerFrame_GenerateFrame hook paints immediately (%s)" % L('CB.nockSellTag and CB.nockSellTag._text or ""'))
run('CB.nockSellTag = nil; OpenBag(0)')
check(L('CB.nockSellTag and CB.nockSellTag._text or ""') == "AH", "OpenBag hook paints immediately")
run('CB.nockSellTag = nil; RunTimers(0.25)')
check(L('CB.nockSellTag and CB.nockSellTag._text or ""') == "AH", "a second paint runs 0.2s later")


# A forbidden or throwing child must not abort discovery or error
run(r'''
reset(); price(200, 60); setbags({ { 200, 20 } })
ContainerFrameUtil_EnumerateContainerFrames = nil
ContainerFrame2, ContainerFrameCombinedBags, ContainerFrameContainer = nil, nil, nil
ContainerFrame1 = CreateFrame("Frame", "ContainerFrame1", UIParent)
ContainerFrame1._id = 0
ContainerFrame1:Show()
BAD = CreateFrame("Button", "CommunitiesAddDialog", ContainerFrame1)
function BAD:IsForbidden() return true end
function BAD:GetParent() error("Attempt to access forbidden object from code tainted by an AddOn - Usage: local parent = self:GetParent()") end
function BAD:GetID() error("forbidden") end
function BAD:GetName() error("forbidden") end
function BAD:GetObjectType() error("forbidden") end
THROW = CreateFrame("Button", nil, ContainerFrame1)
function THROW:GetParent() error("bad self") end
function THROW:GetID() error("bad self") end
function THROW:GetName() error("bad self") end
function THROW:GetObjectType() error("bad self") end
GOOD = bagbtn(0, 1)
ContainerFrame1.Items = { BAD, THROW, GOOD }
ContainerFrame1.GetChildren = function() return BAD, THROW, GOOD end
OK, N = pcall(S.PaintTags)
''')
check(L('OK') is True, "a forbidden or throwing child does not error during discovery (%s)" % L('tostring(N)'))
check(L('GOOD.nockSellTag and GOOD.nockSellTag._text or ""') == "AH", "the real bag button is still tagged (%s)" % L('GOOD.nockSellTag and GOOD.nockSellTag._text or ""'))
check(L('BAD.nockSellTag') is None and L('THROW.nockSellTag') is None, "forbidden and throwing frames are not tagged")

# RowFor looks up by itemID first: a bad hyperlink must not hide Vendor tags
run(r'''
reset(); price(200, 60); setbags({ { 200, 20 }, { 100, 1 } })
ContainerFrame1, ContainerFrameCombinedBags, ContainerFrameUtil_EnumerateContainerFrames = nil, nil, nil
local orig = G.Info
G.Info = function(item)
  if type(item) == "string" then return nil end
  return orig(item)
end
HF1 = CreateFrame("Frame", "ContainerFrame1", UIParent)
HF1:Show()
HB1, HB2 = bagbtn(0, 1), bagbtn(0, 2)
HF1.Items = { HB1, HB2 }
S.PaintTags()
RHY = S.RowFor(0, 1)
G.Info = orig
''')
check(L('RHY and RHY.id') == 200 and L('RHY.verdict') == "AH", "RowFor still finds the item when Info(hyperlink) fails (%s)" % L('RHY and RHY.id'))
check(L('HB1.nockSellTag and HB1.nockSellTag._text or ""') == "AH" and L('HB2.nockSellTag and HB2.nockSellTag._text or ""') == "V", "Vendor and AH tags still paint when the hyperlink lookup fails")

# ---- slash -----------------------------------------------------------------------------------------------------------------------------------------------
run('reset(); CHAT_LOG = {}; SlashCmdList.NOCK("sell keep " .. link(200))')
check(L('S.Marks()[200]') == "Keep" and "Light Leather: marked Keep" in L('lines()'), "/nock sell keep [item] marks it (%s)" % L('lines()'))
run('SlashCmdList.NOCK("sell vendor " .. link(200)); SlashCmdList.NOCK("sell ah " .. link(201))')
check(L('S.Marks()[200]') == "Vendor" and L('S.Marks()[201]') == "AH", "vendor / ah marks")
run('SlashCmdList.NOCK("sell clear " .. link(200))')
check(L('S.Marks()[200]') is None, "clear")
run('CHAT_LOG = {}; SlashCmdList.NOCK("sell keep")')
check("Shift-click an item" in L('lines()'), "no item: explains")
run('CHAT_LOG = {}; SlashCmdList.NOCK("sell margin 25")')
check(L('Core.Get("sell", "margin")') == 25 and "25%" in L('lines()'), "/nock sell margin 25")
run('SlashCmdList.NOCK("sell margin 15"); reset(); price(200, 60); setbags({ { 200, 20 }, { 960, 1 }, { 600, 1 } }); CHAT_LOG = {}; SlashCmdList.NOCK("sell")')
check("Post on the AH: 1 item, about 10s 95c" in L('lines()') and "Vendor: 1 item" in L('lines()') and "Keep: 1 item" in L('lines()') and "Best to post: Light Leather x20" in L('lines()'), "/nock sell summary (%s)" % L('lines()'))
run('reset(); setbags({ { 200, 20 } }); CHAT_LOG = {}; SlashCmdList.NOCK("sell")')
check("No auction prices yet" in L('lines()'), "no prices at all: points to /nock scan")

finish("SELL")
