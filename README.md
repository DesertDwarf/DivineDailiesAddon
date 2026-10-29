# Divine Dailies

A daily and weekly habit checklist from XP Church, for World of Warcraft retail and World of Warcraft: Forever. These are real-life habits you check off yourself, not in-game quests.

## Install

1. Close WoW.
2. Copy the `DivineDailies` folder into your client's `Interface/AddOns` folder.
3. Start WoW and make sure Divine Dailies is enabled in the AddOns list on the character select screen.

## Commands

| Command | What it does |
| --- | --- |
| `/dailies`, `/divine` or `/xpc` | Open the checklist |
| `/dailies settings` | Open or close settings (also a button in the window) |
| `/dailies hide` | Close the checklist |
| `/dailies reset daily` | Clear today's checks |
| `/dailies reset weekly` | Clear this week's checks |
| `/dailies reset-time` | Show when the lists reset |
| `/dailies reset-time daily 4:00 am` | Set the daily reset time |
| `/dailies reset-time weekly sunday 11:59 pm` | Set the weekly reset day and time (the time is optional) |
| `/dailies help` | List the commands |

Escape closes the most recently opened window first, one window per press.

## Resets

- By default, dailies reset at midnight and weeklies reset Saturday at 11:59 PM, local time.
- You can change both in Settings, in 15-minute steps, or to any exact minute with `/dailies reset-time`. Times can be typed as `4am`, `4:30 pm` or `16:30`, and days as a full name or the first three letters.
- Changing a reset time keeps the checks you've already made, and doesn't send a second guild post.
- Progress and settings are shared by every character on your account.

## Links

Addons can't open a web browser, so links open a small box with the address already selected. Press Ctrl+C to copy it, then paste it into your browser.

- **xpchurch.com**, at the bottom left of the checklist window: XP Church's website.

## Settings

- Open automatically on login or reload (on by default).
- Post to guild chat when you finish all seven dailies or all seven weeklies (both on by default):
  - "[XP Church] I finished all my Divine Dailies!"
  - "[XP Church] I finished all my Divine Weeklies!"
- Lock the window position.
- Window size from 60% to 130%, and a reset for position and size.

A guild post is sent only when you click the last unchecked item in a list while you're in a guild, and at most once per list per reset, across all your characters. Unchecking and rechecking a box doesn't post again. If the game blocks the message, it isn't retried.

## Building and testing

Requires Node 18 or later. The `tools` folder isn't included in releases. Run `npm install` in `tools` once.

- `npm test` (in `tools`) checks every Lua file's syntax and runs the tests in `tools/test`, outside the game.
- `tools/make-zip.bat` builds a test zip in `dist`.

## Verse of the day (on hold)

A verse of the day window was built and then taken out of the addon while the church decides which Bible translation to use. It is kept in git, complete with its build script and tests:

- Tag `verse-of-the-day-v1` and branch `verse-of-the-day` point at the finished feature.
- To bring it back, revert the commit that removed it: `git revert <commit>`, where `<commit>` is the "Move the verse of the day out of the addon" commit (`git log --oneline --grep "Move the verse"` finds it). Then run `npm install` and `npm test` in `tools`, and rebuild `Verses.lua` with `tools/build-verses.js` for the chosen translation.
- The verse calendar comes from YouVersion, which allowed the addon to store the references. NIV text needs Biblica's written permission first; King James Version text needs no permission.
