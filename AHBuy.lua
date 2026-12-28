-- Quinta's Raid Consumables
-- Buying your missing consumables straight from the consumables window, at the auction house.
--
-- Forever uses the modern auction house. Most consumables are "commodities", bought by
-- quantity at the cheapest prices:
--   1. you click Buy: the auction house quotes the exact total for what's missing   (click 1)
--   2. if that price is normal (under 1.5 x Auctionator's usual price) and the setting
--      is on, the pack pays it at once; otherwise you click Confirm                  (click 2)
-- A row's Buy goes straight to step 1. "Buy all missing" looks each item up first
-- (automatic) so it can show what's for sale before you click.
-- Some items are sold as separate stacks instead ("item" listings). Those are bought one
-- stack at a time: the pack picks the best stack, you click Buy, and it pays that stack's
-- buyout (one click per stack).
-- Blizzard requires a real click for every purchase, so an addon can't buy a whole list
-- in one go. "Buy all missing" walks through the list for you, one item at a time; each
-- item's own Buy button does the same for just that item.
--
-- The purchase calls (StartCommoditiesPurchase, ConfirmCommoditiesPurchase, PlaceBid) are made
-- FIRST in the click, before anything on screen changes: Forever refuses them if the window is
-- redrawn first (the clicked button greyed out), and also when they're wrapped in pcall. If the
-- game refuses one anyway, you're told and the same button simply takes the click again.
--
-- Everything you buy goes to your mailbox, so your bags don't change. The game says each
-- purchase in chat ("You won an auction for Major Healing Potion (x5)"): the pack reads that
-- line, counts what you won as Mail (Consumables.lua) and only then looks at what's still
-- missing, so it never offers the same item again. Wins from the normal auction house
-- window count too. While a purchase is on its way, nothing else can be bought; if no word
-- comes back at all, the pack stops and asks you to look again instead of guessing.
--
-- Searching follows what Auctionator learned the hard way: the game ignores a search for an
-- item it hasn't loaded yet (so we wait until it has), and the first answer can come back
-- empty (so we ask again). If the auction house doesn't answer at all, we ask again a few
-- times, then let you retry.

local addonName, QPP = ...

local buy = { state = "idle", queue = {}, index = 0, bought = 0, spent = 0 }
QPP.ahBuy = buy

local WARN_ABOVE = 1.5      -- warn when the price is 50% or more above Auctionator's usual price
local SEARCH_TIMEOUT = 4    -- seconds to wait for an answer before asking again
local MAX_TRIES = 3         -- searches per item before giving up (you can retry)
local MAX_KEY_WAITS = 20    -- x 0.3 s waiting for the game to load the item before searching anyway
local CHAT_WAIT = 2         -- seconds to wait for the chat line after the game says a purchase went through
local UNSURE_AFTER = 10     -- seconds without any word on a purchase before asking you to look again
local CREDIT_FOR = 30       -- seconds a purchase counted without its chat line waits for that line

local function Notify()
    if QPP.UpdateBuyBar then QPP:UpdateBuyBar() end
end

local function Current() return buy.queue[buy.index] end
function QPP:BuyingItemID() local item = Current(); return item and item.id end

function QPP:CanBuyHere()
    local open = self:IsAuctionHouseOpen() or (AuctionHouseFrame and AuctionHouseFrame:IsShown())
    return open and C_AuctionHouse ~= nil
        and C_AuctionHouse.StartCommoditiesPurchase ~= nil and C_AuctionHouse.SendSearchQuery ~= nil
end

local function ItemKey(id) return C_AuctionHouse.MakeItemKey(id) end

---------------------------------------------------------------------------
-- Searching
---------------------------------------------------------------------------
local Search, WatchQuote

local function GiveUp(text)
    buy.state, buy.message = "noanswer", text
    Notify()
end

Search = function()
    local item = Current()
    if not item then return end
    buy.state = "searching"
    buy.token = (buy.token or 0) + 1
    local token = buy.token
    Notify()
    local key = ItemKey(item.id)
    -- the game ignores searches for items it hasn't loaded: wait until it has
    if C_AuctionHouse.GetItemKeyInfo and not C_AuctionHouse.GetItemKeyInfo(key)
        and (item.keyWaits or 0) < MAX_KEY_WAITS then
        item.keyWaits = (item.keyWaits or 0) + 1
        C_Timer.After(0.3, function()
            if buy.token == token and buy.state == "searching" then Search() end
        end)
        return
    end
    if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady()
        and (item.throttleWaits or 0) < 5 then
        item.throttleWaits = (item.throttleWaits or 0) + 1
        buy.waitingThrottle = true   -- searched again when the auction house is ready
        C_Timer.After(2, function()   -- in case that signal never comes
            if buy.token == token and buy.state == "searching" and buy.waitingThrottle then
                buy.waitingThrottle = false
                Search()
            end
        end)
        return
    end
    buy.waitingThrottle = false
    item.tries = (item.tries or 0) + 1
    local sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
    local ok, err = pcall(C_AuctionHouse.SendSearchQuery, key, sorts, false)
    if not ok then
        GiveUp("Couldn't search: " .. tostring(err))
        return
    end
    -- no answer in time: ask again, a few times
    C_Timer.After(SEARCH_TIMEOUT, function()
        if buy.token ~= token or buy.state ~= "searching" then return end
        if (item.tries or 0) < MAX_TRIES then Search()
        else GiveUp("The auction house didn't answer.") end
    end)
end

-- Start (or restart) the current item: what's still missing, then search
local function Begin()
    local item = Current()
    if not item then
        buy.state = "done"
        Notify()
        return false
    end
    if item.mat then   -- a crafting mat (Buy mats): what's left of the amount worked out at the start
        item.need = item.left or 0
        QPP:Trace("mats: %s, %d to buy", QPP:ConsumableInfo(item.id) or item.id, item.need)
        if item.need <= 0 then return false end
        item.name = ("%s (for %s)"):format(QPP:ConsumableInfo(item.id), QPP:ConsumableInfo(item.forID))
    else
        local i = QPP:FindConsumable(item.id)
        item.need = i and QPP:ConsumableBuyNeed(QPP:GetConsumables()[i]) or 0
        QPP:Trace("buy list: %s, %d missing", QPP:ConsumableInfo(item.id) or item.id, item.need)
        if item.need <= 0 then return false end
        item.name = QPP:ConsumableInfo(item.id)
    end
    item.tries, item.keyWaits, item.throttleWaits, item.qty, item.auction, item.mode = 0, 0, 0, nil, nil, nil
    buy.quote = nil
    Search()
    return true
end

local function Next()
    repeat
        buy.index = buy.index + 1
    until Begin() or buy.state == "done"
end

-- After a purchase: the same item again if some are still missing, otherwise the next one
local function AfterPurchase()
    if not Begin() and buy.state ~= "done" then Next() end
end

---------------------------------------------------------------------------
-- A purchase on its way: wait for the word that it went through
---------------------------------------------------------------------------
-- credit[id]: bought and counted, but its chat line hasn't come yet (so that line isn't
-- counted a second time when it does)
local credit = {}

