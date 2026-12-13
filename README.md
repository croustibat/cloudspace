# CloudSpace

A disk cleaner for developer Macs that tells you what deleting each thing actually costs you before it deletes
anything, and moves what you don't open any more to iCloud Drive or a NAS.

CloudSpace is a fork of [Major Tom](https://github.com/tjlondon-npauctions/majortom) by Tom Jordan: same rules and
safety model, a new look (dark, one screen per job), iCloud Drive as a destination and a History of everything freed.

![Space screen](docs/screenshots/space.jpg)

## Install

Needs macOS 15 or later and Xcode 26 (Swift 6.2). There is no prebuilt release yet, so you build it:

```sh
git clone https://github.com/croustibat/cloudspace.git CloudSpace && cd CloudSpace
scripts/install-from-source.sh --dry-run  # show what it would do
scripts/install-from-source.sh            # build, then copy CloudSpace.app to /Applications
```

It never uses `sudo`, refuses to overwrite anything that isn't a CloudSpace build, and refuses while that copy is
running (quit it from its menu bar icon first). Run it again to update.

The command line tool is inside the app. Link it onto your `PATH` if you want it:
`ln -s /Applications/CloudSpace.app/Contents/Helpers/cloudspace ~/.local/bin/cloudspace`.

Builds are ad-hoc signed and not notarised (that needs a paid Apple Developer account): macOS can check the app
hasn't been modified, but not who made it. Each new build looks like a new app to macOS, so it may ask for Full Disk
Access (and Documents / Desktop / Downloads access) again after you update. Once a release is published with
`scripts/release.sh`, [`install.sh`](install.sh) installs it without Xcode.

## The screens

- **Space**: how full the disk is, what could still be freed, and what CloudSpace has freed so far.
- **Clean**: every cache, build output and leftover it found, by safety tier, each with what deleting it costs.
- **Projects**: stale projects, with git warnings; hibernate one to remove its `node_modules`, `Pods`, build output.
- **Move**: what you haven't opened in months (stale projects, Xcode archives, large files), to iCloud Drive or a NAS.
- **In iCloud**: each move from this Mac to its destination: copying, uploading, then the originals left in the Trash.
- **History**: everything freed over time, and every clean and move with what happened to each item.

| | |
|---|---|
| ![Clean](docs/screenshots/clean.jpg) | ![Move](docs/screenshots/move.jpg) |
| ![In iCloud](docs/screenshots/in-icloud.jpg) | ![History](docs/screenshots/history.jpg) |

*Screenshots are taken in fixture mode: the projects and files shown are fake.*

## What makes it different

- **Every item explains itself.** What happens if you delete it, how it comes back, and what it costs (a rebuild, a
  re-download, a re-setup, or nothing).
- **Safety tiers.** *Safe* (regenerates automatically), *Costs time* (works again after a rebuild or download you'll
  notice) and *Review* (your data, or not automatically recoverable).
- **Review before clean.** Every clean is a dry run first, shown in a review sheet listing exactly what will be
  removed and how.
- **Measured results.** Space freed is measured from the disk's free space before and after, not summed from
  estimates.
- **Moves with verification.** The copy is read back and checked before the original goes to the Trash. On iCloud
  Drive, the local copy is freed once macOS has uploaded it. One-click restore.
- **Menu bar alerts.** Free space at a glance, an optional low-space notification, and Quick Clean for safe items.

## Features

- Xcode: DerivedData (flags entries whose project is gone), archives, device support, simulator devices, runtimes
  and caches
- JavaScript: npm, pnpm store (`pnpm store prune`), Yarn, Bun, Expo caches, nvm Node versions (active/default
  protected)
- Android: SDK system images, platforms, build-tools, NDK (images no AVD uses are flagged), emulators, Gradle
- Rust (cargo registry, rustup toolchains), Homebrew, CocoaPods, SwiftPM, JetBrains caches (old versions flagged)
- Docker and Time Machine local snapshots (report only, with the commands to run yourself)
- App caches and logs, the Trash
- Large and old files, installer leftovers in Downloads, data left behind by removed apps (all Trash only)
- Projects with stale detection, git warnings (uncommitted, unpushed, no remote), pin and hide
- Move to iCloud Drive or a NAS, and restore; a history of every real clean and move
- `cloudspace` command-line tool with JSON output

Tools you don't have installed simply show nothing.

## Safety model, in plain terms

- Nothing is removed without you reviewing it first. The CLI is a dry run unless you pass `--execute`.
- Right before acting, each path is re-found by its rule and re-checked: it must be inside your home folder (or one
  allow-listed system folder for simulators), never `~`, `~/Library`, `~/Documents`, a project root or a volume
  root, and not reached through a symlink that escapes.
- Caches are deleted outright (trashing a cache frees nothing). Your own files only ever go to the Trash.
- A move sends the original to the Trash only after the copy has been verified. In iCloud can then delete those
  originals from the Trash, only once the copy is uploaded and the original still matches what was copied.
- It never uses `sudo`. Fixes that need admin rights are shown as a command for you to run.
- Every real clean, hibernation and move is logged to `~/Library/Application Support/CloudSpace/history.jsonl`.
  (Before the rename this folder was `…/MajorTom`; CloudSpace renames it the first time it starts.)

## Requirements

- macOS 15 (Sequoia) or later. Developed and tested on macOS 26; on macOS 15 it uses standard controls where
  macOS 26 has Liquid Glass. macOS 15 is supported by the build but hasn't been tested on a real macOS 15 Mac yet.
- Apple Silicon or Intel: `scripts/bundle.sh` builds universal binaries (arm64 + x86_64). Intel is untested.
- Xcode 26 / Swift 6.2 to build (Command Line Tools alone may lack the macOS 26 SDK). No third-party dependencies.

## First run

- **Full Disk Access** (System Settings → Privacy & Security → Full Disk Access): optional, but without it
  CloudSpace can't measure the Trash or check app Containers. macOS also asks once for Documents / Desktop /
  Downloads access on the first scan (used for large and old files).
- **Project folders** are detected automatically (`~/Projects`, `~/Developer`, `~/Code`, `~/src`, `~/repos`,
  `~/WebstormProjects`, `~/IdeaProjects`, `~/Documents/GitHub`, …). If none exist, Projects offers
  **Add Project Folder…**; change the list any time in Settings → Projects.
- **Moving** is off until you choose a destination: a folder in iCloud Drive, or a NAS share (connect it in Finder
  with ⌘K first), in Move or Settings. Other local folders are refused.
- **Your own apps:** add your bundle-ID prefix (e.g. `com.yourname.`) under Settings → Files so data from apps you
  build is never called a leftover.

The app has a main window and a menu bar item; closing the window keeps it in the menu bar.

## Command line

```
cloudspace scan [--rule <id>]... [--items] [--json] [--large-mb N] [--old-days N] [--old-min-mb N]
cloudspace rules [--json]
cloudspace clean --rule <id> [--item <id>]... [--flagged] [--action <id>] [--execute] [--json]
cloudspace history [--json]
cloudspace projects [--stale] [--dirs] [--json]
cloudspace offload [--candidates] [--evict [--execute]] [--json]
cloudspace help [<command>]
```

`clean` is a dry run unless `--execute` is given. Without `--item` or `--flagged` it selects every cleanable item of
the rule; each `--item` (id or display name, from `cloudspace scan --rule <id> --json`) must match exactly one
cleanable item or nothing happens. `--action` can't be combined with `--item`/`--flagged`. `projects` and `offload`
only list (`offload --evict --execute` frees local copies already uploaded to iCloud Drive); hibernating, moving and
restoring are done in the app.

Valued flags accept `--flag value` or `--flag=value`. Unknown or misspelt flags, a missing value, a repeated
single-value flag or a stray argument is an error (exit 2) before anything is scanned. `--help` / `-h` anywhere
(or `cloudspace help <command>`) prints help and does nothing else.

## Try it safely: fixture mode

```sh
scripts/bundle.sh
build/CloudSpace.app/Contents/MacOS/MajorTom --fixture
```

Runs the app against a throwaway fake home in the temp folder (deleted on quit), with fake caches, projects and
files, simulated commands, a fixture Trash folder and a fake NAS share. Nothing real is touched, so you can click
every button. `--fixture-empty` shows what a fresh Mac looks like. More dev flags (`--demo`, `--sidebar`,
`--snapshot`) are listed in [CLAUDE.md](CLAUDE.md).

## Development

```sh
swift build && swift test     # debug build + fixture-based tests (temp folders only)
scripts/bundle.sh             # release build -> build/CloudSpace.app (universal, ad-hoc signed)
```

`build/cloudspace` links to the CLI inside the bundle. `OUT_DIR=<folder>` builds somewhere other than `build/`;
`ARCHS=arm64` builds one architecture only (faster); `BUNDLE_ID=<id>` changes the bundle identifier. The version
comes from the `VERSION` file.

Rules live in `Sources/MajorTomCore/Rules/`, one file per category (the Swift modules keep their Major Tom names). A
rule is a resolver (which paths), a tier, a removal method, and three honest sentences: impact, recovery and cost.
See [CLAUDE.md → Adding things](CLAUDE.md#adding-things) for the steps and [CONTRIBUTING.md](CONTRIBUTING.md) for
the tests every rule needs. [SPEC.md](SPEC.md) has the full behaviour and [PROGRESS.md](PROGRESS.md) what each
milestone built and what is still open.

## Status and limitations

- A personal project, built with AI coding agents (Claude Code) and reviewed by its author. It is not a product.
- Tested on one Mac. Folder layouts, tool versions and NAS setups on yours may differ.
- Ad-hoc signed and not notarised; not sandboxed (it couldn't do its job otherwise) and not on the App Store.
- Real notifications and the login item have only been exercised through test fakes.

## Disclaimer

CloudSpace deletes files. It tries hard to delete only what you confirm, but it comes with **no warranty of any
kind**. Read the review sheet before every clean, keep backups, and don't clean anything you don't understand.

## Licence

MIT, see [LICENSE](LICENSE). Copyright (c) 2026 Tom Jordan (Major Tom); the CloudSpace changes are under the same
licence.
