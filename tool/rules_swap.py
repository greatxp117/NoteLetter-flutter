#!/usr/bin/env python3
"""The emulator's Firestore rules with ONE collection's read refused, and back.

    python3 tool/rules_swap.py deny tags     # the committed rules, tags unreadable
    python3 tool/rules_swap.py restore       # the committed rules, as they are

A frame of a refused read (INV-24, ADR-071) has to be the DATABASE's refusal,
not a stub — the web reference takes its `shelves-read-refused` frame the same
way (theme-shots.mjs `rulesDenyingRead`). Derived from the functions repo's
`firestore.rules` on every call, never a second hand-written ruleset: a copy
here would be rules nothing keeps current, and the frame would stop being a
picture of what the app runs against. tool/shots.sh calls this around a hold
when HOLD_DENY_READ is set, and restores on any exit.

Refuses a suite that is not ours (`emu_assert_ours` runs first in shots.sh)
by sending only to localhost on $EMULATOR_FIRESTORE_PORT.
"""
import json
import os
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
RULES = os.path.join(HERE, "..", "..", "NoteLetter-Firebase-Functions", "firestore.rules")
PROJECT = "noteletter-7a111"


def denying_read(src: str, collection: str) -> str:
    """web's rulesDenyingRead: the block's first `allow read:` up to its `;`."""
    at = src.find(f"match /{collection}/")
    if at == -1:
        sys.exit(f"rules_swap: no match block for /{collection} in firestore.rules")
    frm = src.find("allow read:", at)
    nxt = src.find("match /", at + 1)
    to = src.find(";", frm)
    if frm == -1 or to == -1 or (nxt != -1 and frm > nxt):
        sys.exit(f"rules_swap: no 'allow read:' inside /{collection}'s block")
    return src[:frm] + "allow read: if false" + src[to:]


def put(content: str) -> None:
    port = os.environ.get("EMULATOR_FIRESTORE_PORT", "8080")
    url = (f"http://localhost:{port}/emulator/v1/projects/{PROJECT}:securityRules")
    body = json.dumps({"rules": {"files": [{"name": "firestore.rules",
                                            "content": content}]}}).encode()
    req = urllib.request.Request(url, data=body, method="PUT",
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        if r.status != 200:
            sys.exit(f"rules_swap: the emulator answered {r.status}")


def main() -> None:
    src = open(RULES, encoding="utf-8").read()
    if len(sys.argv) == 3 and sys.argv[1] == "deny":
        put(denying_read(src, sys.argv[2]))
        print(f"rules_swap: /{sys.argv[2]} read refused on :"
              f"{os.environ.get('EMULATOR_FIRESTORE_PORT', '8080')}")
    elif len(sys.argv) == 2 and sys.argv[1] == "restore":
        put(src)
        print("rules_swap: the committed rules restored")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
