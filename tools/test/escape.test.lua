-- UI.lua's DD.closeWithEscape: each Escape press closes one window, most recently opened first.

UISpecialFrames = { "SomeoneElsesFrame" }
CreateFrame = function() return { RegisterEvent = function() end, UnregisterEvent = function() end, SetScript = function() end } end
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
SlashCmdList = {}

local DD = {}
assert(load(SRC.Core, "Core.lua"))("DivineDailies", DD)
assert(load(SRC.UI, "UI.lua"))("DivineDailies", DD)

local passes, failures = 0, 0
local function check(name, got, want)
  if got == want then passes = passes + 1
  else failures = failures + 1; print(("FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want))) end
end

local function fakeFrame()
  local f = { hooks = { OnShow = {}, OnHide = {} }, shown = false }
  function f:HookScript(event, fn) table.insert(self.hooks[event], fn) end
  function f:Show() if not self.shown then self.shown = true; for _, fn in ipairs(self.hooks.OnShow) do fn() end end end
  function f:Hide() if self.shown then self.shown = false; for _, fn in ipairs(self.hooks.OnHide) do fn() end end end
  return f
end
local frames = { DivineDailiesFrame = fakeFrame(), DivineDailiesSettings = fakeFrame(), DivineDailiesLink = fakeFrame() }
-- Same as the game: hide every listed frame that is shown, in one pass.
local function pressEscape()
  for _, name in pairs(UISpecialFrames) do
    local f = frames[name]
    if f and f.shown then f:Hide() end
  end
end
table.insert(UISpecialFrames, "DivineDailiesFrame")
for name, f in pairs(frames) do DD.closeWithEscape(f, name) end
local main, settings, link = frames.DivineDailiesFrame, frames.DivineDailiesSettings, frames.DivineDailiesLink

main:Show(); settings:Show(); link:Show()
pressEscape(); check("esc 1 closes link popup only", link.shown == false and settings.shown and main.shown, true)
pressEscape(); check("esc 2 closes settings only", settings.shown == false and main.shown, true)
pressEscape(); check("esc 3 closes main", main.shown, false)
link:Show(); main:Show()
pressEscape(); check("most recent (main) first", main.shown == false and link.shown, true)
pressEscape(); check("then link popup", link.shown, false)
main:Show(); link:Show(); settings:Show(); link:Hide()
pressEscape(); check("after closing link by hand, settings next", settings.shown == false and main.shown, true)
pressEscape(); check("then main", main.shown, false)
check("one addon entry only", #UISpecialFrames, 2)
check("other addons' entries untouched", UISpecialFrames[1], "SomeoneElsesFrame")
check("entry rests on main name", UISpecialFrames[2], "DivineDailiesFrame")

print(("%d passed, %d failed"):format(passes, failures))
if failures > 0 then error("tests failed") end
