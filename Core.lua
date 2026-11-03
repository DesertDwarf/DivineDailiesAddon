-- Core.lua
-- Checklist items, saved progress, reset periods, guild announcements and slash commands.

local addonName, DD = ... -- Addon name and the table shared between this addon's files.

DD.DAILY_ITEMS = {
    { id = "prayer",   title = "WORSHIP & PRAYER", description = "Thank God and talk with Him" },
    { id = "scripture",title = "SCRIPTURE",        description = "Verse of the day + 1 Bible chapter" },
    { id = "hydrate",  title = "HYDRATE",          description = "Drink at least 64 oz of water" },
    { id = "healthy",  title = "EAT HEALTHY",      description = "Be intentional with what you eat" },
    { id = "movement", title = "MOVE YOUR BODY",   description = "Stretch, walk, exercise, or stand" },
    { id = "hygiene",  title = "HYGIENE",          description = "Brush your teeth, shower, reset your space" },
    { id = "sleep",    title = "SLEEP",            description = "Go to bed on time and wake up on time" },
}

DD.WEEKLY_ITEMS = {
    { id = "community", title = "CONNECT & COMMUNITY", description = "Check in on a friend, XP Group, or Discord" },
    { id = "service",   title = "CHURCH SERVICE",      description = "Worship with XP Church or a local church" },
    { id = "serve",     title = "SERVE",               description = "Give time to someone beyond yourself" },
    { id = "faith",     title = "SHARE YOUR FAITH",    description = "Invite, encourage, or share the gospel" },
    { id = "outside",   title = "TOUCH GRASS (GO OUTSIDE)", description = "Sunlight, fresh air, leave the house" },
    { id = "planning",  title = "PLAN YOUR WEEK",      description = "Meals, schedule, review your dailies" },
    { id = "sabbath",   title = "SABBATH & SOLITUDE",  description = "One full day of rest and reset" },
}

DD.MIN_SCALE = 0.6
DD.MAX_SCALE = 1.3

local MINUTES_PER_DAY = 24 * 60

-- Indexed like date("*t").wday: Sunday = 1 ... Saturday = 7.
DD.WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

-- Reset times are minutes after local midnight. The defaults are the pastor's:
-- dailies at midnight, weeklies Saturday at 23:59.
local DEFAULTS = {
    openOnLogin = true, announceDaily = true, announceWeekly = true, locked = false, scale = 1,
    reminderEscape = "done", -- What Escape on the reminder pop-up does: "done", "snooze" or "today".
    dailyResetMinutes = 0, weeklyResetDay = 7, weeklyResetMinutes = 23 * 60 + 59,
}

local function isWholeNumberIn(value, low, high)
    return value >= low and value <= high and value == math.floor(value)
end

-- The date that a period began on, as a key. Calendar days are normalized at noon
-- rather than subtracting seconds, so daylight-saving transitions stay safe.
local function periodKey(daysBack)
    local parts = date("*t")
    parts.day = parts.day - daysBack
    parts.hour, parts.min, parts.sec = 12, 0, 0
    return date("%Y-%m-%d", time(parts))
end

local function minutesNow()
    local parts = date("*t")
    return parts.hour * 60 + parts.min, parts.wday
end

-- Before today's reset time, the day that is still open is yesterday.
local function currentDayKey()
    local now = minutesNow()
    return periodKey(now < DD.db.settings.dailyResetMinutes and 1 or 0)
end

-- The week began on the most recent reset day, at its reset time.
local function currentWeekKey()
    local settings = DD.db.settings
    local now, weekday = minutesNow()
    local daysBack = (weekday - settings.weeklyResetDay) % 7
    if daysBack == 0 and now < settings.weeklyResetMinutes then
        daysBack = 7
    end
    return periodKey(daysBack)
end

-- 0 -> "12:00 AM", 1439 -> "11:59 PM".
function DD.formatTime(minutes)
    local hour, minute = math.floor(minutes / 60), minutes % 60
    local hour12 = hour % 12
    if hour12 == 0 then hour12 = 12 end
    return string.format("%d:%02d %s", hour12, minute, hour < 12 and "AM" or "PM")
end

-- Accepts "4:00 am", "4am", "16:00" or "23:59". Returns minutes after midnight, or nil.
local function parseTime(text)
    local hour, minute, suffix = text:match("^(%d%d?):(%d%d)%s*([ap]m)$")
    if not hour then
        hour, suffix = text:match("^(%d%d?)%s*([ap]m)$")
        minute = hour and "0"
    end
    if not hour then
        hour, minute = text:match("^(%d%d?):(%d%d)$")
    end
    if not hour then return nil end
    hour, minute = tonumber(hour), tonumber(minute)
    if minute > 59 then return nil end
    if suffix then
        if hour < 1 or hour > 12 then return nil end
        hour = hour % 12 + (suffix == "pm" and 12 or 0)
    elseif hour > 23 then
        return nil
    end
    return hour * 60 + minute
