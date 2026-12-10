"""Put web's `sources-copy-row` state into the emulator, and take it away again
(F-155, 5.50.0/5.51.0, ADR-202).

Web theme-shots' `withPictureCopy` writes two pictures for the seed reader and
frames Sources' Being catalogued with the copy on top: the ORIGINAL (complete,
uploaded from the phone on Oct 12) and the COPY (skipped
`already_in_library`, `duplicate_of` the original, uploaded from a computer on
Nov 2). This writes the same two documents and the original's passage, word
for word and with web's dates, so the Flutter hold frames the same state.

The picture bytes are not written: the row draws none, and Compare (which
reads them) is not this frame.

    FIRESTORE_EMULATOR_HOST=localhost:8080 python3 tool/seed_picture_copy.py [--remove]

Writes through the emulator REST with `Bearer owner`, which bypasses rules.
"""
import json, os, sys, urllib.error, urllib.request

HOST = os.environ.get("FIRESTORE_EMULATOR_HOST", "localhost:8080")
ROOT = f"http://{HOST}/v1/projects/noteletter-7a111/databases/(default)/documents"
AUTH = {"Authorization": "Bearer owner", "Content-Type": "application/json"}
UID = "seed-user-1"

ORIGINAL = "web-shot-picture-original"
COPY = "web-shot-picture-copy"
TITLE = "Gran’s lemon cake card"
TEXT = ("Lemon drizzle cake. 225 g soft butter, 225 g caster sugar, four eggs, 275 g self-raising flour "
        "and the zest of two lemons. Bake at 180 for 45 minutes, and pour the syrup over while it is warm.")
CHUNK = f"{ORIGINAL}-chunk-0"
# id · title · upload_origin · created · processed · pixel size (web's COPY_PICTURES)
PICTURES = [
    (ORIGINAL, TITLE, "phone", "2026-10-12T14:03:00Z", "2026-10-12T14:04:00Z", (1200, 900)),
    (COPY, "IMG_4127.png", "computer", "2026-11-02T08:41:00Z", "2026-11-02T08:42:00Z", (600, 450)),
]


def call(url, method, body=None):
    req = urllib.request.Request(url, method=method, headers=AUTH,
                                 data=None if body is None else json.dumps(body).encode())
    try:
        return json.loads(urllib.request.urlopen(req).read() or b"{}")
    except urllib.error.HTTPError as e:
        if method == "DELETE" and e.code == 404:
            return {}
        raise


S = lambda v: {"stringValue": v}                    # noqa: E731
I = lambda v: {"integerValue": str(v)}              # noqa: E731
D = lambda v: {"doubleValue": v}                    # noqa: E731
T = lambda v: {"timestampValue": v}                 # noqa: E731
N = {"nullValue": None}
A = lambda vs: {"arrayValue": {"values": vs}}       # noqa: E731
M = lambda f: {"mapValue": {"fields": f}}           # noqa: E731


def remove():
    call(f"{ROOT}/chunks/{CHUNK}", "DELETE")
    for pid, *_ in PICTURES:
        call(f"{ROOT}/documents/{pid}", "DELETE")


remove()          # a run that died mid-shot left them behind
if "--remove" in sys.argv:
    print(f"removed {ORIGINAL}, {COPY} and {CHUNK}")
    sys.exit(0)

for pid, title, origin, made, processed, (w, h) in PICTURES:
    path = f"raw/{UID}/image/{pid}_IMG_4127.png"
    fields = {
        "user_id": S(UID), "title": S(title), "type": S("image"), "mime_type": S("image/png"),
        "gcs_path": S(path), "gcs_paths": A([]), "source_url": N, "upload_origin": S(origin),
        "picture": M({"v": I(1), "width": I(w), "height": I(h)}),
        "created_at": T(made), "processed_at": T(processed),
        "tag_ids": A([]), "source_priority": D(0.5), "retry_count": I(0), "view_count": I(0),
        "summary": N,
    }
    if pid == ORIGINAL:
        fields.update({"status": S("complete"), "chunk_count": I(1),
                       "word_count": I(len(TEXT.split())), "error_message": N})
    else:
        fields.update({"status": S("skipped"), "skip_reason": S("already_in_library"),
                       "duplicate_of": S(ORIGINAL), "chunk_count": N, "word_count": N,
                       "error_message": S(f"This picture is already in your library as “{TITLE}”, "
                                          "so it was not read again.")})
    call(f"{ROOT}/documents/{pid}", "PATCH", {"fields": fields})

call(f"{ROOT}/chunks/{CHUNK}", "PATCH", {"fields": {
    "user_id": S(UID), "document_id": S(ORIGINAL), "chunk_index": I(0), "text": S(TEXT),
    "html": S(f"<p>{TEXT}</p>"), "source_type": S("image"),
}})
print(f"wrote {ORIGINAL} (complete, from the phone, Oct 12), {COPY} (already in your library) and {CHUNK}")
