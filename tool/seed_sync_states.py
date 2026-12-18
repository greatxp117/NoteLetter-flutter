"""The sync mark's three states (kit §53, 5.118.0, ADR-311), for the
`sources-sync` and `sources-sync-grid` pairs.

Writes what web's own shot writes (`theme-shots.mjs` `seedSyncStates`): a
Dropbox integration with no folder kept in sync, a OneDrive integration that
keeps `od-shot-root` in sync but needs reconnecting, and one document from
each — so with the seed's Drive PDF (stamped `gd-root-docs`, kept in sync) the
catalog draws all three: the quiet cloud, the ochre turn, the sage turn.

`--remove` deletes them again. Run it after the shot: a leftover would sit in
every Library frame, and a OneDrive needing reconnection draws its banner.

    FIRESTORE_EMULATOR_HOST=localhost:8580 python3 tool/seed_sync_states.py [--remove]

Writes with `Bearer owner`, which bypasses rules — a client cannot write
/documents (INV-04) or any integration (ADR-123).
"""
import json, os, sys, urllib.request
from datetime import datetime, timedelta, timezone

HOST = os.environ.get("FIRESTORE_EMULATOR_HOST", "localhost:8580")
BASE = f"http://{HOST}/v1/projects/noteletter-7a111/databases/(default)/documents"
UID = "seed-user-1"

DOCS = {
    "web-shot-sync-dropbox": {"provider": "dropbox", "title": "Field notes on sourdough", "type": "docx", "ago": 1},
    "web-shot-sync-onedrive": {"provider": "onedrive", "title": "Board minutes, autumn", "type": "pdf", "ago": 2,
                               "folder": "od-shot-root"},
}


def call(url, method, body=None):
    req = urllib.request.Request(
        url, method=method,
        data=None if body is None else json.dumps(body).encode(),
        headers={"Authorization": "Bearer owner", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        if method == "DELETE" and e.code == 404:
            return {}
        raise


def put(path, fields):
    call(f"{BASE}/{path}", "PATCH", {"fields": fields})


def s(v):
    return {"stringValue": v}


def arr(*vals):
    return {"arrayValue": {"values": [s(v) for v in vals]}} if vals else {"arrayValue": {}}


def ts(d):
    return {"timestampValue": d.strftime("%Y-%m-%dT%H:%M:%SZ")}


def remove():
    for doc in DOCS:
        call(f"{BASE}/documents/{doc}", "DELETE")
    for provider in ("dropbox", "onedrive"):
        call(f"{BASE}/users/{UID}/integrations/{provider}", "DELETE")


remove()  # a run that died mid-shot left them behind
if "--remove" in sys.argv:
    print("removed the sync states")
    sys.exit(0)

now = datetime.now(timezone.utc)
cfg = lambda folders: {"mapValue": {"fields": {
    "folder_ids": arr(*folders), "include_types": arr("pdf", "docx"), "exclude_patterns": arr()}}}
put(f"users/{UID}/integrations/dropbox", {
    "provider": s("dropbox"), "provider_email": s("reader@noteletter.test"), "status": s("connected"),
    "token_valid": {"booleanValue": True}, "access_token": s("shot"),
    "auto_sync_enabled": {"booleanValue": False}, "sync_frequency": s("daily"),
    "sync_preferred_hour": {"integerValue": "3"}, "connected_at": ts(now), "sync_config": cfg([]),
})
put(f"users/{UID}/integrations/onedrive", {
    "provider": s("onedrive"), "provider_email": s("reader@noteletter.test"), "status": s("reconnect_required"),
    "token_valid": {"booleanValue": False},
    "status_reason": s("OneDrive no longer accepts NoteLetter\u2019s sign-in."), "access_token": s("shot"),
    "auto_sync_enabled": {"booleanValue": True}, "sync_frequency": s("daily"),
    "sync_preferred_hour": {"integerValue": "3"}, "connected_at": ts(now), "sync_config": cfg(["od-shot-root"]),
})
for doc, d in DOCS.items():
    si = {"provider": s(d["provider"]), "job_id": s(f"{doc}-job")}
    if d.get("folder"):
        si["sync_folder_id"] = s(d["folder"])
    put(f"documents/{doc}", {
        "user_id": s(UID), "title": s(d["title"]), "type": s(d["type"]), "status": s("complete"),
        "chunk_count": {"integerValue": "6"}, "word_count": {"integerValue": "1400"},
        "view_count": {"integerValue": "1"}, "tag_ids": arr(), "source_priority": {"doubleValue": 0.5},
        "created_at": ts(now - timedelta(minutes=d["ago"])), "processed_at": ts(now),
        "source_integration": {"mapValue": {"fields": si}},
    })
print("seeded the sync states: dropbox (from), onedrive (paused), with one document each")
