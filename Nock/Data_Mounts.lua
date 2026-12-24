--[[
  Nock 3.15.0: mount data for the mount button (Tool_Mount.lua).

  In WoW Forever a mount item teaches the mount: it becomes a spell in your
  account-wide mount collection (Account Collections, Shift+P) and leaves your
  bags. So the button looks in three places: the mount collection
  (C_MountJournal, when the client has it), your spellbook, and your bags.

  Items[itemID] = { spellID taught / summoned, speed, icon, item name }
    speed 100 = epic (very fast), 60 = normal.
  Source: WoW Forever mount lists and item tooltips (Wowhead Forever,
  wowforever.be), Dec 2026, plus the Classic mount items.
]]

local Nock = _G.Nock
if not Nock then
  return
end

Nock.Data = Nock.Data or {}
local D = {}
Nock.Data.Mounts = D

D.Items = {
  [1132] = { 580, 60, "ability_mount_blackdirewolf", "Horn of the Timber Wolf" },
  [1133] = { 581, 60, "ability_mount_whitedirewolf", "Horn of the Winter Wolf" },
  [1134] = { 459, 60, "ability_mount_whitedirewolf", "Horn of the Gray Wolf" },
  [2411] = { 470, 60, "ability_mount_ridinghorse", "Black Stallion Bridle" },
  [2414] = { 472, 60, "ability_mount_ridinghorse", "Pinto Bridle" },
  [2415] = { 468, 100, "ability_mount_ridinghorse", "White Stallion" },
  [5655] = { 6648, 60, "ability_mount_ridinghorse", "Chestnut Mare Bridle" },
  [5656] = { 458, 60, "ability_mount_ridinghorse", "Brown Horse Bridle" },
  [5663] = { 579, 100, "ability_mount_blackdirewolf", "Horn of the Red Wolf" },
  [5665] = { 6653, 60, "ability_mount_whitedirewolf", "Horn of the Dire Wolf" },
  [5668] = { 6654, 60, "ability_mount_blackdirewolf", "Horn of the Brown Wolf" },
  [5864] = { 6777, 60, "ability_mount_mountainram", "Gray Ram" },
  [5872] = { 6899, 60, "ability_mount_mountainram", "Brown Ram" },
  [5873] = { 6898, 60, "ability_mount_mountainram", "White Ram" },
  [5874] = { 6896, 100, "ability_mount_mountainram", "Harness: Black Ram" },
  [8563] = { 10873, 60, "ability_mount_mechastrider", "Red Mechanostrider" },
  [8583] = { 8980, 60, "ability_mount_undeadhorse", "Horn of the Skeletal Mount" },
  [8586] = { 16084, 100, "ability_mount_raptor", "Whistle of the Mottled Red Raptor" },
  [8588] = { 8395, 60, "ability_mount_raptor", "Whistle of the Emerald Raptor" },
  [8589] = { 10795, 100, "ability_mount_raptor", "Old Whistle of the Ivory Raptor" },
  [8591] = { 10796, 60, "ability_mount_raptor", "Whistle of the Turquoise Raptor" },
  [8592] = { 10799, 60, "ability_mount_raptor", "Whistle of the Violet Raptor" },
  [8595] = { 10969, 60, "ability_mount_mechastrider", "Blue Mechanostrider" },
  [8629] = { 10793, 60, "ability_mount_blackpanther", "Reins of the Striped Nightsaber" },
  [8630] = { 10790, 60, "ability_mount_jungletiger", "Reins of the Bengal Tiger" },
  [8631] = { 8394, 60, "ability_mount_whitetiger", "Reins of the Striped Frostsaber" },
  [8632] = { 10789, 60, "ability_mount_whitetiger", "Reins of the Spotted Frostsaber" },
  [12302] = { 16056, 100, "ability_mount_whitetiger", "Reins of the Frostsaber" },
  [12303] = { 16055, 100, "ability_mount_whitetiger", "Reins of the Nightsaber" },
  [12330] = { 16080, 100, "ability_mount_blackdirewolf", "Horn of the Red Wolf" },
  [12351] = { 16081, 100, "ability_mount_whitedirewolf", "Horn of the Arctic Wolf" },
  [12353] = { 16083, 100, "ability_mount_ridinghorse", "White Stallion Bridle" },
  [12354] = { 16082, 100, "ability_mount_ridinghorse", "Palomino Bridle" },
  [13086] = { 17229, 100, "ability_mount_pinktiger", "Reins of the Winterspring Frostsaber" },
  [13317] = { 17450, 100, "ability_mount_raptor", "Whistle of the Ivory Raptor" },
  [13321] = { 17453, 60, "ability_mount_mechastrider", "Green Mechanostrider" },
  [13322] = { 17454, 60, "ability_mount_mechastrider", "Unpainted Mechanostrider" },
  [13326] = { 15779, 100, "ability_mount_mechastrider", "White Mechanostrider Mod A" },
  [13327] = { 17459, 100, "ability_mount_mechastrider", "Icy Blue Mechanostrider Mod A" },
  [13328] = { 17461, 100, "ability_mount_mountainram", "Black Ram" },
  [13329] = { 17460, 100, "ability_mount_mountainram", "Frost Ram" },
  [13331] = { 17462, 60, "ability_mount_undeadhorse", "Red Skeletal Horse" },
  [13332] = { 17463, 60, "ability_mount_undeadhorse", "Blue Skeletal Horse" },
  [13333] = { 17464, 60, "ability_mount_undeadhorse", "Brown Skeletal Horse" },
  [13334] = { 17465, 100, "ability_mount_undeadhorse", "Green Skeletal Warhorse" },
  [13335] = { 17481, 100, "ability_mount_undeadhorse", "Deathcharger's Reins" },
  [14062] = { 18363, 60, "ability_mount_undeadhorse", "Kodo Mount" },
  [15277] = { 18989, 60, "ability_mount_kodo_01", "Gray Kodo" },
  [15290] = { 18990, 60, "ability_mount_kodo_03", "Brown Kodo" },
  [15292] = { 18991, 100, "ability_mount_kodo_02", "Green Kodo" },
  [15293] = { 18992, 100, "ability_mount_kodo_02", "Teal Kodo" },
  [16338] = { 458, 60, "ability_mount_ridinghorse", "Knight-Lieutenant's Steed" },
  [16339] = { 16082, 100, "ability_mount_ridinghorse", "Commander's Steed" },
  [16343] = { 6654, 60, "ability_mount_blackdirewolf", "Blood Guard's Mount" },
  [16344] = { 16081, 100, "ability_mount_blackdirewolf", "Lieutenant General's Mount" },
  [18241] = { 22717, 100, "ability_mount_nightmarehorse", "Black War Steed Bridle" },
  [18242] = { 22723, 100, "ability_mount_blackpanther", "Reins of the Black War Tiger" },
  [18243] = { 22719, 100, "ability_mount_mechastrider", "Black Battlestrider" },
  [18244] = { 22720, 100, "ability_mount_mountainram", "Black War Ram" },
  [18245] = { 22724, 100, "ability_mount_blackdirewolf", "Horn of the Black War Wolf" },
  [18246] = { 22721, 100, "ability_mount_raptor", "Whistle of the Black War Raptor" },
  [18247] = { 22718, 100, "ability_mount_kodo_03", "Black War Kodo" },
  [18248] = { 22722, 100, "ability_mount_undeadhorse", "Red Skeletal Warhorse" },
  [18766] = { 23221, 100, "ability_mount_whitetiger", "Reins of the Swift Frostsaber" },
  [18767] = { 23219, 100, "ability_mount_whitetiger", "Reins of the Swift Mistsaber" },
  [18772] = { 23225, 100, "ability_mount_mechastrider", "Swift Green Mechanostrider" },
  [18773] = { 23223, 100, "ability_mount_mechastrider", "Swift White Mechanostrider" },
  [18774] = { 23222, 100, "ability_mount_mechastrider", "Swift Yellow Mechanostrider" },
  [18776] = { 23227, 100, "ability_mount_ridinghorse", "Swift Palomino" },
  [18777] = { 23229, 100, "ability_mount_ridinghorse", "Swift Brown Steed" },
  [18778] = { 23228, 100, "ability_mount_ridinghorse", "Swift White Steed" },
  [18785] = { 23240, 100, "ability_mount_mountainram", "Swift White Ram" },
  [18786] = { 23238, 100, "ability_mount_mountainram", "Swift Brown Ram" },
  [18787] = { 23239, 100, "ability_mount_mountainram", "Swift Gray Ram" },
  [18788] = { 23241, 100, "ability_mount_raptor", "Swift Blue Raptor" },
  [18789] = { 23242, 100, "ability_mount_raptor", "Swift Olive Raptor" },
  [18790] = { 23243, 100, "ability_mount_raptor", "Swift Orange Raptor" },
  [18791] = { 23246, 100, "ability_mount_undeadhorse", "Purple Skeletal Warhorse" },
  [18793] = { 23247, 100, "ability_mount_kodo_01", "Great White Kodo" },
  [18794] = { 23249, 100, "ability_mount_kodo_03", "Great Brown Kodo" },
  [18795] = { 23248, 100, "ability_mount_kodo_01", "Great Gray Kodo" },
  [18796] = { 23250, 100, "ability_mount_blackdirewolf", "Horn of the Swift Brown Wolf" },
  [18797] = { 23251, 100, "ability_mount_whitedirewolf", "Horn of the Swift Timber Wolf" },
  [18798] = { 23252, 100, "ability_mount_whitedirewolf", "Horn of the Swift Gray Wolf" },
  [18902] = { 23338, 100, "ability_mount_whitetiger", "Reins of the Swift Stormsaber" },
  [19029] = { 23509, 100, "inv_misc_horn_01", "Horn of the Frostwolf Howler" },
  [19030] = { 23510, 100, "ability_mount_mountainram", "Stormpike Battle Charger" },
  [19872] = { 24242, 100, "ability_mount_raptor", "Swift Razzashi Raptor" },
  [19902] = { 24252, 100, "ability_mount_jungletiger", "Swift Zulian Tiger" },
  [21218] = { 25953, 60, "inv_misc_qirajicrystal_04", "Blue Qiraji Resonating Crystal" },
  [21321] = { 26054, 60, "inv_misc_qirajicrystal_02", "Red Qiraji Resonating Crystal" },
  [21323] = { 26056, 60, "inv_misc_qirajicrystal_03", "Green Qiraji Resonating Crystal" },
  [21324] = { 26055, 60, "inv_misc_qirajicrystal_01", "Yellow Qiraji Resonating Crystal" },
  [23720] = { 30174, 60, "ability_hunter_pet_turtle", "Riding Turtle" },
  [46102] = { 64659, 60, "ability_mount_raptor", "Whistle of the Venomhide Ravasaur" },
  [262766] = { 1301636, 60, "ability_mount_kodo_03", "Reins of the Pack Kodo" },
  [265838] = { 1277329, 100, "ability_mount_undeadhorse", "Green Skeletal Horse" },
  [265839] = { 1277330, 100, "ability_mount_undeadhorse", "Dark Skeletal Horse" },
  [265840] = { 1277336, 100, "ability_mount_undeadhorse", "Purple Skeletal Horse" },
  [269671] = { 1286011, 100, "inv_craneskyborneswiftmount_c60_white", "Swift Empyrean Galestrider" },
  [269673] = { 1286021, 100, "inv_craneskyborneswiftmount_c60_gray", "Swift Regal Galestrider" },
  [269678] = { 1286022, 100, "inv_craneskyborneswiftmount_c60_blue", "Swift Stormy Galestrider" },
  [269681] = { 1286024, 60, "inv_craneskybornemount_c60_white", "Empyrean Galestrider" },
  [269682] = { 1286025, 60, "inv_craneskybornemount_c60_gray", "Regal Galestrider" },
  [269683] = { 1286026, 60, "inv_craneskybornemount_c60_blue", "Stormy Galestrider" },
  [274706] = { 1294897, 60, "ability_mount_jungletiger", "Reins of the Striped Dawnsaber" },
  [274799] = { 1295387, 100, "ability_mount_undeadhorse", "Ochre Skeletal Warhorse" },
  [274930] = { 1295678, 60, "inv_craneskyborne_c60_green", "Umber Galestrider" },
  [274933] = { 1295683, 100, "inv_craneskyborneswiftmount_c60_blue", "Swift Umber Galestrider" },
  [275993] = { 1298450, 60, "ability_mount_kodo_01", "White Kodo" },
  [276063] = { 1298496, 60, "ability_mount_undeadhorse", "Black Skeletal Horse" },
  [277718] = { 1302661, 60, "inv_bearmountblizzard", "Reins of the Spectral Bear" },
  [277960] = { 1303075, 60, "ability_mount_kodo_01", "Lavender Kodo" },
  [280544] = { 1309208, 60, "inv_catskybornemount_c60_blue", "Cerulean Prideclaw" },
  [280579] = { 1309271, 60, 7967614, "Shadowsong Prowler" },
  [280603] = { 1309381, 60, 7949972, "Mossmane Groverunner" },
  [280611] = { 1309405, 60, "inv_dwarfbearmount_c60", "Veteran Adventurer's Loyal Companion" },
  [286724] = { 1321200, 60, 8517112, "Verdant Sea Turtle" },
  [286727] = { 1321221, 60, 8426877, "Crimson Rooster" },
  [286756] = { 1321233, 60, 8408196, "Spectral Wolf Pack" },
}

-- Spell index, built once: spellID -> { speed, icon, itemID }
D.Spells = {}
for itemID, row in pairs(D.Items) do
  local cur = D.Spells[row[1]]
  if not cur or row[2] > cur[1] then
    D.Spells[row[1]] = { row[2], row[3], itemID }
  end
end

-- Bag tooltip fallback for mount items that are not on the list.
D.TipWords = { "Summons and dismisses", "Teaches you how to summon this mount" }
