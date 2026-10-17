-- Settings.lua
-- The settings window: /dailies settings, or the SETTINGS button in the checklist window.

local _, DD = ... -- Addon name and the table shared between this addon's files.

local SETTINGS_FRAME_NAME = "DivineDailiesSettings"

local settingsFrame -- Created the first time the window is opened.

-- Escape hides every shown frame in UISpecialFrames in one pass, so listing both windows
-- closed both at once. Only one of them is listed at a time instead: the settings window
-- while it is open, the main window otherwise. The entry is replaced in place, never added,
-- because this runs while the game is looping over the list.
local function swapSpecialFrame(from, to)
    for index, name in ipairs(UISpecialFrames) do
        if name == from then
            UISpecialFrames[index] = to
            return
        end
    end
end

-- Moves a reset time to the next or previous quarter hour, wrapping around midnight.
-- An off-grid time such as 23:59 snaps to the neighboring quarter hour (00:00 or 23:45).
local function stepMinutes(minutes, direction)
    local step = 15
    local stepped
    if direction > 0 then
        stepped = (math.floor(minutes / step) + 1) * step
    else
        stepped = (math.ceil(minutes / step) - 1) * step
    end
    return stepped % (24 * 60)
end

local function optionButton(parent, text, width, x, y, action)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width, 28)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    DD.addBackdrop(button, DD.COLORS.row)
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetAllPoints()
    label:SetText(text)
    label:SetTextColor(0, 1, 0)
    button:SetScript("OnClick", action)
    return button
end

local function createSettingsFrame()
    local mainFrame = DD.mainFrame
    local settings = DD.db.settings
    local frame = CreateFrame("Frame", SETTINGS_FRAME_NAME, mainFrame, "BackdropTemplate")
    frame:Hide() -- Frames start out shown; DD.toggleSettings shows it.
    frame:SetSize(470, 446)
    frame:SetPoint("CENTER")
    frame:SetFrameLevel(mainFrame:GetFrameLevel() + 20)
    frame:EnableMouse(true)
    DD.addBackdrop(frame, DD.COLORS.navy, 16)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -18)
    title:SetText("DIVINE DAILIES SETTINGS")
    title:SetTextColor(0, 1, 0)
    local options = {
        { "openOnLogin", "Open automatically on login / reload" },
        { "announceDaily", "Announce completed dailies in guild chat" },
        { "announceWeekly", "Announce completed weeklies in guild chat" },
        { "locked", "Lock window position" },
    }
    for index, entry in ipairs(options) do
        local key, label = entry[1], entry[2]
        local button
        local function updateLabel()
            button.label:SetText((settings[key] and "[ON]  " or "[OFF]  ") .. label)
        end
        button = optionButton(frame, "", 434, 18, -49 - (index - 1) * 37, function()
            settings[key] = not settings[key]
            updateLabel()
        end)
        button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        button.label:SetPoint("LEFT", 10, 0)
        updateLabel()
    end
    local scaleLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    scaleLabel:SetPoint("TOP", 0, -209)
    local function setScale(delta)
        settings.scale = math.max(DD.MIN_SCALE, math.min(DD.MAX_SCALE, settings.scale + delta))
        mainFrame:SetScale(settings.scale)
        scaleLabel:SetText(string.format("Window size: %d%%", math.floor(settings.scale * 100 + 0.5)))
    end
    setScale(0)
    optionButton(frame, "-", 44, 36, -201, function() setScale(-0.1) end)
    optionButton(frame, "+", 44, 390, -201, function() setScale(0.1) end)
    optionButton(frame, "Reset position & size", 240, 115, -243, function()
        DD.db.position = nil
        settings.scale = 1
        mainFrame:ClearAllPoints()
        mainFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        setScale(0)
    end)

    -- Reset times: 15-minute steps here; /dailies reset-time sets any exact minute.
    local function rowText(x, y, anchor)
        local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        text:SetPoint(anchor, frame, "TOPLEFT", x, y - 14)
        return text
    end
    rowText(36, -287, "LEFT"):SetText("Daily reset")
    rowText(36, -325, "LEFT"):SetText("Weekly reset")
    local dailyTimeText = rowText(364, -287, "CENTER")
    local weeklyTimeText = rowText(364, -325, "CENTER")
    local weeklyDayText = rowText(206, -325, "CENTER")
    local function syncResetLabels()
        dailyTimeText:SetText(DD.formatTime(settings.dailyResetMinutes))
        weeklyTimeText:SetText(DD.formatTime(settings.weeklyResetMinutes))
        weeklyDayText:SetText(DD.WEEKDAYS[settings.weeklyResetDay])
    end
    DD.refreshSettings = syncResetLabels
    syncResetLabels()
    optionButton(frame, "-", 28, 290, -287, function()
        DD.setReset("daily", stepMinutes(settings.dailyResetMinutes, -1))
    end)
    optionButton(frame, "+", 28, 410, -287, function()
        DD.setReset("daily", stepMinutes(settings.dailyResetMinutes, 1))
    end)
    optionButton(frame, "<", 28, 132, -325, function()
        DD.setReset("weekly", settings.weeklyResetMinutes, (settings.weeklyResetDay - 2) % 7 + 1)
    end)
    optionButton(frame, ">", 28, 252, -325, function()
        DD.setReset("weekly", settings.weeklyResetMinutes, settings.weeklyResetDay % 7 + 1)
    end)
    optionButton(frame, "-", 28, 290, -325, function()
        DD.setReset("weekly", stepMinutes(settings.weeklyResetMinutes, -1))
    end)
    optionButton(frame, "+", 28, 410, -325, function()
        DD.setReset("weekly", stepMinutes(settings.weeklyResetMinutes, 1))
    end)

    local note = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    note:SetPoint("TOP", 0, -368)
    note:SetText("Guild posts: once per list per reset. Settings save automatically.")
    optionButton(frame, "DONE", 120, 175, -399, function() frame:Hide() end)

    frame:SetScript("OnShow", function() swapSpecialFrame(DD.MAIN_FRAME_NAME, SETTINGS_FRAME_NAME) end)
    frame:SetScript("OnHide", function() swapSpecialFrame(SETTINGS_FRAME_NAME, DD.MAIN_FRAME_NAME) end)
    -- Closing the checklist closes settings too, so it never reopens on its own with the checklist.
    mainFrame:HookScript("OnHide", function() frame:Hide() end)
    return frame
end

function DD.toggleSettings()
    settingsFrame = settingsFrame or createSettingsFrame()
    settingsFrame:SetShown(not settingsFrame:IsShown())
end
