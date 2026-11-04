-- Reminders.lua
-- Optional timed reminders for HYDRATE and MOVE YOUR BODY, set up on the REMINDERS tab of the
-- settings window (/dailies reminders). Off by default. A reminder that comes due waits until
-- the player is out of combat, out of a boss encounter and not watching a cinematic.

local _, DD = ...

local POPUP_NAME = "DivineDailiesReminder"
local SNOOZE_SECONDS = 10 * 60

DD.REMINDER_INTERVALS = { 10, 15, 20, 30, 45, 60, 90, 120 } -- minutes

-- key is also the habit's id in DD.DAILY_ITEMS.
local REMINDERS = {
    { key = "hydrate", name = "HYDRATE", message = "Time to hydrate!", minutes = 30, repeating = true },
    { key = "movement", name = "MOVE YOUR BODY", message = "Time to move your body!", minutes = 60, repeating = false },
}
DD.REMINDERS = REMINDERS

local popup -- Created the first time a reminder shows.
local shownReminders = {} -- The reminders in the popup now, one row each, in order.
local previewing = false -- TEST REMINDER: the popup's buttons leave every timer alone.

local function isInterval(minutes)
    for _, value in ipairs(DD.REMINDER_INTERVALS) do
        if value == minutes then return true end
    end
    return false
end

-- Saved per reminder in DivineDailiesDB.reminders[key]: enabled, minutes, repeating,
-- checkOnDone (DONE FOR TODAY also checks the habit off), nextDue (a time() value) and
-- doneDay (the day key on which DONE FOR TODAY was used).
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
    if type(state.checkOnDone) ~= "boolean" then state.checkOnDone = true end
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

local ROW_HEIGHT = 36
local ROW_TOP = -44 -- Below the title.

local function rowButton(row, text, width, action)
    local button = CreateFrame("Button", nil, row, "BackdropTemplate")
    button:SetSize(width, 28)
    DD.addBackdrop(button, DD.COLORS.row)
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetAllPoints()
    label:SetText(text)
    label:SetTextColor(0, 1, 0)
    button:SetScript("OnClick", action)
    return button
end

-- Checks the habit off just as clicking it in the checklist would, guild post included.
local function checkHabit(reminder)
    if DD.db.daily[reminder.key] then return end
    DD.setHabit("daily", reminder.key, true)
end

-- "9:52 PM" for a time() value.
local function clockText(when)
    local parts = date("*t", when)
    return DD.formatTime(parts.hour * 60 + parts.min)
end

-- What Escape on the pop-up does, chosen on the REMINDERS tab: DONE unless set otherwise.
local ESCAPE_ACTIONS = { "done", "snooze", "today" }
local ESCAPE_LABELS = { done = "CLOSE", snooze = "SNOOZE 10 MIN", today = "DONE FOR TODAY" }
local function escapeAction()
    local action = DD.db.settings.reminderEscape
    return ESCAPE_LABELS[action] and action or "done"
end

-- Applies one answer to one reminder and says in chat what happened, since the pop-up row
-- disappears. CLOSE starts its timer over, SNOOZE brings it back in 10 minutes, DONE FOR TODAY
-- quiets it until the daily reset (and may check the habit off). Messages for answers made
-- by pressing Escape start with "closed, ".
local function answer(reminder, action, viaEscape)
    if previewing then return end
    local state = reminderState(reminder)
    local name = reminder.name .. ": " .. (viaEscape and "closed, " or "")
    if action == "snooze" then
        restart(state, SNOOZE_SECONDS)
        DD.print(name .. "snoozed until " .. clockText(state.nextDue) .. ".")
        return
    end
    restart(state)
    if action == "today" then
        state.doneDay = DD.db.dayKey
        if state.checkOnDone then
            checkHabit(reminder)
            DD.print(name .. "done for today, and checked off.")
        else
            DD.print(name .. "done for today. Reminders resume after your daily reset.")
        end
    else
        DD.print(name .. "next reminder at " .. clockText(state.nextDue) .. ".")
    end
end

