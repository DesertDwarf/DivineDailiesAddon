-- Links.lua
-- Addons can't open a web browser, so links open a small popup with the address
-- selected, ready to copy with Ctrl+C and paste into a browser.

local _, DD = ... -- Addon name and the table shared between this addon's files.

local LINK_FRAME_NAME = "DivineDailiesLink"

DD.CHURCH_URL = "https://xpchurch.com"

local linkFrame -- Created the first time a link is clicked.

local function createLinkFrame()
    local COLORS = DD.COLORS
    local frame = CreateFrame("Frame", LINK_FRAME_NAME, UIParent, "BackdropTemplate")
    frame:Hide() -- Frames start out shown; DD.showLink shows it.
    frame:SetSize(400, 130)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    frame:SetFrameStrata("FULLSCREEN_DIALOG") -- Above the checklist and verse windows.
    frame:EnableMouse(true)
    DD.addBackdrop(frame, COLORS.navy, 16)

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("TOP", 0, -16)
    frame.title:SetTextColor(COLORS.lime[1], COLORS.lime[2], COLORS.lime[3])

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    local box = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    box:SetSize(330, 24)
    box:SetPoint("TOP", 0, -44)
    box:SetAutoFocus(false)
    box:SetJustifyH("CENTER")
    frame.box = box

    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOP", box, "BOTTOM", 0, -12)
    hint:SetText("Press Ctrl+C to copy, then paste it into your web browser.")
    hint:SetTextColor(COLORS.muted[1], COLORS.muted[2], COLORS.muted[3])

    -- Read-only: typing puts the address back, and clicking selects all of it again.
    box:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(frame.url)
            self:HighlightText()
        end
    end)
    box:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    box:SetScript("OnEscapePressed", function() frame:Hide() end)
    box:SetScript("OnEnterPressed", function() frame:Hide() end)
    -- Close shortly after the player copies, once the copy has happened.
    box:SetScript("OnKeyDown", function(_, key)
        local copyHeld = IsControlKeyDown() or (IsMetaKeyDown and IsMetaKeyDown())
        if key == "C" and copyHeld then
            C_Timer.After(0.2, function() frame:Hide() end)
        end
    end)

    DD.closeWithEscape(frame, LINK_FRAME_NAME)
    return frame
end

function DD.showLink(title, url)
    linkFrame = linkFrame or createLinkFrame()
    linkFrame.url = url
    linkFrame.title:SetText(title)
    linkFrame.box:SetText(url)
    linkFrame:Show()
    linkFrame.box:SetFocus()
    linkFrame.box:HighlightText()
end

-- Text that looks and acts like a link: green, brighter on hover, opens DD.showLink.
function DD.linkButton(parent, label, title, url)
    local COLORS = DD.COLORS
    local button = CreateFrame("Button", nil, parent)
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.text:SetPoint("CENTER")
    button.text:SetText(label)
    button.text:SetTextColor(0, 0.8, 0)
    button:SetSize(button.text:GetStringWidth() + 4, 16)
    button:SetScript("OnClick", function() DD.showLink(title, url) end)
    button:SetScript("OnEnter", function(self)
        self.text:SetTextColor(COLORS.lime[1], COLORS.lime[2], COLORS.lime[3])
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Click to copy the link")
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        self.text:SetTextColor(0, 0.8, 0)
        GameTooltip:Hide()
    end)
    return button
end
