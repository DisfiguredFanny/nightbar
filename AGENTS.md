# AGENTS.md

Nightbar is a small macOS 14+ menu bar app that makes the menu bar black with white icons. macOS picks the menu bar's colours from the wallpaper and ignores windows, so Nightbar puts a backing window just below each screen's menu bar, above the grey macOS lays under it on a light wallpaper: white under black text, black under white text (`MenuBarShading.backing`). A contrast window over the menu bar remaps its colours to black with white text, the backing included (`ColorRemap`, `ColorRemapView`, which uses private Core Animation classes), and a black strip just above the wallpaper fills in wherever the two do not show. `MenuBarShading` holds the greys macOS draws the bar in, including the solid greys of Reduce Transparency in dark and light mode; the remap turns each row's background black and its text white in a straight line, so faint icon parts (missing Wi-Fi bars, quiet speaker waves) keep their strength. `IconLegibilityTests` draws hard SF Symbols the way macOS does and checks the remapped result looks like the icons drawn white on black; `swift test --attachments-path <folder>` saves pictures of each case. Nightbar's own status item reports whether macOS draws the menu bar light or dark (`MenuBarAppearanceWatcher`). Each screen gets one set of these windows per Space (`ScreenOverlay`), so they slide with the Space during a swipe. A full-screen app has macOS hide the menu bar; when the menu bar slides down over the app, macOS paints the wallpaper behind it, so `MenuBarRevealWatcher` reads the window list when the pointer reaches or leaves a menu bar and each frame the window server reports the menu bar window moving (`MenuBarWindowEvents`, private SkyLight events; without them it reads every frame while a full-screen app shows and the pointer is on a menu bar), and the contrast layer then divides how bright the menu bar looks by how bright its own blurred surroundings look, so the wallpaper of any colour reads as white and macOS's dark grey icons keep their strength, before remapping it with a wider margin that also turns fine wallpaper detail black (`ColorRemapView.Reading`, `MenuBarShading.remapOverWallpaper`). Full-screen Spaces, and desktops while an app in full screen covers them (as VLC does on a desktop; the watcher learns when the active app hides or shows the menu bar from `NSApp.currentSystemPresentationOptions`, and reads the window list every frame for a second after that or a Space change, and never otherwise), get no corners, and the backing and contrast layer only while the menu bar is pulled down. The backing and contrast layer are separate windows the screen may update a frame apart, so they switch while the contrast layer turns everything black for a few frames (`ScreenOverlay.switchLook(to:)`). AppKit only shows windows on the active Space, so `Spaces` uses private SkyLight functions to list each display's desktops (`DisplaySpaces`) and put windows on them ahead of time, also on desktops added later. Without those functions a Space gets its windows the first time it becomes active.

Swift Package (tools 6.0, Swift 6 language mode, so the compiler checks data-race safety), AppKit, and one dependency: Sparkle (pinned exactly in `Package.swift`), which updates the app. It builds and tests only on macOS with Xcode 26 or later.

## Layout

