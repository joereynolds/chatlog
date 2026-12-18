# Log Chat

A personal activity logger where every log is a chat. To log a meditation, you
message "Meditation". Everything stays on the device, in a SQLite database.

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

On Linux the database is `~/.local/share/dev.logchat.log_chat/log_chat.db`.
To try things without touching it, set `XDG_DATA_HOME` to another directory.

## Activity

The chart button on the home screen shows what was logged when: a calendar of
the year coloured by log, and the time of day. Filter them to one log at the top; tap a day to see its
entries.

## Export

The menu on the home screen exports every log to one CSV file; the menu in a
chat exports just that one. There is one row per entry:

    Date,Time,Log,Entry
    2026-12-18,07:05,Meditation,20 min sit

## Test

    flutter test                                # storage and date logic
    flutter test integration_test -d linux      # drives the real app

## Layout

- `lib/store.dart`: database and all reads and writes
- `lib/home_screen.dart`: chat list and search
- `lib/chat_screen.dart`: a conversation
- `lib/chat_editor.dart`: create or rename a log
- `lib/activity_screen.dart`, `lib/stats.dart`: charts and their sums
- `lib/export.dart`: CSV export
- `lib/theme.dart`: colours and text styles
