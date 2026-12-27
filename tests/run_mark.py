#!/usr/bin/env python3
"""Nock 3.16.1: Hunter's Mark + pet macro sends the pet before the mark (Lua 5.1 via lupa)."""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from goldpro_env import *

run(r'''
MARK = Nock.ProfileMacros.Mark.body
OPEN = Nock.ProfileMacros.OpenFire.body
function petBeforeCast(body, spell)
  local p = body:find("/petattack", 1, true)
  local c = body:find("/cast " .. spell, 1, true)
  return p ~= nil and c ~= nil and p < c
end
''')
check(L("petBeforeCast(MARK, [[Hunter's Mark]])"), "Nock:Mark sends the pet before casting Hunter's Mark")
check(L("MARK:find([[/cast Hunter's Mark]], 1, true) ~= nil"), "Nock:Mark still casts Hunter's Mark")
check(L('MARK:find("[combat]", 1, true) == nil and MARK:find("/stopmacro", 1, true) == nil'), "Nock:Mark has no condition that could skip the pet")
check(L('petBeforeCast(OPEN, "!Auto Shot")'), "Open Fire sends the pet before Auto Shot")
check(L('petBeforeCast(Nock.ProfileMacros.Wrath.body, "Bestial Wrath")'), "Bestial Wrath sends the pet first")
check(L('petBeforeCast(Nock.ProfileMacros.Intim.body, "Intimidation")'), "Intimidation sends the pet first")
finish("MARK")
