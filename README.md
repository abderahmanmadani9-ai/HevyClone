# Liftlog

A personal workout tracker for iPhone: start a workout, log sets with a rest timer and last
session's numbers beside each set, save it to history. SwiftUI + SQLite (GRDB), data stays
on the phone. Planning docs are in `replica/`.

## Get the IPA (no Mac needed)

1. Create a new **private** repository on github.com (no README), then from this folder:

   ```powershell
   git remote add origin https://github.com/<you>/liftlog.git
   git push -u origin main
   ```

2. Open the repository's **Actions** tab. The "Build IPA" workflow runs the unit tests on an
   iOS Simulator, then builds an unsigned `Liftlog.ipa`. Download it from the run's
   **Artifacts** (`Liftlog-ipa`). Private repos use paid macOS minutes after the free quota;
   a public repo builds for free.
3. To get a GitHub Release with the IPA attached, push a tag: `git tag v0.1.0` then
   `git push --tags`.

## Install it on the iPhone

Use **Sideloadly** or **AltStore** on Windows. Both re-sign the IPA with your own Apple ID
when installing:

- With a free Apple ID, the app has to be re-signed every 7 days (AltStore can refresh it
  automatically over Wi-Fi).
- With a paid developer account, it lasts a year.
- On iOS 16 and later, turn on Settings › Privacy & Security › Developer Mode the first time.

Sign in to Sideloadly or AltStore yourself; never paste your Apple ID password anywhere else.

## Change things

- Colours, spacing, type: edit `replica/design/tokens.json`, then run
  `python replica/design/gen_tokens.py` (regenerates `App/DesignSystem/Tokens.swift`) and
  check contrast with the replica-design `contrast.py`. CI fails if `Tokens.swift` is stale.
- Exercise library: edit `replica/tools/make_exercises.py`, run it. Only a fresh install
  gets new seed entries until a later migration adds them.
- Database: `replica/schema.sql` is the migration `v1` itself. Never edit it once you have
  real data. Add a new migration in `App/Database/AppDatabase.swift` instead.
