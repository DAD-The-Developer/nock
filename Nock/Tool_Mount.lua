--[[
  Nock 3.15.0: mount button.

  One square tile in the Nock pet-bar tile style. Click it to mount, click it
  again to dismount. It is a SecureActionButtonTemplate button driven by a
  macro, so the click itself decides:

    /dismount [mounted]
    /cast [nomounted] <your mount>        (a mount you know)
    /use  [nomounted] item:<id>           (a mount item still in your bags)

  Where mounts come from, in order:
    1. The mount collection (C_MountJournal), when the client has it. In WoW
       Forever a mount item teaches the mount, which then lives in the
       account-wide collection and leaves your bags.
    2. Your spellbook, for mount spells on the data list (Data_Mounts.lua).
    3. Your bags: mount items on the data list, or any item whose tooltip says
       "Summons and dismisses" or "Teaches you how to summon this mount".
  With several mounts the fastest is picked (epic, 100%, before normal, 60%).
  Pick one yourself with /nock mount <name or number>, back to auto with
  /nock mount auto.

  Secure attributes and Show / Hide are only changed out of combat. In combat
  the change waits for PLAYER_REGEN_ENABLED. The icon, dimming and cooldown
  are display only and update any time.

  Drag it with /nock unlock. Options > Hunter tools > Mount button turns it
  off. With no mount it stays hidden (greyed, with "No mount yet", while
  frames are unlocked so you can place it). Key Bindings > AddOns > Nock >
  "Nock: Mount" clicks it. No key is assigned.

  /nock mount              the mount in use and your mounts
  /nock mount list         your mounts, numbered
  /nock mount <n | name>   always use that mount
  /nock mount auto         the fastest again
  /nock mount on | off     show or hide the button
]]

local Nock = _G.Nock
local Core = Nock and Nock.Core
if not Core then
  return
end

local M = Core.Register({
  id = "mount",
  name = "Mount button",
  desc = "One click mounts your fastest mount, another click dismounts. Finds your mounts in the mount collection, spellbook and bags.",
  cmd = { "mount" },
  defaults = { on = true },
  help = {
    "/nock mount — mount button: the mount in use and your mounts   /nock mount list | <number or name> | auto | on | off",
  },
})
Nock.Mount = M

local SIZE = 40
-- Right of the quiver counter (bottom, 330, 150; up to 84 wide), clear of the
-- Nock HUD in the middle and the bags in the corner.
local DEFAULT = { "BOTTOM", "BOTTOM", 420, 160 }
local ICON_NONE = "Interface\\Icons\\Ability_Mount_RidingHorse"

local holder, button
local current          -- the mount the button uses now
local found = {}       -- every mount found, fastest first
local pending = false  -- a secure change waits for the end of combat
local bagTipCache = {} -- itemID -> true / false (tooltip fallback)

local function Combat()
  return InCombatLockdown and InCombatLockdown() and true or false
end

local function Data()
  return (Nock.Data and Nock.Data.Mounts) or { Items = {}, Spells = {}, TipWords = {} }
end

local function Flag(fn, ...)
  return Core.UnitFlag and Core.UnitFlag(fn, ...) or nil
end

local function IconPath(icon)
  if type(icon) == "number" then
    return icon
  end
  if type(icon) == "string" and icon ~= "" then
    if icon:find("\\") then
      return icon
    end
    return "Interface\\Icons\\" .. icon
  end
  return nil
end

local function SpellName(id)
  if not id then
    return nil
  end
  if C_Spell and C_Spell.GetSpellName then
    local ok, n = pcall(C_Spell.GetSpellName, id)
    if ok and type(n) == "string" and n ~= "" and not Core.IsSecret(n) then
      return n
    end
  end
  if GetSpellInfo then
    local ok, n = pcall(GetSpellInfo, id)
    if ok and type(n) == "string" and n ~= "" and not Core.IsSecret(n) then
      return n
    end
  end
  return nil
end

local function SpellIcon(id)
  if not id then
    return nil
  end
  if C_Spell and C_Spell.GetSpellTexture then
    local ok, t = pcall(C_Spell.GetSpellTexture, id)
    if ok and t then
      return t
    end
  end
  if GetSpellTexture then
    local ok, t = pcall(GetSpellTexture, id)
    if ok and t then
      return t
    end
  end
  return nil
