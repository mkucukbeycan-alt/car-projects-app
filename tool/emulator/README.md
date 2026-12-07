# Emulator harness (test only)

Runs the app's own `Store` code (v0.22.1, `lib/` unchanged) against the local
Firestore and Auth emulators with **two independent clients** (two Firebase
apps, two SDK instances, two caches: "device A" and "device B"). Project id
`demo-garage`: the `demo-` prefix means the SDKs can only reach the emulator,
never a real Firebase project. Nothing here touches Mehmet's data.

Scenarios: `integration_test/scenarios.dart`. Plan and IDs:
`docs/audits/integration-verification-plan.md`. Evidence:
`docs/audits/verification/v0.22.1/`.

## Run

Needs: Flutter (3.50), Node 18+, Java 21, Chromium + Playwright (`require('playwright')`).

```sh
# 1. Emulators (firebase-tools 15.38.1, Firestore emulator 1.22.0)
mkdir -p /tmp/emu && cd /tmp/emu && npm i firebase-tools@15.38.1
npm pack firebase@13.3.0 && tar xzf firebase-13.3.0.tgz   # -> /tmp/emu/package
cp <repo>/tool/emulator/firebase.json .   # fix the rules paths to <repo>/firestore.rules and storage.rules
npx firebase emulators:start --only firestore,auth,storage --project demo-garage &

# 2. Build the harness page; the Firebase JS SDK 13.3.0 comes from the npm
#    package (no CDN needed)
cd <repo> && sh tool/emulator/build_site.sh /tmp/emu/package /tmp/emu/site
(cd /tmp/emu/site && python3 -m http.server 8090 --bind 127.0.0.1 &)

# 3. Run all scenarios (one JSON line each), or one: add a prefix, e.g. BAV4
node tool/emulator/run.js http://127.0.0.1:8090/ > run.jsonl
```

`build_site.sh` copies `firebase-{app,auth,firestore-pipelines,storage}.js`
from the package (the npm package keeps the same file names as the CDN) and
preloads them, so `firebase_core_web` does not fetch them from gstatic.

Each scenario signs a fresh e-mail user in on both clients, so scenarios do
not see each other's data. A scenario passes when all its checks hold; the
`notes` say what was observed.

## v0.22.2 additions

- Storage emulator on port 9199 (`storage.rules` of this repo); the harness points device A's default `FirebaseStorage` at it (scenario `BAV5st`).
- `tool/emulator/diecast/`: the diecast app's own `Store` and backup importer, built from a read-only clone of `diecast-inventory-app` (`build.sh <clone> <firebase package> <out>`), served on another port and run with the same `run.js` (scenario `BAV5dc`).
- Evidence: `docs/audits/verification/v0.22.2/`.
