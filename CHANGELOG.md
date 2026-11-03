# Divine Dailies

## v1.2.0

First release under the name Divine Dailies (formerly XP Church Checklist).

- Works on retail (12.1) and World of Warcraft: Forever (1.60.1), and loads on Classic Era (1.15.9).
- New commands: `/dailies` and `/divine`. `/xpc` still works.
- Escape now closes the settings window first, then the checklist.
- `/dailies help` lists every command, including `/xpc`.
- Closing the checklist also closes its settings window.
- Guild posts use the current chat API.
- New verse of the day window (`/dailies verse`, or the button in the checklist). Read earlier verses back to January 1 with PREVIOUS and NEXT. Verses follow YouVersion's Verse of the Day calendar, in the King James Version. On today's verse, a checkbox marks SCRIPTURE done.
- Links you can copy: xpchurch.com in the checklist window, and www.bible.com with the verse credit.
- Optional hydrate and move-your-body reminders (the REMINDERS tab in Settings, or `/dailies reminders`), off by default. Each has its own interval and can stop once its habit is checked. They wait until you're out of combat, boss fights and cinematics. Each reminder gets its own row in the pop-up with DONE, SNOOZE 10 MIN and DONE FOR TODAY, which can also check the habit off (on by default).
- Escape closes one window per press, most recently opened first.
- Choose your own reset times: the daily reset time, and the weekly reset day and time. Change them in Settings (15-minute steps) or with `/dailies reset-time`. The defaults are still midnight and Saturday 11:59 PM, and changing them keeps your current checks.