-- Purchase history (per character): every purchase through the addon, newest last, and a
-- grand total that keeps counting even when the oldest lines are dropped
local HISTORY_MAX = 10000   -- about 600 KB of saved settings when full
function QPP:RecordPurchase(id, qty, price)
    local c = self:ConsDB()
    c.purchases = c.purchases or {}
    table.insert(c.purchases, { t = time(), id = id, qty = qty, price = price })
    while #c.purchases > HISTORY_MAX do table.remove(c.purchases, 1) end
    c.spentTotal = (c.spentTotal or 0) + price
    c.spentCount = (c.spentCount or 0) + 1
    c.spentSince = c.spentSince or time()
    if self.RefreshPurchaseHistory then self:RefreshPurchaseHistory() end
end

function QPP:ClearPurchaseHistory()
    local c = self:ConsDB()
    c.purchases, c.spentTotal, c.spentCount, c.spentSince = nil, nil, nil, nil
    if self.RefreshPurchaseHistory then self:RefreshPurchaseHistory() end
end

local function Finish()
    if buy.state ~= "buying" and buy.state ~= "unsure" then return end
    local item = Current()
    -- the game said it went through but chat hasn't (yet): count it now
    local missing = buy.confirmed and math.max(0, (buy.expect or 0) - (buy.got or 0)) or 0
    if missing > 0 and item and QPP:AddWonToMail(item.id, missing) then
        local c = credit[item.id]
        local left = (c and c.untilT > GetTime()) and c.qty or 0
        credit[item.id] = { qty = left + missing, untilT = GetTime() + CREDIT_FOR }
    end
    local got = (buy.got or 0) + missing
    if item and item.mat then item.left = math.max(0, (item.left or 0) - got) end
    if item then
        QPP:Trace("purchase done: %s, %d from chat, %d counted without it", QPP:ConsumableInfo(item.id) or item.id,
            buy.got or 0, missing)
    end
    buy.bought = buy.bought + got
    if got > 0 then buy.spent = buy.spent + (buy.paid or 0) end
    if got > 0 and item and buy.paid and buy.paid > 0 then QPP:RecordPurchase(item.id, got, buy.paid) end
    buy.pending, buy.message = nil, nil
    buy.state = "searching"   -- shown as working while it looks at what's still missing
    Notify()
    C_Timer.After(0.3, AfterPurchase)