end

-- Speed for a mount that is not on the data list: epic quality or a level 60
-- requirement means the fast mount, otherwise normal.
local function GuessSpeed(quality, reqLevel, name)
  if (tonumber(reqLevel) or 0) >= 60 then
    return 100
  end
  if type(name) == "string" and (name:find("^Swift ") or name:find("^Great ")) then
    return 100
  end
  return 60
end

-- 1. Mount collection ------------------------------------------------------------------

function M.JournalMounts()
  local MJ = _G.C_MountJournal
  if type(MJ) ~= "table" or type(MJ.GetMountIDs) ~= "function" or type(MJ.GetMountInfoByID) ~= "function" then
    return nil
  end
  local ok, ids = pcall(MJ.GetMountIDs)
  if not ok or type(ids) ~= "table" then
    return nil
  end
  local out = {}
  local D = Data()
  for _, mountID in ipairs(ids) do
    local ok2, name, spellID, icon, _, isUsable, _, _, _, _, hideOnChar, isCollected = pcall(MJ.GetMountInfoByID, mountID)
    if ok2 and isCollected and not hideOnChar and type(name) == "string" and not Core.IsSecret(name) then
      spellID = tonumber(spellID)
      local known = spellID and D.Spells[spellID]
      out[#out + 1] = {
        kind = "spell", spellID = spellID, cast = name, name = name,
        icon = icon or (known and known[2]) or SpellIcon(spellID),
        speed = known and known[1] or GuessSpeed(nil, nil, name),
        usable = isUsable ~= false, mountID = mountID, from = "collection",
      }
    end
  end
  return out
end

-- 2. Spellbook -------------------------------------------------------------------------

local function SpellKnown(id)
  if not id then
    return false
  end
  local fns = { _G.IsSpellKnownOrOverridesKnown, _G.IsPlayerSpell, _G.IsSpellKnown }
  for i = 1, 3 do
    local fn = fns[i]
    if type(fn) == "function" then
      local ok, v = pcall(fn, id)
      if ok and v then
        return true
      end
    end
  end
  return false
end

function M.SpellbookMounts()
  local out = {}
  local seen = {}
  for spellID, row in pairs(Data().Spells) do
    if not seen[spellID] and SpellKnown(spellID) then
      seen[spellID] = true
      local item = Data().Items[row[3]]
      -- /cast needs the spell's name. Without it, cast by id (Forever accepts
      -- "spell:<id>"); the item name is only a label.
      local sname = SpellName(spellID)
      local name = sname or (item and item[4]) or ("spell:" .. spellID)
      out[#out + 1] = {
        kind = "spell", spellID = spellID, cast = sname or ("spell:" .. spellID), name = name,
        icon = SpellIcon(spellID) or row[2], speed = row[1], usable = true, from = "spellbook",
      }
    end
  end
  return out
end

-- 3. Bags ------------------------------------------------------------------------------

local function BagLink(bag, slot)
  if C_Container and C_Container.GetContainerItemLink then
    local ok, l = pcall(C_Container.GetContainerItemLink, bag, slot)
    if ok and l then
      return l
    end
  end
  if GetContainerItemLink then
    local ok, l = pcall(GetContainerItemLink, bag, slot)
    if ok and l then
      return l
    end
  end
  return nil
end

local scanTip
local function TipSaysMount(bag, slot, id)
  if bagTipCache[id] ~= nil then
    return bagTipCache[id]
  end
  if not CreateFrame then
    return false
  end
  local ok, res = pcall(function()
    if not scanTip then
      scanTip = CreateFrame("GameTooltip", "NockMountScan", UIParent, "GameTooltipTemplate")
    end
    scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    scanTip:ClearLines()
    local link = BagLink(bag, slot)
    if scanTip.SetBagItem then
      scanTip:SetBagItem(bag, slot)
    elseif link and scanTip.SetHyperlink then
      scanTip:SetHyperlink(link)
    end
    local n = scanTip:NumLines() or 0
    if n == 0 then
      return nil -- tooltip not ready yet; try again later
    end
    for i = 1, n do
      local fs = _G["NockMountScanTextLeft" .. i]
      local text = fs and fs.GetText and fs:GetText()
      if type(text) == "string" and not Core.IsSecret(text) then
        for _, w in ipairs(Data().TipWords or {}) do
          if text:find(w, 1, true) then
            return true
          end
        end
        if text:find("^Mount") then
          return true
        end
      end
    end
    return false
  end)
  if ok and res ~= nil then
    bagTipCache[id] = res
    return res
  end
  return false
