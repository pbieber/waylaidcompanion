--[[
What's new: a window listing what changed in this version, a line each. It opens by
itself the first time a character logs in with a new version (ns.db.newsSeen keeps the
version last shown), and from the What's new button under Options.

Each release replaces ns.WHATS_NEW with its own version and changes.
]]

local _, ns = ...

ns.WHATS_NEW = {
  version = "0.13.0",
  items = {
    { "AH Scanning", "I've tried a lot to speed up the AH scanning and added a few options. "
      .. "You can now do a full download of the AH once per 15 min which gets all data. "
      .. "Added an option to include scanning for the amount available in the normal scan"
    },
    { "Quick scan", "Only searches the cheapest 30 of each writ or crate and material. "
      .. "Might miss big price jumps but a lot faster for quick rechecks" },
    { "Columns", "The arrow at the right of the headings lets you pick and chose which columns to show" },
    { "Sort by any column", "Click any heading to sort by it" },
    { "Available", "Added as a new column: how many writs or crates are available at the scanned price"},
    { "Groups", "The buttons at the top now define how the items are grouped and sorting is done via the columns" },
    { "Cost to buy", "Added a third price display method into the rotation showing how much it costs to buy" },
    { "Rewards", "Now shows how many favors you still need to complete your professions recipes. "
      .. "Rightclick a recipe or item to exclude it from the calculation" },
    { "Buying", "Now shows a confirmation message in chat for the price paid" },
  },
}

if not CreateFrame then return end

local WIDTH = 560
local window

local function build()
  local Skin = ns.Skin
  local news = ns.WHATS_NEW
  window = Skin.Window("PuggerWaylaidCompanionNews", UIParent, WIDTH, 200, "What's new in " .. news.version)
  window:SetPoint("CENTER")
  window:SetFrameStrata("DIALOG")
  window:SetMovable(true)
  window:EnableMouse(true)
  window:SetClampedToScreen(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", window.StopMovingOrSizing)
  tinsert(UISpecialFrames, "PuggerWaylaidCompanionNews")

  local top = (Skin.TITLE_HEIGHT or 24) + 14
  local text = window:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  text:SetPoint("TOPLEFT", 18, -top)
  text:SetWidth(WIDTH - 36)
  text:SetJustifyH("LEFT")
  text:SetSpacing(2)
  local lines = {}
  for _, item in ipairs(news.items) do
    lines[#lines + 1] = ns.Color(Skin.ACCENT_HEX or "ffffc94a", "•") .. " "
      .. ns.Color("ffffd200", item[1]) .. ": " .. item[2]
  end
  text:SetText(table.concat(lines, "\n\n"))

  local ok = Skin.Button(window, "OK", 100, 22)
  ok:SetPoint("BOTTOM", 0, 12)
  ok:SetScript("OnClick", function() window:Hide() end)

  local height = tonumber(text:GetStringHeight()) or 400
  window:SetHeight(top + height + 56)
end

--- Open the What's new window, and note this version's as seen.
function ns.ShowWhatsNew()
  if not window then build() end
  window:Show()
  if ns.db then ns.db.newsSeen = ns.WHATS_NEW.version end
end

-- The first time in the world with a version not shown yet: open it, a moment after the
-- loading screen.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event)
  if event ~= "PLAYER_ENTERING_WORLD" then return end
  self:UnregisterAllEvents()
  if not ns.db or ns.db.newsSeen == ns.WHATS_NEW.version then return end
  if C_Timer and C_Timer.After then
    C_Timer.After(3, ns.ShowWhatsNew)
  else
    ns.ShowWhatsNew()
  end
end)
