--[[
  Nock 3.8.0: What's New.

  Nock.Changelog is the release notes as data, newest first. CHANGELOG.md
  carries the same notes (tests/run_news.py checks they match), and
  tools/release_notes.py writes RELEASE_NOTES.md from this table for the
  GitHub release and the CurseForge changelog.

  The window opens by itself once, on the first login after Nock's version
  changes (NockDB.news.seen, account wide). A brand-new install gets a short
  welcome instead. /nock new and Options > "What's new" open it any time.
  "Don't show this after updates" stops the automatic popup (NockDB.news.off).
]]

local Nock = _G.Nock
if not Nock then
  return
end

local IC = "Interface\\Icons\\"

-- { version, date (YYYY-MM-DD), summary, new = {}, improved = {}, fixed = {} }
-- Each bullet is { text, icon } (icon optional).
Nock.Changelog = {
  {
    version = "3.16.1", date = "2026-12-27",
    summary = "Hunter's Mark sends the pet on the first press.",
    fixed = {
      { "Hunter's Mark sends the pet on the first press. On the leveling profiles, R is the Nock:Mark macro, which cast Hunter's Mark first and sent the pet second. The pet order after the mark did not go through on the first press, so the pet only attacked on the second press. The macro now sends the pet first and then casts Hunter's Mark, the same order Open Fire (1), Bestial Wrath and Intimidation already use. Nock updates the macro the next time you log in or /reload out of combat.", IC .. "Ability_Hunter_SniperShot" },
    },
  },
  {
    version = "3.16.0", date = "2026-12-27",
    summary = "A food bar for the food and water in your bags, and the Wing Clip cue only when the target is in Wing Clip range.",
    new = {
      { "Food bar. A row of square tiles above the mount button with the food and water in your bags. Click a tile to eat or drink it, without opening your bags. Each tile shows how many you carry and updates when your bags change. Food comes first, then water (water tiles have a blue edge). Only food and drink your level can use is shown. It hides when you carry none. Drag it with /nock unlock, turn it off with /nock food off or in Options > Hunter tools > Food bar. /nock food lists what it shows.", IC .. "INV_Misc_Food_12" },
    },
    fixed = {
      { "Wing Clip cue only in range. The Wing Clip button pulsed in the dead zone too, before the target was close enough to clip. Now the button lights up and pulses only while the target is inside Wing Clip's melee range, and the range check reads Wing Clip's own range first. /nock range debug prints the live readings in chat.", IC .. "Ability_Rogue_Trip" },
    },
  },
  {
    version = "3.15.0", date = "2026-12-23",
    summary = "A mount button: one click mounts your fastest mount, another click dismounts.",
    new = {
      { "Mount button. A square tile in the pet bar style, to the right of the quiver counter at the bottom. Click it to mount, click it again to dismount. It finds your mounts in the mount collection (in WoW Forever a mount item teaches the mount, which then lives in the account-wide collection), your spellbook and your bags, and uses the fastest one (epic before normal). It shows the mount's icon, turns its edge emerald while you ride, greys out in combat, indoors or while swimming, and shows the mount cooldown. Hover it for the mount's name. With no mount it stays hidden. Drag it with /nock unlock, turn it off in Options > Hunter tools > Mount button.", IC .. "Ability_Mount_RidingHorse" },
      { "/nock mount lists your mounts and the one in use. /nock mount <number or name> always uses that mount, /nock mount auto goes back to the fastest, /nock mount on | off shows or hides the button. Key Bindings > AddOns > Nock > \"Nock: Mount\" clicks the button; no key is set for it.", IC .. "INV_Misc_Note_02" },
    },
  },
  {
    version = "3.14.0", date = "2026-12-02",
    summary = "Pro gold tools for Wow Forever: Nock remembers Auction House prices, runs a live farm meter, and tells you what to post, vendor or keep.",
    new = {
      { "Auction House price memory. Open the Auction House and press Scan prices (under its window), or turn on the optional auto-scan of your bag items and the items Nock tracks. Nock stores the lowest buyout and the median of your recent scans per item, with a timestamp, for your realm and faction. It works without Auctionator; with it, the fresher of the two prices is used. Prices over 7 days old are dropped. Scans are throttled and wait for Blizzard's own searches. /nock scan, /nock scan stop, /nock scan auto | all, /nock prices.", IC .. "INV_Misc_Coin_05" },
      { "Every value now uses it. Bag tooltips, the bag value on the dashboard and the Keep — worth selling tag read the same price memory, and say how old the auction price is.", IC .. "INV_Misc_Coin_02" },
      { "Farm meter. A compact movable panel (/nock gph, drag with /nock unlock) with live gold per hour from raw coin, plus the vendor value and the auction value (after the 5% cut) of what you loot as separate lines, and a total that counts each item once at its better price. Start, Pause, Resume, End and Reset. Time and gold are tracked per zone, or per subzone if you turn that on.", IC .. "INV_Misc_PocketWatch_01" },
      { "Best spots. Every finished session adds its zones to a history. /nock gph best ranks your zones by gold per hour. Zones with less than 5 minutes are left out so a quick pass doesn't win.", IC .. "INV_Misc_Map_01" },
      { "End-of-session summary: gold per hour, top loot, what to post on the Auction House and what to vendor, from what is still in your bags. A calm toast plus chat lines. /nock gph last shows it again.", IC .. "INV_Misc_Note_01" },
      { "Sell advisor. Bag tooltips and small AH, V and K tags on bag slots say Auction House, Vendor or Keep. The Auction House value after the 5% cut and an estimated deposit has to beat the vendor price by a margin (15%, at least 50c) with a price under 3 days old. Trade goods and green or better gear with no fresh price say Keep. /nock sell ah | vendor | keep | clear <item>, /nock sell margin <percent>.", IC .. "INV_Misc_Bag_10" },
      { "Sell Vendor-marked button at merchants. One click sells the items marked Vendor and never anything else. Keep, quest items and soulbound gear above green are not sold unless you marked them yourself, and each slot is checked again right before it is sold. The grey junk seller is unchanged.", IC .. "INV_Misc_Coin_01" },
    },
    improved = {
      { "Forever's Auction House uses a different set of functions than older Classic. Nock reads the whole market in pages, one request at a time, and falls back to per-item searches if only the old functions exist." },
    },
  },
  {
    version = "3.13.0", date = "2026-11-27",
    summary = "Make gold while you level, and see the rank of every spell on your bars.",
    new = {
      { "Rank badges. Every Nock bar tile and pet bar tile shows the rank it casts (R6) in its bottom-left corner, clear of the key, count and cooldown. Spells without ranks show nothing. /nock ranks on | off, or Options > Rank badges on bar tiles.", IC .. "INV_Misc_Note_01" },
      { "Always the highest rank. When you log in or learn a new rank, any Nock slot (yours or your pet's) still holding an older rank is upgraded in place, out of combat, and announced: Arcane Shot on bar slot 2 upgraded from Rank 1 to Rank 3. Slots that hold someone else's spell or an item are never touched.", IC .. "Spell_Holy_SealOfMight" },
      { "Item values. Bag tooltips show the vendor price (each and for the stack) and, with Auctionator installed, the auction price. Items worth more than 1g, any green or better and every recipe say Keep — worth selling. Greys say Nock sells them at the next vendor. /nock gold threshold <gold> changes the 1g.", IC .. "INV_Misc_Coin_02" },
      { "Valuable loot alert. A calm toast when you loot something over the keep value, a green or better, or a recipe or pattern, with what it is worth.", IC .. "INV_Misc_Coin_01" },
      { "Skinning and coin camps on the maps. Groups of skinnable beasts and of mobs that drop coin near your level, from real spawn data. Hover a pin for the spawn count, levels, names and coin per kill.", IC .. "INV_Misc_Pelt_Wolf_01" },
      { "Gold on the dashboard: earned this session, gold per hour, what your bags are worth (vendor, and auction with Auctionator) and a mount fund meter toward 100g for riding and your first mount.", IC .. "INV_Misc_Bag_10" },
      { "Profession tips: a nudge toward Skinning plus Mining or Herbalism when a slot is free, a reminder when Journeyman, Expert or Artisan can be trained, and which leather, ore, herb and cloth stacks are worth holding.", IC .. "Trade_Herbalism" },
      { "Don't waste gold: the best arrows or bullets for your level at any vendor, and at the hunter trainer which new ranks can wait because they are not on your Nock bars. Advice only.", IC .. "INV_Ammo_Arrow_02" },
      { "/nock gold shows it all. /nock gold value | drops | pins | dash | prof | fund on | off, /nock gold mount <gold> | auto, /nock gold reset. Each part also has a switch in Options > Tools.", IC .. "INV_Misc_Note_02" },
    },
    improved = {
      { "The junk seller checks each slot again right before selling it, so if your bags shift mid-sale nothing but a grey is ever sold." },
    },
    fixed = {},
  },
  {
    version = "3.12.0", date = "2026-11-27",
    summary = "The best-reward pick now follows your spec and your talents, live.",
    new = {
      { "Spec-aware reward picks. Nock reads your talent points and blends the Beast Mastery, Marksmanship and Survival weights by how many points are in each tree. With no talents yet it uses the generic hunter weights. The card and tooltip name the spec: Nock pick (Marksmanship): Sharpshooter Vest.", IC .. "Ability_Marksmanship" },
      { "Key talents count directly: Mortal Shots makes crit worth more, Lightning Reflexes makes Agility worth more, Survivalist Stamina, Ranged Weapon Specialization your bow or gun.", IC .. "Ability_UpgradeMoonGlaive" },
      { "Override the spec in Options (Reward spec: Auto, BM, MM, SV) or with /nock rewards spec auto | bm | mm | sv. /nock rewards shows the spec and weights in use.", IC .. "INV_Misc_Note_02" },
    },
    improved = {
      { "If you change talents, level up or the talent setup changes while a quest reward window is open, the tags, border and card are scored again right away." },
      { "Marksmanship counts ranged attack power, crit and ranged DPS higher. Survival counts crit, Stamina and Strength higher. Beast Mastery counts Stamina, Intellect and mana higher (your pet's uptime)." },
    },
    fixed = {},
  },
  {
    version = "3.11.0", date = "2026-11-27",
    summary = "Quest turn-ins show the best reward for a hunter, and how big an upgrade each one is.",
    new = {
      { "Best reward for a hunter. When you turn a quest in, the best choice gets a gold border and a small Nock pick tag. A short reason is in its tooltip and under the quest window, for example: +5 Agility, +14% upgrade over your Hunting Bow.", IC .. "INV_Misc_Bag_10" },
      { "Every choice shows how much of an upgrade it is over what you wear in that slot: +12%, same, downgrade, new slot (nothing worn there yet), or - when a hunter can't use it. The same shows in the quest preview and the quest log.", IC .. "INV_Misc_Note_01" },
      { "No upgrade in the list? Nock marks the reward that sells for the most: No upgrade, best to sell (1g 20s).", IC .. "INV_Misc_Coin_01" },
      { "/nock rewards on | off, or Options > Best quest reward for a hunter. Nock only marks; it never picks a reward or turns the quest in for you.", IC .. "INV_Misc_Note_02" },
    },
    improved = {
      { "Scores like a hunter: Agility first, then attack power, crit and hit, then Stamina, Intellect, Spirit and Strength. Bows, guns and crossbows count their DPS heavily. Rings and trinkets replace the weaker of your two, and a two-hander is weighed against both hands." },
      { "Plate, shields, maces, wands, other classes' gear, mail before level 40 and anything above your level are never picked. Items the game hasn't loaded yet are requested and checked again by themselves." },
    },
    fixed = {},
  },
  {
    version = "3.10.2", date = "2026-11-27",
    summary = "New spells, new ranks, pet skills and new pets are placed and announced by themselves.",
    new = {
      { "Nock tells you what changed. When you learn a spell or a new rank, one chat line says what was added and where, for example: Added Feign Death to E, or Arcane Shot upgraded to Rank 6. After a trainer visit you get one grouped message, not a line per spell.", IC .. "INV_Misc_Note_01" },
      { "Pets too. When your pet learns something you get a line like: Pet Rex learned Bite (Rank 4), on pet bar slot 5. A new rank says upgraded. A pet you have not had before gets one line listing its abilities and their pet bar slots.", IC .. "Ability_Hunter_BeastCall" },
      { "/nock announce off turns the chat lines off (keys are still filled). /nock announce on brings them back.", IC .. "INV_Misc_Note_02" },
    },
    improved = {
      { "Nothing waits for a Rebuild click any more. A short moment after the last learn event Nock places the new spell on its planned empty key, repaints the bar and says so. In a fight it waits until the fight ends." },
      { "A pet ability that is learned but not on the pet bar goes on the first empty pet slot. If the pet bar is full Nock says it is in the pet spellbook and changes nothing." },
      { "Keys you set yourself are never replaced. If a spell's key is yours, Nock says so instead of claiming it." },
    },
    fixed = {},
  },
  {
    version = "3.10.1", date = "2026-11-27",
    summary = "Rebuild now really rebuilds, and Feign Death always has a tile.",
    new = {
      { "A report after Rebuild. Click Rebuild on My Rotation (or type /nock check) and Nock tells you in chat what it read from your spellbook, which spells are on a tile, which are on a key only, which are not on anything, and what your trainer still has for you.", IC .. "INV_Misc_Note_01" },
      { "/nock check feign death (any spell name) shows exactly how Nock sees that one spell: its spell id, the spellbook entry, the rank, and whether it has a tile.", IC .. "Ability_Rogue_FeignDeath" },
    },
    improved = {
      { "Nock now reads your spellbook first to decide what you know, and always uses your highest rank. Before, it asked the game by spell name, which could pick the wrong rank or miss a spell you had just trained." },
      { "Rebuild rescans your spellbook, puts anything newly trained on its planned empty key, then repaints the bar. It never replaces a key you set yourself, and it waits for the end of a fight." },
      { "If a spell cannot be picked up by its id, Nock now falls back to its spellbook slot." },
    },
    fixed = {
      { "Feign Death had no tile when the mouse wheel click was already yours. The bar now shows it on E in that case, like Wing Clip does on Shift-Z.", IC .. "Ability_Rogue_FeignDeath" },
      { "Spells you have not learned yet that the spellbook lists ahead of time are no longer counted as known.", IC .. "INV_Misc_Book_09" },
    },
  },
  {
    version = "3.10.0", date = "2026-11-24",
    summary = "Every flight path on your maps, with the routes between them.",
    new = {
      { "Flight paths. Every flight point for your faction, plus neutral ones, is a pin on the zone maps and the minimap. Hover one for the flight point, its flight master, the zone, whether you have discovered it and where it flies.", IC .. "Ability_Mount_Gryphon_01" },
      { "Routes. On the Kalimdor and Eastern Kingdoms maps, small square markers joined by thin lines show who flies where. Hover a point to light up its routes.", IC .. "INV_Misc_Map_01" },
    },
    improved = {
      { "Discovered or not: Nock remembers the flight points you know each time you open a flight master's map. Ones you have not found yet are quieter on the map. Until you open a flight map once, the tooltip says so instead of guessing." },
      { "61 flight points and 133 routes from the WoW Forever client data, each matched to its flight master. Options > Maps and ammo > Flight paths (routes, other faction), or /nock flights on | off." },
    },
    fixed = {},
  },
  {
    version = "3.9.0", date = "2026-11-23",
    summary = "Quest item drop chances on mobs and in the Dashboard.",
    new = {
      { "Quest item drop chances. Hover a mob (or your target frame) that drops an item your quest still needs and its tooltip says so, e.g. Quest: Tough Wolf Meat 4/8, drop 80%. The Dashboard shows the best mob (your zone first) under the objective, with the range when several mobs drop it. Finished objectives show nothing.", IC .. "INV_Misc_Bag_10" },
    },
    improved = {
      { "Real numbers only: CMaNGOS Classic loot chances for 1,053 quest items, matched to the mobs QuestieDB Forever lists. Where no source has a chance (38 items) it just says which mob drops it. A small grey line notes Classic data; Forever may differ." },
      { "Options > On screen > Quest item drop chances, or /nock drops on | off." },
    },
    fixed = {},
  },
  {
    version = "3.8.1", date = "2026-11-23",
    summary = "Clearer words for the two key choices.",
    new = {},
    improved = {},
    fixed = {
      { "Clearer keybind layout description: Nock's left-hand keys (e.g. Ctrl-G, Ctrl-Z, C, Z, X, V) take priority while Nock layout is on; your saved keybinds are never overwritten and come back when you switch to My own keybinds. 3.8.0 wrongly said \"free keys only\". How keys work did not change.", IC .. "INV_Misc_Key_03" },
    },
  },
  {
    version = "3.8.0", date = "2026-11-23",
    summary = "Your keybinds are backed up, your own keys are a first-class choice, and every button reads range and cooldowns.",
    new = {
      { "Keybind backup. The first time 3.8.0 loads, Nock saves a copy of every keybind you have (both keys of each action, and whether you use account or character keybinds). That first copy is kept for good. /nock binds restore or Options > Keybind backup puts them back, after you confirm.", IC .. "INV_Misc_Key_03" },
      { "Use my own keybinds. Nock sets no keys at all, and every Nock button shows the key you already use for that spell. Pick it in Setup (Keys: Nock layout or My own keybinds), in Options, or with /nock binds own on.", IC .. "INV_Misc_Key_04" },
      { "A What's New window that opens once after an update (a short welcome on a new install). /nock new or Options > What's new opens it again.", IC .. "INV_Misc_Book_09" },
    },
    improved = {
      { "Range on every button. Shots turn a calm red when the target is out of range or inside the dead zone; melee skills light up only in melee range; Mend Pet and Intimidation dim when your pet can't use them. Aspects, traps and Feign Death are never shaded.", IC .. "Ability_Marksmanship" },
      { "Wing Clip button: lit in melee, a slow soft pulse in melee or the dead zone until the target is slowed, then the seconds left in the corner. Concussive Shot and Frost Trap count as slowed. Options can turn the pulse off.", IC .. "Ability_Rogue_Trip" },
      { "Cooldowns: clean sweep with whole-second numbers, a faint sweep for the global cooldown, and one brief soft highlight when a long cooldown is ready and you can use it. Numbers and the highlight each have a switch in Options.", IC .. "Spell_Nature_TimeStop" },
      { "Range reads run on one shared timer and only while you have a target." },
    },
    fixed = {},
  },
  {
    version = "3.7.1", date = "2026-11-23",
    summary = "Rare tameable beasts on the map, and Tame Beast on the pet bar.",
    new = {
      { "Rare beast pins say Rare spawn or Rare elite spawn, the respawn time after it dies and how many spawn spots it has, with the share per spot where the data gives one.", IC .. "Ability_Hunter_BeastTaming" },
      { "Hover a rare's pin on the world map to see every spawn spot and its patrol path. Click to keep them shown.", IC .. "INV_Misc_Map_01" },
      { "Tame Beast tile on the pet bar, next to Call / Revive.", IC .. "Ability_Hunter_BeastCall" },
    },
    improved = {
      { "The Field Kit rare list shows the respawn time." },
    },
    fixed = {},
  },
  {
    version = "3.7.0", date = "2026-11-23",
    summary = "The Dashboard.",
    new = {
      { "Dashboard: free bag slots, ammo left with minutes of Auto Shot, and your tracked quests with progress. For a screen corner or a second monitor. /nock dash.", IC .. "INV_Misc_Bag_08" },
    },
    improved = {},
    fixed = {},
  },
  {
    version = "3.6.3", date = "2026-11-21",
    summary = "Wing Clip always has a full-size tile.",
    new = {},
    improved = {
      { "Main bar tiles show the dedicated key as a second badge (Caps on Wing Clip, ` on Hunter's Mark)." },
    },
    fixed = {
      { "Wing Clip had no bow tile when Mouse 4 held your own bind. It now sits right after Q.", IC .. "Ability_Rogue_Trip" },
    },
  },
  {
    version = "3.6.2", date = "2026-11-21",
    summary = "Pet bar readability.",
    new = {},
    improved = {
      { "Attack, Follow and Stay show the key that does the same thing." },
    },
    fixed = {
      { "Pet commands and stances were drawn too dark and looked missing. They are full colour now.", IC .. "Ability_Hunter_BeastCall" },
    },
  },
  {
    version = "3.6.1", date = "2026-11-21",
    summary = "Pet bar fixes.",
    new = {
      { "Call / Revive and Mend Pet tiles on the pet bar.", IC .. "Ability_Hunter_MendPet" },
    },
    improved = {},
    fixed = {
      { "With a dead or missing pet the pet bar stays up with Call / Revive." },
      { "Call / Revive also revives a dead pet that is no longer in the world." },
      { "Dedicated keys no longer re-set themselves in a loop when keybinds update." },
    },
  },
  {
    version = "3.6.0", date = "2026-11-21",
    summary = "Dedicated Wing Clip and Hunter's Mark keys.",
    new = {
      { "Key Bindings entries that always cast your highest Wing Clip and Hunter's Mark, with left-hand suggestions (Caps Lock and `) used only when those keys are empty.", IC .. "INV_Misc_Key_03" },
    },
    improved = {},
    fixed = {},
  },
}