end

local function ItemIcon(id)
  if C_Item and C_Item.GetItemIconByID then
    local ok, t = pcall(C_Item.GetItemIconByID, id)
    if ok and t then
      return t
    end
  end
  if GetItemIcon then
    local ok, t = pcall(GetItemIcon, id)
    if ok and t then
      return t
    end
  end
  return nil
end

function M.BagMounts()
  local out, seen = {}, {}
  Core.BagsDirty()
  for _, it in ipairs(Core.Bags() or {}) do
    local id = it.id
    if id and not seen[id] then
      local row = Data().Items[id]
      local isMount = row ~= nil
      if not isMount then
        -- Cheap skip: only look at tooltips of items that could be mounts.
        local sub = tostring(it.subType or "")
        if sub == "Mount" or sub == "Miscellaneous" or sub == "Junk" or it.classID == 15 or it.classID == 0 then
          isMount = TipSaysMount(it.bag, it.slot, id)
        end
      end
      if isMount then
        seen[id] = true
        out[#out + 1] = {
          kind = "item", itemID = id, name = it.name or (row and row[4]) or ("item:" .. id),
          icon = ItemIcon(id) or (row and row[3]), spellID = row and row[1],
          speed = row and row[2] or GuessSpeed(it.quality, it.minLevel, it.name),
          usable = true, from = "bags",
        }
      end
    end
  end
  return out
end

-- All mounts ---------------------------------------------------------------------------

local function Key(m)
  if m.spellID then
    return "s" .. m.spellID
  end
  return "i" .. tostring(m.itemID)
end
M.Key = Key

