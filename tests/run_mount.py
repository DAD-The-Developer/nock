#!/usr/bin/env python3
"""Nock 3.15.0: mount button. Mount detection (collection, spellbook, bags, tooltip fallback),
fastest pick, /nock mount pick, macro text, combat queueing, show / hide (Lua 5.1 via lupa)."""
import sys
sys.path.insert(0, __import__("os").path.dirname(__file__))
from goldpro_env import *

run(r'''
M = Nock.Mount
-- mount items in bags
ITEMS[8629] = { "Reins of the Striped Nightsaber", 3, 0, 15, 5, "Mount", 1, 1 }
ITEMS[18766] = { "Reins of the Swift Frostsaber", 4, 0, 15, 5, "Mount", 1, 1 }
ITEMS[5555] = { "Whistle of the Mystery Beast", 3, 0, 15, 5, "Miscellaneous", 1, 1 }
ITEMS[5566] = { "Plain Rock", 0, 5, 15, 0, "Miscellaneous", 20, 0 }
TIPS = { [5555] = { "Whistle of the Mystery Beast", "Mount (Account-wide)", "Use: Summons and dismisses a rideable beast." },
         [5566] = { "Plain Rock", "Junk" } }
C_Container.GetContainerItemLink = function(bag, slot) local b = BAGS[bag * 100 + slot]; return b and link(b[1]) end
-- scanning tooltip
local tipobj = { lines = {} }
function tipobj:SetOwner() end
function tipobj:ClearLines() self.lines = {} end
function tipobj:SetHyperlink(l) local id = tonumber(tostring(l):match("item:(%d+)")); self.lines = TIPS[id] or { "?" } end
tipobj.SetBagItem = function(self, bag, slot) local b = BAGS[bag * 100 + slot]; self:SetHyperlink(b and link(b[1]) or "") end
function tipobj:NumLines() return #self.lines end
local _cf = CreateFrame
function CreateFrame(kind, name, ...)
  local f = _cf(kind, name, ...)
  if name == "NockMountScan" then for k, v in pairs(tipobj) do f[k] = v end; f.lines = tipobj.lines
    for i = 1, 10 do local fs = {}; local idx = i; fs.GetText = function() return f.lines[idx] end; _G[name .. "TextLeft" .. i] = fs end
  end
  return f
end

-- mount collection
JOURNAL = nil
C_MountJournal = nil
function journal(list)
  JOURNAL = list
  C_MountJournal = {
    GetMountIDs = function() local t = {}; for i, m in ipairs(JOURNAL) do t[i] = m.id end; return t end,
    GetMountInfoByID = function(id) for _, m in ipairs(JOURNAL) do if m.id == id then
      return m.name, m.spell, m.icon or 1, false, m.usable ~= false, 1, false, false, nil, false, m.collected ~= false, id end end end,
  }
end
KNOWN_SPELLS = {}
function IsPlayerSpell(id) return KNOWN_SPELLS[id] or false end
function IsSpellKnown(id) return KNOWN_SPELLS[id] or false end
MOUNTED, INDOORS = false, false
function IsMounted() return MOUNTED end
function IsIndoors() return INDOORS end

function fresh()
  setbags({}); KNOWN_SPELLS = {}; C_MountJournal = nil; JOURNAL = nil; MOUNTED = false; INDOORS = false; COMBAT = false
  NockCharDB.mods = NockCharDB.mods or {}; NockCharDB.mods.mount = nil
  M.Refresh()
end
function macro() local b = M.button; return b and b:GetAttribute("macrotext") or nil end
function shown() return M.holder and M.holder:IsShown() or false end
function slash(s) SlashCmdList.NOCK(s) end
''')

run('fresh()')
check(L('M ~= nil'), "mount module loaded")
check(L('M.button ~= nil and M.holder ~= nil'), "button and holder created")
check(L('shown()') is False, "no mounts: button hidden")
check(L('macro()') is None, "no mounts: no action")

# bags: normal + epic, fastest wins
run('fresh(); setbags({ { 8629, 1 }, { 18766, 1 }, { 200, 5 } }); M.Refresh()')
check(L('#M.List()') == 2, "bag mount items detected, other items ignored: %s" % L('#M.List()'))
check(L('M.Current().itemID') == 18766, "fastest (epic) bag mount picked")
check(L('macro()') == "/dismount [mounted]\n/use [nomounted] item:18766", "bag mount macro uses the item and dismounts when mounted: %r" % L('macro()'))
check(L('shown()') is True, "button shown with a mount")

# tooltip fallback for an unlisted mount item
run('fresh(); setbags({ { 5555, 1 }, { 5566, 3 } }); M.Refresh()')
check(L('#M.List()') == 1 and L('M.Current().itemID') == 5555, "tooltip fallback finds an unlisted mount item, not junk")

