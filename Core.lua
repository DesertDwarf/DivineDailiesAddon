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

local DEFAULTS = { openOnLogin = true, announceDaily = true, announceWeekly = true, locked = false, scale = 1 }

local function currentDayKey()
    return date("%Y-%m-%d")
end

-- Week begins Saturday at 23:59 local time. Normalize calendar days at noon
-- rather than subtracting seconds, so daylight-saving transitions stay safe.
local function currentWeekKey()
    local parts = date("*t")
    local daysSinceSaturday = parts.wday % 7 -- Saturday=7 -> 0, Sunday=1 -> 1
    if daysSinceSaturday == 0 and (parts.hour < 23 or parts.min < 59) then
        daysSinceSaturday = 7
    end
    parts.day = parts.day - daysSinceSaturday
    parts.hour, parts.min, parts.sec = 12, 0, 0
    return date("%Y-%m-%d", time(parts))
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
    if type(db.announced) ~= "table" then db.announced = {} end
    if type(db.daily) ~= "table" then db.daily = {} end
    if type(db.weekly) ~= "table" then db.weekly = {} end

    local today = currentDayKey()
    local week = currentWeekKey()
    if db.dayKey ~= today then
        db.daily = {}
        db.dayKey = today
    end
    if db.weekKey ~= week then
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
    elseif command == "settings" or command == "options" then
        DD.mainFrame:Show()
        DD.toggleSettings()
    elseif command == "reset daily" then
        db.daily = {}
        db.dayKey = currentDayKey()
        DD.refreshAll()
        DD.print("Daily checklist cleared.")
    elseif command == "reset weekly" then
        db.weekly = {}
        db.weekKey = currentWeekKey()
        DD.refreshAll()
        DD.print("Weekly checklist cleared.")
    elseif command == "help" then
        DD.print("/dailies, /divine or /xpc - show the checklist")
        DD.print("/dailies settings - open or close settings")
        DD.print("/dailies hide - close the checklist")
        DD.print("/dailies reset daily | reset weekly - clear that checklist")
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
