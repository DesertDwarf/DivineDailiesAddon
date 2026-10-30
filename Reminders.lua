-- Reminders.lua
-- Optional timed reminders for HYDRATE and MOVE YOUR BODY: /dailies reminders, or the
-- REMINDERS button in Settings. Off by default. A reminder that comes due waits until the
-- player is out of combat, out of a boss encounter and not watching a cinematic.

local _, DD = ...

local POPUP_NAME = "DivineDailiesReminder"
local WINDOW_NAME = "DivineDailiesReminders"
local SNOOZE_SECONDS = 10 * 60

DD.REMINDER_INTERVALS = { 10, 15, 20, 30, 45, 60, 90, 120 } -- minutes

-- key is also the habit's id in DD.DAILY_ITEMS.
local REMINDERS = {
    { key = "hydrate", name = "HYDRATE", message = "Time to hydrate!", minutes = 30, repeating = true },
    { key = "movement", name = "MOVE YOUR BODY", message = "Time to move your body!", minutes = 60, repeating = false },
}
DD.REMINDERS = REMINDERS

local popup -- Created the first time a reminder shows.
local window -- Created the first time the settings window opens.
local shownReminders = {} -- The reminders in the popup now; its buttons act on these.
local answered = false -- Whether the open popup was closed with one of its buttons.

local function isInterval(minutes)
    for _, value in ipairs(DD.REMINDER_INTERVALS) do
        if value == minutes then return true end
    end
    return false
end

-- Saved per reminder in DivineDailiesDB.reminders[key]: enabled, minutes, repeating,
-- nextDue (a time() value) and doneDay (the day key on which "Done for today" was used).
local function reminderState(reminder)
    local db = DD.db
    if type(db.reminders) ~= "table" then db.reminders = {} end
    local state = db.reminders[reminder.key]
    if type(state) ~= "table" then
        state = {}
        db.reminders[reminder.key] = state
    end
    if type(state.enabled) ~= "boolean" then state.enabled = false end
    if not isInterval(state.minutes) then state.minutes = reminder.minutes end
    if type(state.repeating) ~= "boolean" then state.repeating = reminder.repeating end
    if type(state.nextDue) ~= "number" then state.nextDue = time() + state.minutes * 60 end
    return state
end

local function restart(state, seconds)
    state.nextDue = time() + (seconds or state.minutes * 60)
end

-- Quiet for the rest of the day: "Done for today" was used, or the habit is checked and the
-- reminder isn't set to keep going after that.
local function isQuietToday(reminder, state)
    return state.doneDay == DD.db.dayKey or (not state.repeating and DD.db.daily[reminder.key] == true)
end

local function canShowNow()
    if InCombatLockdown() or UnitAffectingCombat("player") then return false end
    if IsEncounterInProgress and IsEncounterInProgress() then return false end
    if CinematicFrame and CinematicFrame:IsShown() then return false end
    if MovieFrame and MovieFrame:IsShown() then return false end
    return true
end

local function popupButton(parent, text, width, x, action)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width, 28)
    button:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, 16)
    DD.addBackdrop(button, DD.COLORS.row)
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetAllPoints()
    label:SetText(text)
    label:SetTextColor(0, 1, 0)
    button:SetScript("OnClick", action)
    return button
end

local function answer(action)
    for _, reminder in ipairs(shownReminders) do
        local state = reminderState(reminder)
        if action == "snooze" then
            restart(state, SNOOZE_SECONDS)
        else
            restart(state)
            if action == "today" then state.doneDay = DD.db.dayKey end
        end
    end
end

local function closeWith(action)
    answered = true
    answer(action)
    popup:Hide()
end

