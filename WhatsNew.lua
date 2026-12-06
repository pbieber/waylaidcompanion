--[[
What's new: a window listing what changed in this version, a line each. It opens by
itself the first time a character logs in with a new version (ns.db.newsSeen keeps the
version last shown), and from the What's new button under Options.

Each release replaces ns.WHATS_NEW with its own version and changes.
]]

local _, ns = ...

ns.WHATS_NEW = {
  version = "0.14.0",
  items = {
    { "Leave writs out", "Click the X at the end of a row on the Turn-ins page to leave a writ, or all of an "
      .. "NPC's writs, out of the zone's cost, out of buying the zone and out of the wishlist. "
      .. "Left out rows turn red, click the X again to count them back in" },
    { "Full AH scan", "The download sometimes misses items that are listed. Those are now searched right "
      .. "after it instead of showing no price" },
    { "Turn-ins", "7 more writs have a known turn-in, 146 of 150 now" },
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
