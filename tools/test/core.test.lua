-- Core.lua: reset periods, user-chosen reset times, guild-post suppression, time parsing,
-- saved-value recovery, and the daylight-saving repeated hour.

local NOW
local WALL -- When set, date("*t") returns this wall-clock reading instead of NOW.
local function at(y, mo, d, h, mi) NOW = os.time({ year = y, month = mo, day = d, hour = h, min = mi, sec = 0 }) end
date = function(fmt, t)
  if fmt == "*t" and not t and WALL then
    return { year = WALL[1], month = WALL[2], day = WALL[3], hour = WALL[4], min = WALL[5], sec = 0,
             wday = os.date("*t", os.time({ year = WALL[1], month = WALL[2], day = WALL[3], hour = 12 })).wday }
  end
  return os.date(fmt, t or NOW)
end
time = function(t) return os.time(t) end
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
local guildPosts = 0
IsInGuild = function() return true end
C_ChatInfo = { SendChatMessage = function() guildPosts = guildPosts + 1 end }
SlashCmdList = {}
local loaderScript
CreateFrame = function()
  return { RegisterEvent = function() end, UnregisterEvent = function() end,
           SetScript = function(_, _, fn) loaderScript = fn end }
end

local DD = {}
assert(load(SRC.Core, "Core.lua"))("DivineDailies", DD)
DD.refreshAll = function() DD.ensureDatabase() end
DD.createMainFrame = function() end
DD.mainFrame = { Show = function() end, Hide = function() end }

