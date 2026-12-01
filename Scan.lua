--[[
Scanning the auction house for the prices a page uses: from the writs page each writ and
what it asks for, from the crates page each crate and what fills it (/pwc scan: both).
The lowest price listed for each item is kept in the saved settings (ns.ScannedPrices),
with the time, and Core.lua weighs it against Auctionator's own price by which is newer
(TradeSkillMaster's filling in where both have none or an old one).

Two auction houses, two ways to ask:

  - the modern one (C_AuctionHouse, which WoW Forever has): a browse search, whose
    results carry each item's lowest price (minPrice) already, one row per item. A search
    finds every item with the text in its name, so one word can price several items at
    once: "Leather" finds Light, Medium, Heavy, Thick and Rugged Leather. Each search
    takes the word of the next item's name that starts a word in the most other items
    still to scan; an item no word shares with another is searched by its whole name.
    Items a shared search lists none of are not listed: priced 0. When a word finds too
    much to read through, what it didn't reach is searched by name instead, and the word
    isn't shared again this session;
  - the old one (QueryAuctionItems), for clients that still have it: one exact-name
    search per item, sorted by price per item, reading buyouts page by page. Its results
    are one row per auction, so sharing a word would only mean more pages.

The modern auction house also sends every auction at once (C_AuctionHouse.ReplicateItems),
once every 15 minutes. When it allows that, a scan asks for the download instead of
searching: one answer prices every writ, crate and material, both lists at once, and
counts how many of each are listed at or near the lowest price (ns.RecordListed; the
Available column). Whoever asks for it, the scan, Auctionator's or TSM's full scan, the
download is read when it comes. Should it carry no materials (the auction house may leave
stackable goods out), the scan searches what it didn't price. Should no download come,
the scan searches as below.

Between downloads a scan searches item by item, and so does every scan with "Item by
item" chosen under Options (AH scans). A quick scan (the box beside the button) searches
only the cheapest writs and each crate with its cheapest materials. With "Count what's
available" ticked there, a search scan then counts the listings of the cheapest writs and
crates (as many as chosen there) and of their material: a search per item, its listings
cheapest first. Without it, the Available column keeps the last download's counts (and
those buying updates).

The auction house has to be open. Closing it stops the scan; what was found so far stays.
]]

local _, ns = ...
if not CreateFrame then return end

local PAGE_SIZE = 50  -- results the old auction house sends per page
local MAX_PAGES = 3   -- pages (or batches of browse results) read per item at most
local GROUP_PAGES = 5 -- batches of browse results read at most for a word several items share
local MIN_WORD = 4    -- letters a shared search word has at least
local SETTLE = 0.3    -- old auction house: seconds to wait after the last list update
local TIMEOUT = 8     -- seconds to wait for an answer before moving on
local NAME_WAIT = 3   -- seconds to wait for the game to load an item's name
-- How far above its lowest price a material's listing may be and still count as at that
-- price, for the Available column (the buy window's warning goes by the same).
local NEAR = 1.1

local AH = C_AuctionHouse
local MODERN = AH ~= nil and AH.SendBrowseQuery ~= nil and AH.GetBrowseResults ~= nil
  and not (IsUsingLegacyAuctionClient and IsUsingLegacyAuctionClient())
local LEGACY = not MODERN and QueryAuctionItems ~= nil and GetNumAuctionItems ~= nil
  and GetAuctionItemInfo ~= nil

-- The full download: every auction in one answer.
local DOWNLOAD = MODERN and AH.ReplicateItems ~= nil and AH.GetNumReplicateItems ~= nil
  and AH.GetReplicateItemInfo ~= nil
local DOWNLOAD_EVERY = 15 * 60 -- seconds the auction house wants between downloads
local DOWNLOAD_WAIT = 30       -- seconds to wait for a download before searching instead
local READ_BATCH = 2000        -- auctions of a download read per frame
-- A quick scan: the writs it searches (the cheapest per rep), and the materials per crate
-- (the cheapest).
local QUICK_WRITS = 30
local QUICK_MATERIALS = 2

local ahOpen = false
local scan = nil      -- the scan running, or nil
local last = nil      -- { found, total, stopped } of the last scan, for the bar's text
local listeners = {}
-- The auction house's own key for each item a scan (or a purchase's search) found, with
-- when: { key, at } (GetTime()).
local itemKeys = {}
-- When (GetTime()) a scan, or a purchase's search, last noted each item's price.
local priced = {}
-- Words (lower case) a shared search ran out of batches on this session: too broad to share.
local tooBroad = {}

