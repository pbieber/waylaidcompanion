--[[
The window's first page:

  - a bar, drawn like the experience bar, for the way to the next reputation standing;
  - Completion: how many of the writs are handed in (each once: they are one-time quests
    since the hotfix of 2026-12-08), and the reputation the open ones are worth;
  - Cost: roughly what the next standing costs in writs at AH prices, handing in the
    open writs cheapest per rep first (ns.WritPlan), and what every open writ costs; and
    in Forged Delivery Receipts, bought with Merchant's Favor from the crate that pays
    favor cheapest;
  - Turn-ins needed: how many writs of each tier that takes, and how many to Exalted.

ns.BuildOverview makes the frame; UI.lua places it and calls its Refresh.
]]

local _, ns = ...
if not CreateFrame then return end

local GREY = "ff808080"
local ORANGE = "ffff8040"
local SEGMENTS = 20 -- the experience bar's
local ROW = 22
local COLUMNS = { 10, 250, 440 }
-- A Forged Delivery Receipt (item 262902): bought for RECEIPT_FAVOR Merchant's Favor,
-- handed in for RECEIPT_REP reputation.
local RECEIPT_FAVOR, RECEIPT_REP = 15, 50

--- The crate whose Merchant's Favor costs least, and its ns.CrateCost: crates with a
--- whole price first, then those with a price for one part. nil when none has a price.
local function cheapestCrate()
  local best, bestCost, bestRank
  for _, crate in ipairs(ns.crates) do
    local cost = ns.CrateCost(crate)
    if cost.perFavor then
      local rank = cost.partial and 2 or 1
      if not best or rank < bestRank or (rank == bestRank and cost.perFavor < bestCost.perFavor) then
        best, bestCost, bestRank = crate, cost, rank
      end
    end
  end
  return best, bestCost
end

-- The reputation bar's colour for each standing, where the game does not supply them.
local BAR_COLOR = {
  { 0.8, 0.13, 0.13 }, { 0.8, 0.13, 0.13 }, { 0.75, 0.27, 0 }, { 0.9, 0.7, 0 },
  { 0, 0.6, 0.1 }, { 0, 0.6, 0.1 }, { 0, 0.6, 0.1 }, { 0, 0.6, 0.1 },
}

local function number(n)
  if BreakUpLargeNumbers then return BreakUpLargeNumbers(n) end
  return tostring(n)
end

--- A table of text cells: rows of three, the first row its column titles.
local function makeGrid(parent, top, rows)
  local grid = {}
  for r = 1, rows do
    grid[r] = {}
    if r > 1 and r % 2 == 0 then
      local stripe = parent:CreateTexture(nil, "BACKGROUND")
      stripe:SetColorTexture(1, 1, 1, 0.04)
      stripe:SetPoint("TOPLEFT", 4, top - (r - 1) * ROW)
      stripe:SetPoint("RIGHT", -4, 0)
      stripe:SetHeight(ROW)
    end
    for c = 1, #COLUMNS do
      local cell = parent:CreateFontString(nil, "ARTWORK", r == 1 and "GameFontDisableSmall" or "GameFontHighlight")
      cell:SetPoint("LEFT", parent, "TOPLEFT", COLUMNS[c], top - (r - 1) * ROW - ROW / 2)
      cell:SetJustifyH("LEFT")
      grid[r][c] = cell
    end
  end
  function grid:Row(r, a, b, c)
    self[r][1]:SetText(a or "")
    self[r][2]:SetText(b or "")
    self[r][3]:SetText(c or "")
  end
  return grid
end

local function tierLabel(tier)
  return ns.Color(ns.WRIT_COLOR[tier], ns.WRIT_TIERS[tier]) .. ns.Color(GREY, ("  +%d rep"):format(ns.WRIT_REP[tier]))
end

