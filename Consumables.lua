-- Quinta's Raid Consumables
-- Raid consumables: your list with a wanted amount per item, what's in your bags and
-- bank, what's missing, its auction price (from Auctionator) and an Auctionator
-- shopping list for exactly the missing amounts. The window is in ConsumablesWindow.lua.
-- The list is per character. Bank contents are remembered from your last bank visit.

local _, QPP = ...

local CALLER = "Quinta's Raid Consumables"   -- how we introduce ourselves to Auctionator

local OPTION_DEFAULTS = { openAtBank = true, openAtAH = true, autoConfirm = true, listName = "QPP Raid Consumables" }

local bankOpen, ahOpen = false, false

-- Ready-made list lookups by item ID: name, buff duration, window section
local presetNames, presetDurations, presetSections, presetEngineering, presetClasses = {}, {}, {}, {}, {}
local function LoadPresets()
    if next(presetNames) then return end
    for _, cat in ipairs(QPP.consumablePresets) do
        for _, item in ipairs(cat.items) do
            presetNames[item[1]] = item[2]
            presetDurations[item[1]] = item[4]
            presetSections[item[1]] = cat.section
            presetEngineering[item[1]] = item[6]
            if cat.section ~= "reagents" then presetClasses[item[1]] = item[5] end
        end
    end
end
QPP.LoadPresets = LoadPresets

-- the class(es) a ready-made item is for ("ROGUE" or a list), nil = everyone
function QPP:PresetClasses(id) LoadPresets(); return presetClasses[id] end
local function PresetName(id) LoadPresets(); return presetNames[id] end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
-- The list is saved per character. The realm name isn't always available (it can come
-- back empty), so the key is worked out once and kept, and a list saved under another
-- key for the same character name is picked up again instead of starting empty.
local charKey

local function Readable(v)
    return v ~= nil and not (issecretvalue and issecretvalue(v))
end

local function CharKey()
    if charKey then return charKey end
    local name = UnitName("player")
    if not Readable(name) or name == "" then return nil end
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or GetRealmName()
    if not Readable(realm) then realm = "" end
    local key = name .. "-" .. realm
    -- keep it only once the realm is known; until then work it out each time
    if realm ~= "" and name ~= UNKNOWNOBJECT then charKey = key end
    return key
end

local function HasItems(c) return c and c.items and #c.items > 0 end

function QPP:ConsDB()
    self.db.consumables = self.db.consumables or {}
    local all = self.db.consumables
    local key = CharKey()
    if not key then
        -- character not known yet (very early in loading): a throwaway list, never saved
        self.consTemp = self.consTemp or { items = {}, bank = {} }
        return self.consTemp
    end
    local c = all[key]
    if not HasItems(c) then
        -- same character saved under another key (realm name missing or different)?
        local name = key:match("^(.-)%-") or key
        for otherKey, other in pairs(all) do
            if otherKey ~= key and HasItems(other)
                and (otherKey == name or otherKey:match("^(.-)%-") == name) then
                all[key] = other
                all[otherKey] = nil
                c = other
                if not self.consRestoredNote then
                    self.consRestoredNote = true
                    self:Print("Found your consumables list and restored it.")
                end
                break
            end
        end
    end
    if not c then
        c = { items = {}, bank = {} }
        all[key] = c
    end
    c.items, c.bank = c.items or {}, c.bank or {}
    return c
end

---------------------------------------------------------------------------
-- Class reagents: a new character's list starts empty apart from the reagents of its class
-- (only those for spells it knows, highest rank). Each reagent is offered once: take it off
-- the list and it stays off. Learning a higher rank later swaps the item on the list for
-- the new one. Lists from before this existed are left alone.
---------------------------------------------------------------------------
local function Known(spellID)
    if C_SpellBook then
        if C_SpellBook.IsSpellKnown then
            local ok, known = pcall(C_SpellBook.IsSpellKnown, spellID)
            if ok and known == true then return true end
        end
        if C_SpellBook.IsSpellInSpellBook and Enum and Enum.SpellBookSpellBank then
            local ok, known = pcall(C_SpellBook.IsSpellInSpellBook, spellID, Enum.SpellBookSpellBank.Player, false)
            if ok and known == true then return true end
        end
    end
    if IsPlayerSpell then
        local ok, known = pcall(IsPlayerSpell, spellID)
        if ok and known == true then return true end
    end
    return false
end

function QPP:PlayerClass()
    local _, class = UnitClass("player")
    if Readable(class) then return class end
end

function QPP:OfferClassReagents()
    if not CharKey() then return end
    local c = self:ConsDB()
    if c == self.consTemp then return end
    local class = self:PlayerClass()
    if not class then return end
    local groups = self.classReagents and self.classReagents[class] or {}
    if c.reagentsOffered == nil then
        c.reagentsOffered = {}
        if #c.items > 0 then
            -- a list made before class reagents were added: leave it as it is
            for _, g in ipairs(groups) do
                for _, r in ipairs(g.ranks) do c.reagentsOffered[r[1]] = true end
            end
            return
        end
    end
    local changed = false
    for _, g in ipairs(groups) do
        for i, r in ipairs(g.ranks) do
            local known = false
            for _, spellID in ipairs(r[3]) do
                if Known(spellID) then known = true; break end
            end
            if known then
                local id = r[1]
                if not c.reagentsOffered[id] and self:ConsumableExists(id) then
                    c.reagentsOffered[id] = true
                    if not self:FindConsumable(id) then
                        -- a lower rank of it on the list: swap that one over, keeping its amount
                        local swapped = false
                        for j = i + 1, #g.ranks do
                            local at = self:FindConsumable(g.ranks[j][1])
                            if at then c.items[at].id = id; swapped = true; break end
                        end
                        if not swapped then table.insert(c.items, { id = id, want = g.want }) end
                        changed = true
                    end
                end
                break   -- only the highest rank you know
            end
        end
    end
    if changed then self:RefreshConsumables() end
end

function QPP:ConsOption(key)
    local o = self.db.consOptions
    if o and o[key] ~= nil then return o[key] end
    return OPTION_DEFAULTS[key]
end

function QPP:SetConsOption(key, value)
    self.db.consOptions = self.db.consOptions or {}
    self.db.consOptions[key] = value
end

---------------------------------------------------------------------------
-- The list: { id = itemID, want = number }
---------------------------------------------------------------------------
function QPP:GetConsumables()
    return self:ConsDB().items
end

function QPP:FindConsumable(id)
    for i, e in ipairs(self:GetConsumables()) do
        if e.id == id then return i end
    end
end

-- Jujus: the mats of each quest, and which jujus use a mat
local matParents = {}
for parentID, q in pairs(QPP.questMats or {}) do
    for _, m in ipairs(q.mats) do
        matParents[m[1]] = matParents[m[1]] or {}
        table.insert(matParents[m[1]], parentID)
    end
end

