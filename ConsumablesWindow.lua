-- Quinta's Raid Consumables
-- The consumables window (/qrc) and its settings page (Options > AddOns > Quinta's Raid Consumables).
-- Items are grouped in sections, the same as the ready-made list's categories. Click a
-- column heading to sort, click a section header to fold it, right-click an item
-- to move it to another section or remove it.

local _, QPP = ...

local W, H = 858, 500                          -- starting size
local MIN_W, MIN_H, MAX_W, MAX_H = 818, 320, 1400, 1100
local ROW_H, HEADER_H = 22, 20
local MAT_H = 20   -- the mats line under a craftable item

-- Columns. The arrows, icon and name sit on the left; the number columns are
-- measured from the right edge, so when the window gets wider the name column grows.
local COL = {
    skip = 0, move = 22, icon = 50, name = 74,
    remove = -2, buyNow = -24, buyNowW = 78, cost = -108, costW = 88, price = -200, priceW = 88,
    need = -292, mail = -338, bank = -384, bags = -430, want = -476, numW = 44,
    lasts = -522, nameRight = -570,
}

-- Sorting choices; numbers sort biggest first on the first click
local SORTS = {
    { key = "manual", label = "Your order" },
    { key = "name",   label = "Name" },
    { key = "lasts",  label = "Duration", numeric = true },
    { key = "want",   label = "Want", numeric = true },
    { key = "bags",   label = "Bags", numeric = true },
    { key = "bank",   label = "Bank", numeric = true },
    { key = "mail",   label = "Mail", numeric = true },
    { key = "need",   label = "Need", numeric = true },
    { key = "price",  label = "Price", numeric = true },
    { key = "cost",   label = "Cost", numeric = true },
}

local frame, scroll, listChild, totalText, noteText, statusText, addBox, listButton, raidBox, sortDrop, raidCheck
local buyBar   -- the "buy from here" bar at the auction house
local itemRows, headerRows, headings = {}, {}, {}
local matRows = {}   -- the mats line under each craftable item
local autoOpenedBy
local opening = false   -- true while the pack itself is showing the window

local function Status(text)
    if statusText then statusText:SetText(text or "") end
end

local function Money(copper)
    if not copper then return "|cff888888-|r" end
    copper = math.floor(copper + 0.5)
    if GetMoneyString then
        local ok, s = pcall(GetMoneyString, copper, true)
        if ok and s then return s end
    end
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    return ("%dg %ds %dc"):format(g, s, c)
end

-- seconds -> "2h", "1h30", "15m", "2m30", "20s"
local function Duration(seconds)
    if not seconds then return "" end
    seconds = math.floor(seconds + 0.5)
    if seconds >= 3600 then
        local h, m = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
        return m > 0 and ("%dh%02d"):format(h, m) or (h .. "h")
    elseif seconds >= 60 then
        local m, s = math.floor(seconds / 60), seconds % 60
        return s > 0 and ("%dm%02d"):format(m, s) or (m .. "m")
    end
    return seconds .. "s"
end

-- the same in words, for tooltips: "2 hours", "30 min", "20 sec"
local function DurationWords(seconds)
    seconds = math.floor(seconds + 0.5)
    if seconds >= 3600 and seconds % 3600 == 0 then
        local h = seconds / 3600
        return h == 1 and "1 hour" or (h .. " hours")
    elseif seconds >= 60 and seconds % 60 == 0 then
        return (seconds / 60) .. " min"
    elseif seconds >= 60 then
        return ("%d min %d sec"):format(math.floor(seconds / 60), seconds % 60)
    end
    return seconds .. " sec"
end

local function SectionLabel(key)
    for _, sec in ipairs(QPP.consSections) do
        if sec.key == key then return sec.label end
    end
    return key
end

---------------------------------------------------------------------------
-- Adding items
---------------------------------------------------------------------------
local function Added(id, ok)
    local name = QPP:ConsumableInfo(id)
    if ok then
        local i = QPP:FindConsumable(id)
        local section = i and SectionLabel(QPP:ConsumableSection(QPP:GetConsumables()[i])) or "?"
        Status(("Added %s to %s. Right-click it to move it to another section."):format(name, section))
    else
        Status(("%s is already on the list."):format(name))
    end
end

-- Names: matched against the ready-made list, your bags (and bank while it's open), and
-- what the game already knows; at the auction house, anything for sale there too.
-- One exact match is added; several (or only partial matches) give a short list to pick from.
local function ItemName(id)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not name then name = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id) end
    return name
end

-- "Rogue", "Rogue, Druid": the class names, in the game's language
local function ClassNames(who)
    local list = type(who) == "table" and who or { who }
    local names = {}
    for _, c in ipairs(list) do
        names[#names + 1] = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c])
            or (c:sub(1, 1) .. c:sub(2):lower())
    end
    return table.concat(names, ", ")
end

local function Matcher(text)
    local lower = strlower(text)
    local m = { exact = {}, partial = {}, seen = {} }
    function m.Consider(id, name, want)
        if not id or not name or m.seen[id] then return end
        local n = strlower(name)
        if n == lower then
            m.seen[id] = true
            m.exact[#m.exact + 1] = { id = id, name = name, want = want }
        elseif n:find(lower, 1, true) then
            m.seen[id] = true
            m.partial[#m.partial + 1] = { id = id, name = name, want = want }
        end
    end
    return m
end

local function LocalMatches(text)
    local m = Matcher(text)
    for _, cat in ipairs(QPP.consumablePresets) do
        for _, item in ipairs(cat.items) do m.Consider(item[1], ItemName(item[1]) or item[2], item[3]) end
    end
    for _, id in ipairs(QPP:OwnedItemIDs()) do m.Consider(id, ItemName(id)) end
    local name, link = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(text)
    if link then m.Consider(tonumber(link:match("item:(%d+)")), name) end
    return m
end

local function AddID(id, want)
    if not QPP:ConsumableExists(id) then Status(("Item %d doesn't exist on Forever."):format(id)); return end
    Added(id, QPP:AddConsumable(id, want or 1))
    addBox:SetText("")
    addBox:ClearFocus()
end

local function PickFrom(text, list)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        Status(("More than one item matches \"%s\": type more of the name."):format(text))
        return
    end
    MenuUtil.CreateContextMenu(addBox, function(_, root)
        root:CreateTitle(("Which one? (\"%s\")"):format(text))
        for i, e in ipairs(list) do
            if i > 20 then root:CreateTitle("... type more of the name to narrow it down"); break end
            local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id)
            root:CreateButton((icon and ("|T%d:14:14|t "):format(icon) or "") .. e.name, function() AddID(e.id, e.want) end)
        end
    end)
end

-- decide from a set of matches: true if something was added or offered
local function Resolve(text, m)
    if #m.exact == 1 then AddID(m.exact[1].id, m.exact[1].want); return true end
    local list = {}
    for _, e in ipairs(m.exact) do list[#list + 1] = e end
    for _, e in ipairs(m.partial) do list[#list + 1] = e end
    if #list == 1 then AddID(list[1].id, list[1].want); return true end
    if #list > 1 then PickFrom(text, list); return true end
    return false
end

-- at the auction house: search its listings by name
local lookup
local lookupEvents = CreateFrame("Frame")
lookupEvents:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    local look = lookup
    lookup = nil
    if not look then return end
    local m = Matcher(look.text)
    for _, r in ipairs(C_AuctionHouse.GetBrowseResults() or {}) do
        local id = r.itemKey and r.itemKey.itemID
        if id then
            local info = C_AuctionHouse.GetItemKeyInfo and C_AuctionHouse.GetItemKeyInfo(r.itemKey)
            local name = (info and info.itemName) or ItemName(id)
            m.Consider(id, name)
            if not m.seen[id] and name then   -- the auction house's own text match counts too
                m.seen[id] = true
                m.partial[#m.partial + 1] = { id = id, name = name }
            end
        end
    end
    if not Resolve(look.text, m) then
        Status(("Nothing called \"%s\" is for sale right now. Try the item's ID, or drag the item onto this window."):format(look.text))
    end
end)

local function LookUpAtAH(text)
    if not (QPP:IsAuctionHouseOpen() and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery) then return false end
    lookupEvents:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    lookup = { text = text }
    C_AuctionHouse.SendBrowseQuery({ searchString = text, sorts = {}, filters = {}, itemClassFilters = {} })
    local mine = lookup
    C_Timer.After(6, function()
        if lookup == mine then
            lookup = nil
            lookupEvents:UnregisterAllEvents()
            Status(("The auction house didn't answer for \"%s\". Try again."):format(text))
        end
    end)
    Status(("Looking up \"%s\" at the auction house..."):format(text))
    return true
end

-- What you typed: an item link, an ID, or (part of) a name
local function AddFromText()
    local text = strtrim(addBox:GetText() or "")
    if text == "" then return end
    local fromLink = text:match("item:(%d+)")
    if fromLink then AddID(tonumber(fromLink)); return end
    if tonumber(text) then AddID(tonumber(text)); return end
    if Resolve(text, LocalMatches(text)) then return end
    if LookUpAtAH(text) then return end
    Status(("Couldn't find \"%s\". Names work for items on the ready-made list, in your bags or bank, "
        .. "and at the auction house for anything for sale. Or use the ID, shift-click the item into the box, "
        .. "or drag it onto this window."):format(text))
end

local function AddFromCursor()
    local kind, id = GetCursorInfo()
    if kind == "item" and id then
        ClearCursor()
        Added(id, QPP:AddConsumable(id, 1))
    end
end

---------------------------------------------------------------------------
-- Gathering and sorting
---------------------------------------------------------------------------
local function RowData(e)
    local d = { entry = e, id = e.id }
    d.name, d.quality, d.icon = QPP:ConsumableInfo(e.id)
    d.need, d.bags, d.bank, d.want, d.mail = QPP:ConsumableNeed(e)
    d.soulbound = QPP:ConsumableSoulbound(e.id)
    d.buyNeed = d.soulbound and 0 or d.need   -- soulbound: farmed, not bought
    d.remembered = select(3, QPP:ConsumableCounts(e.id))
    d.byTime = QPP:ConsumableByTime(e)
    d.matWant, d.matLines = QPP:MatWant(e.id)     -- a juju mat: its amount follows the jujus
    d.quest = QPP.questMats and QPP.questMats[e.id]
    -- Lasts: any duration (sorted in minutes); only lasting buffs are counted by raid time
    d.lastsSec, d.lasting = QPP:ConsumableShownDuration(e.id)
    d.lasts = d.lastsSec and d.lastsSec / 60 or nil
    d.price, d.age = QPP:ConsumablePrice(e.id)
    d.cost = d.price and d.price * d.buyNeed or nil
    d.section = QPP:ConsumableSection(e)
    d.skip = e.skip and true or false
    d.charges = QPP:ConsumableCharges(e.id)
    return d
end

local function Sorted(list)
    local key, desc = QPP:GetConsSort()
    if key == "manual" then return list end
    table.sort(list, function(a, b)
        local va, vb = a[key], b[key]
        if key == "name" then va, vb = strlower(va), strlower(vb) end
        -- unknown values (no price, no duration) always go last
        if va == nil and vb ~= nil then return false end
        if vb == nil and va ~= nil then return true end
        if va ~= nil and va ~= vb then
            if desc then return va > vb else return va < vb end
        end
        return strlower(a.name) < strlower(b.name)
    end)
    return list
end

---------------------------------------------------------------------------
-- Section header rows
---------------------------------------------------------------------------
local function HeaderRow(i)
    local h = headerRows[i]
    if h then return h end
    h = CreateFrame("Button", nil, listChild)
    h:SetHeight(HEADER_H)
    local bg = h:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    local ar, ag, ab = QPP:Accent()   -- EllesmereUI's accent while its look is on
    bg:SetColorTexture(ar, ag, ab, 0.18)
    h:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    h.text = h:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    h.text:SetPoint("LEFT", 6, 0)
    h.summary = h:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    h.summary:SetPoint("RIGHT", -8, 0)
    h:SetScript("OnClick", function(self) if self.sectionKey then QPP:ToggleSection(self.sectionKey) end end)
    h:SetScript("OnReceiveDrag", AddFromCursor)
    headerRows[i] = h
    return h
end

---------------------------------------------------------------------------
-- Item rows
---------------------------------------------------------------------------
-- A text cell whose right edge sits "right" units from the row's right edge
local function Cell(row, right, w, justify)
    local fs = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    fs:SetPoint("RIGHT", row, "RIGHT", right, 0)
    fs:SetWidth(w or COL.numW)
    fs:SetJustifyH(justify or "CENTER")
    fs:SetWordWrap(false)
    return fs
end

local function ShowRowMenu(row)
    if not (row.itemID and MenuUtil and MenuUtil.CreateContextMenu) then return end
    local id = row.itemID
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle((QPP:ConsumableInfo(id)))   -- the name only (the next value would be read as a colour)
        root:CreateTitle("Section")
        for _, sec in ipairs(QPP.consSections) do
            root:CreateRadio(sec.label,
                function()
                    local i = QPP:FindConsumable(id)
                    return i and QPP:ConsumableSection(QPP:GetConsumables()[i]) == sec.key
                end,
                function() QPP:SetConsumableSection(id, sec.key) end)
        end
        root:CreateDivider()
        root:CreateCheckbox("Skip (don't buy)",
            function()
                local i = QPP:FindConsumable(id)
                return i and QPP:GetConsumables()[i].skip or false
            end,
            function()
                local i = QPP:FindConsumable(id)
                if i then QPP:SetConsumableSkip(id, not QPP:GetConsumables()[i].skip) end
            end)
        local i = QPP:FindConsumable(id)
        local need = i and QPP:ConsumableBuyNeed(QPP:GetConsumables()[i]) or 0
        if need > 0 and QPP:CanBuyHere() then
            root:CreateButton(("Buy %d now"):format(need), function()
                local ok, message = QPP:StartBuying(id)
                if not ok then Status(message) end
            end)
        end
        root:CreateButton("Remove from the list", function()
            local name = QPP:ConsumableInfo(id)
            QPP:RemoveConsumable(id)
            Status(("Removed %s."):format(name))
        end)
    end)
end

local function ItemRow(i)
    local row = itemRows[i]
    if row then return row end
    row = CreateFrame("Frame", nil, listChild)
    row:SetHeight(ROW_H)
    row:EnableMouse(true)

    row.stripe = row:CreateTexture(nil, "BACKGROUND")
    row.stripe:SetAllPoints()
    row.stripe:SetColorTexture(1, 1, 1, 0.04)

    -- move up / down within the section (shift-click: to the top / bottom); only in "Your order"
    local function Arrow(direction, x)
        local b = CreateFrame("Button", nil, row)
        b:SetSize(13, 18)
        b:SetPoint("LEFT", row, "LEFT", x, 0)
        local tex = direction < 0 and "Interface\\Buttons\\Arrow-Up" or "Interface\\Buttons\\Arrow-Down"
        b:SetNormalTexture(tex .. "-Up")
        b:SetPushedTexture(tex .. "-Down")
        b:SetDisabledTexture(tex .. "-Disabled")
        b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        b:SetMotionScriptsWhileDisabled(true)
        b:SetScript("OnClick", function()
            if not row.itemID then return end
            local where = direction
            if IsShiftKeyDown() then where = direction < 0 and "top" or "bottom" end
            QPP:MoveConsumable(row.itemID, where)
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            if QPP:GetConsSort() ~= "manual" then
                GameTooltip:SetText("Sorted by a column")
                GameTooltip:AddLine("Set Sort to \"Your order\" to move items by hand.", 1, 1, 1, true)
            else
                GameTooltip:SetText(direction < 0 and "Move up" or "Move down")
                GameTooltip:AddLine(direction < 0 and "Shift-click: to the top of its section"
                    or "Shift-click: to the bottom of its section", 1, 1, 1)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    -- ticked = buy it; unticked = skip it (stays on the list, never bought)
    row.buy = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.buy:SetSize(20, 20)
    row.buy:SetPoint("LEFT", row, "LEFT", COL.skip, 0)
    row.buy:SetScript("OnClick", function(self)
        if row.itemID then QPP:SetConsumableSkip(row.itemID, not self:GetChecked()) end
    end)
    row.buy:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(self:GetChecked() and "Buying this" or "Skipped")
        GameTooltip:AddLine(self:GetChecked() and "Untick to skip it: it stays on the list but is never counted as missing or bought."
            or "Tick to buy it again.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)

    row.up = Arrow(-1, COL.move)
    row.down = Arrow(1, COL.move + 13)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_H - 4, ROW_H - 4)
    row.icon:SetPoint("LEFT", COL.icon, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row, "LEFT", COL.name, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", COL.nameRight, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    -- Lasts: click to switch between "by raid time" and "fixed amount"
    row.lasts = CreateFrame("Button", nil, row)
    row.lasts:SetSize(COL.numW, ROW_H)
    row.lasts:SetPoint("RIGHT", row, "RIGHT", COL.lasts, 0)
    row.lasts.text = row.lasts:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.lasts.text:SetAllPoints()
    row.lasts:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    row.lasts:SetScript("OnClick", function()
        if not row.itemID then return end
        local i = QPP:FindConsumable(row.itemID)
        local entry = i and QPP:GetConsumables()[i]
        if entry and QPP:ConsumableDuration(row.itemID) and QPP:UsesRaidTime() then
            QPP:SetConsumableByTime(row.itemID, not QPP:ConsumableByTime(entry))
        end
    end)
    row.lasts:SetScript("OnEnter", function(self)
        if not row.itemID then return end
        local seconds, lasting, source = QPP:ConsumableShownDuration(row.itemID)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        local where = source == "measured" and "Measured in game."
            or (source == "description" and "Read from the item's description. Use one out of combat and the pack measures it exactly.")
            or "From Forever's own spell data. Use one out of combat and the pack measures it exactly."
        if not seconds then
            GameTooltip:SetText("No duration")
            GameTooltip:AddLine("Its effect is instant (or the game hasn't sent its description yet), so you set the amount yourself in Want.", 1, 1, 1, true)
        elseif not lasting then
            GameTooltip:SetText(("Lasts %s"):format(DurationWords(seconds)))
            GameTooltip:AddLine(where, 1, 1, 1, true)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Under 10 minutes, so it isn't counted by raid time: you set the amount yourself in Want.", 1, 1, 1, true)
        else
            local i = QPP:FindConsumable(row.itemID)
            local byTime = i and QPP:ConsumableByTime(QPP:GetConsumables()[i])
            GameTooltip:SetText(("Lasts %s"):format(DurationWords(seconds)))
            GameTooltip:AddLine(where, 1, 1, 1, true)
            GameTooltip:AddLine(" ")
            if not QPP:UsesRaidTime() then
                GameTooltip:AddLine("Raid time is off (top of the window), so you set the amount yourself.", 1, 1, 1, true)
            else
                GameTooltip:AddLine(byTime and "|cff40ff40Counted by raid time.|r Click to set the amount yourself."
                    or "Fixed amount. Click to count it by raid time.", 1, 1, 1, true)
            end
        end
        GameTooltip:Show()
    end)
    row.lasts:SetScript("OnLeave", function() GameTooltip:Hide() end)

    row.want = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.want:SetSize(36, 18)
    row.want:SetPoint("RIGHT", row, "RIGHT", COL.want - 2, 0)
    row.want:SetAutoFocus(false)
    row.want:SetNumeric(true)
    row.want:SetMaxLetters(4)
    row.want:SetJustifyH("CENTER")
    row.want:SetScript("OnEnterPressed", function(self)
        if row.itemID then QPP:SetConsumableWant(row.itemID, tonumber(self:GetText()) or 0) end
        self:ClearFocus()
    end)
    row.want:SetScript("OnEditFocusLost", function(self)
        if row.itemID and tonumber(self:GetText()) then QPP:SetConsumableWant(row.itemID, tonumber(self:GetText())) end
    end)
    row.want:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    row.bags = Cell(row, COL.bags)
    row.bank = Cell(row, COL.bank)
    row.mail = Cell(row, COL.mail)
    row.need = Cell(row, COL.need)
    row.price = Cell(row, COL.price, COL.priceW, "RIGHT")
    row.cost = Cell(row, COL.cost, COL.costW, "RIGHT")

    -- Buy: this item alone (at the auction house). While it's being bought, the button takes
    -- the next click: Buy the amount found, then Confirm the exact price.
    row.buyNow = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.buyNow:SetSize(COL.buyNowW, 18)
    row.buyNow:SetPoint("RIGHT", row, "RIGHT", COL.buyNow, 0)
    row.buyNow:SetScript("OnClick", function()
        if not row.itemID then return end
        local state = QPP.ahBuy.state
        if QPP:BuyingItemID() == row.itemID and not QPP:BuyingMatsFor() and state ~= "idle" and state ~= "done" then
            QPP:BuyStep()
        else
            local ok, message = QPP:QuickBuy(row.itemID)   -- straight to the exact price
            if not ok then Status(message) end
        end
    end)
    row.buyNow:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Buy this one")
        GameTooltip:AddLine("Gets the exact price for what's missing (shown in the bar below the list).", 1, 1, 1, true)
        GameTooltip:AddLine(QPP:ConsOption("autoConfirm")
            and "If it's a normal price (under 1.5x Auctionator's), it's paid at once. Otherwise click again to Confirm."
            or "Click again to Confirm and pay.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row.buyNow:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.buyNow:Hide()


    row.remove = CreateFrame("Button", nil, row, "UIPanelCloseButton")
    row.remove.qppSkin = "close"
    row.remove:SetSize(20, 20)
    row.remove:SetPoint("RIGHT", row, "RIGHT", COL.remove, 0)
    row.remove:SetScript("OnClick", function()
        if row.itemID then
            local name = QPP:ConsumableInfo(row.itemID)
            QPP:RemoveConsumable(row.itemID)
            Status(("Removed %s."):format(name))
        end
    end)

    row:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID)
        if self.tip then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(self.tip, 1, 0.82, 0, true)
        end
        GameTooltip:AddLine("Right-click: section / remove", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnReceiveDrag", AddFromCursor)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then ShowRowMenu(self) else AddFromCursor() end
    end)

    itemRows[i] = row
    QPP:SkinTree(row)
    return row
end

-- the row's Buy button: hidden away from the auction house and when nothing is missing;
-- for the item being bought it shows the next step
local BUSY = { searching = true, quoting = true, buying = true }
-- The mats line under a craftable item: what one craft takes, what one item's worth of mats
-- costs (Price: green when cheaper than buying the item), what the mats for the missing ones
-- still cost (Cost), and Buy mats at the auction house
local function MatsTooltip(owner, id)
    local plan = id and QPP:MatsPlan(id)
    if not plan then return end
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:SetText(("Crafting %s"):format((QPP:ConsumableInfo(id))))
    GameTooltip:AddLine(plan.makes > 1 and ("One craft makes %d. It takes:"):format(plan.makes) or "One craft takes:",
        1, 1, 1)
    for _, m in ipairs(plan.mats) do
        if not m.vial then   -- vials: from a vendor, not bought here
            GameTooltip:AddDoubleLine(("%d %s"):format(m.per, (QPP:ConsumableInfo(m.id))),
                m.price and (Money(m.per * m.price) .. "  |cff888888(" .. Money(m.price) .. " each)|r") or "no price",
                1, 1, 1, 1, 1, 1)
        end
    end
    local price = QPP:ConsumablePrice(id)
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Mats for one", Money(plan.perItem) .. (plan.unpriced > 0 and " |cff888888+ unpriced|r" or ""),
        1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine("Buying one", Money(price), 1, 0.82, 0, 1, 1, 1)
    if plan.missing > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(("For the %d missing: %d craft(s)."):format(plan.missing, plan.crafts), 1, 1, 1)
        for _, m in ipairs(plan.mats) do
            if not m.vial then
                local name = QPP:ConsumableInfo(m.id)
                if m.buy > 0 then
                    GameTooltip:AddDoubleLine(name, ("buy %d (have %d of %d)  %s"):format(m.buy, m.have, m.need,
                        m.price and Money(m.buy * m.price) or "no price"), 1, 1, 1, 1, 0.82, 0)
                else
                    GameTooltip:AddDoubleLine(name, ("have %d of %d"):format(m.have, m.need), 1, 1, 1, 0.25, 1, 0.25)
                end
            end
        end
        GameTooltip:AddDoubleLine("Mats to buy", Money(plan.cost), 1, 0.82, 0, 1, 1, 1)
    end
    GameTooltip:Show()
end

-- The mats line under a juju: what one turn-in takes, where, and what it costs at the auction
-- house (Price: one juju's worth; Cost: for the ones still missing). The mats are on your list
-- with their own rows, so there's no Buy mats here.
local function QuestCost(quest, turnIns)
    local total, unpriced = 0, 0
    for _, m in ipairs(quest.mats) do
        local price = QPP:ConsumablePrice(m[1])
        if price then total = total + price * m[2] * turnIns else unpriced = unpriced + 1 end
    end
    return total, unpriced
end

local function QuestTooltip(owner, id)
    local quest = id and QPP.questMats and QPP.questMats[id]
    if not quest then return end
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:SetText(("Getting %s"):format((QPP:ConsumableInfo(id))))
    GameTooltip:AddLine(("From %s. One turn-in gives %d and takes:"):format(quest.from, quest.gives), 1, 1, 1, true)
    for _, m in ipairs(quest.mats) do
        local price = QPP:ConsumablePrice(m[1])
        GameTooltip:AddDoubleLine(("%d %s"):format(m[2], (QPP:ConsumableInfo(m[1]))),
            price and (Money(m[2] * price) .. "  |cff888888(" .. Money(price) .. " each)|r") or "no price",
            1, 1, 1, 1, 1, 1)
    end
    local cost, unpriced = QuestCost(quest, 1)
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Mats for one turn-in", Money(cost) .. (unpriced > 0 and " |cff888888+ unpriced|r" or ""),
        1, 0.82, 0, 1, 1, 1)
    GameTooltip:Show()
end

local function MatRow(i)
    local row = matRows[i]
    if row then return row end
    row = CreateFrame("Frame", nil, listChild)
    row:SetHeight(MAT_H)
    row:EnableMouse(true)
    row.stripe = row:CreateTexture(nil, "BACKGROUND")
    row.stripe:SetAllPoints()
    row.stripe:SetColorTexture(1, 1, 1, 0.04)
    row.text = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.text:SetPoint("LEFT", row, "LEFT", COL.name + 8, 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", COL.need - 4, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    row.price = Cell(row, COL.price, COL.priceW, "RIGHT")
    row.cost = Cell(row, COL.cost, COL.costW, "RIGHT")

    -- Buy mats: the reagents to craft what's missing (vials aside: vendors sell them)
    row.buyMats = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.buyMats:SetSize(COL.buyNowW, 18)
    row.buyMats:SetPoint("RIGHT", row, "RIGHT", COL.buyNow, 0)
    row.buyMats:SetText("Buy mats")
    row.buyMats:SetScript("OnClick", function()
        if not row.itemID then return end
        local state = QPP.ahBuy.state
        if QPP:BuyingMatsFor() == row.itemID and state ~= "idle" and state ~= "done" then
            QPP:BuyStep()
        else
            local ok, message = QPP:StartBuyingMats(row.itemID)
            if not ok then Status(message) end
        end
    end)
    row.buyMats:SetScript("OnEnter", function(self) MatsTooltip(self, row.itemID) end)
    row.buyMats:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.buyMats:Hide()
    row:SetScript("OnEnter", function(self)
        if self.quest then QuestTooltip(self, self.itemID) else MatsTooltip(self, self.itemID) end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)

    matRows[i] = row
    QPP:SkinTree(row)
    return row
end

local function FillMatRow(row, d, stripe)
    local plan = QPP:MatsPlan(d.id)
    row.itemID, row.needCount, row.skipped = d.id, d.buyNeed, d.skip
    row.stripe:SetShown(stripe)
    local parts = {}
    for _, m in ipairs(plan.mats) do
        if not m.vial then parts[#parts + 1] = ("%d %s"):format(m.per, (QPP:ConsumableInfo(m.id))) end
    end
    row.text:SetText(("Mats%s: %s"):format(plan.makes > 1 and (" (makes %d)"):format(plan.makes) or "",
        table.concat(parts, ", ")))
    local hasPrice = plan.priced > 0   -- at least one mat has a price
    local perItem = hasPrice and plan.perItem or nil
    local text = Money(perItem)
    if perItem and d.price and plan.unpriced == 0 then
        text = (perItem < d.price and "|cff40ff40" or "|cffff7070") .. text .. "|r"
    end
    row.price:SetText(text)
    row.cost:SetText(d.buyNeed > 0 and not d.skip and Money(hasPrice and plan.cost or nil) or "")
    local dim = d.skip and 0.4 or 1
    row.text:SetAlpha(dim); row.price:SetAlpha(dim); row.cost:SetAlpha(dim)
end

local function FillQuestRow(row, d, stripe)
    local quest = d.quest
    row.itemID, row.needCount, row.skipped, row.quest = d.id, 0, d.skip, true
    row.stripe:SetShown(stripe)
    local parts = {}
    for _, m in ipairs(quest.mats) do parts[#parts + 1] = ("%d %s"):format(m[2], (QPP:ConsumableInfo(m[1]))) end
    row.text:SetText(("Turn in%s: %s"):format(quest.gives > 1 and (" (gives %d)"):format(quest.gives) or "",
        table.concat(parts, ", ")))
    local perTurnIn, unpriced = QuestCost(quest, 1)
    local priced = unpriced < #quest.mats
    row.price:SetText(priced and Money(perTurnIn / quest.gives) or "")
    local missing = (d.need or 0) > 0 and not d.skip and d.need or 0
    local turnIns = math.ceil(missing / quest.gives)
    row.cost:SetText(turnIns > 0 and priced and Money(QuestCost(quest, turnIns)) or "")
    row.buyMats:Hide()
    local dim = d.skip and 0.4 or 1
    row.text:SetAlpha(dim); row.price:SetAlpha(dim); row.cost:SetAlpha(dim)
end

local function RefreshRowMats(row)
    local b = row.buyMats
    if row.quest then b:Hide(); return end   -- a juju's turn-in line
    if not row.itemID or not row:IsShown() or not QPP:CanBuyHere() or not QPP:CanCraft(row.itemID) then
        b:Hide()
        return
    end
    local state = QPP.ahBuy.state
    local current = QPP:BuyingMatsFor() == row.itemID
    if not current and ((row.needCount or 0) <= 0 or row.skipped) then b:Hide(); return end
    local label, enabled = "Buy mats", state ~= "buying"
    if current then
        local item = QPP.ahBuy.queue[QPP.ahBuy.index]
        if BUSY[state] then label, enabled = "...", false
        elseif state == "unsure" then label = "Look again"
        elseif state == "ready" then
            if item and (item.qty or 0) > 0 then label = ("Buy %d"):format(item.qty)
            else label, enabled = "None", false end
        elseif state == "confirm" then label = "Confirm"
        elseif state == "noanswer" then label = "Retry" end
    end
    b:SetText(label)
    b:SetEnabled(enabled)
    b:Show()
end

local function RefreshRowBuy(row)
    local b = row.buyNow
    if not row.itemID or not row:IsShown() then b:Hide(); return end
    local state = QPP.ahBuy.state
    local current = QPP:BuyingItemID() == row.itemID and not QPP:BuyingMatsFor() and state ~= "idle" and state ~= "done"
    if not QPP:CanBuyHere() or (not current and ((row.needCount or 0) <= 0 or row.skipped)) then
        b:Hide()
        return
    end
    -- while a purchase is on its way, nothing else can be bought
    local label, enabled = ("Buy %d"):format(row.needCount or 0), state ~= "buying"
    if current then
        local item = QPP.ahBuy.queue[QPP.ahBuy.index]
        if BUSY[state] then label, enabled = "...", false
        elseif state == "unsure" then label = "Look again"
        elseif state == "ready" then
            if item and (item.qty or 0) > 0 then label = ("Buy %d"):format(item.qty)
            else label, enabled = "None", false end
        elseif state == "confirm" then label = "Confirm"
        elseif state == "noanswer" then label = "Retry" end
    end
    b:SetText(label)
    b:SetEnabled(enabled)
    b:Show()
end

local function FillItemRow(row, d, posInSection, sectionCount, manual, stripe)
    row.itemID = d.id
    row.needCount, row.skipped = d.buyNeed, d.skip
    row.stripe:SetShown(stripe)
    row.up:SetEnabled(manual and posInSection > 1)
    row.down:SetEnabled(manual and posInSection < sectionCount)

    row.icon:SetTexture(d.icon)
    local color = d.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[d.quality]
    local crafts = QPP:KnowsRecipe(d.id)   -- you can craft it: green
    -- something else on the list cancels some of it: an orange ! after the name
    local stackNotes, clash = QPP:StackingNotes(d.id)
    local nameText = crafts and ("|cff40ff40" .. d.name .. "|r") or (color and (color.hex .. d.name .. "|r") or d.name)
    row.name:SetText(nameText .. (clash and "  |cffff9933!|r" or ""))

    -- blue: counted by raid time; grey: shown only (short, or a fixed amount); blank: no duration
    row.lasts.text:SetText(d.lastsSec and ((d.byTime and "|cff40d0ff" or "|cff999999") .. Duration(d.lastsSec) .. "|r")
        or "")
    local worked = d.byTime or d.matWant ~= nil   -- worked out, not typed
    row.want:SetEnabled(not worked)
    if not row.want:HasFocus() then row.want:SetText(d.want) end
    row.want:SetTextColor(worked and 0.25 or 1, worked and 0.82 or 1, 1)
    -- items with charges are counted in charges: a small "ch" after the number
    local unit = d.charges > 1 and "|cff888888ch|r" or ""
    row.bags:SetText(d.bags .. unit)

    -- bank: yellow when some should come out of the bank; ~ = remembered from your last visit
    -- (what's in your mail is on its way to your bags, so it isn't taken out of the bank)
    local take = d.skip and 0 or math.min(d.bank, math.max(0, d.want - d.bags - d.mail))
    local bankText = (d.remembered and "~" or "") .. d.bank .. unit
    row.bank:SetText(take > 0 and ("|cffffd100" .. bankText .. "|r") or bankText)
    -- mail: bought (or sent) and waiting in your mailbox; counts as had
    row.mail:SetText(d.mail > 0 and ("|cff40d0ff" .. d.mail .. unit .. "|r") or ("|cff666666" .. d.mail .. "|r"))

    row.buy:SetChecked(not d.skip)
    local dim = d.skip and 0.4 or 1
    for _, part in ipairs({ row.icon, row.name, row.lasts, row.want, row.bags, row.bank, row.mail, row.price, row.cost, row.up, row.down }) do
        part:SetAlpha(dim)
    end
    if d.skip then
        row.need:SetText("|cff888888skip|r")
    else
        row.need:SetText(d.need > 0 and ("|cffff5050" .. d.need .. "|r") or "|cff40ff40OK|r")
    end
    row.price:SetText(Money(d.price))
    row.cost:SetText(d.soulbound and d.need > 0 and "|cff888888farm|r" or (d.need > 0 and Money(d.cost) or ""))

    local tips = {}
    if take > 0 then
        tips[#tips + 1] = d.charges > 1
            and ("Take %d item(s) out of your bank (%d charges)."):format(math.ceil(take / d.charges), take)
            or ("Take %d out of your bank."):format(take)
    end
    if d.mail > 0 then
        tips[#tips + 1] = d.charges > 1
            and ("In your mail: %d item(s) (%d charges). Counted as yours: take them from a mailbox."):format(d.mail / d.charges, d.mail)
            or ("In your mail: %d. Counted as yours: take them from a mailbox."):format(d.mail)
    end
    if d.skip then tips[#tips + 1] = "Skipped: not counted as missing and not bought." end
    if crafts then tips[#tips + 1] = "|cff40ff40You can craft this.|r" end
    if d.quest then
        local mats = {}
        for _, m in ipairs(d.quest.mats) do mats[#mats + 1] = ("%d %s"):format(m[2], (QPP:ConsumableInfo(m[1]))) end
        tips[#tips + 1] = ("Quest: %s gives %d, from %s. The mats are on your list and follow what's missing here.")
            :format(table.concat(mats, ", "), d.quest.gives, d.quest.from)
    end
    for _, line in ipairs(stackNotes) do tips[#tips + 1] = line end
    local uses = QPP:MatUses(d.id)
    if #uses > 0 then tips[#tips + 1] = "Juju quest: " .. table.concat(uses, "; ") .. "." end
    local onlyFor = QPP:PresetClasses(d.id)
    if onlyFor and d.section ~= "reagents" then tips[#tips + 1] = ("Only for: %s."):format(ClassNames(onlyFor)) end
    local usable, needs, have = QPP:CanUseItem(d.id)
    if not usable then
        tips[#tips + 1] = have and ("|cffff5050Needs %s: you have %d.|r"):format(needs, have)
            or ("|cffff5050Needs %s: you can't use it.|r"):format(needs)
    end
    if d.matWant then
        tips[#tips + 1] = #d.matLines > 0 and ("For your jujus: " .. table.concat(d.matLines, "; ") .. ".")
            or "For your jujus: none needed right now."
    end
    if d.charges > 1 then
        tips[#tips + 1] = ("Counted in charges: each one has %d, and each charge is one use%s. Want, Bags, Bank and Mail are in charges; Need is how many to buy.")
            :format(d.charges, d.lastsSec and (" (" .. DurationWords(d.lastsSec) .. ")") or "")
    end
    if d.soulbound then
        tips[#tips + 1] = d.need > 0 and ("Soulbound: farm %d more yourself, it can't be bought."):format(d.need)
            or "Soulbound: it can't be bought, so it's never put in a shopping list."
    elseif d.need > 0 then tips[#tips + 1] = ("Buy %d."):format(d.need) end
    if d.remembered then tips[#tips + 1] = "Bank count is from your last bank visit." end
    if d.price and d.age and d.age > 0 then tips[#tips + 1] = ("Auctionator price is %d day(s) old."):format(d.age) end
    if not d.price and not d.soulbound and QPP:HasAuctionator() then tips[#tips + 1] = "No Auctionator price yet: scan at the auction house." end
    row.tip = #tips > 0 and table.concat(tips, "\n") or nil
    return d.charges > 1 and math.ceil(take / d.charges) or take   -- in items
end

---------------------------------------------------------------------------
-- Update
---------------------------------------------------------------------------
local function UpdateHeadings()
    local key, desc = QPP:GetConsSort()
    for k, h in pairs(headings) do
        local arrow = ""
        if k == key then
            arrow = desc and " |TInterface\\Buttons\\Arrow-Down-Up:10:10:0:-2|t" or " |TInterface\\Buttons\\Arrow-Up-Up:10:10:0:2|t"
        end
        h.text:SetText(h.label .. arrow)
    end
    if sortDrop then sortDrop:GenerateMenu() end
end

function QPP:UpdateConsumablesWindow()
    if not frame or not frame:IsShown() then return end
    if not raidBox:HasFocus() then raidBox:SetText(self:GetRaidHours()) end
    local useTime = self:UsesRaidTime()
    raidCheck:SetChecked(useTime)
    raidBox:SetEnabled(useTime)
    raidBox:SetAlpha(useTime and 1 or 0.4)
    UpdateHeadings()

    -- gather per section
    local bySection = {}
    for _, sec in ipairs(self.consSections) do bySection[sec.key] = {} end
    local failed
    for _, e in ipairs(self:GetConsumables()) do
        -- one item failing to read must not blank the whole list
        local ok, d = pcall(RowData, e)
        if ok then
            local list = bySection[d.section] or bySection.other
            list[#list + 1] = d
        else
            failed = ("Item %s couldn't be shown: %s"):format(tostring(e.id), tostring(d))
        end
    end
    if failed then Status(failed) end

    local manual = self:GetConsSort() == "manual"
    local y, nItem, nHeader, nMat = 0, 0, 0, 0
    local toBuy, totalCost, unpriced, withdraw, count, toFarm = 0, 0, 0, 0, 0, 0
    for _, sec in ipairs(self.consSections) do
        local list = Sorted(bySection[sec.key])
        if #list > 0 then
            local secBuy, secCost, secFarm = 0, 0, 0
            for _, d in ipairs(list) do
                if d.buyNeed > 0 then
                    secBuy = secBuy + d.buyNeed
                    if d.cost then secCost = secCost + d.cost else unpriced = unpriced + 1 end
                elseif d.soulbound and d.need > 0 and not d.skip then
                    secFarm = secFarm + d.need
                end
            end
            toBuy, totalCost, count, toFarm = toBuy + secBuy, totalCost + secCost, count + #list, toFarm + secFarm

            nHeader = nHeader + 1
            local h = HeaderRow(nHeader)
            local collapsed = self:IsSectionCollapsed(sec.key)
            h.sectionKey = sec.key
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", listChild, "TOPLEFT", 0, -y)
            h:SetPoint("RIGHT", listChild, "RIGHT", 0, 0)
            h.text:SetText(("%s %s  |cffaaaaaa(%d)|r"):format(collapsed and "+" or "-", sec.label, #list))
            local farmText = secFarm > 0 and ("|cffffd100%d to farm|r  "):format(secFarm) or ""
            h.summary:SetText(farmText .. (secBuy > 0 and ("|cffff5050%d to buy|r  %s"):format(secBuy, Money(secCost))
                or (secFarm > 0 and "" or "|cff40ff40all stocked|r")))
            h:Show()
            y = y + HEADER_H + 2

            if not collapsed then
                for pos, d in ipairs(list) do
                    nItem = nItem + 1
                    local row = ItemRow(nItem)
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", listChild, "TOPLEFT", 0, -y)
                    row:SetPoint("RIGHT", listChild, "RIGHT", 0, 0)
                    withdraw = withdraw + FillItemRow(row, d, pos, #list, manual, pos % 2 == 0)
                    row:Show()
                    y = y + ROW_H
                    if self:CanCraft(d.id) then
                        nMat = nMat + 1
                        local mr = MatRow(nMat)
                        mr:ClearAllPoints()
                        mr:SetPoint("TOPLEFT", listChild, "TOPLEFT", 0, -y)
                        mr:SetPoint("RIGHT", listChild, "RIGHT", 0, 0)
                        mr.quest = nil
                        FillMatRow(mr, d, pos % 2 == 0)
                        mr:Show()
                        RefreshRowMats(mr)
                        y = y + MAT_H
                    elseif d.quest then
                        -- a juju: the mats one turn-in takes
                        nMat = nMat + 1
                        local mr = MatRow(nMat)
                        mr:ClearAllPoints()
                        mr:SetPoint("TOPLEFT", listChild, "TOPLEFT", 0, -y)
                        mr:SetPoint("RIGHT", listChild, "RIGHT", 0, 0)
                        FillQuestRow(mr, d, pos % 2 == 0)
                        mr:Show()
                        y = y + MAT_H
                    end
                end
                y = y + 4
            end
        end
    end
    for i = nItem + 1, #itemRows do itemRows[i]:Hide(); itemRows[i].itemID = nil end
    for i = nMat + 1, #matRows do matRows[i]:Hide(); matRows[i].itemID = nil; matRows[i].quest = nil end
    for i = nHeader + 1, #headerRows do headerRows[i]:Hide() end
    listChild:SetHeight(math.max(1, y))

    if count == 0 then
        totalText:SetText("Your list is empty. Add items above, tick some in the ready-made list, or drag items onto this window.")
    elseif toBuy == 0 and toFarm == 0 then
        totalText:SetText("|cff40ff40You have everything on your list.|r"
            .. (withdraw > 0 and ("  Take %d item(s) out of your bank (yellow)."):format(withdraw) or ""))
    elseif toBuy == 0 then
        totalText:SetText(("Nothing to buy. |cffffd100To farm yourself (soulbound): %d.|r"):format(toFarm))
    else
        totalText:SetText(("To buy: %d item(s), about %s%s%s"):format(toBuy, Money(totalCost),
            unpriced > 0 and ("  |cff888888(+%d without a price)|r"):format(unpriced) or "",
            toFarm > 0 and ("  |cffffd100To farm yourself: %d.|r"):format(toFarm) or ""))
    end

    local seen = self:BankSeenAt()
    local notes = {}
    if not seen then notes[#notes + 1] = "Open your bank once so its contents can be counted." end
    if not self:HasAuctionator() then notes[#notes + 1] = "Auctionator isn't loaded: no prices or shopping list." end
    local unscanned = self:UnscannedProfessions()
    if #unscanned > 0 then
        notes[#notes + 1] = ("Open your %s window once to show what you can craft (green)."):format(table.concat(unscanned, " and "))
    end
    if seen then notes[#notes + 1] = "Bank last seen " .. date("%d %b %H:%M", seen) .. "." end
    noteText:SetText(table.concat(notes, "  "))
    listButton:SetEnabled(self:HasAuctionator() and toBuy > 0)
    self:UpdateBuyBar()
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
-- The ready-made list: what the game knows of it (anything it says doesn't exist is left
-- out), with the game's own names. Class reagents: your class's only.
local function PresetMenu(dropdown)
    dropdown:SetupMenu(function(_, root)
        local class = QPP:PlayerClass()
        local function ForClass(who)
            if not who then return true end
            if type(who) == "table" then
                for _, c in ipairs(who) do if c == class then return true end end
                return false
            end
            return who == class
        end
        for _, cat in ipairs(QPP.consumablePresets) do
            local items = {}
            for _, item in ipairs(cat.items) do
                -- class reagents: yours only (other class items show for everyone, in case you
                -- buy for someone else); engineering items: only what you can use
                if (cat.section ~= "reagents" or ForClass(item[5])) and QPP:ConsumableExists(item[1])
                    and (cat.section ~= "engineering" or QPP:CanUseItem(item[1])) then
                    items[#items + 1] = item
                end
            end
            if #items > 0 then
                -- the categories keep their order; the items in each are sorted by name
                local named = {}
                for _, item in ipairs(items) do
                    local label = ItemName(item[1]) or item[2]
                    -- for one class only (outside the reagents): say which, in grey
                    if item[5] and cat.section ~= "reagents" then
                        label = label .. "  |cff888888(" .. ClassNames(item[5]) .. ")|r"
                    end
                    named[#named + 1] = { item = item, name = label, sortName = ItemName(item[1]) or item[2] }
                end
                table.sort(named, function(a, b) return strlower(a.sortName) < strlower(b.sortName) end)
                local sub = root:CreateButton(cat.category)
                for _, n in ipairs(named) do
                    local item = n.item
                    local id, want = item[1], item[3]
                    sub:CreateCheckbox(n.name,
                        function() return QPP:FindConsumable(id) ~= nil end,
                        function()
                            if QPP:FindConsumable(id) then QPP:RemoveConsumable(id)
                            else QPP:AddConsumable(id, want) end
                        end)
                end
            end
        end
    end)
end

local function SortBy(key)
    local current, desc = QPP:GetConsSort()
    local def
    for _, s in ipairs(SORTS) do if s.key == key then def = s end end
    if key == current and key ~= "manual" then
        QPP:SetConsSort(key, not desc)
    else
        QPP:SetConsSort(key, def and def.numeric or false)
    end
end

local function Build()
    frame = CreateFrame("Frame", "QuintasRaidConsumablesWindow", UIParent, "BasicFrameTemplateWithInset")
    local size = QPP.db.consWindowSize
    frame:SetSize(math.max(MIN_W, size and size[1] or W), math.max(MIN_H, size and size[2] or H))
    frame:SetResizable(true)
    if frame.SetResizeBounds then frame:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H)
    elseif frame.SetMinResize then frame:SetMinResize(MIN_W, MIN_H); frame:SetMaxResize(MAX_W, MAX_H) end
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        self.docked = false   -- dragged off the auction house: it's yours to place
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        QPP.db.consWindow = { point, relPoint, x, y }
    end)
    local pos = QPP.db.consWindow
    if pos then frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else frame:SetPoint("CENTER") end
    tinsert(UISpecialFrames, frame:GetName())   -- Esc closes it
    frame:SetScript("OnReceiveDrag", AddFromCursor)
    frame:SetScript("OnMouseUp", AddFromCursor)
    frame:SetScript("OnShow", function()
        if not opening then   -- shown by something other than the pack: note what
            local log = QPP.db.consOpenLog or {}
            table.insert(log, 1, { time = date("%Y-%m-%d %H:%M:%S"), reason = "shown from outside the pack",
                stack = debugstack and debugstack(2, 8, 0) or nil })
            while #log > 8 do table.remove(log) end
            QPP.db.consOpenLog = log
        end
        QPP:UpdateConsumablesWindow()
    end)
    frame:SetScript("OnHide", function()
        autoOpenedBy = nil
        if QPP.UndockConsumables then QPP:UndockConsumables() end
    end)

    local title = frame.TitleText or frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if not frame.TitleText then title:SetPoint("TOP", 0, -5) end
    title:SetText("Quinta's Raid Consumables")

    -- gear left of the close button: the addon's settings
    local cog = CreateFrame("Button", nil, frame)
    cog:SetSize(16, 16)
    if frame.CloseButton then cog:SetPoint("RIGHT", frame.CloseButton, "LEFT", -2, 0)
    else cog:SetPoint("TOPRIGHT", -30, -3) end
    cog:SetFrameLevel(frame:GetFrameLevel() + 10)
    cog:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
    cog:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    cog:SetScript("OnClick", function() QPP:OpenConsumableSettings() end)
    cog:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Settings")
        GameTooltip:Show()
    end)
    cog:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- left of the gear: what you've bought through the addon, and what it came to
    local hist = CreateFrame("Button", nil, frame)
    hist:SetSize(16, 16)
    hist:SetPoint("RIGHT", cog, "LEFT", -4, 0)
    hist:SetFrameLevel(frame:GetFrameLevel() + 10)
    hist:SetNormalTexture("Interface\\Icons\\INV_Misc_Coin_01")
    hist:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    hist:SetScript("OnClick", function() QPP:TogglePurchaseHistory() end)
    hist:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Purchase history")
        local c = QPP:ConsDB()
        GameTooltip:AddLine(("Spent in all: %s"):format(Money(c.spentTotal or 0)), 1, 1, 1)
        GameTooltip:Show()
    end)
    hist:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- line 1: add box, ready-made list
    local addLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    addLabel:SetPoint("TOPLEFT", 16, -34)
    addLabel:SetText("Add:")
    addBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    addBox:SetSize(220, 20)
    addBox:SetPoint("LEFT", addLabel, "RIGHT", 10, 0)
    addBox:SetAutoFocus(false)
    addBox:SetScript("OnEnterPressed", AddFromText)
    addBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local addButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    addButton:SetSize(60, 22)
    addButton:SetPoint("LEFT", addBox, "RIGHT", 6, 0)
    addButton:SetText("Add")
    addButton:SetScript("OnClick", AddFromText)
    -- shift-clicking an item while the box has focus puts its link in the box
    if HandleModifiedItemClick then
        hooksecurefunc("HandleModifiedItemClick", function(link)
            if addBox:HasFocus() and type(link) == "string" and link:find("item:") then addBox:SetText(link) end
        end)
    end

    local preset = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
    preset:SetWidth(190)
    preset:SetPoint("TOPRIGHT", -16, -30)
    pcall(preset.SetDefaultText, preset, "Ready-made list")
    PresetMenu(preset)

    -- line 2: hint, sort, raid time
    local hint = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", addLabel, "BOTTOMLEFT", 0, -10)
    hint:SetText("Name, ID, shift-click or drag items here.")

    raidBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    raidBox:SetSize(34, 18)
    raidBox:SetPoint("TOPRIGHT", preset, "BOTTOMRIGHT", -18, -6)
    raidBox:SetAutoFocus(false)
    raidBox:SetMaxLetters(5)
    raidBox:SetJustifyH("CENTER")
    local hoursText = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    hoursText:SetPoint("LEFT", raidBox, "RIGHT", 4, 0)
    hoursText:SetText("h")
    local raidLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    raidLabel:SetPoint("RIGHT", raidBox, "LEFT", -8, 0)
    raidLabel:SetText("Raid time:")
    raidCheck = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    raidCheck:SetSize(20, 20)
    raidCheck:SetPoint("RIGHT", raidLabel, "LEFT", -2, 0)
    raidCheck:SetScript("OnClick", function(self) QPP:SetUsesRaidTime(self:GetChecked()) end)
    raidCheck:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Count by raid time")
        GameTooltip:AddLine("On: items with a lasting buff want enough to cover your raid time.", 1, 1, 1, true)
        GameTooltip:AddLine("Off: every item uses the amount you type in Want (the current amounts are kept).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    raidCheck:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local function SaveHours(self)
        local v = tonumber((string.gsub(self:GetText() or "", ",", ".")))
        if v and v > 0 then QPP:SetRaidHours(v) end
        self:SetText(QPP:GetRaidHours())
        self:ClearFocus()
    end
    raidBox:SetScript("OnEnterPressed", SaveHours)
    raidBox:SetScript("OnEditFocusLost", SaveHours)
    raidBox:SetScript("OnEscapePressed", function(self) self:SetText(QPP:GetRaidHours()); self:ClearFocus() end)
    raidBox:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Raid time to cover")
        GameTooltip:AddLine("Items with a lasting buff (blue in Lasts) want enough to cover this many hours, e.g. 3h and a 2h flask = 2 flasks. Halves work: 2.5", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    raidBox:SetScript("OnLeave", function() GameTooltip:Hide() end)

    sortDrop = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
    sortDrop:SetWidth(130)
    sortDrop:SetPoint("RIGHT", raidCheck, "LEFT", -12, 0)
    sortDrop:SetupMenu(function(_, root)
        for _, s in ipairs(SORTS) do
            root:CreateRadio(s.label, function() return (QPP:GetConsSort()) == s.key end, function() SortBy(s.key) end)
        end
    end)
    local sortLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    sortLabel:SetPoint("RIGHT", sortDrop, "LEFT", -6, 0)
    sortLabel:SetText("Sort:")

    -- column headings: click to sort
    local head = CreateFrame("Frame", nil, frame)
    head:SetHeight(16)
    head:SetPoint("TOPLEFT", 14, -86)
    head:SetPoint("RIGHT", frame, "RIGHT", -32, 0)
    local function Heading(key, label, point, offset, w, justify)
        local b = CreateFrame("Button", nil, head)
        b:SetHeight(16)
        if point == "LEFT" then
            b:SetPoint("LEFT", head, "LEFT", offset, 0)
            b:SetWidth(w)
        else
            b:SetPoint("RIGHT", head, "RIGHT", offset, 0)
            b:SetWidth(w or COL.numW)
        end
        b.text = b:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        b.text:SetAllPoints()
        b.text:SetJustifyH(justify or "CENTER")
        b.label = label
        b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        b:SetScript("OnClick", function() SortBy(key) end)
        headings[key] = b
    end
    local buyHead = head:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    buyHead:SetPoint("LEFT", head, "LEFT", COL.skip, 0)
    buyHead:SetText("Buy")
    Heading("name", "Item", "LEFT", COL.name, 160, "LEFT")
    Heading("lasts", "Lasts", "RIGHT", COL.lasts)
    Heading("want", "Want", "RIGHT", COL.want)
    Heading("bags", "Bags", "RIGHT", COL.bags)
    Heading("bank", "Bank", "RIGHT", COL.bank)
    Heading("mail", "Mail", "RIGHT", COL.mail)
    Heading("need", "Need", "RIGHT", COL.need)
    Heading("price", "Price each", "RIGHT", COL.price, COL.priceW, "RIGHT")
    Heading("cost", "Cost", "RIGHT", COL.cost, COL.costW, "RIGHT")

    scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
    scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -32, 124)
    listChild = CreateFrame("Frame", nil, scroll)
    listChild:SetSize(W - 46, 1)
    scroll:SetScrollChild(listChild)
    scroll:SetScript("OnSizeChanged", function(self, width) listChild:SetWidth(width) end)

    -- footer
    totalText = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    totalText:SetPoint("TOPLEFT", scroll, "BOTTOMLEFT", 0, -10)
    totalText:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    totalText:SetJustifyH("LEFT")

    statusText = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    statusText:SetPoint("BOTTOMLEFT", 16, 40)
    statusText:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    statusText:SetJustifyH("LEFT")

    -- drag the bottom-right corner to resize
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -4, 4)
    grip:SetFrameLevel(frame:GetFrameLevel() + 10)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        QPP.db.consWindowSize = { math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5) }
        if not frame.docked then   -- docked, its place is the auction house's, not yours
            local point, _, relPoint, x, y = frame:GetPoint()
            QPP.db.consWindow = { point, relPoint, x, y }
        end
    end)

    listButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    listButton:SetSize(240, 24)
    listButton:SetPoint("BOTTOMRIGHT", grip, "BOTTOMLEFT", -4, 8)
    listButton:SetText("Make Auctionator shopping list")
    listButton:SetScript("OnClick", function()
        local _, message = QPP:CreateConsumableShoppingList()
        Status(message)
        QPP:Print(message)
    end)

    -- the buff bar: use your buffs and see how long they have left
    local buffButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    buffButton:SetSize(96, 24)
    buffButton:SetPoint("RIGHT", listButton, "LEFT", -6, 0)
    buffButton:SetText("Buff bar")
    buffButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    buffButton:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then QPP:OpenBuffBarSettings() else QPP:ToggleBuffBar() end
    end)
    buffButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Buff bar")
        GameTooltip:AddLine("A button for each ticked item on your list: click to use it, "
            .. "and see how long each buff has left so you know when to refresh it.", 1, 1, 1, true)
        GameTooltip:AddLine(QPP:BuffBarShown() and "Click to hide it." or "Click to show it.", 0.4, 0.8, 1)
        GameTooltip:AddLine("Right-click: its settings (rows, size, moving it).", 0.4, 0.8, 1)
        GameTooltip:Show()
    end)
    buffButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    noteText = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    noteText:SetPoint("BOTTOMLEFT", 16, 18)
    noteText:SetPoint("RIGHT", buffButton, "LEFT", -10, 0)
    noteText:SetJustifyH("LEFT")

    -- buy bar: [icon] text ................ [main button] [Skip] [Stop]
    buyBar = CreateFrame("Frame", nil, frame)
    buyBar:SetHeight(28)
    buyBar:SetPoint("BOTTOMLEFT", 12, 62)
    buyBar:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    local barBg = buyBar:CreateTexture(nil, "BACKGROUND")
    barBg:SetAllPoints()
    do local r, g, b = QPP:Accent(); barBg:SetColorTexture(r, g, b, 0.12) end
    QPP:WhenSkinned(function() local r, g, b = QPP:Accent(); barBg:SetColorTexture(r, g, b, 0.12) end)
    buyBar.icon = buyBar:CreateTexture(nil, "ARTWORK")
    buyBar.icon:SetSize(22, 22)
    buyBar.icon:SetPoint("LEFT", 4, 0)
    buyBar.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    buyBar.stop = CreateFrame("Button", nil, buyBar, "UIPanelButtonTemplate")
    buyBar.stop:SetSize(56, 22)
    buyBar.stop:SetPoint("RIGHT", -4, 0)
    buyBar.stop:SetText("Stop")
    buyBar.stop:SetScript("OnClick", function()
        if QPP.bankMove.active then QPP:StopBankMove() else QPP:StopBuying() end
    end)
    buyBar.skip = CreateFrame("Button", nil, buyBar, "UIPanelButtonTemplate")
    buyBar.skip:SetSize(56, 22)
    buyBar.skip:SetPoint("RIGHT", buyBar.stop, "LEFT", -4, 0)
    buyBar.skip:SetText("Skip")
    buyBar.skip:SetScript("OnClick", function() QPP:SkipBuying() end)
    buyBar.main = CreateFrame("Button", nil, buyBar, "UIPanelButtonTemplate")
    buyBar.main:SetSize(170, 22)
    buyBar.main:SetPoint("RIGHT", buyBar.skip, "LEFT", -6, 0)
    buyBar.main:SetScript("OnClick", function()
        local state = QPP.ahBuy.state
        if state == "idle" or state == "done" then
            local ok, message = QPP:StartBuying()
            if not ok then Status(message) end
        else
            QPP:BuyStep()   -- Buy / Confirm / Try again, straight from this click
        end
    end)
    -- at the bank: take out what your raid time needs, or everything; put it all back
    local function BankButton(label, width, direction, all, anchorTo, tipTitle, tip)
        local b = CreateFrame("Button", nil, buyBar, "UIPanelButtonTemplate")
        b:SetSize(width, 22)
        b:SetPoint("RIGHT", anchorTo, "LEFT", -4, 0)
        b:SetText(label)
        b:SetScript("OnClick", function()
            local ok, message = QPP:StartBankMove(direction, all)
            if not ok then   -- said in the bar, where you're looking
                QPP.bankMove.result = "|cffffd100" .. message .. "|r"
                QPP:UpdateBuyBar()
            end
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(tipTitle)
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            if self.needsRaidTime then
                GameTooltip:AddLine("Turn on Raid time to use this.", 1, 0.3, 0.3, true)
            elseif self.count then
                GameTooltip:AddLine(("%d item(s) to move."):format(self.count), 1, 0.82, 0)
            end
            if self.short and self.short > 0 then
                GameTooltip:AddLine(("Not enough room: %d slot(s) short, so some stay where they are."):format(self.short), 1, 0.3, 0.3, true)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end   -- tooltip says why
        b:Hide()
        return b
    end
    buyBar.put = BankButton("Put all in bank", 116, "in", false, buyBar.stop, "Put all in bank",
        "Puts everything on your list from your bags into the bank.")
    buyBar.takeAll = BankButton("Take all", 80, "out", true, buyBar.put, "Take all",
        "Takes everything on your list out of the bank. "
        .. "Checks your bag space first: whatever doesn't fit stays in the bank.")
    buyBar.takeExtra = BankButton("Take surplus", 104, "out", "extra", buyBar.takeAll, "Take surplus",
        "Takes only the surplus, what's over your raid time's need: need 10, have 13, it takes the 3. "
        .. "Unticked items stay in the bank. Checks your bag space first: whatever doesn't fit stays in the bank.")
    buyBar.take = BankButton("Take for raid", 110, "out", false, buyBar.takeExtra, "Take for raid",
        "Takes out what each ticked item still needs for your raid time (the yellow numbers in Bank), up to your Want. "
        .. "Checks your bag space first: whatever doesn't fit stays in the bank.")

    buyBar.text = buyBar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    buyBar.text:SetPoint("LEFT", buyBar.icon, "RIGHT", 6, 0)
    buyBar.text:SetPoint("RIGHT", buyBar.main, "LEFT", -6, 0)
    buyBar.text:SetJustifyH("LEFT")
    buyBar.text:SetWordWrap(true)

    -- EllesmereUI's look: its window, then every widget in it
    QPP:WhenSkinned(function(S)
        if S.Shell then pcall(S.Shell, frame) end
        if frame.Inset and S.Inset then pcall(S.Inset, frame.Inset) end
        if frame.CloseButton and S.CloseButton then pcall(S.CloseButton, frame.CloseButton) end
    end)
    QPP:SkinTree(frame)
    frame:Hide()
end

-- At the bank the bar moves things between bank and bags instead of buying
local function UpdateBankBar()
    local m = QPP.bankMove
    buyBar.main:Hide()
    buyBar.skip:Hide()
    buyBar.icon:Hide()
    buyBar.stop:SetShown(m.active)
    buyBar.take:Show()
    buyBar.takeExtra:Show()
    buyBar.takeAll:Show()
    buyBar.put:Show()
    buyBar.text:SetPoint("RIGHT", buyBar.take, "LEFT", -6, 0)
    if m.active then
        buyBar.take:Disable()
        buyBar.takeExtra:Disable()
        buyBar.takeAll:Disable()
        buyBar.put:Disable()
        buyBar.text:SetText(("%s... %d of %d"):format(m.direction == "out" and "Taking out" or "Putting back",
            m.moved or 0, m.total or 0))
        return
    end
    local out, outAll, back = QPP:PlanBankMove("out"), QPP:PlanBankMove("out", true), QPP:PlanBankMove("in")
    local outExtra = QPP:PlanBankMove("out", "extra")
    -- Take for raid and Take surplus work from your raid time: greyed out while Raid time is off
    local raidTime = QPP:UsesRaidTime()
    buyBar.take.needsRaidTime = not raidTime
    buyBar.take:SetEnabled(raidTime and out.total > 0)
    buyBar.takeExtra.needsRaidTime = not raidTime
    buyBar.takeExtra:SetEnabled(raidTime and outExtra.total > 0)
    buyBar.takeAll:SetEnabled(outAll.total > 0)
    buyBar.put:SetEnabled(back.total > 0)
    buyBar.take.short, buyBar.takeAll.short, buyBar.put.short = out.slotsShort, outAll.slotsShort, back.slotsShort
    buyBar.takeExtra.short = outExtra.slotsShort
    buyBar.takeAll.count, buyBar.takeExtra.count = outAll.total, outExtra.total
    -- free slots on each side, and how many each button would fill
    local function Side(label, free, plan, verb)
        local t = ("%s: |cffffffff%d|r free slot%s"):format(label, free, free == 1 and "" or "s")
        if plan.slotsShort > 0 then
            t = t .. (" |cffff5050(%s needs %d, %d short)|r"):format(verb, plan.slots, plan.slotsShort)
        elseif plan.total > 0 then
            t = t .. (" |cffaaaaaa(%s fills %d)|r"):format(verb, plan.slots)
        end
        return t
    end
    local text = Side("Bags", out.free, out, "taking out") .. "  |cffaaaaaa·|r  " .. Side("Bank", back.free, back, "putting back")
    buyBar.take.count, buyBar.put.count = out.total, back.total
    if m.result then text = m.result .. "\n" .. text end
    buyBar.text:SetText(text)
end

---------------------------------------------------------------------------
-- Purchase history window: newest first, with the grand total and the last 7 and 30 days
---------------------------------------------------------------------------
local histFrame
local HIST_PAGE = 100    -- lines listed at first; "Show more" adds this many each time
local histShown = HIST_PAGE

function QPP:RefreshPurchaseHistory()
    if not (histFrame and histFrame:IsShown()) then return end
    local c = self:ConsDB()
    local list = c.purchases or {}
    local now = time()
    local week, month = 0, 0
    for _, p in ipairs(list) do
        if now - p.t <= 7 * 86400 then week = week + p.price end
        if now - p.t <= 30 * 86400 then month = month + p.price end
    end
    local since = c.spentSince and date("%d %b %Y", c.spentSince) or "-"
    histFrame.total:SetText(("Spent in all: %s  |cff888888(%d purchases since %s)|r\nLast 7 days: %s     Last 30 days: %s")
        :format(Money(c.spentTotal or 0), c.spentCount or 0, since, Money(week), Money(month)))
    local lines = {}
    for i = #list, math.max(1, #list - histShown + 1), -1 do
        local p = list[i]
        local name = (self:ConsumableInfo(p.id)) or ("item " .. p.id)
        lines[#lines + 1] = ("|cff888888%s|r  %s x%d  %s  |cff888888(%s each)|r"):format(date("%d %b %H:%M", p.t), name, p.qty,
            Money(p.price), Money(p.price / math.max(1, p.qty)))
    end
    if #lines == 0 then lines[1] = "|cff888888Nothing bought through the addon yet.|r" end
    histFrame.text:SetText(table.concat(lines, "\n"))
    local h = (tonumber(histFrame.text:GetStringHeight()) or 0) + 8
    local left = #list - math.min(#list, histShown)
    if left > 0 then
        histFrame.more:ClearAllPoints()
        histFrame.more:SetPoint("TOPLEFT", histFrame.child, "TOPLEFT", 2, -h)
        histFrame.more:SetText(("Show more (%d left)"):format(left))
        histFrame.more:Show()
        h = h + 30
    else
        histFrame.more:Hide()
    end
    histFrame.child:SetHeight(math.max(40, h))
end

function QPP:TogglePurchaseHistory()
    if not histFrame then
        histFrame = CreateFrame("Frame", "QuintasRaidConsumablesHistory", UIParent, "BasicFrameTemplateWithInset")
        QPP.historyFrame = histFrame
        histFrame:SetSize(520, 420)
        histFrame:SetPoint("CENTER", 0, 40)
        histFrame:SetFrameStrata("DIALOG")
        histFrame:SetToplevel(true)
        histFrame:SetClampedToScreen(true)
        histFrame:SetMovable(true)
        histFrame:EnableMouse(true)
        histFrame:RegisterForDrag("LeftButton")
        histFrame:SetScript("OnDragStart", histFrame.StartMoving)
        histFrame:SetScript("OnDragStop", histFrame.StopMovingOrSizing)
        tinsert(UISpecialFrames, histFrame:GetName())
        local title = histFrame.TitleText or histFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        if not histFrame.TitleText then title:SetPoint("TOP", 0, -5) end
        title:SetText("Purchase history")
        histFrame.total = histFrame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        histFrame.total:SetPoint("TOPLEFT", 14, -32)
        histFrame.total:SetPoint("RIGHT", -14, 0)
        histFrame.total:SetJustifyH("LEFT")
        local scroll = CreateFrame("ScrollFrame", nil, histFrame, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 12, -72)
        scroll:SetPoint("BOTTOMRIGHT", -32, 40)
        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(470, 40)
        scroll:SetScrollChild(child)
        histFrame.child = child
        histFrame.text = child:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        histFrame.text:SetPoint("TOPLEFT", 2, -2)
        histFrame.text:SetWidth(466)
        histFrame.text:SetJustifyH("LEFT")
        histFrame.text:SetSpacing(3)
        histFrame.more = CreateFrame("Button", nil, child, "UIPanelButtonTemplate")
        histFrame.more:SetSize(160, 22)
        histFrame.more:SetScript("OnClick", function()
            histShown = histShown + HIST_PAGE
            QPP:RefreshPurchaseHistory()
        end)
        histFrame.more:Hide()
        local clear = CreateFrame("Button", nil, histFrame, "UIPanelButtonTemplate")
        clear:SetSize(110, 22)
        clear:SetPoint("BOTTOMRIGHT", -12, 10)
        clear:SetText("Clear history")
        clear:SetScript("OnClick", function() StaticPopup_Show("QRC_CLEAR_HISTORY") end)
        StaticPopupDialogs["QRC_CLEAR_HISTORY"] = {
            text = "Clear the purchase history and the grand total for this character? This can't be undone.",
            button1 = YES or "Yes", button2 = NO or "No",
            OnAccept = function() QPP:ClearPurchaseHistory() end,
            timeout = 0, whileDead = true, hideOnEscape = true,
        }
        histFrame:SetScript("OnShow", function() histShown = HIST_PAGE; QPP:RefreshPurchaseHistory() end)
        if QPP.Classic and QPP.Classic.Tree and QPP.ClassicActive and QPP:ClassicActive() then pcall(QPP.Classic.Tree, histFrame) end
        histFrame:Hide()
    end
    histFrame:SetShown(not histFrame:IsShown())
end

function QPP:UpdateBuyBar()
    if not buyBar then return end
    for _, row in ipairs(itemRows) do RefreshRowBuy(row) end
    for _, row in ipairs(matRows) do RefreshRowMats(row) end
    if self:IsBankOpen() and not self:CanBuyHere() then return UpdateBankBar() end
    buyBar.take:Hide()
    buyBar.takeExtra:Hide()
    buyBar.takeAll:Hide()
    buyBar.put:Hide()
    buyBar.main:Show()
    buyBar.text:SetPoint("RIGHT", buyBar.main, "LEFT", -6, 0)
    local b = self.ahBuy
    local item = b.queue[b.index]
    local busy = b.state ~= "idle" and b.state ~= "done"
    buyBar.skip:SetShown(busy)
    buyBar.stop:SetShown(busy)
    buyBar.icon:SetShown(item ~= nil and busy)
    if item then buyBar.icon:SetTexture(select(3, self:ConsumableInfo(item.id))) end
    local progress = busy and ("|cffaaaaaa(%d of %d)|r "):format(b.index, #b.queue) or ""
    local text, label, enabled = "", "Buy all missing", false

    if not self:CanBuyHere() then
        text = "Open the auction house to buy what's missing, or your bank to move things between bank and bags."
    elseif b.state == "idle" or b.state == "done" then
        local missing = 0
        for _, e in ipairs(self:GetConsumables()) do
            if self:ConsumableBuyNeed(e) > 0 then missing = missing + 1 end
        end
        if b.state == "done" and b.bought > 0 then
            text = ("|cff40ff40Bought %d item(s) for %s: they're in your mail.|r "):format(b.bought, Money(b.spent))
        end
        text = text .. (missing > 0 and ("%d item(s) missing. You'll see and confirm each price."):format(missing)
            or "Nothing missing.")
        label, enabled = ("Buy all missing (%d)"):format(missing), missing > 0
    elseif b.state == "searching" then
        text = progress .. ("Checking prices for %s..."):format(item and item.name or "?")
        label = "Please wait..."
    elseif b.state == "noanswer" then
        text = progress .. ("%s: %s"):format(item and item.name or "?", b.message or "no answer.")
        label, enabled = "Try again", true
    elseif b.state == "ready" and item and item.mode == "item" and (item.qty or 0) > 0 then
        local a = item.auction
        text = progress .. ("%s: a stack of %d for %s (%s each)"):format(item.name, a.quantity, Money(a.price),
            Money(a.price / a.quantity))
        if a.quantity > item.need then
            text = text .. (" |cffffd100you need %d; no smaller stack for sale|r"):format(item.need)
        elseif a.quantity < item.need then
            -- sold as separate stacks: one click per stack until you have them all
            text = text .. (" |cffaaaaaa(%d still missing; these are sold as separate stacks, one click each)|r")
                :format(item.need)
        end
        local ratio = self:BuyPriceRatio(a.price / a.quantity)
        if ratio and ratio >= self:BuyWarnRatio() then
            text = text .. (" |cffff3030%d%% above the usual price!|r"):format(math.floor((ratio - 1) * 100 + 0.5))
        end
        label, enabled = ("Buy %d"):format(a.quantity), true
    elseif b.state == "ready" then
        if (item.qty or 0) <= 0 then
            text = progress .. ("%s: %s"):format(item.name, b.message or "none for sale.")
            label = "Can't buy"
        else
            local each = item.minUnit == item.maxUnit and Money(item.minUnit)
                or (Money(item.minUnit) .. " to " .. Money(item.maxUnit))
            text = progress .. ("%s x%d: about %s (%s each)"):format(item.name, item.qty, Money(item.estimate), each)
            if item.qty < item.need then
                text = text .. (" |cffffd100only %d for sale, you need %d|r"):format(item.qty, item.need)
            end
            label, enabled = ("Buy %d"):format(item.qty), true
        end
    elseif b.state == "quoting" then
        text = progress .. ("Getting the exact price for %s..."):format(item.name)
        label = "Please wait..."
    elseif b.state == "confirm" then
        text = progress .. ("|cffffffff%s x%d for %s|r (%s each)"):format(item.name, item.qty,
            Money(b.quote.total), Money(b.quote.unit))
        local ratio = self:BuyPriceRatio(b.quote.unit)
        if ratio and ratio >= self:BuyWarnRatio() then
            text = text .. (" |cffff3030%d%% above the usual price!|r"):format(math.floor((ratio - 1) * 100 + 0.5))
        end
        label, enabled = "Confirm purchase", true
    elseif b.state == "buying" then
        text = progress .. ("Buying %s... waiting for the auction house to say it went through."):format(item.name)
        label = "Please wait..."
    elseif b.state == "unsure" then
        text = progress .. ("|cffffd100No word back on %s.|r If it went through, it's in your mail and the chat says "
            .. "\"You won an auction\". Look again checks what's still missing first."):format(item.name)
        label, enabled = "Look again", true
    end
    if b.message and b.state ~= "noanswer" and not (b.state == "ready" and item and (item.qty or 0) <= 0) then text = text .. "  |cffffd100" .. b.message .. "|r" end
    buyBar.text:SetText(text)
    buyBar.main:SetText(label)
    buyBar.main:SetEnabled(enabled and self:CanBuyHere())
end

-- reason: "bank" / "ah" when the bank or auction house opened it (only with its setting on),
-- "button" / "bankbutton" for the Consumables button on the auction house / bank,
-- nil for you (/qrc, settings)
function QPP:ShowConsumablesWindow(reason)
    -- the bank and auction house open it only when you've asked for that
    if reason == "bank" and not self:ConsOption("openAtBank") then return end
    if reason == "ah" and not self:ConsOption("openAtAH") then return end
    if not frame then Build() end
    if not frame:IsShown() then
        -- what opened it, kept in the saved settings (consOpenLog) for checking
        local log = QPP.db.consOpenLog or {}
        table.insert(log, 1, { time = date("%Y-%m-%d %H:%M:%S"), reason = reason or "you",
            openAtAH = self:ConsOption("openAtAH"), openAtBank = self:ConsOption("openAtBank"),
            stack = debugstack and debugstack(2, 6, 0) or nil })
        while #log > 8 do table.remove(log) end
        QPP.db.consOpenLog = log
        if reason == "button" then reason = "ah" end           -- closes with the auction house
        if reason == "bankbutton" then reason = "bank" end     -- closes with the bank
        autoOpenedBy = reason
        opening = true
        frame:Show()
        opening = false
        if reason == "ah" then C_Timer.After(0, function() QPP:DockConsumables() end) end
        if reason == "bank" then
            local host = QPP:BankWindow()
            if host then C_Timer.After(0, function() QPP:DockConsumables(host) end) end
        end
    end
    self:UpdateConsumablesWindow()
end

---------------------------------------------------------------------------
-- On the auction house window (Auctionator's tabs live in it): a button left of its close
-- button opens or closes this window, docked to the auction house's right edge. Opened by
-- the auction house itself (setting "Open it when I open the auction house") it docks the
-- same way. Drag it to put it somewhere else; once closed it goes back to its own place.
---------------------------------------------------------------------------
local ahButton

-- host: the window to dock to (the auction house when not given, or the bank). It goes on
-- the host's right, or on its left when there's no room on the right.
function QPP:DockConsumables(host)
    host = host or AuctionHouseFrame
    if not (frame and frame:IsShown() and host and host:IsVisible()) then return end
    frame:ClearAllPoints()
    local hostRight = (host:GetRight() or 0) * host:GetEffectiveScale()
    local need = (frame:GetWidth() + 2) * frame:GetEffectiveScale()
    local screen = UIParent:GetRight() * UIParent:GetEffectiveScale()
    if hostRight + need > screen then
        frame:SetPoint("TOPRIGHT", host, "TOPLEFT", -2, 0)
    else
        frame:SetPoint("TOPLEFT", host, "TOPRIGHT", 2, 0)
    end
    frame.docked = true
end

function QPP:UndockConsumables()
    if not (frame and frame.docked) then return end
    frame.docked = false
    frame:ClearAllPoints()
    local pos = QPP.db.consWindow
    if pos then frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else frame:SetPoint("CENTER") end
end

local function MakeAHButton()
    if ahButton or not AuctionHouseFrame then return end
    -- the auction house's own button style, with its name on it
    ahButton = CreateFrame("Button", nil, AuctionHouseFrame, "UIPanelButtonTemplate")
    ahButton:SetText("Consumables")
    ahButton:SetSize(math.max(96, (ahButton:GetFontString() and ahButton:GetFontString():GetStringWidth() or 76) + 24), 20)
    local close = AuctionHouseFrame.CloseButton
    if close then
        ahButton:SetPoint("RIGHT", close, "LEFT", -2, 0)
        ahButton:SetFrameLevel(math.max(close:GetFrameLevel(), AuctionHouseFrame:GetFrameLevel() + 5))
    else
        ahButton:SetPoint("TOPRIGHT", AuctionHouseFrame, "TOPRIGHT", -28, -2)
        ahButton:SetFrameLevel(AuctionHouseFrame:GetFrameLevel() + 20)
    end
    ahButton:SetScript("OnClick", function()
        if frame and frame:IsShown() then
            frame:Hide()
        else
            QPP:ShowConsumablesWindow("button")
            QPP:DockConsumables()
        end
    end)
    ahButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Raid consumables")
        GameTooltip:AddLine("Quinta's Raid Consumables: your list, what's missing, and buying it from here.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    ahButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    QPP:SkinTree(ahButton)
end

local ahEvents = CreateFrame("Frame")
pcall(ahEvents.RegisterEvent, ahEvents, "AUCTION_HOUSE_SHOW")
pcall(ahEvents.RegisterEvent, ahEvents, "AUCTION_HOUSE_CLOSED")
ahEvents:SetScript("OnEvent", function(_, event)
    if event == "AUCTION_HOUSE_SHOW" then
        -- a moment later: the auction house window is made when it first opens
        C_Timer.After(0, function()
            MakeAHButton()
            if frame and frame:IsShown() and autoOpenedBy == "ah" then QPP:DockConsumables() end
        end)
    else
        QPP:UndockConsumables()
    end
end)

---------------------------------------------------------------------------
-- On the bank: the same Consumables button. Bag addons can hide Blizzard's bank and show
-- their own window (EllesmereUI Bags shows EUI_BankFrame), so the button goes on whichever
-- bank window is on screen.
---------------------------------------------------------------------------
local bankButtons = {}

function QPP:BankWindow()
    for _, name in ipairs({ "EUI_BankFrame", "BankFrame" }) do
        local f = _G[name]
        if f and f.IsVisible and f:IsVisible() then return f end
    end
end

-- EllesmereUI's bank header: its row of tools is [show bags][sort][search box] on the right,
-- or (its WoW Forever style) a wide search box with [show bags][sort] after it. The button goes
-- left of that row, or next to the "Bank" title when the search box fills the row.
local function PlaceOnEUIBank(b, host)
    local search, bags = _G.EUI_BankSearchBox, host._bagsBtn
    local first = bags or search
    b:ClearAllPoints()
    local sLeft, fLeft = search and search:GetLeft(), first and first:GetLeft()
    if search and first and first ~= search and sLeft and fLeft and sLeft < fLeft then
        -- the search box comes first and fills the row: next to the title
        local count = host._headerItemCount or host._headerTitle
        if count then
            b:SetPoint("LEFT", count, "RIGHT", 10, 0)
            return
        end
    end
    if bags then
        b:SetPoint("RIGHT", bags, "LEFT", -8, 0)
    elseif search then
        b:SetPoint("RIGHT", search, "LEFT", -45, 0)   -- clear of the sort button (24 wide, 13 off the box)
    else
        b:SetPoint("TOPRIGHT", host, "TOPRIGHT", -40, -6)
    end
end

local function MakeBankButton(host)
    local b = bankButtons[host]
    if b then
        b:Show()
        if host == _G.EUI_BankFrame then PlaceOnEUIBank(b, host) end   -- its layout can change
        return
    end
    b = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
    bankButtons[host] = b
    b:SetText("Consumables")
    b:SetSize(math.max(96, (b:GetFontString() and b:GetFontString():GetStringWidth() or 76) + 24), 20)
    if host == _G.EUI_BankFrame then
        PlaceOnEUIBank(b, host)
    elseif host.CloseButton then
        b:SetPoint("RIGHT", host.CloseButton, "LEFT", -2, 0)
    else
        b:SetPoint("TOPRIGHT", host, "TOPRIGHT", -28, -2)
    end
    b:SetFrameLevel(host:GetFrameLevel() + 20)
    b:SetScript("OnClick", function()
        if frame and frame:IsShown() then
            frame:Hide()
        else
            QPP:ShowConsumablesWindow("bankbutton")
        end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Raid consumables")
        GameTooltip:AddLine("Quinta's Raid Consumables: your list, what's missing, and taking it from the bank.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    QPP:SkinTree(b)
end

local bankEvents = CreateFrame("Frame")
pcall(bankEvents.RegisterEvent, bankEvents, "BANKFRAME_OPENED")
pcall(bankEvents.RegisterEvent, bankEvents, "BANKFRAME_CLOSED")
bankEvents:SetScript("OnEvent", function(_, event)
    if event == "BANKFRAME_OPENED" then
        -- bag addons show their bank window a moment after the event: look again if it isn't up yet
        local function Place(tries)
            local host = QPP:BankWindow()
            if host then
                MakeBankButton(host)
                -- opened by the bank (setting "Open it when I open my bank"): dock it to the bank
                if frame and frame:IsShown() and autoOpenedBy == "bank" then QPP:DockConsumables(host) end
            elseif tries > 0 then C_Timer.After(0.25, function() Place(tries - 1) end) end
        end
        C_Timer.After(0.05, function() Place(8) end)
    else
        QPP:UndockConsumables()
    end
end)

-- Closing the bank or auction house closes the window only if that's what opened it
function QPP:HideConsumablesWindow(reason)
    if frame and frame:IsShown() and reason and autoOpenedBy == reason then frame:Hide() end
end

function QPP:ToggleConsumablesWindow()
    if frame and frame:IsShown() then frame:Hide() else self:ShowConsumablesWindow() end
end

QPP.commands.cons = function() QPP:ToggleConsumablesWindow() end

---------------------------------------------------------------------------
-- Settings page: Options > AddOns > Quinta's Raid Consumables
---------------------------------------------------------------------------
-- Two columns of sections. In the classic look each section sits in a metal box (UI.Section);
-- tick-box labels wrap at WRAP so they stay inside their column.
local COL2 = 300   -- x of the right-hand column
local WRAP = 225   -- tick-box label width

local function BuildOptions()
    local UI = QPP.UI
    local panel = CreateFrame("Frame")
    panel.name = "Consumables"

    local logo = panel:CreateTexture(nil, "ARTWORK")
    logo:SetSize(44, 44)
    logo:SetPoint("TOPLEFT", 16, -16)
    logo:SetTexture("Interface\\AddOns\\QuintasRaidConsumables\\Media\\Icon")
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -2)
    title:SetText("Quinta's Raid Consumables")
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("QuintasRaidConsumables", "Version")
    if version then
        local v = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        v:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 2)
        v:SetText("v" .. version)
    end
    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetWidth(520)
    sub:SetJustifyH("LEFT")
    sub:SetText("Your raid consumables: what's in your bags, bank and mail, what's missing, and an Auctionator shopping list for the rest. The list is per character.")

    -- left column: the window, buying
    local winHead = UI.Header(panel, "Window")
    winHead:SetPoint("TOPLEFT", 16, -100)
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(220, 22)
    open:SetPoint("TOPLEFT", winHead, "BOTTOMLEFT", 0, -8)
    open:SetText("Open the consumables window")
    open:SetScript("OnClick", function() QPP:ShowConsumablesWindow() end)
    local atBank = UI.Check(panel, "Open it when I open my bank",
        function() return QPP:ConsOption("openAtBank") end,
        function(on) QPP:SetConsOption("openAtBank", on) end, WRAP)
    atBank:SetPoint("TOPLEFT", open, "BOTTOMLEFT", -4, -6)
    local atAH = UI.Check(panel, "Open it when I open the auction house",
        function() return QPP:ConsOption("openAtAH") end,
        function(on) QPP:SetConsOption("openAtAH", on) end, WRAP)
    atAH:SetPoint("TOPLEFT", atBank, "BOTTOMLEFT", 0, 0)
    UI.Section(panel, winHead, atAH, nil, -4)

    local buyHead = UI.Header(panel, "Auction house")
    buyHead:SetPoint("TOPLEFT", atAH, "BOTTOMLEFT", 4, -40)
    local autoPay = UI.Check(panel, "Pay at once when the price is normal (no Confirm click)",
        function() return QPP:ConsOption("autoConfirm") end,
        function(on) QPP:SetConsOption("autoConfirm", on) end, WRAP)
    autoPay:SetPoint("TOPLEFT", buyHead, "BOTTOMLEFT", -4, -6)
    local autoHint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    autoHint:SetPoint("TOPLEFT", autoPay, "BOTTOMLEFT", 30, -2)
    autoHint:SetWidth(WRAP)
    autoHint:SetJustifyH("LEFT")
    autoHint:SetText("Normal = under 1.5 times Auctionator's usual price, and you have the gold. Higher, or no Auctionator price: you confirm it yourself.")

    local nameLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    nameLabel:SetPoint("TOPLEFT", autoHint, "BOTTOMLEFT", -26, -10)
    nameLabel:SetWidth(250)
    nameLabel:SetJustifyH("LEFT")
    nameLabel:SetText("Auctionator shopping list name (replaced each time you make it):")
    local nameBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    nameBox:SetSize(220, 20)
    nameBox:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 6, -6)
    nameBox:SetAutoFocus(false)
    local function SaveName(self)
        local text = strtrim(self:GetText() or "")
        if text ~= "" then QPP:SetConsOption("listName", text) end
        self:SetText(QPP:ConsOption("listName"))
        self:ClearFocus()
    end
    nameBox:SetScript("OnEnterPressed", SaveName)
    nameBox:SetScript("OnEditFocusLost", SaveName)
    UI.Section(panel, buyHead, nameBox, nil, 6)

    local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", nameBox, "BOTTOMLEFT", -6, -30)
    hint:SetText("/qrc opens and closes the window   /qrc buffs the buff bar   /qrc settings this page")

    -- right column: the buff bar (its own page), the look
    local barHead = UI.Header(panel, "Buff bar")
    barHead:SetPoint("TOPLEFT", 16 + COL2, -100)
    local barShown = UI.Check(panel, "Show the buff bar (click a button to use the item, see how long each buff has left)",
        function() return QPP:BuffBarShown() end,
        function(on) QPP:SetBuffBarShown(on) end, WRAP)
    barShown:SetPoint("TOPLEFT", barHead, "BOTTOMLEFT", -4, -6)
    local barMore = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    barMore:SetSize(160, 22)
    barMore:SetPoint("TOPLEFT", barShown, "BOTTOMLEFT", 4, -6)
    barMore:SetText("Buff bar settings")
    barMore:SetScript("OnClick", function() QPP:OpenBuffBarSettings() end)
    local barHint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    barHint:SetPoint("TOPLEFT", barMore, "BOTTOMLEFT", 0, -6)
    barHint:SetWidth(250)
    barHint:SetJustifyH("LEFT")
    barHint:SetText("Rows, size, spacing, moving it and more. /qrc buffs shows or hides it.")
    UI.Section(panel, barHead, barHint)

    local looks = UI.Header(panel, "Look")
    looks:SetPoint("TOPLEFT", barHint, "BOTTOMLEFT", 0, -40)
    local installed = QPP:EUIInstalled()
    local reloadNote
    local eui = UI.Check(panel, "Use EllesmereUI's look (window, buttons, accent colour and font)",
        function() return installed and QPP:WantsEUILook() end,
        function(on)
            QPP.db.euiLook = on
            if reloadNote then reloadNote:Show() end
        end, WRAP)
    eui:SetPoint("TOPLEFT", looks, "BOTTOMLEFT", -4, -6)
    eui:SetEnabled(installed)
    local euiHint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    euiHint:SetPoint("TOPLEFT", eui, "BOTTOMLEFT", 30, -2)
    euiHint:SetWidth(WRAP)
    euiHint:SetJustifyH("LEFT")
    if not installed then
        euiHint:SetText("EllesmereUI isn't installed (or is turned off), so the addon keeps the classic look.")
    elseif not QPP:EUISkinModule() then
        euiHint:SetText("Off: the classic look. |cffffd100EllesmereUI's \"Blizzard Skins+\" module is off|r, so with this on only EllesmereUI's accent colour is used. "
            .. "Turn that module on in your AddOns list for EllesmereUI's window, buttons and boxes too.")
    else
        euiHint:SetText("Off: the classic look. EllesmereUI can also switch this off for this addon: Blizzard Skins+ > Window Skins > Third-Party Addons.")
    end
    reloadNote = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reloadNote:SetSize(160, 22)
    reloadNote:SetPoint("TOPLEFT", euiHint, "BOTTOMLEFT", 0, -6)
    reloadNote:SetText("Reload to apply")
    reloadNote:SetScript("OnClick", function() ReloadUI() end)
    reloadNote:Hide()
    UI.Section(panel, looks, euiHint, nil, 26)

    -- Gourmand (WoW Forever legacy talent): food buffs last longer, per character
    local foodHead = UI.Header(panel, "Food (Gourmand)")
    foodHead:SetPoint("TOPLEFT", euiHint, "BOTTOMLEFT", -26, -56)   -- clear of "Reload to apply"
    local gourmand = UI.Slider(panel, "Gourmand legacy talent on this character", 0, 3, 1,
        function() return QPP:GourmandRank() end,
        function(v) QPP:SetGourmandRank(v) end,
        function(v) return v == 0 and "None" or ("Rank %d (+%d%%)"):format(v, ({ 33, 67, 100 })[v]) end)
    gourmand:SetPoint("TOPLEFT", foodHead, "BOTTOMLEFT", 0, -8)
    local foodHint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    foodHint:SetPoint("TOPLEFT", gourmand, "BOTTOMLEFT", 0, -4)
    foodHint:SetWidth(250)
    foodHint:SetJustifyH("LEFT")
    foodHint:SetText("Well Fed food lasts 33/67/100% longer with it, so you need fewer for your raid time. It sets itself when you eat a food from the list.")
    UI.Section(panel, foodHead, foodHint)


    panel:SetScript("OnShow", function()
        UI.RefreshAll()
        nameBox:SetText(QPP:ConsOption("listName"))
    end)

    local category
    if QPP.settingsCategory and Settings.RegisterCanvasLayoutSubcategory then
        category = Settings.RegisterCanvasLayoutSubcategory(QPP.settingsCategory, panel, panel.name)
    else
        category = Settings.RegisterCanvasLayoutCategory(panel, "Quinta's Raid Consumables")
        Settings.RegisterAddOnCategory(category)
    end
    QPP.consCategory = category
    QPP:SkinTree(panel)
end

-- The buff bar's own page (under the addon's settings). The bar shows while it's open, so you
-- see each change. It scrolls: there's more on it than fits.
local function BuildBarOptions()
    local UI = QPP.UI
    local panel = CreateFrame("Frame")
    panel.name = "Buff bar"
    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -4)
    scroll:SetPoint("BOTTOMRIGHT", -28, 4)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(600, 800)
    scroll:SetScrollChild(content)
    scroll:SetScript("OnSizeChanged", function(self, w) if w and w > 0 then content:SetWidth(w) end end)

    local title = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Buff bar")
    local sub = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    sub:SetWidth(540)
    sub:SetJustifyH("LEFT")
    sub:SetText("A button for each ticked item on your list. The bar shows while this page is open, with every button, so you can see your changes.")

    -- left column: showing and moving it, what hides, the look
    local barHead = UI.Header(content, "Buff bar")
    barHead:SetPoint("TOPLEFT", 16, -84)
    local shown = UI.Check(content, "Show the buff bar",
        function() return QPP:BuffBarShown() end,
        function(on) QPP:SetBuffBarShown(on) end, WRAP)
    shown:SetPoint("TOPLEFT", barHead, "BOTTOMLEFT", -4, -6)
    local raid = UI.Check(content, "Only inside raids",
        function() return QPP:BuffBarRaidOnly() end,
        function(on) QPP:SetBuffBarRaidOnly(on) end, WRAP)
    raid:SetPoint("TOPLEFT", shown, "BOTTOMLEFT", 0, 0)
    local unlocked = UI.Check(content, "Unlock it to move it (drag it anywhere; it locks itself when combat starts)",
        function() return not QPP:BuffBarLocked() end,
        function(on) QPP:SetBuffBarLocked(not on) end, WRAP)
    unlocked:SetPoint("TOPLEFT", raid, "BOTTOMLEFT", 0, -2)
    local reset = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    reset:SetSize(130, 22)
    reset:SetPoint("TOPLEFT", unlocked, "BOTTOMLEFT", 4, -6)
    reset:SetText("Reset position")
    reset:SetScript("OnClick", function() QPP:ResetBuffBarPosition() end)
    UI.Section(content, barHead, reset)

    local hiding = UI.Header(content, "While a buff is up")
    hiding:SetPoint("TOPLEFT", reset, "BOTTOMLEFT", 0, -40)
    local hide = UI.Check(content, "Hide its button, and show it again when the buff is about to run out",
        function() return QPP:BuffBarOption("hideBuffed") end,
        function(on) QPP:SetBuffBarOption("hideBuffed", on) end, WRAP)
    hide:SetPoint("TOPLEFT", hiding, "BOTTOMLEFT", -4, -6)
    local showAt = UI.Slider(content, "Show it again with this much left", 1, 15, 1,
        function() return QPP:BuffBarOption("showAt") end,
        function(v) QPP:SetBuffBarOption("showAt", v) end,
        function(v) return v .. " min" end)
    showAt:SetPoint("TOPLEFT", hide, "BOTTOMLEFT", 4, -8)
    local hideHint = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hideHint:SetPoint("TOPLEFT", showAt, "BOTTOMLEFT", 0, -6)
    hideHint:SetWidth(250)
    hideHint:SetJustifyH("LEFT")
    hideHint:SetText("Each button keeps its place. In combat the game doesn't let addons remove buttons, so there "
        .. "they're made invisible instead: a click on an empty spot still uses that item.")
    UI.Section(content, hiding, hideHint)

    local look = UI.Header(content, "Look")
    look:SetPoint("TOPLEFT", hideHint, "BOTTOMLEFT", 0, -40)
    local titleBar = UI.Check(content, "Title bar (cog and close button)",
        function() return QPP:BuffBarOption("title") end,
        function(on) QPP:SetBuffBarOption("title", on) end, WRAP)
    titleBar:SetPoint("TOPLEFT", look, "BOTTOMLEFT", -4, -6)
    local background = UI.Check(content, "Background",
        function() return QPP:BuffBarOption("background") end,
        function(on) QPP:SetBuffBarOption("background", on) end, WRAP)
    background:SetPoint("TOPLEFT", titleBar, "BOTTOMLEFT", 0, 0)
    local growUp = UI.Check(content, "Rows grow upward (for a bar low on the screen)",
        function() return QPP:BuffBarOption("growUp") end,
        function(on) QPP:SetBuffBarOption("growUp", on) end, WRAP)
    growUp:SetPoint("TOPLEFT", background, "BOTTOMLEFT", 0, 0)
    local strataLabel = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    strataLabel:SetPoint("TOPLEFT", growUp, "BOTTOMLEFT", 4, -8)
    strataLabel:SetText("Layer (above or below other windows)")
    local strataDrop = CreateFrame("DropdownButton", nil, content, "WowStyle1DropdownTemplate")
    strataDrop:SetWidth(200)
    strataDrop:SetPoint("TOPLEFT", strataLabel, "BOTTOMLEFT", 0, -4)
    strataDrop:SetupMenu(function(_, root)
        for _, st in ipairs(QPP.STRATAS) do
            root:CreateRadio(st[2], function() return QPP:BuffBarStrata() == st[1] end,
                function() QPP:SetBuffBarOption("strata", st[1]) end)
        end
    end)
    local hint = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", strataDrop, "BOTTOMLEFT", 0, -8)
    hint:SetWidth(250)
    hint:SetJustifyH("LEFT")
    hint:SetText("Without the title bar: /qrc unlock moves it, /qrc buffs hides it, /qrc buffs settings opens this page.")
    UI.Section(content, look, hint)

    -- right column: layout, text
    local layout = UI.Header(content, "Layout")
    layout:SetPoint("TOPLEFT", 16 + COL2, -84)
    local fitText
    local function Fit()
        if not fitText then return end
        local fits, total = QPP:BuffBarFit()
        fitText:SetText(fits < total and ("|cffffd100%d of your %d buff items fit: the rest are left off. Add rows or buttons per row.|r"):format(fits, total)
            or ("All %d buff items fit."):format(total))
    end
    local function Set(key)
        return function(v) QPP:SetBuffBarOption(key, v); Fit() end
    end
    local group = UI.Check(content, "Each category starts a new row (flasks, elixirs, food, ...)",
        function() return QPP:BuffBarOption("groupRows") end,
        function(on) QPP:SetBuffBarOption("groupRows", on); Fit() end, WRAP)
    group:SetPoint("TOPLEFT", layout, "BOTTOMLEFT", -4, -6)
    local perRow = UI.Slider(content, "Buttons per row", 1, 20, 1,
        function() return QPP:BuffBarOption("perRow") end, Set("perRow"))
    perRow:SetPoint("TOPLEFT", group, "BOTTOMLEFT", 4, -8)
    local rows = UI.Slider(content, "Rows", 0, 10, 1,
        function() return QPP:BuffBarOption("rows") end, Set("rows"),
        function(v) return v == 0 and "As many as needed" or tostring(v) end)
    rows:SetPoint("TOPLEFT", perRow, "BOTTOMLEFT", 0, -6)
    local spacing = UI.Slider(content, "Space between buttons", 0, 20, 1,
        function() return QPP:BuffBarOption("spacing") end, Set("spacing"))
    spacing:SetPoint("TOPLEFT", rows, "BOTTOMLEFT", 0, -6)
    local scale = UI.Slider(content, "Size", 50, 200, 1,
        function() return math.floor(QPP:BuffBarOption("scale") * 100 + 0.5) end,
        function(v) QPP:SetBuffBarOption("scale", v / 100) end,
        function(v) return v .. "%" end)
    scale:SetPoint("TOPLEFT", spacing, "BOTTOMLEFT", 0, -6)
    local alpha = UI.Slider(content, "Opacity", 10, 100, 1,
        function() return math.floor(QPP:BuffBarOption("alpha") * 100 + 0.5) end,
        function(v) QPP:SetBuffBarOption("alpha", v / 100) end,
        function(v) return v .. "%" end)
    alpha:SetPoint("TOPLEFT", scale, "BOTTOMLEFT", 0, -6)
    local zoom = UI.Slider(content, "Icon zoom", 0, 40, 1,
        function() return QPP:BuffBarOption("iconZoom") end, Set("iconZoom"),
        function(v) return v == 0 and "Normal" or (v .. "%") end)
    zoom:SetPoint("TOPLEFT", alpha, "BOTTOMLEFT", 0, -6)
    fitText = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    fitText:SetPoint("TOPLEFT", zoom, "BOTTOMLEFT", 0, -6)
    fitText:SetWidth(250)
    fitText:SetJustifyH("LEFT")
    UI.Section(content, layout, fitText)

    local textHead = UI.Header(content, "Text")
    textHead:SetPoint("TOPLEFT", fitText, "BOTTOMLEFT", 0, -40)
    local fontLabel = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    fontLabel:SetPoint("TOPLEFT", textHead, "BOTTOMLEFT", 0, -10)
    fontLabel:SetText("Font")
    local fontDrop = CreateFrame("DropdownButton", nil, content, "WowStyle1DropdownTemplate")
    fontDrop:SetWidth(250)
    fontDrop:SetPoint("TOPLEFT", fontLabel, "BOTTOMLEFT", 0, -4)
    fontDrop:SetupMenu(function(_, root)
        if root.SetScrollMode then root:SetScrollMode(360) end
        for _, f in ipairs(QPP:BuffBarFonts()) do
            -- (no preview of each font in the list: the game's menus don't allow SetFont on
            -- their buttons, and trying it raised an error each time the list opened)
            root:CreateRadio(f.label,
                function() return QPP:BuffBarOption("font") == f.key end,
                function() QPP:SetBuffBarOption("font", f.key) end)
        end
    end)
    local outlineLabel = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    outlineLabel:SetPoint("TOPLEFT", fontDrop, "BOTTOMLEFT", 0, -10)
    outlineLabel:SetText("Outline")
    local outlineDrop = CreateFrame("DropdownButton", nil, content, "WowStyle1DropdownTemplate")
    outlineDrop:SetWidth(150)
    outlineDrop:SetPoint("TOPLEFT", outlineLabel, "BOTTOMLEFT", 0, -4)
    local OUTLINES = { { "", "None" }, { "OUTLINE", "Outline" }, { "THICKOUTLINE", "Thick outline" } }
    outlineDrop:SetupMenu(function(_, root)
        for _, o in ipairs(OUTLINES) do
            root:CreateRadio(o[2], function() return QPP:BuffBarOption("outline") == o[1] end,
                function() QPP:SetBuffBarOption("outline", o[1]) end)
        end
    end)
    local timerSize = UI.Slider(content, "Timer size", 8, 24, 1,
        function() return QPP:BuffBarOption("timerSize") end,
        function(v) QPP:SetBuffBarOption("timerSize", v) end)
    timerSize:SetPoint("TOPLEFT", outlineDrop, "BOTTOMLEFT", 0, -12)
    local countSize = UI.Slider(content, "Count size (how many you carry)", 8, 20, 1,
        function() return QPP:BuffBarOption("countSize") end,
        function(v) QPP:SetBuffBarOption("countSize", v) end)
    countSize:SetPoint("TOPLEFT", timerSize, "BOTTOMLEFT", 0, -6)
    UI.Section(content, textHead, countSize)

    function QPP:RefreshBuffBarSettings()
        if panel:IsVisible() then
            UI.RefreshAll()
            Fit()
            fontDrop:GenerateMenu()
            outlineDrop:GenerateMenu()
            strataDrop:GenerateMenu()
        end
    end

    panel:SetScript("OnShow", function()
        UI.RefreshAll()
        Fit()
        fontDrop:GenerateMenu()
        outlineDrop:GenerateMenu()
        strataDrop:GenerateMenu()
        QPP:SetBuffBarPreview(true)
    end)
    panel:SetScript("OnHide", function() QPP:SetBuffBarPreview(false) end)

    if QPP.consCategory and Settings.RegisterCanvasLayoutSubcategory then
        QPP.barCategory = Settings.RegisterCanvasLayoutSubcategory(QPP.consCategory, panel, panel.name)
    end
    QPP:SkinTree(panel)
end

function QPP:OpenBuffBarSettings()
    if InCombatLockdown() then self:Print("The settings panel can't open in combat."); return end
    local category = self.barCategory or self.consCategory
    if category and Settings and Settings.OpenToCategory then
        pcall(Settings.OpenToCategory, category:GetID())
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    local ok, err = pcall(BuildOptions)
    if not ok then QPP:Print("Consumables settings failed to load: " .. tostring(err)) end
    ok, err = pcall(BuildBarOptions)
    if not ok then QPP:Print("Buff bar settings failed to load: " .. tostring(err)) end
end)
