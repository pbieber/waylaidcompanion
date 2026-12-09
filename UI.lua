--[[
The window: a menu down the left, a page on the right.

  Overview           - rep and how many writs are handed in (Overview.lua)
  Craftsman's Writs  - every writ, by tier, profession or cost
  Waylaid Crates     - every crate and its material, by tier, profession or cost
  Fastcraft          - the crates in the bags and what in the bags fills them
  Turn-ins           - where writs and crates go, by zone, and what a zone's writs cost
  Wishlist           - writs, crates and materials wanted on one character (Wishlist.lua)
  Rewards            - the quartermaster's items (Rewards.lua)
  Transfer           - mail, bank and buying (Transfer.lua)
  Options            - how costs and characters are shown (Options.lua), at the menu's foot

Each list page builds plain entries ({ header = ... } or { cells = {...} }) and hands them
to one shared list, which draws them with pooled rows.
The writs, crates, turn-ins, wishlist and rewards pages have a search box at the top right:
it keeps the rows whose names match, and opens every group while it holds text.
A right-click on a writ, a crate or its material, a turn-in NPC or a zone adds it to the
wishlist (an entry's rightClick, named in its tooltip by rightClickTip); with the option
set, only a shift-right-click does.
]]

local ADDON, ns = ...
if not CreateFrame then return end

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local Skin = ns.Skin
local WIDTH, HEIGHT, MENU = 920, 640, 170
local ROW, CELLS, HEAD = 22, 8, 20
local GREY, GOLD, GREEN, ORANGE = "ff808080", "ffffd100", "ff40d040", "ffff8040"

local window, list, sortBar, note, scanBar, fillBar, wishBar
local panels = {}  -- the pages that aren't lists: overview, transfer
local refresh
local pages = {}

-- ---------------------------------------------------------------------------
-- The shared list
-- ---------------------------------------------------------------------------

local function showTooltip(row)
  local entry = row.entry
  if not entry then return end
  -- A tip can be worked out at the hover, when it depends on where the player is.
  local tip = entry.tip
  if type(tip) == "function" then tip = tip() end
  if entry.rightClick then
    local line = entry.rightClickTip or "Right-click: add to the wishlist."
    if ns.db.wishClick == "shift" and not entry.plainRightClick then
      line = line:gsub("^Right%-click", "Shift-right-click")
    end
    line = ns.Color(GREY, line)
    tip = tip and (tip .. "\n" .. line) or line
  end
  if entry.item then
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then
      GameTooltip:SetItemByID(entry.item)
    else
      GameTooltip:SetHyperlink("item:" .. entry.item)
    end
    if tip then GameTooltip:AddLine(tip, 0.8, 0.8, 0.8, true) end
    -- Costs and holdings, worked out now so they are as fresh as the hover.
    for _, line in ipairs(entry.lines and entry.lines() or {}) do
      if line[2] then
        GameTooltip:AddDoubleLine(line[1], line[2], 1, 1, 1, 1, 1, 1)
      else
        GameTooltip:AddLine(line[1], 1, 1, 1)
      end
    end
    GameTooltip:Show()
  elseif tip or entry.lines then
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if tip then GameTooltip:AddLine(tip, 1, 1, 1, true) end
    for _, line in ipairs(entry.lines and entry.lines() or {}) do
      if line[2] then
        GameTooltip:AddDoubleLine(line[1], line[2], 1, 1, 1, 1, 1, 1)
      else
        GameTooltip:AddLine(line[1], 1, 1, 1)
      end
    end
    GameTooltip:Show()
  end
end

--- A modified click on an item's row, as on an item anywhere in the game: shift links it
--- in chat, ctrl tries it on. True when the click was one, so the row's own click (craft,
--- fill) doesn't also run. An item the game hasn't sent yet has no link: it's asked for,
--- and the next click links it.
local function itemClick(entry)
  if not (entry and entry.item and IsModifiedClick) then return false end
  if not (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP")) then return false end
  local link = GetItemInfo and select(2, GetItemInfo(entry.item))
  if not link then
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, entry.item) end
    return true
  end
  if HandleModifiedItemClick then
    HandleModifiedItemClick(link)
  elseif IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
    ChatEdit_InsertLink(link)
  end
  return true
end

-- A folding header's mark in the classic style.
local FOLDED = "|TInterface/Buttons/UI-PlusButton-Up:14:14|t "
local UNFOLDED = "|TInterface/Buttons/UI-MinusButton-Up:14:14|t "