local failures, passes = 0, 0
local function check(name, got, want)
  if got == want then passes = passes + 1
  else failures = failures + 1; print(("FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want))) end
end
local function slash(s) SlashCmdList.DIVINEDAILIES(s) end
local function keys() DD.ensureDatabase(); return DD.db.dayKey, DD.db.weekKey end

-- Load
at(2026, 10, 16, 12, 0) -- Friday
loaderScript(nil, "ADDON_LOADED", "DivineDailies")
check("slash registered", SLASH_DIVINEDAILIES3, "/xpc")

-- Defaults reproduce the pastor's schedule: midnight, Saturday 23:59
at(2026, 10, 17, 23, 58); local d, w = keys()
check("default day key Sat 23:58", d, "2026-10-17"); check("default week Sat 23:58", w, "2026-10-10")
at(2026, 10, 17, 23, 59); d, w = keys()
check("default week Sat 23:59", w, "2026-10-17")
at(2026, 10, 18, 0, 0); d, w = keys()
check("default day key Sun 00:00", d, "2026-10-18"); check("default week Sun 00:00", w, "2026-10-17")
at(2026, 10, 24, 23, 58); d, w = keys()
check("default week next Sat 23:58", w, "2026-10-17")

-- Daily reset at 04:00 (keys only move forward, so start a fresh database at Oct 16)
DivineDailiesDB = nil
at(2026, 10, 16, 12, 0); keys()
DD.db.daily = { prayer = true }
slash("reset-time daily 4:00 am")
check("daily minutes", DD.db.settings.dailyResetMinutes, 240)
check("checks kept after change", DD.db.daily.prayer, true)
at(2026, 10, 17, 3, 59); d = keys()
check("03:59 still yesterday", d, "2026-10-16"); check("checks survive 03:59", DD.db.daily.prayer, true)
at(2026, 10, 17, 4, 0); d = keys()
check("04:00 new day", d, "2026-10-17"); check("checks cleared at 04:00", DD.db.daily.prayer, nil)

-- Changing the reset after a guild post must not allow a second post
at(2026, 10, 18, 2, 0) -- before 04:00: the open day is the 17th
keys()
for _, item in ipairs(DD.DAILY_ITEMS) do DD.db.daily[item.id] = true end
DD.announceCompletion("daily")
check("first completion posts", guildPosts, 1)
slash("reset-time daily 12:00 am") -- the open day becomes the 18th
check("day re-keyed", DD.db.dayKey, "2026-10-18")
check("all checks kept", DD.countChecked(DD.DAILY_ITEMS, DD.db.daily), 7)
DD.db.daily.sleep = nil; DD.db.daily.sleep = true
DD.announceCompletion("daily")
check("no second post after re-key", guildPosts, 1)

-- Weekly: Monday 04:00
slash("reset-time weekly monday 4am")
check("weekly day", DD.db.settings.weeklyResetDay, 2)
check("weekly minutes", DD.db.settings.weeklyResetMinutes, 240)
at(2026, 10, 19, 3, 59); d, w = keys(); check("Mon 03:59 prior week", w, "2026-10-12")
at(2026, 10, 19, 4, 0); d, w = keys(); check("Mon 04:00 new week", w, "2026-10-19")
at(2026, 10, 25, 23, 0); d, w = keys(); check("Sun still in week", w, "2026-10-19")
slash("reset-time weekly sun")
check("day only keeps time", DD.db.settings.weeklyResetMinutes, 240)
check("day only sets day", DD.db.settings.weeklyResetDay, 1)

-- Time parsing
local function parsed(text)
  DD.db.settings.dailyResetMinutes = 999
  slash("reset-time daily " .. text)
  return DD.db.settings.dailyResetMinutes ~= 999 and DD.db.settings.dailyResetMinutes or nil
end
check("4am", parsed("4am"), 240); check("4 pm", parsed("4 pm"), 960)
check("12am", parsed("12am"), 0); check("12:30pm", parsed("12:30pm"), 750)
check("23:59", parsed("23:59"), 1439); check("0:15", parsed("0:15"), 15)
check("24:00 rejected", parsed("24:00"), nil); check("13pm rejected", parsed("13pm"), nil)
check("0am rejected", parsed("0am"), nil); check("4:60 rejected", parsed("4:60"), nil)
check("words rejected", parsed("noon"), nil)
local dayBefore = DD.db.settings.weeklyResetDay
slash("reset-time weekly su 4am")
check("two-letter day rejected", DD.db.settings.weeklyResetDay, dayBefore)

-- Corrupt saved values fall back to defaults
DD.db.settings.dailyResetMinutes = 1440; DD.db.settings.weeklyResetDay = 8; DD.db.settings.weeklyResetMinutes = 3.5
DD.ensureDatabase()
check("bad daily -> default", DD.db.settings.dailyResetMinutes, 0)
check("bad day -> default", DD.db.settings.weeklyResetDay, 7)
check("bad weekly -> default", DD.db.settings.weeklyResetMinutes, 1439)

-- formatTime
check("fmt 0", DD.formatTime(0), "12:00 AM"); check("fmt 1439", DD.formatTime(1439), "11:59 PM")
check("fmt 720", DD.formatTime(720), "12:00 PM"); check("fmt 245", DD.formatTime(245), "4:05 AM")

-- stepMinutes (extracted from Settings.lua)
local stepSrc = SRC.Settings:match("(local function stepMinutes.-\nend)\n")
local step = assert(load(stepSrc .. "\nreturn stepMinutes"))()
check("step 1439 +", step(1439, 1), 0); check("step 1439 -", step(1439, -1), 1425)
check("step 0 -", step(0, -1), 1425); check("step 0 +", step(0, 1), 15)
check("step 240 +", step(240, 1), 255); check("step 247 -", step(247, -1), 240)

-- Daylight saving ends 2026-11-01: 01:00-01:59 happens twice
DivineDailiesDB = nil
at(2026, 10, 31, 12, 0); keys()
slash("reset-time daily 1:30 am")
slash("reset-time weekly sunday 1:30 am")
WALL = { 2026, 11, 1, 1, 29 }; keys()
WALL = { 2026, 11, 1, 1, 30 }; keys() -- first 1:30: the new day and week open
local dayAfterReset, weekAfterReset = DD.db.dayKey, DD.db.weekKey
check("DST day opened", dayAfterReset, "2026-11-01")
DD.db.daily.prayer = true; DD.db.weekly.service = true
WALL = { 2026, 11, 1, 1, 59 }; keys()
WALL = { 2026, 11, 1, 1, 0 }; keys() -- clocks go back to 1:00
check("DST repeat hour keeps day key", DD.db.dayKey, dayAfterReset)
check("DST repeat hour keeps daily checks", DD.db.daily.prayer, true)
check("DST repeat hour keeps week key", DD.db.weekKey, weekAfterReset)
check("DST repeat hour keeps weekly checks", DD.db.weekly.service, true)
WALL = { 2026, 11, 1, 1, 30 }; keys() -- second 1:30
check("DST second 1:30 keeps daily checks", DD.db.daily.prayer, true)
check("DST second 1:30 keeps weekly checks", DD.db.weekly.service, true)
WALL = { 2026, 11, 2, 1, 30 }; keys()
check("next day still resets", DD.db.daily.prayer, nil)
WALL = nil

-- Damaged saved keys start a fresh period instead of breaking.
WALL = nil
at(2026, 11, 3, 12, 0)
DD.db.dayKey = 20261103; DD.db.weekKey = "garbage"
local ok = pcall(DD.ensureDatabase)
check("damaged keys don't error", ok, true)
check("damaged day key replaced", DD.db.dayKey, "2026-11-03")
check("damaged week key replaced", type(DD.db.weekKey), "string")

-- A clock that was set ahead and then corrected doesn't freeze the lists.
DD.db.daily = { prayer = true }
DD.db.dayKey = "2026-11-08" -- saved while the clock read 5 days ahead
DD.ensureDatabase()
check("future day key replaced", DD.db.dayKey, "2026-11-03")
check("checks from the wrong clock cleared", DD.db.daily.prayer, nil)
DD.db.weekKey = "2026-11-28"
DD.ensureDatabase()
check("future week key replaced", DD.db.weekKey < "2026-11-28", true)
-- One day ahead is the daylight-saving case and is kept.
DD.db.daily = { prayer = true }
DD.db.dayKey = "2026-11-04"
DD.ensureDatabase()
check("one day ahead kept (DST)", DD.db.dayKey, "2026-11-04")
check("its checks kept", DD.db.daily.prayer, true)

print(("%d passed, %d failed"):format(passes, failures))
if failures > 0 then error("tests failed") end