local function createPopup()
    local COLORS = DD.COLORS
    local frame = CreateFrame("Frame", POPUP_NAME, UIParent, "BackdropTemplate")
    frame:Hide() -- Frames start out shown; showPopup shows it.
    frame:SetSize(440, 130)
    frame:SetPoint("TOP", UIParent, "TOP", 0, -110)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    DD.addBackdrop(frame, COLORS.navy, 16)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -14)
    title:SetText("DIVINE DAILIES REMINDER")
    title:SetTextColor(COLORS.lime[1], COLORS.lime[2], COLORS.lime[3])

    frame.message = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    frame.message:SetPoint("TOP", title, "BOTTOM", 0, -10)
    frame.message:SetWidth(400)
    frame.message:SetJustifyH("CENTER")

    popupButton(frame, "DONE", 100, 20, function() closeWith("done") end)
    popupButton(frame, "SNOOZE 10 MIN", 130, 130, function() closeWith("snooze") end)
    popupButton(frame, "DONE FOR TODAY", 150, 270, function() closeWith("today") end)

    -- Closing it any other way (Escape) counts as DONE: the timer starts over.
    -- SetScript comes before closeWithEscape, because SetScript would remove its hooks.
    frame:SetScript("OnHide", function()
        if not answered then answer("done") end
    end)
    DD.closeWithEscape(frame, POPUP_NAME)
    return frame
end