function QPP:AddConsumable(id, want)
    if not id or self:FindConsumable(id) then return false end
    local items = self:GetConsumables()
    table.insert(items, { id = id, want = math.max(0, want or 1) })
    -- a juju: its quest mats come along (their amounts follow the juju's)
    local q = self.questMats and self.questMats[id]
    if q then
        for _, m in ipairs(q.mats) do
            if not self:FindConsumable(m[1]) then table.insert(items, { id = m[1], want = 0, auto = true }) end
        end
    end
    self:RefreshConsumables()
    return true
end

function QPP:RemoveConsumable(id)
    local items = self:GetConsumables()
    local i = self:FindConsumable(id)
    if i then table.remove(items, i) end
    -- a juju: mats that came with it go too, unless another juju on the list still uses them
    local q = self.questMats and self.questMats[id]
    if q then
        for _, m in ipairs(q.mats) do
            local at = self:FindConsumable(m[1])
            if at and items[at].auto and not self:MatLinked(m[1]) then table.remove(items, at) end
        end
    end
    self:RefreshConsumables()
end

-- Mats: true when a juju on the list uses this item
function QPP:MatLinked(id)
    for _, parentID in ipairs(matParents[id] or {}) do
        if self:FindConsumable(parentID) then return true end
    end
    return false
end

-- Mats: what each is for, for the tooltip ("3 for 3 Juju Might (Witch Doctor Mau'ari, ...)")
function QPP:MatUses(id)
    local lines = {}
    for _, parentID in ipairs(matParents[id] or {}) do
        local q = self.questMats[parentID]
        for _, m in ipairs(q.mats) do
            if m[1] == id then
                lines[#lines + 1] = ("%d for %d %s (%s)"):format(m[2], q.gives, (self:ConsumableInfo(parentID)), q.from)
            end
        end
    end
    return lines
end

-- Mats: how many the jujus on the list still need (enough turn-ins for what's missing),
-- and the lines for the tooltip. nil when no juju on the list uses it.
function QPP:MatWant(id)
    local total, lines, linked = 0, {}, false
    for _, parentID in ipairs(matParents[id] or {}) do
        local i = self:FindConsumable(parentID)
        if i then
            linked = true
            local q = self.questMats[parentID]
            local missing = self:ConsumableNeed(self:GetConsumables()[i])
            local turnIns = math.ceil(missing / q.gives)
            for _, m in ipairs(q.mats) do
                if m[1] == id and turnIns > 0 then
                    total = total + turnIns * m[2]
                    lines[#lines + 1] = ("%s: %d turn-in(s) x %d"):format((self:ConsumableInfo(parentID)), turnIns, m[2])
                end
            end
        end
    end
    if not linked then return nil end
    return total, lines
end

---------------------------------------------------------------------------
-- Sections in the window: Flasks, Elixirs, Oils, Misc
---------------------------------------------------------------------------
-- The window's sections are the ready-made list's categories, in the same order and with the
-- same names, plus "Other" for anything that fits none of them.
QPP.consSections = {}
local sectionKeys = {}
for _, cat in ipairs(QPP.consumablePresets) do
    if not sectionKeys[cat.section] then
        QPP.consSections[#QPP.consSections + 1] = { key = cat.section, label = cat.category }
        sectionKeys[cat.section] = true
    end
end
if not sectionKeys.other then   -- the ready-made list may have its own "Other" category
    QPP.consSections[#QPP.consSections + 1] = { key = "other", label = "Other" }
    sectionKeys.other = true
end
local OLD_SECTIONS = { oils = "weapon" }   -- from when there were four sections ("misc" = work it out)

-- Section for an item: your choice, else the ready-made list's, else by item type and name
function QPP:ConsumableSection(entry)
    local chosen = entry.section and (OLD_SECTIONS[entry.section] or entry.section)
    if chosen and sectionKeys[chosen] then return chosen end
    LoadPresets()
    if presetSections[entry.id] then return presetSections[entry.id] end
    if C_Item and C_Item.GetItemInfoInstant then
        local ok, _, _, _, _, _, classID, subClassID = pcall(C_Item.GetItemInfoInstant, entry.id)
        if ok and classID == 0 then   -- consumables
            if subClassID == 3 then return "flasks" end
            if subClassID == 2 then return "elixirs" end
            if subClassID == 1 then return "potions" end
            if subClassID == 5 then return "food" end
            if subClassID == 6 then return "weapon" end
        end
    end
    local name = strlower(self:ConsumableInfo(entry.id) or "")
    if name:find("flask") then return "flasks" end
    if name:find("elixir") then return "elixirs" end
    if name:find(" oil") or name:find("sharpening stone") or name:find("weightstone") then return "weapon" end
    if name:find("protection potion") then return "protection" end
    if name:find("potion") then return "potions" end
    return "other"
end

function QPP:SetConsumableSection(id, section)
    local i = self:FindConsumable(id)
    if i then self:GetConsumables()[i].section = section end
    self:RefreshConsumables()
end

-- Move an item up (-1) or down (+1) among the items of its own section,
-- or to the top / bottom of its section ("top" / "bottom")
function QPP:MoveConsumable(id, where)
    local items = self:GetConsumables()
    local i = self:FindConsumable(id)
    if not i then return end
    local section = self:ConsumableSection(items[i])
    local same = {}
    for j, e in ipairs(items) do
        if self:ConsumableSection(e) == section then same[#same + 1] = j end
    end
    local pos
    for k, j in ipairs(same) do if j == i then pos = k end end
    local targetPos
    if where == "top" then targetPos = 1
    elseif where == "bottom" then targetPos = #same
    else targetPos = math.max(1, math.min(#same, pos + where)) end
    if targetPos == pos then return end
    local target = same[targetPos]
    local entry = table.remove(items, i)
    table.insert(items, target, entry)
    self:RefreshConsumables()
end

-- Sorting in the window: "manual" (your order, arrows) or a column, ascending or descending
function QPP:GetConsSort()
    local s = self.db.consSort or {}
    return s.key or "manual", s.desc and true or false
end

function QPP:SetConsSort(key, desc)
    self.db.consSort = { key = key, desc = desc }
    self:RefreshConsumables()
end

function QPP:IsSectionCollapsed(key)
    return self.db.consCollapsed and self.db.consCollapsed[key] or false
end

function QPP:ToggleSection(key)
    self.db.consCollapsed = self.db.consCollapsed or {}
    self.db.consCollapsed[key] = not self.db.consCollapsed[key]
    self:RefreshConsumables()
end

function QPP:SetConsumableWant(id, want)
    local i = self:FindConsumable(id)
    if i then self:GetConsumables()[i].want = math.max(0, math.floor(want or 0)) end
    self:RefreshConsumables()
end

---------------------------------------------------------------------------
-- Item info
---------------------------------------------------------------------------

-- name, quality, icon, loaded (false = the game hasn't sent the item's details yet)
function QPP:ConsumableInfo(id)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name, _, quality, _, _, _, _, _, _, icon = getInfo(id)
    if not icon then
        icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or 134400
    end
    if not name and C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
    return name or PresetName(id) or ("Item " .. id), quality, icon, name ~= nil
end

-- false only when the game says the item doesn't exist
function QPP:ConsumableExists(id)
    if C_Item and C_Item.DoesItemExistByID then
        local ok, exists = pcall(C_Item.DoesItemExistByID, id)
        if ok then return exists end
    end
    return true
end

---------------------------------------------------------------------------
-- Profession requirements: most explosives need Engineering to use. The item's tooltip says
-- so ("Requires Engineering (260)"); where it doesn't (or hasn't loaded yet), the ready-made
-- list's number counts.
---------------------------------------------------------------------------
local ENGINEERING = 202   -- skill line
local reqCache = {}       -- [id] = { name, level } / false (needs nothing)

local reqPatterns
local function ReqPatterns()
    if reqPatterns then return reqPatterns end
    reqPatterns = {}
    local fmt = type(ITEM_MIN_SKILL) == "string" and ITEM_MIN_SKILL or nil
    if fmt and fmt:find("%%s") and fmt:find("%%d") and fmt:find("%%s") < fmt:find("%%d") then
        local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
        p = p:gsub("%%s", "(.-)"):gsub("%%d", "(%%d+)")
        reqPatterns[#reqPatterns + 1] = "^" .. p .. "$"
    end
    reqPatterns[#reqPatterns + 1] = "^Requires (.-) %((%d+)%)$"
    return reqPatterns
end

-- { skill name, level } the item needs, false when it needs no profession, nil = not known yet
function QPP:ItemSkillReq(id)
    local cached = reqCache[id]
    if cached ~= nil then return cached end
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not Readable(name) then
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        return nil
    end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
    if not ok or not data or not data.lines then return nil end
    for _, line in ipairs(data.lines) do
        if TooltipUtil and TooltipUtil.SurfaceArgs and line.leftText == nil then pcall(TooltipUtil.SurfaceArgs, line) end
        local text = line.leftText
        if type(text) == "string" and Readable(text) then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            for _, p in ipairs(ReqPatterns()) do
                local skill, level = text:match(p)
                if skill and tonumber(level) then
                    reqCache[id] = { skill, tonumber(level) }
                    return reqCache[id]
                end
            end
        end
    end
    reqCache[id] = false
    return false
end

-- Your skill in a profession (by name, or by skill line number); nil when you don't have it
function QPP:ProfessionSkill(which)
    if not (GetProfessions and GetProfessionInfo) then return nil end
    local profs = { GetProfessions() }
    for i = 1, 6 do
        local index = profs[i]
        if index then
            local name, _, rank, _, _, _, line = GetProfessionInfo(index)
            if (type(which) == "number" and line == which) or (type(which) == "string" and name == which) then
                return rank or 0
            end
        end
    end
    return nil
end

-- Can you use it? true / false, and what it needs ("Engineering (260)") when it needs something.
-- Unknown (not loaded yet, or the game won't say): true.
function QPP:CanUseItem(id)
    local req = self:ItemSkillReq(id)
    if req then
        local have = self:ProfessionSkill(req[1])
        return have ~= nil and have >= req[2], ("%s (%d)"):format(req[1], req[2]), have
    end
    -- not loaded yet, or its tooltip doesn't say: the ready-made list's number
    LoadPresets()
    local level = presetEngineering[id]
    if level then
        local have = self:ProfessionSkill(ENGINEERING)
        return have ~= nil and have >= level, ("Engineering (%d)"):format(level), have
    end
    return true
end

-- ask for the engineering items' details early, so the ready-made list knows what you can use
function QPP:PreloadEngineering()
    if not (C_Item and C_Item.RequestLoadItemDataByID) then return end
    for _, cat in ipairs(self.consumablePresets) do
        if cat.section == "engineering" then
            for _, item in ipairs(cat.items) do pcall(C_Item.RequestLoadItemDataByID, item[1]) end
        end
    end
end

---------------------------------------------------------------------------
-- What stacks with what, for the items on your list (QPP.stacking in ConsumableData.lua)
---------------------------------------------------------------------------
local GROUP_TEXT = {
    flask = "one flask at a time",
    food = "one Well Fed food at a time",
    rum = "one of the rums and Dire Maul drinks at a time",
    blasted = "one Blasted Lands buff at a time",
}
local STAT_TEXT = {
    str = "Strength", agi = "Agility", sta = "Stamina", int = "Intellect", spi = "Spirit",
    ap = "Attack Power", sp = "spell damage", heal = "healing", arcane = "arcane damage",
    fire = "fire damage", frost = "frost damage", holy = "holy damage", nature = "nature damage",
    shadow = "shadow damage", mp5 = "mana regeneration", hp5 = "health regeneration",
    health = "health", armor = "armor", shadowres = "shadow resistance", phys = "damage",
}

local function ItemLabel(id) return (QPP:ConsumableInfo(id)) end

-- Lines for an item's tooltip, and whether something on your list cancels some of it
function QPP:StackingNotes(id)
    local lines, clash = {}, false
    local me = self.stacking and self.stacking[id]
    local others = {}
    for _, e in ipairs(self:GetConsumables()) do
        if e.id ~= id and not e.skip and self.stacking and self.stacking[e.id] then others[#others + 1] = e.id end
    end
    if me then
        -- one of a group at a time
        if me.group then
            local same = {}
            for _, o in ipairs(others) do
                if self.stacking[o].group == me.group then same[#same + 1] = ItemLabel(o) end
            end
            if #same > 0 then
                clash = true
                local what = GROUP_TEXT[me.group] or (me.crit and "one of the crit elixirs at a time")
                    or "one elixir of this kind at a time"
                lines[#lines + 1] = ("|cffff9933Only %s: this or %s.|r"):format(what, table.concat(same, ", "))
            end
        end
        -- elixirs and jujus: each stat counts once, the biggest. With the same amount, one of
        -- the two counts: the one that gives more besides (crit, other stats) keeps it, so the
        -- plainer one is the one shown as adding nothing (Grizzly over Greater Strength).
        local function Extras(s)
            local n = s.crit and 1 or 0
            for _ in pairs(s.stats or {}) do n = n + 1 end
            return n
        end
        local function Beats(o, s, theirs, amount)
            if theirs > amount then return true end
            if theirs < amount then return false end
            local a, b = Extras(s), Extras(me)
            if a ~= b then return a > b end
            return o < id   -- same again: the lower item ID keeps it, so it's always the same one
        end
        if me.stats then
            local lost, kept = {}, false
            for stat, amount in pairs(me.stats) do
                local beaten, best = nil, 0
                for _, o in ipairs(others) do
                    local s = self.stacking[o]
                    local theirs = s.stats and s.stats[stat]
                    if theirs and theirs > best and s.group ~= me.group and Beats(o, s, theirs, amount) then
                        best = theirs
                        beaten = ("%s (%s %d)"):format(ItemLabel(o), STAT_TEXT[stat] or stat, theirs)
                    end
                end
                if beaten then lost[#lost + 1] = { stat, beaten } else kept = true end
            end
            for _, l in ipairs(lost) do
                clash = true
                lines[#lines + 1] = ("|cffff9933Its %s doesn't count next to %s.|r")
                    :format(STAT_TEXT[l[1]] or l[1], l[2])
            end
            if #lost > 0 and not kept and not me.crit then
                lines[#lines + 1] = "|cffff9933So it adds nothing.|r"
            end
            -- raid buffs that replace it
            for stat, buff in pairs(self.raidBuffOverwrites or {}) do
                if me.stats[stat] then
                    lines[#lines + 1] = ("With %s on you, its %s doesn't count."):format(buff, STAT_TEXT[stat])
                end
            end
        end
    end
    -- shared cooldowns
    LoadPresets()
    local section = presetSections[id]
    if self.runeCooldown and self.runeCooldown[id] then
        lines[#lines + 1] = "Shares a 2 min cooldown with the runes, Felwood plants and Thistle Tea (not with potions)."
    elseif section == "potions" or section == "protection" then
        lines[#lines + 1] = "Shares the 2 min potion cooldown."
    elseif section == "engineering" then
        lines[#lines + 1] = "Shares the 1 min explosives cooldown."
    end
    return lines, clash
end

---------------------------------------------------------------------------
-- Counting: bags live; bank live when the game knows it, otherwise as last seen
------------------------------------------------------------------------------------------------------------------------------------------------------
-- Counting: bags live; bank live when the game knows it, otherwise as last seen
---------------------------------------------------------------------------
local function ItemCount(id, includeBank, includeCharges)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, includeBank, includeCharges) or 0 end
    return GetItemCount(id, includeBank, includeCharges) or 0
end

-- Mail: what's waiting for you in the mailbox, in items. Read from the inbox while the mailbox
-- is open; otherwise as last seen there, plus what you've won at the auction house since (the
-- game mails every purchase, and says so in chat: AHBuy.lua passes that on).
local mailOpen = false
local function MailDB()
    local c = QPP:ConsDB()
    c.mail = c.mail or {}
    return c.mail
end

-- Is the mailbox really open? Not only from MAIL_SHOW and MAIL_CLOSED: the game is asked too.
-- A scan while you're away from the mailbox reads the inbox as it was last time, and that
-- wiped what you had just won at the auction house (it came back to buy after the next
-- purchase).
local function MailboxOpen()
    if not mailOpen then return false end
    local asked = false
    local pim = C_PlayerInteractionManager
    local kind = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.MailInfo
    if pim and pim.IsInteractingWithNpcOfType and kind then
        local ok, yes = pcall(pim.IsInteractingWithNpcOfType, kind)
        if ok and not (issecretvalue and issecretvalue(yes)) then
            if yes then return true end
            asked = true
        end
    end
    if MailFrame and MailFrame.IsShown then
        if MailFrame:IsShown() then return true end
        asked = true
    end
    if asked then
        mailOpen = false
        QPP:Trace("mailbox was still marked open, but it isn't: marked closed")
        return false
    end
    return true   -- nothing to ask: the events have it
end

-- A short trace of purchases and Mail changes, kept in the saved settings (consTrace) for
-- checking what happened (newest first)
function QPP:Trace(fmt, ...)
    if not self.db then return end
    local ok, text = pcall(string.format, fmt, ...)
    local log = self.db.consTrace or {}
    table.insert(log, 1, date("%H:%M:%S") .. string.format(" %.1f ", GetTime() % 1000) .. (ok and text or fmt))
    while #log > 120 do table.remove(log) end
    self.db.consTrace = log
end

local function MailLog(what, id, before, after)
    QPP:Trace("mail %s: %s %s -> %s (mail frame %s, auction house %s)", what, QPP:ConsumableInfo(id) or tostring(id),
        tostring(before or 0), tostring(after or 0),
        tostring((MailFrame and MailFrame.IsShown and MailFrame:IsShown()) and true or false), tostring(ahOpen))
end

function QPP:IsMailOpen() return MailboxOpen() end
function QPP:MailSeenAt() return self:ConsDB().mailSeenAt end

local function ScanMail()
    if not MailboxOpen() or not GetInboxNumItems then return end
    local counts = {}
    for i = 1, GetInboxNumItems() or 0 do
        -- cash on delivery: not yours until you pay, so not counted
        local ok, _, _, _, _, _, cod, _, hasItem = pcall(GetInboxHeaderInfo, i)
        if ok and hasItem and (cod or 0) == 0 then
            for j = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                local ok2, _, itemID, _, count = pcall(GetInboxItem, i, j)
                if ok2 and itemID then counts[itemID] = (counts[itemID] or 0) + (count or 1) end
            end
        end
    end
    local mail = MailDB()
    local before = {}
    for k, v in pairs(mail) do before[k] = v; mail[k] = nil end
    for _, e in ipairs(QPP:GetConsumables()) do
        if counts[e.id] then mail[e.id] = counts[e.id] end
    end
    for id, n in pairs(counts) do   -- crafting mats too (Buy mats)
        if not mail[id] and QPP:IsRecipeMat(id) then mail[id] = n end
    end
    local changed = {}
    for k in pairs(before) do changed[k] = true end
    for k in pairs(mail) do changed[k] = true end
    for k in pairs(changed) do
        if before[k] ~= mail[k] then MailLog("inbox", k, before[k], mail[k]) end
    end
    QPP:ConsDB().mailSeenAt = time()
end

-- Won at the auction house: it's in your mailbox now (Mail, until you take it out).
-- Only for items on your list and their crafting mats; returns true if it was counted.
function QPP:AddWonToMail(id, count)
    if not id or not count or count <= 0 then return false end
    if not self:FindConsumable(id) and not self:IsRecipeMat(id) then return false end
    local mail = MailDB()
    MailLog("won", id, mail[id], (mail[id] or 0) + count)
    mail[id] = (mail[id] or 0) + count
    if MailboxOpen() then C_Timer.After(2, ScanMail) end   -- the inbox has the real number
    self:RefreshConsumables()
    return true
end

-- bags, bank, remembered (true = bank number is from your last bank visit), mail
function QPP:ConsumableCounts(id)
    local charges = self:ConsumableCharges(id)
    local charged = charges > 1   -- counted in charges (uses left)
    local bags = ItemCount(id, false, charged)
    local live = math.max(0, ItemCount(id, true, charged) - bags)
    local mail = (MailDB()[id] or 0) * charges
    local snapshot = self:ConsDB().bank
    if bankOpen or live > 0 then
        snapshot[id] = live
        return bags, live, false, mail
    end
    local seen = snapshot[id] or 0
    return bags, seen, seen > 0, mail
end

---------------------------------------------------------------------------
-- Mats: what it takes to craft what's missing (QPP.recipes in ConsumableData.lua), for
-- "Buy mats" at the auction house
---------------------------------------------------------------------------
local matSet
function QPP:IsRecipeMat(id)
    if not matSet then
        matSet = {}
        for _, r in pairs(self.recipes or {}) do
            for k = 2, #r do matSet[r[k][1]] = true end
        end
    end
    return matSet[id] or false
end

function QPP:CanCraft(id) return (self.recipes and self.recipes[id]) ~= nil end

-- How many crafts cover what's missing, and per reagent: count per craft, needed, what you
-- have (bags, bank, mail) and what's left to buy. Vials aren't bought: vendors sell them.
function QPP:MatsPlan(id)
    local r = self.recipes and self.recipes[id]
    if not r then return nil end
    local i = self:FindConsumable(id)
    local missing = i and self:ConsumableBuyNeed(self:GetConsumables()[i]) or 0
    local makes = math.max(1, r[1] or 1)
    local crafts = math.ceil(missing / makes)
    -- prices (Auctionator): one item's worth of mats, and what's left to buy for the missing
    -- ones; vials aren't priced (vendors). unpriced: mats Auctionator has no price for
    local plan = { id = id, missing = missing, makes = makes, crafts = crafts, mats = {}, toBuy = 0,
        perItem = 0, cost = 0, priced = 0, unpriced = 0 }
    for k = 2, #r do
        local matID, per = r[k][1], r[k][2]
        local need = crafts * per
        local bags, bank, _, mail = self:ConsumableCounts(matID)
        local have = bags + bank + mail
        local vial = self.vendorVials and self.vendorVials[matID] or false
        local buy = vial and 0 or math.max(0, need - have)
        local price = not vial and self:ConsumablePrice(matID) or nil
        plan.mats[#plan.mats + 1] = { id = matID, per = per, need = need, have = have, buy = buy, vial = vial,
            price = price }
        plan.toBuy = plan.toBuy + buy
        if not vial then
            if price then
                plan.priced = plan.priced + 1
                plan.perItem = plan.perItem + per * price / makes
                plan.cost = plan.cost + buy * price
            else
                plan.unpriced = plan.unpriced + 1
            end
        end
    end
    return plan
end

---------------------------------------------------------------------------
-- Recipes you know: read from your profession windows (the game only tells while one is
-- open) and kept per character. An item you can craft shows its name in green.
---------------------------------------------------------------------------
local itemBySpell
local function ItemBySpell()
    if not itemBySpell then
        itemBySpell = {}
        for item, r in pairs(QPP.recipes or {}) do
            if r.spell then itemBySpell[r.spell] = item end
        end
    end
    return itemBySpell
end

local function KnownDB()
    local c = QPP:ConsDB()
    c.knownRecipes = c.knownRecipes or {}   -- [recipe spell] = true
    c.scannedProfs = c.scannedProfs or {}   -- [profession name] = when its window was read
    return c.knownRecipes, c.scannedProfs
end

function QPP:KnowsRecipe(id)
    local r = self.recipes and self.recipes[id]
    if not (r and r.spell) then return false end
    local known = KnownDB()
    if known[r.spell] then return true end
    if IsPlayerSpell then
        local ok, yes = pcall(IsPlayerSpell, r.spell)
        if ok and yes == true then return true end
    end
    return false
end

-- the open profession window: which of our recipes it has, learned or not
local function ScanTradeSkill()
    local T = C_TradeSkillUI
    if not (T and T.GetAllRecipeIDs and T.GetRecipeInfo) then return end
    local ok, ids = pcall(T.GetAllRecipeIDs)
    if not ok or type(ids) ~= "table" or #ids == 0 then return end
    local known, scanned = KnownDB()
    local map, changed = ItemBySpell(), false
    for _, rid in ipairs(ids) do
        if map[rid] then
            local ok2, info = pcall(T.GetRecipeInfo, rid)
            -- learned ones only: a recipe isn't unlearned, and a half-loaded list mustn't undo one
            if ok2 and type(info) == "table" and info.learned and not known[rid] then
                known[rid], changed = true, true
            end
        end
    end
    local name
    if T.GetBaseProfessionInfo then
        local ok3, p = pcall(T.GetBaseProfessionInfo)
        if ok3 and type(p) == "table" then name = p.professionName end
    end
    if not name and T.GetTradeSkillLine then
        local ok3, _, lineName = pcall(T.GetTradeSkillLine)
        if ok3 then name = lineName end
    end
    if type(name) == "string" and name ~= "" then scanned[name] = time() end
    QPP:Trace("profession window %s: %d recipes", tostring(name), #ids)
    if changed then QPP:RefreshConsumables() end
end

-- your crafting professions (names), for "open its window once"
local GATHERING = { Herbalism = true, Mining = true, Skinning = true, Fishing = true }
function QPP:CraftingProfessions()
    local out = {}
    if GetProfessions and GetProfessionInfo then
        local ok, a, b, c, d, e, f = pcall(GetProfessions)
        if ok then
            for _, index in pairs({ a, b, c, d, e, f }) do
                local ok2, name = pcall(GetProfessionInfo, index)
                if ok2 and type(name) == "string" and not GATHERING[name] then out[#out + 1] = name end
            end
        end
    end
    if #out == 0 and GetNumSkillLines and GetSkillLineInfo then
        local CRAFTS = { Alchemy = true, Blacksmithing = true, Cooking = true, Enchanting = true, Engineering = true,
            ["First Aid"] = true, Leatherworking = true, Tailoring = true, Poisons = true }
        for i = 1, GetNumSkillLines() or 0 do
            local ok, name = pcall(GetSkillLineInfo, i)
            if ok and CRAFTS[name] then out[#out + 1] = name end
        end
    end
    return out
end

-- crafting professions whose window hasn't been opened yet (so their recipes aren't known)
function QPP:UnscannedProfessions()
    local _, scanned = KnownDB()
    local out = {}
    for _, name in ipairs(self:CraftingProfessions()) do
        if not scanned[name] then out[#out + 1] = name end
    end
    return out
end

local tradeEvents = CreateFrame("Frame")
for _, ev in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED" }) do
    pcall(tradeEvents.RegisterEvent, tradeEvents, ev)
end
local scanQueued = false
tradeEvents:SetScript("OnEvent", function(_, event, recipeID)
    if not QPP.db then return end
    if event == "NEW_RECIPE_LEARNED" then
        if type(recipeID) == "number" and ItemBySpell()[recipeID] then
            KnownDB()[recipeID] = true
            QPP:RefreshConsumables()
        end
        return
    end
    if scanQueued then return end
    scanQueued = true
    C_Timer.After(0.5, function() scanQueued = false; ScanTradeSkill() end)
end)

---------------------------------------------------------------------------
-- Raid time: items whose buff has a duration are counted from how long you raid
---------------------------------------------------------------------------
function QPP:GetRaidHours()
    return self:ConsDB().raidHours or 3
end

function QPP:SetRaidHours(hours)
    self:ConsDB().raidHours = math.max(0.25, math.min(48, hours))
    self:RefreshConsumables()
end

-- Durations read from an item's own description ("... for 2 hours."), for items that aren't on
-- the ready-made list and haven't been measured in game yet. Only lasting buffs are counted by
-- raid time: under 10 minutes (a potion's 20 seconds, say) is only shown, and you set the amount.
local MIN_LASTING = 10
local UNITS = {
    hour = 60, hours = 60, hr = 60, hrs = 60,
    min = 1, mins = 1, minute = 1, minutes = 1,
    sec = 1 / 60, secs = 1 / 60, second = 1 / 60, seconds = 1 / 60,
}
local detecting, noDuration, noText = {}, {}, {}   -- noText: no description to read (the list's number counts)

-- the longest time named in a text, in minutes (food: "30 sec" eating, "15 min" well fed)
local function LongestMinutes(text)
    if type(text) ~= "string" then return nil end
    local best
    for num, unit in text:lower():gmatch("(%d+%.?%d*)%s*(%a+)") do
        local k, n = UNITS[unit], tonumber(num)
        if k and n and (not best or n * k > best) then best = n * k end
    end
    return best
end

local function DetectDuration(id)
    if detecting[id] or noDuration[id] or noText[id] or not (C_Item and C_Item.GetItemSpell) then return end
    detecting[id] = true
    local function Read(spellID)
        local desc = C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID)
        if type(desc) ~= "string" or desc == "" then return false end
        detecting[id] = nil
        local minutes = LongestMinutes(desc)
        QPP.db.consShort = QPP.db.consShort or {}
        if minutes and minutes >= MIN_LASTING then
            QPP.db.consDetected = QPP.db.consDetected or {}
            QPP.db.consDetected[id] = math.floor(minutes + 0.5)
            QPP.db.consShort[id] = nil
        else
            -- a short effect (shown only) or none at all (asked again next session)
            local seconds = minutes and math.floor(minutes * 60 + 0.5)
            QPP.db.consShort[id] = (seconds and seconds > 0) and seconds or nil
            noDuration[id] = true
        end
        QPP:RefreshConsumables()
        return true
    end
    local function WithItem()
        local ok, _, spellID = pcall(C_Item.GetItemSpell, id)
        if not ok or not spellID then detecting[id] = nil; noDuration[id] = true; return end
        if Read(spellID) then return end
        if Spell and Spell.CreateFromSpellID then
            Spell:CreateFromSpellID(spellID):ContinueOnSpellLoad(function()
                if not Read(spellID) then detecting[id] = nil; noText[id] = true end
            end)
        else
            detecting[id] = nil
        end
    end
    if Item and Item.CreateFromItemID then
        Item:CreateFromItemID(id):ContinueOnItemLoad(WithItem)
    else
        WithItem()
    end
end

-- Buff duration in minutes, for counting by raid time; nil = instant or short (under 10
-- minutes). Second: measured in game. Third: where it came from ("measured", "list" =
-- the ready-made list's number, which is Forever's own spell data, "description" = the item's
-- own text, for items not on the list).
-- Order: measured, then the list, then the description. The description comes last because
-- it can name other times than the buff's own (it once gave flasks 4 hours instead of 2).
---------------------------------------------------------------------------
-- Gourmand (WoW Forever legacy talent, Resourcefulness tree): buffs from eating food last
-- 33/67/100% longer at rank 1/2/3. It's per character, so it's kept with the character's
-- list. You can set it in the settings, and it's worked out by itself when a food buff is on
-- you: the buff's length against the food's own.
---------------------------------------------------------------------------
function QPP:GourmandRank()
    local r = self:ConsDB().gourmand
    return (type(r) == "number" and r >= 0 and r <= 3) and r or 0
end

function QPP:SetGourmandRank(rank)
    self:ConsDB().gourmand = rank
    self:RefreshConsumables()
end

local function GourmandScale(rank) return 1 + (rank or 0) / 3 end

-- Looking for Gourmand on the character by itself, at login (no food needed): the spell by
-- name, then the spellbook, then your buffs. The rank comes from the spell's text (33/67/100%)
-- or its "Rank N". What was tried and found goes in the saved settings (legacyProbe), so a
-- client where none of these work can be sorted out later. Nothing found: the rank stays as it
-- was (it's still learned from your food buff, or set in the settings).
local GOURMAND = "Gourmand"

local function RankFromSpell(spellID)
    if not spellID then return nil end
    local text = C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID)
    if Readable(text) and type(text) == "string" then
        local pct = tonumber(text:match("(%d+)%%"))
        if pct then
            local r = math.floor(pct / (100 / 3) + 0.5)
            if r >= 1 and r <= 3 then return r, "text " .. pct .. "%" end
        end
    end
    local sub = C_Spell and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(spellID)
    if Readable(sub) and type(sub) == "string" then
        local r = tonumber(sub:match("(%d+)"))
        if r and r >= 1 and r <= 3 then return r, "subtext " .. sub end
    end
    return nil
end

function QPP:ScanGourmand()
    local probe = { when = date("%Y-%m-%d %H:%M"), tried = {} }
    local function Note(fmt, ...) probe.tried[#probe.tried + 1] = select("#", ...) > 0 and fmt:format(...) or fmt end
    local spellID, rank, how

    -- 1) the spell by its name (only answers for spells the character has)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, GOURMAND)
        if ok and type(info) == "table" and Readable(info.spellID) then spellID = info.spellID end
        Note("by name: %s", tostring(spellID))
    end
    -- 2) the spellbook, every line (passives included)
    if not spellID and C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemName then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        local lines = C_SpellBook.GetNumSpellBookSkillLines() or 0
        for l = 1, lines do
            local info = C_SpellBook.GetSpellBookSkillLineInfo and C_SpellBook.GetSpellBookSkillLineInfo(l)
            local first, count = info and info.itemIndexOffset or 0, info and info.numSpellBookItems or 0
            for i = first + 1, first + count do
                local name = C_SpellBook.GetSpellBookItemName(i, bank)
                if Readable(name) and name == GOURMAND then
                    local item = C_SpellBook.GetSpellBookItemInfo and C_SpellBook.GetSpellBookItemInfo(i, bank)
                    spellID = item and (item.spellID or item.actionID)
                    break
                end
            end
            if spellID then break end
        end
        Note("spellbook (%d lines): %s", lines, tostring(spellID))
    end
    if spellID then rank, how = RankFromSpell(spellID) end
    -- 3) your buffs: a passive Gourmand aura
    if not rank and C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 80 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or not aura then break end
            if Readable(aura.name) and aura.name == GOURMAND then
                spellID = Readable(aura.spellId) and aura.spellId or spellID
                rank, how = RankFromSpell(spellID)
                if not rank and Readable(aura.applications) and aura.applications >= 1 and aura.applications <= 3 then
                    rank, how = aura.applications, "aura stacks"
                end
                break
            end
        end
        Note("buffs: %s", tostring(rank))
    end
    -- what the client offers for the legacy system, for later
    local apis = self.legacyApis
    if not apis then
    apis = {}
    for name, t in pairs(_G) do
        if type(name) == "string" and name:find("^C_") and name:lower():find("legacy") and type(t) == "table" then
            local keys = {}
            for k in pairs(t) do keys[#keys + 1] = tostring(k) end
            table.sort(keys)
            apis[name] = table.concat(keys, ", ")
        end
    end
    self.legacyApis = apis   -- once a session: walking every global takes a moment
    end
    probe.apis, probe.spellID, probe.rank, probe.how = apis, spellID, rank, how
    self.db.legacyProbe = probe

    local said = rank and ("gourmand scan: rank %d (spell %s, %s)"):format(rank, tostring(spellID), tostring(how))
        or ("gourmand scan: not found (%s)"):format(table.concat(probe.tried, "; "))
    if said ~= self.lastGourmandScan then self:Trace("%s", said); self.lastGourmandScan = said end
    if not rank then return nil end
    local c = self:ConsDB()
    if c.gourmand ~= rank then
        c.gourmand = rank
        self:Print(("Gourmand rank %d found on this character: food counts as lasting %d%% longer."):format(rank, ({ 33, 67, 100 })[rank]))
        self:RefreshConsumables()
    end
    return rank
end

-- Food that Gourmand lengthens: food you eat for a Well Fed buff (the list's Well Fed foods,
-- or a Food & Drink item you added whose description says you become well fed). Not rums,
-- Dragonbreath Chili or other drinks and snacks with their own buff.
local gourmandFood = {}
local wellFedWord
function QPP:IsGourmandFood(id)
    local rules = QPP.stacking and QPP.stacking[id]
    if rules then return rules.group == "food" end
    LoadPresets()
    if presetSections[id] then return false end
    if gourmandFood[id] ~= nil then return gourmandFood[id] end
    if not (C_Item and C_Item.GetItemInfoInstant and C_Item.GetItemSpell and C_Spell and C_Spell.GetSpellDescription) then return false end
    local ok, _, _, _, _, _, classID, subClassID = pcall(C_Item.GetItemInfoInstant, id)
    if not (ok and classID == 0 and subClassID == 5) then gourmandFood[id] = false; return false end
    if not wellFedWord then
        local name = C_Spell.GetSpellName and C_Spell.GetSpellName(19705)   -- Well Fed
        if not Readable(name) then return false end
        wellFedWord = name:lower()
    end
    local ok2, _, spellID = pcall(C_Item.GetItemSpell, id)
    local desc = ok2 and spellID and C_Spell.GetSpellDescription(spellID)
    if not Readable(desc) or type(desc) ~= "string" or desc == "" then return false end   -- not loaded yet: ask again later
    gourmandFood[id] = desc:lower():find(wellFedWord, 1, true) ~= nil
    return gourmandFood[id]
end

-- The buff's length without Gourmand (see QPP:ConsumableDuration)
local function BaseDuration(self, id)
    -- durations read from descriptions before the list came first: read again, once
    if self.db.consDetectedVersion ~= 2 then
        self.db.consDetected, self.db.consDetectedVersion = nil, 2
    end
    -- food measured before Gourmand was counted could hold another character's Gourmand:
    -- measure again (food is now kept without it)
    if self.db.consFoodGourmandFixed ~= 1 then
        if self.db.consDurations then
            for cid in pairs(self.db.consDurations) do
                if self:IsGourmandFood(cid) then self.db.consDurations[cid] = nil end
            end
        end
        self.db.consFoodGourmandFixed = 1
    end
    -- buffs that last longer since they were measured (the 12 Dec 2026 update): measure again
    local changed = QPP.durationsChanged
    if changed and self.db.consDurationsFixed ~= changed.version then
        if self.db.consDurations then
            for _, cid in ipairs(changed) do self.db.consDurations[cid] = nil end
        end
        self.db.consDurationsFixed = changed.version
    end
    local learned = self.db.consDurations and self.db.consDurations[id]
    if learned and learned >= MIN_LASTING then return learned, true, "measured" end
    if learned then return nil, false, nil end   -- measured, and too short to count by raid time
    LoadPresets()
    local listed = presetDurations[id]
    if listed then
        if listed >= MIN_LASTING then return listed, false, "list" end
        return nil, false, nil   -- short: shown, not counted by raid time
    end
    local detected = self.db.consDetected and self.db.consDetected[id]
    if detected then return detected, false, "description" end
    if noDuration[id] then return nil, false, nil end   -- its description names no lasting buff
    DetectDuration(id)
    -- the item may have been loaded already, and its description read just now
    detected = self.db.consDetected and self.db.consDetected[id]
    if detected then return detected, false, "description" end
    return nil, false, nil
end

-- Buff duration in minutes, for counting by raid time; nil = instant or short (under 10
-- minutes). Second: measured in game. Third: where it came from ("measured", "list",
-- "description"). Food includes this character's Gourmand.
function QPP:ConsumableDuration(id)
    local minutes, measured, source = BaseDuration(self, id)
    if minutes and self:IsGourmandFood(id) then
        local rank = self:GourmandRank()
        if rank > 0 then minutes = math.floor(minutes * GourmandScale(rank) + 0.5) end
    end
    return minutes, measured, source
end

-- What the Lasts column shows, in seconds: the lasting buff above, or a short one (under 10
-- minutes, not counted by raid time). nil = no duration at all. Second: true for a lasting
-- buff. Third: where it came from ("measured", "description", "list").
function QPP:ConsumableShownDuration(id)
    local minutes, _, source = self:ConsumableDuration(id)
    if minutes then return minutes * 60, true, source end
    local measured = self.db.consShortMeasured and self.db.consShortMeasured[id]
    if measured then return measured, false, "measured" end
    local learned = self.db.consDurations and self.db.consDurations[id]   -- measured before short ones were kept apart
    if learned then return learned * 60, false, "measured" end
    local listed = presetDurations[id]
    if listed then return listed * 60, false, "list" end
    local read = self.db.consShort and self.db.consShort[id]
    if read then return read, false, "description" end
    return nil
end

-- Raid time on/off for the whole list. Off = every item uses the amount you type.
function QPP:UsesRaidTime()
    return self:ConsDB().useRaidTime ~= false
end

function QPP:SetUsesRaidTime(on)
    local db = self:ConsDB()
    if not on and db.useRaidTime ~= false then
        -- carry the amounts raid time worked out over, so nothing jumps when switching off
        for _, e in ipairs(db.items) do
            if self:ConsumableByTime(e) then e.want = self:ConsumableWant(e) end
        end
    end
    db.useRaidTime = on and true or false
    self:RefreshConsumables()
end

-- Counted by raid time? (raid time on, and on by default for anything with a duration)
function QPP:ConsumableByTime(entry)
    return self:UsesRaidTime() and entry.byTime ~= false and self:ConsumableDuration(entry.id) ~= nil
end

function QPP:SetConsumableByTime(id, on)
    local i = self:FindConsumable(id)
    if i then self:GetConsumables()[i].byTime = on end
    self:RefreshConsumables()
end

-- How many you want: raid time / duration (rounded up), what your jujus need (mats), or the
-- fixed amount
function QPP:ConsumableWant(entry)
    local matWant = self:MatWant(entry.id)
    if matWant then return matWant end
    if self:ConsumableByTime(entry) then
        local minutes = self:ConsumableDuration(entry.id)
        if minutes and minutes > 0 then return math.ceil(self:GetRaidHours() * 60 / minutes - 0.0001) end
    end
    return entry.want
end

-- Skipped items stay on the list (counts still shown) but are never bought
function QPP:SetConsumableSkip(id, skip)
    local i = self:FindConsumable(id)
    if i then self:GetConsumables()[i].skip = skip or nil end
    self:RefreshConsumables()
end

-- Soulbound (binds when picked up, or a quest item): never on the auction house, so these
-- are counted as missing but not bought (you farm them). False until the item has loaded.
function QPP:ConsumableSoulbound(id)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, bindType = pcall(function() return select(14, getInfo(id)) end)
    return ok and (bindType == 1 or bindType == 4) or false
end

-- What to buy at the auction house: the Need, except for soulbound items
function QPP:ConsumableBuyNeed(entry)
    if self:ConsumableSoulbound(entry.id) then return 0 end
    return (self:ConsumableNeed(entry))
end

-- need, bags, bank, want, mail. What's in your mail counts as had (you'll take it out).
function QPP:ConsumableNeed(entry)
    local bags, bank, _, mail = self:ConsumableCounts(entry.id)
    local want = self:ConsumableWant(entry)
    if entry.skip then return 0, bags, bank, want, mail end
    -- with charges, bags, bank, mail and want are in charges; what to buy is in items
    return math.ceil(math.max(0, want - bags - bank - mail) / self:ConsumableCharges(entry.id)), bags, bank, want, mail
end

-- Learn real durations: when one of your items' buffs is on you out of combat, read how long it lasts
local itemSpell = {}

-- The food buff on you (Well Fed, or a food's own buff), as the aura; nil if none
local FOOD_AURAS = { 18192, 18194, 22730, 18125, 18141 }   -- food buffs not called Well Fed
local wellFedName
local function FoodAura()
    for _, spellID in ipairs(FOOD_AURAS) do
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
        if ok and type(aura) == "table" then return aura end
    end
    if not wellFedName and C_Spell and C_Spell.GetSpellName then
        local name = C_Spell.GetSpellName(19705)   -- Well Fed
        if Readable(name) then wellFedName = name end
    end
    if wellFedName and C_UnitAuras.GetAuraDataBySpellName then
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", wellFedName, "HELPFUL")
        if ok and type(aura) == "table" then return aura end
    end
end

-- The food you ate last (seen while eating), and the food buff already learned from
local eating = { id = nil, at = 0, start = 0 }
local learnedFoodBuff

-- A food buff that came from a food you just ate: its length against the food's own gives
-- this character's Gourmand rank (food on the list), or the food's own length (food that isn't)
local function LearnFood()
    if not eating.id or GetTime() - eating.at > 60 then return end
    local aura = FoodAura()
    if not aura then return end
    local dur, exp = aura.duration, aura.expirationTime
    if not (Readable(dur) and Readable(exp)) or type(dur) ~= "number" or dur <= 0 then return end
    -- only a buff that came on after you started eating (not one you already had)
    if exp - dur < eating.start - 5 then return end
    local key = eating.id .. ":" .. exp
    if learnedFoodBuff == key then return end
    learnedFoodBuff = key
    LoadPresets()
    local listed = presetDurations[eating.id]
    if listed and listed >= MIN_LASTING then
        local ratio = dur / (listed * 60)
        local rank = math.floor((ratio - 1) * 3 + 0.5)
        if rank < 0 or rank > 3 or math.abs(ratio - GourmandScale(rank)) > 0.03 then return end   -- doesn't fit: leave it
        local c = QPP:ConsDB()
        if c.gourmand ~= rank then
            local before = c.gourmand
            c.gourmand = rank
            if rank > 0 or before then
                QPP:Print(rank > 0
                    and ("Gourmand rank %d found on your food buff: food counts as lasting %d%% longer on this character."):format(rank, ({ 33, 67, 100 })[rank])
                    or "No Gourmand on your food buff: food counts at its own length on this character.")
            end
            QPP:RefreshConsumables()
        end
    elseif dur >= MIN_LASTING * 60 then
        -- not on the list: keep its own length (without this character's Gourmand)
        QPP.db.consDurations = QPP.db.consDurations or {}
        local minutes = math.floor(dur / 60 / GourmandScale(QPP:GourmandRank()) + 0.5)
        if QPP.db.consDurations[eating.id] ~= minutes then
            QPP.db.consDurations[eating.id] = minutes
            QPP:RefreshConsumables()
        end
    end
end

local function LearnDurations()
    if InCombatLockdown() or not (C_Item and C_Item.GetItemSpell) then return end
    for _, e in ipairs(QPP:GetConsumables()) do
        local spellID = itemSpell[e.id]
        if spellID == nil then
            local ok, _, id = pcall(C_Item.GetItemSpell, e.id)
            spellID = (ok and id) or false
            itemSpell[e.id] = spellID
        end
        if spellID then
            local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
            if ok and type(aura) == "table" and not (issecretvalue and issecretvalue(aura.duration))
                and type(aura.duration) == "number" and aura.duration > 0 then
                if QPP:IsGourmandFood(e.id) then
                    -- its own aura is the eating (the buff comes after): note what you're eating
                    local now = GetTime()
                    if eating.id ~= e.id or now - eating.at > 40 then eating.start = now end
                    eating.id, eating.at = e.id, now
                elseif aura.duration >= MIN_LASTING * 60 then
                    QPP.db.consDurations = QPP.db.consDurations or {}
                    local minutes = math.floor(aura.duration / 60 + 0.5)
                    if QPP.db.consDurations[e.id] ~= minutes then
                        QPP.db.consDurations[e.id] = minutes
                        QPP:RefreshConsumables()
                    end
                else
                    -- a short buff: shown, never counted by raid time
                    QPP.db.consShortMeasured = QPP.db.consShortMeasured or {}
                    local seconds = math.floor(aura.duration + 0.5)
                    if QPP.db.consDurations then QPP.db.consDurations[e.id] = nil end
                    if QPP.db.consShortMeasured[e.id] ~= seconds then
                        QPP.db.consShortMeasured[e.id] = seconds
                        QPP:RefreshConsumables()
                    end
                end
            end
        end
    end
    LearnFood()
end

local function SnapshotBank()
    if not bankOpen then return end
    local db = QPP:ConsDB()
    for _, e in ipairs(db.items) do
        QPP:ConsumableCounts(e.id)
        local r = QPP.recipes and QPP.recipes[e.id]   -- and its crafting mats (Buy mats)
        if r then for k = 2, #r do QPP:ConsumableCounts(r[k][1]) end end
    end
    db.bankSeenAt = time()
end

function QPP:BankSeenAt()
    return self:ConsDB().bankSeenAt
end

function QPP:IsAuctionHouseOpen() return ahOpen end
function QPP:IsBankOpen() return bankOpen end

---------------------------------------------------------------------------
-- Moving between bank and bags (at the bank)
--   "out": bank to bags: what each item still needs to reach your Want, which follows your raid
--          time (the yellow numbers); with all = true, everything on your list that's in the bank
--   "in":  bags to bank: everything on your list
-- Room is checked first (partial stacks, then free slots), and again on every move. One move
-- at a time: the next waits until the game has finished the last one.
---------------------------------------------------------------------------
local move = { active = false }
-- Surplus taken out of the bank during this bank visit, per item: those are over your raid's
-- need, so they don't count towards it (otherwise every press of Take surplus would find the
-- same surplus again, and Take for raid would leave the raid short)
local surplusOut = {}
QPP.bankMove = move

-- Forever's bank: the base bank and each bank bag are "character bank tabs";
-- older layouts: the bank container plus bank bag slots
local function BankBags()
    local list = {}
    if Enum and Enum.BagIndex then
        for i = 1, 9 do
            local id = Enum.BagIndex["CharacterBankTab_" .. i]
            if id and C_Container.GetContainerNumSlots(id) > 0 then list[#list + 1] = id end
        end
    end
    if #list == 0 then
        local main = (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or BANK_CONTAINER or -1
        if C_Container.GetContainerNumSlots(main) > 0 then list[#list + 1] = main end
        local first = (NUM_BAG_SLOTS or 4) + 1
        for bag = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do
            if C_Container.GetContainerNumSlots(bag) > 0 then list[#list + 1] = bag end
        end
    end
    return list
end

-- your bags, without the reagent bag (it only takes crafting reagents)
local function PlayerBags()
    local reagentBag = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or REAGENTBAG_CONTAINER
    local list = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        if bag ~= reagentBag and C_Container.GetContainerNumSlots(bag) > 0 then list[#list + 1] = bag end
    end
    return list
end

local function MaxStack(id)
    local n = C_Item.GetItemMaxStackSizeByID and C_Item.GetItemMaxStackSizeByID(id)
    if not (n and n > 0) then n = select(8, ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id)) end
    return (n and n > 0) and n or 1
end

-- general bags only (no profession bags): the free slots anything can go into
local function GeneralFree(bags)
    local n = 0
    for _, bag in ipairs(bags) do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if free and (not family or family == 0) then n = n + free end
    end
    return n
end

local function EachSlot(bags, fn)
    for _, bag in ipairs(bags) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            if fn(bag, slot, C_Container.GetContainerItemInfo(bag, slot)) then return end
        end
    end
end

-- item IDs in your bags (and bank, while it's open): for adding items by name
function QPP:OwnedItemIDs()
    local bags = PlayerBags()
    if bankOpen then for _, bag in ipairs(BankBags()) do bags[#bags + 1] = bag end end
    local ids, seen = {}, {}
    EachSlot(bags, function(_, _, info)
        if info and info.itemID and not seen[info.itemID] then
            seen[info.itemID] = true
            ids[#ids + 1] = info.itemID
        end
    end)
    return ids
end

-- Charges per item (oils and the like): each charge is one use, lasting the item's duration,
-- like one potion. Items with charges are counted in charges (bags, bank, want); Need stays in
-- items to buy. 1 = no charges. The highest number seen is kept.
-- Where it comes from, first that works:
--   1. what you carry: the game counts uses and items separately (uses / items = charges;
--      a copy that's partly used makes it lower, so the highest seen is kept)
--   2. the tooltips of the copies you carry (and in your bank while it's open)
--   3. the item's own tooltip, for things you don't have yet
local chargesChecked = {}
local tipRead = {}   -- tooltips read this session: [id] = { bag = true, item = true }

-- The game's own "%d Charges" line, made into patterns that must match a whole tooltip line
-- (so a description's numbers never count); plus plain English as a fallback.
local chargePatterns
local function ChargePatterns()
    if chargePatterns then return chargePatterns end
    chargePatterns = {}
    local fmt = type(ITEM_SPELL_CHARGES) == "string" and ITEM_SPELL_CHARGES or nil
    if fmt and fmt:find("%%d") then
        -- "|4Charge:Charges;": one pattern with each form
        local single, plural = fmt:match("|4([^:;]*):([^;]*);")
        for _, word in ipairs(single and { single, plural } or { false }) do
            local text = word and fmt:gsub("|4[^;]*;", word) or fmt
            local p = text:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
            p = p:gsub("%%d", "(%%d+)")
            chargePatterns[#chargePatterns + 1] = "^%s*" .. p:lower() .. "%s*$"
        end
    end
    chargePatterns[#chargePatterns + 1] = "^%s*(%d+)%s+charges?%s*$"
    chargePatterns[#chargePatterns + 1] = "^%s*charges?%s*:%s*(%d+)%s*$"
    return chargePatterns
end

local function ChargesInText(text)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return nil end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
    for _, p in ipairs(ChargePatterns()) do
        local n = tonumber(text:match(p))
        if n then return n end
    end
end

local function ChargesInTooltip(data)
    if not (data and data.lines) then return nil end
    for _, line in ipairs(data.lines) do
        if TooltipUtil and TooltipUtil.SurfaceArgs and line.leftText == nil then pcall(TooltipUtil.SurfaceArgs, line) end
        local n = ChargesInText(line.leftText) or ChargesInText(line.rightText)
        if n then return n end
    end
end

-- the classic way: a hidden tooltip of our own, read line by line
local scanTip
local function ScanTip()
    if not scanTip then
        local ok, tip = pcall(CreateFrame, "GameTooltip", "QuintasRaidConsumablesScanTip", nil, "GameTooltipTemplate")
        if not ok then return nil end
        scanTip = tip
    end
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    return scanTip
end

local function ScanTipLines(tip)
    local lines = {}
    for i = 1, tip:NumLines() do
        local left = _G["QuintasRaidConsumablesScanTipTextLeft" .. i]
        local right = _G["QuintasRaidConsumablesScanTipTextRight" .. i]
        lines[#lines + 1] = { left and left:GetText(), right and right:GetText() }
    end
    tip:Hide()
    return lines
end

local function ChargesInLines(lines)
    for _, l in ipairs(lines) do
        local n = ChargesInText(l[1]) or ChargesInText(l[2])
        if n then return n end
    end
end

local function ChargesFromScanTooltip(id, bag, slot)
    local tip = ScanTip()
    if not tip then return nil end
    local ok
    if bag then ok = pcall(tip.SetBagItem, tip, bag, slot) else ok = pcall(tip.SetItemByID, tip, id) end
    if not ok then tip:Hide(); return nil end
    return ChargesInLines(ScanTipLines(tip))
end

local function KeepCharges(id, n)
    if not n or n < 2 then return false end
    QPP.db.consCharges = QPP.db.consCharges or {}
    if (QPP.db.consCharges[id] or 1) >= n then return false end
    QPP.db.consCharges[id] = n
    return true
end

-- uses / items of what you have (bags, plus the bank while it's open)
local function ChargesFromCounts(id)
    local items = ItemCount(id, bankOpen, false)
    if items <= 0 then return nil end
    local uses = ItemCount(id, bankOpen, true)
    if uses > items then return math.ceil(uses / items) end
end

-- Only weapon buffs (oils, stones, poisons, imbue scrolls) can have charges
local function MayHaveCharges(id)
    if QPP.knownCharges and QPP.knownCharges[id] then return true end
    LoadPresets()
    if presetSections[id] then return presetSections[id] == "weapon" end
    local i = QPP:FindConsumable(id)
    local entry = i and QPP:GetConsumables()[i]
    if entry then return QPP:ConsumableSection(entry) == "weapon" end
    return false
end

function QPP:ConsumableCharges(id)
    -- 1.1.0 test builds read numbers out of descriptions as charges: forget those once
    if not self.db.consChargesChecked then
        self.db.consCharges, self.db.consChargesChecked = nil, true
    end
    if not MayHaveCharges(id) then return 1 end
    -- known from outside the game (the item doesn't say): never fewer than that
    local knownN = self.knownCharges and self.knownCharges[id]
    if knownN then KeepCharges(id, knownN) end
    local saved = self.db.consCharges and self.db.consCharges[id]
    local now = GetTime()
    if chargesChecked[id] and now - chargesChecked[id] < 10 then return saved or 1 end
    chargesChecked[id] = now
    local found = KeepCharges(id, ChargesFromCounts(id))
    -- tooltips: once a session each (the counts above are checked every time)
    local read = tipRead[id] or {}
    tipRead[id] = read
    -- a copy you have
    if not read.bag then
        local bags = PlayerBags()
        if bankOpen then for _, bag in ipairs(BankBags()) do bags[#bags + 1] = bag end end
        EachSlot(bags, function(bag, slot, info)
            if info and info.itemID == id then
                read.bag = true
                local n
                if C_TooltipInfo and C_TooltipInfo.GetBagItem then
                    local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
                    n = ok and ChargesInTooltip(data) or nil
                end
                n = n or ChargesFromScanTooltip(id, bag, slot)
                if KeepCharges(id, n) then found = true end
                return true   -- one copy is enough
            end
        end)
    end
    -- the item itself, for things you don't have (may need loading first)
    if not read.item then
        read.item = true
        local function Read()
            local n
            if C_TooltipInfo and C_TooltipInfo.GetItemByID then
                local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
                n = ok and ChargesInTooltip(data) or nil
            end
            n = n or ChargesFromScanTooltip(id)
            if KeepCharges(id, n) then QPP:RefreshConsumables() end
        end
        if Item and Item.CreateFromItemID then Item:CreateFromItemID(id):ContinueOnItemLoad(Read) else Read() end
    end
    if found then QPP:RefreshConsumables() end
    return (self.db.consCharges and self.db.consCharges[id]) or 1
end

-- For /qrc check: what the game says about an item's charges, every way we ask
function QPP:ChargesReport(id)
    local r = {
        items = ItemCount(id, bankOpen, false), uses = ItemCount(id, bankOpen, true),
        fromCounts = ChargesFromCounts(id), saved = self.db.consCharges and self.db.consCharges[id],
    }
    EachSlot(PlayerBags(), function(bag, slot, info)
        if info and info.itemID == id then
            if C_TooltipInfo and C_TooltipInfo.GetBagItem then
                local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
                if ok and data and data.lines then
                    r.tooltip = {}
                    for _, line in ipairs(data.lines) do
                        if TooltipUtil and TooltipUtil.SurfaceArgs and line.leftText == nil then pcall(TooltipUtil.SurfaceArgs, line) end
                        local l, rt = line.leftText, line.rightText
                        if issecretvalue and (issecretvalue(l) or issecretvalue(rt)) then l, rt = "(secret)", nil end
                        r.tooltip[#r.tooltip + 1] = tostring(l or "") .. (rt and ("  ||  " .. tostring(rt)) or "")
                    end
                end
            end
            local tip = ScanTip()
            if tip and pcall(tip.SetBagItem, tip, bag, slot) then
                r.scanTip = {}
                for _, l in ipairs(ScanTipLines(tip)) do
                    r.scanTip[#r.scanTip + 1] = tostring(l[1] or "") .. (l[2] and ("  ||  " .. tostring(l[2])) or "")
                end
            end
            return true
        end
    end)
    return r
end

-- one pass over some bags: per item, how many and in which stack sizes
local function Index(bags)
    local index = {}
    EachSlot(bags, function(_, _, info)
        if info and info.itemID then
            local e = index[info.itemID] or { count = 0, stacks = {} }
            e.count = e.count + info.stackCount
            e.stacks[#e.stacks + 1] = info.stackCount
            index[info.itemID] = e
        end
    end)
    return index
end

local function StackRoom(entry, maxStack)
    local room = 0
    for _, c in ipairs(entry and entry.stacks or {}) do room = room + math.max(0, maxStack - c) end
    return room
end

-- What would move, and what won't fit: { tasks, total, short, slotsShort, free, shortNames }
function QPP:PlanBankMove(direction, all)
    local bank, bags = BankBags(), PlayerBags()
    local bagIndex, bankIndex = Index(bags), Index(bank)
    local toIndex = direction == "out" and bagIndex or bankIndex
    local pool = GeneralFree(direction == "out" and bags or bank)
    local plan = { tasks = {}, total = 0, short = 0, slots = 0, slotsShort = 0, free = pool, shortNames = {} }
    for _, e in ipairs(self:GetConsumables()) do
        local inBags = bagIndex[e.id] and bagIndex[e.id].count or 0
        local inBank = bankIndex[e.id] and bankIndex[e.id].count or 0
        local amount, why
        if direction == "out" and all and all ~= "extra" then
            amount = inBank
        elseif direction == "out" then
            local charges = self:ConsumableCharges(e.id)
            local inMail = (MailDB()[e.id] or 0) * charges   -- on its way to your bags
            local haveBags = (charges > 1 and ItemCount(e.id, false, true) or inBags) - (surplusOut[e.id] or 0) * charges
            local want = self:ConsumableWant(e)
            local missing = math.max(0, want - math.max(0, haveBags) - inMail)
            local forRaid = math.min(inBank, math.ceil(missing / charges))
            why = ("want %d, bags %d, bank %d, mail %d, surplus out %d"):format(want, haveBags, inBank, inMail, surplusOut[e.id] or 0)
            if all == "extra" then
                amount = e.skip and 0 or inBank - forRaid   -- only what's over the raid's need
            else
                amount = e.skip and 0 or forRaid
            end
        else
            amount = inBags
        end
        if amount > 0 then
            local maxStack = MaxStack(e.id)
            local fit = math.min(amount, StackRoom(toIndex[e.id], maxStack))
            local rest = amount - fit
            local slots = math.ceil(rest / maxStack)
            plan.slots = plan.slots + slots   -- free slots this move takes up
            local use = math.min(slots, pool)
            pool = pool - use
            fit = fit + math.min(rest, use * maxStack)
            if fit < amount then
                plan.short = plan.short + (amount - fit)
                plan.slotsShort = plan.slotsShort + (slots - use)
                plan.shortNames[#plan.shortNames + 1] = ("%d x %s"):format(amount - fit, (self:ConsumableInfo(e.id)))
            end
            plan.tasks[#plan.tasks + 1] = { id = e.id, amount = amount, moved = 0, why = why }
            plan.total = plan.total + amount
        end
    end
    return plan
end

local function Locked(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    return info and info.isLocked
end

-- In your chat (only you see it): what the Take buttons took out of the bank, or what went
-- in, item by item, with links
local function ReportMove()
    local parts = {}
    for _, t in ipairs(move.tasks or {}) do
        if t.moved > 0 then
            local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            local ok, name, link = pcall(getInfo, t.id)
            local label = (ok and (link or name)) or QPP:ConsumableInfo(t.id) or ("item " .. t.id)
            parts[#parts + 1] = ("%dx %s"):format(t.moved, label)
        end
    end
    if #parts == 0 then return end
    QPP:Print((move.direction == "out" and "Took from the bank: " or "Put in the bank: ") .. table.concat(parts, ", "))
end

local function FinishMove(text)
    if move.ticker then move.ticker:Cancel() end
    move.active, move.ticker, move.pending = false, nil, nil
    for _, t in ipairs(move.tasks or {}) do
        if move.kind == "extra" and t.moved > 0 then surplusOut[t.id] = (surplusOut[t.id] or 0) + t.moved end
        QPP:Trace("bank %s %s: %s x%d, moved %d (%s)", tostring(move.direction), tostring(move.kind),
            (QPP:ConsumableInfo(t.id)) or tostring(t.id), t.amount, t.moved, t.why or "-")
    end
    if move.direction == "in" then surplusOut = {} end   -- all back in the bank
    QPP:Trace("bank move done: %s", tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    pcall(ReportMove)
    move.result = text
    QPP:RefreshConsumables()
end

-- How many of an item are in these containers right now
local function CountIn(bags, id)
    local n = 0
    EachSlot(bags, function(_, _, info)
        if info and info.itemID == id then n = n + (info.stackCount or 0) end
    end)
    return n
end

-- Each move is counted only once it has arrived: a task is done when the destination holds
-- what it held at the start plus the task's amount. The game can take a moment to move items
-- (and a pickup can do nothing while an earlier move is still on its way), so after each move
-- it waits until the items show up (or a short while has passed), and at the end it checks
-- every item again and finishes anything that didn't arrive.
local MOVE_WAIT, MOVE_TRIES, MOVE_PASSES = 2, 6, 3

local function MoveStep()
    if not bankOpen then return FinishMove("Stopped: the bank was closed.") end
    if InCombatLockdown() then return end
    if CursorHasItem() then
        -- the last move hasn't landed yet; if it never does, put it back where it came from
        move.cursorWaits = (move.cursorWaits or 0) + 1
        if move.cursorWaits > 8 then ClearCursor(); move.cursorWaits = 0 end
        return
    end
    move.cursorWaits = 0
    local from = move.direction == "out" and BankBags() or PlayerBags()
    local to = move.direction == "out" and PlayerBags() or BankBags()
    local p = move.pending
    if p then
        for _, slot in ipairs(p.slots) do if Locked(slot[1], slot[2]) then return end end
        -- wait until the items have arrived, or give up waiting after a moment (counted from what's there)
        if CountIn(to, p.id) < p.expect then
            if GetTime() < p.deadline then return end
            -- it never arrived: try again, and after a few tries leave this item
            local t = p.task
            t.tries = (t.tries or 0) + 1
            if t.tries >= MOVE_TRIES and not t.gaveUp then
                t.gaveUp = true
                move.failed[#move.failed + 1] = ("%d x %s"):format(t.base + t.amount - CountIn(to, t.id), (QPP:ConsumableInfo(t.id)))
            end
        end
        move.pending = nil
    end
    local t = move.tasks[move.index]
    if not t then
        -- everything tried: anything that didn't arrive (and is still there to move) gets another go
        if move.pass < MOVE_PASSES then
            for i, task in ipairs(move.tasks) do
                if not task.gaveUp and task.base + task.amount - CountIn(to, task.id) > 0 and CountIn(from, task.id) > 0 then
                    move.pass, move.index = move.pass + 1, i
                    return
                end
            end
        end
        local moved = 0
        for _, task in ipairs(move.tasks) do moved = moved + task.moved end
        move.moved = moved
        local done = (move.direction == "out" and "Took %d item(s) out of the bank." or "Put %d item(s) in the bank.")
            :format(moved)
        if #move.short > 0 then
            done = done .. " |cffff5050No room for " .. table.concat(move.short, ", ") .. ".|r"
        end
        if #move.failed > 0 then
            done = done .. " |cffff5050Didn't move (try again): " .. table.concat(move.failed, ", ") .. ".|r"
        end
        return FinishMove("|cff40ff40" .. done .. "|r")
    end
    -- what has really arrived so far
    local there = CountIn(to, t.id)
    t.moved = math.max(0, math.min(t.amount, there - t.base))
    local moved = 0
    for _, task in ipairs(move.tasks) do moved = moved + task.moved end
    move.moved = moved
    local remaining = t.base + t.amount - there
    if remaining <= 0 or t.gaveUp then move.index = move.index + 1; return end

    local maxStack = MaxStack(t.id)
    -- source: a stack that moves whole if there is one, otherwise the smallest bigger one (split)
    local sb, ss, sc
    EachSlot(from, function(bag, slot, info)
        if info and info.itemID == t.id and not info.isLocked then
            local c = info.stackCount
            local better
            if not sc then better = true
            elseif (c <= remaining) ~= (sc <= remaining) then better = c <= remaining   -- whole stacks first
            elseif c <= remaining then better = c > sc                                  -- the biggest that fits
            else better = c < sc end                                                    -- else the smallest to split
            if better then sb, ss, sc = bag, slot, c end
        end
    end)
    if not sb then move.index = move.index + 1; return end   -- none left where it was
    -- destination: a stack of the same item with room, otherwise an empty slot in a general bag
    local db, ds, room
    EachSlot(to, function(bag, slot, info)
        if info and info.itemID == t.id and not info.isLocked and info.stackCount < maxStack then
            db, ds, room = bag, slot, maxStack - info.stackCount
            return true
        end
    end)
    if not db then
        for _, bag in ipairs(to) do
            local free, family = C_Container.GetContainerNumFreeSlots(bag)
            if free and free > 0 and (not family or family == 0) then
                for slot = 1, C_Container.GetContainerNumSlots(bag) do
                    if not C_Container.GetContainerItemInfo(bag, slot) then db, ds, room = bag, slot, maxStack; break end
                end
            end
            if db then break end
        end
    end
    if not db then
        t.gaveUp = true
        move.short[#move.short + 1] = ("%d x %s"):format(remaining, (QPP:ConsumableInfo(t.id)))
        move.index = move.index + 1
        return
    end
    local n = math.min(sc, remaining, room)
    if n == sc then C_Container.PickupContainerItem(sb, ss) else C_Container.SplitContainerItem(sb, ss, n) end
    if not CursorHasItem() then
        -- the pickup did nothing (the game is still busy with the last move): try again shortly
        t.tries = (t.tries or 0) + 1
        if t.tries > MOVE_TRIES * 4 then
            t.gaveUp = true
            move.failed[#move.failed + 1] = ("%d x %s"):format(remaining, (QPP:ConsumableInfo(t.id)))
            move.index = move.index + 1
        end
        return
    end
    C_Container.PickupContainerItem(db, ds)
    if CursorHasItem() then
        -- didn't go in: put it back and try again; after a few tries leave this item
        ClearCursor()
        t.tries = (t.tries or 0) + 1
        if t.tries >= MOVE_TRIES then
            t.gaveUp = true
            move.failed[#move.failed + 1] = ("%d x %s"):format(remaining, (QPP:ConsumableInfo(t.id)))
            move.index = move.index + 1
        end
        return
    end
    move.pending = { slots = { { sb, ss }, { db, ds } }, id = t.id, task = t, expect = there + n, deadline = GetTime() + MOVE_WAIT }
    if QPP.UpdateBuyBar then QPP:UpdateBuyBar() end
end

function QPP:StartBankMove(direction, all)
    if not bankOpen then return false, "Open your bank first." end
    if move.active then return false, "Already moving items." end
    if InCombatLockdown() then return false, "Not in combat." end
    if CursorHasItem() then return false, "Put down the item on your cursor first." end
    local plan = self:PlanBankMove(direction, all)
    if #plan.tasks == 0 then
        if direction == "out" then
            if all == "extra" then return false, "No surplus in the bank: only what your raid needs is there." end
            return false, all and "Nothing from your list is in the bank." or "Nothing to take out of the bank: your raid needs are covered."
        end
        return false, "Nothing from your list is in your bags."
    end
    -- what each item's destination holds now: its task is done when that has grown by its amount
    local to = direction == "out" and PlayerBags() or BankBags()
    for _, t in ipairs(plan.tasks) do t.base = CountIn(to, t.id) end
    move.active, move.direction, move.tasks, move.index, move.pass = true, direction, plan.tasks, 1, 1
    move.kind = all == "extra" and "extra" or (all and "all" or "raid")
    move.moved, move.short, move.failed, move.pending, move.result, move.total = 0, {}, {}, nil, nil, plan.total
    move.ticker = C_Timer.NewTicker(0.15, MoveStep)
    if self.UpdateBuyBar then self:UpdateBuyBar() end
    return true
end

function QPP:StopBankMove()
    if move.active then FinishMove("Stopped.") end
end

---------------------------------------------------------------------------
-- Auctionator
---------------------------------------------------------------------------
function QPP:HasAuctionator()
    return Auctionator ~= nil and Auctionator.API ~= nil and Auctionator.API.v1 ~= nil
        and Auctionator.API.v1.GetAuctionPriceByItemID ~= nil
end

-- price in copper (nil if Auctionator has never seen it), and its age in days
function QPP:ConsumablePrice(id)
    if not self:HasAuctionator() then return nil end
    local ok, price = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, CALLER, id)
    local age
    if Auctionator.API.v1.GetAuctionAgeByItemID then
        local okAge, a = pcall(Auctionator.API.v1.GetAuctionAgeByItemID, CALLER, id)
        if okAge then age = a end
    end
    return ok and price or nil, age
end

-- Makes (or replaces) an Auctionator shopping list with the missing amount of each item.
-- At the auction house Auctionator starts searching it straight away.
function QPP:CreateConsumableShoppingList()
    if not (self:HasAuctionator() and Auctionator.API.v1.CreateShoppingList and Auctionator.API.v1.ConvertToSearchString) then
        return false, "Auctionator isn't loaded, so I can't make a shopping list."
    end
    local terms, notLoaded = {}, 0
    for _, e in ipairs(self:GetConsumables()) do
        local need = self:ConsumableBuyNeed(e)
        if need > 0 then
            local name, _, _, loaded = self:ConsumableInfo(e.id)
            if loaded then
                local ok, s = pcall(Auctionator.API.v1.ConvertToSearchString, CALLER,
                    { searchString = name, isExact = true, quantity = need })
                if ok and s then terms[#terms + 1] = s end
            else
                notLoaded = notLoaded + 1
            end
        end
    end
    if #terms == 0 then
        if notLoaded > 0 then return false, "Item details are still loading. Try again in a moment." end
        return false, "Nothing to buy: you have everything on your list."
    end
    local listName = self:ConsOption("listName")
    local ok, err = pcall(Auctionator.API.v1.CreateShoppingList, CALLER, listName, terms)
    if not ok then return false, "Auctionator refused the list: " .. tostring(err) end
    local where = ahOpen and "Searching now." or "Open it in Auctionator's Shopping tab at the auction house."
    return true, ("Shopping list \"%s\" made with %d items. %s"):format(listName, #terms, where)
end

---------------------------------------------------------------------------
-- /qrc check: what the game says about every item on the ready-made list and your list
-- (exists, name, its buff and how long, charges), saved in the addon's saved settings
-- (checkReport) for looking into problems. /reload afterwards writes it to disk.
---------------------------------------------------------------------------
local EXTRA_CHECK = { 13460, 3825, 20079, 20452, 21023, 20520, 287973, 287974, 287978, 287979, 287980 }

function QPP:RunCheck()
    local ids, seen = {}, {}
    local function Add(id) if id and not seen[id] then seen[id] = true; ids[#ids + 1] = id end end
    for _, cat in ipairs(self.consumablePresets) do for _, item in ipairs(cat.items) do Add(item[1]) end end
    for _, e in ipairs(self:GetConsumables()) do Add(e.id) end
    for _, id in ipairs(EXTRA_CHECK) do Add(id) end
    for _, id in ipairs(ids) do
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
    self:Print(("Checking %d items..."):format(#ids))
    C_Timer.After(3, function()
        LoadPresets()
        local onList = {}
        for _, e in ipairs(self:GetConsumables()) do onList[e.id] = true end
        local report = { time = date("%Y-%m-%d %H:%M:%S"), build = table.concat({ GetBuildInfo() }, " "),
                         class = self:PlayerClass(), items = {} }
        local missing = 0
        for _, id in ipairs(ids) do
            local r = { id = id, exists = self:ConsumableExists(id), onList = onList[id] or nil }
            local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            local ok, name, _, _, _, _, itemType, subType = pcall(getInfo, id)
            if ok then r.name, r.type, r.subType = name, itemType, subType end
            local okSpell, spellName, spellID = pcall(C_Item.GetItemSpell, id)
            if okSpell and spellID then
                r.spell = spellID .. " " .. tostring(spellName)
                local desc = C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID)
                if type(desc) == "string" and not (issecretvalue and issecretvalue(desc)) then r.desc = desc end
            end
            local seconds, lasting, from = self:ConsumableShownDuration(id)
            r.duration = seconds and (("%d sec, %s%s"):format(seconds, tostring(from), lasting and "" or ", short"))
                or "none"
            r.bags, r.uses = ItemCount(id, false, false), ItemCount(id, false, true)
            if r.bags > 0 and (onList[id] or presetSections[id] == "weapon") then
                r.charges = self:ChargesReport(id)
            end
            if not r.exists then missing = missing + 1 end
            report.items[#report.items + 1] = r
        end
        self.db.checkReport = report
        self:Print(("Done: %d items, %d the game doesn't know. Type /reload so it's saved to disk."):format(#ids, missing))
    end)
end
QPP.commands.check = function() QPP:RunCheck() end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local refreshQueued = false
function QPP:RefreshConsumables()
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0.2, function()
        refreshQueued = false
        if QPP.UpdateConsumablesWindow then QPP:UpdateConsumablesWindow() end
    end)
end

local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_AURA", "player")
for _, ev in ipairs({ "PLAYER_REGEN_ENABLED", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED",
                      "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "GET_ITEM_INFO_RECEIVED",
                      "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED",
                      "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED" }) do
    pcall(events.RegisterEvent, events, ev)
end
local learnQueued, reagentsQueued = false, false
events:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_ENTERING_WORLD" or event == "SPELLS_CHANGED" then
        -- class reagents, once the spellbook has settled
        if reagentsQueued then return end
        reagentsQueued = true
        C_Timer.After(3, function()
            reagentsQueued = false
            local ok, err = pcall(QPP.OfferClassReagents, QPP)
            if not ok then QPP.reagentError = tostring(err) end
            local okG, errG = pcall(QPP.ScanGourmand, QPP)
            if not okG then QPP:Trace("gourmand scan failed: %s", tostring(errG)) end
            pcall(QPP.PreloadEngineering, QPP)
        end)
        return
    end
    if event == "UNIT_AURA" or event == "PLAYER_REGEN_ENABLED" then
        if (event == "UNIT_AURA" and unit ~= "player") or learnQueued then return end
        learnQueued = true
        C_Timer.After(1, function() learnQueued = false; LearnDurations() end)
        return
    elseif event == "BANKFRAME_OPENED" then
        mailOpen = false   -- one of these at a time: the mailbox is closed now
        bankOpen = true
        surplusOut = {}
        SnapshotBank()
        if QPP:ConsOption("openAtBank") and QPP.ShowConsumablesWindow then QPP:ShowConsumablesWindow("bank") end
    elseif event == "BANKFRAME_CLOSED" then
        SnapshotBank()
        bankOpen = false
        move.result = nil
        if move.active then FinishMove("Stopped: the bank was closed.") end
        if QPP.HideConsumablesWindow then QPP:HideConsumablesWindow("bank") end
    elseif event == "AUCTION_HOUSE_SHOW" then
        QPP:Trace("auction house opened (mailbox marked open: %s)", tostring(mailOpen))
        mailOpen = false
        ahOpen = true
        if QPP:ConsOption("openAtAH") and QPP.ShowConsumablesWindow then QPP:ShowConsumablesWindow("ah") end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ahOpen = false
        if QPP.HideConsumablesWindow then QPP:HideConsumablesWindow("ah") end
    elseif event == "MAIL_SHOW" then
        QPP:Trace("mailbox opened")
        mailOpen = true   -- counted once the inbox has loaded (MAIL_INBOX_UPDATE)
        return
    elseif event == "MAIL_INBOX_UPDATE" then
        if not mailOpen then return end
        ScanMail()
    elseif event == "MAIL_CLOSED" then
        if mailOpen then QPP:Trace("mailbox closed") end
        mailOpen = false
    elseif (event == "BAG_UPDATE_DELAYED" or event == "PLAYERBANKSLOTS_CHANGED") and bankOpen then
        SnapshotBank()
    end
    if event == "BAG_UPDATE_DELAYED" and MailboxOpen() then ScanMail() end
    QPP:RefreshConsumables()
end)