local N = {}
Nock.WhatsNew = N

N.WELCOME = {
  version = nil, date = nil,
  summary = "A keyboard-first hunter HUD for WoW Forever.",
  new = {
    { "Your shots, pet and tools on one bar near WASD. Hover any button for what it does.", IC .. "Ability_Hunter_BeastTaming" },
    { "Keys: Nock layout (Nock's left-hand keys take priority while it's on; your saved keybinds are never overwritten) or My own keybinds. Your keybinds are backed up either way (/nock binds).", IC .. "INV_Misc_Key_03" },
    { "Options are in the Nock window (/nock). /nock new shows what changed in each update.", IC .. "INV_Misc_Book_09" },
  },
  improved = {}, fixed = {},
}

local function DB()
  NockDB = NockDB or {}
  NockDB.news = NockDB.news or {}
  return NockDB.news
end

function N.Entry(version)
  for _, e in ipairs(Nock.Changelog) do
    if e.version == version then
      return e
    end
  end
  return nil
end

function N.Off()
  return DB().off == true
end

function N.SetOff(on)
  DB().off = on and true or false
end

-- Pure: what to show at login. Returns "welcome", "news" or nil.
function N.Decide(seen, current, off, fresh)
  if seen == current then
    return nil
  end
  if seen == nil and fresh then
    return "welcome"
  end
  if off then
    return nil
  end
  return "news"
