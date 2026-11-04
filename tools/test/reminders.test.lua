-- Reminders.lua: timers, holding during combat, boss encounters and cinematics, the popup's
-- three buttons, "keep reminding after checked", and login versus /reload.

-- Permissive WoW widget stand-in. Show and Hide run the frame's OnShow/OnHide script and hooks.
local allFrames = {}
local function fire(frame, event)
  if frame.scripts[event] then frame.scripts[event](frame) end
  for _, hook in ipairs(frame.hooks[event] or {}) do hook(frame) end
end
local function mock(name)
  local m = { scripts = {}, hooks = {}, events = {}, shown = true, name = name }
  allFrames[#allFrames + 1] = m
  return setmetatable(m, { __index = function(_, key)
    if key:match("^Create") then return function() return mock() end end
    if key == "SetScript" then return function(s, ev, fn) s.scripts[ev] = fn; s.hooks[ev] = nil end end
    if key == "HookScript" then return function(s, ev, fn) s.hooks[ev] = s.hooks[ev] or {}; table.insert(s.hooks[ev], fn) end end
    if key == "RegisterEvent" then return function(s, ev) s.events[ev] = true end end
    if key == "Show" then return function(s) if not s.shown then s.shown = true; fire(s, "OnShow") end end end
    if key == "Hide" then return function(s) if s.shown then s.shown = false; fire(s, "OnHide") end end end
    if key == "IsShown" then return function(s) return s.shown end end
    if key == "SetShown" then return function(s, v) if v then s:Show() else s:Hide() end end end
    if key == "SetText" then return function(s, t) s.text = t end end
    if key:match("^Get") then return function() return 100 end end
    return function() end
  end })
end

local NOW = os.time({ year = 2026, month = 10, day = 29, hour = 12, min = 0, sec = 0 })
date = function(fmt, t) return os.date(fmt, t or NOW) end
time = function(t) if t then return os.time(t) end return NOW end
local function wait(minutes) NOW = NOW + minutes * 60 end
local inCombat, inEncounter = false, false
InCombatLockdown = function() return inCombat end
UnitAffectingCombat = function() return inCombat end
IsEncounterInProgress = function() return inEncounter end
CinematicFrame = mock(); CinematicFrame.shown = false
CreateFrame = function(_, name, parent) local m = mock(name); m.parent = parent; return m end
UIParent, GameTooltip = mock(), mock()
UISpecialFrames = {}
local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, message) chat[#chat + 1] = message end }
local function lastChat() return (chat[#chat] or ""):gsub("^.-:|r ", "") end
SlashCmdList = {}
IsInGuild = function() return false end
local ticker
C_Timer = { After = function(_, fn) fn() end, NewTicker = function(_, fn) ticker = fn; return {} end }
C_ChatInfo = { SendChatMessage = function() end }

local DD = {}
for _, src in ipairs({ SRC.Core, SRC.UI, SRC.Links, SRC.Settings, SRC.Reminders }) do
  assert(load(src))("DivineDailies", DD)
end

local passes, failures = 0, 0
local function check(name, got, want)
  if got == want then passes = passes + 1
  else failures = failures + 1; print(("FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want))) end
end

-- Log in.
local function eventFrame(event)
  for _, f in ipairs(allFrames) do if f.events[event] then return f end end
end
local loader = eventFrame("ADDON_LOADED")
loader.scripts.OnEvent(loader, "ADDON_LOADED", "DivineDailies")
local events = eventFrame("PLAYER_REGEN_ENABLED")
local function login(initial) events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD", initial) end
login(true)
check("ticker started", ticker ~= nil, true)

local function popup() for _, f in ipairs(allFrames) do if f.name == "DivineDailiesReminder" then return f end end end
local function popupShown() local p = popup(); return p ~= nil and p.shown end
-- The popup's visible rows, as their messages in alphabetical order, one per line.
local function popupText()
  local lines = {}
  for _, f in ipairs(allFrames) do
    if rawget(f, "message") and f.shown then lines[#lines + 1] = f.message.text end
  end
  table.sort(lines)
  return table.concat(lines, "\n")
end
local ROW_LABELS = { ["CLOSE"] = true, ["SNOOZE 10 MIN"] = true, ["DONE FOR TODAY"] = true }
-- Clicks a button by its label. Popup buttons must be on a visible row; "which" picks the row
-- whose message contains it (otherwise the first visible row).
local function click(label, which)
  for _, f in ipairs(allFrames) do
    if f.scripts.OnClick and rawget(f, "labelText") == label then
      local row = rawget(f, "parent")
      local isRow = row and rawget(row, "message")
      if not ROW_LABELS[label] or (isRow and row.shown and (not which or row.message.text:find(which, 1, true))) then
        f.scripts.OnClick(f)
        return true
      end
    end
  end
  error("no button " .. label .. (which and (" for " .. which) or ""))
end
-- Record each button's label: the label FontString is the next mock created after the button.
local function indexButtons()
  for i, f in ipairs(allFrames) do
    local nextFrame = allFrames[i + 1]
    if nextFrame and type(rawget(nextFrame, "text")) == "string" then f.labelText = rawget(f, "labelText") or nextFrame.text end
  end
end
local function tick(minutes) wait(minutes or 0); ticker() end
local hydrate = function() return DD.db.reminders.hydrate end
local movement = function() return DD.db.reminders.movement end

-- Off by default.
tick(240)
check("off by default: no popup", popupShown(), false)
check("hydrate off", hydrate().enabled, false)
check("movement off", movement().enabled, false)
check("hydrate default 30 min", hydrate().minutes, 30)
check("movement default 60 min", movement().minutes, 60)
check("hydrate keeps reminding by default", hydrate().repeating, true)
check("movement stops once checked by default", movement().repeating, false)

-- Turn on hydrate the way the settings window does: enabled, timer restarted.
hydrate().enabled = true; hydrate().nextDue = NOW + 30 * 60
tick(29)
check("29 min: nothing yet", popupShown(), false)
tick(1)
check("30 min: popup", popupShown(), true)
indexButtons()
check("popup message", popupText(), "Time to hydrate!")
tick(30)
check("no second popup while one is open", popupText(), "Time to hydrate!")

-- DONE restarts the full interval.
click("CLOSE")
check("DONE closes", popupShown(), false)
check("DONE restarts timer", hydrate().nextDue, NOW + 30 * 60)
check("DONE says when the next one is", lastChat(), "HYDRATE: next reminder at 5:30 PM.")

-- Combat holds the reminder; leaving combat shows it at once.
inCombat = true
tick(30)
check("held in combat", popupShown(), false)
tick(5)
check("still held", popupShown(), false)
inCombat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
check("shown when combat ends", popupShown(), true)

-- SNOOZE: back in 10 minutes.
click("SNOOZE 10 MIN")
check("snooze timer", hydrate().nextDue, NOW + 10 * 60)
check("SNOOZE says until when", lastChat(), "HYDRATE: snoozed until 5:45 PM.")
tick(9); check("snoozed 9 min", popupShown(), false)
tick(1); check("snooze over", popupShown(), true)
click("CLOSE")

-- Boss encounters and cinematics hold it too (out of combat between pulls counts).
inEncounter = true
tick(30); check("held in boss encounter", popupShown(), false)
inEncounter = false
CinematicFrame.shown = true
tick(1); check("held during cinematic", popupShown(), false)
CinematicFrame.shown = false
tick(1); check("shown after cinematic", popupShown(), true)

-- Hiding the whole game UI (Alt+Z, cutscenes) fires OnHide while the pop-up is still shown:
-- nothing is answered.
local dueBefore = hydrate().nextDue
popup().scripts.OnHide(popup())
check("UI hide answers nothing", hydrate().nextDue, dueBefore)
check("UI hide keeps the row", popupText(), "Time to hydrate!")

-- Escape (closing without a button) counts as DONE.
popup():Hide()
check("escape restarts timer", hydrate().nextDue, NOW + 30 * 60)
check("Escape says it was closed", lastChat():match("^HYDRATE: closed, next reminder at ") ~= nil, true)
check("Escape defaults to DONE", DD.db.settings.reminderEscape, "done")

-- Escape can be set to SNOOZE or DONE FOR TODAY instead.
DD.db.settings.reminderEscape = "snooze"
hydrate().nextDue = NOW; tick(0)
popup():Hide()
check("Escape as SNOOZE", hydrate().nextDue, NOW + 10 * 60)
check("Escape as SNOOZE says so", lastChat():match("^HYDRATE: closed, snoozed until ") ~= nil, true)
DD.db.settings.reminderEscape = "today"
DD.db.daily.hydrate = nil
hydrate().nextDue = NOW; tick(0)
popup():Hide()
check("Escape as DONE FOR TODAY", hydrate().doneDay, DD.db.dayKey)
check("Escape as DONE FOR TODAY checks off", DD.db.daily.hydrate, true)
check("Escape as DONE FOR TODAY says so", lastChat(), "HYDRATE: closed, done for today, and checked off.")
DD.db.settings.reminderEscape = "bogus"
hydrate().doneDay = nil; DD.db.daily.hydrate = nil
hydrate().nextDue = NOW; tick(0)
popup():Hide()
check("unknown Escape setting acts as DONE", hydrate().nextDue, NOW + 30 * 60)
DD.db.settings.reminderEscape = "done"

-- Both due at once: one popup with both messages.
movement().enabled = true; movement().nextDue = NOW + 30 * 60
tick(30)
check("combined popup", popupText(), "Time to hydrate!\nTime to move your body!")

-- Each row has its own buttons: DONE on HYDRATE leaves MOVE YOUR BODY waiting.
click("CLOSE", "hydrate")
check("hydrate row answered", hydrate().nextDue, NOW + 30 * 60)
check("popup stays open for the other row", popupShown(), true)
check("only movement left", popupText(), "Time to move your body!")
click("SNOOZE 10 MIN", "move")
check("last row closes popup", popupShown(), false)
check("movement snoozed", movement().nextDue, NOW + 10 * 60)
-- A reminder that comes due while the popup is open joins it as a new row.
tick(10)
check("movement back after snooze", popupText(), "Time to move your body!")
hydrate().nextDue = NOW
tick(0)
check("hydrate joins as a row", popupText(), "Time to hydrate!\nTime to move your body!")

-- DONE FOR TODAY on each row silences both until the next daily reset.
DD.db.daily.hydrate, DD.db.daily.movement = nil, nil
click("DONE FOR TODAY", "hydrate")
check("movement row still waiting", popupText(), "Time to move your body!")
check("DONE FOR TODAY says checked off", lastChat(), "HYDRATE: done for today, and checked off.")
click("DONE FOR TODAY", "move")
check("done for today marks the day", hydrate().doneDay, DD.db.dayKey)
check("done for today checks off HYDRATE", DD.db.daily.hydrate, true)
check("done for today checks off MOVE YOUR BODY", DD.db.daily.movement, true)
tick(60); tick(60); tick(60)
check("quiet for the rest of the day", popupShown(), false)
-- Next day (default reset is midnight): reminders come back within one interval.
NOW = os.time({ year = 2026, month = 10, day = 30, hour = 9, min = 0, sec = 0 }); ticker()
tick(60)
check("back the next day", popupShown(), true)
popup():Hide() -- Escape: DONE for both rows.
check("escape answers every row", movement().nextDue, NOW + movement().minutes * 60)

-- With "also checks it off" turned off, DONE FOR TODAY only silences the reminder.
hydrate().checkOnDone = false
DD.db.daily.hydrate = nil
hydrate().nextDue = NOW
tick(0)
click("DONE FOR TODAY")
check("silences without checking off", DD.db.daily.hydrate, nil)
check("DONE FOR TODAY without check-off says so", lastChat(), "HYDRATE: done for today. Reminders resume after your daily reset.")
hydrate().checkOnDone = true; hydrate().doneDay = nil

-- MOVE YOUR BODY stops once its box is checked (not repeating); HYDRATE keeps going.
DD.db.daily.movement = true
DD.db.daily.hydrate = true
hydrate().nextDue = NOW; movement().nextDue = NOW
tick(0)
check("checked hydrate still reminds", popupText(), "Time to hydrate!")
click("CLOSE")
-- Turning repeating on for movement brings its reminder back.
movement().repeating = true; movement().nextDue = NOW
tick(0)
check("repeating movement reminds after checked", popupText(), "Time to move your body!")
click("CLOSE")

-- /dailies reset daily undoes DONE FOR TODAY and restarts the timers.
hydrate().doneDay = DD.db.dayKey; movement().doneDay = DD.db.dayKey
DD.db.daily.hydrate = true
SlashCmdList.DIVINEDAILIES("reset daily")
check("reset daily clears checks", DD.db.daily.hydrate, nil)
check("reset daily undoes hydrate's DONE FOR TODAY", hydrate().doneDay, nil)
check("reset daily undoes movement's DONE FOR TODAY", movement().doneDay, nil)
check("reset daily restarts timer", hydrate().nextDue, NOW + hydrate().minutes * 60)

-- A /reload keeps the countdown; a fresh login starts it over.
hydrate().nextDue = NOW + 5 * 60
login(false)
check("reload keeps countdown", hydrate().nextDue, NOW + 5 * 60)
login(true)
check("login restarts timer", hydrate().nextDue, NOW + 30 * 60)

-- Bad saved values fall back to the defaults.
DD.db.reminders.hydrate = { enabled = "yes", minutes = 7, repeating = 3, nextDue = "soon" }
tick(0)
check("bad enabled -> off", hydrate().enabled, false)
check("bad minutes -> default", hydrate().minutes, 30)
check("bad repeating -> default", hydrate().repeating, true)
check("missing checkOnDone -> on", hydrate().checkOnDone, true)
check("bad nextDue -> number", type(hydrate().nextDue), "number")

-- The settings window and TEST preview build and leave timers alone.
SlashCmdList.DIVINEDAILIES("reminders")
indexButtons()
local function hasText(text)
  for _, f in ipairs(allFrames) do if rawget(f, "text") == text then return true end end
  return false
end
check("Escape label uses the pastor's wording", hasText("When hitting ESC the popup will:"), true)
check("Escape choice shows CLOSE by default", hasText("CLOSE"), true)
local before = hydrate().nextDue
click("TEST REMINDER")
check("test shows popup", popupShown(), true)
check("test shows both messages", popupText(), "Time to hydrate!\nTime to move your body!")
click("DONE FOR TODAY")
check("test leaves timers alone", hydrate().nextDue, before)
popup():Hide()
check("test says nothing changed", lastChat(), "Test reminder closed. No timers were changed.")
check("test leaves day alone", hydrate().doneDay == DD.db.dayKey, false)

-- The tab's checkboxes, per reminder in build order: "Keep reminding", "DONE FOR TODAY also
-- checks it off", then "On".
local boxes = {}
for _, f in ipairs(allFrames) do if rawget(f, "SetChecked") then boxes[#boxes + 1] = f end end
check("six checkboxes", #boxes, 6)
local keepHydrate, checkOffHydrate, onHydrate = boxes[1], boxes[2], boxes[3]
local keepMovement, checkOffMovement, onMovement = boxes[4], boxes[5], boxes[6]
check("DONE FOR TODAY checks off by default", hydrate().checkOnDone, true)
checkOffHydrate.scripts.OnClick(checkOffHydrate)
check("check-off box toggles", hydrate().checkOnDone, false)
checkOffHydrate.scripts.OnClick(checkOffHydrate)
local wasOn, wasKeep = hydrate().enabled, movement().repeating
onHydrate.scripts.OnClick(onHydrate)
check("On toggles hydrate", hydrate().enabled, not wasOn)
check("On restarts timer", hydrate().nextDue, NOW + hydrate().minutes * 60)
keepMovement.scripts.OnClick(keepMovement)
check("Keep reminding toggles movement", movement().repeating, not wasKeep)
check("hydrate repeating untouched", hydrate().repeating, true)
print(("%d passed, %d failed"):format(passes, failures))
if failures > 0 then error("tests failed") end
