# Contributing to Nightbar

Thanks for helping out. This guide covers how branches work, how to build and test, and how to get a change merged.

## Branches

| Branch | What it is for |
| --- | --- |
| `main` | Released code only. Nobody pushes to it directly. It changes only by merging a pull request from `development`. |
| `development` | Day-to-day integration. All finished work lands here first. |
| `feat/…`, `fix/…`, `chore/…`, … | Short-lived branches for one change each, cut from `development`. |

### Branch names

Every working branch has a type prefix and a short, meaningful name in lowercase kebab-case:

```
<type>/<short-description>
```

| Prefix | Use it for |
| --- | --- |
| `feat/` | A new feature |
| `fix/` | A bug fix |
| `chore/` | Maintenance, tooling, repo housekeeping |
| `update/` | Updating something that exists, such as dependencies or assets |
| `docs/` | Documentation only |
| `refactor/` | Restructuring code without changing behaviour |
| `build/` | Build scripts and packaging |
| `test/` | Adding or fixing tests |

Good: `feat/launch-at-login`, `fix/strip-on-new-screen`, `chore/contributing-guide`.
Not allowed: names without a prefix (`my-branch`), tool-generated names (`claude/…`, `copilot/…`), or vague names (`fix/stuff`, `feat/wip`).

A check on every pull request enforces this. Pull requests into `main` must come from `development`.

## Workflow

1. Start from the latest `development`:

   ```bash
   git checkout development
   git pull
   git checkout -b feat/short-description   # see Branch names
   ```

2. Make your change in small, focused commits.
3. Build and test locally (see below).
4. Push your branch and open a pull request **into `development`**.
5. Once reviewed, it is merged into `development`.

When `development` is ready for a release, a maintainer opens a pull request from `development` into `main`. Merging that pull request is the only way code reaches `main`.

## Requirements