end

-- Plain-text notes for one version (GitHub release / CurseForge changelog).
function N.Markdown(e)
  e = e or Nock.Changelog[1]
  local out = { "## Nock " .. e.version .. " (" .. e.date .. ")", "", e.summary, "" }
  for _, sec in ipairs({ { "new", "New" }, { "improved", "Improved" }, { "fixed", "Fixed" } }) do
    local list = e[sec[1]] or {}
    if #list > 0 then
      out[#out + 1] = "### " .. sec[2]
      out[#out + 1] = ""
      for _, b in ipairs(list) do
        out[#out + 1] = "- " .. b[1]
      end
      out[#out + 1] = ""
    end
  end
  return table.concat(out, "\n")
end

-- Window -----------------------------------------------------------------------------

local SECTION = {
  { key = "new", title = "New", color = { 0.25, 0.89, 0.60 } },
  { key = "improved", title = "Improved", color = { 0.50, 0.75, 1.00 } },
  { key = "fixed", title = "Fixed", color = { 0.95, 0.75, 0.35 } },
}

local function M()
  local UI = Nock.UI
  local m = UI and UI.WindowMetrics and UI.WindowMetrics() or { body = 18, header = 22, title = 22, small = 14, size = "large" }
  return m
end

local function Font(fs, size, flags)
  local T = _G.NockTheme
  if T and T.EnsureFont then
    T.EnsureFont(fs, size, flags or "")
  elseif fs.SetFont then
    pcall(fs.SetFont, fs, "Fonts\\FRIZQT__.TTF", size, flags or "")
  end
  if fs.SetShadowOffset then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.9)
  end
end

local function NiceDate(d)
  local y, mo, da = tostring(d or ""):match("^(%d+)-(%d+)-(%d+)$")
  local months = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
  if not y then
    return d or ""
  end
  return string.format("%s %d, %s", months[tonumber(mo)] or mo, tonumber(da), y)
end
N.NiceDate = NiceDate

local frame
local PAD, GAP, SECT_GAP, ICON = 20, 8, 16, 20

-- Pool of rows in the scroll child, reused on every layout.
local function Pool(f)
  f.pool = f.pool or { fs = {}, tex = {}, btn = {} }
  f.used = { fs = 0, tex = 0, btn = 0 }
end

local function TakeFS(f)
  local u = f.used.fs + 1
  f.used.fs = u
  local fs = f.pool.fs[u]
  if not fs then
    fs = f.child:CreateFontString(nil, "OVERLAY")
    Font(fs, 14)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    if fs.SetWordWrap then fs:SetWordWrap(true) end
    f.pool.fs[u] = fs
  end
  fs:ClearAllPoints()
  fs:Show()
  return fs
end

local function TakeTex(f)
  local u = f.used.tex + 1
  f.used.tex = u
  local t = f.pool.tex[u]
  if not t then
    t = f.child:CreateTexture(nil, "ARTWORK")
    f.pool.tex[u] = t
  end
  t:ClearAllPoints()
  t:SetVertexColor(1, 1, 1)
  t:SetTexCoord(0, 1, 0, 1)
  t:Show()
  return t
end

local function TakeBtn(f)
  local u = f.used.btn + 1
  f.used.btn = u
  local b = f.pool.btn[u]
  if not b then
    b = CreateFrame("Button", nil, f.child)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(1, 1, 1, 0.05)
    b.edge = b:CreateTexture(nil, "BORDER")
    b.edge:SetPoint("BOTTOMLEFT")
    b.edge:SetPoint("BOTTOMRIGHT")
    b.edge:SetHeight(1)
    b.edge:SetColorTexture(0.5, 0.66, 0.6, 0.35)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(0.3, 1, 0.62, 0.08)
    b.sign = b:CreateFontString(nil, "OVERLAY")
    Font(b.sign, 14)
    b.sign:SetPoint("LEFT", 10, 0)
    b.text = b:CreateFontString(nil, "OVERLAY")
    Font(b.text, 14)
    b.text:SetPoint("LEFT", 34, 0)
    b.date = b:CreateFontString(nil, "OVERLAY")
    Font(b.date, 12)
    b.date:SetPoint("RIGHT", -10, 0)
    f.pool.btn[u] = b
  end
  b:ClearAllPoints()
  b:Show()
  return b
end

local function HideUnused(f)
  for i = f.used.fs + 1, #f.pool.fs do f.pool.fs[i]:Hide() end
  for i = f.used.tex + 1, #f.pool.tex do f.pool.tex[i]:Hide() end
  for i = f.used.btn + 1, #f.pool.btn do f.pool.btn[i]:Hide() end
end

-- Lays out one version's sections at y; returns the new y.
local function LayoutEntry(f, e, y, w, m)
  local body = m.body or 18
  if e.summary and e.summary ~= "" then
    local s = TakeFS(f)
    Font(s, body)
    s:SetTextColor(0.92, 0.97, 0.94)
    s:SetWidth(w)
    s:SetPoint("TOPLEFT", f.child, "TOPLEFT", PAD, y)
    s:SetText(e.summary)
    y = y - (tonumber((s:GetStringHeight())) or body) - SECT_GAP
  end
  for _, sec in ipairs(SECTION) do
    local list = e[sec.key] or {}
    if #list > 0 then
      local bar = TakeTex(f)
      bar:SetColorTexture(sec.color[1], sec.color[2], sec.color[3], 0.9)
      bar:SetSize(3, (m.small or 14) + 2)
      bar:SetPoint("TOPLEFT", f.child, "TOPLEFT", PAD, y)
      local h = TakeFS(f)
      Font(h, m.small or 14, "")
      h:SetTextColor(sec.color[1], sec.color[2], sec.color[3])
      h:SetWidth(w - 12)
      h:SetPoint("TOPLEFT", f.child, "TOPLEFT", PAD + 10, y)
      h:SetText(string.upper(sec.title))
      y = y - (m.small or 14) - 2 - GAP
      for _, b in ipairs(list) do
        local x = PAD
        local iconTex = b[2]
        local t = TakeTex(f)
        if iconTex then
          t:SetTexture(iconTex)
          t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
          t:SetSize(ICON, ICON)
          t:SetPoint("TOPLEFT", f.child, "TOPLEFT", x, y)
        else
          -- Small square marker, centered on the first line.
          t:SetColorTexture(0.61, 0.77, 0.69, 0.9)
          t:SetSize(5, 5)
          t:SetPoint("TOPLEFT", f.child, "TOPLEFT", x + (ICON - 5) / 2, y - (body - 5) / 2 - 1)
        end
        local fs = TakeFS(f)
        Font(fs, body)
        fs:SetTextColor(0.86, 0.92, 0.89)
        fs:SetWidth(w - ICON - 10)
        fs:SetPoint("TOPLEFT", f.child, "TOPLEFT", x + ICON + 10, y)
        fs:SetText(b[1])
        local th = tonumber((fs:GetStringHeight())) or body
        y = y - math.max(ICON, th) - GAP
      end
      y = y - (SECT_GAP - GAP)
    end
  end
  return y
end

function N.Layout()
  local f = frame
  if not f then
    return
  end
  local m = M()
  Pool(f)
  local w = f.innerW or 480 -- fixed from the window width, so wrapping never depends on layout timing
  f.child:SetWidth(w + 2 * PAD)
  local y = -PAD
  local cur = f.mode == "welcome" and N.WELCOME or Nock.Changelog[1]
  y = LayoutEntry(f, cur, y, w, m)
  if f.mode ~= "welcome" and #Nock.Changelog > 1 then
    y = y - GAP
    local h = TakeFS(f)
    Font(h, m.small or 14)
    h:SetTextColor(0.61, 0.77, 0.69)
    h:SetWidth(w)
    h:SetPoint("TOPLEFT", f.child, "TOPLEFT", PAD, y)
    h:SetText("EARLIER VERSIONS")
    y = y - (m.small or 14) - GAP
    f.open = f.open or {}
    for i = 2, #Nock.Changelog do
      local e = Nock.Changelog[i]
      local b = TakeBtn(f)
      local rowH = (m.body or 18) + 14
      b:SetSize(w, rowH)
      b:SetPoint("TOPLEFT", f.child, "TOPLEFT", PAD, y)
      Font(b.text, m.body or 18)
      Font(b.sign, m.body or 18)
      Font(b.date, m.small or 14)
      b.sign:SetText(f.open[e.version] and "-" or "+")
      b.sign:SetTextColor(0.25, 0.89, 0.60)
      b.text:SetText("Nock " .. e.version)
      b.text:SetTextColor(0.92, 0.97, 0.94)
      b.date:SetText(NiceDate(e.date))
      b.date:SetTextColor(0.61, 0.77, 0.69)
      b:SetScript("OnClick", function()
        f.open[e.version] = not f.open[e.version]
        N.Layout()
      end)
      y = y - rowH - GAP
      if f.open[e.version] then
        y = LayoutEntry(f, e, y - 4, w, m) - GAP
      end
    end
  end
  HideUnused(f)
  f.child:SetHeight(math.max(20, -y + PAD))
  f.contentH = -y
end

local function Build()
  if frame then
    return frame
  end
  local L = Nock.UI and Nock.UI.lib
  local Try = L and L.TryCreate or function(kind, name, parent) return CreateFrame(kind, name, parent) end
  local m = M()
  local W = m.size == "small" and 560 or (m.size == "normal" and 600 or 640)
  local H = m.size == "small" and 560 or (m.size == "normal" and 600 or 660)
  local f = Try("Frame", "NockWhatsNew", UIParent, "DefaultPanelTemplate", "BackdropTemplate")
  f:SetSize(W, H)
  f:SetPoint("CENTER", 0, 40)
  f:SetFrameStrata("DIALOG")
  if f.SetToplevel then f:SetToplevel(true) end
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if L and not L.Field(f, "TitleContainer") and not L.Field(f, "NineSlice") and f.SetBackdrop then
    f:SetBackdrop(L.TOOLTIP_BACKDROP)
  end
  if UISpecialFrames then
    table.insert(UISpecialFrames, "NockWhatsNew") -- Esc closes
  end
  local tc = L and L.Field(f, "TitleContainer")
  local tt = tc and L.Field(tc, "TitleText") or (L and L.Field(f, "TitleText"))
  if tt and tt.SetText then
    tt:SetText("Nock")
  end
  local close = Try("Button", nil, f, "UIPanelCloseButtonDefaultAnchors", "UIPanelCloseButton")
  close:ClearAllPoints()
  close:SetPoint("TOPRIGHT", 0, 0)
  close:SetScript("OnClick", function() f:Hide() end)

  local icon = f:CreateTexture(nil, "ARTWORK")
  icon:SetSize(44, 44)
  icon:SetPoint("TOPLEFT", PAD, -34)
  icon:SetTexture("Interface\\Icons\\ClassIcon_Hunter")
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.icon = icon
  local head = f:CreateFontString(nil, "OVERLAY")
  Font(head, m.title or 22)
  head:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, -2)
  head:SetJustifyH("LEFT")
  head:SetTextColor(0.92, 0.97, 0.94)
  f.head = head
  local sub = f:CreateFontString(nil, "OVERLAY")
  Font(sub, m.small or 14)
  sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
  sub:SetJustifyH("LEFT")
  sub:SetTextColor(0.61, 0.77, 0.69)
  f.sub = sub
  local rule = f:CreateTexture(nil, "ARTWORK")
  rule:SetPoint("TOPLEFT", PAD, -34 - 44 - 12)
  rule:SetPoint("TOPRIGHT", -PAD, -34 - 44 - 12)
  rule:SetHeight(1)
  rule:SetColorTexture(0.5, 0.66, 0.6, 0.45)

  local top = -34 - 44 - 12 - 8
  local bottomH = 56
  local scroll
  if L and L.MakeScroll then
    scroll = L.MakeScroll(f, top, bottomH)
  else
    scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, top)
    scroll:SetPoint("BOTTOMRIGHT", -30, bottomH)
    scroll.child = CreateFrame("Frame", nil, scroll)
    scroll:SetScrollChild(scroll.child)
  end
  f.scroll = scroll
  f.innerW = W - 8 - 30 - 2 * PAD
  f.child = scroll.child or (scroll.GetScrollChild and scroll:GetScrollChild())

  local rule2 = f:CreateTexture(nil, "ARTWORK")
  rule2:SetPoint("BOTTOMLEFT", PAD, bottomH - 4)
  rule2:SetPoint("BOTTOMRIGHT", -PAD, bottomH - 4)
  rule2:SetHeight(1)
  rule2:SetColorTexture(0.5, 0.66, 0.6, 0.45)

  if L and L.CheckBox then
    local cb = L.CheckBox(f, "Don't show this after updates",
      "Nock won't open this window by itself after an update. /nock new or Options > What's new still open it.",
      function() return N.Off() end, function(on) N.SetOff(on) end)
    cb:SetPoint("BOTTOMLEFT", PAD - 4, 14)
    if cb.label then
      Font(cb.label, m.small or 14)
      cb.label:ClearAllPoints()
      cb.label:SetPoint("LEFT", cb, "RIGHT", 6, 0)
    end
    f.offBox = cb
  end
  local ok
  if L and L.PanelButton then
    ok = L.PanelButton(f, "Close", 120, { onClick = function() f:Hide() end })
  else
    ok = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    ok:SetSize(120, 28)
    ok:SetText("Close")
    ok:SetScript("OnClick", function() f:Hide() end)
  end
  ok:SetHeight(28)
  ok:SetPoint("BOTTOMRIGHT", -PAD, 14)
  f.closeBtn = ok
  f:Hide()
  frame = f
  N.frame = f
  return f
end

function N.Show(mode)
  local f = Build()
  f.mode = mode or "news"
  if f.mode == "welcome" then
    f.head:SetText("Welcome to Nock")
    f.sub:SetText("Version " .. tostring(Nock.Version or ""))
  else
    local e = Nock.Changelog[1]
    f.head:SetText("What's new in Nock " .. e.version)
    f.sub:SetText(NiceDate(e.date))
  end
  if f.offBox and f.offBox.SetChecked then
    f.offBox:SetChecked(N.Off())
  end
  f:Show()
  N.Layout()
  if f.scroll and f.scroll.SetVerticalScroll then
    f.scroll:SetVerticalScroll(0)
  end
  DB().seen = Nock.Version
  return f
end

function N.Toggle()
  if frame and frame:IsShown() then
    frame:Hide()
  else
    N.Show("news")
  end
end

-- Once per version at login, out of combat, after the UI settles.
function N.Check()
  local d = DB()
  local what = N.Decide(d.seen, Nock.Version, d.off, Nock.freshInstall)
  if not what then
    d.seen = Nock.Version
    return nil
  end
  if InCombatLockdown and InCombatLockdown() then
    N.pending = true
    return "pending"
  end
  N.pending = nil
  N.Show(what)
  return what
end

if CreateFrame then
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_ENTERING_WORLD")
  ev:RegisterEvent("PLAYER_REGEN_ENABLED")
  ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
      if N.pending then
        N.Check()
      end
      return
    end
    if N.checked then
      return
    end
    N.checked = true
    if C_Timer and C_Timer.After then
      C_Timer.After(4, N.Check)
    else
      N.Check()
    end
  end)
end

local baseSlash = SlashCmdList and SlashCmdList.NOCK
if baseSlash then
  SlashCmdList.NOCK = function(msg, ...)
    local m = tostring(msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if m == "new" or m == "news" or m == "whatsnew" or m == "changelog" then
      return N.Toggle()
    end
    baseSlash(msg, ...)
    if m == "help" and DEFAULT_CHAT_FRAME then
      DEFAULT_CHAT_FRAME:AddMessage("|cff8fd18fNock|r /nock new — what's new in this version")
    end
  end
end
