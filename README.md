# Log Chat

A file-based activity logger that works like a chat.

"talk" to your phone and each chat becomes a topic that gets logged.

I use this to track my climbs, stretches, gym sessions and other things.

## Screenshots

<p align="center">
  <img src="docs/screenshots/home.png" alt="Home: every log, most recently used first" width="200">
  <img src="docs/screenshots/chat.png" alt="A log: climbing sessions as messages" width="200">
  <img src="docs/screenshots/activity.png" alt="Activity: a year of climbs, gym sessions and stretches" width="200">
  <img src="docs/screenshots/quick-log.png" alt="Quick log: add something to any day" width="200">
</p>

## Run

    make linux       # run on this computer
    make mobile      # build and install on a connected Android phone
    make test        # all checks

Android builds need JDK 17-24. `make mobile` gets JDK 17 from nix; without nix,
pass one in with `make JAVA_HOME=/path/to/jdk mobile`. Updating keeps the logs
already on the phone.

