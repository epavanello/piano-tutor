# Piano Tutor — high-level goals

- Personal Synthesia-style piano tutor for **my daughter** learning piano (and me).
- **iPhone 16 app** (this repo): no paid Apple dev account (free Personal Team, re-sign every 7 days via `./install.sh`).
- **Android tablet / web** (big screen ≈ real key size): https://epavanello.github.io/piano-tutor/ — repo `epavanello/piano-tutor` (public, this repo; iOS app in private repo `epavanello/piano-tutor-ios`).
- MIDI keyboard via USB‑C; phone/tablet sound when no MIDI.
- Falling notes + **wait mode** (waits for the right key).
- Part modes: Melody (1 finger), Right, Left, Both, Listen — the device plays what you don't.
- Keyboard zoom + horizontal pan together (pinch + drag), multitouch keys.
- Vertical timeline scrub with inertia; scrubbing while playing must not pause.
- Scenic effects (silver sparkle à la Rousseau, aura).
- Song library: Nuvole Bianche (first target, right hand), kids songs (6–7 y/o), Golden (KPop Demon Hunters) easy version.
- Copyrighted MIDIs stay out of the public web repo (imported in-app).
- Principles: least code, least time wasted; very short answers in Italian.

## Ideas / open
- Full Golden MIDI (onlinesequencer.net/4759977, download manually) → adapt to 1-finger.
- Send accompaniment to the MIDI keyboard (MIDI out).
- Translate iOS UI to English (web already English).