- `Sources/Nightbar/` — executable entry point (`main.swift`).
- `Sources/NightbarCore/` — app logic: overlay window, status menu, screen geometry, launch at login.
- `Tests/NightbarCoreTests/` — tests (swift-testing).
- `Resources/` — `Info.plist` and the `AppIcon.icon` Icon Composer source.
- `scripts/channel.sh` — names the app, its release files, bundle ID and update feed for `CHANNEL=stable` (default: `Nightbar`) or `CHANNEL=beta` (`Nightbar (beta)`, a separate app); the other scripts source it.
- `scripts/build-app.sh` — builds `build/Nightbar.app` (or `build/Nightbar (beta).app`), embeds `Sparkle.framework`, compiles the icon and signs it from the inside out; with a Developer ID when `SIGNING_IDENTITY` is set.
- `scripts/notarize.sh` — has Apple notarize the signed app and packages it as `build/Nightbar.zip` and `build/Nightbar.dmg` (`Nightbar-beta.*` for beta) for a release.
- `scripts/check-sparkle-key.sh`, `scripts/make-appcast.sh` — release helpers: check that `SPARKLE_PRIVATE_KEY` matches `SUPublicEDKey` in Info.plist, and write a channel's one-item Sparkle feed with the signed zip.
- `scripts/find-dead-code.sh` — finds unused code with `swiftlint analyze`.
- `website/` — the nightbar.app landing page: Vite+ with Bun, TypeScript and plain CSS. Sections are TypeScript modules in `website/src/sections/`, rendered into `index.html` (and the page for unknown paths into `404.html`) at build time; one CSS file per section in `website/src/styles/`. Run `bun run check`, `bun run fallow` (dead code, duplication and complexity), `bun run test`, `bun run build` and `bun run e2e` (Playwright end-to-end tests in `website/e2e/`, against the built site with the `vercel.json` headers) there (formatting: 4-space indents, single quotes, no semicolons, via `vp fmt`).
- `renovate.json`, `.github/workflows/renovate.yml` — self-hosted Renovate: one weekly dependency PR into `development` on an `update/` branch, which Renovate merges itself once every check is green. It runs only when the `RENOVATE_TOKEN` secret is set.
- `.github/workflows/` — release (a `v1.2.3` tag publishes Nightbar; a `v1.2.3-beta.N` tag publishes Nightbar (beta) as a GitHub pre-release; then it writes that channel's Sparkle feed, `appcast.xml` or `appcast-beta.xml`, to the `gh-pages` branch, served by GitHub Pages), branch-name checks, and `ci.yml`, which runs on every pull request and on pushes to `development`. It calls `swift.yml` (build with warnings as errors, tests, `swift format`, SwiftLint, dead code via `swiftlint analyze`, jscpd) when the Swift code or the files its checks read change (`Package.swift`, the lint, format and jscpd config, `scripts/find-dead-code.sh`, its workflow) and `website.yml` when `website/` or `install.sh` changes; docs-only changes run neither, then its "All checks passed" job, the required check on `development`, sums them up (release pull requests from `development` into `main` reuse the push run). `.github/actions/select-xcode` switches the macOS runner to its newest stable Xcode.

## Build and test

```bash
swift build -Xswiftc -warnings-as-errors                 # build; any warning fails it
swift build --build-tests -Xswiftc -warnings-as-errors   # same for the tests
swift test
./scripts/build-app.sh   # full app bundle at build/Nightbar.app
swift format format --in-place --recursive Sources Tests Package.swift   # format (config: .swift-format)
swift format lint --strict --recursive Sources Tests Package.swift       # check formatting
swiftlint lint --strict   # lint (config: .swiftlint.yml, Tests/.swiftlint.yml; install: brew install swiftlint)
./scripts/find-dead-code.sh   # dead code: clean verbose build, then swiftlint analyze (analyzer_rules in .swiftlint.yml)
bunx jscpd@5.4.3   # duplication (config: .jscpd.json; runs with Bun)
```

Keep the build free of warnings. Package.swift stays free of unsafe flags, so `-warnings-as-errors` is passed on the command line. For concurrency, isolate AppKit and UI code to the main actor with `@MainActor` and make values that cross actors `Sendable`. Use `MainActor.assumeIsolated` only where AppKit guarantees the main thread, and avoid `nonisolated(unsafe)` and `@unchecked Sendable`; when one is truly needed, give it a comment with the reason.

SwiftLint leaves layout to swift-format, so its layout rules stay off. Fix findings in the code; use `// swiftlint:disable:next <rule>` only with a short reason.

`swiftlint analyze` reads compiler arguments from a verbose build log and skips files missing from it, so `scripts/find-dead-code.sh` always builds from scratch in a temporary folder. Remove dead code it finds; name parameters a protocol or override fixes but you don't read `_`; for code that is in fact used, use `// swiftlint:disable:next unused_declaration` with a short reason. jscpd fails on any copied block; extract the shared code instead of raising its limits.

Branching, commit, code style and pull request rules are in [CONTRIBUTING.md](CONTRIBUTING.md).
