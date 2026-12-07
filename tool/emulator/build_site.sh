#!/bin/sh
# Test-only: builds the emulator harness (integration_test/emulator_main.dart)
# as a web page and puts the Firebase JS SDK next to it from the npm package
# (no CDN), so it runs offline against the local emulator.
# Usage: tool/emulator/build_site.sh <firebase npm package dir> <out dir>
set -e
PKG="$1"; OUT="$2"; V=13.3.0
flutter build web -t integration_test/emulator_main.dart -o "$OUT" --no-web-resources-cdn --no-tree-shake-icons >/dev/null
mkdir -p "$OUT/fb"
for f in app auth firestore-pipelines storage; do
  sed "s#https://www.gstatic.com/firebasejs/$V/firebase-app.js#./firebase-app.js#g" "$PKG/firebase-$f.js" > "$OUT/fb/firebase-$f.js"
done
python3 - "$OUT/index.html" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read()
pre = ('<script type="module">'
 'import * as core from "./fb/firebase-app.js";'
 'import * as fs from "./fb/firebase-firestore-pipelines.js";'
 'import * as auth from "./fb/firebase-auth.js";'
 'import * as st from "./fb/firebase-storage.js";'
 'window.firebase_core=core;window.firebase_firestore=fs;'
 'window.firebase_auth=auth;window.firebase_storage=st;'
 '</script>')
s=s.replace('<script src="flutter_bootstrap.js"', pre+'<script src="flutter_bootstrap.js"',1)
open(p,'w').write(s)
PY
grep -q 'window.firebase_core=core' "$OUT/index.html"