function ns.BuildOverview(parent, width)
  local f = CreateFrame("Frame", nil, parent)
  local barWidth = width - 20

  f.faction = f:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  f.faction:SetPoint("TOPLEFT", 10, -4)
  ns.Skin.Plain(f.faction)
  f.standing = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  f.standing:SetPoint("TOPRIGHT", f, "TOPLEFT", 10 + barWidth, -7)

  local classic = ns.Skin.Classic()
  local bar = CreateFrame("StatusBar", nil, f)
  bar:SetStatusBarTexture(ns.Skin.Bar())
  bar:SetMinMaxValues(0, 1)
  if classic then
    -- A dark trough, the fill, and the experience bar's dividers over it.
    local trough = f:CreateTexture(nil, "BACKGROUND")
    trough:SetColorTexture(0, 0, 0, 0.7)
    trough:SetPoint("TOPLEFT", 8, -28)
    trough:SetSize(barWidth + 4, 22)
    bar:SetPoint("TOPLEFT", 10, -30)
    bar:SetSize(barWidth, 18)
    for i = 1, SEGMENTS - 1 do
      local tick = bar:CreateTexture(nil, "OVERLAY")
      tick:SetColorTexture(0, 0, 0, 0.45)
      tick:SetSize(1, 18)
      tick:SetPoint("LEFT", bar, "LEFT", math.floor(barWidth * i / SEGMENTS + 0.5), 0)
    end
  else
    -- A low, flat bar with rounded ends: the trough and the fill share one shape.
    local HEIGHT = 14
    bar:SetPoint("TOPLEFT", 10, -32)
    bar:SetSize(barWidth, HEIGHT)
    local trough = bar:CreateTexture(nil, "BACKGROUND")
    trough:SetAllPoints()
    trough:SetColorTexture(0, 0, 0, 0.6)
    ns.Skin.Round(bar, bar, HEIGHT / 2)
  end
  bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bar.text:SetPoint("CENTER")
  f.bar = bar

  f.toNext = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  f.toNext:SetPoint("TOPLEFT", 10, -54)
  f.toExalted = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  f.toExalted:SetPoint("TOPRIGHT", f, "TOPLEFT", 10 + barWidth, -54)

  local function heading(text, top)
    local h = f:CreateFontString(nil, "ARTWORK", classic and "GameFontNormal" or "GameFontHighlight")
    h:SetPoint("TOPLEFT", 10, top)
    h:SetText(text)
    return h
  end
  --- A card behind a block of the page, from `top` down to `bottom` (modern style).
  local function card(top, bottom)
    if classic then return end
    local back = ns.Skin.Fill(f, ns.Skin.color.card, "BACKGROUND", -1)
    back:SetPoint("TOPLEFT", 0, top)
    back:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, bottom)
    ns.Skin.Border(f, ns.Skin.color.line, "BORDER", back)
  end

  -- The boxes, top down, each a card with a heading: Completion, Cost, Turn-ins needed.
  local top = -88
  local doneRows = 2 + #ns.WRIT_TIERS
  card(top + 8, top - 44 - doneRows * ROW - 6)
  heading("Completion", top)
  f.doneLine = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  f.doneLine:SetPoint("TOPLEFT", 10, top - 20)
  f.done = makeGrid(f, top - 44, doneRows)

  top = top - 44 - doneRows * ROW - 26
  local costRows = 4
  card(top + 8, top - 18 - costRows * ROW - 24)
  heading("Cost", top)
  f.cost = makeGrid(f, top - 18, costRows)
  f.costNote = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  f.costNote:SetPoint("TOPLEFT", 10, top - 18 - costRows * ROW - 4)
  f.costNote:SetPoint("RIGHT", -10, 0)
  f.costNote:SetJustifyH("LEFT")
  f.costNote:SetWordWrap(false)

  top = top - 18 - costRows * ROW - 44
  local neededRows = 1 + #ns.WRIT_TIERS
  card(top + 8, top - 18 - neededRows * ROW - 24)
  heading("Turn-ins needed", top)
  f.needed = makeGrid(f, top - 18, neededRows)
  f.neededNote = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  f.neededNote:SetPoint("TOPLEFT", 10, top - 18 - neededRows * ROW - 4)
  f.neededNote:SetText("If all of one tier. Orange: more than the tier has open.")

  --- A Cost row's cells: the plan's cost ("+ ?" when a writ in it has no price, "*" when
  --- a price is old) and its writs ("not enough" when every open writ falls short).
  local function planCells(plan)
    if plan.none then return ns.Color(GREY, "no writs open"), "" end
    local writs = ("%d writ%s"):format(plan.writs, plan.writs == 1 and "" or "s")
    if plan.short then writs = writs .. ns.Color(ORANGE, "  not enough") end
    if not ns.HasPrices() then return ns.Color(GREY, "no prices"), writs end
    local text = ns.SignedCoins(plan.cost)
    if plan.partial then text = text .. ns.Color(ORANGE, " + ?") end
    if plan.old then text = text .. ns.Color(ORANGE, " *") end
    return text, writs
  end

  --- The Receipts row's cells for `goal` reputation: the receipts' favor at the cheapest
  --- crate's cost per favor, and how many receipts, with that crate.
  local function receiptCells(goal)
    local receipts = math.ceil(goal / RECEIPT_REP)
    local count = ("%s receipt%s"):format(number(receipts), receipts == 1 and "" or "s")
    if not ns.HasPrices() then return ns.Color(GREY, "no prices"), count end
    local crate, cost = cheapestCrate()
    if not crate then return ns.Color(GREY, "no crate prices"), count end
    local text = ns.SignedCoins(receipts * RECEIPT_FAVOR * cost.perFavor)
    if cost.partial then text = text .. ns.Color(ORANGE, " + ?") end
    if cost.old then text = text .. ns.Color(ORANGE, " *") end
    return text, count .. "  " .. ns.Color(ns.CRATE_COLOR[crate.tier] or GREY, crate.name)
  end
  local RECEIPT_LABEL = "Forged Delivery Receipt"
    .. ns.Color(GREY, ("  %d favor"):format(RECEIPT_FAVOR))

  function f:Refresh()
    local rep = ns.Reputation()
    local done = ns.Completion()
    local tiers = #ns.WRIT_TIERS

    if not rep then
      self.faction:SetText(ns.TITLE)
      self.standing:SetText("")
      self.bar:SetValue(0)
      self.bar.text:SetText("")
      self.toNext:SetText(ns.Color(GREY, "Faction unknown."))
      self.toExalted:SetText("")
    else
      local standing = ns.StandingName(rep.standing)
      local nextName = ns.StandingName(math.min(rep.standing + 1, 8))
      local color = (FACTION_BAR_COLORS and FACTION_BAR_COLORS[rep.standing])
      local r, g, b
      if color then r, g, b = color.r, color.g, color.b else r, g, b = unpack(BAR_COLOR[rep.standing] or BAR_COLOR[4]) end
      self.faction:SetText(rep.name)
      self.standing:SetText(standing)
      self.bar:SetStatusBarColor(r, g, b)
      if rep.exalted then
        self.bar:SetValue(1)
        self.bar.text:SetText("Exalted")
        self.toNext:SetText("Exalted.")
        self.toExalted:SetText("")
      else
        local span = math.max(1, rep.high - rep.low)
        local into = math.max(0, rep.value - rep.low)
        self.bar:SetValue(into / span)
        self.bar.text:SetText(("%s / %s"):format(number(into), number(span)))
        self.toNext:SetText(("%s rep to %s"):format(number(rep.toNext), nextName))
        self.toExalted:SetText(("%s rep to Exalted"):format(number(rep.toExalted)))
        if rep.unknown then
          self.toNext:SetText(("No standing yet. %s rep to %s"):format(number(rep.toNext), nextName))
        end
      end

      local nextIsExalted = rep.standing + 1 >= 8
      self.needed:Row(1, "Tier", rep.exalted and "" or ("To " .. nextName), (rep.exalted or nextIsExalted) and "" or "To Exalted")
      for tier = 1, tiers do
        if rep.exalted then
          self.needed:Row(1 + tier, tierLabel(tier), ns.Color(GREY, "none"), "")
        else
          -- Orange when the tier has fewer writs open than that.
          local open = done[tier].open
          local function needed(reputation)
            local n = math.ceil(reputation / ns.WRIT_REP[tier])
            local text = number(n) .. " turn-ins"
            return n > open and ns.Color(ORANGE, text) or text
          end
          self.needed:Row(1 + tier, tierLabel(tier), needed(rep.toNext),
            not nextIsExalted and needed(rep.toExalted) or "")
        end
      end
    end
    if not rep then
      self.needed:Row(1, "Tier", "", "")
      for tier = 1, tiers do self.needed:Row(1 + tier, tierLabel(tier), "", "") end
    end

    -- Cost: the next standing through the cheapest open writs, every open writ, receipts.
    local every = ns.WritPlan()
    local everyLabel = "Every open writ" .. ns.Color(GREY, ("  %s rep"):format(number(every.rep)))
    if not rep or rep.exalted then
      self.cost:Row(1, "Plan", "Cost", "Writs")
      self.cost:Row(2, "Cheapest per rep first", ns.Color(GREY, rep and "Exalted" or ""), "")
      self.cost:Row(3, everyLabel, planCells(every))
      self.cost:Row(4, RECEIPT_LABEL, ns.Color(GREY, rep and "Exalted" or ""), "")
      self.costNote:SetText(rep and "" or "Faction unknown.")
    else
      local nextName = ns.StandingName(math.min(rep.standing + 1, 8))
      local cheap = ns.WritPlan(rep.toNext)
      self.cost:Row(1, "To " .. nextName, "Cost", "Writs")
      self.cost:Row(2, "Cheapest per rep first", planCells(cheap))
      self.cost:Row(3, everyLabel, planCells(every))
      self.cost:Row(4, RECEIPT_LABEL, receiptCells(rep.toNext))
      local note = ("%s rep, at AH prices"):format(number(rep.toNext))
      note = note .. ", less coin pouch silver. Only the writs not handed in yet."
      if cheap.partial or every.partial then note = note .. " + ?  a writ has no price." end
      self.costNote:SetText(note)
    end

    if done.open == 0 then
      self.doneLine:SetText(("All %s writs handed in."):format(number(done.total)))
    else
      self.doneLine:SetText(("Handed in: %s of %s writs. Open: %s rep."):format(
        ns.Color("ff40d040", number(done.done)), number(done.total),
        ns.Color("ff40d040", number(done.rep))))
    end
    self.done:Row(1, "Tier", "Handed in", "Rep left")
    for tier = 1, tiers do
      local t = done[tier]
      self.done:Row(1 + tier, tierLabel(tier), ("%d of %d"):format(t.done, t.total), number(t.rep))
    end
    self.done:Row(2 + tiers, "All", ("%d of %d"):format(done.done, done.total), number(done.rep))
  end

  return f
end
