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
local presetNames, presetDurations, presetSections = {}, {}, {}
local function LoadPresets()
    if next(presetNames) then return end
    for _, cat in ipairs(QPP.consumablePresets) do
        for _, item in ipairs(cat.items) do
            presetNames[item[1]] = item[2]
            presetDurations[item[1]] = item[4]
            presetSections[item[1]] = cat.section
        end
    end
end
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

function QPP:AddConsumable(id, want)
    if not id or self:FindConsumable(id) then return false end
    table.insert(self:GetConsumables(), { id = id, want = math.max(0, want or 1) })
    self:RefreshConsumables()
    return true
end

function QPP:RemoveConsumable(id)
    local i = self:FindConsumable(id)
    if i then table.remove(self:GetConsumables(), i) end
    self:RefreshConsumables()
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
QPP.consSections[#QPP.consSections + 1] = { key = "other", label = "Other" }
sectionKeys.other = true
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
    if name:find("juju") then return "juju" end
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
-- Counting: bags live; bank live when the game knows it, otherwise as last seen
---------------------------------------------------------------------------
local function ItemCount(id, includeBank, includeCharges)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, includeBank, includeCharges) or 0 end
    return GetItemCount(id, includeBank, includeCharges) or 0
end

-- bags, bank, remembered (true = bank number is from your last bank visit)
function QPP:ConsumableCounts(id)
    local charged = self:ConsumableCharges(id) > 1   -- counted in charges (uses left)
    local bags = ItemCount(id, false, charged)
    local live = math.max(0, ItemCount(id, true, charged) - bags)
    local snapshot = self:ConsDB().bank
    if bankOpen or live > 0 then
        snapshot[id] = live
        return bags, live, false
    end
    local seen = snapshot[id] or 0
    return bags, seen, seen > 0
