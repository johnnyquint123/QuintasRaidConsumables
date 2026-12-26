-- Quinta's Raid Consumables
-- The buff bar (/qrc buffs, or the Buff bar button in the window): one button for each item on
-- your list that's ticked (short buffs and potions too). Click a button to use the item (weapon buffs: left-click
-- puts it on your main hand, right-click on your off hand). Each button shows how long its
-- buff has left, so you can see what to refresh during the raid; the number in the corner is
-- how many you carry. The timer shows while the buff is on you (gold under 5 minutes). No
-- borders: the icon fills the button, zoomed in as far as the Icon zoom setting says.
--
-- In combat the game hides most buff details from addons, so the bar keeps counting down from
-- what it last saw, and notes when you use one of the items yourself. The buttons can't be
-- added, moved or hidden in combat: changes to the list show up once combat ends.
--
-- Its own settings page (Buff bar, under the addon's settings, or the cog on the bar): buttons
-- per row, rows, spacing, scale, opacity, title, background, which way rows grow. Unlocked, the
-- whole bar can be dragged (the buttons don't click then); it locks itself when combat starts.

local _, QPP = ...

local SIZE, HEAD_H, PAD = 36, 14, 4
-- settings and their defaults (font "default" = the game's own number font)
local DEFAULTS = { perRow = 10, rows = 0, spacing = 4, scale = 1, alpha = 1, title = true,
                   background = true, growUp = false, locked = true,
                   hideBuffed = true, showAt = 3, groupRows = true,
                   font = "default", outline = "OUTLINE", timerSize = 14, countSize = 12,
                   iconZoom = 0, strata = "MEDIUM" }
local WARN = 5 * 60                      -- seconds left that count as "refresh soon"
local MAIN_HAND, OFF_HAND = 16, 17

local bar, head, closeButton, mover, titleText
local buttons = {}
local preview = false   -- shown while its settings page is open, so you see what you change
local signature                          -- the item IDs the buttons were made for
local buildPending, showPending = false, false
local known = {}                         -- [key] = { expires = GetTime() clock, total = seconds }
local itemSpells = {}                    -- [itemID] = spellID (false: none)
local lastWeapon, lastWeaponAt = {}, {}  -- [slot] = itemID last put on that hand from the bar, and when
local LEARN_WITHIN = 20                  -- seconds after a click that a new weapon buff counts as that item's

local function Readable(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end

local function Opts()
    QPP.db.buffBar = QPP.db.buffBar or {}
    return QPP.db.buffBar
end

local function Opt(key)
    local v = Opts()[key]
    if v == nil then return DEFAULTS[key] end
    return v
end

local function ItemSpell(id)
    local s = itemSpells[id]
    if s == nil then
        local ok, _, spellID = pcall(C_Item.GetItemSpell, id)
        s = (ok and Readable(spellID) and spellID) or false
        if s then itemSpells[id] = s end   -- not cached when false: the item may not be loaded yet
    end
    return s or nil
end

local function IsWeapon(entry) return QPP:ConsumableSection(entry) == "weapon" end

-- food you eat for a Well Fed buff (its use is the eating, the buff comes after): known by
-- its description, which says you become well fed. Drinks like Rumsey Rum give their own buff.
local eatsForBuff = {}
local wellFedText
local function EatsForBuff(id)
    if eatsForBuff[id] ~= nil then return eatsForBuff[id] end
    local spellID = ItemSpell(id)
    if not (spellID and C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellName) then return false end
    if not wellFedText then
        local name = C_Spell.GetSpellName(19705)   -- Well Fed
        if not Readable(name) then return false end
        wellFedText = name:lower()
    end
    local desc = C_Spell.GetSpellDescription(spellID)
    if not Readable(desc) or desc == "" then return false end   -- not loaded yet: ask again later
    eatsForBuff[id] = desc:lower():find(wellFedText, 1, true) ~= nil
    return eatsForBuff[id]
end

-- the items for the bar: everything on your list that's ticked (unticked ones aren't on
-- the bar), by category in the window's order (flasks,
-- elixirs, potions, protection potions, food, weapon buffs, ...); in a category, the window's
-- own order: yours when it's sorted "Your order", otherwise by name (the bar doesn't follow
-- the number columns, or its buttons would keep moving)
local HaveOrOn   -- set further down: do you carry it, or is its buff on you?

local function BarItems()
    local list, order = {}, {}
    for i, sec in ipairs(QPP.consSections) do order[sec.key] = i end
    local byName = QPP:GetConsSort() ~= "manual"
    for i, e in ipairs(QPP:GetConsumables()) do
        -- every ticked item you carry (short buffs and ones with no buff too), and ones whose
        -- buff is still on you after you used the last one; not ones you don't have
        if not e.skip and (not HaveOrOn or HaveOrOn(e)) then
            list[#list + 1] = { entry = e, pos = i, sec = order[QPP:ConsumableSection(e)] or 99,
                                name = byName and strlower(QPP:ConsumableInfo(e.id) or "") or nil }
        end
    end
    table.sort(list, function(a, b)
        if a.sec ~= b.sec then return a.sec < b.sec end
        if byName and a.name ~= b.name then return a.name < b.name end
        return a.pos < b.pos
    end)
    local out = {}
    for _, x in ipairs(list) do out[#out + 1] = x.entry end
    return out
end

---------------------------------------------------------------------------
-- How long a buff has left (seconds; 0 = not on you; nil = can't tell)
---------------------------------------------------------------------------
-- food buffs that aren't called Well Fed (Grilled Squid, Nightfin Soup, Runn Tum Tuber Surprise,
-- Blessed Sunfruit and its juice)
local FOOD_AURAS = { 18192, 18194, 22730, 18125, 18141 }
local WELL_FED = 19705

local function FromAura(aura)
    if aura == nil then return 0 end
    if not Readable(aura) or type(aura) ~= "table" then return nil end
    local exp, dur = aura.expirationTime, aura.duration
    if not (Readable(exp) and Readable(dur)) then return nil end
    if exp == 0 then return math.huge, 0 end   -- no end
    return math.max(0, exp - GetTime()), dur
end

local function AuraBySpell(spellID)
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
    if not ok then return nil end
    return FromAura(aura)
end

local wellFedName
local function FoodBuff()
    local best, bestTotal
    for _, spellID in ipairs(FOOD_AURAS) do
        local left, total = AuraBySpell(spellID)
        if left == nil then return nil end
        if left > 0 then best, bestTotal = left, total end
    end
    if best then return best, bestTotal end
    if not wellFedName and C_Spell and C_Spell.GetSpellName then
        local name = C_Spell.GetSpellName(WELL_FED)
        if Readable(name) then wellFedName = name end
    end
    if wellFedName and C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", wellFedName, "HELPFUL")
        if not ok then return nil end
        return FromAura(aura)
    end
    return 0
end

-- main hand / off hand temporary enchant: seconds left (0 = none), or nil
local function WeaponEnchant(slot)
    if not GetWeaponEnchantInfo then return nil end
    local ok, hasMH, mhExp, _, mhID, hasOH, ohExp, _, ohID = pcall(GetWeaponEnchantInfo)
    if not ok then return nil end
    local has, exp, enchantID
    if slot == MAIN_HAND then has, exp, enchantID = hasMH, mhExp, mhID else has, exp, enchantID = hasOH, ohExp, ohID end
    if not (Readable(has) and Readable(exp)) then return nil end
    if not has then return 0 end
    return (exp or 0) / 1000, Readable(enchantID) and enchantID or nil
end

-- On the bar: you carry it, or its buff is still on you (so its timer still shows after you
-- used your last one)
HaveOrOn = function(e)
    local charges = QPP:ConsumableCharges(e.id)
    local count = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(e.id, false, charges > 1) or 0
    if count > 0 then return true end
    local k = known[IsWeapon(e) and ("weapon" .. e.id) or e.id]
    if k and k.expires and k.expires > GetTime() then return true end
    if IsWeapon(e) then
        local map = Opts().enchantItem
        for _, slot in ipairs({ MAIN_HAND, OFF_HAND }) do
            local left, enchantID = WeaponEnchant(slot)
            if left and left > 0 and enchantID and map and map[enchantID] == e.id then return true end
        end
        return false
    end
    local spellID = ItemSpell(e.id)
    local left = spellID and AuraBySpell(spellID)
    return left ~= nil and left > 0
end

-- seconds left for a button (0 = off), total seconds (for the swipe), hand (weapons)
-- seconds left of an item's own buff (0 = off), and its total; remembered for when the game
-- stops telling us (combat)
local function ItemRemaining(id, now)
    local left, total
    local spellID = ItemSpell(id)
    if spellID then left, total = AuraBySpell(spellID) end
    if EatsForBuff(id) and left == 0 then left, total = FoodBuff() end
    if left ~= nil and not (left == 0 and InCombatLockdown()) then
        -- seen for sure
        if left > 0 and left ~= math.huge then
            known[id] = { expires = now + left, total = (total and total > 0) and total or left }
        else
            known[id] = nil
        end
        return left, total
    end
    local k = known[id]
    if k and k.expires > now then return k.expires - now, k.total end
    return 0
end

local function Remaining(b)
    local e = b.entry
    local now = GetTime()
    if b.isWeapon then
        local key = "weapon" .. e.id
        local unreadable = false
        for _, slot in ipairs({ MAIN_HAND, OFF_HAND }) do
            local left, enchantID = WeaponEnchant(slot)
            if left == nil then
                unreadable = true
            elseif left > 0 then
                -- which of your weapon items is on that hand: the one whose buff it's known to be,
                -- else the one you last put on from the bar (and if you have just one, that one)
                local map = Opts().enchantItem
                local learned = enchantID and map and map[enchantID]
                local recent = lastWeapon[slot] and now - (lastWeaponAt[slot] or 0) < LEARN_WITHIN
                if enchantID and not learned and recent then
                    -- the buff you just put on from the bar: remember which item gives it
                    local o = Opts()
                    o.enchantItem = o.enchantItem or {}
                    o.enchantItem[enchantID] = lastWeapon[slot]
                    learned = lastWeapon[slot]
                end
                local on = learned or lastWeapon[slot]
                if on == e.id or (on == nil and bar.weaponCount == 1) then
                    local total = math.max((QPP:ConsumableDuration(e.id) or 30) * 60, left)
                    known[key] = { expires = now + left, total = total }
                    return left, total, slot
                end
            end
        end
        if unreadable then
            local k = known[key]
            if k and k.expires > now then return k.expires - now, k.total end
        else
            known[key] = nil
        end
        return 0
    end
    local left, total = ItemRemaining(e.id, now)
    -- flasks share one timer: any flask on you counts for every flask button
    local st = QPP.stacking and QPP.stacking[e.id]
    if st and st.group == "flask" and left ~= math.huge then
        for id, other in pairs(QPP.stacking) do
            if id ~= e.id and other.group == "flask" then
                local l, t = ItemRemaining(id, now)
                if l and l > (left or 0) and l ~= math.huge then left, total = l, t end
            end
        end
    end
    return left, total
end

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------
local function Clock(seconds)
    if seconds == math.huge then return "" end
    if seconds >= 3600 then return ("%dh%02d"):format(math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)) end
    if seconds >= 600 then return ("%dm"):format(math.floor(seconds / 60 + 0.5)) end
    return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

---------------------------------------------------------------------------
-- Fonts: the game's, Blizzard's others, EllesmereUI's, and any LibSharedMedia has
---------------------------------------------------------------------------
local BLIZZARD_FONTS = {
    { key = "friz",     label = "Friz Quadrata", path = "Fonts\\FRIZQT__.TTF" },
    { key = "arialn",   label = "Arial Narrow",  path = "Fonts\\ARIALN.TTF" },
    { key = "skurri",   label = "Skurri",        path = "Fonts\\SKURRI.TTF" },
    { key = "morpheus", label = "Morpheus",      path = "Fonts\\MORPHEUS.TTF" },
}

local function SharedMedia() return LibStub and LibStub("LibSharedMedia-3.0", true) end

local function EUIFont()
    if not (type(EllesmereUI) == "table" and EllesmereUI.GetFontPath) then return nil end
    local ok, path = pcall(EllesmereUI.GetFontPath)
    return ok and type(path) == "string" and path or nil
end

-- { key, label, path } for the settings page
function QPP:BuffBarFonts()
    local list, seen = { { key = "default", label = "Game default" } }, {}
    if EUIFont() then list[#list + 1] = { key = "eui", label = "EllesmereUI's font" } end
    for _, f in ipairs(BLIZZARD_FONTS) do
        list[#list + 1] = f
        seen[f.path:lower()] = true
    end
    local lsm = SharedMedia()
    if lsm and lsm.List then
        local more = {}
        for _, name in ipairs(lsm:List("font") or {}) do
            local ok, path = pcall(lsm.Fetch, lsm, "font", name, true)
            if ok and type(path) == "string" and not seen[path:lower()] then
                seen[path:lower()] = true
                more[#more + 1] = { key = "lsm:" .. name, label = name, path = path }
            end
        end
        table.sort(more, function(a, b) return a.label:lower() < b.label:lower() end)
        for _, f in ipairs(more) do list[#list + 1] = f end
    end
    return list
end

-- the chosen font's file; nil = the game's own
local function FontFile()
    local key = Opt("font")
    if key == "default" then return nil end
    if key == "eui" then return EUIFont() end
    local name = key:match("^lsm:(.+)$")
    if name then
        local lsm = SharedMedia()
        if not lsm then return nil end
        local ok, path = pcall(lsm.Fetch, lsm, "font", name, true)
        return ok and type(path) == "string" and path or nil
    end
    for _, f in ipairs(BLIZZARD_FONTS) do if f.key == key then return f.path end end
end

-- a font string in the chosen font; anything that fails keeps the game's font object
local function SetFont(fs, object, size, flags)
    if not (fs and object and object.GetFont) then return end
    local objFile, objSize, objFlags = object:GetFont()
    local file = FontFile() or objFile
    local ok, result = pcall(fs.SetFont, fs, file, size or objSize, flags or objFlags or "")
    if not ok or result == false then fs:SetFontObject(object) end
end

-- Icon zoom (setting, 0-40%): how much of the icon's edge is cut off. 0 cuts just the game's
-- own frame line around item icons.
local function ApplyZoom(b)
    local z = math.max(0, math.min(40, tonumber(Opt("iconZoom")) or 0))
    if b.zoom == z then return end
    b.zoom = z
    local inset = 0.08 + z / 100 * 0.5
    b.icon:SetTexCoord(inset, 1 - inset, inset, 1 - inset)
end

local function ApplyFonts(b)
    local outline = Opt("outline")
    SetFont(b.time, NumberFontNormal, Opt("timerSize"), outline)
    SetFont(b.count, NumberFontNormalSmall, Opt("countSize"), outline)
end

---------------------------------------------------------------------------
-- Hiding a button while its buff is up (back when it has "showAt" minutes left)
---------------------------------------------------------------------------
-- Buttons can't be shown or hidden in combat, so before combat every one is shown and the
-- buffed ones are made invisible instead; in combat they turn visible again when the buff
-- runs low. Each button keeps its place, so nothing moves under your mouse.
local function Hiding() return Opt("hideBuffed") and Opt("locked") and not preview end

local function SetVisible(b)
    if not b.entry or b.overflow then return end
    local hide = Hiding() and b.buffed
    if InCombatLockdown() then
        if b:IsShown() then b:SetAlpha(hide and 0 or 1) end
        return
    end
    b:SetAlpha(1)
    if hide then
        if b:IsShown() then b:Hide() end
    elseif not b:IsShown() then
        b:Show()
    end
end

local function UpdateButton(b)
    local e = b.entry
    if not e then return end
    local name, _, icon = QPP:ConsumableInfo(e.id)
    b.icon:SetTexture(icon)
    local charges = QPP:ConsumableCharges(e.id)
    local count = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(e.id, false, charges > 1)) or 0
    b.count:SetText(count)
    if count > 0 then b.count:SetTextColor(1, 1, 1) else b.count:SetTextColor(1, 0.3, 0.3) end
    b.icon:SetDesaturated(count == 0)
    local left, total = Remaining(b)
    b.left = left
    b.buffed = left ~= nil and left > Opt("showAt") * 60
    SetVisible(b)
    if left and left > 0 then
        b.time:SetText(Clock(left))
        if left ~= math.huge and total and total > 0 then
            b.cooldown:SetCooldown(GetTime() - (total - left), total)
        else
            b.cooldown:Clear()
        end
        -- on you: the timer turns gold when it's running low
        if left < WARN then b.time:SetTextColor(1, 0.82, 0) else b.time:SetTextColor(1, 1, 1) end
    else
        -- not on you: no timer
        b.time:SetText("")
        b.cooldown:Clear()
    end
    b.name = name
end

local function ShowTooltip(b)
    if not b.entry then return end
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOMRIGHT")
    pcall(GameTooltip.SetItemByID, GameTooltip, b.entry.id)
    GameTooltip:AddLine(" ")
    if b.isWeapon then
        GameTooltip:AddLine("Left-click: main hand. Right-click: off hand.", 0.4, 0.8, 1)
    else
        GameTooltip:AddLine("Click to use.", 0.4, 0.8, 1)
    end
    if b.left and b.left > 0 and b.left ~= math.huge then
        GameTooltip:AddLine(("Buff: %s left"):format(Clock(b.left)), 1, 1, 1)
    elseif b.left == 0 then
        GameTooltip:AddLine("Buff: not on you", 1, 0.3, 0.3)
    end
    GameTooltip:Show()
end

-- Pressing a button: its icon squeezes in a little and springs back (the background stays
-- still). What moves is a plain
-- frame holding the icon; the secure button that does the click stays put, so this works in
-- combat too.
local function PressAnimation(art)
    if not art.CreateAnimationGroup then return end
    local ag = art:CreateAnimationGroup()
    local function step(order, from, to, dur, smooth)
        local a = ag:CreateAnimation("Scale")
        a:SetOrder(order)
        a:SetDuration(dur)
        a:SetOrigin("CENTER", 0, 0)
        if a.SetScaleFrom and a.SetScaleTo then
            a:SetScaleFrom(from, from)
            a:SetScaleTo(to, to)
        else
            a:SetScale(to / from, to / from)   -- older API: relative to the step before
        end
        if a.SetSmoothing then a:SetSmoothing(smooth) end
    end
    step(1, 1, 0.82, 0.06, "OUT")     -- squeeze
    step(2, 0.82, 1.03, 0.09, "OUT")  -- spring a touch past
    step(3, 1.03, 1, 0.07, "IN_OUT")  -- settle
    return ag
end

local function MakeButton(i)
    local b = CreateFrame("Button", nil, bar, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    b:RegisterForClicks("AnyUp", "AnyDown")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.6)
    -- the icon and its timer swipe: what the press animation moves
    local art = CreateFrame("Frame", nil, b)
    art:SetAllPoints()
    b.art = art
    b.icon = art:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.cooldown = CreateFrame("Cooldown", nil, art, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints()
    b.cooldown:SetReverse(true)
    if b.cooldown.SetHideCountdownNumbers then b.cooldown:SetHideCountdownNumbers(true) end
    if b.cooldown.SetDrawEdge then b.cooldown:SetDrawEdge(false) end
    local textHolder = CreateFrame("Frame", nil, b)
    textHolder:SetAllPoints()
    textHolder:SetFrameLevel(b.cooldown:GetFrameLevel() + 2)
    -- a soft light over the button while the mouse is on it
    b.hover = textHolder:CreateTexture(nil, "BACKGROUND")
    b.hover:SetAllPoints()
    b.hover:SetColorTexture(1, 1, 1, 0.15)
    b.hover:SetBlendMode("ADD")
    b.hover:Hide()
    b.time = textHolder:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.time:SetPoint("CENTER", 0, 0)
    b.count = textHolder:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.press = PressAnimation(art)
    b:HookScript("OnMouseDown", function(self)
        if self.press then self.press:Stop(); self.press:Play() end
    end)
    b:HookScript("OnEnter", function(self) self.hover:Show(); ShowTooltip(self) end)
    b:HookScript("OnLeave", function(self) self.hover:Hide(); GameTooltip:Hide() end)
    -- note which hand a weapon buff went on (the click itself is the game's)
    b:HookScript("PostClick", function(self, mouse)
        if self.isWeapon and self.entry then
            local slot = mouse == "RightButton" and OFF_HAND or MAIN_HAND
            lastWeapon[slot], lastWeaponAt[slot] = self.entry.id, GetTime()
        end
    end)
    buttons[i] = b
    return b
end

-- Where each item goes: slots[i] = { row, col } (nil: doesn't fit), and the rows and columns
-- used. Rows of "buttons per row"; each category starts a new row (setting); with a set
-- number of rows, what doesn't fit is left off.
local function Slots(entries)
    local per, maxRows, group = Opt("perRow"), Opt("rows"), Opt("groupRows")
    local slots, row, col, lastSec = {}, 0, 0, nil
    local usedRows, usedCols, fits = 0, 0, 0
    for i, e in ipairs(entries) do
        local sec = QPP:ConsumableSection(e)
        if col >= per or (group and col > 0 and sec ~= lastSec) then row, col = row + 1, 0 end
        lastSec = sec
        if maxRows == 0 or row < maxRows then
            slots[i] = { row, col }
            fits = fits + 1
            usedRows, usedCols = math.max(usedRows, row + 1), math.max(usedCols, col + 1)
        end
        col = col + 1
    end
    return slots, usedRows, usedCols, fits
end

-- the n buttons in their slots (bar.hidden: how many don't fit). Rows grow down from the
-- title, or up from the bottom.
local function Layout(n)
    local gap = Opt("spacing")
    local entries = {}
    for i = 1, n do entries[i] = buttons[i] and buttons[i].entry end
    local slots, usedRows, usedCols, fits = Slots(entries)
    local cols, rows = math.max(1, usedCols), math.max(1, usedRows)
    local top = Opt("title") and HEAD_H or PAD
    bar:SetSize(cols * SIZE + (cols - 1) * gap + 2 * PAD, top + rows * SIZE + (rows - 1) * gap + PAD)
    local up = Opt("growUp")
    for i = 1, n do
        local b = buttons[i]
        if b and b.entry then
            b.overflow = slots[i] == nil
            if not b.overflow then
                local row, col = slots[i][1], slots[i][2]
                local x = PAD + col * (SIZE + gap)
                b:ClearAllPoints()
                if up then
                    b:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", x, PAD + row * (SIZE + gap))
                else
                    b:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -(top + row * (SIZE + gap)))
                end
                SetVisible(b)   -- shown, unless its buff is up
            else
                b:Hide()
            end
        end
    end
    bar.hidden = n - fits
end

---------------------------------------------------------------------------
-- The bar
---------------------------------------------------------------------------
-- Where it is: the corner it grows from (top left, or bottom left when rows grow up), in
-- screen units at the bar's own scale, so adding rows never moves the rest
local function Anchor() return Opt("growUp") and "BOTTOMLEFT" or "TOPLEFT" end

local function SavePosition()
    local x = bar:GetLeft()
    local y = Opt("growUp") and bar:GetBottom() or bar:GetTop()
    if not (x and y) then return end
    local o = Opts()
    o.pos = { Anchor(), math.floor(x + 0.5), math.floor(y + 0.5) }
    o.point = nil   -- the older way of saving it
    bar:ClearAllPoints()
    bar:SetPoint(o.pos[1], UIParent, "BOTTOMLEFT", o.pos[2], o.pos[3])
end

local function PlaceBar()
    local o = Opts()
    bar:ClearAllPoints()
    if o.pos then
        bar:SetPoint(o.pos[1], UIParent, "BOTTOMLEFT", o.pos[2], o.pos[3])
    elseif o.point then
        bar:SetPoint(o.point[1], UIParent, o.point[2], o.point[3], o.point[4])
    else
        bar:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
    end
end

-- the look: title, background, opacity, scale (keeping the bar where it is on screen)
local function ApplyLook()
    head:SetShown(Opt("title"))
    SetFont(titleText, GameFontNormalSmall)
    -- the unlocked bar's texts in the bar's font too
    SetFont(mover.text, GameFontHighlightSmall)
    SetFont(mover.matchW.text, GameFontHighlightSmall)
    SetFont(mover.matchH.text, GameFontHighlightSmall)
    local lock = Opts().matchLock
    mover.matchW.text:SetText(lock and lock.which == "width" and "|cff40ff40Width matched|r" or "Match width")
    mover.matchH.text:SetText(lock and lock.which == "height" and "|cff40ff40Height matched|r" or "Match height")
    bar.bg:SetShown(Opt("background"))
    bar:SetAlpha(Opt("alpha"))
    local scale = Opt("scale")
    if math.abs(bar:GetScale() - scale) > 0.001 then
        local old = bar:GetScale()
        local x = bar:GetLeft()
        local y = Opt("growUp") and bar:GetBottom() or bar:GetTop()
        bar:SetScale(scale)
        if x and y then
            local o = Opts()
            -- not rounded: rounding to whole units at the new size moved the bar a little each
            -- time the size changed (a matched bar changes size whenever items come and go)
            o.pos = { Anchor(), x * old / scale, y * old / scale }
            o.point = nil
            PlaceBar()
        end
    end
end

local function StartMove()
    if InCombatLockdown() or Opt("locked") then return end
    bar:StartMoving()
end

local function StopMove()
    bar:StopMovingOrSizing()
    SavePosition()
end

local function MakeBar()
    bar = CreateFrame("Frame", "QuintasRaidConsumablesBuffBar", UIParent)
    bar:SetFrameStrata(QPP:BuffBarStrata())
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0, 0, 0, 0.35)
    bar:SetScale(Opt("scale"))
    PlaceBar()

    head = CreateFrame("Frame", nil, bar)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(HEAD_H)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", StartMove)
    head:SetScript("OnDragStop", StopMove)
    head:SetScript("OnMouseUp", function(_, mouse)
        if mouse == "RightButton" then QPP:SetBuffBarLocked(not Opt("locked")) end
    end)
    head:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Raid buffs")
        GameTooltip:AddLine(Opt("locked") and "Right-click to unlock and move it." or "Drag to move. Right-click to lock.", 1, 1, 1, true)
        GameTooltip:AddLine("The cog opens its settings. /qrc buffs shows or hides the bar.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    head:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local title = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("LEFT", 4, 0)
    title:SetText("Raid buffs")
    titleText = title
    do local r, g, b = QPP:Accent(); title:SetTextColor(r, g, b) end
    QPP:WhenSkinned(function() local r, g, b = QPP:Accent(); title:SetTextColor(r, g, b) end)
    bar.empty = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    bar.empty:SetPoint("TOPLEFT", 6, -(HEAD_H + 2))
    bar.empty:SetText("Nothing ticked on your list in your bags.")

    closeButton = CreateFrame("Button", nil, head)
    closeButton:SetSize(14, 14)
    closeButton:SetPoint("RIGHT", -2, 0)
    local x = closeButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    x:SetPoint("CENTER")
    x:SetText("x")
    closeButton:SetScript("OnClick", function() QPP:SetBuffBarShown(false) end)
    local cog = CreateFrame("Button", nil, head)
    cog:SetSize(12, 12)
    cog:SetPoint("RIGHT", closeButton, "LEFT", -3, 0)
    cog:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
    cog:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    cog:SetScript("OnClick", function() QPP:OpenBuffBarSettings() end)

    -- unlocked: a cover over the whole bar to drag it by (the buttons don't click meanwhile)
    mover = CreateFrame("Frame", nil, bar)
    mover:SetAllPoints()
    mover:SetFrameLevel(bar:GetFrameLevel() + 20)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    mover.tint = mover:CreateTexture(nil, "OVERLAY")
    mover.tint:SetAllPoints()
    local r, g, b = QPP:Accent()
    mover.tint:SetColorTexture(r, g, b, 0.35)
    QPP:WhenSkinned(function() local r2, g2, b2 = QPP:Accent(); mover.tint:SetColorTexture(r2, g2, b2, 0.35) end)
    mover.text = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mover.text:SetPoint("CENTER")
    mover.text:SetText("Drag to move\nRight-click to lock")
    mover:SetScript("OnDragStart", StartMove)
    mover:SetScript("OnDragStop", StopMove)
    mover:SetScript("OnMouseUp", function(_, mouse)
        if mouse == "RightButton" then QPP:SetBuffBarLocked(true) end
    end)
    -- Match width / Match height (like EllesmereUI's): pick another part of your screen and the
    -- bar is sized to it (its Size setting changes)
    local function MatchButton(label, which)
        local b = CreateFrame("Button", nil, mover)
        b:SetSize(84, 16)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.bg:SetColorTexture(0, 0, 0, 0.75)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.text:SetPoint("CENTER")
        b.text:SetText(label)
        b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(_, mouse)
            if mouse == "RightButton" then QPP:ClearBuffBarMatch() else QPP:StartBuffBarMatch(which) end
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(label)
            GameTooltip:AddLine(("Then click something on your screen: the bar gets its %s. It picks the whole thing (an action bar, not one button); the mouse wheel steps down to smaller parts and back. Right-click or Esc cancels."):format(which), 1, 1, 1, true)
            GameTooltip:AddLine(("Once matched, the bar keeps that %s when you add or remove items. Right-click this button, or move the Size slider, to stop."):format(which), 0.4, 0.8, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    mover.matchW = MatchButton("Match width", "width")
    mover.matchW:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 2)
    mover.matchH = MatchButton("Match height", "height")
    mover.matchH:SetPoint("LEFT", mover.matchW, "RIGHT", 4, 0)
    mover:SetShown(not Opt("locked"))

    bar.elapsed = 0
    bar:SetScript("OnUpdate", function(self, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed < 0.25 then return end
        self.elapsed = 0
        for i = 1, self.count or 0 do UpdateButton(buttons[i]) end
    end)
    bar:Hide()
end

-- what the buttons depend on: the items, in order, and which are weapon buffs
local function Signature(items)
    local parts = {}
    for i, e in ipairs(items) do parts[i] = e.id .. (IsWeapon(e) and "w" or "") end
    return table.concat(parts, ",")
end

-- (re)make the buttons for the current list; out of combat only
local function Build()
    if InCombatLockdown() then buildPending = true; return end
    buildPending = false
    if not bar then MakeBar() end
    bar:SetFrameStrata(QPP:BuffBarStrata())
    local items = BarItems()
    bar.weaponCount = 0
    for _, e in ipairs(items) do if IsWeapon(e) then bar.weaponCount = bar.weaponCount + 1 end end
    for i, e in ipairs(items) do
      -- one button going wrong doesn't stop the rest (and it's written to the log)
      local ok, err = pcall(function()
        local b = buttons[i] or MakeButton(i)
        b.entry = e
        b.isWeapon = IsWeapon(e)
        if b.isWeapon then
            -- the item, then the hand it goes on (the same as a /use macro)
            b:SetAttribute("type", "macro")
            b:SetAttribute("item", nil)
            b:SetAttribute("unit", nil)
            b:SetAttribute("macrotext1", ("/use item:%d\n/use %d"):format(e.id, MAIN_HAND))
            b:SetAttribute("macrotext2", ("/use item:%d\n/use %d"):format(e.id, OFF_HAND))
        else
            b:SetAttribute("type", "item")
            b:SetAttribute("item", "item:" .. e.id)
            b:SetAttribute("macrotext1", nil)
            b:SetAttribute("macrotext2", nil)
            -- things you can use on someone else (jujus) go on you; the rest need no unit
            local ranged = C_Item and C_Item.ItemHasRange and C_Item.ItemHasRange(e.id)
            b:SetAttribute("unit", ranged and "player" or nil)
        end
        b.overflow = false
        ApplyFonts(b)
        ApplyZoom(b)
        UpdateButton(b)   -- also hides it if its buff is up
      end)
      if not ok and QPP.Trace then QPP:Trace("buff bar button %d (item %s) failed: %s", i, tostring(e.id), tostring(err)) end
    end
    for i = #items + 1, #buttons do
        buttons[i].entry = nil
        buttons[i]:Hide()
    end
    bar.count = #items
    bar.empty:SetShown(#items == 0)
    bar.empty:ClearAllPoints()
    bar.empty:SetPoint("TOPLEFT", 6, -((Opt("title") and HEAD_H or PAD) + 2))
    Layout(#items)
    if #items == 0 then bar:SetSize(math.max(bar:GetWidth(), 250), math.max(bar:GetHeight(), (Opt("title") and HEAD_H or PAD) + 20)) end
    -- matched to another frame's width or height: the Size follows, so adding or removing
    -- items keeps that width (or height)
    local lock = Opts().matchLock
    if lock and #items > 0 then
        local dim = lock.which == "height" and bar:GetHeight() or bar:GetWidth()
        if dim and dim > 0 then
            local scale = math.max(0.5, math.min(2, lock.size / dim))
            scale = math.floor(scale * 1000 + 0.5) / 1000
            if scale ~= Opts().scale and QPP.Trace then
                QPP:Trace("buff bar %s kept at %.0f: %d buttons, size %.3f -> %.3f", lock.which, lock.size, #items, Opts().scale or 1, scale)
            end
            Opts().scale = scale
        end
    end
    ApplyLook()
    -- only now: if anything above stopped half way, the next check builds the bar again
    signature = Signature(items)
end

local function Wanted()
    local o = Opts()
    if preview or not Opt("locked") then return true end
    if not o.shown then return false end
    -- nothing ticked in your bags: no bar (it comes back when you carry something)
    if #BarItems() == 0 then return false end
    if o.raidOnly then
        local _, kind = IsInInstance()
        return kind == "raid"
    end
    return true
end

-- show or hide as the settings say; out of combat only
local function Apply()
    if InCombatLockdown() then showPending = true; return end
    showPending = false
    if Wanted() then
        Build()
        bar:Show()
        -- anchored by the corner it grows from (from now on, or again after that changed)
        local pos = Opts().pos
        if not pos or pos[1] ~= Anchor() then SavePosition() end
    elseif bar then
        bar:Hide()
    end
end

---------------------------------------------------------------------------
-- Settings (the Buff bar settings page)
---------------------------------------------------------------------------
function QPP:BuffBarOption(key) return Opt(key) end

-- The layer the bar is drawn on (above or below other windows); Medium by default
QPP.STRATAS = { { "BACKGROUND", "Background (lowest)" }, { "LOW", "Low" }, { "MEDIUM", "Medium" },
    { "HIGH", "High" }, { "DIALOG", "Dialog" }, { "FULLSCREEN", "Fullscreen" },
    { "FULLSCREEN_DIALOG", "Fullscreen dialog" }, { "TOOLTIP", "Topmost" } }
function QPP:BuffBarStrata()
    local want = Opt("strata")
    for _, st in ipairs(self.STRATAS) do if st[1] == want then return want end end
    return DEFAULTS.strata
end

function QPP:SetBuffBarOption(key, value)
    local o = Opts()
    if key == "scale" then o.matchLock = nil end   -- you set the Size yourself: no longer matched
    if key == "growUp" and bar and not InCombatLockdown() then
        o.growUp = value
        SavePosition()   -- same place on screen, now held by the other corner
    else
        o[key] = value
    end
    if InCombatLockdown() then
        buildPending = true
        if bar and key == "alpha" then bar:SetAlpha(Opt("alpha")) end
        return
    end
    if bar and bar:IsShown() then Build() end
end

-- how many buttons the bar has room for, and how many items it has
function QPP:BuffBarFit()
    local items = BarItems()
    local _, _, _, fits = Slots(items)
    return fits, #items
end

---------------------------------------------------------------------------
-- Matching the bar's width or height to another frame (unlocked bar: Match width / Match
-- height). A see-through layer over the screen shows the frame under your mouse with its name
-- and size; the mouse wheel steps out to the bigger frames around it (and back in). Click to
-- take it: the bar's Size is set so its width (or height) on screen equals that frame's.
-- Right-click or Esc cancels; combat cancels too.
---------------------------------------------------------------------------
local picker
local pick = { list = nil, depth = 1, which = nil }   -- what the picker is on
local MIN_SCALE, MAX_SCALE = 0.5, 2

-- every visible frame under the mouse, smallest first (not the whole screen, not the bar).
-- It only looks down the frames the mouse is over (and into size-less holders, which can hold
-- buttons outside themselves), not at every frame in the game.
local function FramesUnderMouse()
    local list = {}
    local sw, sh = UIParent:GetWidth() * UIParent:GetEffectiveScale(), UIParent:GetHeight() * UIParent:GetEffectiveScale()
    local seen = 0
    local function Visit(f, depth)
        if depth > 20 or seen > 4000 then return end
        local ok, kids = pcall(function() return { f:GetChildren() } end)
        if not ok then return end
        for _, c in ipairs(kids) do
            seen = seen + 1
            if c ~= bar and c ~= picker then
                local okV, visible, over, w, h, sc = pcall(function()
                    if (c.IsForbidden and c:IsForbidden()) or not c:IsVisible() then return false end
                    return true, c:IsMouseOver(), c:GetWidth(), c:GetHeight(), c:GetEffectiveScale()
                end)
                if okV and visible and Readable(w) and Readable(h) and w and h then
                    local pw, ph = w * sc, h * sc
                    if over and pw >= 8 and ph >= 8 and pw * ph < sw * sh * 0.8 then
                        list[#list + 1] = { frame = c, w = pw, h = ph, area = pw * ph }
                    end
                    if over or pw < 8 or ph < 8 then Visit(c, depth + 1) end
                end
            end
        end
    end
    Visit(UIParent, 0)
    table.sort(list, function(a, b) return a.area < b.area end)
    return list
end

QPP.BuffBarFramesUnderMouse = function() return FramesUnderMouse() end   -- for checking

local function FrameLabel(f)
    local ok, name = pcall(function() return f.GetDebugName and f:GetDebugName() or f:GetName() end)
    name = ok and Readable(name) and name or nil
    return (name and name ~= "") and name or "(a frame with no name)"
end

local function PickerFont()
    if picker then SetFont(picker.label, GameFontHighlight) end
end

local function StopPicker()
    if not picker then return end
    picker:Hide()
    pick.list, pick.depth, pick.which = nil, 1, nil
end

-- pick.depth counts from the biggest frame (1, the whole thing) down to the smallest
local function PickerTarget()
    local list = pick.list
    if not list or #list == 0 then return nil end
    return list[math.max(1, #list - math.min(pick.depth, #list) + 1)]
end

local function ShowTarget()
    local t = PickerTarget()
    local box, label = picker.box, picker.label
    if not t then
        box:Hide()
        label:SetText(("Match %s: point at something and click it. Right-click or Esc cancels."):format(pick.which))
        return
    end
    local f = t.frame
    local scale = picker:GetEffectiveScale()
    box:ClearAllPoints()
    local ok = pcall(function()
        box:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", f:GetLeft() * f:GetEffectiveScale() / scale, f:GetBottom() * f:GetEffectiveScale() / scale)
    end)
    if not ok then box:Hide(); return end
    box:SetSize(t.w / scale, t.h / scale)
    box:Show()
    label:SetText(("%s  |cffffffff%d x %d|r\nClick: match its %s.  Wheel: bigger / smaller part (%d of %d).  Right-click or Esc: cancel.")
        :format(FrameLabel(f), math.floor(t.w / UIParent:GetEffectiveScale() + 0.5), math.floor(t.h / UIParent:GetEffectiveScale() + 0.5),
            pick.which, math.min(pick.depth, #pick.list), #pick.list))
end

local function ApplyMatch(t)
    if InCombatLockdown() then QPP:Print("The buff bar can't change size in combat."); return end
    local which = pick.which
    local barSize = which == "width" and bar:GetWidth() or bar:GetHeight()
    local now = barSize * bar:GetEffectiveScale()
    local want = which == "width" and t.w or t.h
    if not (now and now > 0) then return end
    local scale = Opt("scale") * want / now
    local clamped = math.max(MIN_SCALE, math.min(MAX_SCALE, scale))
    clamped = math.floor(clamped * 100 + 0.5) / 100
    -- kept: the size it matched, in screen units (the bar's Size follows it from now on)
    Opts().matchLock = { which = which, size = want / UIParent:GetEffectiveScale() }
    if QPP.Trace then QPP:Trace("buff bar %s matched to %s: %.0f", which, FrameLabel(t.frame), Opts().matchLock.size) end
    Opts().scale = clamped
    if bar:IsShown() then Build() end
    if QPP.RefreshBuffBarSettings then QPP:RefreshBuffBarSettings() end
    if scale < MIN_SCALE or scale > MAX_SCALE then
        QPP:Print(("Matching %s's %s needs a size of %d%%; the bar goes from %d%% to %d%%, so it's set to %d%%. Changing buttons per row or rows gets it closer.")
            :format(FrameLabel(t.frame), which, math.floor(scale * 100 + 0.5), math.floor(MIN_SCALE * 100), math.floor(MAX_SCALE * 100), math.floor(clamped * 100 + 0.5)))
    else
        QPP:Print(("Buff bar %s matched to %s (size %d%%)."):format(which, FrameLabel(t.frame), math.floor(clamped * 100 + 0.5)))
    end
end

local function MakePicker()
    picker = CreateFrame("Frame", nil, UIParent)
    picker:SetAllPoints(UIParent)
    picker:SetFrameStrata("TOOLTIP")
    picker:SetFrameLevel(9000)
    picker:EnableMouse(true)
    picker:EnableMouseWheel(true)
    picker:EnableKeyboard(true)
    local shade = picker:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.15)
    picker.box = CreateFrame("Frame", nil, picker)
    local fill = picker.box:CreateTexture(nil, "ARTWORK")
    fill:SetAllPoints()
    fill:SetColorTexture(0.2, 0.8, 1, 0.25)
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 },
                            { "TOPLEFT", "BOTTOMLEFT", 2, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 2, nil } }) do
        local t = picker.box:CreateTexture(nil, "OVERLAY")
        t:SetPoint(side[1]); t:SetPoint(side[2])
        if side[3] then t:SetWidth(side[3]) else t:SetHeight(side[4]) end
        t:SetColorTexture(0.2, 0.8, 1, 1)
    end
    local plate = CreateFrame("Frame", nil, picker)
    plate:SetPoint("TOP", UIParent, "TOP", 0, -60)
    plate:SetSize(700, 44)
    local plateBg = plate:CreateTexture(nil, "BACKGROUND")
    plateBg:SetAllPoints()
    plateBg:SetColorTexture(0, 0, 0, 0.8)
    picker.label = plate:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    picker.label:SetPoint("CENTER")
    picker.label:SetWidth(680)
    picker.elapsed = 0
    picker:SetScript("OnUpdate", function(self, elapsed)
        if InCombatLockdown() then StopPicker(); return end
        self.elapsed = self.elapsed + elapsed
        if self.elapsed < 0.1 then return end
        self.elapsed = 0
        -- only when the mouse has moved
        local x, y = GetCursorPosition()
        if pick.list and pick.x and math.abs(x - pick.x) < 2 and math.abs(y - pick.y) < 2 then return end
        pick.x, pick.y = x, y
        local list = FramesUnderMouse()
        -- onto something else: start again at the whole of it (its biggest frame)
        local big, oldBig = list[#list], pick.list and pick.list[#pick.list]
        if not big or not oldBig or big.frame ~= oldBig.frame then pick.depth = 1 end
        pick.list = list
        ShowTarget()
    end)
    picker:SetScript("OnMouseWheel", function(self, delta)
        if not pick.list then return end
        pick.depth = math.max(1, math.min(#pick.list, pick.depth + (delta > 0 and -1 or 1)))   -- up: bigger
        ShowTarget()
    end)
    picker:SetScript("OnMouseUp", function(self, mouse)
        if mouse == "RightButton" then StopPicker(); return end
        if mouse ~= "LeftButton" then return end
        local t = PickerTarget()
        if t then ApplyMatch(t) end
        StopPicker()
    end)
    picker:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            StopPicker()
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)
    picker:Hide()
end

function QPP:ClearBuffBarMatch()
    if not Opts().matchLock then return end
    Opts().matchLock = nil
    self:Print("Buff bar no longer matched: its Size stays where it is.")
    if bar and bar:IsShown() and not InCombatLockdown() then Build() end
end

function QPP:StartBuffBarMatch(which)
    if InCombatLockdown() then self:Print("The buff bar can't change size in combat."); return end
    if not bar then return end
    if not picker then MakePicker() end
    PickerFont()
    pick.which, pick.list, pick.depth, pick.x, pick.y = which, nil, 1, nil, nil
    picker:Show()
    ShowTarget()
end

function QPP:BuffBarLocked() return Opt("locked") and true or false end

function QPP:SetBuffBarLocked(on)
    if not on and InCombatLockdown() then self:Print("The buff bar can't be moved in combat."); return end
    Opts().locked = on and true or false
    if mover then mover:SetShown(not on) end
    if not on then self:Print("Buff bar unlocked: drag it where you want it, right-click it to lock it.") end
    Apply()
    if self.RefreshBuffBarSettings then self:RefreshBuffBarSettings() end
end

function QPP:ResetBuffBarPosition()
    if InCombatLockdown() then self:Print("The buff bar can't be moved in combat."); return end
    local o = Opts()
    o.pos, o.point = nil, nil
    if bar then
        PlaceBar()
        if bar:IsShown() then SavePosition() end
    end
end

function QPP:SetBuffBarPreview(on)
    preview = on and true or false
    Apply()
end

function QPP:BuffBarShown() return Opts().shown and true or false end

function QPP:SetBuffBarShown(on)
    Opts().shown = on and true or false
    if InCombatLockdown() then
        self:Print("The buff bar changes once combat ends.")
    end
    Apply()
    if on and not InCombatLockdown() and not Wanted() then
        self:Print("The buff bar is set to show inside raids only (in /qrc settings).")
    end
end

function QPP:BuffBarRaidOnly() return Opts().raidOnly and true or false end
function QPP:SetBuffBarRaidOnly(on) Opts().raidOnly = on and true or false; Apply() end

function QPP:ToggleBuffBar() self:SetBuffBarShown(not self:BuffBarShown()) end

-- /qrc buffs: show or hide. /qrc buffs unlock, lock, reset (its place)
QPP.commands.buffs = function(rest)
    rest = strlower(strtrim(rest or ""))
    if rest == "unlock" or rest == "move" then QPP:SetBuffBarLocked(false)
    elseif rest == "lock" then QPP:SetBuffBarLocked(true)
    elseif rest == "reset" then QPP:ResetBuffBarPosition()
    elseif rest == "settings" or rest == "options" then QPP:OpenBuffBarSettings()
    else QPP:ToggleBuffBar() end
end
QPP.commands.bar = QPP.commands.buffs
QPP.commands.unlock = function() QPP:SetBuffBarLocked(false) end
QPP.commands.lock = function() QPP:SetBuffBarLocked(true) end

-- the list changed: remake the buttons if the items for the bar changed
local function ListChanged()
    if InCombatLockdown() then return end
    local shown = bar and bar:IsShown()
    -- hidden because there was nothing to show, or shown with nothing left: show or hide it
    if (Wanted() and true or false) ~= (shown and true or false) then Apply(); return end
    if not shown then return end
    if Signature(BarItems()) ~= signature then Build() end
end
hooksecurefunc(QPP, "RefreshConsumables", function() C_Timer.After(0.3, ListChanged) end)
-- a buff that runs out on an item you no longer carry: its button goes (checked now and then)
C_Timer.NewTicker(5, function() if not InCombatLockdown() then ListChanged() end end)

local events = CreateFrame("Frame")
for _, ev in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED",
                      "PLAYER_REGEN_DISABLED", "PLAYER_DEAD" }) do
    pcall(events.RegisterEvent, events, ev)
end
pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SUCCEEDED", "player")
events:SetScript("OnEvent", function(_, event, unit, _, spellID)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        C_Timer.After(1, Apply)
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- the last moment buttons can be shown: the ones hidden for their buff come back
        -- invisible, so they can turn visible in combat when the buff runs low
        if bar and not InCombatLockdown() then
            for i = 1, bar.count or 0 do
                local b = buttons[i]
                if b and b.entry and not b.overflow and not b:IsShown() then
                    b:SetAlpha(0)
                    b:Show()
                end
            end
        end
        -- combat: lock it, so the buttons click again (the cover isn't protected, so it can go)
        if not Opt("locked") then
            Opts().locked = true
            if mover then mover:Hide() end
            QPP:Print("Buff bar locked for combat.")
            showPending = true   -- after combat: hidden again if it was only shown to be moved
            if QPP.RefreshBuffBarSettings then QPP:RefreshBuffBarSettings() end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if showPending then Apply() elseif buildPending then Build() end
        -- out of combat: the invisible ones are hidden properly again
        for i = 1, bar and bar.count or 0 do SetVisible(buttons[i]) end
    elseif event == "PLAYER_DEAD" then
        -- buffs go when you die; flasks and weapon buffs stay
        for i = 1, bar and bar.count or 0 do
            local b = buttons[i]
            if b.entry and not b.isWeapon and QPP:ConsumableSection(b.entry) ~= "flasks" then known[b.entry.id] = nil end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- you used one of the items: in combat that's the only way to know it was refreshed
        if not (bar and Readable(spellID)) then return end
        for i = 1, bar.count or 0 do
            local b = buttons[i]
            if b.entry and not b.isWeapon and ItemSpell(b.entry.id) == spellID then
                local minutes = QPP:ConsumableDuration(b.entry.id)
                if minutes then known[b.entry.id] = { expires = GetTime() + minutes * 60, total = minutes * 60 } end
            end
        end
    end
end)
