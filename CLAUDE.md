# Piano Tutor

High-level goals: @GOALS.md

- Answer in Italian, very short.
- iOS: XcodeGen (`xcodegen generate`), reinstall on iPhone with `./install.sh` (free team, re-sign every 7 days). Simulator ≠ device perf: never mutate @Published inside Canvas draw.
- Web/Android: single file `docs/index.html` (+ `docs/songs/index.json`). Bump cache name in `docs/sw.js` on changes.
- Songs: `tools/make_songs.py` (mido) → `Songs/` (iOS) and `docs/songs/` (web).
