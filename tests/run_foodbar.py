#!/usr/bin/env python3
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from goldpro_env import *
run(r'''
FB = Nock.FoodBar
SPELLS_OF = { [4540] = 'Food', [4541] = 'Food', [159] = 'Drink', [1179] = 'Drink', [769] = 'Feed Pet', [9001] = 'Food' }
GetItemSpell = function(id) return SPELLS_OF[id] end
ITEMS[4540] = { 'Tough Hunk of Bread', 1, 1, 0, 1, 'Food & Drink', 20, 0 }
ITEMS[4541] = { 'Freshly Baked Bread', 1, 5, 0, 5, 'Food & Drink', 20, 0 }
ITEMS[159] = { 'Refreshing Spring Water', 1, 1, 0, 1, 'Food & Drink', 20, 0 }
ITEMS[1179] = { 'Ice Cold Milk', 1, 5, 0, 15, 'Food & Drink', 20, 0 }
ITEMS[769] = { 'Chunk of Boar Meat', 1, 1, 0, 1, 'Food & Drink', 20, 0 }
ITEMS[9001] = { 'High Level Bread', 1, 5, 0, 45, 'Food & Drink', 20, 0 }
MINLVL = { [4541] = 5, [1179] = 15, [9001] = 45 }
local _gi = GetItemInfo
function GetItemInfo(item)
  local id = tonumber(item) or tonumber(tostring(item):match('item:(%d+)'))
  local a, b, c, d = _gi(item)
  if not a then return nil end
  return a, b, c, d, MINLVL[id] or 0, select(6, _gi(item)), select(7, _gi(item)), select(8, _gi(item)), select(9, _gi(item)), select(10, _gi(item)), select(11, _gi(item)), select(12, _gi(item)), select(13, _gi(item))
end
LEVEL = 10
function bags(list)
  BAGS = {}
  for i, v in ipairs(list) do BAGS[i] = v end
  Core.BagsDirty()
end
bags({ {4540, 12}, {4541, 3}, {159, 7}, {1179, 4}, {769, 5}, {9001, 2}, {4540, 8} })
FB.Refresh()
IDS = {}
for _, e in ipairs(FB.items) do IDS[e.id] = e end
''')
check(L('FB ~= nil'), 'food bar module loaded')
check(L('#FB.items') == 3, 'food bar lists usable food and drink only, got %r' % L('#FB.items'))
check(L('FB.items[1] and FB.items[1].id == 4541 and FB.items[1].count == 3'), 'best food first')
check(L('FB.items[2] and FB.items[2].id == 4540 and FB.items[2].count == 20'), 'stacks of the same food are added up')
check(L('FB.items[3] and FB.items[3].id == 159 and FB.items[3].kind == "drink"'), 'drink after food')
check(L('IDS[1179] == nil'), 'drink above your level is hidden')
check(L('IDS[9001] == nil'), 'food above your level is hidden')
check(L('IDS[769] == nil'), 'raw pet food is not shown as your food')
check(L('FB.holder ~= nil and FB.holder:IsShown()'), 'food bar shown when there is food')
check(L('FB.buttons[1]:GetAttribute("type") == "item" and FB.buttons[1]:GetAttribute("item") == "item:4541"'), 'tile is a secure item button for that item')
check(L('FB.buttons[1].count:GetText()') == '3', 'tile shows the count')
check(L('FB.buttons[3]:GetAttribute("item")') == 'item:159', 'drink tile uses the drink')
run('bags({ {4540, 2}, {159, 7} }) FB.Refresh()')
check(L('#FB.items == 2 and FB.items[1].count == 2'), 'counts update when bags change')
check(L('FB.buttons[1]:GetAttribute("item")') == 'item:4540', 'tile switches to the food left')
check(L('not FB.buttons[3]:IsShown()'), 'unused tile hides')
run('COMBAT = true bags({ {4541, 6}, {159, 1} }) FB.Refresh()')
check(L('FB.buttons[1]:GetAttribute("item")') == 'item:4540', 'in combat the tile item is not changed')
check(L('FB.buttons[1].count:GetText()') == '0', 'in combat a tile whose food ran out shows 0')
run('COMBAT = false FB.Refresh()')
check(L('FB.buttons[1]:GetAttribute("item") == "item:4541" and FB.buttons[1].count:GetText() == "6"'), 'after combat the tile catches up')
run('Core.Set("foodbar", "on", false)')
check(L('not FB.holder:IsShown()'), 'food bar off hides the bar')
run('Core.Set("foodbar", "on", true)')
check(L('FB.holder:IsShown()'), 'food bar on shows it again')
run('bags({}) FB.Refresh()')
check(L('not FB.holder:IsShown()'), 'no food or drink: bar hidden')
run('R = Core.Module("range") S = R.ClipButtonState')
check(L('S(true, "melee", 0, true, true).pulse and S(true, "melee", 0, true, true).lit'), 'Wing Clip lit and pulsing in melee')
check(L('not S(true, "deadzone", 0, true, true).pulse and not S(true, "deadzone", 0, true, true).lit'), 'Wing Clip not lit or pulsing in the dead zone')
check(L('not S(true, "ok", 0, true, true).pulse and not S(true, "far", 0, true, true).pulse'), 'Wing Clip does not pulse at shot range or far')
check(L('R.SetLit ~= nil'), 'Wing Clip lit edge exists')
errs = L('Core.errors and Core.errors.foodbar')
check(errs is None, 'no food bar errors: %r' % (errs,))
finish('FOODBAR')
