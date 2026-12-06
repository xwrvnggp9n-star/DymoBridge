# AGENTS.md

README.md says what this is and how it is built. This file holds the commands to run.

## Commands
- Build: `swift build` (debug) or `swift build -c release`
- Run for development: `.build/debug/dymo-bridge --http --port 41952 --dry-run`. `--dry-run` renders labels and sends nothing to CUPS. `--help` lists the flags.
- Installer: `./scripts/build-pkg.sh` writes `dist/DymoBridge-<ver>.pkg`.

## Before a push
- The default branch is `master`.
- There is no test target. A non-trivial change adds one (`Tests/` plus a `testTarget` in `Package.swift`). `testdata/` holds sample label XML.
- This repo is public. Captured print requests in `~/Library/Logs/DymoBridge/captures/` can hold label content from a real site. Never commit them.