--- The auction house's key for an item, as the last search saw it; nil if unseen, or if
--- seen more than maxAge seconds ago (when given).
function ns.ItemKey(id, maxAge)
  local seen = itemKeys[id]
  if not seen then return nil end
  if maxAge and GetTime and GetTime() - seen.at > maxAge then return nil end
  return seen.key
end

local function noteKey(id, key)
  if key then itemKeys[id] = { key = key, at = GetTime and GetTime() or 0 } end
end

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

--- An item's name as the game has it, else as the data does; nil if neither has one yet.
local function nameOf(item)
  return (GetItemInfo and GetItemInfo(item.id)) or item.name
end

--- Whether a word in `name` starts with `text` (both lower case): what a search for `text`
--- finds however the auction house matches inside words.
local function startsWord(name, text)
  local at = 1
  while true do
    local s = name:find(text, at, true)
    if not s then return false end
    if s == 1 or not name:sub(s - 1, s - 1):match("[%a']") then return true end
    at = s + 1
  end
end

--- Call fn whenever the scan's progress changes.
function ns.OnScan(fn)
  listeners[#listeners + 1] = fn
end

local function notify()
  for _, fn in ipairs(listeners) do fn() end
end

function ns.AuctionHouseOpen()
  return ahOpen
end

--- Whether this client has an auction house search the scan knows how to use.
function ns.CanScan()
  return MODERN or LEGACY
end

--- A list ordered cheapest first by `cost(x)` = { value, partial } as last seen: whole
--- prices, then those missing a part, then none; ties as they were.
local function byCost(list, cost)
  local keyed = {}
  for i, x in ipairs(list) do
    local c = cost(x)
    keyed[i] = { x = x, i = i, value = c.value or 0, rank = c.value and (c.partial and 2 or 1) or 3 }
  end
  table.sort(keyed, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.value ~= b.value then return a.value < b.value end
    return a.i < b.i
  end)
  local out = {}
  for i, k in ipairs(keyed) do out[i] = k.x end
  return out
end

--- The items a scope prices, once each, with the name the data has for it: "writs" the
--- player's writs and what they ask for, "crates" the crates and what fills them, nil both.
--- With `cheapest`, the writs and crates go cheapest first by the prices known now (per
--- rep, per favor), a crate's materials too, so a scan reaches the ones worth buying first.
--- With `quick` (and cheapest) only the QUICK_WRITS cheapest writs, and each crate's
--- QUICK_MATERIALS cheapest materials.
local function scopeItems(scope, cheapest, quick)
  local list, seen = {}, {}
  local function add(id, name)
    if id and not seen[id] then
      seen[id] = true
      list[#list + 1] = { id = id, name = name }
    end
  end
  local writs, crates = ns.writs, ns.crates
  if cheapest then
    writs = byCost(writs, function(writ)
      local cost = ns.WritCost(writ)
      return { value = cost.perRep, partial = cost.partial }
    end)
    crates = byCost(crates, function(crate)
      local cost = ns.CrateCost(crate)
      return { value = cost.perFavor or cost.net, partial = cost.partial }
    end)
  end
  if scope ~= "crates" then
    local n = 0
    for _, writ in ipairs(writs) do
      if ns.ForPlayer(writ) and not (quick and n >= QUICK_WRITS) then
        n = n + 1
        add(writ.writItem)
        add(writ.item, writ.name)
      end
    end
  end
  if scope ~= "writs" then
    for _, crate in ipairs(crates) do
      add(crate.item)
      local bundles = crate.bundles
      if cheapest then
        local cost = ns.CrateCost(crate)
        bundles = byCost(bundles, function(bundle) return { value = cost.bundles[bundle].material } end)
      end
      for i, bundle in ipairs(bundles) do
        if not (quick and i > QUICK_MATERIALS) then add(bundle.item, bundle.name) end
      end
    end
  end
  return list
end

--- The materials the addon prices, as a set: what writs ask for and what fills crates.
local function materialSet()
  local set = {}
  for _, writ in ipairs(ns.writs) do
    if writ.item then set[writ.item] = true end
  end
  for _, crate in ipairs(ns.crates) do
    for _, bundle in ipairs(crate.bundles) do set[bundle.item] = true end
  end
  return set
end

--- The items to scan for a scope, cheapest first (with `quick`, a quick scan's), with the
--- game asked to load each one's name.
local function itemsToScan(scope, quick)
  local list = scopeItems(scope, true, quick)
  if C_Item and C_Item.RequestLoadItemDataByID then
    for _, item in ipairs(list) do pcall(C_Item.RequestLoadItemDataByID, item.id) end
  end
  return list
end

--- Whether the scan running has yet to settle an item: it is on its list and not done.
function ns.ScanPending(id)
  return scan ~= nil and scan.pos[id] ~= nil and not scan.settled[id]
end

--- When (GetTime()) a scan or a purchase's search last noted an item's price; nil if not
--- this session.
function ns.PricedAt(id)
  return priced[id]
end

--- { running, scope, done, total, item (name being searched), found, last, plain (the
--- bar shows the item text alone, without "done / total") } for the bar.
local reading  -- the download being read (below)

function ns.ScanProgress()
  if not scan then return { running = false, last = last } end
  if scan.state == "download" then
    -- The bar fills toward the wait's end, the seconds counting up, so it shows it's going.
    local waited = math.floor(scan.waited)
    return {
      running = true, scope = scan.scope, done = math.min(scan.waited, DOWNLOAD_WAIT), total = DOWNLOAD_WAIT, found = 0,
      plain = true,
      item = ("Downloading the whole AH: %d s (searches instead after %d s)"):format(waited, DOWNLOAD_WAIT),
    }
  elseif scan.state == "read" and reading then
    return {
      running = true, scope = scan.scope, done = reading.index, total = math.max(1, reading.count), found = 0,
      item = ("Reading %d auctions"):format(reading.count),
    }
  end
  local counting = scan.counting
  if counting then
    local id = counting.ids[counting.index]
    return {
      running = true, scope = scan.scope, done = counting.index - 1, total = #counting.ids,
      found = scan.found, item = "Counting " .. (id and nameOf({ id = id }) or ""),
    }
  end
  local query, item = scan.query, scan.items[scan.index]
  local text
  if query and #query.ids > 1 then
    text = ('"%s": %d items'):format(query.text, #query.ids)
  elseif query then
    text = query.text
  else
    text = item and nameOf(item)
  end
  return {
    running = true, scope = scan.scope, done = scan.done, total = #scan.items, found = scan.found,
    item = text,
  }
end

-- The count of the materials' listings, after the prices (below).
local startCount, countNext

local function finish(stopped)
  if not scan then return end
  -- A quick scan leaves most prices as they were: not a scan of the whole list.
  local times = not stopped and scan.mode ~= "quick" and ns.ScanTimes()
  if times then
    local now = time and time() or os.time()
    if scan.scope ~= "crates" then times.writs = now end
    if scan.scope ~= "writs" then times.crates = now end
  end
  last = { found = scan.found, total = #scan.items, done = scan.done, stopped = stopped }
  local counted = scan.counting and (scan.counting.index - 1) or 0
  local downloaded = scan.auctions and ("%d auctions downloaded: "):format(scan.auctions) or ""
  print(("%s: %s %s. %s%d of %d listed, %d searches%s."):format(ns.TITLE,
    scan.mode == "quick" and "quick scan" or "scan", stopped and "stopped" or "done", downloaded,
    scan.found, scan.done, scan.searches, counted > 0 and (", %d items counted"):format(counted) or ""))
  scan = nil
  notify()
  ns.Changed()
end

--- Done with an item; with keep, note what the scan found for it first (0 when nothing
--- was listed). Without it the item keeps whatever price it had.
local function settle(id, keep)
  if scan.settled[id] then return end
  scan.settled[id] = true
  scan.done = scan.done + 1
  local prices = ns.ScannedPrices()
  if keep and prices then
    local best = scan.best[id]
    prices[id] = { best or 0, time and time() or os.time() }
    priced[id] = GetTime and GetTime() or 0
    if best then scan.found = scan.found + 1 end
    -- How many are listed, at any price (none when it has no price), and near the lowest
    -- when counted (else the count before stays).
    if ns.RecordListed then
      ns.RecordListed(id, best and scan.total[id] or 0, (not best) and 0 or scan.low[id])
    end
  end
end

--- On to the next search, from the first item not yet settled; or the end.
local function nextSearch()
  scan.query, scan.page, scan.state, scan.waited = nil, 0, "send", 0
  while scan.items[scan.index] and scan.settled[scan.items[scan.index].id] do
    scan.index = scan.index + 1
  end
  if scan.index > #scan.items then
    if scan.count and not scan.counting then return startCount() end
    return finish(false)
  end
  notify()
end

--- Settle every item the search running is for, and move on.
local function advance(keep)
  for _, id in ipairs(scan.query and scan.query.ids or {}) do settle(id, keep) end
  nextSearch()
end

--- Read on (the next page or batch), or settle the search's items once each has a price,
--- the results ran out, or enough was read.
local function readOn(complete)
  local query, missing = scan.query, {}
  for _, id in ipairs(query.ids) do
    if not scan.best[id] then missing[#missing + 1] = id end
  end
  if #missing == 0 or complete then return advance(true) end
  if scan.page + 1 < query.pages then
    scan.page, scan.state, scan.waited = scan.page + 1, "send", 0
    return
  end
  if #query.ids == 1 then return advance(true) end
  -- The word finds too much: keep what turned up, search the rest by name.
  tooBroad[query.text:lower()] = true
  for _, id in ipairs(missing) do scan.solo[id] = true end
  for _, id in ipairs(query.ids) do
    if scan.best[id] then settle(id, true) end
  end
  nextSearch()
end

--- The items whose listings the scan counts, cheapest first by the prices just found:
--- the writs (per rep) and crates (per favor) with their material (a crate's cheapest),
--- as many of each as Options says (scanCountMax; 0 all), those whose both parts are
--- listed; once each. A writ or crate the browse found one of needs no search: what is
--- listed is what is near its lowest price.
local function itemsToCount()
  local ids, seen = {}, {}
  local prices = ns.ScannedPrices() or {}
  local limit = tonumber(ns.db.scanCountMax) or 25
  if limit <= 0 then limit = math.huge end
  local function listed(id)
    local price = id and prices[id]
    return price ~= nil and (price[1] or 0) > 0
  end
  local function add(id, lead)
    local price = prices[id]
    if not id or seen[id] or not (price and (price[1] or 0) > 0) then return end
    seen[id] = true
    local listed = scan.total[id]
    if lead and listed and listed <= 1 then
      if ns.RecordListed then ns.RecordListed(id, listed, listed) end
      return
    end
    ids[#ids + 1] = id
  end
  if scan.scope ~= "crates" then
    local n = 0
    local writs = byCost(ns.writs, function(writ)
      local cost = ns.WritCost(writ)
      return { value = cost.perRep, partial = cost.partial }
    end)
    for _, writ in ipairs(writs) do
      if n >= limit then break end
      if ns.ForPlayer(writ) and listed(writ.writItem) and listed(writ.item) then
        n = n + 1
        add(writ.writItem, true)
        add(writ.item)
      end
    end
  end
  if scan.scope ~= "writs" then
    local n = 0
    local crates = byCost(ns.crates, function(crate)
      local cost = ns.CrateCost(crate)
      return { value = cost.perFavor or cost.net, partial = cost.partial }
    end)
    for _, crate in ipairs(crates) do
      if n >= limit then break end
      local cheapest = ns.CrateCost(crate).cheapest
      if cheapest and listed(crate.item) and listed(cheapest.item) then
        n = n + 1
        add(crate.item, true)
        add(cheapest.item)
      end
    end
  end
  return ids
end

--- After the prices: count the listings of the writs, crates and materials, one search each.
function startCount()
  scan.counting = { ids = itemsToCount(), index = 1 }
  scan.query, scan.state, scan.waited = nil, "count", 0
  if #scan.counting.ids == 0 then return finish(false) end
  notify()
end

local function sorts()
  if Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price then
    return { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
  end
  return {}
end

--- On to the next item to count; the end when none is left.
function countNext()
  scan.counting.index = scan.counting.index + 1
  scan.state, scan.waited = "count", 0
  if scan.counting.index > #scan.counting.ids then return finish(false) end
  notify()
end

--- Send the search for the item being counted, once the auction house is ready.
local function countSend()
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then
    if scan.waited > TIMEOUT then countNext() end
    return
  end
  local id = scan.counting.ids[scan.counting.index]
  scan.counting.key = ns.ItemKey(id) or AH.MakeItemKey(id)
  scan.state, scan.waited = "countwait", 0
  AH.SendSearchQuery(scan.counting.key, sorts(), true)
end

--- The item's listings, { each, quantity }: keep how many are listed, and how many
--- at or near the lowest price.
local function countRead(list)
  local id = scan.counting.ids[scan.counting.index]
  table.sort(list, function(a, b) return a.each < b.each end)
  local total, low = 0, 0
  for _, l in ipairs(list) do
    total = total + l.quantity
    if l.each <= list[1].each * NEAR then low = low + l.quantity end
  end
  if ns.RecordListed then ns.RecordListed(id, total, low) end
  countNext()
end

--- A commodity's listings, or an item's, as countRead takes them; nil while there are none.
local function commodityRows(id)
  local list = {}
  for i = 1, (AH.GetNumCommoditySearchResults and AH.GetNumCommoditySearchResults(id)) or 0 do
    local r = AH.GetCommoditySearchResultInfo(id, i)
    if r and r.unitPrice then list[#list + 1] = { each = r.unitPrice, quantity = r.quantity or 0 } end
  end
  return #list > 0 and list or nil
end
local function itemRows(key)
  local list = {}
  for i = 1, (key and AH.GetNumItemSearchResults and AH.GetNumItemSearchResults(key)) or 0 do
    local r = AH.GetItemSearchResultInfo(key, i)
    if r and (r.buyoutAmount or 0) > 0 then
      list[#list + 1] = { each = r.buyoutAmount, quantity = math.max(1, r.quantity or 1) }
    end
  end
  return #list > 0 and list or nil
end

local function keep(id, price)
  if type(price) == "number" and price > 0 and (not scan.best[id] or price < scan.best[id]) then
    scan.best[id] = price
  end
end

--- The next search: { text, ids, want (set of ids), pages }. For the first item not yet
--- settled; with the modern auction house, by the word of its name that starts a word in
--- the most other items still to scan (the longest of equals), when one does. nil while
--- that item's name hasn't loaded.
local function nextQuery()
  local item = scan.items[scan.index]
  local name = nameOf(item)
  if not name then return nil end
  local query = { text = name, ids = { item.id }, pages = MAX_PAGES }
  if MODERN and not scan.solo[item.id] then
    local others = {}
    for i = scan.index + 1, #scan.items do
      local other = scan.items[i]
      local otherName = not scan.settled[other.id] and not scan.solo[other.id] and nameOf(other)
      if otherName then others[#others + 1] = { id = other.id, name = otherName:lower() } end
    end
    for word in name:gmatch("[%a']+") do
      local text = word:lower()
      if #text >= MIN_WORD and not tooBroad[text] then
        local ids = { item.id }
        for _, other in ipairs(others) do
          if startsWord(other.name, text) then ids[#ids + 1] = other.id end
        end
        if #ids > #query.ids or (#ids > 1 and #ids == #query.ids and #word > #query.text) then
          query = { text = word, ids = ids, pages = GROUP_PAGES }
        end
      end
    end
  end
  query.want = {}
  for _, id in ipairs(query.ids) do query.want[id] = true end
  return query
end

-- ---------------------------------------------------------------------------
-- The modern auction house
-- ---------------------------------------------------------------------------

local function modernSend(name)
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then return end
  scan.state, scan.waited = "wait", 0
  if scan.page == 0 then
    AH.SendBrowseQuery({ searchString = name, sorts = {}, filters = {}, itemClassFilters = {} })
  else
    AH.RequestMoreBrowseResults()
  end
end

--- Browse results: { itemKey = { itemID, ... }, minPrice, totalQuantity, ... }. minPrice
--- is the lowest price per item listed.
local function modernRead(results)
  local want = scan.query.want
  for _, result in ipairs(results or {}) do
    local key = result.itemKey
    local id = key and key.itemID
    if id and want[id] then
      keep(id, result.minPrice)
      noteKey(id, key)
      if type(result.totalQuantity) == "number" then scan.total[id] = result.totalQuantity end
    end
  end
  readOn(not AH.HasFullBrowseResults or AH.HasFullBrowseResults())
end

-- ---------------------------------------------------------------------------
-- The full download
-- ---------------------------------------------------------------------------

local function stamp()
  return time and time() or os.time()
end

--- Note that a download was asked for or came, for this character: the auction house
--- won't send another for DOWNLOAD_EVERY.
local function noteDownload()
  local db = ns.db
  if db and db.downloadAt and ns.Character then db.downloadAt[ns.Character()] = stamp() end
end

--- Seconds until the auction house sends the next full download: 0 when it would now; nil
--- when this client has none.
function ns.DownloadWait()
  if not DOWNLOAD then return nil end
  local db = ns.db
  local at = db and db.downloadAt and ns.Character and db.downloadAt[ns.Character()]
  if not at then return 0 end
  return math.max(0, at + DOWNLOAD_EVERY - stamp())
end

local reader = CreateFrame("Frame")
reader:Hide()
-- Whether a download was asked for and not yet read: by the scan, or by another addon
-- (Auctionator's or TSM's full scan), seen through a hook. The game sends the download's
-- event again and again for the same download (every few seconds while the AH is open):
-- only the first after a request is read.
local asked = false
if DOWNLOAD and hooksecurefunc then
  hooksecurefunc(AH, "ReplicateItems", function() asked = true end)
end

--- Note what a download found for each item the addon prices: its lowest price, how many
--- are listed, and how many at or near that price. When it carried materials, what it
--- doesn't list is noted as not listed; when it carried none, the auction house leaves
--- stackable goods out of it, and those keep what they had (a scan waiting on the
--- download searches them). A price or count noted after the download came (buying
--- searches again, and so does a scan) is newer than it, and stays.
local function applyDownload(done)
  local prices = ns.ScannedPrices()
  if not prices then return end
  local withMaterials = false
  for id in pairs(done.rows) do
    if done.materials[id] then
      withMaterials = true
      break
    end
  end
  local now, found, total = done.at, 0, 0
  local settled = {}
  for id in pairs(done.want) do
    total = total + 1
    local list = done.rows[id]
    local seen, listed = prices[id], ns.Listed and ns.Listed(id)
    if (seen and (seen[2] or 0) > now) or (listed and (listed.time or 0) > now) then
      -- Noted since the download: keep that.
      if seen and (seen[1] or 0) > 0 then found = found + 1 end
      settled[id] = (seen and (seen[1] or 0) > 0) and "listed" or "none"
    elseif list then
      local best = list[1].each
      for _, l in ipairs(list) do best = math.min(best, l.each) end
      local all, low = 0, 0
      for _, l in ipairs(list) do
        all = all + l.quantity
        if l.each <= best * NEAR then low = low + l.quantity end
      end
      prices[id] = { math.floor(best + 0.5), now }
      priced[id] = GetTime and GetTime() or 0
      if ns.RecordListed then ns.RecordListed(id, all, low) end
      found = found + 1
      settled[id] = "listed"
    elseif withMaterials then
      prices[id] = { 0, now }
      priced[id] = GetTime and GetTime() or 0
      if ns.RecordListed then ns.RecordListed(id, 0, 0) end
      settled[id] = "none"
    end
  end
  if scan and scan.state == "read" then
    -- The scan goes on with what the download left: searches, or its end.
    scan.auctions = done.count
    for id, how in pairs(settled) do
      if scan.pos[id] and not scan.settled[id] then
        scan.settled[id] = true
        scan.done = scan.done + 1
        if how == "listed" then scan.found = scan.found + 1 end
      end
    end
    scan.index = 1
    nextSearch()
  else
    print(("%s: read the AH download (%d auctions): %d of %d items listed."):format(ns.TITLE, done.count,
      found, total))
  end
  notify()
  ns.Changed()
end

--- Read the download that came, a batch a frame, for the items the addon prices.
local function startReading()
  if reading or not DOWNLOAD or not asked then return end
  asked = false
  noteDownload()
  local want = {}
  for _, item in ipairs(scopeItems(nil)) do want[item.id] = true end
  reading = {
    index = 0, count = AH.GetNumReplicateItems() or 0, want = want, materials = materialSet(), rows = {}, at = stamp(),
  }
  if scan and scan.state == "download" then scan.state = "read" end
  reader:Show()
  notify()
end

reader:SetScript("OnUpdate", function(self)
  if not reading then return self:Hide() end
  local stop = math.min(reading.count, reading.index + READ_BATCH)
  for i = reading.index, stop - 1 do
    -- name, texture, count, quality, usable, level, levelType, minBid, minIncrement,
    -- buyoutPrice (for the stack), bidAmount, highBidder, bidder, owner, ownerFullName,
    -- saleStatus, itemID, hasAllInfo
    local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, id = AH.GetReplicateItemInfo(i)
    if id and reading.want[id] and type(buyout) == "number" and buyout > 0 then
      count = math.max(1, tonumber(count) or 1)
      local rows = reading.rows[id] or {}
      rows[#rows + 1] = { each = buyout / count, quantity = count }
      reading.rows[id] = rows
    end
  end
  reading.index = stop
  if reading.index >= reading.count then
    local done = reading
    reading = nil
    self:Hide()
    applyDownload(done)
  else
    notify()
  end
end)

-- ---------------------------------------------------------------------------
-- The old auction house
-- ---------------------------------------------------------------------------

local function legacySend(name)
  if CanSendAuctionQuery and not CanSendAuctionQuery() then return end
  if SortAuctionClearSort then pcall(SortAuctionClearSort, "list") end
  if SortAuctionSetSort then pcall(SortAuctionSetSort, "list", "unitprice") end
  scan.state, scan.waited, scan.updated = "wait", 0, nil
  QueryAuctionItems(name, nil, nil, scan.page, nil, nil, false, true, nil)
end

local function legacyRead()
  local want = scan.query.want
  local count = GetNumAuctionItems("list") or 0
  for i = 1, count do
    local info = { GetAuctionItemInfo("list", i) }
    local stack, buyout, id = info[3], info[10], info[17]
    if id and want[id] and type(buyout) == "number" and (stack or 0) > 0 then
      keep(id, buyout / stack)
      scan.total[id] = (scan.total[id] or 0) + stack
    end
  end
  readOn(count < PAGE_SIZE)
end

--- Whether every result on the page has its seller filled in; the game sends those late.
local function ownersIn()
  for i = 1, GetNumAuctionItems("list") or 0 do
    if select(14, GetAuctionItemInfo("list", i)) == nil then return false end
  end
  return true
end

-- ---------------------------------------------------------------------------
-- Driving the scan
-- ---------------------------------------------------------------------------

local function send()
  if not scan.query then
    scan.query = nextQuery()
    if not scan.query then
      -- The game has not loaded this item yet: give it a moment, then skip it.
      if scan.waited > NAME_WAIT then
        settle(scan.items[scan.index].id, false)
        nextSearch()
      end
      return
    end
    scan.searches = scan.searches + 1
    notify()
  end
  if MODERN then modernSend(scan.query.text) else legacySend(scan.query.text) end
end

local begin  -- (below)

local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function(self, elapsed)
  if not scan then return self:Hide() end
  scan.waited = scan.waited + elapsed
  if scan.state == "download" then
    -- The bar's seconds tick on while the download is awaited.
    if math.floor(scan.waited * 2) ~= math.floor((scan.waited - elapsed) * 2) then notify() end
    if scan.waited >= DOWNLOAD_WAIT then
      print(ns.TITLE .. ": the AH sent no download; searching instead.")
      begin(scan.asked, false)
    end
  elseif scan.state == "send" then
    send()
  elseif scan.state == "count" then
    countSend()
  elseif scan.state == "countwait" then
    -- The answer, read straight from the auction house when its event doesn't come.
    local id = scan.counting.ids[scan.counting.index]
    local list = scan.waited > 1.5 and (commodityRows(id) or itemRows(scan.counting.key))
    if list then
      countRead(list)
    elseif scan.waited >= TIMEOUT then
      countNext()  -- no answer: leave its count as it was
    end
  elseif scan.state == "wait" then
    if LEGACY and scan.updated then
      scan.updated = scan.updated + elapsed
      if scan.updated >= SETTLE and (ownersIn() or scan.updated >= 2) then legacyRead() end
    elseif scan.waited >= TIMEOUT then
      advance(false)  -- no answer: leave this item's price as it was
    end
  end
end)

--- When a scan of a scope's items ("writs", "crates"; nil for both: the older) last ran
--- to its end; nil before the first. A scan of the other list doesn't count, though the
--- lists share materials. Before scans were timed per list: when the oldest price among
--- the scope's items was seen.
function ns.LastScanTime(scope)
  local times = ns.ScanTimes() or {}
  if scope then
    if times[scope] then return times[scope] end
  elseif times.writs and times.crates then
    return math.min(times.writs, times.crates)
  end
  local prices, oldest = ns.ScannedPrices() or {}, nil
  for _, item in ipairs(scopeItems(scope)) do
    local seen = prices[item.id]
    if seen and (not oldest or seen[2] < oldest) then oldest = seen[2] end
  end
  return oldest
end

--- Keep a price found outside a scan (buying searches the item again), as a scan would:
--- copper per item, 0 when nothing is listed; with the auction house's key when known.
function ns.RecordPrice(id, copper, key)
  local prices = ns.ScannedPrices()
  if prices and type(copper) == "number" then
    prices[id] = { math.floor(copper + 0.5), time and time() or os.time() }
    priced[id] = GetTime and GetTime() or 0
  end
  noteKey(id, key)
  notify()
  ns.Changed()
end

--- Start a scan of a scope ("writs", "crates", or nil for both); false and a reason when
--- it can't.
function ns.StartScan(scope)
  if scan then return false, "Scan running." end
  if not ns.CanScan() then return false, "No AH search on this client." end
  if not ahOpen then return false, "Open the AH." end
  if ns.Buying and ns.Buying() then return false, "Finish buying." end
  -- The full download when Options has it (the default) and the game allows it now.
  begin(scope, ns.db.scanMode ~= "search" and ns.DownloadWait() == 0)
  driver:Show()
  notify()
  return true
end

--- Set up a scan of a scope: with `download`, by the full download (both lists' items,
--- whatever the scope); else a search of each item (a quick scan's, when that box is on).
function begin(scope, download)
  local mode = download and "download" or (ns.db.quickScan and "quick" or "full")
  scan = {
    mode = mode, asked = scope, scope = (mode ~= "download") and scope or nil,
    items = itemsToScan(mode ~= "download" and scope or nil, mode == "quick"),
    pos = {}, settled = {}, solo = {}, best = {}, total = {}, low = {},
    index = 1, done = 0, found = 0, searches = 0, page = 0, state = "send", waited = 0,
    -- Counting listings by searches, when Options says to (a download counts them all).
    count = mode ~= "download" and MODERN and ns.db.scanCount == true,
  }
  for i, item in ipairs(scan.items) do scan.pos[item.id] = i end
  if mode == "download" then
    scan.state = "download"
    noteDownload()
    asked = true  -- (the hook says so too, where the client has hooksecurefunc)
    if not pcall(AH.ReplicateItems) then return begin(scope, false) end
  end
  notify()
end

function ns.StopScan()
  if scan then finish(true) end
end

--- Start a scan of a scope, or stop the one running; says why when it can't start.
function ns.ToggleScan(scope)
  if scan then return ns.StopScan() end
  local ok, why = ns.StartScan(scope)
  if not ok then print(ns.TITLE .. ": " .. why) end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_ITEM_LIST_UPDATE",
  "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_BROWSE_FAILURE",
  "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "REPLICATE_ITEM_LIST_UPDATE" }) do
  pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, ...)
  if event == "AUCTION_HOUSE_SHOW" then
    ahOpen = true
    notify()
  elseif event == "AUCTION_HOUSE_CLOSED" then
    ahOpen = false
    asked = false  -- a download that didn't come by now isn't coming
    if scan then finish(true) else notify() end
  elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
    -- A download came: the scan's, or Auctionator's or TSM's full scan.
    startReading()
  elseif scan and scan.state == "countwait" then
    local id, arg = scan.counting.ids[scan.counting.index], ...
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" and arg == id then
      countRead(commodityRows(id) or {})
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" and type(arg) == "table" and arg.itemID == id then
      countRead(itemRows(arg) or {})
    end
  elseif not scan or scan.state ~= "wait" then
    return
  elseif event == "AUCTION_ITEM_LIST_UPDATE" and LEGACY then
    scan.updated = 0
  elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" and MODERN then
    modernRead(AH.GetBrowseResults())
  elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" and MODERN then
    modernRead(...)
  elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" and MODERN then
    advance(false)
  end
end)
