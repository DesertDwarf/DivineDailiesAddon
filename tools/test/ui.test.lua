-- Smoke test: builds every window through a permissive stand-in for the WoW widget API,
-- then exercises the copyable-link popup and the Escape order.
-- Permissive WoW widget stand-in: any method works; a few behave like the real thing.
local allFrames = {}
local function mock(name)
  local m = { scripts = {}, hooks = {}, shown = true, name = name }
  allFrames[#allFrames + 1] = m
  return setmetatable(m, { __index = function(self, key)
    if key:match("^Create") then return function() return mock() end end
    if key == "SetScript" then return function(s, ev, fn) s.scripts[ev] = fn end end
    if key == "HookScript" then return function(s, ev, fn) s.hooks[ev] = s.hooks[ev] or {}; table.insert(s.hooks[ev], fn) end end
    if key == "Show" then return function(s) if not s.shown then s.shown = true; for _, f in ipairs(s.hooks.OnShow or {}) do f(s) end end end end
    if key == "Hide" then return function(s) if s.shown then s.shown = false; for _, f in ipairs(s.hooks.OnHide or {}) do f(s) end end end end
    if key == "IsShown" then return function(s) return s.shown end end
    if key == "SetShown" then return function(s, v) if v then s:Show() else s:Hide() end end end
    if key == "SetText" then return function(s, t) s.text = t end end
    if key == "GetText" then return function(s) return s.text end end
    if key == "HighlightText" then return function(s) s.highlighted = true end end
    if key:match("^Get") then return function() return 100 end end
    return function() end
  end })
end
CreateFrame = function(_, name) return mock(name) end
UIParent, GameTooltip = mock(), mock()
UISpecialFrames = {}
date, time = os.date, os.time
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
SlashCmdList = {}
IsInGuild = function() return false end
IsControlKeyDown = function() return true end
C_Timer = { After = function(_, fn) fn() end }
C_ChatInfo = { SendChatMessage = function() end }

local DD = {}
for _, src in ipairs({ SRC.Core, SRC.Verses, SRC.UI, SRC.Links, SRC.Settings, SRC.Verse, SRC.Reminders }) do
  assert(load(src))("DivineDailies", DD)
end
DD.VERSES_LINK, DD.VERSES_LINK_LABEL = "https://www.bible.com", "www.bible.com" -- exercise the YouVersion credit
DD.VERSES_COPYRIGHT = "Test copyright notice" -- exercise the copyright tooltip

local passes, failures = 0, 0
local function check(name, got, want)
  if got == want then passes = passes + 1 else failures = failures + 1; print(("FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want))) end
end
local loader; for _, f in ipairs(allFrames) do if f.scripts.OnEvent and not loader then loader = f end end -- Core.lua's, created first
loader.scripts.OnEvent(loader, "ADDON_LOADED", "DivineDailies")
check("main frame built", DD.mainFrame ~= nil, true)
DD.mainFrame:Show()
DD.toggleSettings()
DD.toggleVerse()
SlashCmdList.DIVINEDAILIES("help")

-- Find the link buttons and click them.
local links = {}
for _, f in ipairs(allFrames) do
  if f.scripts.OnClick and f.text and type(f.text) == "table" and f.text.text then links[f.text.text] = f end
end
check("church link exists", links["xpchurch.com"] ~= nil, true)
check("bible.com link exists", links["www.bible.com"] ~= nil, true)
links["xpchurch.com"].scripts.OnClick()
local popup; for _, f in ipairs(allFrames) do if f.name == "DivineDailiesLink" then popup = f end end
check("popup shown", popup.shown, true)
check("popup url", popup.box.text, "https://xpchurch.com")
check("popup selected", popup.box.highlighted, true)
popup.box.scripts.OnTextChanged(popup.box, true); popup.box.text = "typed"; popup.box.scripts.OnTextChanged(popup.box, true)
check("read-only", popup.box.text, "https://xpchurch.com")
check("escape entry is the popup", UISpecialFrames[1], "DivineDailiesLink")
popup.box.scripts.OnKeyDown(popup.box, "C")
check("closes after Ctrl+C", popup.shown, false)
check("escape entry back to verse", UISpecialFrames[1], "DivineDailiesVerse")
links["www.bible.com"].scripts.OnClick()
check("bible url", popup.box.text, "https://www.bible.com")
links["www.bible.com"].scripts.OnEnter(links["www.bible.com"]); links["www.bible.com"].scripts.OnLeave(links["www.bible.com"])
-- Hovering the verse credit shows the copyright notice.
local credit; for _, f in ipairs(allFrames) do if f.scripts.OnEnter and rawget(f, "text") == nil then credit = f end end
check("copyright credit hoverable", credit ~= nil, true)
if credit then credit.scripts.OnEnter(credit); credit.scripts.OnLeave(credit) end
-- Settings has GENERAL and REMINDERS tabs; /dailies reminders opens it on REMINDERS.
local settingsFrame; for _, f in ipairs(allFrames) do if f.name == "DivineDailiesSettings" then settingsFrame = f end end
check("settings frame built", settingsFrame ~= nil, true)
SlashCmdList.DIVINEDAILIES("reminders")
check("reminders opens settings", settingsFrame.shown, true)
check("checkboxes: 3 per reminder + SCRIPTURE in the verse window", (function() local n = 0; for _, f in ipairs(allFrames) do if rawget(f, "SetChecked") then n = n + 1 end end; return n end)(), 7)

-- The verse window's "Mark SCRIPTURE done for today" checks the habit like the checklist does.
local verseFrame; for _, f in ipairs(allFrames) do if f.name == "DivineDailiesVerse" then verseFrame = f end end
local scriptureCheck = verseFrame.scriptureCheck
DD.db.daily.scripture = nil
scriptureCheck.scripts.OnClick(scriptureCheck)
check("verse checkbox checks SCRIPTURE", DD.db.daily.scripture, true)
scriptureCheck.scripts.OnClick(scriptureCheck)
check("verse checkbox unchecks SCRIPTURE", DD.db.daily.scripture, false)
check("checkbox shown on today's verse", scriptureCheck.shown, true)
verseFrame.previous.scripts.OnClick(verseFrame.previous)
check("checkbox hidden on earlier days", scriptureCheck.shown, false)
verseFrame.today.scripts.OnClick(verseFrame.today)
check("checkbox back on today", scriptureCheck.shown, true)
-- The checklist redraws whenever it opens, e.g. after the reminder timer started a new day.
local function progressTexts()
  local t = {}
  for _, f in ipairs(allFrames) do
    local text = rawget(f, "text")
    if type(text) == "string" and text:match("^%d+ / 7$") then t[#t + 1] = text end
  end
  return table.concat(t, ",")
end
for _, item in ipairs(DD.DAILY_ITEMS) do DD.db.daily[item.id] = true end
DD.refreshAll()
check("shows 7 / 7", progressTexts():match("7 / 7") ~= nil, true)
DD.mainFrame:Hide()
DD.db.daily = {} -- what a new day does while the window is closed
DD.mainFrame:Show()
check("redrawn on open", progressTexts():match("7 / 7") == nil, true)

print(("%d passed, %d failed"):format(passes, failures))
if failures > 0 then error("tests failed") end