-- Shows one row per reminder in shownReminders, top to bottom, and sizes the popup to fit.
local function layoutRows()
    for _, row in pairs(popup.rows) do row:Hide() end
    for index, reminder in ipairs(shownReminders) do
        local row = popup.rows[reminder.key]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", popup, "TOPLEFT", 0, ROW_TOP - (index - 1) * ROW_HEIGHT)
        row:Show()
    end
    popup:SetHeight(-ROW_TOP + #shownReminders * ROW_HEIGHT + 14)
end

-- A row's button: act on that reminder only, then drop its row; the last one closes the popup.
local function answerRow(reminder, action)
    answer(reminder, action)
    for index, shown in ipairs(shownReminders) do
        if shown == reminder then table.remove(shownReminders, index) break end
    end
    if #shownReminders == 0 then
        popup:Hide()
    else
        layoutRows()
    end
end

local function createRow(frame, reminder)
    local row = CreateFrame("Frame", nil, frame)
    row:SetSize(600, ROW_HEIGHT)
    row.message = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.message:SetPoint("LEFT", row, "LEFT", 20, 0)
    row.message:SetWidth(200)
    row.message:SetJustifyH("LEFT")
    row.message:SetText(reminder.message)
    local today = rowButton(row, "DONE FOR TODAY", 140, function() answerRow(reminder, "today") end)
    today:SetPoint("RIGHT", row, "RIGHT", -20, 0)
    local snooze = rowButton(row, "SNOOZE 10 MIN", 120, function() answerRow(reminder, "snooze") end)
    snooze:SetPoint("RIGHT", today, "LEFT", -8, 0)
    local done = rowButton(row, "CLOSE", 70, function() answerRow(reminder, "done") end)
    done:SetPoint("RIGHT", snooze, "LEFT", -8, 0)
    row:Hide()
    return row
end

local function createPopup()
    local COLORS = DD.COLORS
    local frame = CreateFrame("Frame", POPUP_NAME, UIParent, "BackdropTemplate")
    frame:Hide() -- Frames start out shown; addToPopup shows it.
    frame:SetSize(600, 94)
    frame:SetPoint("TOP", UIParent, "TOP", 0, -110)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    DD.addBackdrop(frame, COLORS.navy, 16)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -14)
    title:SetText("DIVINE DAILIES REMINDER")
    title:SetTextColor(COLORS.lime[1], COLORS.lime[2], COLORS.lime[3])

    frame.rows = {}
    for _, reminder in ipairs(REMINDERS) do frame.rows[reminder.key] = createRow(frame, reminder) end

    -- Closing it any other way (Escape) counts as DONE for every row still showing.
    -- SetScript comes before closeWithEscape, because SetScript would remove its hooks.
    frame:SetScript("OnHide", function(self)
        -- Hiding the whole game UI (Alt+Z, cutscenes) hides the pop-up without closing it.
        if self:IsShown() then return end
        if previewing then DD.print("Test reminder closed. No timers were changed.") end
        local action = escapeAction()
        for _, reminder in ipairs(shownReminders) do answer(reminder, action, true) end
        shownReminders = {}
        previewing = false
    end)
    DD.closeWithEscape(frame, POPUP_NAME)
    return frame
end

local function isShown(reminder)
    for _, shown in ipairs(shownReminders) do
        if shown == reminder then return true end
    end
    return false
end

