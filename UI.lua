-- UI.lua
-- The checklist window: logo, the daily and weekly panels, and their rows.

local addonName, DD = ... -- Addon name and the table shared between this addon's files.

local FRAME_WIDTH = 900
local FRAME_HEIGHT = 660
local PANEL_WIDTH = 426
local PANEL_HEIGHT = 420
local ROW_HEIGHT = 46
local ROW_SPACING = 49

DD.MAIN_FRAME_NAME = "DivineDailiesFrame"

local mainFrame
local dailyPanel
local weeklyPanel
local footerText

local COLORS = {
    navy = { 0.008, 0.008, 0.008, 0.98 },
    panel = { 0.025, 0.03, 0.025, 0.98 },
    row = { 0.055, 0.065, 0.055, 0.95 },
    rowAlt = { 0.035, 0.045, 0.035, 0.95 },
    rowHover = { 0.04, 0.18, 0.04, 1 },
    lime = { 0, 1, 0 },
    white = { 1, 1, 1 },
    muted = { 0.70, 0.74, 0.70 },
}

local function addBackdrop(frame, backgroundColor, edgeSize)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = edgeSize or 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropColor(backgroundColor[1], backgroundColor[2], backgroundColor[3], backgroundColor[4] or 1)
    frame:SetBackdropBorderColor(0, 0.8, 0, 0.9)
end

DD.COLORS = COLORS
DD.addBackdrop = addBackdrop

-- Escape hides every shown frame in UISpecialFrames in one pass, so listing every window
-- would close them all at once. This addon keeps a single entry there instead, naming the
-- most recently opened window that is still open, so each press closes one window. The
-- entry is replaced in place, never added or removed, because this runs while the game is
-- looping over the list. When nothing is open it names the (hidden) main window.
local escapeStack = {}
local escapeEntry = DD.MAIN_FRAME_NAME

