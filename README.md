# Log Chat

A personal activity logger where every log is a chat. To log a meditation, you
message "Meditation". Each log is a Markdown file in a folder of your choosing.

## Run

    make linux       # run on this computer
    make mobile      # build and install on a connected Android phone
    make test        # all checks

Android builds need JDK 17-24. `make mobile` gets JDK 17 from nix; without nix,
pass one in with `make JAVA_HOME=/path/to/jdk mobile`. Updating keeps the logs
already on the phone.

On desktop, Enter sends and Shift+Enter adds a line. Long-press or right-click
an entry to edit, re-time, copy or delete it. The clock button logs something
for an earlier time.

## Files

The logs folder starts as `log-chat` in your documents folder (on Android,
inside the app's private storage). Change it under Logs folder in the home
screen's menu; Android asks for all files access to do so. To try things
without touching your logs, set `LOG_CHAT_DIR` to another directory.

Each log is a file named after it, such as `Gym.md`, with an item per entry.
Indent further lines by two spaces:

    - 2026-12-18 07:05 20 min sit
    - 2026-12-18 18:30 Squat 3x5
      Bench 60kg

Scripts, LLMs and git can change these files while the app is open. An item
needs both a date and a time to count as an entry. Other text is ignored by the
app and left in place. `README.md`, `CLAUDE.md` and `AGENTS.md` are not logs.

Versions that used a database have it copied to files on the first start; the
database is kept as `log_chat.db.old`.

## Activity

The chart button on the home screen shows what was logged when: a calendar of
the year coloured by log, and the time of day. Filter them to one log at the top; tap a day to see its
entries, or to log something for it: add a note if you like, then tap a log.
Without a note the entry reads "Done".

## Export

The menu on the home screen exports every log to one CSV file; the menu in a
chat exports just that one. There is one row per entry:

    Date,Time,Log,Entry
    2026-12-18,07:05,Meditation,20 min sit

## Test

    flutter test                                # storage and date logic
    flutter test integration_test -d linux      # drives the real app

## Layout

- `lib/log_file.dart`: the file format
- `lib/store.dart`: the logs folder and all reads and writes
- `lib/folder.dart`: which folder that is, and access to it
- `lib/migrate.dart`: import from the old database
- `lib/home_screen.dart`: chat list and search
- `lib/chat_screen.dart`: a conversation
- `lib/chat_editor.dart`: create or rename a log
- `lib/activity_screen.dart`, `lib/stats.dart`: charts and their sums
- `lib/export.dart`: CSV export
- `lib/theme.dart`: colours and text styles
