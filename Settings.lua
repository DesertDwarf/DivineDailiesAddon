-- Settings.lua
-- The settings window: /dailies settings, or the SETTINGS button in the checklist window.

local _, DD = ... -- Addon name and the table shared between this addon's files.

local SETTINGS_FRAME_NAME = "DivineDailiesSettings"

local settingsFrame -- Created the first time the window is opened.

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
    button.label = label
    button:SetScript("OnClick", action)
    return button
end

DD.optionButton = optionButton -- Reminders.lua builds its window with the same buttons.

local function createSettingsFrame()
    local mainFrame = DD.mainFrame
    local settings = DD.db.settings
    local frame = CreateFrame("Frame", SETTINGS_FRAME_NAME, mainFrame, "BackdropTemplate")
    frame:Hide() -- Frames start out shown; DD.toggleSettings shows it.
    frame:SetSize(470, 542)
    frame:SetPoint("CENTER")
    frame:SetFrameLevel(mainFrame:GetFrameLevel() + 20)
    frame:EnableMouse(true)
    -- Fully opaque, so the checklist behind it doesn't show through.
    local navy = DD.COLORS.navy
    DD.addBackdrop(frame, { navy[1], navy[2], navy[3], 1 }, 16)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -18)
    title:SetText("DIVINE DAILIES SETTINGS")
    title:SetTextColor(0, 1, 0)

    -- Two tabs share the window: GENERAL and REMINDERS. Each page sits below the tabs;
    -- positions inside a page are measured from the page's top.
    local function newPage()
        local page = CreateFrame("Frame", nil, frame)
        page:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -40)
        page:SetSize(470, 456)
        page:Hide()
        return page
    end
    local general, reminders = newPage(), newPage()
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
        button = optionButton(general, "", 434, 18, -49 - (index - 1) * 37, function()
            settings[key] = not settings[key]
            updateLabel()
        end)
        button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        button.label:SetPoint("LEFT", 10, 0)
        updateLabel()
    end
    local scaleLabel = general:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    scaleLabel:SetPoint("TOP", 0, -209)
    local function setScale(delta)
        settings.scale = math.max(DD.MIN_SCALE, math.min(DD.MAX_SCALE, settings.scale + delta))
        mainFrame:SetScale(settings.scale)
        scaleLabel:SetText(string.format("Window size: %d%%", math.floor(settings.scale * 100 + 0.5)))
    end
    setScale(0)
    optionButton(general, "-", 44, 36, -201, function() setScale(-0.1) end)
    optionButton(general, "+", 44, 390, -201, function() setScale(0.1) end)
    optionButton(general, "Reset position & size", 240, 115, -243, function()
        DD.db.position = nil
        settings.scale = 1
        mainFrame:ClearAllPoints()
        mainFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        setScale(0)
    end)

    -- Reset times: 15-minute steps here; /dailies reset-time sets any exact minute.
    local function rowText(x, y, anchor)
        local text = general:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        text:SetPoint(anchor, general, "TOPLEFT", x, y - 14)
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
    optionButton(general, "-", 28, 290, -287, function()
        DD.setReset("daily", stepMinutes(settings.dailyResetMinutes, -1))
    end)
    optionButton(general, "+", 28, 410, -287, function()
        DD.setReset("daily", stepMinutes(settings.dailyResetMinutes, 1))
    end)
    optionButton(general, "<", 28, 132, -325, function()
        DD.setReset("weekly", settings.weeklyResetMinutes, (settings.weeklyResetDay - 2) % 7 + 1)
    end)
    optionButton(general, ">", 28, 252, -325, function()
        DD.setReset("weekly", settings.weeklyResetMinutes, settings.weeklyResetDay % 7 + 1)
    end)
    optionButton(general, "-", 28, 290, -325, function()
        DD.setReset("weekly", stepMinutes(settings.weeklyResetMinutes, -1))
    end)
    optionButton(general, "+", 28, 410, -325, function()
        DD.setReset("weekly", stepMinutes(settings.weeklyResetMinutes, 1))
    end)

    local note = general:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    note:SetPoint("TOP", 0, -368)
    note:SetText("Guild posts: once per list per reset. Settings save automatically.")

    local syncReminders = DD.buildReminderPage(reminders)
    reminders:SetScript("OnShow", syncReminders)

    local pages = { general = general, reminders = reminders }
    local tabs = {}
    local function selectTab(name)
        for key, page in pairs(pages) do
            local selected = key == name
            page:SetShown(selected)
            local tab = tabs[key]
            local color = selected and DD.COLORS.rowHover or DD.COLORS.row
            tab:SetBackdropColor(color[1], color[2], color[3], color[4])
            if selected then
                tab:SetBackdropBorderColor(0, 1, 0, 1)
                tab.label:SetTextColor(0, 1, 0)
            else
                tab:SetBackdropBorderColor(0, 0.8, 0, 0.5)
                tab.label:SetTextColor(DD.COLORS.muted[1], DD.COLORS.muted[2], DD.COLORS.muted[3])
            end
        end
    end
    frame.selectTab = selectTab
    tabs.general = optionButton(frame, "GENERAL", 140, 88, -46, function() selectTab("general") end)
    tabs.reminders = optionButton(frame, "REMINDERS", 140, 242, -46, function() selectTab("reminders") end)
    local divider = frame:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0, 0.7, 0, 0.85)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", 16, -80)
    divider:SetPoint("TOPRIGHT", -16, -80)
    selectTab("general")

    optionButton(frame, "DONE", 120, 175, -498, function() frame:Hide() end)

    DD.closeWithEscape(frame, SETTINGS_FRAME_NAME)
    -- Closing the checklist closes settings too, so it never reopens on its own with the checklist.
    mainFrame:HookScript("OnHide", function(self)
        if not self:IsShown() then frame:Hide() end -- Not when only the game UI was hidden.
    end)
    return frame
end

function DD.toggleSettings()
    settingsFrame = settingsFrame or createSettingsFrame()
    settingsFrame:SetShown(not settingsFrame:IsShown())
end

-- Opens settings on a tab: "general" or "reminders".
function DD.showSettings(tab)
    settingsFrame = settingsFrame or createSettingsFrame()
    settingsFrame.selectTab(tab)
    settingsFrame:Show()
end
