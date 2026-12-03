"""Shared mock for the 3.14.0 gold tests (price memory, sell advisor, farm meter): items, bags, merchant, a fake Auction House."""
import sys
sys.path.insert(0, __import__("os").path.dirname(__file__))
from forever_env import *

fails = []
def check(ok, what):
    print(("ok   " if ok else "FAIL ") + what)
    if not ok:
        fails.append(what)

for e in ["ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD"]:
    ev(e)
timers()
L = lambda s: lua.eval(s)
def run(s): lua.execute(s)
def finish(tag):
    print()
    if fails:
        print(tag + "_FAIL:", len(fails), "failed")
        sys.exit(1)
    print(tag + "_TEST_OK")

run(r'''
G, Core, P, S, F = Nock.Gold, Nock.Core, Nock.Prices, Nock.Sell, Nock.Gph
-- id -> { name, quality, vendor price each, classID, subclassID, subType, stack, bindType }
ITEMS = {
  [100] = { "Broken Fang", 0, 45, 15, 0, "Junk", 20, 0 },
  [200] = { "Light Leather", 1, 15, 7, 6, "Leather", 20, 0 },
  [201] = { "Copper Ore", 1, 5, 7, 7, "Metal & Stone", 20, 0 },
  [202] = { "Peacebloom", 1, 10, 7, 9, "Herb", 20, 0 },
  [300] = { "Heavy Bracers", 1, 12000, 4, 2, "Leather", 1, 0 },
  [301] = { "Cheap Cloak", 1, 300, 4, 1, "Cloth", 1, 0 },
  [400] = { "Bandit Cinch of the Monkey", 2, 800, 4, 2, "Leather", 1, 0 },
  [401] = { "Soulbound Blue Vest", 3, 5000, 4, 2, "Leather", 1, 1 },
  [402] = { "Soulbound Green Vest", 2, 900, 4, 2, "Leather", 1, 1 },
  [500] = { "Pattern: Embossed Leather Gloves", 1, 50, 9, 1, "Leatherworking", 1, 0 },
  [600] = { "Wolf Heart", 1, 0, 12, 0, "Quest", 20, 4 },
  [700] = { "Hornwood Recurve Bow", 1, 30, 2, 2, "Bows", 1, 0 },
  [800] = { "Rough Arrow", 1, 1, 6, 2, "Arrow", 200, 0 },
  [900] = { "Refreshing Spring Water", 1, 25, 0, 5, "Food & Drink", 20, 0 },
  [950] = { "Linen Cloth", 1, 13, 7, 5, "Cloth", 20, 0 },
  [960] = { "Plain Dagger", 1, 400, 2, 15, "Daggers", 1, 0 },
  [970] = { "Green Dagger of Power", 2, 700, 2, 15, "Daggers", 1, 0 },
  [980] = { "Netherweave Bag", 1, 2000, 1, 0, "Bag", 1, 0 },
}
function GetItemInfo(item)
  local id = tonumber(item) or tonumber(tostring(item):match("item:(%d+)"))
  local t = id and ITEMS[id]
  if not t then return nil end
  return t[1], "|cffffffff|Hitem:" .. id .. "::::|h[" .. t[1] .. "]|h|r", t[2], 10, 0, "x", t[6], t[7], "", 0, t[3], t[4], t[5], t[8]
end
C_Item = nil
function link(id) return select(2, GetItemInfo(id)) end
BAGS, BOUND, USED = {}, {}, {}
C_Container = C_Container or {}
C_Container.GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end
C_Container.GetContainerItemInfo = function(bag, slot)
  local b = BAGS[bag * 100 + slot]; if not b then return nil end
  local t = ITEMS[b[1]]
  return { itemID = b[1], stackCount = b[2], quality = t[2], isLocked = b.locked or false, hasNoValue = t[3] == 0,
    hyperlink = link(b[1]), isBound = (t[8] == 1) or (b.bound == true) }
end
C_Container.UseContainerItem = function(bag, slot) local b = BAGS[bag * 100 + slot]; USED[#USED + 1] = b and b[1] or "empty"; if b then BAGS[bag * 100 + slot] = nil end end
function setbags(list) BAGS = {}; for i, v in ipairs(list) do BAGS[i] = v end; Core.BagsDirty() end
MONEY = 0
function GetMoney() return MONEY end
FIRED = {}
Nock.Alerts.Fire = function(self, id, vars, opts) FIRED[#FIRED + 1] = { id = id, vars = vars, opts = opts }; return true end
function lines() local t = {}; for _, v in ipairs(CHAT_LOG) do t[#t + 1] = (tostring(v):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end; return table.concat(t, " || ") end
-- wall clock for the price memory
T = 1000000
P.Now = function() return T end
function UnitFactionGroup() return "Alliance" end
F_LOOT = function(id, n) Core.Dispatch("CHAT_MSG_LOOT", n and string.format("You receive loot: %sx%d.", link(id), n) or string.format("You receive loot: %s.", link(id))) end
function reset()
  CHAT_LOG = {}; FIRED = {}; USED = {}; _G.Auctionator = nil
  NockDB.prices = nil; NockDB.farm = nil; NockDB.sellMarks = nil
  NockCharDB.gphSession = nil
  NockCharDB.mods = NockCharDB.mods or {}
  for _, id in ipairs({ "prices", "sell", "gph", "gold", "vendor" }) do NockCharDB.mods[id] = nil end
  Core.Set("vendor", "sell", false)
  setbags({})
  T = 1000000
end
''')
