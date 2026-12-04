"""Turn the seed reader's *Read aloud* on (or off) in the emulator (5.100.0, ADR-293).

The frames `letters-listen`, `letter-read-listen` and
`letter-settings-read-aloud` need the switch on, and the canonical seed has it
off — the default, which every other letters frame shows. Writes only
`readAloud`, through an update mask, so the rest of `settings/newsletter`
(seed_letter_chips.py's state) is left as it is.

With it on, the newest letter tool/seed_letters.py writes is also given a
narration the player can PLAY: twelve seconds of silence at the letter's
cache path, stamped with the key the backend computes for that script, so
`fn_letter_audio` answers `cached: true` with it. The harness's TTS fake
returns one MP3 frame header, which no player loads — a frame of that would
photograph *This recording could not be loaded.* Narration is the paid plan's
(`audio_narration`), so the reader is put on `paid` too — on `free`,
`fn_letter_audio` answers its 403, correctly. `--off` removes all three (an
absent `plan` is `free`, as the canonical seed has it).

Run with the functions venv (the cache key is the backend's own):

    FIRESTORE_EMULATOR_HOST=localhost:8580 STORAGE_EMULATOR_HOST=http://localhost:9699 \\
      ../NoteLetter-Firebase-Functions/functions/venv/bin/python tool/seed_read_aloud.py [--off]
"""
import io
import json
import os
import sys
import urllib.request
import wave
from pathlib import Path

# As seed_letters.py: this directory holds `queue.py`.
_HERE = Path(__file__).resolve().parent
sys.path[:] = [p for p in sys.path if Path(p or ".").resolve() != _HERE]
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "NoteLetter-contracts" / "harness"))
import inline  # noqa: E402,F401 — emulator env + sys.path for the backend

import area_letter  # noqa: E402
from google.cloud import storage  # noqa: E402

HOST = os.environ.get("FIRESTORE_EMULATOR_HOST", "localhost:8080")
BASE = f"http://{HOST}/v1/projects/noteletter-7a111/databases/(default)/documents"
UID = "seed-user-1"
LETTER = f"{UID}_20260910T0700Z"   # seed_letters.py's letterheaded letter


def call(method, path, body=None):
    req = urllib.request.Request(
        f"{BASE}/{path}", method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"Authorization": "Bearer owner", "Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req).read() or b"{}")


def silence(seconds):
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(8000)
        w.writeframes(b"\0\0" * 8000 * seconds)
    return buf.getvalue()


on = "--off" not in sys.argv[1:]
call("PATCH", f"users/{UID}/settings/newsletter?updateMask.fieldPaths=readAloud",
     {"fields": {"readAloud": {"booleanValue": on}}})
# A field named in the mask and absent from the body is deleted.
call("PATCH", f"users/{UID}?updateMask.fieldPaths=plan",
     {"fields": {"plan": {"stringValue": "paid"}} if on else {}})

blob = storage.Client(project="noteletter-7a111").bucket(area_letter.BUCKET_NAME).blob(
    area_letter._letter_audio_path(LETTER))
if on:
    text = call("GET", f"newsletters/{LETTER}")["fields"]["narration_text"]["stringValue"]
    voice = area_letter._narration_voice(area_letter._narration_locale(text))
    blob.metadata = {"nl_narrates": area_letter._narration_key(text, voice), "nl_voice": voice}
    blob.upload_from_string(silence(12), content_type="audio/wav")
elif blob.exists():
    blob.delete()
print(f"tool: readAloud {'on, plan paid, with a playable narration of ' + LETTER if on else 'off, plan free'}")