- macOS 14 or later
- Xcode 26 or later (the build uses Xcode's `actool` to compile the app icon)

Nightbar uses AppKit, so it builds and tests only on a Mac.

## Build

Nightbar compiles in Swift 6 language mode, so the compiler checks data-race safety: code that could touch the same state from two threads at once does not build. Keep the build free of warnings too. Build with warnings treated as errors, for the app and for the tests:

```bash
swift build -Xswiftc -warnings-as-errors
swift build --build-tests -Xswiftc -warnings-as-errors
```

The flag is passed on the command line rather than set in `Package.swift`, which stays free of unsafe flags.

Mark AppKit and other UI code `@MainActor`, and make values that cross actors `Sendable`. Use `MainActor.assumeIsolated` only where AppKit guarantees the main thread. Avoid `nonisolated(unsafe)` and `@unchecked Sendable`; if one is truly needed, add a comment that says why it is safe.

To build the full app bundle with its icon:

```bash
./scripts/build-app.sh
open "build/Nightbar.app"
```

## Test

```bash
swift test
```

`IconLegibilityTests` checks that hard menu bar icons, such as Wi-Fi with missing bars or a quiet speaker, stay readable after Nightbar remaps the menu bar's colors. To see what it checks, save its pictures (what macOS draws, what Nightbar shows, and the icons drawn white on black) into a folder that exists:

```bash
swift test --filter IconLegibilityTests --attachments-path /tmp/nightbar-icons
```

## Format

The Swift code is formatted with `swift format`, which ships with the Swift toolchain. Its settings are in `.swift-format` at the repo root.

```bash
swift format format --in-place --recursive Sources Tests Package.swift   # format the code
swift format lint --strict --recursive Sources Tests Package.swift       # check formatting and style
```

## Lint

The Swift code is linted with [SwiftLint](https://github.com/realm/SwiftLint), which looks for risky patterns such as force unwrapping and keeps functions, types and files small. Install it with `brew install swiftlint`. Its settings are in `.swiftlint.yml` at the repo root; `Tests/.swiftlint.yml` relaxes a rule for the tests. SwiftLint leaves layout to `swift format`, so the two never disagree.

```bash
swiftlint lint --strict
```

## Code style

Follow the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/) and these conventions. SwiftLint checks the ones it can.

- Use `let` unless the value changes.
- Prefer a `struct` or `enum`. Use a `class` only when the type needs identity, AppKit subclassing, `@objc` or shared mutable state, and mark it `final`. Use a case-less `enum` for a namespace of static members.
- Give everything the narrowest access that works: `private` for helpers and stored properties, `internal` when another file or a test needs it, `public` only for what `Sources/Nightbar/main.swift` uses.
- No force unwrapping, `try!` or `as!` in app code. The one exception, which SwiftLint also allows, is `URL(string:)!` on a fixed URL literal.
- Model a state or an error as an `enum` with associated values rather than several flags and optionals.
- Inject a dependency through a protocol or a closure when a test needs to replace it, as `MenuBarOverlay` takes its `WindowServer` and `NightbarSettings` its `UserDefaults`. Don't add one otherwise.
- Write Bool properties as assertions (`isEnabled`, `hasBeenShown`), and write `Self` inside a type rather than its name.
- Give each type in `Sources` a short `///` doc comment, and each member whose name does not tell the whole story.
- Put each protocol conformance in its own `extension Type: Protocol`, except ones the compiler synthesizes (`Equatable`, `Sendable`, `CaseIterable`) and SwiftUI's `View`. Split long types into `// MARK: -` sections.

## Dead code

SwiftLint's analyzer rules find unused code: `unused_declaration` reports declarations nothing uses, public ones included, and `unused_import` reports imports a file does not need. They are set in `.swiftlint.yml`. `unused_parameter`, a plain lint rule, reports parameters a function never reads. The analyzer needs each file's compiler arguments, so the script builds the app and the tests from scratch in a temporary folder and runs `swiftlint analyze` on the build log. The tests count as users of the code.

```bash
./scripts/find-dead-code.sh
```

Remove the dead code it finds. When a protocol or an override fixes a parameter you don't read, name it `_`. For code that is in fact used, use `// swiftlint:disable:next unused_declaration` with a short reason.

## Duplication

[jscpd](https://github.com/kucherenko/jscpd) finds copied blocks of code in `Sources` and `Tests`. It runs with [Bun](https://bun.sh), so there is nothing to install besides Bun. Its settings are in `.jscpd.json` at the repo root, and it fails on any copied block of 50 tokens and 5 lines or more.

```bash
bunx jscpd@5.4.3
```

Please make sure the build with warnings as errors, `swift test`, both lint checks and the dead code and duplication checks pass before you open a pull request.

GitHub Actions runs these checks on pull requests and on pushes to `development` (`.github/workflows/ci.yml`, which calls `swift.yml`) and shows a failing check on the pull request. Its "All checks passed" job is the one required check on `development`: it passes once every check that had to run has passed, so "Merge when ready" can wait for it. It uses the newest stable Xcode on the runner, which may be older than yours, so `swift format` can now and then disagree with your local result. Pull requests run it only when they change the Swift code or a file its checks read (`Package.swift`, `Package.resolved`, `.swift-format`, `.swiftlint.yml`, `.jscpd.json`, `scripts/find-dead-code.sh` or a CI workflow), so website-only and docs-only pull requests skip it, and so does the release pull request from `development` into `main`, which shows the result of the push run on `development` for the same commit.

## Website

The landing page at [nightbar.app](https://nightbar.app) lives in `website/`: a [Vite+](https://viteplus.dev) project using [Bun](https://bun.sh), TypeScript and plain CSS. The page is written as small TypeScript modules in `website/src/sections/` and rendered into `index.html` at build time, so it ships as static HTML. `404.html`, rendered the same way, is the page Vercel serves for paths the site does not have. Vercel deploys it with `website` as the project's root directory.

```bash
cd website
bun install
bun run dev     # http://localhost:8040
bun run check   # format, lint and type check
bun run fallow  # unused code, duplication and complexity
bun run test
bun run build   # writes website/dist/
bunx playwright install chromium   # once, for the end-to-end tests
bun run e2e     # builds, then checks the page in Chromium with its production headers
```

The end-to-end tests in `website/e2e/` serve the built site with the headers from `vercel.json`, so they catch a script that the Content Security Policy blocks. They run at desktop and phone size.

Dependencies in `website/package.json` are pinned to exact versions, without `^` or `~`. `website/bunfig.toml` makes `bun add` save exact versions, and Renovate keeps them pinned when it updates them.

## Releases

Releases are built by GitHub Actions (`.github/workflows/release.yml`). After `development` has been merged into `main`, tag the merge commit on `main` and push the tag:

```bash
git checkout main && git pull
git tag v1.0.0
git push origin v1.0.0
```

The workflow sets the version from the tag, tests and builds the app, signs it with the Developer ID certificate and has Apple notarize it (`scripts/notarize.sh`). It publishes a GitHub release whose notes `scripts/release-notes` writes from the Conventional Commits since the previous release, as semantic-release does: features, bug fixes and performance improvements, each linked to its commit, while docs, ci, build, chore, refactor and test commits stay out. The release carries two files: `Nightbar.dmg`, which the website's download button and `https://nightbar.app/download` point at, and `Nightbar.zip`, which `install.sh` and the in-app updater download. Then it writes the stable update feed, `appcast.xml`, and commits it to the `gh-pages` branch, which GitHub Pages serves at `https://philfreshman.github.io/nightbar/appcast.xml`. The certificate, the App Store Connect API key and Sparkle's private key are secrets in the repository's `release` environment, which only `v*` tags can use; `.github/workflows/release.yml` lists them.

Nightbar updates itself with [Sparkle](https://sparkle-project.org). The feed holds only the newest release, with its GitHub release notes. Sparkle installs an update only when the zip is signed with the EdDSA private key that belongs to `SUPublicEDKey` in `Resources/Info.plist`, so a replaced release asset cannot take over an installed copy. Sparkle compares `CFBundleVersion`, which the workflow sets to its run number, so every release counts as newer than the one before. The workflow stops before building if the secret `SPARKLE_PRIVATE_KEY` does not match `SUPublicEDKey` (`scripts/check-sparkle-key.sh`).

Copies of Nightbar 1.0.1 and older have a homemade updater that downloads `releases/latest/download/Nightbar.zip`, so keep that file name: it is how they reach the first version with Sparkle.

The signing key is made once with Sparkle's `generate_keys`, which keeps it in the maintainer's login keychain, and its private half goes into the `release` environment:

```bash
swift package resolve
.build/artifacts/sparkle/Sparkle/bin/generate_keys     # prints the public key for SUPublicEDKey
.build/artifacts/sparkle/Sparkle/bin/generate_keys -x sparkle-private-key.txt
gh secret set SPARKLE_PRIVATE_KEY --env release < sparkle-private-key.txt && rm sparkle-private-key.txt
```

A new key pair locks out every installed copy, because they only trust the old public key. Keep the private key backed up.

To try signing and notarizing on your Mac before you tag, you need the Developer ID certificate in your keychain and a notary profile saved with `xcrun notarytool store-credentials`:

```bash
SIGNING_IDENTITY="Developer ID Application" ./scripts/build-app.sh
SIGNING_IDENTITY="Developer ID Application" NOTARY_PROFILE=nightbar-notary ./scripts/notarize.sh
```

### Beta releases

To let people try a change before it reaches `main`, tag a beta on `development` with a `-beta.N` suffix, counting up from 1 for each version:

```bash
git checkout development && git pull
git tag v1.1.0-beta.1
git push origin v1.1.0-beta.1
```

A beta tag builds a separate app, "Nightbar (beta)", with the bundle ID `local.nightbar.Nightbar.beta` (`scripts/channel.sh`). The workflow signs and notarizes it and publishes `Nightbar-beta.dmg` and `Nightbar-beta.zip` on a GitHub pre-release. GitHub leaves pre-releases out of its "latest" release, so the website, `https://nightbar.app/download` and `install.sh` keep offering the last final release. The beta app follows its own feed, `appcast-beta.xml`, so it only ever updates to the next beta, and the stable app never sees betas. To test locally, run `CHANNEL=beta ./scripts/build-app.sh`.

Both apps can be installed side by side, but only one runs at a time: whichever opens last quits the other (`SiblingApps`). A beta's notes start from the newest earlier release, beta or final, so they list only what is new. The final release's notes start from the previous final release, not the last beta.

Apple wants `CFBundleShortVersionString` to hold only numbers, so the workflow writes `1.1.0` there; the beta's full version, `1.1.0-beta.1`, is in its feed, which Sparkle shows. The workflow stops on any other tag form, such as `v1.1.0-rc.1`.

## Commit messages

Use a short prefix that says what kind of change it is, followed by a summary in the imperative mood:

```
feat: add launch at login toggle
fix: keep the strip on screens added after launch
docs: explain the branch workflow
build: compile the app icon into the bundle
refactor: rename source folders to Nightbar
```

## Commit authorship

Commits must be tied to the human contributor who owns the change, never to an AI agent or tool. When an agent writes the commit, it uses the contributor's own git identity.

Do not add agent attribution to commits or pull requests: no `Co-Authored-By` trailers for an agent, no session links, and no "Generated with ..." footers. Say which AI you used in the pull request's AI use section instead (see below).

## Pull requests

- Keep each pull request to one change.
- Describe what changed and why, and how you tested it.
- Add a screenshot when the change is visible in the menu bar or the app's menu.
- If an AI tool helped with the change, name the exact model and the effort level it ran at in the AI use section of the template. If none was used, write "None".

## App icon

The icon source is `Resources/AppIcon.icon`, an Icon Composer document. Edit it in Icon Composer (it ships with Xcode). Do not commit generated icon files; the build script compiles the icon.