end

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
-- the ready-made list and haven't been measured in game yet. Only lasting buffs count: under
-- 10 minutes (a potion's 20 seconds, say) is treated as used instantly, so you set its amount.
local MIN_LASTING = 10
local UNITS = {
    hour = 60, hours = 60, hr = 60, hrs = 60,
    min = 1, mins = 1, minute = 1, minutes = 1,
    sec = 1 / 60, secs = 1 / 60, second = 1 / 60, seconds = 1 / 60,
}
local detecting, noDuration = {}, {}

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
    if detecting[id] or noDuration[id] or not (C_Item and C_Item.GetItemSpell) then return end
    detecting[id] = true
    local function Read(spellID)
        local desc = C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID)
        if type(desc) ~= "string" or desc == "" then return false end
        detecting[id] = nil
        local minutes = LongestMinutes(desc)
        if minutes and minutes >= MIN_LASTING then
            QPP.db.consDetected = QPP.db.consDetected or {}
            QPP.db.consDetected[id] = math.floor(minutes + 0.5)
            QPP:RefreshConsumables()
        else
            noDuration[id] = true   -- instant (asked again next session)
        end
        return true
    end
    local function WithItem()
        local ok, _, spellID = pcall(C_Item.GetItemSpell, id)
        if not ok or not spellID then detecting[id] = nil; noDuration[id] = true; return end
        if Read(spellID) then return end
        if Spell and Spell.CreateFromSpellID then
            Spell:CreateFromSpellID(spellID):ContinueOnSpellLoad(function()
                if not Read(spellID) then detecting[id] = nil; noDuration[id] = true end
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

-- Buff duration in minutes; nil = instant. Second: measured in game. Third: where it came from
-- ("measured", "list" = the ready-made list's classic duration, "description" = the item's text)
function QPP:ConsumableDuration(id)
    local learned = self.db.consDurations and self.db.consDurations[id]
    if learned then return learned, true, "measured" end
    LoadPresets()
    if presetNames[id] then return presetDurations[id], false, presetDurations[id] and "list" or nil end
    local detected = self.db.consDetected and self.db.consDetected[id]
    if detected then return detected, false, "description" end
    DetectDuration(id)
    return nil, false, nil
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

-- How many you want: raid time / duration (rounded up), or the fixed amount
function QPP:ConsumableWant(entry)
    if self:ConsumableByTime(entry) then
        local minutes = self:ConsumableDuration(entry.id)
        return math.ceil(self:GetRaidHours() * 60 / minutes - 0.0001)
    end
    return entry.want
end

-- Skipped items stay on the list (counts still shown) but are never bought
function QPP:SetConsumableSkip(id, skip)
    local i = self:FindConsumable(id)
    if i then self:GetConsumables()[i].skip = skip or nil end
    self:RefreshConsumables()
end

function QPP:ConsumableNeed(entry)
    local bags, bank = self:ConsumableCounts(entry.id)
    local want = self:ConsumableWant(entry)
    if entry.skip then return 0, bags, bank, want end
    -- with charges, bags, bank and want are in charges; what to buy is in items
    return math.ceil(math.max(0, want - bags - bank) / self:ConsumableCharges(entry.id)), bags, bank, want
end

-- Learn real durations: when one of your items' buffs is on you out of combat, read how long it lasts
local itemSpell = {}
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
                QPP.db.consDurations = QPP.db.consDurations or {}
                local minutes = math.floor(aura.duration / 60 + 0.5)
                if minutes > 0 and QPP.db.consDurations[e.id] ~= minutes then
                    QPP.db.consDurations[e.id] = minutes
                    QPP:RefreshConsumables()
                end
            end
        end
    end
end

local function SnapshotBank()
    if not bankOpen then return end
    local db = QPP:ConsDB()
    for _, e in ipairs(db.items) do QPP:ConsumableCounts(e.id) end
    db.bankSeenAt = time()
end

function QPP:BankSeenAt()
    return self:ConsDB().bankSeenAt
end

function QPP:IsAuctionHouseOpen() return ahOpen end
function QPP:IsBankOpen() return bankOpen end

---------------------------------------------------------------------------
-- Moving between bank and bags (at the bank)
--   "out": bank to bags: what each item still needs to reach your Want (the yellow numbers)
--   "in":  bags to bank: everything on your list (extrasOnly = just what's above your Want)
-- Room is checked first (partial stacks, then free slots), and again on every move. One move
-- at a time: the next waits until the game has finished the last one.
---------------------------------------------------------------------------
local move = { active = false }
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
-- items to buy. The number comes from the tooltips of the copies you carry (and in your bank
-- while it's open), else from the item's own tooltip; the highest seen is kept.
-- 1 = no charges.
local chargesChecked = {}

local function ChargesInText(text)
    if type(text) ~= "string" then return nil end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
    return tonumber(text:match("(%d+)%s*charges?"))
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
local function ChargesFromScanTooltip(id)
    if not scanTip then
        local ok, tip = pcall(CreateFrame, "GameTooltip", "QuintasRaidConsumablesScanTip", nil, "GameTooltipTemplate")
        if not ok then return nil end
        scanTip = tip
    end
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    if not pcall(scanTip.SetItemByID, scanTip, id) then return nil end
    for i = 1, scanTip:NumLines() do
        local left = _G["QuintasRaidConsumablesScanTipTextLeft" .. i]
        local right = _G["QuintasRaidConsumablesScanTipTextRight" .. i]
        local n = ChargesInText(left and left:GetText()) or ChargesInText(right and right:GetText())
        if n then scanTip:Hide(); return n end
    end
    scanTip:Hide()
end

local function KeepCharges(id, n)
    if not n or n < 2 then return false end
    QPP.db.consCharges = QPP.db.consCharges or {}
    if (QPP.db.consCharges[id] or 1) >= n then return false end
    QPP.db.consCharges[id] = n
    return true
end

function QPP:ConsumableCharges(id)
    local saved = self.db.consCharges and self.db.consCharges[id]
    local now = GetTime()
    if chargesChecked[id] and now - chargesChecked[id] < 10 then return saved or 1 end
    chargesChecked[id] = now
    if C_TooltipInfo then
        local found = false
        -- the copies you have
        if C_TooltipInfo.GetBagItem then
            local bags = PlayerBags()
            if bankOpen then for _, bag in ipairs(BankBags()) do bags[#bags + 1] = bag end end
            EachSlot(bags, function(bag, slot, info)
                if info and info.itemID == id then
                    local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
                    if ok and KeepCharges(id, ChargesInTooltip(data)) then found = true end
                end
            end)
        end
        -- the item itself (may need loading first)
        if C_TooltipInfo.GetItemByID then
            local function Read()
                local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
                local n = ok and ChargesInTooltip(data) or ChargesFromScanTooltip(id)
                if KeepCharges(id, n) then QPP:RefreshConsumables() end
            end
            if Item and Item.CreateFromItemID then Item:CreateFromItemID(id):ContinueOnItemLoad(Read) else Read() end
        end
        if found then QPP:RefreshConsumables() end
    end
    return (self.db.consCharges and self.db.consCharges[id]) or 1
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
function QPP:PlanBankMove(direction, extrasOnly)
    local bank, bags = BankBags(), PlayerBags()
    local bagIndex, bankIndex = Index(bags), Index(bank)
    local toIndex = direction == "out" and bagIndex or bankIndex
    local pool = GeneralFree(direction == "out" and bags or bank)
    local plan = { tasks = {}, total = 0, short = 0, slots = 0, slotsShort = 0, free = pool, shortNames = {} }
    for _, e in ipairs(self:GetConsumables()) do
        local inBags = bagIndex[e.id] and bagIndex[e.id].count or 0
        local inBank = bankIndex[e.id] and bankIndex[e.id].count or 0
        local amount
        if direction == "out" then
            local charges = self:ConsumableCharges(e.id)
            local missing = math.max(0, self:ConsumableWant(e) - (charges > 1 and ItemCount(e.id, false, true) or inBags))
            amount = e.skip and 0 or math.min(inBank, math.ceil(missing / charges))
        else
            local keep = math.ceil(self:ConsumableWant(e) / self:ConsumableCharges(e.id))   -- in items
            amount = extrasOnly and math.max(0, inBags - keep) or inBags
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
            plan.tasks[#plan.tasks + 1] = { id = e.id, amount = amount, moved = 0 }
            plan.total = plan.total + amount
        end
    end
    return plan
end

local function Locked(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    return info and info.isLocked
end

local function FinishMove(text)
    if move.ticker then move.ticker:Cancel() end
    move.active, move.ticker, move.pending = false, nil, nil
    move.result = text
    QPP:RefreshConsumables()
end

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
    if move.pending then
        for _, p in ipairs(move.pending) do if Locked(p[1], p[2]) then return end end
        move.pending = nil
    end
    local t = move.tasks[move.index]
    if not t then
        local done = (move.direction == "out" and "Took %d item(s) out of the bank." or "Put %d item(s) in the bank.")
            :format(move.moved)
        if #move.short > 0 then
            done = done .. " |cffff5050No room for " .. table.concat(move.short, ", ") .. ".|r"
        end
        return FinishMove("|cff40ff40" .. done .. "|r")
    end
    local remaining = t.amount - t.moved
    if remaining <= 0 then move.index = move.index + 1; return end

    local from = move.direction == "out" and BankBags() or PlayerBags()
    local to = move.direction == "out" and PlayerBags() or BankBags()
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
        move.short[#move.short + 1] = ("%d x %s"):format(remaining, (QPP:ConsumableInfo(t.id)))
        move.index = move.index + 1
        return
    end
    local n = math.min(sc, remaining, room)
    if n == sc then C_Container.PickupContainerItem(sb, ss) else C_Container.SplitContainerItem(sb, ss, n) end
    C_Container.PickupContainerItem(db, ds)
    if CursorHasItem() then   -- didn't go in: put it back and leave this item
        ClearCursor()
        move.short[#move.short + 1] = ("%d x %s"):format(remaining, (QPP:ConsumableInfo(t.id)))
        move.index = move.index + 1
        return
    end
    t.moved, move.moved = t.moved + n, move.moved + n
    move.pending = { { sb, ss }, { db, ds } }
    if QPP.UpdateBuyBar then QPP:UpdateBuyBar() end
end

function QPP:StartBankMove(direction, extrasOnly)
    if not bankOpen then return false, "Open your bank first." end
    if move.active then return false, "Already moving items." end
    if InCombatLockdown() then return false, "Not in combat." end
    if CursorHasItem() then return false, "Put down the item on your cursor first." end
    local plan = self:PlanBankMove(direction, extrasOnly)
    if #plan.tasks == 0 then
        return false, direction == "out" and "Nothing to take out of the bank." or "Nothing to put in the bank."
    end
    move.active, move.direction, move.tasks, move.index = true, direction, plan.tasks, 1
    move.moved, move.short, move.pending, move.result, move.total = 0, {}, nil, nil, plan.total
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
        local need = self:ConsumableNeed(e)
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
                      "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "GET_ITEM_INFO_RECEIVED" }) do
    pcall(events.RegisterEvent, events, ev)
end
local learnQueued = false
events:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_AURA" or event == "PLAYER_REGEN_ENABLED" then
        if (event == "UNIT_AURA" and unit ~= "player") or learnQueued then return end
        learnQueued = true
        C_Timer.After(1, function() learnQueued = false; LearnDurations() end)
        return
    elseif event == "BANKFRAME_OPENED" then
        bankOpen = true
        SnapshotBank()
        if QPP:ConsOption("openAtBank") and QPP.ShowConsumablesWindow then QPP:ShowConsumablesWindow("bank") end
    elseif event == "BANKFRAME_CLOSED" then
        SnapshotBank()
        bankOpen = false
        move.result = nil
        if move.active then FinishMove("Stopped: the bank was closed.") end
        if QPP.HideConsumablesWindow then QPP:HideConsumablesWindow("bank") end
    elseif event == "AUCTION_HOUSE_SHOW" then
        ahOpen = true
        if QPP:ConsOption("openAtAH") and QPP.ShowConsumablesWindow then QPP:ShowConsumablesWindow("ah") end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ahOpen = false
        if QPP.HideConsumablesWindow then QPP:HideConsumablesWindow("ah") end
    elseif (event == "BAG_UPDATE_DELAYED" or event == "PLAYERBANKSLOTS_CHANGED") and bankOpen then
        SnapshotBank()
    end
    QPP:RefreshConsumables()
end)