-- A preview shows the messages but leaves every timer alone, whichever button closes it.
local function showPopup(reminders, preview)
    popup = popup or createPopup()
    shownReminders = preview and {} or reminders
    answered = false
    local lines = {}
    for _, reminder in ipairs(reminders) do lines[#lines + 1] = reminder.message end
    popup.message:SetText(table.concat(lines, "\n"))
    popup:Show()
end

-- Runs every second, and as soon as combat ends.
function DD.checkReminders()
    if not DD.db then return end
    DD.ensureDatabase()
    if popup and popup:IsShown() then return end
    local now = time()
    local due = {}
    for _, reminder in ipairs(REMINDERS) do
        local state = reminderState(reminder)
        if state.enabled and state.nextDue <= now then
            if isQuietToday(reminder, state) then
                restart(state) -- Look again after a full interval, e.g. once a new day starts.
            else
                due[#due + 1] = reminder
            end
        end
    end
    if #due > 0 and canShowNow() then showPopup(due) end
end

-- Settings window ---------------------------------------------------------------------------

local function intervalText(minutes)
    if minutes < 60 then return minutes .. " minutes" end
    local hours, rest = math.floor(minutes / 60), minutes % 60
    local text = hours == 1 and "1 hour" or (hours .. " hours")
    if rest > 0 then text = text .. " " .. rest .. " minutes" end
    return text
end

local function stepInterval(minutes, direction)
    for index, value in ipairs(DD.REMINDER_INTERVALS) do
        if value == minutes then
            local stepped = DD.REMINDER_INTERVALS[index + direction]
            return stepped or minutes
        end
    end
    return minutes
end

-- A small checkbox in the checklist's style; the label is part of the clickable area.
local function checkBox(parent, text, onClick)
    local COLORS = DD.COLORS
    local button = CreateFrame("Button", nil, parent)
    button:SetHeight(24)
    local box = CreateFrame("Frame", nil, button, "BackdropTemplate")
    box:SetSize(20, 20)
    box:SetPoint("LEFT")
    box:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 9,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    box:SetBackdropColor(0.01, 0.02, 0.01, 1)
    local mark = box:CreateTexture(nil, "OVERLAY")
    mark:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    mark:SetSize(15, 15)
    mark:SetPoint("CENTER")
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", box, "RIGHT", 8, 0)
    label:SetText(text)
    button:SetWidth(28 + label:GetStringWidth())
    button:SetScript("OnClick", onClick)
    function button:SetChecked(checked)
        mark:SetShown(checked)
        if checked then
            box:SetBackdropBorderColor(COLORS.lime[1], COLORS.lime[2], COLORS.lime[3], 1)
        else
            box:SetBackdropBorderColor(0.45, 0.55, 0.45, 0.95)
        end
    end
    return button
end

-- One box per reminder: the habit's name with an On checkbox, then its two settings, which
-- are dimmed while the reminder is off.
local function reminderSection(frame, reminder, y, syncs)
    local COLORS = DD.COLORS
    local state = reminderState(reminder)

    local panel = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    panel:SetSize(438, 108)
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, y)
    DD.addBackdrop(panel, COLORS.panel, 12)

    local heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 14, -12)
    heading:SetText(reminder.name)
    heading:SetTextColor(COLORS.lime[1], COLORS.lime[2], COLORS.lime[3])

    local divider = panel:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0, 0.7, 0, 0.6)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", 10, -38)
    divider:SetPoint("TOPRIGHT", -10, -38)

    -- The settings below the line sit in their own frame so they can be dimmed together.
    local body = CreateFrame("Frame", nil, panel)
    body:SetAllPoints()

    local every = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    every:SetPoint("LEFT", body, "TOPLEFT", 14, -59)
    every:SetText("Remind me every")
    local intervalLabel = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    intervalLabel:SetPoint("CENTER", body, "TOPLEFT", 268, -59)
    local function changeInterval(direction)
        state.minutes = stepInterval(state.minutes, direction)
        restart(state)
        intervalLabel:SetText(intervalText(state.minutes))
    end
    DD.optionButton(body, "<", 28, 170, -45, function() changeInterval(-1) end)
    DD.optionButton(body, ">", 28, 338, -45, function() changeInterval(1) end)

    local keepGoing = checkBox(body, "Keep reminding after it's checked off", function(self)
        state.repeating = not state.repeating
        self:SetChecked(state.repeating)
    end)
    keepGoing:SetPoint("TOPLEFT", body, "TOPLEFT", 12, -78)

    local on
    local function sync()
        on:SetChecked(state.enabled)
        body:SetAlpha(state.enabled and 1 or 0.4)
        intervalLabel:SetText(intervalText(state.minutes))
        keepGoing:SetChecked(state.repeating)
    end
    on = checkBox(panel, "On", function()
        state.enabled = not state.enabled
        restart(state)
        sync()
    end)
    on:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, -9)
    syncs[#syncs + 1] = sync
end

local function createWindow()
    local COLORS = DD.COLORS
    local frame = CreateFrame("Frame", WINDOW_NAME, UIParent, "BackdropTemplate")
    frame:Hide() -- Frames start out shown; DD.toggleReminders shows it.
    frame:SetSize(470, 372)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    -- Fully opaque: it opens over the Settings window, which showed through at 98%.
    DD.addBackdrop(frame, { COLORS.navy[1], COLORS.navy[2], COLORS.navy[3], 1 }, 16)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -18)
    title:SetText("REMINDERS")
    title:SetTextColor(COLORS.lime[1], COLORS.lime[2], COLORS.lime[3])

    local syncs = {} -- One function per reminder, re-reading its settings.
    local y = -50
    for _, reminder in ipairs(REMINDERS) do
        reminderSection(frame, reminder, y, syncs)
        y = y - 120
    end

    local note = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    note:SetPoint("TOP", 0, y - 4)
    note:SetWidth(430)
    note:SetText("Reminders wait until you're out of combat, boss fights and cinematics.")
    note:SetTextColor(COLORS.muted[1], COLORS.muted[2], COLORS.muted[3])

    -- TEST shows the popup now without changing any timers.
    DD.optionButton(frame, "TEST", 120, 95, -326, function() showPopup(REMINDERS, true) end)
    DD.optionButton(frame, "DONE", 120, 255, -326, function() frame:Hide() end)

    frame:SetScript("OnShow", function()
        for _, sync in ipairs(syncs) do sync() end
    end)
    DD.closeWithEscape(frame, WINDOW_NAME)
    return frame
end

function DD.toggleReminders()
    DD.ensureDatabase()
    window = window or createWindow()
    window:SetShown(not window:IsShown())
end

-- Timers ------------------------------------------------------------------------------------

local ticker -- Checks every second, from the first world entry on.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, isInitialLogin)
    if event == "PLAYER_ENTERING_WORLD" then
        if isInitialLogin then
            -- Reminders count play time: each login starts the timers over. A /reload doesn't.
            for _, reminder in ipairs(REMINDERS) do restart(reminderState(reminder)) end
        end
        ticker = ticker or C_Timer.NewTicker(1, DD.checkReminders)
    else
        DD.checkReminders() -- Combat just ended.
    end
end)
