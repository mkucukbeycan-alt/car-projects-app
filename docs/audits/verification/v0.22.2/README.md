# Integration verification evidence — v0.22.2 (Dev only)

Run 2026-12-07 by Claude, branch `v0222`. Emulators: firebase-tools 15.38.1 (Firestore, Auth, **Storage**), project `demo-garage` (emulator only). Two independent clients (two Firebase apps, two SDK instances, two caches). Diecast app: `mkucukbeycan-alt/diecast-inventory-app` at `d23a76f`, read-only clone, its own `Store` and `importZip`.

Raw output: [emulator-run.jsonl](emulator-run.jsonl) (car app, 21 scenarios) and [diecast-run.jsonl](diecast-run.jsonl) (diecast app, 1 scenario). Change report: [../../2026-12-07-v0.22.2-corrective-change-report.md](../../2026-12-07-v0.22.2-corrective-change-report.md).

| Scenario | Covers | v0.22.1 | v0.22.2 |
|---|---|---|---|
| T0 | harness sanity | pass | pass |
| BD03 | photo edit keeps leaveOut | pass | pass |
| BAV4 | link made after the server check of a re-import delete (IV-01) | **defect** | pass: kept, "used by" |
| BBV2, BBV2x5 | same new row on two devices (IV-02), 1 and 5×4 races | **defect** (16 of 24 doubled) | pass: one record each |
| BBV1, BBV5, BBV5car | import isolation, late settlement | pass | pass |
| BAV3del | car deletion stops after batch 1 (IV-03) | **defect** (mis-reported, no log) | pass: logged, partial, rerun completes |
| BAV3off, BBV4off, BAV3upd | offline delete, offline import, interrupted update | pass | pass |
| BAV1combine | combine undo across devices | pass | pass |
| BAV1maint | offline maintenance undo (IV-04) | **defect** | pass: refused offline, record kept |
| BAV2 | offline document-copy undo (IV-05) | **defect** | pass: refused offline, nothing changed; online keeps d1/d2/d4, removes d3 |
| BAV5 | car-app session leaves diecast data untouched | pass | pass |
| V22live | B links while A's deletion holds the mark | — | pass: refused, A deletes |
| V22expire | marks expire in a slow run; B links; Finish twice | — | pass: kept, superseded, second Finish refused |
| V22cancel | B cancels A's interrupted run | — | pass |
| V22chunk | copy stopped after chunk 1 of 2 (`onCopyChunk`), then undone | — (gap) | pass: `ok [0] failed [1]`, undo removes the 200 |
| BAV5st | car delete on the **Storage emulator** with the real `FirebaseFileStore` | — | pass: only the car's own photo removed |
| BAV5dc | **diecast app's own code** on a user with car-app data | — | pass: no car-app document or file changed; `meta/kur` replaced (RSK-KUR-01, expected) |

The console line `Failed to load resource: 400` appears once per run at sign-up of the first emulator user. It was present in v0.22.1 too and does not affect any scenario.

## Reproduce

See [tool/emulator/README.md](../../../../tool/emulator/README.md). Diecast harness:

```sh
git clone https://github.com/mkucukbeycan-alt/diecast-inventory-app /tmp/diecast
sh tool/emulator/diecast/build.sh /tmp/diecast /tmp/emu/package /tmp/emu/site-dc
(cd /tmp/emu/site-dc && python3 -m http.server 8091 --bind 127.0.0.1 &)
node tool/emulator/run.js http://127.0.0.1:8091/
```
