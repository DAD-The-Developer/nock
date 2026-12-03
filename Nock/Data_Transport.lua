--[[
  Nock 3.14.0: boats and zeppelins.

  Round-trip times (seconds) are the measured cycles from NauticusClassic
  (data.lua rtts, measured over days of rides), and match the Forever
  1.60.1 timetable published by the Forever transport addon Azeroth
  Tripview to within a second (Lady Mehley 5:29, Iron Eagle 5:03,
  Thundercaller 5:56, Purple Princess 5:35, Maiden's Fancy 5:51, Moonspray
  5:16, Feathermoon Ferry 5:17). Ships wait 60 seconds at each dock, the
  Feathermoon Ferry 30 (Warcraft Wiki, Travel guide to zeppelins and boats).

  Routes Forever changed or added, where no second source confirms the
  loop, have cycle = nil: Nock shows them as unsynced and learns the loop
  this session from two "docked now" syncs at the same dock.

  Docks: zeppelin towers and the Ratchet / Booty Bay piers sit at their
  zeppelin master or shipmaster (QuestieDB Forever NPC positions, zone map
  0-100). Alliance piers have no dock NPC, so Nock knows them by sub-zone
  name only (no map pin, panel shows anywhere in that town).
]]

local Nock = _G.Nock
if not Nock then
  return
end
Nock.Data = Nock.Data or {}

Nock.Data.Docks = {
  org = { name = "Orgrimmar zeppelin tower", sub = {}, map = 1411, x = 50.75, y = 13.2, fac = "H", kind = "zep" },
  uc = { name = "Undercity zeppelin tower", sub = {}, map = 1420, x = 61.25, y = 59.05, fac = "H", kind = "zep" },
  gg = { name = "Grom'gol zeppelin tower", sub = {}, map = 1434, x = 31.45, y = 29.65, fac = "H", kind = "zep" },
  ratchet = { name = "Ratchet docks", sub = { "Ratchet" }, map = 1413, x = 63.5, y = 38.6, fac = "AH", kind = "boat" },
  bootybay = { name = "Booty Bay docks", sub = { "Booty Bay" }, map = 1434, x = 26.1, y = 73.3, fac = "AH", kind = "boat" },
  menethil = { name = "Menethil Harbor", sub = { "Menethil Harbor" }, fac = "A", kind = "boat" },
  theramore = { name = "Theramore Isle", sub = { "Theramore Isle" }, fac = "A", kind = "boat" },
  auberdine = { name = "Auberdine", sub = { "Auberdine" }, fac = "A", kind = "boat" },
  ruttheran = { name = "Rut'theran Village", sub = { "Rut'theran Village" }, fac = "A", kind = "boat" },
  feathermoon = { name = "Feathermoon Stronghold", sub = { "Feathermoon Stronghold" }, fac = "A", kind = "boat" },
  forgotten = { name = "The Forgotten Coast", sub = { "The Forgotten Coast" }, fac = "A", kind = "boat" },
  southshore = { name = "Southshore", sub = { "Southshore" }, fac = "A", kind = "boat" },
  swharbor = { name = "Stormwind Harbor", sub = { "Stormwind Harbor" }, fac = "A", kind = "boat" },
}

-- { id, ship, kind, docks (in route order), cycle seconds or nil, wait seconds at a dock, faction }
Nock.Data.Transports = {
  { id = "mehley", ship = "The Lady Mehley", kind = "boat", docks = { "menethil", "theramore" }, cycle = 329.316, wait = 60, fac = "A" },
  { id = "moonspray", ship = "The Moonspray", kind = "boat", docks = { "ruttheran", "auberdine" }, cycle = 316.254, wait = 60, fac = "A" },
  { id = "feathermoon", ship = "Feathermoon Ferry", kind = "boat", docks = { "feathermoon", "forgotten" }, cycle = 317.045, wait = 30, fac = "A" },
  { id = "bravery", ship = "The Bravery", kind = "boat", docks = { "menethil", "southshore", "auberdine" }, cycle = nil, wait = 60, fac = "A" },
  { id = "swship", ship = "Stormwind ship", kind = "boat", docks = { "auberdine", "swharbor" }, cycle = nil, wait = 60, fac = "A" },
  { id = "maiden", ship = "The Maiden's Fancy", kind = "boat", docks = { "ratchet", "bootybay" }, cycle = 350.823, wait = 60, fac = "AH" },
  { id = "thundercaller", ship = "The Thundercaller", kind = "zep", docks = { "org", "uc" }, cycle = 356.288, wait = 60, fac = "H" },
  { id = "ironeagle", ship = "The Iron Eagle", kind = "zep", docks = { "org", "gg" }, cycle = 303.467, wait = 60, fac = "H" },
  { id = "princess", ship = "The Purple Princess", kind = "zep", docks = { "uc", "gg" }, cycle = 335.298, wait = 60, fac = "H" },
}