function M.Find()
  local list, seen = {}, {}
  local function add(t)
    for _, m in ipairs(t or {}) do
      local k = Key(m)
      if not seen[k] then
        seen[k] = true
        list[#list + 1] = m
      end
    end
  end
  add(M.JournalMounts())
  add(M.SpellbookMounts())
  add(M.BagMounts())
  table.sort(list, function(a, b)
    if (a.usable ~= false) ~= (b.usable ~= false) then
      return a.usable ~= false
    end
    if a.speed ~= b.speed then
      return a.speed > b.speed
    end
    return tostring(a.name) < tostring(b.name)
  end)
  found = list
  return list
end

function M.List()
  return found
end

function M.Pick()
  local want = Core.Get("mount", "pick")
  if type(want) == "string" then
    for _, m in ipairs(found) do
      if Key(m) == want then
        return m, "picked"
      end
    end
  end
  return found[1], "auto"
end

-- Macro --------------------------------------------------------------------------------

function M.MacroFor(m)
  if not m then
    return nil
  end
  if m.kind == "item" then
    return "/dismount [mounted]\n/use [nomounted] item:" .. m.itemID
  end
  local cast = m.cast
  if type(cast) == "number" then
    cast = SpellName(cast) or m.name
  end
  return "/dismount [mounted]\n/cast [nomounted] " .. tostring(cast)
end

-- Frame --------------------------------------------------------------------------------

local function Font(fs, size, flags)
  local T = _G.NockTheme
  if T and T.EnsureFont then
    T.EnsureFont(fs, size, flags or "OUTLINE")
  elseif fs.SetFont then
    pcall(fs.SetFont, fs, "Fonts\\FRIZQT__.TTF", size, flags or "OUTLINE")
  end
end

local function SetTex(tex, key, r, g, b, a)
  local T = _G.NockTheme
  if T and T.SetTex then
    return T.SetTex(tex, key, r, g, b, a)
  end
  if tex.SetColorTexture then
    tex:SetColorTexture(r or 0.07, g or 0.12, b or 0.1, a or 0.9)
  end
  return false
end

function M.Tooltip(anchor)
  if not GameTooltip then
    return
  end
  GameTooltip:SetOwner(anchor or button, "ANCHOR_TOP")
  local m = current
  if not m then
    GameTooltip:SetText("Mount", 0.95, 0.88, 0.55)
    GameTooltip:AddLine("No mount yet.", 0.8, 0.8, 0.8, true)
  else
    if m.kind == "item" and GameTooltip.SetItemByID then
      pcall(GameTooltip.SetItemByID, GameTooltip, m.itemID)
    elseif m.spellID and GameTooltip.SetSpellByID then
      pcall(GameTooltip.SetSpellByID, GameTooltip, m.spellID)
    else
      GameTooltip:SetText(m.name, 0.95, 0.88, 0.55)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(m.name .. (m.speed >= 100 and "  (epic, 100%)" or "  (60%)"), 0.45, 0.95, 0.7)
    local _, how = M.Pick()
    GameTooltip:AddLine(how == "picked" and "Your pick (/nock mount auto for the fastest)" or "Fastest mount you have", 0.7, 0.76, 0.68)
    local mounted = Flag(IsMounted)
    if mounted then
      GameTooltip:AddLine("Click to dismount.", 1, 0.95, 0.6)
    elseif Combat() then
      GameTooltip:AddLine("Can't mount in combat.", 1, 0.4, 0.35)
    elseif Flag(IsIndoors) == true then
      GameTooltip:AddLine("Can't mount indoors.", 1, 0.4, 0.35)
    else
      GameTooltip:AddLine("Click to mount.", 1, 0.95, 0.6)
    end
  end
  if Core.Unlocked and Core.Unlocked() then
    GameTooltip:AddLine("Unlocked: drag to move.", 0.79, 1, 0.88)
  end
  GameTooltip:Show()
end

local function Build()
  if holder or not CreateFrame then
    return holder
  end
  holder = CreateFrame("Frame", "NockMountHolder", UIParent)
  holder:SetSize(SIZE, SIZE)
  if holder.SetFrameStrata then
    holder:SetFrameStrata("MEDIUM")
  end
  local ok, b = pcall(CreateFrame, "Button", "NockMountButton", holder, "SecureActionButtonTemplate")
  if not ok or not b then
    b = CreateFrame("Button", "NockMountButton", holder)
  end
  button = b
  b:SetAllPoints(holder)
  if b.RegisterForClicks then
    b:RegisterForClicks("AnyUp", "AnyDown")
  end
  -- Same tile as the pet bar: dark back, inset icon, tile ring, brass edges.
  local back = b:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints()
  back:SetColorTexture(0.02, 0.05, 0.04, 1)
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", 3, -3)
  icon:SetPoint("BOTTOMRIGHT", -3, 3)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.icon = icon
  local ring = b:CreateTexture(nil, "OVERLAY", nil, 1)
  ring:SetPoint("TOPLEFT", -1, 1)
  ring:SetPoint("BOTTOMRIGHT", 1, -1)
  SetTex(ring, "tile")
  b.border = {}
  local function edge(p1, p2, w, h)
    local t = b:CreateTexture(nil, "OVERLAY", nil, 4)
    t:SetColorTexture(0.32, 0.28, 0.16, 0.85)
    t:SetPoint(p1)
    t:SetPoint(p2)
    if w then t:SetWidth(w) end
    if h then t:SetHeight(h) end
    b.border[#b.border + 1] = t
  end
  edge("TOPLEFT", "TOPRIGHT", nil, 2)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2)
  edge("TOPLEFT", "BOTTOMLEFT", 2, nil)
  edge("TOPRIGHT", "BOTTOMRIGHT", 2, nil)
  local okCd, cd = pcall(CreateFrame, "Cooldown", "NockMountButtonCooldown", b, "CooldownFrameTemplate")
  if okCd and cd then
    cd:SetAllPoints(icon)
    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
    if cd.SetSwipeColor then cd:SetSwipeColor(0, 0.06, 0.03, 0.72) end
    if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
    cd.noCooldownCount = true
    b.cd = cd
  end
  local none = b:CreateFontString(nil, "OVERLAY")
  Font(none, 9)
  none:SetPoint("BOTTOM", b, "BOTTOM", 0, 3)
  none:SetText("No mount")
  none:SetTextColor(0.7, 0.76, 0.68)
  none:Hide()
  b.none = none
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(icon)
  hl:SetColorTexture(0.5, 1, 0.75, 0.15)

  b:SetScript("OnEnter", function(self) M.Tooltip(self) end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  -- Dragging the tile while unlocked moves the holder.
  b:SetScript("OnDragStart", function()
    if Combat() or not (Core.Unlocked and Core.Unlocked()) then
      return
    end
    holder.nockMoving = true
    holder:StartMoving()
  end)
  b:SetScript("OnDragStop", function()
    if holder.nockMoving then
      local dg = holder:GetScript("OnDragStop")
      if dg then
        dg(holder) -- stops the move and saves the spot
      else
        holder.nockMoving = nil
        holder:StopMovingOrSizing()
      end
    end
  end)

  if Core.MakeMovable then
    Core.MakeMovable(holder, "mount", "Mount button", DEFAULT, {
      strata = "MEDIUM", level = 20,
      preview = function() M.Refresh() end,
    })
  else
    holder:SetPoint(DEFAULT[1], UIParent, DEFAULT[2], DEFAULT[3], DEFAULT[4])
  end
  holder:Hide()
  M.holder, M.button = holder, button
  return holder
end

-- While unlocked the tile lets the drag through to the holder.
local function DragMode()
  if not button then
    return
  end
  local unlocked = Core.Unlocked and Core.Unlocked() or false
  if button.RegisterForDrag and not button.nockDragReg then
    button.nockDragReg = true
    button:RegisterForDrag("LeftButton") -- OnDragStart only moves while unlocked
  end
  if holder and holder.EnableMouse then
    holder:EnableMouse(unlocked)
  end
end

-- Secure state -----------------------------------------------------------------------------

local appliedMacro, appliedShown

local function ApplySecure()
  if not holder or not button then
    return
  end
  if Combat() then
    pending = true
    return
  end
  pending = false
  local macro = M.MacroFor(current)
  if macro ~= appliedMacro then
    if macro then
      button:SetAttribute("type", "macro")
      button:SetAttribute("macrotext", macro)
    else
      button:SetAttribute("type", nil)
      button:SetAttribute("macrotext", nil)
    end
    appliedMacro = macro
  end
  local on = Core.Enabled("mount")
  local unlocked = Core.Unlocked and Core.Unlocked() or false
  local show = on and (current ~= nil or unlocked)
  if show ~= appliedShown then
    if show then holder:Show() else holder:Hide() end
    appliedShown = show
  end
end

-- Display only: icon, grey when it can't mount, cooldown swipe.
local function Paint()
  if not button then
    return
  end
  DragMode()
  local m = current
  local icon = m and IconPath(m.icon) or ICON_NONE
  if button.icon.SetTexture then
    button.icon:SetTexture(icon)
  end
  local mounted = Flag(IsMounted) == true
  local blocked = not mounted and (Combat() or Flag(IsIndoors) == true or Flag(UnitOnTaxi, "player") == true
    or Flag(IsSwimming) == true or (m and m.usable == false))
  if button.icon.SetDesaturated then
    button.icon:SetDesaturated((not m) or blocked and true or false)
  end
  if button.icon.SetVertexColor then
    if not m then
      button.icon:SetVertexColor(0.45, 0.45, 0.45)
    elseif blocked then
      button.icon:SetVertexColor(0.55, 0.55, 0.55)
    else
      button.icon:SetVertexColor(1, 1, 1)
    end
  end
  if button.none then
    button.none:SetShown(not m)
  end
  -- Active mount: emerald edge, like an active pet stance.
  for _, t in ipairs(button.border or {}) do
    if mounted then
      t:SetColorTexture(0.30, 0.95, 0.62, 0.95)
    else
      t:SetColorTexture(0.32, 0.28, 0.16, 0.85)
    end
  end
  if button.cd then
    local s, d
    if m and m.kind == "item" then
      local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
      if f then
        local ok, a, b2 = pcall(f, m.itemID)
        if ok then s, d = a, b2 end
      end
    elseif m and m.spellID then
      if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, m.spellID)
        if ok and type(info) == "table" then s, d = info.startTime, info.duration end
      elseif GetSpellCooldown then
        local ok, a, b2 = pcall(GetSpellCooldown, m.spellID)
        if ok then s, d = a, b2 end
      end
    end
    local function num(v)
      if Core.IsSecret and Core.IsSecret(v) then return nil end
      return tonumber(v)
    end
    s, d = num(s), num(d)
    if s and d and d > 1.6 then
      pcall(button.cd.SetCooldown, button.cd, s, d)
    elseif button.cd.Clear then
      button.cd:Clear()
    else
      pcall(button.cd.SetCooldown, button.cd, 0, 0)
    end
  end
end

function M.Refresh()
  if not CreateFrame then
    return
  end
  Build()
  M.Find()
  current = M.Pick()
  M.current = current
  ApplySecure()
  Paint()
end

function M.Current()
  return current
end

-- Slash ------------------------------------------------------------------------------------

local function SpeedText(m)
  return m.speed >= 100 and "epic" or "normal"
end

local function PrintList()
  if #found == 0 then
    Core.Say("Mount button: no mounts found in your mount collection, spellbook or bags.")
    return
  end
  Core.Say("Your mounts (fastest first):")
  for i, m in ipairs(found) do
    local mark = (current and Key(current) == Key(m)) and " |cff40e39a<- in use|r" or ""
    Core.Say(string.format("  %d. %s (%s, %s)%s", i, m.name, SpeedText(m), m.from, mark))
  end
  Core.Say("/nock mount <number or name> picks one, /nock mount auto goes back to the fastest.")
end

function M:Slash(rest)
  rest = rest or ""
  M.Refresh()
  if rest == "" or rest == "list" then
    if current then
      local _, how = M.Pick()
      Core.Say(string.format("Mount button: %s (%s, %s).", current.name, SpeedText(current), how == "picked" and "your pick" or "fastest"))
    end
    PrintList()
    return
  end
  if rest == "auto" or rest == "fastest" then
    Core.Set("mount", "pick", nil)
    M.Refresh()
    Core.Say("Mount button: the fastest mount" .. (current and (", now " .. current.name) or "") .. ".")
    return
  end
  local n = tonumber(rest)
  local pick
  if n and found[n] then
    pick = found[n]
  else
    for _, m in ipairs(found) do
      if tostring(m.name):lower() == rest then
        pick = m
      end
    end
    if not pick then
      for _, m in ipairs(found) do
        if tostring(m.name):lower():find(rest, 1, true) then
          pick = m
          break
        end
      end
    end
  end
  if not pick then
    Core.Say("Mount button: no mount matches '" .. rest .. "'.")
    PrintList()
    return
  end
  Core.Set("mount", "pick", Key(pick))
  M.Refresh()
  Core.Say("Mount button: always " .. pick.name .. ". /nock mount auto for the fastest.")
end

function M:Report()
  M.Find()
  local m = M.Pick()
  local lines = {}
  if m then
    lines[#lines + 1] = "Mount button: " .. m.name .. " (" .. SpeedText(m) .. ")."
  else
    lines[#lines + 1] = "Mount button: no mount found yet."
  end
  lines[#lines + 1] = "Click to mount, click again to dismount. Drag it with /nock unlock. /nock mount lists your mounts."
  return lines
end

function M:Init()
  M.Refresh()
end

-- Events -----------------------------------------------------------------------------------

local dirty
local function Soon()
  if dirty then
    return
  end
  dirty = true
  if C_Timer and C_Timer.After then
    C_Timer.After(0.2, function()
      dirty = nil
      M.Refresh()
    end)
  else
    dirty = nil
    M.Refresh()
  end
end

for _, ev in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "SPELLS_CHANGED",
  "NEW_MOUNT_ADDED", "MOUNT_JOURNAL_USABILITY_CHANGED", "COMPANION_LEARNED", "COMPANION_UNLEARNED", "GET_ITEM_INFO_RECEIVED" }) do
  Core.On(ev, "mount", Soon)
end
Core.On("BAG_UPDATE", "mount", Soon)
for _, ev in ipairs({ "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
  "SPELL_UPDATE_COOLDOWN", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED" }) do
  -- "core": also runs while the button is switched off, so a hide made in
  -- combat still happens when the fight ends.
  Core.On(ev, (ev == "PLAYER_REGEN_ENABLED") and "core" or "mount", function(event)
    if event == "PLAYER_REGEN_ENABLED" then
      M.Refresh()
    elseif event == "PLAYER_REGEN_DISABLED" then
      Paint()
    else
      Paint()
    end
  end)
end
-- Indoors has no event of its own on every client: a slow check, display only.
Core.Every("mount", 1.0, function()
  if holder and holder:IsShown() then
    Paint()
  end
end)
