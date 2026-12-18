"""Sources on more than one shelf (kit §32, UI-only at 5.118.0; F-245), for
the `sources-shelves` pair.

Files what web's own shot files (`theme-shots.mjs` `sources-shelves`): Pasta
Fundamentals on Recipes, Baking and Stories, and the Quarterly Tax Summary on
Finance and Recipes — so the catalog's shelves cell carries three tags on one
row and two on another, the home shelf first.

`--remove` puts back the seed's own filing (Pasta on Recipes, the summary on
Finance). Run it after the shot: every later frame reads the seed's.

    FIRESTORE_EMULATOR_HOST=localhost:8580 python3 tool/seed_shelves_many.py [--remove]

Writes with `Bearer owner`, which bypasses rules — a client files a source
only through fn_update_document.
"""
import json, os, sys, urllib.request

HOST = os.environ.get("FIRESTORE_EMULATOR_HOST", "localhost:8580")
BASE = f"http://{HOST}/v1/projects/noteletter-7a111/databases/(default)/documents"

FILED = {
    "seed-doc-article-complete": ["seed-tag-recipes", "seed-tag-baking", "seed-tag-stories"],
    "seed-doc-pdf-complete": ["seed-tag-finance", "seed-tag-recipes"],
}
SEED = {
    "seed-doc-article-complete": ["seed-tag-recipes"],
    "seed-doc-pdf-complete": ["seed-tag-finance"],
}


def patch(doc, tags):
    body = {"fields": {"tag_ids": {"arrayValue": {"values": [{"stringValue": t} for t in tags]}}}}
    req = urllib.request.Request(
        f"{BASE}/documents/{doc}?updateMask.fieldPaths=tag_ids", method="PATCH",
        data=json.dumps(body).encode(),
        headers={"Authorization": "Bearer owner", "Content-Type": "application/json"})
    with urllib.request.urlopen(req) as r:
        r.read()


which = SEED if "--remove" in sys.argv else FILED
for doc, tags in which.items():
    patch(doc, tags)
print(("put back" if which is SEED else "filed") + ": " +
      "; ".join(f"{d} → {', '.join(t)}" for d, t in which.items()))
