# AGENTS.md

README.md says what this is and how it is built. This file holds the commands to run.

## Commands
- Build: `swift build` (debug) or `swift build -c release`
- Tests: `swift test`
- Run for development: `.build/debug/dymo-bridge --http --port 41952 --dry-run`. `--dry-run` renders labels and sends nothing to CUPS. `--help` lists the flags.
- Installer: `./scripts/build-pkg.sh` writes `dist/DymoBridge-<ver>.pkg`.

## Before a push
- The default branch is `master`.
- The tests in `Tests/DymoBridgeTests` cover label parsing, template adjustments and barcodes. Rendering, the HTTP routes and the print queue have none yet. A change there adds them. `testdata/` holds sample label XML.
- This repo is public. Captured print requests in `~/Library/Logs/DymoBridge/captures/` can hold label content from a real site. Never commit them.