# spellbook
run('fresh(); KNOWN_SPELLS[23221] = true; KNOWN_SPELLS[10793] = true; M.Refresh()')
check(L('#M.List()') == 2, "mount spells known in the spellbook detected")
check(L('M.Current().spellID') == 23221 and L('M.Current().kind') == "spell", "fastest spellbook mount picked")
check('/cast [nomounted]' in (L('macro()') or '') and '/use' not in (L('macro()') or ''), "known mount is cast by spell: %r" % L('macro()'))

# collection
run('''fresh(); journal({ { id = 10, name = "Striped Nightsaber", spell = 10793, collected = true },
  { id = 11, name = "Swift Frostsaber", spell = 23221, collected = true },
  { id = 12, name = "Swift Stormsaber", spell = 23338, collected = false } }); M.Refresh()''')
check(L('#M.List()') == 2, "collected mounts from the collection, uncollected left out: %s" % L('#M.List()'))
check(L('M.Current().name') == "Swift Frostsaber", "fastest collected mount picked")
check(L('macro()') == "/dismount [mounted]\n/cast [nomounted] Swift Frostsaber", "collection mount macro: %r" % L('macro()'))

# unusable collected mounts rank after usable ones
run('''fresh(); journal({ { id = 11, name = "Swift Frostsaber", spell = 23221, usable = false },
  { id = 10, name = "Striped Nightsaber", spell = 10793 } }); M.Refresh()''')
check(L('M.Current().name') == "Striped Nightsaber", "a mount you can't ride now ranks after one you can")

# pick one
run('''fresh(); journal({ { id = 10, name = "Striped Nightsaber", spell = 10793 },
  { id = 11, name = "Swift Frostsaber", spell = 23221 } }); M.Refresh(); slash("mount 2")''')
check(L('M.Current().name') == "Striped Nightsaber", "/nock mount 2 picks the second mount")
run('slash("mount swift frost")')
check(L('M.Current().name') == "Swift Frostsaber", "/nock mount <name part> picks by name")
run('slash("mount striped")')
check(L('M.Current().name') == "Striped Nightsaber", "pick by name")
run('slash("mount auto")')
check(L('M.Current().name') == "Swift Frostsaber", "/nock mount auto back to the fastest")
run('CHAT_LOG = {}; slash("mount list")')
check('Striped Nightsaber' in L('lines()') and 'Swift Frostsaber' in L('lines()'), "/nock mount list lists mounts")

# combat: secure attributes wait for the end of combat
run('''fresh(); journal({ { id = 10, name = "Striped Nightsaber", spell = 10793 } }); M.Refresh()''')
before = L('macro()')
run('COMBAT = true; journal({ { id = 10, name = "Striped Nightsaber", spell = 10793 }, { id = 11, name = "Swift Frostsaber", spell = 23221 } }); M.Refresh()')
check(L('macro()') == before, "in combat the macro is not changed")
run('COMBAT = false; Core.Dispatch("PLAYER_REGEN_ENABLED")')
check('Swift Frostsaber' in (L('macro()') or ''), "after combat the new mount is applied: %r" % L('macro()'))
run('COMBAT = true; C_MountJournal = nil; M.Refresh()')
check(L('shown()') is True, "in combat the button is not hidden")
run('COMBAT = false; Core.Dispatch("PLAYER_REGEN_ENABLED")')
check(L('shown()') is False, "after combat, no mounts: hidden")

# on / off
run('''fresh(); journal({ { id = 11, name = "Swift Frostsaber", spell = 23221 } }); M.Refresh(); slash("mount off")''')
check(L('shown()') is False, "/nock mount off hides the button")
run('slash("mount on")')
check(L('shown()') is True, "/nock mount on shows it again")

# unlocked with no mount: shown greyed so it can be placed
run('fresh(); Core.SetUnlocked(true); M.Refresh()')
check(L('shown()') is True, "unlocked with no mount: shown so it can be moved")
run('Core.SetUnlocked(false); M.Refresh()')
check(L('shown()') is False, "locked again with no mount: hidden")

# bindings: entry exists, no default key, nothing written
import re
bx = open(__import__("os").path.join(__import__("os").path.dirname(__file__), "..", "Nock", "Bindings.xml")).read()
m = re.search(r'<Binding name="CLICK NockMountButton:LeftButton"([^>]*)>(.*?)</Binding>', bx, re.S)
check(m is not None and m.group(2).strip() == "", "Bindings.xml has the mount click entry with no body")
check(m is not None and 'header' not in m.group(1), "mount binding has no header override")
check(not re.search(r'NockMountButton[^>]*default', bx), "no default key for the mount binding")
check(L('WRITES') == 0 and L('#SAVES') == 0, "no keybind writes")

# switched off during combat: hidden once combat ends
run('''fresh(); journal({ { id = 11, name = "Swift Frostsaber", spell = 23221 } }); M.Refresh(); COMBAT = true; slash("mount off")''')
check(L('shown()') is True, "off in combat: still shown until combat ends")
run('COMBAT = false; Core.Dispatch("PLAYER_REGEN_ENABLED")')
check(L('shown()') is False, "off in combat: hidden after combat")
run('slash("mount on")')

finish("MOUNT")