local function syncEscapeEntry()
    local wanted = escapeStack[#escapeStack] or DD.MAIN_FRAME_NAME
    for index, name in ipairs(UISpecialFrames) do
        if name == escapeEntry then
            UISpecialFrames[index] = wanted
            break
        end
    end
    escapeEntry = wanted
end

local function removeFromEscape(name)
    for index = #escapeStack, 1, -1 do
        if escapeStack[index] == name then table.remove(escapeStack, index) end
    end
end

-- Hiding the whole game UI (Alt+Z, cutscenes) also fires OnHide, but the window stays open
-- (IsShown() is still true) and comes back with the UI; such hides and re-shows don't count.
function DD.closeWithEscape(frame, name)
    frame:HookScript("OnShow", function()
        for _, open in ipairs(escapeStack) do
            if open == name then return end -- Back from a UI hide: keep its place.
        end
        escapeStack[#escapeStack + 1] = name
        syncEscapeEntry()
    end)
    frame:HookScript("OnHide", function(self)
        if self:IsShown() then return end
        removeFromEscape(name)
        syncEscapeEntry()
    end)
end

local function setTaskAppearance(row, item, values, index)
    local checked = values[item.id] == true
    local bgColor = (index % 2 == 0) and COLORS.rowAlt or COLORS.row
    if row.isHovered then bgColor = COLORS.rowHover end
    row.background:SetColorTexture(bgColor[1], bgColor[2], bgColor[3], bgColor[4])

    if checked then
        row.mark:Show()
    else
        row.mark:Hide()
    end
    if checked then
        row.box:SetBackdropBorderColor(COLORS.lime[1], COLORS.lime[2], COLORS.lime[3], 1)
        row.title:SetTextColor(COLORS.lime[1], COLORS.lime[2], COLORS.lime[3])
        row.description:SetTextColor(0.55, 0.75, 0.55)
    else
        row.box:SetBackdropBorderColor(0.45, 0.55, 0.45, 0.95)
        row.title:SetTextColor(COLORS.white[1], COLORS.white[2], COLORS.white[3])
        row.description:SetTextColor(COLORS.lime[1], COLORS.lime[2], COLORS.lime[3])
    end
end

local function refreshPanel(panel, items, values)
    for index, item in ipairs(items) do
        setTaskAppearance(panel.rows[index], item, values, index)
    end
    panel.progress:SetText(string.format("%d / %d", DD.countChecked(items, values), #items))
end

function DD.refreshAll()
    DD.ensureDatabase()
    if DD.refreshVerseCheck then DD.refreshVerseCheck() end
    if not mainFrame then return end
    refreshPanel(dailyPanel, DD.DAILY_ITEMS, DD.db.daily)
    refreshPanel(weeklyPanel, DD.WEEKLY_ITEMS, DD.db.weekly)
    local settings = DD.db.settings
    local dailyTime = settings.dailyResetMinutes == 0 and "MIDNIGHT" or DD.formatTime(settings.dailyResetMinutes)
    footerText:SetText(string.format("DAILIES RESET AT %s  |  WEEKLIES RESET %s %s  |  LOCAL TIME  |  SHARED ACROSS CHARACTERS",
        dailyTime, DD.WEEKDAYS[settings.weeklyResetDay]:sub(1, 3):upper(), DD.formatTime(settings.weeklyResetMinutes)))
end

local function makeTaskRow(panel, item, index, groupKey)
    local row = CreateFrame("Button", nil, panel)
    row:SetSize(PANEL_WIDTH - 16, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -52 - ((index - 1) * ROW_SPACING))
    row:RegisterForClicks("LeftButtonUp")
    row:EnableMouse(true)

    row.background = row:CreateTexture(nil, "BACKGROUND")
    row.background:SetAllPoints()

    row.box = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.box:SetSize(24, 24)
    row.box:SetPoint("LEFT", row, "LEFT", 5, 0)
    row.box:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 9,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    row.box:SetBackdropColor(0.01, 0.02, 0.01, 1)
    row.box:SetBackdropBorderColor(0.45, 0.55, 0.45, 0.95)

    row.mark = row.box:CreateTexture(nil, "OVERLAY")
    row.mark:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    row.mark:SetSize(18, 18)
    row.mark:SetPoint("CENTER", row.box, "CENTER", 0, 0)
    row.mark:Hide()

    row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 39, -5)
    row.title:SetWidth(PANEL_WIDTH - 65)
    row.title:SetJustifyH("LEFT")
    row.title:SetText(item.title)

    row.description = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.description:SetPoint("TOPLEFT", row, "TOPLEFT", 39, -24)
    row.description:SetWidth(PANEL_WIDTH - 65)
    row.description:SetJustifyH("LEFT")
    row.description:SetText(item.description)

    row:SetScript("OnEnter", function(self)
        self.isHovered = true
        local values = groupKey == "daily" and DD.db.daily or DD.db.weekly
        setTaskAppearance(self, item, values, index)
    end)
    row:SetScript("OnLeave", function(self)
        self.isHovered = false
        local values = groupKey == "daily" and DD.db.daily or DD.db.weekly
        setTaskAppearance(self, item, values, index)
    end)
    row:SetScript("OnClick", function()
        DD.ensureDatabase()
        DD.setHabit(groupKey, item.id, not DD.db[groupKey][item.id])
    end)

    return row
end

local function createChecklistPanel(parent, title, items, groupKey, xOffset)
    local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    panel:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", xOffset, -160)
    addBackdrop(panel, COLORS.panel, 14)

    panel.heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    panel.heading:SetPoint("TOPLEFT", panel, "TOPLEFT", 17, -12)
    panel.heading:SetText(title)
    panel.heading:SetTextColor(COLORS.lime[1], COLORS.lime[2], COLORS.lime[3])

    panel.progress = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.progress:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -17)
    panel.progress:SetTextColor(COLORS.white[1], COLORS.white[2], COLORS.white[3])

    local divider = panel:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0, 0.7, 0, 0.85)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -43)
    divider:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -43)

    panel.rows = {}
    for index, item in ipairs(items) do
        panel.rows[index] = makeTaskRow(panel, item, index, groupKey)
    end
    return panel
end

