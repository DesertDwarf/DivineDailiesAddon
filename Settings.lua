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
    frame:SetSize(470, 366)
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
    local note = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    note:SetPoint("TOP", 0, -284)
    note:SetText("Guild posts: once per list per reset. Settings save automatically.")
    optionButton(frame, "DONE", 120, 175, -315, function() frame:Hide() end)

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