end

-- Accepts a full day name or its first three letters. Returns a wday index, or nil.
local function parseWeekday(text)
    if #text < 3 then return nil end
    for index, name in ipairs(DD.WEEKDAYS) do
        if name:lower():sub(1, #text) == text then return index end
    end
end

-- Changing a reset time re-dates the open period instead of clearing it, so nobody
-- loses today's checks and a list that already posted to guild can't post again.
function DD.setReset(groupKey, minutes, weekday)
    local db = DD.db
    local keyField = groupKey == "daily" and "dayKey" or "weekKey"
    if groupKey == "daily" then
        db.settings.dailyResetMinutes = minutes
    else
        db.settings.weeklyResetMinutes = minutes
        db.settings.weeklyResetDay = weekday or db.settings.weeklyResetDay
    end
    local newKey = groupKey == "daily" and currentDayKey() or currentWeekKey()
    if db.announced[groupKey] == db[keyField] then db.announced[groupKey] = newKey end
    db[keyField] = newKey
    DD.refreshAll()
    if DD.refreshSettings then DD.refreshSettings() end
end

-- Whole days from one period key ("2026-11-02") to another, or nil if either isn't a date.
-- Measured between noons, so a daylight-saving change can't skew it.
local function daysBetween(fromKey, toKey)
    local function noon(key)
        local year, month, day = key:match("^(%d+)-(%d+)-(%d+)$")
        if not year then return nil end
        return time({ year = tonumber(year), month = tonumber(month), day = tonumber(day), hour = 12 })
    end
    local from, to = noon(fromKey), noon(toKey)
    if not from or not to then return nil end
    return math.floor((to - from) / 86400 + 0.5)
end

-- Whether the current period replaces the saved one. Periods only move forward: when clocks
-- go back for daylight saving an hour repeats, and a reset inside it would otherwise reopen
-- yesterday (or last week) and clear the checks twice. A saved period more than one period
-- ahead, though, means the PC clock was set wrong and has since been corrected, so start over.
-- A missing or damaged saved value also starts over. DD.setReset moves keys back on purpose.
local function isNewPeriod(savedKey, currentKey, periodDays)
    if type(savedKey) ~= "string" then return true end
    local days = daysBetween(savedKey, currentKey)
    if not days then return true end
    return days > 0 or days < -periodDays
end

-- Progress and settings live in DivineDailiesDB (declared in the TOC), shared by every
-- character on the account. The client fills it in before ADDON_LOADED, so this only runs
-- from that event onward. It also starts a new day or week when a reset boundary has passed.
function DD.ensureDatabase()
    if type(DivineDailiesDB) ~= "table" then
        DivineDailiesDB = {}
    end
    local db = DivineDailiesDB
    DD.db = db
    if type(db.settings) ~= "table" then db.settings = {} end
    for key, value in pairs(DEFAULTS) do
        if type(db.settings[key]) ~= type(value) then db.settings[key] = value end
    end
    db.settings.scale = math.max(DD.MIN_SCALE, math.min(DD.MAX_SCALE, db.settings.scale))
    if not isWholeNumberIn(db.settings.dailyResetMinutes, 0, MINUTES_PER_DAY - 1) then
        db.settings.dailyResetMinutes = DEFAULTS.dailyResetMinutes
    end
    if not isWholeNumberIn(db.settings.weeklyResetMinutes, 0, MINUTES_PER_DAY - 1) then
        db.settings.weeklyResetMinutes = DEFAULTS.weeklyResetMinutes
    end
    if not isWholeNumberIn(db.settings.weeklyResetDay, 1, 7) then
        db.settings.weeklyResetDay = DEFAULTS.weeklyResetDay
    end
    if type(db.announced) ~= "table" then db.announced = {} end
    if type(db.daily) ~= "table" then db.daily = {} end
    if type(db.weekly) ~= "table" then db.weekly = {} end

    local today = currentDayKey()
    local week = currentWeekKey()
    if isNewPeriod(db.dayKey, today, 1) then
        db.daily = {}
        db.dayKey = today
    end
    if isNewPeriod(db.weekKey, week, 7) then
        db.weekly = {}
        db.weekKey = week
    end
end

function DD.countChecked(items, values)
    local checked = 0
    for _, item in ipairs(items) do
        if values[item.id] then checked = checked + 1 end
    end
    return checked
end

-- Checks or unchecks a habit the way clicking it in the checklist does: checking the last one
-- in a list can send its guild post, and every open window refreshes.
function DD.setHabit(groupKey, id, checked)
    DD.ensureDatabase()
    DD.db[groupKey][id] = checked
    if checked then DD.announceCompletion(groupKey) end
    DD.refreshAll()
end

-- Only a user click completing a whole list can send chat. No login catch-up.
-- Period markers are account-wide, matching the shared checklist.
function DD.announceCompletion(groupKey)
    local db = DD.db
    local daily = groupKey == "daily"
    local items = daily and DD.DAILY_ITEMS or DD.WEEKLY_ITEMS
    local period = daily and db.dayKey or db.weekKey
    local option = daily and "announceDaily" or "announceWeekly"
    if not db.settings[option] or DD.countChecked(items, db[groupKey]) ~= #items then return end
    if db.announced[groupKey] == period or not IsInGuild() then return end
    local message = daily and "[XP Church] I finished all my Divine Dailies!"
        or "[XP Church] I finished all my Divine Weeklies!"
    local ok = pcall(C_ChatInfo.SendChatMessage, message, "GUILD")
    if ok then db.announced[groupKey] = period end
end

function DD.print(message)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00Divine Dailies:|r " .. message)
    end
end

local function slashCommand(message)
    DD.ensureDatabase()
    local db = DD.db
    local command = (message or ""):lower():match("^%s*(.-)%s*$")

    if command == "hide" or command == "close" then
        DD.mainFrame:Hide()
    elseif command == "show" or command == "open" or command == "" then
        DD.refreshAll()
        DD.mainFrame:Show()
    elseif command == "verse" then
        DD.toggleVerse()
    elseif command == "reminders" then
        DD.toggleReminders()
    elseif command == "settings" or command == "options" then
        DD.mainFrame:Show()
        DD.toggleSettings()
    elseif command == "reset daily" then
        db.daily = {}
        db.dayKey = currentDayKey()
        DD.resetRemindersToday() -- Starting the day over also undoes DONE FOR TODAY.
        DD.refreshAll()
        DD.print("Daily checklist cleared.")
    elseif command == "reset weekly" then
        db.weekly = {}
        db.weekKey = currentWeekKey()
        DD.refreshAll()
        DD.print("Weekly checklist cleared.")
    elseif command:match("^reset%-time") then
        local dailyText = command:match("^reset%-time%s+daily%s+(.+)$")
        local dayText, weeklyText = command:match("^reset%-time%s+weekly%s+(%a+)%s*(.*)$")
        if dailyText then
            local minutes = parseTime(dailyText)
            if not minutes then
                DD.print("Couldn't read that time. Try /dailies reset-time daily 4:00 am")
                return
            end
            DD.setReset("daily", minutes)
        elseif dayText then
            local weekday = parseWeekday(dayText)
            local minutes = weeklyText == "" and db.settings.weeklyResetMinutes or parseTime(weeklyText)
            if not weekday or not minutes then
                DD.print("Couldn't read that day or time. Try /dailies reset-time weekly sunday 11:59 pm")
                return
            end
            DD.setReset("weekly", minutes, weekday)
        elseif command ~= "reset-time" then
            DD.print("Try /dailies reset-time daily 4:00 am, or /dailies reset-time weekly sunday 11:59 pm")
            return
        end
        DD.print(string.format("Dailies reset at %s. Weeklies reset %s at %s. Local time.",
            DD.formatTime(db.settings.dailyResetMinutes),
            DD.WEEKDAYS[db.settings.weeklyResetDay], DD.formatTime(db.settings.weeklyResetMinutes)))
    elseif command == "help" then
        DD.print("/dailies, /divine or /xpc - show the checklist")
        DD.print("/dailies verse - open or close the verse of the day")
        DD.print("/dailies settings - open or close settings")
        DD.print("/dailies reminders - hydrate and move-your-body reminders")
        DD.print("/dailies hide - close the checklist")
        DD.print("/dailies reset daily | reset weekly - clear that checklist")
        DD.print("/dailies reset-time - show when the lists reset")
        DD.print("/dailies reset-time daily <time> - e.g. daily 4:00 am")
        DD.print("/dailies reset-time weekly <day> [time] - e.g. weekly sunday 11:59 pm")
    else
        DD.print("Unknown command. Type /dailies help for commands.")
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(_, _, loadedAddon)
    if loadedAddon ~= addonName then return end

    DD.ensureDatabase()
    DD.createMainFrame()

    SLASH_DIVINEDAILIES1 = "/dailies"
    SLASH_DIVINEDAILIES2 = "/divine"
    SLASH_DIVINEDAILIES3 = "/xpc"
    SlashCmdList.DIVINEDAILIES = slashCommand

    loader:UnregisterEvent("ADDON_LOADED")
    DD.print("Loaded. Type /dailies to open your checklist.")
end)