function DD.createMainFrame()
    mainFrame = CreateFrame("Frame", DD.MAIN_FRAME_NAME, UIParent, "BackdropTemplate")
    DD.mainFrame = mainFrame
    mainFrame:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    addBackdrop(mainFrame, COLORS.navy, 16)
    mainFrame:SetFrameStrata("DIALOG")
    mainFrame:SetClampedToScreen(true)
    mainFrame:SetMovable(true)
    mainFrame:SetScale(DD.db.settings.scale)
    mainFrame:EnableMouse(true)
    mainFrame:RegisterForDrag("LeftButton")

    if type(DD.db.position) == "table"
        and type(DD.db.position.point) == "string"
        and type(DD.db.position.relativePoint) == "string"
        and type(DD.db.position.x) == "number"
        and type(DD.db.position.y) == "number" then
        mainFrame:SetPoint(DD.db.position.point, UIParent, DD.db.position.relativePoint, DD.db.position.x, DD.db.position.y)
    else
        mainFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end

    mainFrame:SetScript("OnDragStart", function(self)
        if not DD.db.settings.locked then self:StartMoving() end
    end)
    mainFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint(1)
        if point and relativePoint and type(x) == "number" and type(y) == "number" then
            DD.db.position = { point = point, relativePoint = relativePoint, x = x, y = y }
        end
    end)

    local brand = mainFrame:CreateTexture(nil, "ARTWORK")
    brand:SetTexture("Interface\\AddOns\\" .. addonName .. "\\Media\\XPChurchLogo.tga")
    brand:SetSize(420, 68)
    brand:SetPoint("TOP", mainFrame, "TOP", 0, -12)
    brand:SetTexCoord(0, 1, 0, 166 / 256)

    local title = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    title:SetPoint("TOP", mainFrame, "TOP", 0, -90)
    title:SetText("DIVINE DAILIES")
    title:SetTextColor(0.98, 0.99, 1.0)

    local subtitle = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    subtitle:SetPoint("TOP", mainFrame, "TOP", 0, -128)
    subtitle:SetText("CHANGE YOUR HABITS, CHANGE YOUR LIFE.")
    subtitle:SetTextColor(COLORS.muted[1], COLORS.muted[2], COLORS.muted[3])

    local close = CreateFrame("Button", nil, mainFrame)
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", mainFrame, "TOPRIGHT", -7, -7)
    close:EnableMouse(true)
    local closeText = close:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    closeText:SetAllPoints()
    closeText:SetText("×")
    closeText:SetTextColor(1, 1, 1, 0.9)
    close:SetScript("OnClick", function() mainFrame:Hide() end)
    close:SetScript("OnEnter", function() closeText:SetTextColor(COLORS.lime[1], COLORS.lime[2], COLORS.lime[3]) end)
    close:SetScript("OnLeave", function() closeText:SetTextColor(1, 1, 1, 0.9) end)

    dailyPanel = createChecklistPanel(mainFrame, "DAILIES", DD.DAILY_ITEMS, "daily", 16)
    weeklyPanel = createChecklistPanel(mainFrame, "WEEKLIES", DD.WEEKLY_ITEMS, "weekly", 458)

    footerText = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footerText:SetPoint("BOTTOM", mainFrame, "BOTTOM", 0, 13)
    footerText:SetTextColor(COLORS.muted[1], COLORS.muted[2], COLORS.muted[3])

    -- Check period changes while the window stays open across midnight or the Saturday reset.
    mainFrame.elapsedSinceDateCheck = 0
    mainFrame:SetScript("OnUpdate", function(self, elapsed)
        self.elapsedSinceDateCheck = self.elapsedSinceDateCheck + elapsed
        if self.elapsedSinceDateCheck >= 1 then
            self.elapsedSinceDateCheck = 0
            local oldDay, oldWeek = DD.db.dayKey, DD.db.weekKey
            DD.ensureDatabase()
            if oldDay ~= DD.db.dayKey or oldWeek ~= DD.db.weekKey then
                DD.refreshAll()
            end
        end
    end)

    -- The reminder timer may start a new day while the window is closed; redraw on every open.
    mainFrame:HookScript("OnShow", function() DD.refreshAll() end)

    mainFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    mainFrame:SetScript("OnEvent", function(self)
        -- Consume the first world entry only: zoning must not reopen the window.
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        DD.refreshAll()
        if DD.db.settings.openOnLogin then self:Show() end
    end)

    local options = CreateFrame("Button", nil, mainFrame, "BackdropTemplate")
    options:SetSize(130, 28)
    options:SetPoint("BOTTOM", mainFrame, "BOTTOM", 0, 39)
    addBackdrop(options, COLORS.row)
    local label = options:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetAllPoints()
    label:SetText("SETTINGS")
    label:SetTextColor(0, 1, 0)
    options:SetScript("OnClick", function() DD.toggleSettings() end)

    local verse = CreateFrame("Button", nil, mainFrame, "BackdropTemplate")
    verse:SetSize(170, 28)
    verse:SetPoint("RIGHT", options, "LEFT", -12, 0)
    addBackdrop(verse, COLORS.row)
    local verseLabel = verse:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    verseLabel:SetAllPoints()
    verseLabel:SetText("VERSE OF THE DAY")
    verseLabel:SetTextColor(0, 1, 0)
    verse:SetScript("OnClick", function() DD.toggleVerse() end)

    local churchLink = DD.linkButton(mainFrame, "xpchurch.com", "XP CHURCH WEBSITE", DD.CHURCH_URL)
    churchLink:SetPoint("BOTTOMLEFT", mainFrame, "BOTTOMLEFT", 20, 45)

    local commandHint = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    commandHint:SetPoint("LEFT", options, "RIGHT", 12, 0)
    commandHint:SetText("type /dailies to open addon")
    commandHint:SetTextColor(COLORS.muted[1], COLORS.muted[2], COLORS.muted[3])
    table.insert(UISpecialFrames, DD.MAIN_FRAME_NAME)
    DD.closeWithEscape(mainFrame, DD.MAIN_FRAME_NAME)

    mainFrame:Hide()
    DD.refreshAll()
end