end

-- The click went through: wait for the word (the game's event, and the chat line)
local function BeginPurchase(qty, price)
    local cur = Current()
    QPP:Trace("paid: %s x%d for %s", cur and (QPP:ConsumableInfo(cur.id) or cur.id) or "?", qty or 0,
        price and GetCoinText and GetCoinText(price) or tostring(price))
    buy.state, buy.message = "buying", nil
    buy.expect, buy.got, buy.paid, buy.confirmed = qty or 0, 0, price, false
    buy.purchase = (buy.purchase or 0) + 1
    local p = buy.purchase
    Notify()
    C_Timer.After(UNSURE_AFTER, function()
        if buy.purchase ~= p or buy.state ~= "buying" then return end
        if (buy.got or 0) > 0 then return Finish() end
        -- no word at all: don't guess, and don't offer it again by itself
        QPP:Trace("no word on the purchase: asking you to look again")
        buy.state, buy.message = "unsure", nil
        Notify()
    end)
end

-- The game's event: it went through. Count it once the chat line is in (or soon anyway)
local function Confirmed()
    QPP:Trace("game: purchase went through (state %s)", buy.state)
    if buy.state ~= "buying" then return end
    buy.confirmed = true
    if (buy.got or 0) >= (buy.expect or 0) then return Finish() end
    local p = buy.purchase
    C_Timer.After(CHAT_WAIT, function()
        if buy.purchase == p and buy.state == "buying" then Finish() end
    end)
end

-- "You won an auction for %s": the game's line, turned into a pattern. Usually the item's
-- name with " (x5)" after it.
local wonPattern, wonKinds
local MAGIC = "[%^%$%(%)%%%.%[%]%*%+%-%?]"
local function WonPattern()
    if wonPattern then return wonPattern, wonKinds end
    local fmt = type(ERR_AUCTION_WON_S) == "string" and ERR_AUCTION_WON_S or "You won an auction for %s"
    local out, kinds, i = { "^" }, {}, 1
    while i <= #fmt do
        local whole, kind = fmt:match("^(%%%d*%$?([sd]))", i)
        if whole then
            out[#out + 1] = kind == "d" and "(%d+)" or "(.+)"
            kinds[#kinds + 1] = kind
            i = i + #whole
        elseif fmt:sub(i, i + 1) == "%%" then
            out[#out + 1] = "%%"
            i = i + 2
        else
            local ch = fmt:sub(i, i)
            out[#out + 1] = ch:match(MAGIC) and ("%" .. ch) or ch
            i = i + 1
        end
    end
    out[#out + 1] = "%s*$"
    wonPattern, wonKinds = table.concat(out), kinds
    return wonPattern, wonKinds
end

-- the list item a name belongs to (the one being bought first)
local function ListItemByName(name)
    name = strlower(strtrim(name))
    local first = Current()
    if first and strlower(QPP:ConsumableInfo(first.id) or "") == name then return first.id end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    for _, e in ipairs(QPP:GetConsumables()) do
        if strlower(QPP:ConsumableInfo(e.id) or "") == name then return e.id end
        local ok, gameName = pcall(getInfo, e.id)
        if ok and type(gameName) == "string" and strlower(gameName) == name then return e.id end
    end
end

-- item ID and how many, from a chat line; nil if it isn't an auction win
function QPP:ParseAuctionWon(msg)
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return nil end
    local pattern, kinds = WonPattern()
    local caps = { msg:match(pattern) }
    if #caps == 0 then return nil end
    local text, count
    for k, kind in ipairs(kinds) do
        if kind == "d" then count = count or tonumber(caps[k]) else text = text or caps[k] end
    end
    if not text then return nil end
    if not count then
        local rest, n = text:match("^(.-)%s*%([xX]%s*(%d+)%)$")
        if not rest then rest, n = text:match("^(.-)%s+[xX](%d+)$") end
        if rest then text, count = rest, tonumber(n) end
    end
    local id = tonumber(text:match("|Hitem:(%d+)"))
    if not id then
        local name = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1")
        name = name:gsub("^%[(.*)%]$", "%1")
        id = ListItemByName(name)
    end
    if not id then return nil end
    return id, count or 1
end

-- A win in chat: count it as Mail, and if it's the purchase we're waiting for, move on
local function OnAuctionWon(msg)
    local id, count = QPP:ParseAuctionWon(msg)
    if not id then return end
    QPP:Trace("chat: won %s x%d (state %s)", QPP:ConsumableInfo(id) or id, count, buy.state)
    local c = credit[id]
    if c and c.untilT > GetTime() and c.qty > 0 then   -- already counted (from the game's event)
        local used = math.min(c.qty, count)
        c.qty, count = c.qty - used, count - used
    end
    if count <= 0 then return end
    QPP:AddWonToMail(id, count)
    local item = Current()
    if not item or item.id ~= id then return end
    if buy.state == "buying" or buy.state == "unsure" then
        buy.got = (buy.got or 0) + count
        if buy.state == "unsure" or buy.got >= (buy.expect or 0) then Finish() end
    elseif buy.state == "ready" or buy.state == "searching" or buy.state == "quoting" or buy.state == "confirm"
        or buy.state == "noanswer" then
        -- bought some another way (the normal auction house window): what's missing changed
        if buy.state == "quoting" or buy.state == "confirm" then pcall(C_AuctionHouse.CancelCommoditiesPurchase) end
        buy.state = "searching"
        AfterPurchase()
    end
end

---------------------------------------------------------------------------
-- Starting, stopping, the clicks
---------------------------------------------------------------------------
-- Start buying: everything missing, or one item (onlyID)
local WAIT_TEXT = "Wait: the last purchase hasn't gone through yet."

function QPP:StartBuying(onlyID)
    if not self:CanBuyHere() then return false, "Open the auction house first." end
    if buy.state == "buying" then return false, WAIT_TEXT end
    if buy.state == "quoting" or buy.state == "confirm" then pcall(C_AuctionHouse.CancelCommoditiesPurchase) end
    buy.queue = {}
    for _, e in ipairs(self:GetConsumables()) do
        if not onlyID or e.id == onlyID then
            if self:ConsumableBuyNeed(e) > 0 then buy.queue[#buy.queue + 1] = { id = e.id } end
        end
    end
    if #buy.queue == 0 then return false, "Nothing to buy." end
    QPP:Trace("buy all missing: %d item(s)", #buy.queue)
    buy.index, buy.bought, buy.spent, buy.message = 0, 0, 0, nil
    buy.state = "searching"
    Next()
    return true
end

local function CancelQuote()
    if buy.state == "quoting" or buy.state == "confirm" then
        pcall(C_AuctionHouse.CancelCommoditiesPurchase)
    end
end

-- Buy mats: the reagents for crafting what's missing of one item (vials aside), one after
-- another like "Buy all missing"
function QPP:StartBuyingMats(id)
    if not self:CanBuyHere() then return false, "Open the auction house first." end
    if buy.state == "buying" then return false, WAIT_TEXT end
    local plan = self:MatsPlan(id)
    if not plan then return false, "That one can't be crafted." end
    if plan.missing <= 0 then return false, "Nothing missing, so no mats needed." end
    if plan.toBuy <= 0 then return false, "You have all the mats for it (vials aside)." end
    CancelQuote()
    buy.queue = {}
    for _, m in ipairs(plan.mats) do
        if m.buy > 0 then buy.queue[#buy.queue + 1] = { id = m.id, mat = true, left = m.buy, forID = id } end
    end
    self:Trace("buy mats for %s: %d reagent(s), %d craft(s)", self:ConsumableInfo(id) or id, #buy.queue, plan.crafts)
    buy.index, buy.bought, buy.spent, buy.message, buy.quote = 0, 0, 0, nil, nil
    buy.state = "searching"
    Next()
    return true
end

-- the item whose mats are being bought right now, if any
function QPP:BuyingMatsFor()
    local item = Current()
    if item and item.mat and buy.state ~= "idle" and buy.state ~= "done" then return item.forID end
end

function QPP:StopBuying()
    CancelQuote()
    buy.token = (buy.token or 0) + 1
    buy.state, buy.queue, buy.index, buy.message = "idle", {}, 0, nil
    Notify()
end

function QPP:SkipBuying()
    CancelQuote()
    buy.message = nil
    Next()
end

-- No price back in time: look the item up instead (shows what's for sale)
WatchQuote = function()
    local token = buy.token
    C_Timer.After(4, function()
        if buy.token ~= token or buy.state ~= "quoting" then return end
        pcall(C_AuctionHouse.CancelCommoditiesPurchase)
        buy.message = "No price came back; looking it up..."
        local item = Current()
        if item then item.tries, item.keyWaits, item.throttleWaits = 0, 0, 0 end
        Search()
    end)
end

-- Pay without the Confirm click? Only with the setting on, enough gold, and a price under
-- 1.5 x Auctionator's usual one (no Auctionator price: you confirm yourself)
local function AutoConfirmOK(unit, total)
    if buy.autoRefused or not QPP:ConsOption("autoConfirm") then return false end
    if not total or GetMoney() < total then return false end
    local ratio = QPP:BuyPriceRatio(unit)
    return ratio ~= nil and ratio < WARN_ABOVE
end

local function Refused()
    buy.message = "The game refused that click. Click again."
    Notify()
end

-- Click 1: commodities: ask for the exact price; separate stacks: buy the chosen stack
function QPP:BuyCurrent()
    local item = Current()
    if not item or buy.state ~= "ready" then return end
    if item.mode == "item" then
        local a = item.auction
        if not a then return end
        if GetMoney() < a.price then
            buy.message = "Not enough gold for this one."
            Notify()
            return
        end
        buy.blocked, buy.inCall = false, true
        C_AuctionHouse.PlaceBid(a.auctionID, a.price)        -- first, before anything is redrawn
        buy.inCall = false
        if buy.blocked then return Refused() end
        buy.pending = a
        BeginPurchase(a.quantity, a.price)
        return
    end
    if (item.qty or 0) <= 0 then return end
    buy.blocked, buy.inCall = false, true
    C_AuctionHouse.StartCommoditiesPurchase(item.id, item.qty)  -- first, before anything is redrawn
    buy.inCall = false
    if buy.blocked then return Refused() end
    buy.state, buy.message = "quoting", nil
    Notify()
    WatchQuote()
end

-- Click 2 (commodities): pay the exact price that was shown
function QPP:ConfirmCurrent()
    local item = Current()
    if not item or buy.state ~= "confirm" or not buy.quote then return end
    if GetMoney() < buy.quote.total then
        buy.message = "Not enough gold for this one."
        Notify()
        return
    end
    buy.blocked, buy.inCall = false, true
    C_AuctionHouse.ConfirmCommoditiesPurchase(item.id, item.qty)  -- first, before anything is redrawn
    buy.inCall = false
    if buy.blocked then return Refused() end
    BeginPurchase(item.qty, buy.quote.total)
end

-- A row's Buy: straight to the exact price for what's missing (no search first: one click less).
-- Items sold as separate stacks are looked up first, since each stack is its own purchase.
function QPP:QuickBuy(id)
    if not self:CanBuyHere() then return false, "Open the auction house first." end
    if buy.state == "buying" then return false, WAIT_TEXT end
    local i = self:FindConsumable(id)
    local need = i and self:ConsumableBuyNeed(self:GetConsumables()[i]) or 0
    self:Trace("row Buy: %s, %d missing", self:ConsumableInfo(id) or id, need)
    if need <= 0 then
        if i and self:ConsumableSoulbound(id) then return false, "That one is soulbound: it can't be bought." end
        return false, "Nothing to buy."
    end
    -- sold by quantity, or as separate stacks? The game tells for a copy in your bags
    -- (it needs the item's place, not its number); without one, quantity is tried first
    local stacks = false
    if C_AuctionHouse.GetItemCommodityStatus and ItemLocation and Enum.ItemCommodityStatus then
        local loc
        for bag = 0, NUM_BAG_SLOTS or 4 do
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID == id then loc = ItemLocation:CreateFromBagAndSlot(bag, slot); break end
            end
            if loc then break end
        end
        if loc then
            local ok, status = pcall(C_AuctionHouse.GetItemCommodityStatus, loc)
            stacks = ok and status == Enum.ItemCommodityStatus.Item
        end
    end
    local item = { id = id, need = need, name = self:ConsumableInfo(id), tries = 0, keyWaits = 0, throttleWaits = 0 }
    buy.token = (buy.token or 0) + 1
    if stacks then
        CancelQuote()
        buy.queue, buy.index, buy.bought, buy.spent, buy.message, buy.quote = { item }, 1, 0, 0, nil, nil
        Search()
        return true
    end
    item.mode, item.qty = "commodity", need
    buy.blocked, buy.inCall = false, true
    C_AuctionHouse.StartCommoditiesPurchase(id, need)   -- first, before anything is redrawn
    buy.inCall = false
    buy.queue, buy.index, buy.bought, buy.spent, buy.quote = { item }, 1, 0, 0, nil
    if buy.blocked then
        buy.state = "ready"
        Refused()
        return true
    end
    buy.state, buy.message = "quoting", nil
    Notify()
    WatchQuote()
    return true
end

-- Whatever the next click is for the current item (called straight from a button click:
-- buying needs the click itself)
function QPP:BuyStep()
    local s = buy.state
    if s == "ready" then self:BuyCurrent()
    elseif s == "confirm" then self:ConfirmCurrent()
    elseif s == "noanswer" then
        local item = Current()
        if item then item.tries, item.keyWaits, item.throttleWaits, buy.message = 0, 0, 0, nil; Search() end
    elseif s == "unsure" then
        -- you looked: what's still missing now (counting your mail), then search again
        buy.message = nil
        AfterPurchase()
    end
end

-- How far the price is above Auctionator's usual price (1.0 = the same), or nil
function QPP:BuyPriceRatio(unitPrice)
    local item = Current()
    if not item or not unitPrice then return nil end
    local usual = self:ConsumablePrice(item.id)
    if not usual or usual <= 0 then return nil end
    return unitPrice / usual
end

function QPP:BuyWarnRatio() return WARN_ABOVE end

---------------------------------------------------------------------------
-- Search results
---------------------------------------------------------------------------
-- an empty first answer is often wrong: ask again (while tries are left)
local function Retry(item)
    if (item.tries or 0) < MAX_TRIES then Search(); return true end
    return false
end

local function OnCommodityResults(itemID)
    local item = Current()
    if buy.state ~= "searching" or not item or itemID ~= item.id then return end
    local has = C_AuctionHouse.HasSearchResults and C_AuctionHouse.HasSearchResults(ItemKey(itemID))
    local full = C_AuctionHouse.HasFullCommoditySearchResults and C_AuctionHouse.HasFullCommoditySearchResults(itemID)
    local available = C_AuctionHouse.GetCommoditySearchResultsQuantity(itemID) or 0
    if (has == false or (full == false and available == 0)) and Retry(item) then return end

    item.mode = "commodity"
    local want = math.min(item.need, available)
    -- estimate the cost of the cheapest "want" units from the listings
    local cost, got, minUnit, maxUnit = 0, 0, nil, nil
    local n = C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0
    for i = 1, n do
        if got >= want then break end
        local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
        if r and r.unitPrice and r.quantity then
            local take = math.min(r.quantity, want - got)
            cost, got = cost + take * r.unitPrice, got + take
            minUnit = minUnit or r.unitPrice
            maxUnit = r.unitPrice
        end
    end
    item.qty, item.available, item.estimate, item.minUnit, item.maxUnit = want, available, cost, minUnit, maxUnit
    buy.state = "ready"
    if available == 0 then buy.message = "None for sale right now." end
    Notify()
end

-- Separate stacks: every stack is its own purchase (one click each), so among the stacks no
-- bigger than what's missing, the biggest one priced within 10% of the cheapest per item
-- (fewer clicks for a few copper more). But a bigger stack is taken instead when it covers all
-- that's missing for less per missing item (one oil for 3g loses to five for 2g); if every
-- stack is bigger, the cheapest stack overall
local STACK_TOLERANCE = 1.10
local function OnItemResults(itemKey)
    local item = Current()
    if buy.state ~= "searching" or not item or type(itemKey) ~= "table" or itemKey.itemID ~= item.id then return end
    local n = C_AuctionHouse.GetNumItemSearchResults and C_AuctionHouse.GetNumItemSearchResults(itemKey) or 0
    if n == 0 and Retry(item) then return end

    item.mode = "item"
    local fits, cheapest, cheapestPer = {}, nil, nil
    local available = 0
    for i = 1, n do
        local r = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        if r and r.auctionID and r.buyoutAmount and r.buyoutAmount > 0 and (r.quantity or 0) > 0
            and not r.containsOwnerItem then
            available = available + r.quantity
            local per = r.buyoutAmount / r.quantity
            if r.quantity <= item.need then
                fits[#fits + 1] = r
                if not cheapestPer or per < cheapestPer then cheapestPer = per end
            end
            if not cheapest or r.buyoutAmount < cheapest.buyoutAmount then cheapest = r end
        end
    end
    local best
    for _, r in ipairs(fits) do
        local per = r.buyoutAmount / r.quantity
        if per <= cheapestPer * STACK_TOLERANCE then
            if not best or r.quantity > best.quantity
                or (r.quantity == best.quantity and per < best.buyoutAmount / best.quantity) then
                best = r
            end
        end
    end
    -- the cheapest stack that covers everything that's missing, by its whole price
    local covers
    for i = 1, n do
        local r = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        if r and r.auctionID and r.buyoutAmount and r.buyoutAmount > 0 and (r.quantity or 0) >= item.need
            and not r.containsOwnerItem then
            if not covers or r.buyoutAmount < covers.buyoutAmount then covers = r end
        end
    end
    local pick = best or cheapest
    if best and covers and covers ~= best
        and covers.buyoutAmount / item.need < best.buyoutAmount / best.quantity then
        pick = covers
    end
    if pick and QPP.Trace then
        QPP:Trace("stacks for %s (%d missing): %d listed; took %d for %s%s", (QPP:ConsumableInfo(item.id)) or tostring(item.id),
            item.need, n, pick.quantity, GetCoinText and GetCoinText(pick.buyoutAmount) or tostring(pick.buyoutAmount),
            covers and covers ~= pick and (", cheapest covering stack " .. covers.quantity .. " for " .. (GetCoinText and GetCoinText(covers.buyoutAmount) or tostring(covers.buyoutAmount))) or "")
    end
    item.available = available
    if pick then
        item.auction = { auctionID = pick.auctionID, quantity = pick.quantity, price = pick.buyoutAmount }
        item.qty = pick.quantity
        item.estimate, item.minUnit, item.maxUnit = pick.buyoutAmount, pick.buyoutAmount / pick.quantity, nil
    else
        item.auction, item.qty = nil, 0
        buy.message = "None for sale with a buyout right now."
    end
    buy.state = "ready"
    Notify()
end

---------------------------------------------------------------------------
-- Auction house events
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
for _, ev in ipairs({ "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "COMMODITY_SEARCH_RESULTS_UPDATED",
                      "ITEM_SEARCH_RESULTS_UPDATED", "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE",
                      "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
                      "AUCTION_HOUSE_SHOW_ERROR", "ITEM_KEY_ITEM_INFO_RECEIVED", "AUCTION_HOUSE_CLOSED",
                      "ADDON_ACTION_BLOCKED", "CHAT_MSG_SYSTEM" }) do
    pcall(events.RegisterEvent, events, ev)
end
local TRACED = { COMMODITY_PURCHASE_SUCCEEDED = true, COMMODITY_PURCHASE_FAILED = true,
    AUCTION_HOUSE_PURCHASE_COMPLETED = true, AUCTION_HOUSE_SHOW_ERROR = true, ADDON_ACTION_BLOCKED = true }
events:SetScript("OnEvent", function(_, event, a, b)
    local item = Current()
    if TRACED[event] and (event ~= "ADDON_ACTION_BLOCKED" or a == addonName) then
        QPP:Trace("event %s (state %s)", event, buy.state)
    end
    if event == "CHAT_MSG_SYSTEM" then
        OnAuctionWon(a)
    elseif event == "ADDON_ACTION_BLOCKED" then
        -- one of our purchase calls was refused: stay on the same step so the button takes the click
        -- again (comes during the call itself, or just after it)
        if a == addonName and buy.state ~= "idle" then
            buy.blocked = true
            if buy.inCall then return end   -- the click that made the call handles it
            if buy.state == "quoting" then buy.state = "ready"
            elseif buy.state == "buying" then
                buy.state = (item and item.mode == "item") and "ready" or "confirm"
                buy.pending = nil
            else return end
            Refused()
        end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if buy.state ~= "idle" then QPP:StopBuying() end
    elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        if buy.waitingThrottle and buy.state == "searching" then Search() end
    elseif event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
        if buy.state == "searching" and item and a == item.id then Search() end
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        OnCommodityResults(a)
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        if buy.state == "buying" and item and item.mode == "item" and type(a) == "table" and a.itemID == item.id then
            -- the listing changed after our bid: the stack is ours (or gone); look again
            return
        end
        OnItemResults(a)
    elseif event == "COMMODITY_PRICE_UPDATED" then
        if buy.state == "quoting" and item then
            buy.quote = { unit = a, total = b }
            if AutoConfirmOK(a, b) then
                -- a normal price: pay it now (if the game wants a click for this, Confirm takes it)
                buy.blocked, buy.inCall = false, true
                C_AuctionHouse.ConfirmCommoditiesPurchase(item.id, item.qty)
                buy.inCall = false
                if not buy.blocked then
                    BeginPurchase(item.qty, b)
                    return
                end
                buy.autoRefused = true   -- the game wants the click: don't try again this session
                buy.message = "Click Confirm to pay (the game wants that click)."
            end
            buy.state = "confirm"
            Notify()
        end
    elseif event == "COMMODITY_PRICE_UNAVAILABLE" then
        if buy.state == "quoting" then
            pcall(C_AuctionHouse.CancelCommoditiesPurchase)
            buy.message = "That amount isn't available any more. Looking again..."
            if item then item.tries = 0 end
            Search()
        end
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        if buy.state == "buying" and item and item.mode ~= "item" then Confirmed() end
    elseif event == "COMMODITY_PURCHASE_FAILED" then
        if buy.state == "buying" then
            if (buy.got or 0) > 0 then return Finish() end   -- chat says some came through
            buy.state = "searching"
            buy.message = "The purchase failed (someone may have bought them first). Looking again..."
            AfterPurchase()   -- what's missing now, then search again
        end
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        if buy.state == "buying" and buy.pending and (a == nil or a == buy.pending.auctionID) then Confirmed() end
    elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
        if buy.state == "buying" or buy.state == "quoting" then
            if buy.state == "buying" and (buy.got or 0) > 0 then return Finish() end
            buy.pending = nil
            buy.state = "searching"
            buy.message = "The auction house refused that one. Looking again..."
            AfterPurchase()   -- what's missing now, then search again
        end
    end
end)
