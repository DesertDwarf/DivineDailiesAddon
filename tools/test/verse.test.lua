-- Verse.lua: which verse each day shows, how far back and forward players can go,
-- and the Escape order across windows (UI.lua's DD.closeWithEscape).

local NOW
local function at(y, mo, d, h, mi) NOW = os.time({ year = y, month = mo, day = d, hour = h, min = mi or 0 }) end
date = function(fmt, t) return os.date(fmt, t or NOW) end
time = function(t) return os.time(t) end
UISpecialFrames = { "SomeoneElsesFrame" }
CreateFrame = function() return { RegisterEvent = function() end, UnregisterEvent = function() end, SetScript = function() end } end
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
SlashCmdList = {}

local DD = {}
assert(load(SRC.Core, "Core.lua"))("DivineDailies", DD)
assert(load(SRC.Verses, "Verses.lua"))("DivineDailies", DD)
assert(load(SRC.UI, "UI.lua"))("DivineDailies", DD)
assert(load(SRC.Verse, "Verse.lua"))("DivineDailies", DD)
DD.refreshAll = function() end

local passes, failures = 0, 0
local function check(name, got, want)
  if got == want then passes = passes + 1
  else failures = failures + 1; print(("FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want))) end
end

-- Verse lookup
at(2026, 10, 17, 12); DD.ensureDatabase()
local v = DD.verseFor(0)
check("today date text", v.dateText, "Saturday, October 17")
check("today is day 290", v.reference, DD.VERSES[290][1])
check("today: no forward", v.canGoForward, false)
check("today: can go back", v.canGoBack, true)
check("yesterday is day 289", DD.verseFor(1).reference, DD.VERSES[289][1])
check("yesterday: can go forward", DD.verseFor(1).canGoForward, true)
check("back to Jan 1 allowed", DD.verseFor(289).dateText, "Thursday, January 1")
check("Jan 1: no further back", DD.verseFor(289).canGoBack, false)
check("Jan 2: can go back", DD.verseFor(288).canGoBack, true)
-- The open day follows the daily reset
DD.setReset("daily", 4 * 60)
at(2026, 10, 18, 2); DD.ensureDatabase()
check("2 AM with 4 AM reset shows yesterday", DD.verseFor(0).dateText, "Saturday, October 17")
at(2026, 10, 18, 4); DD.ensureDatabase()
check("4 AM shows new day", DD.verseFor(0).dateText, "Sunday, October 18")
-- Leap years: Dec 31 2028 is day 366
DD.db.dayKey = "2028-12-31"
check("leap Dec 31 -> day 366", DD.verseFor(0).reference, DD.VERSES[366][1])
DD.db.dayKey = "2027-12-31"
check("non-leap Dec 31 -> day 365", DD.verseFor(0).reference, DD.VERSES[365][1])
DD.db.dayKey = "2027-01-03"
check("Jan 3: 2 back is Jan 1", DD.verseFor(2).canGoBack, false)
check("data covers all days", (function() for day = 1, 366 do if not DD.VERSES[day] then return day end end return "all" end)(), "all")

-- Escape stack
local function fakeFrame()
  local f = { hooks = { OnShow = {}, OnHide = {} }, shown = false }
  function f:HookScript(event, fn) table.insert(self.hooks[event], fn) end
  function f:IsShown() return self.shown end
  function f:Show() if not self.shown then self.shown = true; for _, fn in ipairs(self.hooks.OnShow) do fn(self) end end end
  function f:Hide() if self.shown then self.shown = false; for _, fn in ipairs(self.hooks.OnHide) do fn(self) end end end
  return f
end
local frames = { DivineDailiesFrame = fakeFrame(), DivineDailiesSettings = fakeFrame(), DivineDailiesVerse = fakeFrame() }
-- Same as the game: hide every listed frame that is shown, in one pass.
local function pressEscape()
  for _, name in pairs(UISpecialFrames) do
    local f = frames[name]
    if f and f.shown then f:Hide() end
  end
end
table.insert(UISpecialFrames, "DivineDailiesFrame")
for name, f in pairs(frames) do DD.closeWithEscape(f, name) end
local main, settings, verse = frames.DivineDailiesFrame, frames.DivineDailiesSettings, frames.DivineDailiesVerse
main:Show(); settings:Show(); verse:Show()
pressEscape(); check("esc 1 closes verse only", verse.shown == false and settings.shown and main.shown, true)
pressEscape(); check("esc 2 closes settings only", settings.shown == false and main.shown, true)
pressEscape(); check("esc 3 closes main", main.shown, false)
verse:Show(); main:Show()
pressEscape(); check("most recent (main) first", main.shown == false and verse.shown, true)
pressEscape(); check("then verse", verse.shown, false)
main:Show(); verse:Show(); settings:Show(); verse:Hide()
pressEscape(); check("after closing verse by hand, settings next", settings.shown == false and main.shown, true)
pressEscape(); check("then main", main.shown, false)
-- Hiding the whole game UI (Alt+Z) fires OnHide while the frame is still shown; nothing changes.
main:Show(); settings:Show()
for _, fn in ipairs(settings.hooks.OnHide) do fn(settings) end
for _, fn in ipairs(main.hooks.OnHide) do fn(main) end
check("UI hide keeps Escape on settings", UISpecialFrames[2], "DivineDailiesSettings")
for _, fn in ipairs(main.hooks.OnShow) do fn(main) end
for _, fn in ipairs(settings.hooks.OnShow) do fn(settings) end
pressEscape(); check("after UI returns, Escape still closes settings first", settings.shown == false and main.shown, true)
pressEscape(); check("then main", main.shown, false)
check("one addon entry only", #UISpecialFrames, 2)
check("other addons' entries untouched", UISpecialFrames[1], "SomeoneElsesFrame")
check("entry rests on main name", UISpecialFrames[2], "DivineDailiesFrame")

print(("%d passed, %d failed"):format(passes, failures))
if failures > 0 then error("tests failed") end