-- Adds rows for these reminders, opening the popup if it's closed. A preview (TEST REMINDER)
-- shows the rows but leaves every timer alone, whichever button is used.
local function addToPopup(reminders, preview)
    popup = popup or createPopup()
    if preview and popup:IsShown() then return end -- Never mix a preview into real reminders.
    if not popup:IsShown() then
        shownReminders = {}
        previewing = preview or false
    end
    for _, reminder in ipairs(reminders) do
        if not isShown(reminder) then shownReminders[#shownReminders + 1] = reminder end
    end
    layoutRows()
    popup:Show()
end

-- /dailies reset daily: undo DONE FOR TODAY and start each reminder's timer over.
function DD.resetRemindersToday()
    for _, reminder in ipairs(REMINDERS) do
        local state = reminderState(reminder)
        state.doneDay = nil
        restart(state)
    end
end

-- Runs every second, and as soon as combat ends.
function DD.checkReminders()
    if not DD.db then return end
    DD.ensureDatabase()
    if previewing and popup:IsShown() then return end
    local now = time()
    local due = {}
    for _, reminder in ipairs(REMINDERS) do
        local state = reminderState(reminder)
        if state.enabled and state.nextDue <= now and not isShown(reminder) then
            if isQuietToday(reminder, state) then
                restart(state) -- Look again after a full interval, e.g. once a new day starts.
            else
                due[#due + 1] = reminder
            end
        end
    end
    if #due > 0 and canShowNow() then addToPopup(due) end
end

-- Settings tab ---------------------------------------------------------------------------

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

DD.checkBox = checkBox -- Verse.lua uses it for SCRIPTURE.

-- One box per reminder: the habit's name with an On checkbox, then its two settings, which
-- are dimmed while the reminder is off.
local function reminderSection(frame, reminder, y, syncs)
    local COLORS = DD.COLORS
    local state = reminderState(reminder)

    local panel = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    panel:SetSize(438, 136)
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

    local checkOff = checkBox(body, "DONE FOR TODAY also checks it off", function(self)
        state.checkOnDone = not state.checkOnDone
        self:SetChecked(state.checkOnDone)
    end)
    checkOff:SetPoint("TOPLEFT", body, "TOPLEFT", 12, -106)

    local on
    local function sync()
        on:SetChecked(state.enabled)
        body:SetAlpha(state.enabled and 1 or 0.4)
        intervalLabel:SetText(intervalText(state.minutes))
        keepGoing:SetChecked(state.repeating)
        checkOff:SetChecked(state.checkOnDone)
    end
    on = checkBox(panel, "On", function()
        state.enabled = not state.enabled
        restart(state)
        sync()
    end)
    on:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, -9)
    syncs[#syncs + 1] = sync
end

-- Fills the REMINDERS tab of the settings window (Settings.lua). Returns a function that
-- re-reads every setting, run each time the tab is shown.
function DD.buildReminderPage(page)
    local COLORS = DD.COLORS
    local syncs = {}
    local y = -49
    for _, reminder in ipairs(REMINDERS) do
        reminderSection(page, reminder, y, syncs)
        y = y - 148
    end

    -- What Escape does on the pop-up, for every row still showing.
    local escapeLabel = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    escapeLabel:SetPoint("LEFT", page, "TOPLEFT", 30, y - 14)
    escapeLabel:SetText("When hitting ESC the popup will:") -- The pastor's wording.
    local escapeValue = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    escapeValue:SetJustifyH("CENTER")
    local function stepEscape(direction)
        local index = 1
        for i, action in ipairs(ESCAPE_ACTIONS) do
            if action == escapeAction() then index = i end
        end
        index = (index - 1 + direction) % #ESCAPE_ACTIONS + 1
        DD.db.settings.reminderEscape = ESCAPE_ACTIONS[index]
        escapeValue:SetText(ESCAPE_LABELS[ESCAPE_ACTIONS[index]])
    end
    -- The arrows follow the label, so a longer label can't run into them; the choice sits
    -- centered between them.
    local previous = DD.optionButton(page, "<", 28, 0, y, function() stepEscape(-1) end)
    previous:ClearAllPoints()
    previous:SetPoint("LEFT", escapeLabel, "RIGHT", 10, 0)
    local nextChoice = DD.optionButton(page, ">", 28, 410, y, function() stepEscape(1) end)
    escapeValue:SetPoint("LEFT", previous, "RIGHT", 4, 0)
    escapeValue:SetPoint("RIGHT", nextChoice, "LEFT", -4, 0)
    syncs[#syncs + 1] = function() escapeValue:SetText(ESCAPE_LABELS[escapeAction()]) end
    y = y - 36

    local note = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    note:SetPoint("TOP", 0, y - 4)
    note:SetWidth(430)
    note:SetText("Reminders wait until you're out of combat, boss fights and cinematics.")
    note:SetTextColor(COLORS.muted[1], COLORS.muted[2], COLORS.muted[3])

    -- TEST shows the pop-up now without changing any timers.
    DD.optionButton(page, "TEST REMINDER", 160, 155, y - 32, function() addToPopup(REMINDERS, true) end)

    return function()
        for _, sync in ipairs(syncs) do sync() end
    end
end

-- /dailies reminders: the checklist's settings, opened on the REMINDERS tab.
function DD.toggleReminders()
    DD.ensureDatabase()
    DD.mainFrame:Show()
    DD.showSettings("reminders")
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
