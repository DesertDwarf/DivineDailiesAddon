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
| `/dailies verse` | Open or close the verse of the day (also a button in the window) |
| `/dailies reminders` | Open Settings on the REMINDERS tab |
| `/dailies settings` | Open or close settings (also a button in the window) |
| `/dailies hide` | Close the checklist |
| `/dailies reset daily` | Clear today's checks, and undo DONE FOR TODAY on the reminders |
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

## Verse of the day

The VERSE OF THE DAY button opens a separate window with today's verse in the King James Version. Long passages scroll. Use PREVIOUS and NEXT to read earlier verses, back to January 1, but never past today, and TODAY to jump back. The new day's verse appears at your daily reset time.

On today's verse, **Mark SCRIPTURE done for today** checks SCRIPTURE off on the checklist (click again to uncheck it). It stays in step with the checklist, and completing your dailies this way sends the guild post as usual.

The verses are in `Verses.lua`, which `tools/build-verses.js` generates. The verses follow YouVersion's Verse of the Day calendar, used with YouVersion's permission, in the King James Version. The credit line links to www.bible.com, as YouVersion asked.

## Reminders

Optional pop-up reminders for HYDRATE and MOVE YOUR BODY, both off by default. Set them up on the REMINDERS tab of Settings, or go straight there with `/dailies reminders`. For each one you can:

- Turn it on or off.
- Choose how often: 10, 15, 20 or 30 minutes, 1 hour, 1 hour 30 minutes, or 2 hours.
- Choose whether it keeps reminding after you've checked that habit off for the day. By default HYDRATE does and MOVE YOUR BODY doesn't.
- Choose whether DONE FOR TODAY also checks that habit off on the checklist (on by default). If that completes your dailies, the guild post goes out just as if you'd clicked the box.

A reminder that comes due during combat, a boss encounter or a cinematic waits, and shows as soon as that's over. Each due reminder gets its own row in the pop-up, with its own buttons, so you can answer HYDRATE and MOVE YOUR BODY differently. A reminder that comes due while the pop-up is open is added as a new row. Each row's buttons:

- **CLOSE**: close it and start the timer over.
- **SNOOZE 10 MIN**: remind again in 10 minutes.
- **DONE FOR TODAY**: no more of that reminder until your daily reset, and, unless you've turned it off, check that habit off.

Pressing Escape answers every row still showing. What it does is a setting on the REMINDERS tab, "When hitting ESC the popup will:": CLOSE (the default), SNOOZE 10 MIN or DONE FOR TODAY.

After each answer, a line in chat says what happened, for example "HYDRATE: snoozed until 9:47 PM." or "HYDRATE: closed, next reminder at 9:52 PM."

The timers count time you're logged in: logging in starts them over, but a `/reload` doesn't. TEST REMINDER on that tab shows the pop-up without changing any timers.

## Links

Addons can't open a web browser, so links open a small box with the address already selected. Press Ctrl+C to copy it, then paste it into your browser.

- **xpchurch.com**, at the bottom left of the checklist window: XP Church's website.
- **www.bible.com**, in the verse window's credit line, as YouVersion asked.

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
- `tools/make-zip.bat` builds a test zip in `dist`. A commit tagged with a version, such as `v1.0.0`, is named after the tag; any other commit is named after the top CHANGELOG version and the commit, such as `1.0.0-<commit>`. Releases get a version tag (`v1.0.0`); test builds for the pastor get a beta tag of the next version (`v1.0.1-beta.1`). Pushing any `v` tag publishes it: a beta becomes a GitHub pre-release, anything else a full release on CurseForge and GitHub.
- `tools/deploy.bat` builds that zip and installs it into each AddOns folder listed in `tools/deploy-targets.txt` (one per line; the file stays on your computer). Add `-WhatIf` to only show what it would do. Then `/reload` in game, or restart it if files were added or removed.

### The verse list

- `node tools/build-verses.js --sample` repeats `tools/sample-references.txt` through the year.
- `node tools/build-verses.js --youversion` uses YouVersion's Verse of the Day calendar for the references (YouVersion agreed to the addon storing them). It needs the YouVersion app key in the `YVP_APP_KEY` environment variable; never put the key in a file in the repo.
- Add `--bible=<id>` to take the text from that YouVersion Bible instead of the KJV. Only do this for a translation whose publisher allows the text to be stored in the addon; NIV (Biblica) does not without separate written permission.

Either way, the verse text comes from the public-domain King James Version, through bible-api.com. Re-run once a year and release the new `Verses.lua`.
