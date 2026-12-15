# Piano Tutor

High-level goals: @GOALS.md

- Answer in Italian, very short.
- iOS: XcodeGen (`xcodegen generate`), reinstall on iPhone with `./install.sh` (free team, re-sign every 7 days). Simulator ≠ device perf: never mutate @Published inside Canvas draw.
- Web/Android: SvelteKit 3 + Svelte 5 runes + Tailwind 4 + shadcn-svelte (bits-ui) + `@lucide/svelte` icons, in `web/` (pnpm). `cd web && pnpm check && pnpm build` → writes the static site to `docs/` (GitHub Pages): commit `docs/` after every web change. Never edit `docs/` by hand. Offline cache = `web/src/service-worker.ts` (versioned per build, nothing to bump).
- Web structure: engine in `web/src/lib/engine/` (`midi.ts`, `tutor.svelte.ts`, `render.ts`, `fx.ts`, `sound.ts`), UI in `web/src/lib/components/` (shadcn primitives in `ui/`, never hand-rolled). Imports use `#lib/...` with explicit extension (`.js`, `/index.js`). Mobile-first: must work on iPhone portrait.
- Songs: `tools/make_songs.py` (mido) → `Songs/` (iOS) and `web/static/songs/` (web).
- Lezioni guidate: `tools/make_lessons.py` → `Songs/` e `web/static/songs/` (vedi TUTORIALS.md). Logica di verifica duplicata in `Tutor.swift` e `web/src/lib/engine/tutor.svelte.ts`: tenerle allineate.