local function makeRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row:SetHeight(ROW)
  row.stripe = row:CreateTexture(nil, "BACKGROUND")
  row.stripe:SetAllPoints()
  -- A scan's flash: green when the row got cheaper, red when dearer (above the stripe).
  row.flash = row:CreateTexture(nil, "BACKGROUND", nil, 1)
  row.flash:SetAllPoints()
  row.flash:Hide()
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(ROW - 4, ROW - 4)
  -- A group header's colour bar on its left, and its fold arrow (modern style).
  row.bar = row:CreateTexture(nil, "BORDER")
  row.bar:SetPoint("TOPLEFT")
  row.bar:SetPoint("BOTTOMLEFT")
  row.bar:SetWidth(3)
  row.bar:Hide()
  row.arrow = row:CreateTexture(nil, "ARTWORK")
  row.arrow:SetTexture("Interface/ChatFrame/ChatFrameExpandArrow")
  row.arrow:SetSize(12, 12)
  row.arrow:Hide()
  row.cells = {}
  for i = 1, CELLS do
    local text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    row.cells[i] = text
  end
  -- A header's right-hand side: a name, and left of the portrait when there is one.
  row.right = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  row.right:SetJustifyH("RIGHT")
  row.right:SetWordWrap(false)
  if Skin.Classic() then
    row:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
  else
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)  -- without the icon's own border
    row.right:SetTextColor(Skin.color.dim[1], Skin.color.dim[2], Skin.color.dim[3])
    local hover = Skin.Fill(row, Skin.color.hover, "HIGHLIGHT")
    hover:SetAllPoints()
  end
  row:SetScript("OnEnter", showTooltip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      -- The wishlist's click: a right-click, or with the option a shift-right-click only.
      -- An entry with `plainRightClick` (not the wishlist's) takes a plain one always.
      local shifted = IsShiftKeyDown and IsShiftKeyDown()
      local plain = self.entry and self.entry.plainRightClick
      if ns.db.wishClick == "shift" and not shifted and not plain then return end
      if self.entry and self.entry.rightClick then
        self.entry.rightClick()
        -- Flashed green, as a row the scan found cheaper, to show it went on the list.
        if self.entry.key then list:Flash(self.entry.key) end
      end
      return
    end
    if itemClick(self.entry) then return end
    if self.entry and self.entry.click then self.entry.click() end
  end)
  return row
end

--- The order a page's columns are shown in: the one the player dragged them into, else
--- the page's own, else as the page lists them. A list of column numbers, 1 to n.
local function columnOrder(key, n, default)
  local saved = key and ns.db.columns and ns.db.columns[key]
  for _, order in ipairs({ saved or false, default or false }) do
    if order and #order == n then
      local seen, whole = {}, true
      for _, c in ipairs(order) do
        if type(c) ~= "number" or c < 1 or c > n or c % 1 ~= 0 or seen[c] then whole = false end
        seen[c] = true
      end
      if whole then return order end
    end
  end
  local order = {}
  for c = 1, n do order[c] = c end
  return order
end

--- Whether column `i` of a page is hidden: as the player chose in the page's column menu
--- (the arrow at the right of its headings), else `default`. The first never is.
local function columnHidden(page, i, default)
  if i == 1 then return false end
  local saved = ns.db.hiddenColumns and ns.db.hiddenColumns[page]
  if saved and saved[i] ~= nil then return saved[i] end
  return default == true
end

-- The columns of the page drawn last, for its column menu and its headings' clicks:
-- { page, spec, shown (the spec's number of each column shown) } (layout's).
local columnChoice = nil

-- The arrows after the heading of the column a page is sorted by.
local SORT_UP = " |TInterface/Buttons/Arrow-Up-Up:12:12:0:-2|t"
local SORT_DOWN = " |TInterface/Buttons/Arrow-Down-Up:12:12:0:2|t"

--- A cell's text as a value to sort by: its number when it starts with one (not a count
--- such as "20 x Linen Cloth"), else the text in lower case without colours or icons;
--- nil when there is none.
local function cellValue(text)
  if type(text) == "number" then return text end
  if type(text) ~= "string" then return nil end
  local plain = text:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  plain = plain:match("^%s*(.-)%s*$")
  if plain == "" then return nil end
  if not plain:match("^%d+ x ") then
    local n = plain:match("^[%+%-]?%d+%.?%d*")
    if n then return tonumber(n) end
  end
  return plain:lower()
end

--- Sort a page's rows by the column the player clicked (ns.db.columnSort[page]: { col,
--- desc }), within each group (between header rows). A row keeps the rows indented under
--- it (a crate's materials) with it. A row sorts by its `sorts[col]` when it has `sorts`,
--- else by its cell's text (cellValue); rows with nothing to sort by go last, as they were.
--- A sort value { last = true, value } (a cost missing a part's price) goes after every
--- whole value, whichever way, sorted among its kind by `value`. A row marked `sink` (a
--- writ handed in) goes after every row that isn't, whichever column and way.
local function sortEntries(page, entries)
  local by = ns.db.columnSort and ns.db.columnSort[page]
  if not (by and by.col) then return end
  local col, desc = by.col, by.desc == true
  local function value(entry)
    if entry.sorts then return entry.sorts[col] end
    return cellValue(entry.cells and entry.cells[col])
  end
  local function before(a, b)
    if a.sink ~= b.sink then return b.sink end
    local x, y = a.value, b.value
    -- After the whole values, before nothing at all: those marked last.
    local lx, ly = type(x) == "table", type(y) == "table"
    if lx ~= ly and x ~= nil and y ~= nil then return ly end
    if lx then x = x.value end
    if ly then y = y.value end
    if x == nil or y == nil then
      if x ~= nil then return true end
      if y ~= nil then return false end
      return a.i < b.i
    end
    if type(x) ~= type(y) then return (type(x) == "number") ~= desc end
    if x == y then return a.i < b.i end
    if desc then return x > y end
    return x < y
  end
  local out, run = {}, {}
  local function flush()
    if #run == 0 then return end
    local base = math.huge
    for _, entry in ipairs(run) do base = math.min(base, entry.indent or 0) end
    local units = {}
    for _, entry in ipairs(run) do
      if (entry.indent or 0) <= base or #units == 0 then
        units[#units + 1] = { i = #units + 1, value = value(entry), rows = {}, sink = entry.sink == true }
      end
      local rows = units[#units].rows
      rows[#rows + 1] = entry
    end
    table.sort(units, before)
    for _, unit in ipairs(units) do
      for _, entry in ipairs(unit.rows) do out[#out + 1] = entry end
    end
    run = {}
  end
  for _, entry in ipairs(entries) do
    if entry.header then
      flush()
      out[#out + 1] = entry
    else
      run[#run + 1] = entry
    end
  end
  flush()
  for i, entry in ipairs(out) do entries[i] = entry end
end

--- A page's columns, some of which the player can hide (its column menu), its rows sorted
--- by the column the player clicked (sortEntries). `spec` lists
--- every column as { width, heading, hidden (by default, until the player chooses),
--- justify }, and `justify` ("RIGHT" or "CENTER") aligns its cells and heading (left
--- without). The width of the columns hidden goes the share `first` (half without) to
--- the first column, the rest to the others shown, each by its own width. Takes the
--- hidden columns' cells out of the entries, and gives the columns' left edges (then
--- the width), their headings, the page's own order (`order`,
--- by spec) for the columns shown, the key the order the player drags them into is
--- saved under (the page's own while all show, a key of its own for each set of columns
--- otherwise), and each column's justify.
local function layout(page, spec, entries, order, first)
  columnChoice = { page = page, spec = spec }
  sortEntries(page, entries)
  local by = ns.db.columnSort and ns.db.columnSort[page]
  local shown, place, spare, rest = {}, {}, 0, 0
  for i, column in ipairs(spec) do
    if columnHidden(page, i, column[3]) then
      spare = spare + column[1]
    else
      shown[#shown + 1] = i
      place[i] = #shown
      if #shown > 1 then rest = rest + column[1] end
    end
  end
  local widths, given = {}, 0
  for n, i in ipairs(shown) do
    widths[n] = spec[i][1]
    if n > 1 and rest > 0 then
      local more = math.floor(spare * (1 - (first or 0.5)) * spec[i][1] / rest)
      widths[n], given = widths[n] + more, given + more
    end
  end
  widths[1] = widths[1] + spare - given
  columnChoice.shown = shown
  local edges, headings, justify, x = {}, {}, {}, 0
  for n, i in ipairs(shown) do
    edges[n] = x
    headings[n] = spec[i][2]
    -- The column sorted by: an arrow after its heading.
    if by and by.col == i then
      local arrow = by.desc and SORT_DOWN or SORT_UP
      local h = headings[n]
      headings[n] = type(h) == "table" and { h[1] .. arrow, h[2] } or (tostring(h) .. arrow)
    end
    justify[n] = spec[i][4]
    x = x + widths[n]
  end
  edges[#shown + 1] = x
  local own = {}
  for _, i in ipairs(order or {}) do
    if place[i] then own[#own + 1] = place[i] end
  end
  if #own == 0 then own = nil end
  if #shown == #spec then return edges, headings, own, page, justify end
  for _, entry in ipairs(entries) do
    if entry.cells then
      local cells = {}
      for n, i in ipairs(shown) do cells[n] = entry.cells[i] end
      entry.cells = cells
    end
  end
  return edges, headings, own, page .. ":" .. table.concat(shown, ","), justify
end

-- Portrait models load one at a time, in the order the rows asked (top first): asked all
-- at once, the game finished them bottom to top. Each waits for the one before to load,
-- or PORTRAIT_WAIT seconds at most.
local PORTRAIT_WAIT = 0.3
local portraitQueue, portraitLoading, portraitWaited = {}, nil, 0
local portraitLoader = CreateFrame("Frame")
portraitLoader:Hide()
portraitLoader:SetScript("OnUpdate", function(self, elapsed)
  if portraitLoading then
    portraitWaited = portraitWaited + elapsed
    if not portraitLoading.loaded and portraitWaited < PORTRAIT_WAIT then return end
    portraitLoading = nil
  end
  local model = table.remove(portraitQueue, 1)
  if not model then
    self:Hide()
    return
  end
  model.queued = false
  -- Its row may have gone (wanted false) since it was queued.
  if model.wanted ~= false and model.creature then
    model.loaded, portraitLoading, portraitWaited = false, model, 0
    if model.SetCreature then pcall(model.SetCreature, model, model.creature) end
    if model.SetPortraitZoom then model:SetPortraitZoom(1) end
  end
end)

local function queuePortrait(model)
  if model.queued then return end  -- already waiting: it loads the creature it has then
  model.queued = true
  portraitQueue[#portraitQueue + 1] = model
  portraitLoader:Show()
end

--- Show a creature's face on a header row, from its NPC id: a 3D model zoomed to the
--- head, like the game's own portraits (a flat portrait needs the NPC to be there).
local function setPortrait(row, creature)
  if not creature then
    if row.portrait then row.portrait.wanted = false; row.portrait:Hide() end
    return
  end
  if not row.portrait then
    local model = CreateFrame("PlayerModel", nil, row)
    model:SetSize(ROW - 2, ROW - 2)
    model:SetPoint("RIGHT", -4, 0)
    -- The zoom again once the model is in: some clients reset the camera then.
    -- (and the next portrait in the queue may start).
    if model:HasScript("OnModelLoaded") then
      model:SetScript("OnModelLoaded", function(self)
        self:SetPortraitZoom(1)
        self.loaded = true
      end)
    end
    row.portrait = model
  end
  local model = row.portrait
  if model.creature ~= creature then
    model.creature = creature
    if model.ClearModel then model:ClearModel() end
    queuePortrait(model)
  end
  model.wanted = true
end

-- While a scan runs, a row whose items it hasn't reached yet is dimmed; once they're in,
-- the row flashes green if what it costs went down, red if up.
local PENDING_ALPHA = 0.35
-- A row the page marks `dim`, such as a crate's dearer materials, is faded a little.
local DIM_ALPHA = 0.6
local FLASH_TIME = 1.6       -- seconds a flash takes to fade
local FLASH_ALPHA = 0.45
local FLASH_RECENT = 3       -- a row flashes only for prices noted this many seconds ago
local CHEAPER, DEARER = { 0.25, 0.85, 0.3 }, { 0.95, 0.25, 0.25 }

--- Whether the scan running has yet to reach one of an entry's items.
local function scanPending(entry)
  if not ns.ScanPending then return false end
  for _, id in ipairs(entry.scan) do
    if ns.ScanPending(id) then return true end
  end
  return false
end

--- Whether one of an entry's items had its price noted just now.
local function pricedJustNow(entry)
  if not ns.PricedAt or not GetTime then return false end
  local now = GetTime()
  for _, id in ipairs(entry.scan) do
    local at = ns.PricedAt(id)
    if at and now - at <= FLASH_RECENT then return true end
  end
  return false
end

local function makeList(parent)
  local l = {}
  -- By an entry's key (not its row: rows are pooled and re-sorted): the cost it showed
  -- last (false: none), whether it is waiting on the scan, and its flash going
  -- ({ r, g, b, start }).
  l.values, l.waiting, l.flashes = {}, {}, {}
  l.flasher = CreateFrame("Frame", nil, parent)
  l.flasher:Hide()
  l.flasher:SetScript("OnUpdate", function(self)
    local now, any = GetTime(), false
    for key, flash in pairs(l.flashes) do
      if now - flash[4] >= FLASH_TIME then l.flashes[key] = nil else any = true end
    end
    for _, row in ipairs(l.rows) do
      local flash = row:IsShown() and row.entry and row.entry.key and l.flashes[row.entry.key]
      if flash then
        local fade = 1 - (now - flash[4]) / FLASH_TIME
        row.flash:SetColorTexture(flash[1], flash[2], flash[3], FLASH_ALPHA * fade)
        row.flash:Show()
      else
        row.flash:Hide()
      end
    end
    if not any then self:Hide() end
  end)

  --- Flash an entry's row green (it fades out as a scan's flash does).
  function l:Flash(key)
    self.flashes[key] = { CHEAPER[1], CHEAPER[2], CHEAPER[3], GetTime() }
    self.flasher:Show()
  end

  --- Dim a row while the scan has yet to reach its items; once it has, flash it when what
  --- the row costs moved. The value from before the scan is kept until the row is done,
  --- so a crate flashes once for all its materials.
  function l:Track(row, entry)
    local pending = entry.scan ~= nil and scanPending(entry)
    row:SetAlpha(pending and PENDING_ALPHA or (entry.dim and DIM_ALPHA or 1))
    row.icon:SetDesaturated(pending)
    if not entry.key then return end
    local value = entry.value or false
    local old = self.values[entry.key]
    if pending then
      -- What it cost as the scan reached it, to weigh the scan's prices against.
      if not self.waiting[entry.key] then
        self.waiting[entry.key] = true
        self.values[entry.key] = value
      end
      return
    end
    self.waiting[entry.key] = nil
    if old and value and math.abs(value - old) >= 0.5 and pricedJustNow(entry) then
      local c = value < old and CHEAPER or DEARER
      self.flashes[entry.key] = { c[1], c[2], c[3], GetTime() }
      self.flasher:Show()
    end
    self.values[entry.key] = value
  end
  l.scroll = CreateFrame("ScrollFrame", "PuggerWaylaidCompanionScroll", parent, "UIPanelScrollFrameTemplate")
  l.child = CreateFrame("Frame", nil, l.scroll)
  l.child:SetSize(10, 10)
  l.scroll:SetScrollChild(l.child)
  l.rows = {}

  -- The column headings, a row of their own above the list that does not scroll. A
  -- heading with a tip explains itself on hover; dragging one onto another moves its
  -- column there, which the page then remembers.
  local classic = Skin.Classic()
  l.head = CreateFrame("Frame", nil, parent)
  l.head:SetHeight(HEAD)
  local shade = l.head:CreateTexture(nil, "BACKGROUND")
  shade:SetAllPoints()
  shade:SetColorTexture(0, 0, 0, classic and 0.4 or 0.3)
  if not classic then
    local under = Skin.Fill(l.head, Skin.color.line, "BORDER")
    under:SetPoint("BOTTOMLEFT")
    under:SetPoint("BOTTOMRIGHT")
    under:SetHeight(1)
  end
  -- Where a dragged column would land.
  l.marker = Skin.Fill(l.head, Skin.color.accent, "OVERLAY")
  l.marker:SetSize(2, HEAD)
  l.marker:Hide()

  --- Where in the order column `c` is.
  local function place(c)
    for pos, other in ipairs(l.order or {}) do
      if other == c then return pos end
    end
  end
  --- The place in the order of the column the cursor is over, by its left-to-right
  --- position alone.
  local function placeUnderCursor()
    local x = GetCursorPosition() / l.head:GetEffectiveScale() - (l.head:GetLeft() or 0)
    local found
    for pos, c in ipairs(l.order or {}) do
      found = pos
      if x < l.lefts[c] + l.widths[c] then break end
    end
    return found
  end

  l.head.cells = {}
  for i = 1, CELLS do
    local cell = CreateFrame("Button", nil, l.head)
    cell:SetHeight(HEAD)
    cell.text = cell:CreateFontString(nil, "ARTWORK", classic and "GameFontNormalSmall" or "GameFontHighlightSmall")
    if not classic then
      cell.text:SetTextColor(Skin.color.dim[1], Skin.color.dim[2], Skin.color.dim[3])
    end
    cell.text:SetAllPoints()
    cell.text:SetJustifyH("LEFT")
    cell.text:SetWordWrap(false)
    cell:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(self.label, 1, 0.82, 0)
      if self.tip then GameTooltip:AddLine(self.tip, 1, 1, 1, true) end
      GameTooltip:AddLine("Click: sort by it (again: the other way, a third time: as the page has it). "
        .. "Drag: move it.", 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- A click sorts the page by the column: up, down, then back to the page's own order.
    cell:SetScript("OnMouseDown", function() l.dragged = false end)
    cell:SetScript("OnClick", function()
      local choice = l.choice
      if l.dragged or not (choice and choice.shown and choice.shown[i]) then return end
      local col = choice.shown[i]
      local by = ns.db.columnSort[choice.page]
      if by and by.col == col then
        if by.desc then ns.db.columnSort[choice.page] = nil else by.desc = true end
      else
        ns.db.columnSort[choice.page] = { col = col }
      end
      l.scroll:SetVerticalScroll(0)
      refresh()
    end)
    cell:RegisterForDrag("LeftButton")
    cell:SetScript("OnDragStart", function(self)
      l.dragged = true
      if not l.key then return end
      GameTooltip:Hide()
      self.text:SetAlpha(0.4)
      l.head:SetScript("OnUpdate", function()
        local from, to = place(i), placeUnderCursor()
        if not from or not to or from == to then
          l.marker:Hide()
          return
        end
        -- Moved right it lands after the column under the cursor, moved left before it.
        local over = l.order[to]
        local x = l.lefts[over] + (to > from and l.widths[over] - 4 or -3)
        l.marker:ClearAllPoints()
        l.marker:SetPoint("LEFT", l.head, "LEFT", math.max(0, x), 0)
        l.marker:Show()
      end)
    end)
    cell:SetScript("OnDragStop", function(self)
      l.head:SetScript("OnUpdate", nil)
      l.marker:Hide()
      self.text:SetAlpha(1)
      local from, to = place(i), placeUnderCursor()
      if not l.key or not from or not to or from == to then return end
      local order = {}
      for pos, c in ipairs(l.order) do order[pos] = c end
      table.remove(order, from)
      table.insert(order, to, i)
      ns.db.columns[l.key] = order
      refresh()
    end)
    l.head.cells[i] = cell
  end

  -- At the right of the headings, an arrow that opens the page's column menu: a line per
  -- column but the first, ticked while it shows; a click shows or hides it.
  l.chooser = CreateFrame("Button", nil, l.head)
  l.chooser:SetSize(20, HEAD)
  l.chooser:SetPoint("LEFT", l.head, "RIGHT", 6, 0)
  local arrow = l.chooser:CreateTexture(nil, "OVERLAY")
  arrow:SetTexture("Interface/ChatFrame/ChatFrameExpandArrow")
  arrow:SetSize(12, 12)
  arrow:SetPoint("CENTER")
  arrow:SetRotation(-math.pi / 2)
  local lit = l.chooser:CreateTexture(nil, "HIGHLIGHT")
  lit:SetAllPoints()
  lit:SetColorTexture(1, 1, 1, 0.12)
  local menu = CreateFrame("Frame", nil, l.chooser)
  menu:SetPoint("TOPRIGHT", l.chooser, "BOTTOMRIGHT", 0, -2)
  menu:SetFrameStrata("DIALOG")
  menu:EnableMouse(true)
  local back = Skin.Fill(menu, Skin.color.window, "BACKGROUND")
  back:SetAllPoints()
  Skin.Border(menu, Skin.color.choiceEdge, "BORDER")
  menu:Hide()
  menu.entries = {}
  l.menu = menu

  --- Fill the column menu from the page's columns.
  local function fillMenu()
    for _, e in ipairs(menu.entries) do e:Hide() end
    local choice = l.choice
    if not choice then return menu:Hide() end
    local n = 0
    for i = 2, #choice.spec do
      n = n + 1
      local e = menu.entries[n]
      if not e then
        e = Skin.Choice(menu, 176, 20)
        -- A tick for a column that shows (the classic skin can't light a choice and still
        -- take its click).
        e.check = e:CreateTexture(nil, "OVERLAY")
        e.check:SetTexture("Interface/Buttons/UI-CheckBox-Check")
        e.check:SetSize(16, 16)
        e.check:SetPoint("LEFT", 4, 0)
        menu.entries[n] = e
      end
      local heading = choice.spec[i][2]
      local label = type(heading) == "table" and heading[1] or heading
      local hidden = columnHidden(choice.page, i, choice.spec[i][3])
      e:ClearAllPoints()
      e:SetPoint("TOPLEFT", 2, -2 - (n - 1) * 22)
      e:SetText(hidden and ns.Color(GREY, label) or label)
      e.check:SetShown(not hidden)
      e:SetScript("OnClick", function()
        ns.db.hiddenColumns[choice.page] = ns.db.hiddenColumns[choice.page] or {}
        ns.db.hiddenColumns[choice.page][i] = not hidden
        refresh()
      end)
      e:Show()
    end
    menu:SetSize(180, n * 22 + 2)
  end

  l.chooser:SetScript("OnClick", function()
    GameTooltip:Hide()
    if menu:IsShown() then menu:Hide() else menu:Show() fillMenu() end
  end)
  l.chooser:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
    GameTooltip:SetText("Columns", 1, 0.82, 0)
    GameTooltip:AddLine("Click to choose the columns this page shows.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  l.chooser:SetScript("OnLeave", function() GameTooltip:Hide() end)
  l.head:HookScript("OnHide", function() menu:Hide() end)

  --- The page's columns for its menu ({ page, spec } as layout keeps them), the menu
  --- redrawn when open; no arrow for a page with only one column.
  function l:SetChoice(choice)
    if self.choice and choice and self.choice.page ~= choice.page then menu:Hide() end
    self.choice = choice
    self.chooser:SetShown(choice ~= nil and #choice.spec > 1)
    if menu:IsShown() then fillMenu() end
  end

  --- Show the portraits of rows that are wholly in view. A model is drawn over
  --- everything, and isn't cut off at the edge of the scrolling list like the rest of a
  --- row, so one partly out of view is hidden.
  function l:Portraits()
    local top, height = self.scroll:GetVerticalScroll() or 0, self.scroll:GetHeight() or 0
    for i, row in ipairs(self.rows) do
      local model = row.portrait
      if model then
        local y = (i - 1) * ROW
        local inView = row:IsShown() and y >= top - 1 and y + ROW <= top + height + 1
        model:SetShown(model.wanted == true and inView)
      end
    end
  end
  l.scroll:HookScript("OnVerticalScroll", function() l:Portraits() end)
  l.scroll:HookScript("OnSizeChanged", function() l:Portraits() end)

  --- Draw entries. `columns` is the left edge of each cell as the page lists them, the
  --- last entry the width; `headings` names the columns, each a text or { text, tip }.
  --- `key` names the page, for the order its columns were dragged into, and `default`
  --- is the page's own order. The first column carries the row's icon wherever it is.
  --- A header entry may have `right`, a text for its right-hand side (in the rows' small
  --- white type with `rightCell`), and `portrait`,
  --- an NPC id. `justify` gives a column's alignment ("RIGHT" or "CENTER"; left without).
  function l:Set(entries, columns, headings, key, default, justify)
    justify = justify or {}
    local width = columns[#columns]
    local order = columnOrder(key, #columns - 1, default)
    local lefts, widths, x = {}, {}, 0
    for _, c in ipairs(order) do
      widths[c] = columns[c + 1] - columns[c]
      lefts[c] = x
      x = x + widths[c]
    end
    self.key, self.order, self.lefts, self.widths = key, order, lefts, widths
    for c, cell in ipairs(self.head.cells) do
      local heading = headings and headings[c]
      if heading and c < #columns then
        local label, tip = heading, nil
        if type(heading) == "table" then label, tip = heading[1], heading[2] end
        local left = lefts[c] + (c == 1 and ROW + 4 or 0)
        cell:ClearAllPoints()
        cell:SetPoint("LEFT", left, 0)
        cell:SetWidth(lefts[c] + widths[c] - left - 6)
        cell.text:SetJustifyH(justify[c] or "LEFT")
        cell.text:SetText(tip and (label .. " |cff808080(?)|r") or label)
        label = label:gsub(" |T.-|t$", "")  -- (the tooltip's title without the sort arrow)
        cell.label, cell.tip = label, tip
        cell:Show()
      else
        cell:Hide()
      end
    end
    self.child:SetWidth(width)
    for i, entry in ipairs(entries) do
      local row = self.rows[i]
      if not row then
        row = makeRow(self.child)
        self.rows[i] = row
      end
      row.entry = entry
      row:SetWidth(width)
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
      local indent = entry.indent or 0
      if entry.header then
        local left, text = 6 + indent, entry.header
        row.bar:Hide()
        if entry.minor then
          -- A subheader: a faint band, small type, no colour bar.
          row.stripe:SetColorTexture(1, 1, 1, classic and 0.05 or 0.04)
          row.arrow:Hide()
          if entry.sub then text = text .. "  " .. ns.Color(GREY, entry.sub) end
        elseif classic then
          -- The yellow band, with a plus or minus when the group folds.
          row.stripe:SetColorTexture(1, 0.82, 0, 0.12)
          if entry.sub then text = text .. "  " .. entry.sub end
          if entry.folded ~= nil then text = (entry.folded and FOLDED or UNFOLDED) .. text end
        else
          -- A dark band with a bar in the group's colour (the accent without one), a fold
          -- arrow when it folds, and the quiet part of the title in grey.
          row.stripe:SetColorTexture(unpack(Skin.color.band))
          local r, g, b = Skin.RGB(entry.color or Skin.ACCENT_HEX)
          row.bar:SetColorTexture(r, g, b, 1)
          row.bar:Show()
          left = 12 + indent
          if entry.folded ~= nil then
            row.arrow:ClearAllPoints()
            row.arrow:SetPoint("LEFT", 10 + indent, 0)
            row.arrow:SetRotation(entry.folded and 0 or -math.pi / 2)
            row.arrow:Show()
            left = left + 14
          else
            row.arrow:Hide()
          end
          if entry.sub then text = text .. "  " .. ns.Color(GREY, entry.sub) end
        end
        row.icon:Hide()
        local rightWidth = entry.right and 220 or 0
        row.cells[1]:ClearAllPoints()
        row.cells[1]:SetPoint("LEFT", left, 0)
        row.cells[1]:SetWidth(width - left - 6 - rightWidth)
        if entry.minor then
          row.cells[1]:SetFontObject(classic and "GameFontNormalSmall" or "GameFontHighlightSmall")
        else
          row.cells[1]:SetFontObject(classic and "GameFontNormal" or "GameFontHighlight")
        end
        row.cells[1]:SetJustifyH("LEFT")
        row.cells[1]:SetText(text)
        for c = 2, CELLS do row.cells[c]:SetText("") end
        row.right:ClearAllPoints()
        row.right:SetPoint("RIGHT", entry.portrait and -(ROW + 8) or -6, 0)
        row.right:SetWidth(rightWidth)
        row.right:SetFontObject(entry.rightCell and "GameFontHighlightSmall" or "GameFontHighlight")
        if entry.rightCell or classic then
          row.right:SetTextColor(1, 1, 1)
        else
          row.right:SetTextColor(Skin.color.dim[1], Skin.color.dim[2], Skin.color.dim[3])
        end
        row.right:SetText(entry.right or "")
        if row.cross then row.cross:Hide() end
        setPortrait(row, entry.portrait)
        -- A header that sums up its rows' costs waits on the scan as they do.
        if entry.scan then
          self:Track(row, entry)
        else
          row:SetAlpha(1)
        end
      else
        -- Every other row lighter, unless the page has its rows `flat` (the turn-ins
        -- page, whose zone headers have that light band).
        local striped = not entry.flat and i % 2 == 0
        if entry.tint then
          -- A row the page marks with `tint` ({ r, g, b, a }), such as a writ left out.
          row.stripe:SetColorTexture(unpack(entry.tint))
        else
          row.stripe:SetColorTexture(1, 1, 1, striped and (classic and 0.04 or 0.03) or 0)
        end
        row.bar:Hide()
        row.right:SetText("")
        setPortrait(row, nil)
        -- A row with `cross` (a function) has an X at its right end: a click on it calls
        -- that, and `crossTip` says what it does.
        if entry.cross then
          if not row.cross then
            row.cross = Skin.Cross(row, 18, 10)
            row.cross:SetPoint("RIGHT", -4, 0)
            row.cross:SetScript("OnClick", function(self)
              local e = self:GetParent().entry
              if e and e.cross then e.cross() end
            end)
            row.cross:SetScript("OnEnter", function(self)
              local e = self:GetParent().entry
              self:SetAlpha(1)
              if not (e and e.crossTip) then return end
              GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
              GameTooltip:AddLine(e.crossTip, 1, 1, 1, true)
              GameTooltip:Show()
            end)
            row.cross:SetScript("OnLeave", function(self)
              self:SetAlpha(0.6)
              GameTooltip:Hide()
            end)
          end
          row.cross:SetAlpha(0.6)
          row.cross:Show()
        elseif row.cross then
          row.cross:Hide()
        end
        -- The cells stop short of the X.
        local limit = entry.cross and (width - 24) or width
        if entry.icon then
          row.icon:SetTexture(entry.icon)
          row.icon:ClearAllPoints()
          row.icon:SetPoint("LEFT", lefts[1] + 4 + indent, 0)
          row.icon:Show()
        else
          row.icon:Hide()
        end
        -- A row that folds open (`folded` true or false) has the fold arrow after its icon.
        local fold = 0
        if entry.folded ~= nil then
          row.arrow:ClearAllPoints()
          row.arrow:SetPoint("LEFT", lefts[1] + indent + ROW + 2, 0)
          row.arrow:SetRotation(entry.folded and 0 or -math.pi / 2)
          row.arrow:Show()
          fold = 14
        else
          row.arrow:Hide()
        end
        for c = 1, CELLS do
          local cell = row.cells[c]
          local value = entry.cells[c]
          if lefts[c] and value then
            local left = lefts[c] + (c == 1 and indent + ROW + 4 + fold or 0)
            cell:ClearAllPoints()
            cell:SetPoint("LEFT", left, 0)
            cell:SetWidth(math.max(1, math.min(lefts[c] + widths[c], limit) - left - 6))
            cell:SetFontObject("GameFontHighlightSmall")
            cell:SetJustifyH(justify[c] or "LEFT")
            cell:SetText(value)
          else
            cell:SetText("")
          end
        end
        self:Track(row, entry)
      end
      if not (entry.key and self.flashes[entry.key]) then row.flash:Hide() end
      row:EnableMouse(not entry.header or entry.click ~= nil or entry.rightClick ~= nil)
      row:Show()
    end
    for i = #entries + 1, #self.rows do self.rows[i]:Hide() end
    self.child:SetHeight(math.max(1, #entries * ROW))
    self:Portraits()
  end
  return l
end

-- ---------------------------------------------------------------------------
-- Pages
-- ---------------------------------------------------------------------------

local STATE_TEXT = {
  done = ns.Color(GREY, "Done"),
  ready = ns.Color(GREEN, "Ready"),
  holding = ns.Color(GOLD, "In bags"),
  open = "",
}

--- What a writ's Cost column shows, as the Cost switch has it: the cost per repScale
--- reputation or the writ and its material in all, both less the coin pouch's average
--- silver (below 0 when the pouch pays more); or "buy", what buying the writ and its
--- material costs now. nil when nothing has a price.
local function writValue(cost)
  if not cost.perRep then return nil end
  if ns.db.writCost == "total" then return cost.net end
  if ns.db.writCost == "buy" then return cost.total end
  return cost.perRep * ns.db.repScale
end

--- The Cost column's heading: "Cost / 100 rep", "Cost" for the absolute cost, "Cost to buy".
local function writCostHeading()
  if ns.db.writCost == "total" then return "Cost" end
  if ns.db.writCost == "buy" then return "Cost to buy" end
  return "Cost / " .. ns.ScaleLabel(ns.db.repScale, "rep")
end

--- The Cost column: the price, "+ ?" when a part of it has no price and "*" when a price
--- it is made of is old.
local function costText(cost)
  if not ns.HasPrices() then return "" end
  local value = writValue(cost)
  if not value then return ns.Color(GREY, "no price") end
  local text = ns.SignedCoins(value)
  if cost.partial then text = text .. ns.Color(ORANGE, " + ?") end
  if cost.old then text = text .. ns.Color(ORANGE, " *") end
  return text
end

--- Tooltip lines for a writ's cost per reputation, less its coin pouch's average silver
--- while that option is on, and what is wrong with it if anything.
local function perRepLines(lines, cost, itemName, tier)
  if not cost.perRep then return end
  if cost.pouch > 0 then
    lines[#lines + 1] = { "  Coin pouch (average)",
      "-" .. ns.Coins(cost.pouch) .. (ns.WRIT_POUCH[tier].unconfirmed and " *" or "") }
  end
  lines[#lines + 1] = { ns.Color(GOLD, "Cost / " .. ns.ScaleLabel(ns.db.repScale, "rep")),
    ns.SignedCoins(cost.perRep * ns.db.repScale) .. (cost.partial and " + ?" or "") }
  if cost.partial then
    lines[#lines + 1] = { ns.Color(ORANGE, ("  No price: %s"):format(cost.writ and itemName or "writ")) }
  end
  if cost.old then
    lines[#lines + 1] = { ns.Color(ORANGE, ("  Price %d days old"):format(cost.age)) }
  end
end

--- Tooltip lines for a cost: the total, then its parts ({ label, copper or nil }) when
--- there is more than one.
local function costLines(lines, parts)
  if not ns.HasPrices() then
    lines[#lines + 1] = { ns.Color(GOLD, "Cost"), ns.Color(GREY, "Scan the AH.") }
    return
  end
  local total, known, missing = 0, false, false
  for _, part in ipairs(parts) do
    if part[2] then total, known = total + part[2], true else missing = true end
  end
  local text = known and (ns.Coins(total) .. (missing and " + ?" or "")) or ns.Color(GREY, "no price")
  lines[#lines + 1] = { ns.Color(GOLD, "Cost"), text }
  if #parts > 1 then
    for _, part in ipairs(parts) do
      lines[#lines + 1] = { "  " .. part[1], part[2] and ns.Coins(part[2]) or ns.Color(GREY, "no price") }
    end
  end
end

--- Tooltip lines for how many of an item the account has (of `need`, when given), and
--- which character has them where. `indent` goes before each line (the map's tooltip).
local function holdingLines(lines, label, id, need, indent)
  indent = indent or ""
  local held = ns.AccountHoldings(id)
  local count = tostring(held.total)
  if need then
    count = ns.Color(held.total >= need and GREEN or (held.total > 0 and GOLD or GREY), ("%d / %d"):format(held.total, need))
  end
  lines[#lines + 1] = { indent .. ns.Color(GOLD, label), count }
  for _, h in ipairs(held.chars) do
    lines[#lines + 1] = { indent .. ns.Color(GREY, ("  %s: bags %d, bank %d, mail %s"):format(h.name,
      h.bags, h.bank, h.mailSeen and tostring(h.mail) or "?")) }
  end
end
ns.HoldingLines = holdingLines  -- also the map's tooltip (Map.lua)

--- The Owned column: how many writs the account has. Those on this character show as a
--- bare number; of the other characters the first is named with its count, or the first
--- two with the option on, and the rest are added up after them.
local function ownedText(id)
  local held = ns.AccountHoldings(id)
  if held.total == 0 then return "" end
  local parts, rest, named = {}, held.total, 0
  local names = 1
  for _, h in ipairs(held.chars) do
    if h.current then
      parts[#parts + 1] = tostring(h.total)
    elseif named < names then
      parts[#parts + 1] = h.name .. " " .. h.total
      named = named + 1
    else
      break
    end
    rest = rest - h.total
  end
  local text = ns.Color(GOLD, table.concat(parts, ", "))
  if rest > 0 then text = text .. ns.Color(GREY, " +" .. rest) end
  return text
end

-- Group header icons when sorted by profession: the writs' professions, and the trade
-- each kind of crate draws on.
local PROFESSION_HEADER_ICON = {
  Alchemy = "Interface/Icons/Trade_Alchemy",
  Blacksmithing = "Interface/Icons/Trade_BlackSmithing",
  Engineering = "Interface/Icons/Trade_Engineering",
  Leatherworking = "Interface/Icons/Trade_LeatherWorking",
  Tailoring = "Interface/Icons/Trade_Tailoring",
}
local CRATE_HEADER_ICON = {
  Herbs = "Interface/Icons/Trade_Herbalism",
  Ore = "Interface/Icons/Trade_Mining",
  Ingots = "Interface/Icons/Spell_Fire_FlameBlades",  -- Smelting
  Textiles = "Interface/Icons/INV_Misc_Pelt_Wolf_01",  -- Skinning
  Fabrics = "Interface/Icons/Trade_Tailoring",
  Curiosities = "Interface/Icons/Trade_Engraving",     -- Enchanting
  Parts = "Interface/Icons/Trade_Engineering",
}

--- A header's text with an icon before it, when there is one.
local function withIcon(icon, text)
  return icon and ("|T%s:16:16|t %s"):format(icon, text) or text
end

--- An item's name as the Options page has items coloured: by tier (tierHex, or plain
--- when nil), or in the game's colour for its rarity (plain until the game has the item).
local function itemColored(id, tierHex, text)
  if ns.db.itemColor == "rarity" then
    local quality = GetItemInfo and select(3, GetItemInfo(id))
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color and color.hex then return color.hex .. text .. "|r" end
    return text
  end
  return tierHex and ns.Color(tierHex, text) or text
end

-- What each page with a search box (writs, crates, turn-ins, rewards) was searched for,
-- kept until the interface reloads.
local searches = {}

--- The text searched for on the page shown, lower case and trimmed; nil when none.
local function searchTerm()
  local text = searches[ns.db.page]
  text = text and text:lower():match("^%s*(.-)%s*$")
  if not text or text == "" then return nil end
  return text
end

--- Whether one of the texts after `term` holds it, ignoring case and colour codes.
local function matches(term, ...)
  for i = 1, select("#", ...) do
    local text = select(i, ...)
    if text then
      text = tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
      if text:find(term, 1, true) then return true end
    end
  end
  return false
end

--- The row a searched page shows when nothing on it matches.
local function noMatch(term)
  return { header = ns.Color(GREY, ('Nothing matches "%s".'):format(term)) }
end

--- A group's header row, which folds the group away or opens it again on a click, and
--- whether the group is folded. Remembered per page, sort and group; a group that starts
--- folded stays so until opened. `color` is the bar on its left (the accent without
--- one); `sub` follows the title in grey.
local function groupHeader(page, sort, group, text, startFolded, color, sub)
  local key = ("%s:%s:%s"):format(page, sort, tostring(group))
  local stored = ns.db.collapsed[key]
  local folded
  if stored == nil then folded = startFolded == true else folded = stored == true end
  -- While the page is searched, every group shows what matched, and doesn't fold.
  if searchTerm() then
    return { header = text, color = color, sub = sub }, false
  end
  return {
    header = text,
    color = color,
    sub = sub,
    folded = folded,
    click = function()
      if startFolded then
        ns.db.collapsed[key] = not folded
      else
        ns.db.collapsed[key] = (not folded) or nil
      end
      refresh()
    end,
  }, folded
end

--- How many sets, a writ or crate with its material, are listed at the scanned price:
--- the fewer of the writs or crates listed at or near their lowest price, and the sets
--- the material listed at or near its lowest price fills. "" until a scan (or a
--- purchase's search) has counted both.
local costSort, turninSkipped
-- A Turn-ins row left out (the X at its end): a faded dark red across it.
local LEFT_OUT = { 0.6, 0.08, 0.08, 0.4 }
local function availableCount(lead, material, count)
  local leads, mats = ns.Listed(lead), ns.Listed(material)
  if not (leads and leads.low and mats and mats.low) then return nil end
  return math.min(leads.low, math.floor(mats.low / math.max(1, count or 1)))
end
local function availableText(lead, material, count)
  local n = availableCount(lead, material, count)
  if not n then return "" end
  return n > 0 and tostring(n) or ns.Color(GREY, "0")
end

--- A cost as a Cost column sorts by it: the copper; missing a part's price, after every
--- whole cost (sortEntries); nil without prices.
function costSort(value, partial)
  if not (value and ns.HasPrices()) then return nil end
  if partial then return { last = true, value = value } end
  return value
end

-- The Status column in order: what can be handed in first, done last.
local STATE_ORDER = { ready = 1, holding = 2, open = 3, done = 4 }

--- The Available heading's tip, for writs or crates.
local function availableTip(what, material)
  return ("Sets you can buy at the scanned price: the %s, and the sets of their %s, listed "
    .. "at or near the lowest price (within 10%%), whichever is fewer.\n"
    .. "Counted by Scan AH's full download of the AH and by buying; a scan between "
    .. "downloads keeps the last counts."):format(what, material)
end

local function writEntry(writ, sort, cost)
  local name, icon = ns.Item(writ.item, writ.name)
  local itemName = name
  if writ.count > 1 then name = writ.count .. " x " .. name end
  local npc = ns.WritNpc(writ)
  local second
  if sort == "profession" then
    second = ns.Color(ns.WRIT_COLOR[writ.tier], ns.WRIT_TIERS[writ.tier]) .. " " .. writ.skill
  else
    -- The profession wears the tier's colour, so the tier shows when names are in their
    -- rarity colour (Options).
    second = ns.Color(ns.WRIT_COLOR[writ.tier], ("%s %d"):format(writ.profession, writ.skill))
  end
  local state = ns.WritState(writ)
  local tip = "Craftsman's Writ: " .. writ.name .. "\nOne-time quest."
  if state == "done" then tip = tip .. " Handed in." end
  if npc then
    tip = tip .. ("\nTurn in: %s, %s (%.1f, %.1f)"):format(npc.name, npc.zone, npc.x, npc.y)
  else
    tip = tip .. "\nTurn-in unknown. Saved when you accept the quest."
  end
  if writ.side and not ns.AnySide(writ.quest) then
    tip = tip .. "\n" .. (writ.side == "A" and "Alliance only." or "Horde only.")
  end
  return {
    icon = icon,
    item = writ.item,
    -- For the scan: the items it searches for this row, and the cost the row shows.
    key = writ,
    scan = { writ.writItem, writ.item },
    value = writValue(cost),
    -- Handed in: below the writs still open, however the list is sorted.
    sink = state == "done",
    tip = function()
      if ns.AuctionHouseOpen() and ns.CanBuy() then
        return tip .. "\n|cff40d040Click: buy.|r"
      end
      return npc and (tip .. "\nClick: map.") or tip
    end,
    lines = function()
      local lines = { { " " } }
      local now = ns.WritCost(writ)
      costLines(lines, { { "Writ", now.writ }, { name, now.material } })
      perRepLines(lines, now, itemName, writ.tier)
      lines[#lines + 1] = { " " }
      holdingLines(lines, "Owned: writ", writ.writItem)
      holdingLines(lines, "Owned: " .. itemName, writ.item, writ.count)
      return lines
    end,
    cells = {
      itemColored(writ.item, ns.WRIT_COLOR[writ.tier], name),
      second,
      "+" .. ns.WRIT_REP[writ.tier],
      costText(cost),
      availableText(writ.writItem, writ.item, writ.count),
      ownedText(writ.writItem),
      npc and npc.zone or ns.Color(GREY, "Unknown"),
      STATE_TEXT[state],
    },
    -- What each column sorts by (a click on its heading).
    sorts = {
      itemName:lower(),
      sort == "profession" and writ.tier * 1000 + writ.skill or (writ.profession:lower() .. (" %03d"):format(writ.skill)),
      ns.WRIT_REP[writ.tier],
      costSort(writValue(cost), cost.partial),
      availableCount(writ.writItem, writ.item, writ.count),
      ns.AccountHoldings(writ.writItem).total,
      npc and npc.zone:lower() or nil,
      STATE_ORDER[state],
    },
    click = function()
      if ns.AuctionHouseOpen() and ns.CanBuy() then
        ns.BuyForWrit(writ)
      elseif npc then
        ns.OpenMap(npc.map)
      end
    end,
    rightClick = function() ns.WishWrits({ writ }) end,
  }
end

-- Writ, profession or tier, rep, cost per 100 rep, available, owned, zone, status: widths,
-- and the setting that hides a column (layout).
local WRIT_WIDTHS = { 170, 90, 38, 100, 62, 90, 100, 60 }
-- The columns hidden until the player chooses (the column menu): by the settings that
-- hid them before there was a menu (false by default).
local WRIT_HIDE = { [2] = "showProfession", [6] = "showOwned" }
-- Cost right-aligned, Available centred (the same columns on the writs and crates pages).
local ALIGN = { [4] = "RIGHT", [5] = "CENTER" }

--- The Cost heading's tip, as the Cost switch has the cost shown.
local function writCostTip()
  local what
  if ns.db.writCost == "buy" then
    what = "What buying the writ and its material costs now"
  else
    what = (ns.db.writCost == "total" and "Writ and material"
      or ("Writ and material per " .. ns.ScaleLabel(ns.db.repScale, "rep")))
      .. ", less the coin pouch's average silver"
  end
  return what .. ", at AH prices (your scan or Auctionator, newest; TSM where those have none or an old one).\n"
    .. "+ ?  a part has no price.\n"
    .. ("*  a price is %d+ days old.\n"):format(ns.OLD_PRICE_DAYS)
    .. "Per rep, absolute or to buy: the Cost button at the bottom right. The scale: Options."
end
--- The Owned heading's tip, for writs or crates.
local function ownedTip(what)
  return what .. " on all characters: bags, bank, mail.\nA number alone: this character.\n"
    .. "Show both names (Options): first name and surname."
end

--- Where a writ goes when sorted by cost: 1 every part priced, 2 a part unpriced, 3 none.
local function costRank(cost)
  if not cost.perRep then return 3 end
  return cost.partial and 2 or 1
end

pages.writs = {
  title = "Craftsman's Writs",
  search = true,
  sortKey = "writSort",
  -- How the list is grouped: by tier, by profession, or in one list. A click on a heading
  -- sorts within the groups.
  sorts = { { "level", "By tier" }, { "profession", "By profession" }, { "list", "One list" } },
  footer = "scan",
  order = { 1, 2, 4, 5, 6, 7, 8, 3 },  -- the reputation at the end of the row
  build = function()
    -- "By cost" was a grouping before the headings sorted: one list, by its Cost column.
    if ns.db.writSort == "cost" then
      ns.db.writSort = "list"
      ns.db.columnSort.writs = ns.db.columnSort.writs or { col = 4 }
    end
    local sort = ns.db.writSort
    local term = searchTerm()
    local sorted, costs, done = {}, {}, {}
    for _, writ in ipairs(ns.writs) do
      local npc = term and ns.WritNpc(writ)
      if ns.ForPlayer(writ) and (not term or matches(term, writ.name, ns.Item(writ.item, writ.name),
          writ.profession, ns.WRIT_TIERS[writ.tier], npc and npc.name, npc and npc.zone)) then
        sorted[#sorted + 1] = writ
        costs[writ] = ns.WritCost(writ)
        done[writ] = ns.WritState(writ) == "done"
      end
    end
    -- Within each group the writs handed in go last (sortEntries keeps them there when a
    -- column is sorted).
    table.sort(sorted, function(a, b)
      local ga, gb = a.tier, b.tier
      if sort == "profession" then ga, gb = a.profession, b.profession end
      if sort ~= "list" and ga ~= gb then return ga < gb end
      if done[a] ~= done[b] then return done[b] end
      if sort == "profession" then
        if a.profession ~= b.profession then return a.profession < b.profession end
        if a.tier ~= b.tier then return a.tier < b.tier end
      else
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.profession ~= b.profession then return a.profession < b.profession end
      end
      if a.skill ~= b.skill then return a.skill < b.skill end
      return a.name < b.name
    end)
    local entries, last, folded, head = {}, nil, false, nil
    local total, handed = 0, 0
    for _, writ in ipairs(sorted) do
      local group
      if sort == "list" then
        group = "all"
      elseif sort == "profession" then
        group = writ.profession
      else
        group = writ.tier
      end
      if group ~= last then
        last = group
        if sort == "list" then
          head, folded = groupHeader("writs", sort, group, "All writs")
        elseif sort == "profession" then
          head, folded = groupHeader("writs", sort, group,
            withIcon(PROFESSION_HEADER_ICON[writ.profession], writ.profession))
        else
          head, folded = groupHeader("writs", sort, group, ns.WRIT_TIERS[writ.tier], nil,
            ns.WRIT_COLOR[writ.tier], ("+%d rep each"):format(ns.WRIT_REP[writ.tier]))
        end
        entries[#entries + 1] = head
        total, handed = 0, 0
      end
      -- The header counts its group, folded or not.
      total = total + 1
      if done[writ] then handed = handed + 1 end
      head.right = ("%d / %d done"):format(handed, total)
      if not folded then entries[#entries + 1] = writEntry(writ, sort, costs[writ]) end
    end
    if term and #entries == 0 then entries[1] = noMatch(term) end
    local headings = {
      "Writ", sort == "profession" and "Tier" or "Profession", "Rep",
      { writCostHeading(), writCostTip() },
      { "Available", availableTip("writs", "material") },
      { "Owned", ownedTip("Writs") }, "Zone",
      { "Status", "Writs are one-time quests: Done once handed in, and listed last.\n"
        .. "Ready: the writ and its material are in the bags. In bags: the writ only." },
    }
    local spec = {}
    for i, width in ipairs(WRIT_WIDTHS) do
      spec[i] = { width, headings[i], WRIT_HIDE[i] ~= nil and ns.db[WRIT_HIDE[i]] == false, ALIGN[i] }
    end
    local columns, heads, order, key, justify = layout("writs", spec, entries, pages.writs.order, 0.25)
    return entries, columns, nil, heads, order, key, justify
  end,
}

-- Crate, profession or level, favor, cost, available, owned: widths, and the setting that
-- hides a column (layout).
local CRATE_WIDTHS = { 230, 110, 55, 135, 70, 110 }
local CRATE_HIDE = { [2] = "showProfession", [6] = "showOwned" }

local TICK = "|TInterface/RaidFrame/ReadyCheck-Ready:12:12|t"
local CHEAPEST = TICK .. " "

--- Whether the crates page shows a cost per favor (the Cost switch), not the absolute or
--- what buying costs.
local function perFavor()
  return ns.db.crateCost ~= "total" and ns.db.crateCost ~= "buy"
end

--- The Cost column's heading: "Cost / favor", "Cost / 100 favor", "Cost", "Cost to buy".
local function crateCostHeading()
  if ns.db.crateCost == "buy" then return "Cost to buy" end
  if not perFavor() then return "Cost" end
  return "Cost / " .. ns.ScaleLabel(ns.db.favorScale, "favor")
end

--- The Cost heading's tip, as the Cost switch has the cost shown.
local function crateCostTip()
  local what = "The crate and one material"
  if ns.db.crateCost == "buy" then
    what = "What buying the crate and one material costs now"
  elseif perFavor() then
    what = what .. " per " .. ns.ScaleLabel(ns.db.favorScale, "Merchant's Favor")
      .. ", less the quest reward silver"
  else
    what = what .. ", less the quest reward silver"
  end
  return what .. ", at AH prices (your scan or Auctionator, newest; TSM where those have none or an old one).\n"
    .. "On a crate: its cheapest material. On a material: that one.\n"
    .. CHEAPEST .. " the crate's cheapest material.\n"
    .. "+ ?  a part has no price.\n"
    .. ("*  a price is %d+ days old.\n"):format(ns.OLD_PRICE_DAYS)
    .. "Per favor, absolute or to buy: the Cost button at the bottom right. The scale: Options."
end

--- What a crate's or a bundle's Cost column shows: the cost per favorScale favor, or in
--- all, both less the quest reward silver; or what buying it costs now. nil when nothing
--- has a price, or per favor while the favor is unknown.
local function crateValue(part)
  if perFavor() then return part.perFavor and part.perFavor * ns.db.favorScale end
  if (part.total or 0) <= 0 then return nil end
  if ns.db.crateCost == "buy" then return part.total end
  return part.net
end

--- A crate's or a bundle's Cost column: the money, "+ ?" when a part of it has no price
--- and "*" when a price it is made of is old; per favor, "favor ?" while the favor is
--- unknown. `cost` is the crate's.
local function crateCostText(part, cost)
  if not ns.HasPrices() then return "" end
  local value = crateValue(part)
  if not value then
    if perFavor() and not cost.favor and (part.total or 0) > 0 then return ns.Color(GREY, "favor ?") end
    return ns.Color(GREY, "no price")
  end
  local text = ns.SignedCoins(value)
  if part.partial then text = text .. ns.Color(ORANGE, " + ?") end
  if part.old then text = text .. ns.Color(ORANGE, " *") end
  return text
end

--- Tooltip lines for a crate filled with one bundle: what it costs, in all and by part,
--- the silver its quest reward pays, and per favorScale favor.
local function crateCostLines(lines, crate, cost, bundle, name)
  local part = cost.bundles[bundle] or {}
  costLines(lines, { { "Crate", cost.crate }, { name, part.material } })
  if part.each and bundle.count > 1 then lines[#lines + 1] = { "  Each", ns.Coins(part.each) } end
  if not ns.HasPrices() then return end
  local label = "Cost / " .. ns.ScaleLabel(ns.db.favorScale, "favor")
  if cost.refund > 0 and part.net then
    lines[#lines + 1] = { "  Quest reward", "-" .. ns.Coins(cost.refund) }
  end
  if not cost.favor then
    lines[#lines + 1] = { ns.Color(GOLD, label), ns.Color(GREY, "favor unknown") }
  elseif part.perFavor then
    lines[#lines + 1] = {
      ns.Color(GOLD, ("%s (pays %d)"):format(label, cost.favor)),
      ns.SignedCoins(part.perFavor * ns.db.favorScale) .. (part.partial and " + ?" or "") }
  end
  if part.partial and part.total and part.total > 0 then
    lines[#lines + 1] = { ns.Color(ORANGE, ("  No price: %s"):format(cost.crate and name or "crate")) }
  end
  if part.old then
    lines[#lines + 1] = { ns.Color(ORANGE, ("  Price %d days old"):format(part.age)) }
  end
end


--- The Merchant's Favor column for a crate, the amount in its quality's colour (white
--- or green), and the line for its tooltip.
local function favorText(crate)
  local favor = ns.CrateFavor(crate)
  if not favor then return ns.Color(GREY, "Unknown"), "Merchant's Favor unknown." end
  return ns.Color(ns.CRATE_QUALITY_COLOR[crate.quality], tostring(favor)),
    ("Merchant's Favor: %d (a %s crate), and %s back."):format(
      favor, ns.CRATE_QUALITIES[crate.quality], ns.Coins(ns.CrateRefund(crate)))
end

pages.crates = {
  title = "Waylaid Crates",
  search = true,
  sortKey = "crateSort",
  sorts = { { "level", "By tier" }, { "profession", "By profession" }, { "list", "One list" } },
  footer = "scan",
  build = function()
    if ns.db.crateSort == "cost" then
      ns.db.crateSort = "list"
      ns.db.columnSort.crates = ns.db.columnSort.crates or { col = 4 }
    end
    local sort = ns.db.crateSort
    local kindOrder = {}
    for i, kind in ipairs(ns.CRATE_KINDS) do kindOrder[kind] = i end
    -- Searched: a crate whose name, profession or tier matches shows with all its
    -- materials; otherwise it shows with the materials that match, if any.
    local term = searchTerm()
    local crateHit, bundleHit = {}, {}
    local sorted, costs = {}, {}
    for _, crate in ipairs(ns.crates) do
      local shown = true
      if term then
        crateHit[crate] = matches(term, crate.name, ns.Item(crate.item), crate.kind,
          ns.CRATE_SKILL[crate.kind], ns.CRATE_TIERS[crate.tier])
        shown = crateHit[crate]
        for _, bundle in ipairs(crate.bundles) do
          bundleHit[bundle] = matches(term, ns.Item(bundle.item, bundle.name))
          shown = shown or bundleHit[bundle]
        end
      end
      if shown then
        sorted[#sorted + 1] = crate
        costs[crate] = ns.CrateCost(crate)
      end
    end
    table.sort(sorted, function(a, b)
      if sort == "profession" then
        if a.kind ~= b.kind then return kindOrder[a.kind] < kindOrder[b.kind] end
        if a.tier ~= b.tier then return a.tier < b.tier end
      else
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.kind ~= b.kind then return kindOrder[a.kind] < kindOrder[b.kind] end
      end
      return a.name < b.name
    end)
    local camp = ns.Camp()
    local where = camp and ("Turn in: %s, %s (%.1f, %.1f)."):format(camp.name, camp.zone, camp.x, camp.y)
      or "Turn in: your faction's camp."
    local entries, last, folded = {}, nil, false
    for _, crate in ipairs(sorted) do
      local cost = costs[crate]
      local group
      if sort == "list" then
        group = "all"
      elseif sort == "profession" then
        group = crate.kind
      else
        group = crate.tier
      end
      if group ~= last then
        last = group
        if sort == "list" then
          entries[#entries + 1], folded = groupHeader("crates", sort, group, "All crates")
        elseif sort == "profession" then
          entries[#entries + 1], folded = groupHeader("crates", sort, group,
            withIcon(CRATE_HEADER_ICON[crate.kind], crate.kind), nil, nil, ns.CRATE_SKILL[crate.kind])
        else
          entries[#entries + 1], folded = groupHeader("crates", sort, group, ns.CRATE_TIERS[crate.tier],
            nil, ns.CRATE_COLOR[crate.tier], "Level " .. ns.CRATE_LEVEL[crate.tier])
        end
      end
      if not folded then
        local _, icon = ns.Item(crate.item)
        local favor, favorTip = favorText(crate)
        -- By profession: the tier and the level it needs. Otherwise the profession, in the
        -- tier's colour, so the tier shows when names are in their rarity colour (Options).
        local tierColor = ns.CRATE_COLOR[crate.tier]
        local second
        if sort == "profession" then
          second = ns.Color(tierColor, ns.CRATE_TIERS[crate.tier]) .. ns.Color(GREY, "  Level " .. ns.CRATE_LEVEL[crate.tier])
        else
          second = ns.Color(tierColor, ns.CRATE_SKILL[crate.kind])
        end
        -- The crate's cost is its cheapest material's, so it waits on all of them.
        local scanned = { crate.item }
        for _, bundle in ipairs(crate.bundles) do scanned[#scanned + 1] = bundle.item end
        entries[#entries + 1] = {
          icon = icon,
          item = crate.item,
          key = crate,
          scan = scanned,
          value = crateValue(cost),
          tip = function()
            local tip = "Needs one material below.\n" .. favorTip .. "\n" .. where
            if ns.AuctionHouseOpen() and ns.CanBuy() then
              return tip .. "\n|cff40d040Click: buy, with its cheapest material.|r"
            end
            return tip
          end,
          -- At the auction house: buy crates and their cheapest material (Buy.lua).
          click = function()
            if ns.AuctionHouseOpen() and ns.CanBuy() then ns.BuyForCrate(crate) end
          end,
          rightClick = function() ns.WishCrate(crate) end,
          rightClickTip = "Right-click: add to the wishlist, with its cheapest material.",
          lines = function()
            local lines = { { " " } }
            local now = ns.CrateCost(crate)
            local b = now.cheapest
            if b then
              crateCostLines(lines, crate, now, b,
                ("%d x %s (cheapest)"):format(b.count, ns.Item(b.item, b.name)))
            else
              costLines(lines, { { "Crate", now.crate }, { "Material", nil } })
            end
            return lines
          end,
          cells = {
            itemColored(crate.item, ns.CRATE_COLOR[crate.tier], "Waylaid Crate: " .. crate.name),
            second,
            favor,
            crateCostText(cost, cost),
            cost.cheapest and availableText(crate.item, cost.cheapest.item, cost.cheapest.count) or "",
            ownedText(crate.item),
          },
          sorts = {
            crate.name:lower(),
            sort == "profession" and crate.tier or crate.kind:lower(),
            ns.CrateFavor(crate),
            costSort(crateValue(cost), cost.partial),
            cost.cheapest and availableCount(crate.item, cost.cheapest.item, cost.cheapest.count) or nil,
            ns.AccountHoldings(crate.item).total,
          },
        }
        local bundles = {}
        for _, bundle in ipairs(crate.bundles) do
          if not term or crateHit[crate] or bundleHit[bundle] then bundles[#bundles + 1] = bundle end
        end
        for _, bundle in ipairs(bundles) do
          local name, bundleIcon = ns.Item(bundle.item, bundle.name)
          local label = ("%d x %s"):format(bundle.count, name)
          local have = ns.Count(bundle.item)
          local color = have >= bundle.count and GREEN or (have > 0 and GOLD or GREY)
          local inBags = ns.Color(color, ("%d / %d"):format(have, bundle.count))
          local part = cost.bundles[bundle]
          local cheapest = bundle == cost.cheapest
          -- A click opens the window that fills crates with it and, for a crafted
          -- material, queues its crafting (Craft.lua).
          local crafted = ns.CRATE_CRAFTED[crate.kind] and ns.CanCraft()
          entries[#entries + 1] = {
            icon = bundleIcon,
            item = bundle.item,
            indent = 22,
            key = bundle,
            scan = { crate.item, bundle.item },
            value = part.material and crateValue(part) or nil,
            -- Not the crate's cheapest: faded, so the one to use stands out.
            dim = cost.cheapest ~= nil and not cheapest,
            tip = function()
              if ns.AuctionHouseOpen() and ns.CanBuy() then
                return "|cff40d040Click: buy crates, with this material.|r"
              end
              return crafted and "Click: fill crates with it, or craft it." or "Click: fill crates with it."
            end,
            -- At the auction house: buy crates and this material (Buy.lua).
            click = function()
              if ns.AuctionHouseOpen() and ns.CanBuy() then
                ns.BuyForCrate(crate, bundle)
              else
                ns.Craft(crate, bundle)
              end
            end,
            rightClick = function() ns.WishCrate(crate, bundle) end,
            rightClickTip = "Right-click: add the crate and this material to the wishlist.",
            lines = function()
              local lines = { { " " } }
              local now = ns.CrateCost(crate)
              crateCostLines(lines, crate, now, bundle, label)
              if now.cheapest == bundle then
                lines[#lines + 1] = { ns.Color(GREEN, "The cheapest material for this crate.") }
              elseif now.cheapest then
                local b = now.cheapest
                lines[#lines + 1] = { ns.Color(GREY, ("Cheapest: %d x %s"):format(b.count, ns.Item(b.item, b.name))),
                  ns.Color(GREY, ns.SignedCoins(now.net or now.total)) }
              end
              return lines
            end,
            cells = {
              -- What the bags hold of it: in the second column, else after the name.
              itemColored(bundle.item, nil, label)
                .. (columnHidden("crates", 2, ns.db.showProfession == false) and ("  " .. inBags) or ""),
              inBags,
              "",
              -- A material without a price can't say what filling the crate with it costs.
              part.material and ((cheapest and CHEAPEST or "") .. crateCostText(part, cost))
                or (ns.HasPrices() and ns.Color(GREY, "no price") or ""),
              availableText(crate.item, bundle.item, bundle.count),
              "",
            },
          }
        end
      end
    end
    if term and #entries == 0 then entries[1] = noMatch(term) end
    local headings = {
      "Crate", sort == "profession" and "Tier" or "Profession", "Favor",
      { crateCostHeading(), crateCostTip() },
      { "Available", availableTip("crates", "cheapest material") },
      { "Owned", ownedTip("Crates") },
    }
    local spec = {}
    for i, width in ipairs(CRATE_WIDTHS) do
      spec[i] = { width, headings[i], CRATE_HIDE[i] ~= nil and ns.db[CRATE_HIDE[i]] == false, ALIGN[i] }
    end
    -- A quarter of the hidden width to the first column, as on the writs page.
    local columns, heads, order, key, justify = layout("crates", spec, entries, pages.crates.order, 0.25)
    return entries, columns, nil, heads, order, key, justify
  end,
}

-- Crate or material, in bags, crates it fills.
local FAST_COLUMNS = { 0, 400, 520, 710 }

--- How many crates the bags can fill now, over every kind.
local function fastFills()
  local total = 0
  for _, p in ipairs(ns.FillPlan(ns.Count)) do total = total + p.fills end
  return total
end

pages.fastcraft = {
  title = "Fastcraft",
  footer = "fill",
  build = function()
    -- What the Craft button will fill, by crate and by material.
    local byCrate, byBundle = {}, {}
    for _, p in ipairs(ns.FillPlan(ns.Count)) do
      byCrate[p.crate] = (byCrate[p.crate] or 0) + p.fills
      byBundle[p.bundle] = p.fills
    end
    local entries = {}
    for _, crate in ipairs(ns.crates) do
      local held = ns.Count(crate.item)
      if held > 0 then
        local _, icon = ns.Item(crate.item)
        local fills = byCrate[crate] or 0
        entries[#entries + 1] = {
          icon = icon,
          item = crate.item,
          tip = "Click: fill from this crate down the list, then the ones above.",
          click = function() ns.FillAll(crate) end,
          cells = {
            itemColored(crate.item, ns.CRATE_COLOR[crate.tier], "Waylaid Crate: " .. crate.name),
            tostring(held),
            fills > 0 and ns.Color(fills >= held and GREEN or GOLD, ("%d of %d"):format(fills, held))
              or ns.Color(GREY, "no material in bags"),
          },
        }
        for _, bundle in ipairs(crate.bundles) do
          local have = ns.Count(bundle.item)
          if have > 0 then
            local name, bundleIcon = ns.Item(bundle.item, bundle.name)
            local could = math.floor(have / bundle.count)
            local n = byBundle[bundle]
            local text
            if n then
              text = ns.Color(GREEN, tostring(n))
            elseif could > 0 then
              text = ns.Color(GREY, "not needed")  -- another material fills them all
            else
              text = ns.Color(GREY, ("needs %d"):format(bundle.count))
            end
            entries[#entries + 1] = {
              icon = bundleIcon,
              item = bundle.item,
              indent = 22,
              tip = "Click: fill crates with this one only.",
              click = function() ns.Craft(crate, bundle) end,
              cells = { itemColored(bundle.item, nil, ("%d x %s"):format(bundle.count, name)), tostring(have), text },
            }
          end
        end
      end
    end
    if #entries == 0 then
      entries[1] = { header = "No unfilled crate in the bags." }
    end
    return entries, FAST_COLUMNS, nil, {
      "Crate", "In bags", { "Fills", "Crates the bags can fill now, and with which material." },
    }
  end,
}

-- NPC, location, status, cost.
local STOP_COLUMNS = { 0, 290, 380, 520, 710 }
-- Listing writs (Options): writ, NPC, status, cost.
local TURNIN_WRIT_COLUMNS = { 0, 280, 470, 550, 710 }

--- What a group of writs costs, writ and material, shaped like a writ's cost so the
--- writs page's Cost column shows it: { net, perRep (over all their reputation),
--- partial, old }. The writs not handed in only; `done` when none is. For the breakdown:
--- open (how many), writs and materials (what their priced parts cost), pouches (the coin
--- pouches' average silver, for the writs with a price; net = writs + materials -
--- pouches), noWrit and noMaterial (how many have no price for that part), age (days
--- since the oldest price was seen).
local function writsCost(writs)
  local open = {}
  for _, writ in ipairs(writs) do
    if ns.WritState(writ) ~= "done" then open[#open + 1] = writ end
  end
  local net, rep, priced = 0, 0, false
  local out = { partial = false, old = false, done = #open == 0, open = #open,
    writs = 0, materials = 0, pouches = 0, noWrit = 0, noMaterial = 0 }
  for _, writ in ipairs(open) do
    local cost = ns.WritCost(writ)
    if cost.net then
      net, priced = net + cost.net, true
      out.pouches = out.pouches + cost.pouch
    end
    if cost.writ then out.writs = out.writs + cost.writ else out.noWrit = out.noWrit + 1 end
    if cost.material then
      out.materials = out.materials + cost.material
    else
      out.noMaterial = out.noMaterial + 1
    end
    rep = rep + ns.WRIT_REP[writ.tier]
    out.partial = out.partial or cost.partial
    out.old = out.old or cost.old
    if cost.age and (not out.age or cost.age > out.age) then out.age = cost.age end
  end
  out.rep = rep
  if priced then out.net, out.perRep, out.total = net, net / rep, out.writs + out.materials end
  return out
end

--- Tooltip lines that show how a group's cost (writsCost) is made up: what the writs and
--- their material cost, what the coin pouches give back on average, and the cost left.
local function writsCostLines(cost)
  local lines = { { " " } }
  if cost.done then
    lines[#lines + 1] = { ns.Color(GREY, "All handed in.") }
    return lines
  end
  if not ns.HasPrices() then
    costLines(lines, {})
    return lines
  end
  lines[#lines + 1] = { ns.Color(GOLD, ("%d writ%s open, +%d rep"):format(cost.open,
    cost.open == 1 and "" or "s", cost.rep)) }
  local function part(label, copper, missing)
    lines[#lines + 1] = { "  " .. label, ns.Coins(copper) .. (missing > 0 and ns.Color(ORANGE, " + ?") or "") }
  end
  part("Writs", cost.writs, cost.noWrit)
  part("Materials", cost.materials, cost.noMaterial)
  -- What buying it all costs, before the pouches pay any back.
  lines[#lines + 1] = { ns.Color(GOLD, "Full cost"), ns.Coins(cost.writs + cost.materials)
    .. ((cost.noWrit + cost.noMaterial > 0) and ns.Color(ORANGE, " + ?") or "") }
  if cost.pouches > 0 then
    lines[#lines + 1] = { "  Coin pouches back (average)", ns.Color(GREEN, "-" .. ns.Coins(cost.pouches)) }
  end
  if not cost.net then
    lines[#lines + 1] = { ns.Color(GOLD, "Cost"), ns.Color(GREY, "no price") }
    return lines
  end
  local suffix = cost.partial and ns.Color(ORANGE, " + ?") or ""
  lines[#lines + 1] = { ns.Color(GOLD, "Cost"), ns.SignedCoins(cost.net) .. suffix }
  lines[#lines + 1] = { ns.Color(GOLD, "Cost / " .. ns.ScaleLabel(ns.db.repScale, "rep")),
    ns.SignedCoins(cost.perRep * ns.db.repScale) .. suffix }
  local missing = {}
  if cost.noWrit > 0 then missing[#missing + 1] = ("%d writ%s"):format(cost.noWrit, cost.noWrit == 1 and "" or "s") end
  if cost.noMaterial > 0 then
    missing[#missing + 1] = ("%d material%s"):format(cost.noMaterial, cost.noMaterial == 1 and "" or "s")
  end
  if #missing > 0 then
    lines[#lines + 1] = { ns.Color(ORANGE, "  No price: " .. table.concat(missing, ", ")) }
  end
  if cost.old and cost.age then
    lines[#lines + 1] = { ns.Color(ORANGE, ("  Oldest price %d days old"):format(cost.age)) }
  end
  return lines
end

--- The items a scan prices for some writs: each writ and its material.
local function writItems(writs)
  local items = {}
  for _, writ in ipairs(writs) do
    items[#items + 1] = writ.writItem
    items[#items + 1] = writ.item
  end
  return items
end

pages.turnins = {
  title = "Turn-ins",
  search = true,
  sortKey = "turninSort",
  sorts = { { "name", "By name" }, { "cost", "By cost" }, { "rep", "By rep" } },
  footer = "scan",
  scanScope = "writs",  -- its scan and Cost switch are the writs page's
  -- Its two views have columns of their own (and the writs view's own drag order).
  columnsKey = function() return ns.db.turninRows == "writ" and "turnins:writ" or "turnins" end,
  build = function()
    local entries = {}
    local term = searchTerm()
    local camp = ns.Camp()
    if camp and (not term or matches(term, "Waylaid Crates", camp.name, camp.zone)) then
      entries[#entries + 1] = { header = "Waylaid Crates" }
      entries[#entries + 1] = {
        icon = "Interface/Icons/INV_Crate_01",
        flat = true,
        tip = camp.faction .. "\nClick: map.",
        cells = { camp.name .. ns.Color(GREY, "  " .. camp.zone), ("%.1f, %.1f"):format(camp.x, camp.y),
          "All crates", "" },
        click = function() ns.OpenMap(camp.map) end,
      }
    end
    -- Writ turn-ins, a continent at a time, then a zone at a time: by name, cheapest
    -- first (as the Cost switch has it), or most reputation still open first (cheaper
    -- first among equals), the zones within their continent and the recipients within
    -- their zone. Whatever is all handed in goes last: zones, recipients and writs.
    local byCost, byRep = ns.db.turninSort == "cost", ns.db.turninSort == "rep"
    local byWrit = ns.db.turninRows == "writ"
    -- The writs this character left out (the X at a row's end): not in a cost, a zone's
    -- or an NPC's purchase, or its wishlist entry.
    local skipped = turninSkipped()
    local function active(writs)
      local out = {}
      for _, writ in ipairs(writs) do
        if not skipped[writ.quest] then out[#out + 1] = writ end
      end
      return out
    end
    --- The same NPC with only the writs not left out, for buying.
    local function activeStop(stop) return { npc = stop.npc, writs = stop.active } end
    local zones, byKey = {}, {}
    for _, stop in ipairs(ns.Stops()) do
      stop.continent = ns.Continent(stop.npc.map)
      stop.active = active(stop.writs)
      stop.cost = writsCost(stop.active)
      local key = stop.continent .. ":" .. stop.npc.zone
      local zone = byKey[key]
      if not zone then
        zone = { continent = stop.continent, name = stop.npc.zone, stops = {}, writs = {}, open = 0 }
        byKey[key] = zone
        zones[#zones + 1] = zone
      end
      zone.stops[#zone.stops + 1] = stop
      zone.open = zone.open + stop.open
      for _, writ in ipairs(stop.writs) do zone.writs[#zone.writs + 1] = writ end
    end
    for _, zone in ipairs(zones) do
      zone.active = active(zone.writs)
      zone.cost = writsCost(zone.active)
      zone.activeStops = {}
      for _, stop in ipairs(zone.stops) do
        if #stop.active > 0 then zone.activeStops[#zone.activeStops + 1] = activeStop(stop) end
      end
    end
    --- By cost: whole prices first, then those missing a part, no price, all handed in.
    local function cheaper(x, y)
      local rx, ry = x.done and 4 or costRank(x), y.done and 4 or costRank(y)
      if rx ~= ry then return rx < ry end
      local a, b = writValue(x), writValue(y)
      if a and b and a ~= b then return a < b end
      return nil
    end
    --- By rep: the most reputation from the writs still open first, then by cost.
    local function moreRep(x, y)
      if x.rep ~= y.rep then return x.rep > y.rep end
      return cheaper(x, y)
    end
    local order = (byCost and cheaper) or (byRep and moreRep) or nil
    table.sort(zones, function(x, y)
      if x.continent ~= y.continent then
        -- Whatever the game can't place goes last.
        if x.continent == "Elsewhere" then return false end
        if y.continent == "Elsewhere" then return true end
        return x.continent < y.continent
      end
      if (x.open == 0) ~= (y.open == 0) then return y.open == 0 end
      if order then
        local first = order(x.cost, y.cost)
        if first ~= nil then return first end
      end
      return x.name < y.name
    end)
    for _, zone in ipairs(zones) do
      table.sort(zone.stops, function(x, y)
        if (x.open == 0) ~= (y.open == 0) then return y.open == 0 end
        if order then
          local first = order(x.cost, y.cost)
          if first ~= nil then return first end
        end
        return x.npc.name < y.npc.name
      end)
    end
    -- Searched: a zone whose name or continent matches shows all its recipients; otherwise
    -- the recipients whose name, or one of whose writs or materials, matches. The zone's
    -- header still counts, prices and buys for the whole zone.
    local function stopHit(stop)
      if matches(term, stop.npc.name) then return true end
      for _, writ in ipairs(stop.writs) do
        if matches(term, writ.name, ns.Item(writ.item, writ.name), writ.profession) then return true end
      end
      return false
    end
    local continent
    for _, zone in ipairs(zones) do
      local stops = zone.stops
      if term and not matches(term, zone.name, zone.continent) then
        stops = {}
        for _, stop in ipairs(zone.stops) do
          if stopHit(stop) then stops[#stops + 1] = stop end
        end
      end
      if #stops > 0 then
        if zone.continent ~= continent then
          continent = zone.continent
          entries[#entries + 1] = { header = "Craftsman's Writs: " .. continent }
        end
        -- A quiet header that doesn't fold; at the auction house it buys for all the
        -- zone's recipients (Buy.lua).
        local cost = zone.cost
        local left = #zone.writs - #zone.active
        local allLeft = #zone.active == 0
        entries[#entries + 1] = {
          header = zone.name,
          minor = true,
          indent = 16,
          sub = ("%d NPC%s, %d of %d open, +%d rep%s"):format(#zone.stops, #zone.stops == 1 and "" or "s",
            zone.open, #zone.writs, cost.rep, left > 0 and (", %d left out"):format(left) or ""),
          right = allLeft and ns.Color(GREY, "Left out") or cost.done and ns.Color(GREY, "Done") or costText(cost),
          key = "zone:" .. zone.continent .. ":" .. zone.name,
          scan = writItems(zone.writs),
          value = not cost.done and writValue(cost) or nil,
          tip = function()
            if ns.AuctionHouseOpen() and ns.CanBuy() and cost.open > 0 then
              return zone.name .. "\n|cff40d040Click: buy the writs still open here and their material"
                .. (left > 0 and ", but those left out" or "") .. ".|r"
            end
            return zone.name
          end,
          -- How the zone's cost is made up, worked out at the hover.
          lines = function() return writsCostLines(writsCost(zone.active)) end,
          click = function()
            if ns.AuctionHouseOpen() and ns.CanBuy() and cost.open > 0 then
              ns.BuyForStops(zone.activeStops, zone.name)
            end
          end,
          rightClick = function() if #zone.active > 0 then ns.WishWrits(zone.active, zone.name) end end,
          rightClickTip = "Right-click: add the zone's writs and their material to the wishlist.",
        }
        if byWrit then
          -- Each writ the shown NPCs take, with its NPC: the zone's sort, then by name.
          -- Searched, a writ shows when the zone, its NPC or the writ matches.
          local zoneHit = not term or matches(term, zone.name, zone.continent)
          local rows = {}
          for _, stop in ipairs(stops) do
            local npcHit = zoneHit or matches(term, stop.npc.name)
            for _, writ in ipairs(stop.writs) do
              if npcHit or matches(term, writ.name, ns.Item(writ.item, writ.name), writ.profession) then
                rows[#rows + 1] = { writ = writ, npc = stop.npc, cost = writsCost({ writ }),
                  done = ns.WritState(writ) == "done" }
              end
            end
          end
          table.sort(rows, function(x, y)
            if x.done ~= y.done then return y.done end
            if order then
              local first = order(x.cost, y.cost)
              if first ~= nil then return first end
            end
            if x.writ.name ~= y.writ.name then return x.writ.name < y.writ.name end
            return x.npc.name < y.npc.name
          end)
          for _, row in ipairs(rows) do
            local writ, npc = row.writ, row.npc
            -- The writs page's row (its tooltip, click and right-click), in this page's columns.
            local e = writEntry(writ, "level", ns.WritCost(writ))
            local state = ns.WritState(writ)
            local out = skipped[writ.quest] == true
            e.indent, e.flat = 16, true
            e.cells = {
              e.cells[1],
              npc.name,
              state == "open" and "Open" or STATE_TEXT[state],
              out and ns.Color(GREY, "Left out") or row.cost.done and "" or costText(row.cost),
            }
            e.sorts = {
              e.sorts[1], npc.name:lower(), STATE_ORDER[state],
              not out and not row.cost.done and costSort(writValue(row.cost), row.cost.partial) or nil,
            }
            e.dim = out
            e.tint = out and LEFT_OUT or nil
            e.cross = function()
              skipped[writ.quest] = (not out) or nil
              refresh()
            end
            e.crossTip = out and "Count this writ again in the zone's cost, its buying and its wishlist."
              or "Leave this writ out of the zone's cost, of buying the zone, and of adding the zone to the wishlist."
            entries[#entries + 1] = e
          end
        else
          for _, stop in ipairs(stops) do
            local npc = stop.npc
            local names = {}
            for _, writ in ipairs(stop.writs) do
              local state = ns.WritState(writ)
              local value = state ~= "done" and writValue(ns.WritCost(writ))
              names[#names + 1] = ns.Color(ns.WRIT_COLOR[writ.tier], writ.name)
                .. (state == "done" and ns.Color(GREY, " (done)") or "")
                .. (value and ("  " .. ns.SignedCoins(value)) or "")
            end
            local status
            if stop.open == 0 then
              status = ns.Color(GREY, "Done")
            elseif stop.held > 0 then
              -- Of the writs still open: green when the bags hold them all, yellow while
              -- some are still missing.
              status = ns.Color(stop.held >= stop.open and GREEN or GOLD,
                ("%d of %d in bags"):format(stop.held, stop.open))
            else
              status = ("%d of %d open"):format(stop.open, #stop.writs)
            end
            local stopCost = stop.cost
            local out = #stop.active == 0
            local tip = npc.name .. "\n" .. table.concat(names, "\n")
            entries[#entries + 1] = {
              icon = "Interface/Icons/INV_Misc_Note_01",
              indent = 16,
              flat = true,
              key = "npc:" .. npc.id,
              scan = writItems(stop.writs),
              value = not stopCost.done and writValue(stopCost) or nil,
              tip = function()
                if ns.AuctionHouseOpen() and ns.CanBuy() then
                  return tip .. "\n|cff40d040Click: buy the writs still open and their material.|r"
                end
                return tip .. "\nClick: map."
              end,
              cells = { npc.name, ("%.1f, %.1f"):format(npc.x, npc.y), status,
                out and ns.Color(GREY, "Left out") or stopCost.done and "" or costText(stopCost) },
              sorts = { npc.name:lower(), npc.x * 1000 + npc.y, stop.open > 0 and -stop.held or 1,
                not out and not stopCost.done and costSort(writValue(stopCost), stopCost.partial) or nil },
              dim = out,
              tint = out and LEFT_OUT or nil,
              -- At the auction house: buy this recipient's writs and material (Buy.lua), but
              -- those left out.
              click = function()
                if ns.AuctionHouseOpen() and ns.CanBuy() then
                  if not out then ns.BuyForStop(activeStop(stop)) end
                else
                  ns.OpenMap(npc.map)
                end
              end,
              rightClick = function() if not out then ns.WishWrits(stop.active, npc.name) end end,
              -- The X: leave all of this NPC's writs out, or count them all again.
              cross = function()
                for _, writ in ipairs(stop.writs) do skipped[writ.quest] = (not out) or nil end
                refresh()
              end,
              crossTip = out and "Count this NPC's writs again in the zone's cost, its buying and its wishlist."
                or "Leave this NPC's writs out of the zone's cost, of buying the zone, and of adding the zone to the wishlist.",
              rightClickTip = "Right-click: add these writs and their material to the wishlist.",
            }
          end
        end
      end
    end
    if term and #entries == 0 then entries[1] = noMatch(term) end
    local known, total = ns.KnownTurnIns()
    local mapTip = ("On the world map (/pwc map). Known turn-ins: %d of %d."):format(known, total)
    if byWrit then
      return entries, TURNIN_WRIT_COLUMNS, nil, {
        { "Writ", "Each zone's writs (Options: Turn-ins). " .. mapTip }, "NPC", "Status",
        { writCostHeading(), writCostTip() },
      }
    end
    return entries, STOP_COLUMNS, nil, {
      { "NPC", mapTip },
      "Location", "Status",
      { writCostHeading(), "The writs not handed in yet.\n" .. writCostTip() },
    }
  end,
}

local REWARD_COLUMNS = { 0, 300, 420, 600, 710 }

--- A reward's price: money, then other costs ("5 Merchant's Favor").
local function rewardCost(item)
  local parts = {}
  if item.price and item.price > 0 then parts[#parts + 1] = ns.Coins(item.price) end
  for _, c in ipairs(item.costs or {}) do
    local icon = c.icon and ("|T%s:0|t "):format(tostring(c.icon)) or ""
    parts[#parts + 1] = ("%s%d %s"):format(icon, c.value, c.name)
  end
  return #parts > 0 and table.concat(parts, ", ") or ns.Color(GREY, "Free")
end

-- Recipes are item class 9; their subclass is the profession. Icons by subclass.
local RECIPE_CLASS = 9
local PROFESSION_ICON = {
  [1] = "Interface/Icons/Trade_LeatherWorking", [2] = "Interface/Icons/Trade_Tailoring",
  [3] = "Interface/Icons/Trade_Engineering", [4] = "Interface/Icons/Trade_BlackSmithing",
  [5] = "Interface/Icons/INV_Misc_Food_15", [6] = "Interface/Icons/Trade_Alchemy",
  [7] = "Interface/Icons/Spell_Holy_SealOfSacrifice", [8] = "Interface/Icons/Trade_Engraving",
  [9] = "Interface/Icons/Trade_Fishing", [10] = "Interface/Icons/INV_Misc_Gem_01",
}
-- The names, for a client that gives none (the game's own are in the player's language).
local PROFESSION_NAME = {
  "Leatherworking", "Tailoring", "Engineering", "Blacksmithing", "Cooking", "Alchemy",
  "First Aid", "Enchanting", "Fishing", "Jewelcrafting",
}
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
-- The heading icon of a quartermaster that sells no recipes ("Misc").
local MISC_ICON = "Interface/Icons/INV_Misc_Bag_10"

--- The profession a quartermaster's shop is for: its name and icon, going by the recipes
--- it sells (the game knows an item's kind without asking the server). nil for a shop
--- with no recipes.
local function shopProfession(shop)
  if not GetItemInfoInstant then return nil end
  local count, name, best = {}, {}, nil
  for _, item in ipairs(shop.items) do
    local _, _, subType, _, _, class, subclass = GetItemInfoInstant(item.id)
    if class == RECIPE_CLASS and subclass and PROFESSION_ICON[subclass] then
      count[subclass] = (count[subclass] or 0) + 1
      name[subclass] = subType
      if not best or count[subclass] > count[best] then best = subclass end
    end
  end
  if not best then return nil end
  return name[best] or PROFESSION_NAME[best], PROFESSION_ICON[best]
end

--- The Merchant's Favor a reward costs, or nil when it costs none.
local function favorCost(item)
  local total
  for _, c in ipairs(item.costs or {}) do
    if type(c.name) == "string" and c.name:find("Favor") then total = (total or 0) + c.value end
  end
  return total
end

-- "Requires %s (%d)" as a pattern capturing the skill and the level.
local REQUIRES_SKILL = "^" .. (ITEM_MIN_SKILL or "Requires %s (%d)")
  :gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)") .. "$"

local skillTip
--- An item's tooltip lines, as text; empty while the game has no data for it yet.
local function itemLines(id)
  local out = {}
  if C_TooltipInfo and C_TooltipInfo.GetItemByID then
    local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
    for _, line in ipairs(ok and type(data) == "table" and data.lines or {}) do
      if type(line.leftText) == "string" then out[#out + 1] = line.leftText end
    end
    if #out > 0 then return out end
  end
  if not skillTip then
    skillTip = CreateFrame("GameTooltip", "PuggerWaylaidCompanionSkillTip", nil, "GameTooltipTemplate")
  end
  skillTip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
  skillTip:ClearLines()
  skillTip:SetItemByID(id)
  for i = 1, skillTip:NumLines() do
    local left = _G["PuggerWaylaidCompanionSkillTipTextLeft" .. i]
    local text = left and left:GetText()
    if type(text) == "string" then out[#out + 1] = text end
  end
  skillTip:Hide()
  return out
end

local skills = {}
--- The skill a recipe needs in its profession ("Requires Alchemy (65)": 65), or nil while
--- unknown. A recipe's tooltip shows what it makes too, which can need the same skill, so
--- the highest is the recipe's own. Kept once known.
local function recipeSkill(id, profession)
  if skills[id] ~= nil then return skills[id] or nil end
  if not profession then return nil end
  local best
  for _, text in ipairs(itemLines(id)) do
    local skill, level = text:match(REQUIRES_SKILL)
    level = tonumber(level)
    if skill == profession and level and (not best or level > best) then best = level end
  end
  -- None, once the game has the item: false, so it isn't read again.
  if best or (GetItemInfo and GetItemInfo(id)) then skills[id] = best or false end
  return best
end

local KNOWN = ITEM_SPELL_KNOWN or "Already known"
local known, checkedAt = {}, {}
-- A recipe whose tooltip didn't say "Already known" is looked at again after this long:
-- the tooltip can be read before the game has sent all of the item.
local RECHECK = 30
--- Whether the character already knows what an item teaches: the recipe is in its
--- profession window (Rewards.lua), or the item's tooltip says "Already known". A yes is
--- kept until the character learns something (below).
local function learned(id, name)
  if ns.KnowsRecipe and ns.KnowsRecipe(name) then return true end
  if known[id] then return true end
  local now = GetTime and GetTime() or 0
  if checkedAt[id] and now - checkedAt[id] < RECHECK then return false end
  local found = false
  for _, text in ipairs(itemLines(id)) do
    if text == KNOWN then found = true break end
  end
  if found then known[id] = true else checkedAt[id] = now end
  return found
end

-- "You have learned how to create a new item: %s." as a pattern.
local LEARN_RECIPE = "^" .. (ERR_LEARN_RECIPE_S or "You have learned how to create a new item: %s.")
  :gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", ".+") .. "$"
local learnEvents = CreateFrame("Frame")
for _, event in ipairs({ "NEW_RECIPE_LEARNED", "LEARNED_SPELL_IN_TAB", "SKILL_LINES_CHANGED", "CHAT_MSG_SYSTEM" }) do
  pcall(learnEvents.RegisterEvent, learnEvents, event)
end
learnEvents:SetScript("OnEvent", function(_, event, text)
  -- In combat the chat text comes as a secret: skip it, the other events still clear the cache.
  text = ns.Readable(text)
  if event == "CHAT_MSG_SYSTEM" and not (type(text) == "string" and text:find(LEARN_RECIPE)) then return end
  if next(known) or next(checkedAt) then
    known, checkedAt = {}, {}
    ns.Changed()
  end
end)

--- The character's professions and their skill: { ["Alchemy"] = 225 }, by the names the
--- game gives (the same as a recipe's item subtype).
local function professionSkills()
  local out = {}
  if GetNumSkillLines and GetSkillLineInfo then
    local ok, n = pcall(GetNumSkillLines)
    for i = 1, (ok and tonumber(n)) or 0 do
      local name, isHeader, _, rank = GetSkillLineInfo(i)
      if type(name) == "string" and not isHeader and tonumber(rank) then out[name] = tonumber(rank) end
    end
  end
  if next(out) == nil and GetProfessions and GetProfessionInfo then
    for _, index in pairs({ GetProfessions() }) do
      local name, _, rank = GetProfessionInfo(index)
      if type(name) == "string" and tonumber(rank) then out[name] = tonumber(rank) end
    end
  end
  return out
end

local PACK_KODO = 262766
local FAVOR_ICON = 135725

--- Whether the character has an item, in its bags or bank.
local function holds(id)
  return GetItemCount and (GetItemCount(id, true) or 0) > 0
end

--- The writs this character left out on the Turn-ins page (the X at a row's end):
--- { [quest] = true }.
function turninSkipped()
  local key = ns.Character()
  ns.db.turninSkip[key] = ns.db.turninSkip[key] or {}
  return ns.db.turninSkip[key]
end

--- What this character ignores in the favor needed (a right-click on its row): recipes
--- and the Pack Kodo by item, the certifications as one: { [item id or "certifications"]
--- = true }.
local function favorSkipped()
  local key = ns.Character()
  ns.db.favorSkip[key] = ns.db.favorSkip[key] or {}
  return ns.db.favorSkip[key]
end

--- The Merchant's Favor the character still needs, below the shops: the recipes it has
--- the skill for and hasn't learned, by profession, each profession folding open to list
--- them; the certifications of its professions it neither holds nor knows; and the Pack
--- Kodo. A recipe right-clicked in a list, the certifications or the Kodo right-clicked,
--- are ignored, not counted and listed last, until right-clicked again.
local function favorSummary(shops)
  local skills = professionSkills()
  local skipped = favorSkipped()
  local recipes, certs, kodo = {}, { favor = 0, names = {} }, nil
  for _, s in ipairs(shops) do
    local skill = s.profession and skills[s.profession]
    for _, item in ipairs(s.shop.items) do
      local favor = favorCost(item)
      if favor then
        local name = ns.Item(item.id, item.name)
        local class = GetItemInfoInstant and select(6, GetItemInfoInstant(item.id))
        if item.id == PACK_KODO then
          kodo = { item = item, favor = favor, done = learned(item.id, name) or holds(item.id) }
        elseif skill and class == RECIPE_CLASS then
          local p = recipes[s.profession] or { profession = s.profession, icon = s.icon, favor = 0, count = 0,
            unknown = 0, skipped = 0, items = {} }
          recipes[s.profession] = p
          local needs = recipeSkill(item.id, s.profession)
          if not learned(item.id, name) then
            if not needs then
              p.unknown = p.unknown + 1
            elseif needs <= skill then
              p.items[#p.items + 1] = { item = item, name = name, favor = favor, skill = needs }
              if skipped[item.id] then
                p.skipped = p.skipped + 1
              else
                p.favor, p.count = p.favor + favor, p.count + 1
              end
            end
          end
        elseif skill and not (learned(item.id, name) or holds(item.id)) then
          certs.favor = certs.favor + favor
          certs.names[#certs.names + 1] = s.profession
        end
      end
    end
  end
  local list = {}
  for _, p in pairs(recipes) do list[#list + 1] = p end
  table.sort(list, function(a, b) return a.profession < b.profession end)
  if #list == 0 and not kodo then return {} end

  local function favorText(n, unknown)
    return ("|T%d:0|t %d Merchant's Favor"):format(FAVOR_ICON, n) .. ((unknown or 0) > 0 and " + ?" or "")
  end
  local certsIgnored, kodoIgnored = skipped.certifications == true, kodo and skipped[kodo.item.id] == true
  local total, unknown = (certsIgnored and 0 or certs.favor)
    + ((kodo and not kodo.done and not kodoIgnored) and kodo.favor or 0), 0
  for _, p in ipairs(list) do total, unknown = total + p.favor, unknown + p.unknown end
  local out = {}
  -- The total on the right, written as the rows below write theirs.
  local header, folded = groupHeader("rewards", "favor", "summary", "Merchant's Favor still needed")
  header.right, header.rightCell = favorText(total, unknown), true
  out[1] = header
  if folded then return out end
  for _, p in ipairs(list) do
    local status = p.count > 0 and ("%d recipe%s"):format(p.count, p.count == 1 and "" or "s")
      or (p.skipped > 0 and "") or (p.unknown == 0 and CHEAPEST .. ns.Color(GREEN, "All learned"))
      or ns.Color(GREY, "Loading")
    if p.skipped > 0 then
      status = status .. ns.Color(GREY, ("%s%d ignored"):format(p.count > 0 and ", " or "", p.skipped))
    end
    -- Folded until clicked open, remembered as the groups are.
    local foldKey = "rewards:favorlist:" .. p.profession
    local folded
    if #p.items > 0 then folded = ns.db.collapsed[foldKey] ~= false end
    out[#out + 1] = {
      icon = p.icon,
      tip = ("%s recipes you have the skill for (%d) and haven't learned."):format(p.profession, skills[p.profession])
        .. (p.unknown > 0 and ("\n%d not read yet: + ?"):format(p.unknown) or "")
        .. (#p.items > 0 and ("\nClick: %s the list. Right-click a recipe in it to ignore it."):format(
          folded and "show" or "hide") or ""),
      cells = { p.profession .. " recipes", "", favorText(p.favor, p.unknown), status },
      folded = folded,
      click = folded ~= nil and function()
        ns.db.collapsed[foldKey] = not folded
        refresh()
      end or nil,
    }
    if folded == false then
      -- Ignored recipes last.
      table.sort(p.items, function(a, b)
        local x, y = skipped[a.item.id] == true, skipped[b.item.id] == true
        if x ~= y then return y end
        if a.favor ~= b.favor then return a.favor < b.favor end
        if a.skill ~= b.skill then return a.skill < b.skill end
        return a.name < b.name
      end)
      for _, r in ipairs(p.items) do
        local ignored = skipped[r.item.id]
        local name, icon = r.name, select(2, ns.Item(r.item.id, r.item.name))
        local quality = GetItemInfo and select(3, GetItemInfo(r.item.id))
        local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        if ignored then
          name = ns.Color(GREY, name)
        elseif color and color.hex then
          name = color.hex .. name .. "|r"
        end
        name = name .. ns.Color(GREY, (" (%d)"):format(r.skill))
        local cost = favorText(r.favor)
        out[#out + 1] = {
          icon = icon or r.item.icon,
          item = r.item.id,
          indent = 16,
          cells = {
            name,
            r.item.standing and ns.StandingName(r.item.standing) or ns.Color(GREY, "None"),
            ignored and ns.Color(GREY, cost) or cost,
            ignored and ns.Color(GREY, "Ignored") or "",
          },
          -- Not the wishlist's click: a plain right-click, whatever that option says.
          plainRightClick = true,
          rightClick = function()
            skipped[r.item.id] = (not ignored) or nil
            refresh()
          end,
          rightClickTip = ignored and "Right-click: count it in the favor needed again."
            or "Right-click: ignore it in the favor needed.",
        }
      end
    end
  end
  --- A right-click on a row with favor still to pay: ignore it, or count it again.
  local function ignorable(entry, key, ignored)
    entry.plainRightClick = true
    entry.rightClick = function()
      skipped[key] = (not ignored) or nil
      refresh()
    end
    entry.rightClickTip = ignored and "Right-click: count it in the favor needed again."
      or "Right-click: ignore it in the favor needed."
    if ignored then
      entry.cells[3] = ns.Color(GREY, entry.cells[3])
      entry.cells[4] = ns.Color(GREY, "Ignored")
    end
    return entry
  end
  -- The certifications and the Kodo, an ignored one after the other.
  local rest = {}
  if #list > 0 then
    table.sort(certs.names)
    local entry = {
      icon = "Interface/Icons/INV_Misc_Note_01",
      tip = "The certifications of your professions you don't have.",
      cells = {
        "Certifications", "", favorText(certs.favor),
        #certs.names > 0 and table.concat(certs.names, ", ") or (CHEAPEST .. ns.Color(GREEN, "All held")),
      },
    }
    if #certs.names > 0 then ignorable(entry, "certifications", certsIgnored) end
    rest[#rest + 1] = { entry = entry, last = #certs.names > 0 and certsIgnored }
  end
  if kodo then
    local name, icon = ns.Item(kodo.item.id, kodo.item.name)
    local entry = {
      icon = icon or kodo.item.icon,
      item = kodo.item.id,
      cells = {
        kodoIgnored and not kodo.done and ns.Color(GREY, name) or name,
        kodo.item.standing and ns.StandingName(kodo.item.standing) or "",
        favorText(kodo.done and 0 or kodo.favor),
        kodo.done and (CHEAPEST .. ns.Color(GREEN, "Learned")) or "",
      },
    }
    if not kodo.done then ignorable(entry, kodo.item.id, kodoIgnored) end
    rest[#rest + 1] = { entry = entry, last = not kodo.done and kodoIgnored }
  end
  for _, last in ipairs({ false, true }) do
    for _, r in ipairs(rest) do
      if (r.last == true) == last then out[#out + 1] = r.entry end
    end
  end
  return out
end

pages.rewards = {
  title = "Rewards",
  search = true,
  build = function()
    local saved, rep = ns.Rewards()
    local headings = { "Item", "Standing", "Cost", "Status" }
    if not rep then return {}, REWARD_COLUMNS, "Faction unknown.", headings end
    if not saved then
      return {}, REWARD_COLUMNS, "Not seen yet. Open each quartermaster's shop once.", headings
    end
    -- One group per quartermaster, under its profession ("Misc" when it sells no
    -- recipes, after the professions): what it sells for Merchant's Favor, cheapest
    -- first and then by the skill the recipe needs, and below it, folded, the rest.
    local shops = {}
    for key, shop in pairs(saved) do
      local profession, icon = shopProfession(shop)
      shops[#shops + 1] = { key = key, shop = shop, profession = profession, icon = icon }
    end
    table.sort(shops, function(a, b)
      if (a.profession == nil) ~= (b.profession == nil) then return a.profession ~= nil end
      local x, y = a.profession or a.shop.npc or "", b.profession or b.shop.npc or ""
      if x ~= y then return x < y end
      return (a.shop.npc or "") < (b.shop.npc or "")
    end)
    local entries = {}
    -- Searched: a shop whose profession or quartermaster matches shows all it sells;
    -- otherwise the items that match, if any.
    local term = searchTerm()
    for _, s in ipairs(shops) do
      local items = s.shop.items
      if term and not matches(term, s.profession or "Misc", s.shop.npc) then
        items = {}
        for _, item in ipairs(s.shop.items) do
          if matches(term, ns.Item(item.id, item.name)) then items[#items + 1] = item end
        end
      end
      if #items > 0 then
        local title = ("|T%s:16:16|t %s"):format(s.icon or MISC_ICON, s.profession or "Misc")
        local header, folded = groupHeader("rewards", "npc", s.key, title, nil, nil,
          ("(%d)"):format(#items))
        -- The quartermaster on the right, a shop without recipes ("Misc") too.
        header.right = s.shop.npc
        header.portrait = type(s.key) == "number" and s.key or nil
        entries[#entries + 1] = header
        if not folded then
          local forFavor, other, info = {}, {}, {}
          for _, item in ipairs(items) do
            local name = ns.Item(item.id, item.name)
            info[item] = { name = name, favor = favorCost(item), skill = recipeSkill(item.id, s.profession) }
            table.insert(info[item].favor and forFavor or other, item)
          end
          -- Unknown amounts and skills (the game has not sent the item yet) last.
          local function order(a, b)
            local x, y = info[a], info[b]
            if x.favor ~= y.favor then return (x.favor or math.huge) < (y.favor or math.huge) end
            if x.skill ~= y.skill then return (x.skill or math.huge) < (y.skill or math.huge) end
            return x.name < y.name
          end
          table.sort(forFavor, order)
          table.sort(other, order)
          local function add(item)
            local name, icon = info[item].name, select(2, ns.Item(item.id, item.name))
            local quality = GetItemInfo and select(3, GetItemInfo(item.id))
            local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
            if color and color.hex then name = color.hex .. name .. "|r" end
            if (item.quantity or 1) > 1 then name = item.quantity .. " x " .. name end
            if info[item].skill then name = name .. ns.Color(GREY, (" (%d)"):format(info[item].skill)) end
            local open = not item.standing or rep.standing >= item.standing
            entries[#entries + 1] = {
              icon = icon or item.icon,
              item = item.id,
              cells = {
                name,
                item.standing and ns.StandingName(item.standing) or ns.Color(GREY, "None"),
                rewardCost(item),
                (learned(item.id, info[item].name) and CHEAPEST .. ns.Color(GREEN, "Learned"))
                  or (open and ns.Color(GREEN, "Available")) or ns.Color(GREY, "Locked"),
              },
            }
          end
          for _, item in ipairs(forFavor) do add(item) end
          if #other > 0 then
            local sub, subFolded = groupHeader("rewards", "other", s.key,
              "Not for Merchant's Favor", true, GREY, ("(%d)"):format(#other))
            sub.indent = 16
            entries[#entries + 1] = sub
            if not subFolded then
              for _, item in ipairs(other) do add(item) end
            end
          end
        end
      end
    end
    if term and #entries == 0 then entries[1] = noMatch(term) end
    if not term then
      for _, entry in ipairs(favorSummary(shops)) do entries[#entries + 1] = entry end
    end
    local note = ("%d quartermaster%s seen. Open another's shop to add it.")
      :format(#shops, #shops == 1 and "" or "s")
    return entries, REWARD_COLUMNS, note, headings
  end,
}

-- Item, wanted, bags, bank, mail, missing.
local WISH_COLUMNS = { 0, 330, 406, 482, 558, 634, 710 }
local WISH_GROUPS = { { "writ", "Writs" }, { "crate", "Crates" }, { "material", "Materials" } }

pages.wishlist = {
  title = "Wishlist",
  target = true,  -- the character picker at the top right
  search = true,
  footer = "wish",  -- Buy missing, Mail available and Clear
  build = function()
    local term = searchTerm()
    local target = ns.WishTarget()
    local wanted = ns.Wishlist()
    -- What each item on it is: a writ (by its writ item), a crate or a material.
    local writOf, crateOf, names = {}, {}, {}
    for _, writ in ipairs(ns.writs) do
      if not writOf[writ.writItem] or ns.ForPlayer(writ) then writOf[writ.writItem] = writ end
      names[writ.item] = names[writ.item] or writ.name
    end
    for _, crate in ipairs(ns.crates) do
      crateOf[crate.item] = crate
      for _, bundle in ipairs(crate.bundles) do names[bundle.item] = names[bundle.item] or bundle.name end
    end
    local rows = { writ = {}, crate = {}, material = {} }
    for id, count in pairs(wanted) do
      local writ, crate = writOf[id], crateOf[id]
      local row = { id = id, count = count, writ = writ, crate = crate, profession = writ and writ.profession }
      if writ then
        row.kind, row.tier, row.name = "writ", writ.tier, writ.name
        row.label = ns.Color(ns.WRIT_COLOR[writ.tier], "Writ: " .. writ.name)
      elseif crate then
        row.kind, row.tier, row.name = "crate", crate.tier, crate.name
        row.label = itemColored(id, ns.CRATE_COLOR[crate.tier], "Waylaid Crate: " .. crate.name)
      else
        row.kind, row.tier = "material", 0
        row.name = ns.Item(id, names[id])
        row.label = itemColored(id, nil, row.name)
      end
      if not term or matches(term, row.name, row.label, row.profession, crate and crate.kind) then
        table.insert(rows[row.kind], row)
      end
    end
    local entries = {}
    local who = ns.ShownName(target)
    local doneWish, usedWish = ns.WishDone(target)
    for _, group in ipairs(WISH_GROUPS) do
      local items = rows[group[1]]
      table.sort(items, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        return a.name < b.name
      end)
      if #items > 0 then
        local head = groupHeader("wishlist", "items", group[1], group[2])
        entries[#entries + 1] = head
        local nReady, nDone = 0, 0
        for _, row in ipairs(items) do
          -- Done once the target has handed in the writ (its material with it); Ready
          -- once the bags and bank hold enough; enough only with the mailbox counted:
          -- Mailbox, in yellow. A material shared with a writ handed in still needs what
          -- the rest of the list wants.
          local held = ns.CharacterHoldings(target, row.id)
          local need = row.count - (usedWish[row.id] or 0)
          local missing = math.max(0, need - held.total)
          local done = doneWish[row.id]
          local ready = not done and held.bags + held.bank >= need
          if done then nDone = nDone + 1 elseif ready then nReady = nReady + 1 end
          local _, icon = ns.Item(row.id, row.name)
          local function count(n) return n > 0 and tostring(n) or ns.Color(GREY, "0") end
          if not head.folded then
            local tips = {}
            if not held.mailSeen then tips[#tips + 1] = who .. "'s mailbox hasn't been opened with the addon yet." end
            entries[#entries + 1] = {
              icon = icon,
              item = row.id,
              cells = {
                row.label,
                tostring(row.count),
                count(held.bags),
                count(held.bank),
                held.mailSeen and count(held.mail) or ns.Color(GREY, "?"),
                (done and (ns.Color(GREY, "Done") .. " " .. TICK))
                  or (ready and ns.Color(GREEN, "Ready"))
                  or (missing == 0 and ns.Color(GOLD, "Mailbox"))
                  or ns.Color(held.total > 0 and GOLD or ORANGE, tostring(missing)),
              },
              tip = tips[1] and table.concat(tips, "\n") or nil,
              -- One off: a writ or crate with its material, a material on its own.
              rightClick = function() ns.WishRemove(row.id) end,
              rightClickTip = row.kind == "material" and "Right-click: take one off the wishlist."
                or "Right-click: take one off the wishlist, with its material.",
            }
          end
        end
        head.right = nDone > 0 and ("%d ready, %d done / %d"):format(nReady, nDone, #items)
          or ("%d / %d ready"):format(nReady, #items)
      end
    end
    if term and #entries == 0 and next(wanted) then
      entries[1] = noMatch(term)
    elseif #entries == 0 then
      entries[1] = { header = ns.Color(GREY, "Nothing on the wishlist.") }
      entries[2] = { header = ns.Color(GREY,
        "Right-click a writ, a crate or its material, a turn-in NPC or a zone to add it.") }
    end
    return entries, WISH_COLUMNS, nil, {
      "Item", "Wanted", "Bags", "Bank", "Mail",
      { "Missing", "Wanted less what the character has in its bags, bank and mailbox.\n"
        .. "Ready: the bags and bank hold enough. Mailbox: enough only with what is in the mailbox.\n"
        .. "Done: the writ is handed in (and its material with it). Writs are one-time quests." },
    }
  end,
}

pages.overview = { title = "Overview", panel = "overview" }
pages.transfer = { title = "Transfer", panel = "transfer" }
pages.options = { title = "Options", panel = "options" }

-- The pages down the menu; Options sits apart at its foot.
local MENU_ORDER = { "overview", "writs", "crates", "fastcraft", "turnins", "wishlist", "rewards", "transfer",
  "options" }
local MENU_ICON = {
  fastcraft = "Interface/Icons/INV_Box_01",
  overview = "Interface/Icons/INV_Misc_Book_09",
  writs = "Interface/Icons/INV_Scroll_03",
  crates = "Interface/Icons/INV_Crate_01",
  turnins = "Interface/Icons/INV_Misc_Map_01",
  rewards = "Interface/Icons/INV_Misc_Coin_01",
  wishlist = "Interface/Icons/INV_Misc_Note_06",
  transfer = "Interface/Icons/INV_Letter_15",
  options = "Interface/Icons/INV_Misc_Gear_01",
}

-- ---------------------------------------------------------------------------
-- The window
-- ---------------------------------------------------------------------------

--- Open the world map on a zone.
function ns.OpenMap(mapID)
  if InCombatLockdown and InCombatLockdown() then
    print(ns.TITLE .. ": no map in combat.")
    return
  end
  if not WorldMapFrame:IsShown() then ToggleWorldMap() end
  if WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(mapID) end
end

--- "5 min", "3 h" or "2 days" since a time.
local function ago(when)
  local seconds = math.max(0, (time and time() or os.time()) - when)
  if seconds < 3600 then return ("%d min"):format(math.max(1, math.floor(seconds / 60))) end
  if seconds < 86400 then return ("%d h"):format(math.floor(seconds / 3600)) end
  local days = math.floor(seconds / 86400)
  return ("%d day%s"):format(days, days == 1 and "" or "s")
end

local SCAN_NAMES = { writs = "Writs", crates = "Crates", all = "Writs and crates" }

-- The setting the cost switch at the foot of the writs and crates pages flips.
local COST_KEYS = { writs = "writCost", crates = "crateCost" }

--- What a page's cost is shown per: "100 rep", "favor".
local function costScale(scope)
  if scope == "writs" then return ns.ScaleLabel(ns.db.repScale, "rep") end
  return ns.ScaleLabel(ns.db.favorScale, "favor")
end

-- The ways the cost switch shows cost, in the order a click goes through them.
local COST_MODES = { "per", "total", "buy" }

--- The way a page shows cost now: "per", "total" or "buy".
local function costMode(scope)
  local mode = ns.db[COST_KEYS[scope]]
  return (mode == "total" or mode == "buy") and mode or "per"
end

--- The cost switch's label: how the page shows cost now.
local function costSwitchText(scope)
  local mode = costMode(scope)
  if mode == "total" then return "Cost: Absolute" end
  if mode == "buy" then return "Cost: To buy" end
  return "Cost: Per " .. costScale(scope)
end

--- The cost switch's tip: each way, the one shown in white.
local function costTip(button)
  local scope = scanBar.scope
  if not COST_KEYS[scope] then return end
  local writs = scope == "writs"
  local text = {
    per = writs
      and ("Per %s: the writ and its material for that much reputation, less the coin pouch's average silver."):format(costScale(scope))
      or ("Per %s: the crate and a material for that much Merchant's Favor, less the quest reward silver."):format(costScale(scope)),
    total = writs and "Absolute: what one writ costs, less the coin pouch's average silver."
      or "Absolute: what one filled crate costs, less the quest reward silver.",
    buy = writs and "To buy: what the writ and its material cost to buy now."
      or "To buy: what the crate and a material cost to buy now.",
  }
  local mode = costMode(scope)
  GameTooltip:SetOwner(button, "ANCHOR_TOPRIGHT")
  GameTooltip:SetText("Cost", 1, 0.82, 0)
  for _, m in ipairs(COST_MODES) do
    if m == mode then
      GameTooltip:AddLine(text[m], 1, 1, 1, true)
    else
      GameTooltip:AddLine(text[m], 0.6, 0.6, 0.6, true)
    end
  end
  GameTooltip:AddLine("Click to switch. The scale: Options.", 0.6, 0.6, 0.6, true)
  GameTooltip:Show()
end

--- Bring the scan button and progress bar up to date.
local function updateScanBar()
  if not scanBar then return end
  local p = ns.ScanProgress()
  local bar, button = scanBar.bar, scanBar.button
  scanBar.quick:SetChecked(ns.db.quickScan == true)
  scanBar.quick:SetEnabled(not p.running)
  if p.running then scanBar.quick.label:SetTextColor(0.5, 0.5, 0.5) else scanBar.quick.label:SetTextColor(1, 1, 1) end
  if p.running then
    button:SetText("Stop scan")
    button:Enable()
    bar:SetMinMaxValues(0, math.max(1, p.total))
    bar:SetValue(p.done)
    bar:SetStatusBarColor(0.2, 0.55, 0.25)
    -- Name what is being scanned when it isn't this page's items.
    local what = p.scope ~= scanBar.scope and (SCAN_NAMES[p.scope or "all"] .. ": ") or ""
    if p.plain then
      bar.text:SetText(what .. (p.item or ""))
    else
      bar.text:SetText(("%s%d / %d  %s"):format(what, p.done, p.total, p.item or ""))
    end
    return
  end
  button:SetText("Scan AH")
  button:SetEnabled(ns.CanScan() and ns.AuctionHouseOpen())
  local lastScan = ns.LastScanTime(scanBar.scope)
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(lastScan and 1 or 0)
  bar:SetStatusBarColor(0.22, 0.22, 0.25)
  local text
  if not ns.CanScan() then
    text = "No AH search on this client."
  elseif ns.AuctionHouseOpen() then
    local wait = ns.db.scanMode ~= "search" and ns.DownloadWait and ns.DownloadWait()
    if wait == 0 then
      text = "Ready: downloads the whole AH."
    elseif wait then
      text = ("Ready to %s. Full download in %d min."):format(ns.db.quickScan and "quick scan" or "scan",
        math.ceil(wait / 60))
    else
      text = "Ready to scan."
    end
  else
    text = "Open the AH to scan."
  end
  if lastScan then text = text .. " Last scan: " .. ago(lastScan) .. " ago." end
  bar.text:SetText(text)
end

function refresh()
  if not window or not window:IsShown() then return end
  local key = ns.db.page
  local page = pages[key] or pages.overview
  window.heading:SetText(page.title)
  for id, button in pairs(window.menu) do
    button:SetSelected(id == key)
  end

  for name, panel in pairs(panels) do
    if name ~= page.panel then panel:Hide() end
  end
  if page.build then
    -- A page whose columns can hide gives their order and the key it is saved under too.
    columnChoice = nil
    local entries, columns, text, headings, order, columnKey, justify = page.build()
    -- A page that doesn't lay its columns out itself: as they are, any the player hid out.
    if not columnChoice and columns and headings then
      local spec = {}
      for i = 1, #columns - 1 do
        spec[i] = { columns[i + 1] - columns[i], headings[i] or "", false, justify and justify[i] }
      end
      local own = page.columnsKey and page.columnsKey() or (pages[key] and key or "overview")
      columns, headings, order, columnKey, justify = layout(own, spec, entries, order or page.order)
    end
    list:SetChoice(columnChoice)
    list:Set(entries, columns, headings, columnKey or (pages[key] and key or "overview"), order or page.order,
      justify)
    note:SetText(text or "")
    list.head:Show()
    list.scroll:Show()
  else
    list.head:Hide()
    list.scroll:Hide()
    note:SetText("")
    panels[page.panel]:Show()
    panels[page.panel]:Refresh()
  end

  if page.footer ~= "wish" then wishBar:Hide() end
  if page.footer == "scan" then
    -- The scan button scans the items this page prices; the turn-ins page's are the writs.
    scanBar.scope = page.scanScope or key
    scanBar.cost:SetText(costSwitchText(scanBar.scope))
    note:Hide()
    fillBar:Hide()
    scanBar:Show()
    updateScanBar()
  elseif page.footer == "wish" then
    scanBar:Hide()
    fillBar:Hide()
    note:Hide()
    wishBar:Refresh()
    wishBar:Show()
  elseif page.footer == "fill" then
    -- The Craft button fills every crate the bags can, one kind after the other.
    local fills = fastFills()
    scanBar:Hide()
    note:Hide()
    fillBar:Show()
    fillBar.button:SetEnabled(fills > 0)
    fillBar.text:SetText(fills > 0
      and ("The bags can fill %d crate%s. One click per crate."):format(fills, fills == 1 and "" or "s")
      or "Nothing to fill: no crate in the bags with its material.")
  else
    scanBar:Hide()
    fillBar:Hide()
    note:Show()
  end

  if page.sorts then
    sortBar.key = page.sortKey
    local current = ns.db[page.sortKey]
    for i, button in ipairs(sortBar.buttons) do
      local sort = page.sorts[i]
      if sort then
        button.value = sort[1]
        button:SetText(sort[2])
        button:SetActive(current == sort[1])
        button:ClearAllPoints()
        button:SetPoint("RIGHT", sortBar, "RIGHT", -(#page.sorts - i) * 104, 0)
        button:Show()
      else
        button:Hide()
      end
    end
    sortBar:Show()
  else
    sortBar:Hide()
  end

  -- The wishlist's character picker.
  if page.target then
    window.wish:Refresh()
    window.wish:Show()
  else
    window.wish:Hide()
  end

  -- The search box, left of the sort buttons (at the right without them), with the text
  -- this page was last searched for.
  local search = window.search
  if page.search then
    local text = searches[key] or ""
    if search:GetText() ~= text then search:SetText(text) end
    search:ClearAllPoints()
    search:SetPoint("TOPRIGHT", -(40 + (page.sorts and (#page.sorts * 104 + 6) or 0)
      + (page.target and 234 or 0)), -36)
    search:Show()
  else
    search:ClearFocus()
    search:Hide()
  end
end

--- The search box above the writs, crates, turn-ins and rewards pages. Each keystroke
--- redraws the page with what matches; the cross clears it.
local function buildSearch()
  local box = CreateFrame("EditBox", nil, window, "InputBoxTemplate")
  box:SetSize(160, 20)
  box:SetAutoFocus(false)
  box:SetMaxLetters(40)
  box:SetTextInsets(0, 18, 0, 0)
  box.hint = box:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  box.hint:SetPoint("LEFT", 2, 0)
  box.hint:SetText("Search")
  box.clear = Skin.Cross(box, 16, 10)
  box.clear:SetPoint("RIGHT", -2, 0)
  box.clear:Hide()
  local function changed(text)
    searches[ns.db.page] = text ~= "" and text or nil
    list.scroll:SetVerticalScroll(0)
    refresh()
  end
  box:SetScript("OnTextChanged", function(self, userInput)
    local text = self:GetText() or ""
    box.hint:SetShown(text == "")
    box.clear:SetShown(text ~= "")
    if userInput then changed(text) end
  end)
  box.clear:SetScript("OnClick", function()
    box:SetText("")
    box:ClearFocus()
    changed("")
  end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  return box
end

--- The wishlist page's top right: who it is for (a button that opens a list of the
--- account's characters).
local function buildWishBar()
  local bar = CreateFrame("Frame", nil, window)
  bar:SetSize(230, 24)
  bar:SetPoint("TOPRIGHT", -34, -34)
  bar.label = bar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  bar.label:SetText("For")
  bar.who = Skin.Button(bar, "", 200, 22)
  bar.who:SetPoint("RIGHT", 0, 0)
  bar.label:SetPoint("RIGHT", bar.who, "LEFT", -6, 0)
  bar.who.arrow = bar.who:CreateTexture(nil, "OVERLAY")
  bar.who.arrow:SetTexture("Interface/ChatFrame/ChatFrameExpandArrow")
  bar.who.arrow:SetSize(12, 12)
  bar.who.arrow:SetPoint("RIGHT", -6, 0)
  bar.who.arrow:SetRotation(-math.pi / 2)
  local menu = CreateFrame("Frame", nil, bar)
  menu:SetPoint("TOPLEFT", bar.who, "BOTTOMLEFT", 0, -2)
  menu:SetFrameStrata("DIALOG")
  menu:EnableMouse(true)
  local back = Skin.Fill(menu, Skin.color.window, "BACKGROUND")
  back:SetAllPoints()
  Skin.Border(menu, Skin.color.choiceEdge, "BORDER")
  menu:Hide()
  menu.entries = {}
  bar.menu = menu
  bar.who:SetScript("OnClick", function()
    if menu:IsShown() then menu:Hide() else menu:Show() bar:Refresh() end
  end)
  bar:SetScript("OnHide", function() menu:Hide() end)

  function bar:Refresh()
    local target = ns.WishTarget()
    local me = ns.Character()
    self.who:SetText(ns.ShownName(target) .. (target == me and ns.Color(GREY, "  (you)") or ""))
    if not menu:IsShown() then return end
    for _, e in ipairs(menu.entries) do e:Hide() end
    local keys = ns.WishCharacters()
    for i, key in ipairs(keys) do
      local e = menu.entries[i]
      if not e then
        e = Skin.Choice(menu, 196, 20)
        menu.entries[i] = e
      end
      e:ClearAllPoints()
      e:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 22)
      e:SetText((ns.MailAddress(key) or key) .. (key == me and "  (you)" or ""))
      e:SetActive(key == target)
      e:SetScript("OnClick", function()
        menu:Hide()
        ns.SetWishTarget(key)
      end)
      e:Show()
    end
    menu:SetSize(200, #keys * 22 + 2)
  end
  return bar
end

local function build()
  window = Skin.Window("PuggerWaylaidCompanionWindow", UIParent, WIDTH, HEIGHT,
    (ns.TITLE:gsub("^Pugger", ns.Color(Skin.ACCENT_HEX, "Pugger"))))
  window:SetPoint("CENTER")
  window:SetFrameStrata("HIGH")
  window:SetMovable(true)
  window:EnableMouse(true)
  window:SetClampedToScreen(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", window.StopMovingOrSizing)
  window:Hide()
  tinsert(UISpecialFrames, "PuggerWaylaidCompanionWindow")

  -- The version, at the right of the title bar beside the close button.
  local metadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local version = metadata and metadata(ADDON, "Version")
  if version then
    local text = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if window.closeButton then
      text:SetPoint("RIGHT", window.closeButton, "LEFT", -6, 0)
    else
      text:SetPoint("TOPRIGHT", -34, -7)
    end
    text:SetText("v" .. version)
    text:SetTextColor(unpack(Skin.color.dim))
  end

  -- The menu, an entry a page. Modern: a darker column down the left, the page shown
  -- with the accent bar and a lighter fill. Classic: the game's buttons.
  local classic = Skin.Classic()
  if not classic then
    local side = Skin.Fill(window, Skin.color.side, "BACKGROUND", -6)
    side:SetPoint("TOPLEFT", 1, -Skin.TITLE_HEIGHT - 2)
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(MENU - 4)
    local sideEdge = Skin.Fill(window, Skin.color.line, "BORDER")
    sideEdge:SetPoint("TOPLEFT", side, "TOPRIGHT")
    sideEdge:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT")
    sideEdge:SetWidth(1)
  end

  local dim = Skin.color.dim
  window.menu = {}
  for i, key in ipairs(MENU_ORDER) do
    local button
    if classic then
      button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
      button:SetSize(MENU - 20, 26)
      if key == "options" then
        button:SetPoint("BOTTOMLEFT", 14, 14)
      else
        button:SetPoint("TOPLEFT", 14, -34 - (i - 1) * 30)
      end
      button:SetText(pages[key].title)
      function button:SetSelected(on)
        if on then self:LockHighlight() else self:UnlockHighlight() end
      end
    else
      button = CreateFrame("Button", nil, window)
      button:SetSize(MENU - 4, 30)
      if key == "options" then
        button:SetPoint("BOTTOMLEFT", 1, 8)
      else
        button:SetPoint("TOPLEFT", 1, -36 - (i - 1) * 32)
      end
      local hover = Skin.Fill(button, Skin.color.hover, "HIGHLIGHT")
      hover:SetAllPoints()
      button.fill = Skin.Fill(button, Skin.color.selected, "BACKGROUND")
      button.fill:SetAllPoints()
      button.bar = Skin.Fill(button, Skin.color.accent, "BORDER")
      button.bar:SetPoint("TOPLEFT")
      button.bar:SetPoint("BOTTOMLEFT")
      button.bar:SetWidth(3)
      button.icon = button:CreateTexture(nil, "ARTWORK")
      button.icon:SetTexture(MENU_ICON[key])
      button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      button.icon:SetSize(18, 18)
      button.icon:SetPoint("LEFT", 14, 0)
      button.label = button:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      button.label:SetPoint("LEFT", button.icon, "RIGHT", 9, 0)
      button.label:SetText(pages[key].title)
      function button:SetSelected(on)
        if on then
          self.fill:Show()
          self.bar:Show()
          self.icon:SetDesaturated(false)
          self.icon:SetAlpha(1)
          self.label:SetTextColor(1, 1, 1)
        else
          self.fill:Hide()
          self.bar:Hide()
          self.icon:SetDesaturated(true)
          self.icon:SetAlpha(0.7)
          self.label:SetTextColor(dim[1], dim[2], dim[3])
        end
      end
    end
    button:SetScript("OnClick", function()
      ns.db.page = key
      list.scroll:SetVerticalScroll(0)
      refresh()
    end)
    window.menu[key] = button
  end

  -- The page.
  window.heading = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  window.heading:SetPoint("TOPLEFT", MENU + 10, -38)
  Skin.Plain(window.heading)

  -- Sort buttons, right-aligned; a page lists the ones it has in `sorts`.
  sortBar = CreateFrame("Frame", nil, window)
  sortBar:SetSize(3 * 104, 24)
  sortBar:SetPoint("TOPRIGHT", -34, -34)
  sortBar.buttons = {}
  for i = 1, 3 do
    local button = Skin.Tab(sortBar, 100, 24)
    button:SetScript("OnClick", function(self)
      ns.db[sortBar.key] = self.value
      list.scroll:SetVerticalScroll(0)
      refresh()
    end)
    sortBar.buttons[i] = button
  end

  window.search = buildSearch()
  window.wish = buildWishBar()
  window.wish:Hide()
  window:HookScript("OnHide", function() window.search:ClearFocus() end)

  list = makeList(window)
  list.head:SetPoint("TOPLEFT", MENU + 8, -66)
  list.head:SetPoint("TOPRIGHT", -34, -66)
  list.scroll:SetPoint("TOPLEFT", MENU + 8, -66 - HEAD - 2)
  list.scroll:SetPoint("BOTTOMRIGHT", -34, 44)

  note = window:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  note:SetPoint("BOTTOMLEFT", MENU + 10, 12)
  note:SetPoint("BOTTOMRIGHT", -14, 12)
  note:SetHeight(26)
  note:SetJustifyH("LEFT")
  note:SetJustifyV("MIDDLE")

  -- The writs and crates pages' foot: the auction house scan of the page's items, and
  -- its progress.
  scanBar = CreateFrame("Frame", nil, window)
  scanBar:SetPoint("BOTTOMLEFT", MENU + 8, 12)
  scanBar:SetPoint("BOTTOMRIGHT", -14, 12)
  scanBar:SetHeight(26)
  scanBar:Hide()

  scanBar.button = Skin.Button(scanBar, "", 150, 22)
  scanBar.button:SetPoint("LEFT", 0, 0)
  scanBar.button:SetScript("OnClick", function() ns.ToggleScan(scanBar.scope) end)

  -- At its right end, the switch between the cost per rep or favor and the absolute cost.
  scanBar.cost = Skin.Button(scanBar, "", 150, 22)
  scanBar.cost:SetPoint("RIGHT", 0, 0)
  scanBar.cost:SetScript("OnClick", function(self)
    local key = COST_KEYS[scanBar.scope]
    if not key then return end
    local mode = costMode(scanBar.scope)
    for i, m in ipairs(COST_MODES) do
      if m == mode then ns.db[key] = COST_MODES[i % #COST_MODES + 1] break end
    end
    refresh()
    if GameTooltip:IsOwned(self) then costTip(self) end
  end)
  scanBar.cost:SetScript("OnEnter", function(self) costTip(self) end)
  scanBar.cost:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- Beside the button, the quick scan's box: between full downloads, search fewer items.
  local quick = CreateFrame("CheckButton", nil, scanBar, "UICheckButtonTemplate")
  scanBar.quick = quick
  quick:SetSize(22, 22)
  quick:SetPoint("LEFT", scanBar.button, "RIGHT", 6, 0)
  quick.label = quick:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  quick.label:SetPoint("LEFT", quick, "RIGHT", 1, 0)
  quick.label:SetText("Quick scan")
  quick:SetHitRectInsets(0, -((tonumber(quick.label:GetStringWidth()) or 56) + 4), 0, 0)
  quick:SetScript("OnClick", function(self)
    ns.db.quickScan = self:GetChecked() and true or nil
    updateScanBar()
  end)
  quick:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
    GameTooltip:SetText("Quick scan", 1, 0.82, 0)
    GameTooltip:AddLine("Scan AH downloads the whole AH, which the game allows once every 15 minutes. "
      .. "Between downloads (or always, with Item by item under Options) it searches each item; "
      .. "with this on, only the 30 cheapest writs, "
      .. "and each crate with its 2 cheapest materials.", 1, 1, 1, true)
    GameTooltip:AddLine("Faster, but it can miss big price changes in everything else within those 15 minutes.",
      1, 0.5, 0.25, true)
    GameTooltip:Show()
  end)
  quick:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- The minutes to the next download count down while the bar shows.
  scanBar:SetScript("OnUpdate", function(self, elapsed)
    self.since = (self.since or 0) + elapsed
    if self.since >= 5 then
      self.since = 0
      updateScanBar()
    end
  end)

  scanBar.bar = CreateFrame("StatusBar", nil, scanBar)
  scanBar.bar:SetPoint("LEFT", quick.label, "RIGHT", 10, 0)
  scanBar.bar:SetPoint("RIGHT", scanBar.cost, "LEFT", -10, 0)
  scanBar.bar:SetHeight(16)
  scanBar.bar:SetStatusBarTexture(Skin.Bar())
  local back = scanBar.bar:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints()
  back:SetColorTexture(0, 0, 0, 0.5)
  if not Skin.Classic() then Skin.Border(scanBar.bar, Skin.color.line, "OVERLAY") end
  scanBar.bar.text = scanBar.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  scanBar.bar.text:SetPoint("LEFT", 6, 0)
  scanBar.bar.text:SetPoint("RIGHT", -6, 0)
  scanBar.bar.text:SetJustifyH("LEFT")
  scanBar.bar.text:SetWordWrap(false)

  -- The Fastcraft page's foot: the button that fills every crate the bags can.
  fillBar = CreateFrame("Frame", nil, window)
  fillBar:SetPoint("BOTTOMLEFT", MENU + 8, 12)
  fillBar:SetPoint("BOTTOMRIGHT", -14, 12)
  fillBar:SetHeight(26)
  fillBar:Hide()
  fillBar.button = Skin.Button(fillBar, "Craft", 150, 22)
  fillBar.button:SetPoint("LEFT", 0, 0)
  fillBar.button:SetScript("OnClick", function() ns.FillAll() end)
  fillBar.text = fillBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fillBar.text:SetPoint("LEFT", fillBar.button, "RIGHT", 10, 0)
  fillBar.text:SetPoint("RIGHT", fillBar, "RIGHT", 0, 0)
  fillBar.text:SetJustifyH("LEFT")

  -- The wishlist's foot: Buy missing at the auction house, Mail available at a mailbox,
  -- each with how many it would buy or mail.
  wishBar = CreateFrame("Frame", nil, window)
  wishBar:SetPoint("BOTTOMLEFT", MENU + 8, 12)
  wishBar:SetPoint("BOTTOMRIGHT", -14, 12)
  wishBar:SetHeight(26)
  wishBar:Hide()
  wishBar.buy = Skin.Button(wishBar, "Buy missing", 150, 24)
  wishBar.buy:SetPoint("LEFT", 0, 0)
  wishBar.buy:SetScript("OnClick", function() ns.WishBuy() end)
  wishBar.mail = Skin.Button(wishBar, "Mail available", 150, 24)
  wishBar.mail:SetPoint("LEFT", wishBar.buy, "RIGHT", 8, 0)
  wishBar.mail:SetScript("OnClick", function() ns.WishMail() end)
  -- Clear: a second click within a few seconds empties the list (no undo, so one click
  -- only asks).
  wishBar.clear = Skin.Button(wishBar, "Clear", 70, 24)
  wishBar.clear:SetPoint("LEFT", wishBar.mail, "RIGHT", 8, 0)
  local clearAsked, clicks = false, 0
  wishBar.clear:SetScript("OnClick", function()
    if clearAsked then
      clearAsked = false
      ns.WishClear()
      wishBar:Refresh()
      return
    end
    clearAsked = true
    clicks = clicks + 1
    local mine = clicks
    wishBar:Refresh()
    C_Timer.After(3, function()
      if mine == clicks and clearAsked then
        clearAsked = false
        wishBar:Refresh()
      end
    end)
  end)
  wishBar:HookScript("OnHide", function() clearAsked = false end)
  -- What the wishlist is worth, at the right; a hint for a greyed button between.
  wishBar.worth = wishBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  wishBar.worth:SetPoint("RIGHT", wishBar, "RIGHT", 0, 0)
  wishBar.worth:SetJustifyH("RIGHT")
  wishBar.text = wishBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  wishBar.text:SetPoint("LEFT", wishBar.clear, "RIGHT", 10, 0)
  wishBar.text:SetPoint("RIGHT", wishBar.worth, "LEFT", -10, 0)
  wishBar.text:SetJustifyH("LEFT")
  -- One line, cut short with "..." where the room runs out (wrapped, it ran over the buttons).
  wishBar.text:SetWordWrap(false)
  if wishBar.text.SetMaxLines then wishBar.text:SetMaxLines(1) end
  --- A button's text, the button as wide as it needs (at least `least`).
  local function label(button, text, least)
    button:SetText(text)
    local fs = button.GetFontString and button:GetFontString()
    local w = fs and tonumber(fs:GetStringWidth()) or 0
    button:SetWidth(math.max(least, math.ceil(w) + 24))
  end
  function wishBar:Refresh()
    local toBuy, toMail = ns.WishToBuy(), ns.WishToMail()
    local buyN, mailN = 0, 0
    for _, m in ipairs(toBuy) do buyN = buyN + m.need end
    for _, m in ipairs(toMail) do mailN = mailN + m.count end
    local ah = ns.AuctionHouseOpen() and ns.CanBuy()
    local mailbox = ns.MailboxOpen and ns.MailboxOpen()
    local other = ns.WishTarget() ~= ns.Character()
    label(self.buy, buyN > 0 and ("Buy missing (%d)"):format(buyN) or "Buy missing", 130)
    self.buy:SetEnabled(ah and buyN > 0)
    label(self.mail, mailN > 0 and ("Mail available (%d)"):format(mailN) or "Mail available", 130)
    self.mail:SetEnabled(mailbox and other and mailN > 0)
    local empty = next(ns.Wishlist()) == nil
    if empty then clearAsked = false end
    label(self.clear, clearAsked and ns.Color(ORANGE, "Click again to clear") or "Clear", 70)
    self.clear:SetEnabled(not empty)
    local hint
    if buyN > 0 and not ah then
      hint = "Buy at the AH."
    elseif mailN > 0 and not mailbox then
      hint = "Mail at a mailbox."
    elseif not other then
      hint = "Pick another character to mail to."
    end
    self.text:SetText(hint and ns.Color(GREY, hint) or "")
    local rep, favor, unknown = ns.WishWorth()
    local parts = {}
    if rep > 0 then parts[#parts + 1] = ns.Color(GOLD, ("+%d rep"):format(rep)) end
    if favor > 0 or unknown > 0 then
      parts[#parts + 1] = ns.Color(GOLD, ("+%d favor"):format(favor))
        .. (unknown > 0 and ns.Color(ORANGE, " + ?") or "")
    end
    self.worth:SetText(#parts > 0 and (ns.Color(GREY, "Worth ") .. table.concat(parts, ns.Color(GREY, ", "))) or "")
  end

  -- The pages that aren't lists.
  panels.overview = ns.BuildOverview(window, WIDTH - MENU - 22)
  panels.transfer = ns.BuildTransfer(window, WIDTH - MENU - 22)
  panels.options = ns.BuildOptions(window, WIDTH - MENU - 22)
  for _, panel in pairs(panels) do
    panel:SetPoint("TOPLEFT", MENU + 8, -66)
    panel:SetPoint("BOTTOMRIGHT", -14, 14)
    panel:Hide()
  end

  window:SetScript("OnShow", refresh)
end

--- Show or hide the window; with a page name ("writs", "crates", "turnins"), show that page.
function ns.Toggle(page)
  if not ns.db then return end
  if not window then build() end
  if page and pages[page] then
    ns.db.page = page
    window:Show()
    refresh()
  elseif window:IsShown() then
    window:Hide()
  else
    window:Show()
  end
end

ns.OnChange(refresh)
-- While a scan runs the price pages redraw as each item comes in, to dim and flash rows.
if ns.OnScan then
  ns.OnScan(function()
    local page = window and window:IsShown() and pages[ns.db.page]
    if page and page.footer == "scan" then refresh() else updateScanBar() end
  end)
end
