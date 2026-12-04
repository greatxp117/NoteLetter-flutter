#!/usr/bin/env bash
# The iOS Share extension's request bodies, proved on the Mac with a plain
# swiftc build — no simulator, no Xcode project, no Pods (F-197).
#
# Compiles UploadViewModel.swift with the extension's own Foundation-only
# helpers (ShelfPick, PlaylistAnswer, ResumableUpload, UploadClient, and since
# F-212 CaptureWrite and URLContentType) and a stand-in for APIClient (the real
# one needs FirebaseAuth): the stand-in records each body and refuses, so
# nothing reaches the network. main.swift asserts what fn_create_upload_session
# and fn_create_multi_image_session are sent, and that a link is a capture
# commit first, with fn_ingest_url only for a playlist, no readable uid or a
# rules 403 (5.99.0/5.99.1). Exit 0 = PASS. Run by the workspace pre-commit
# hook whenever a commit touches ios/Share/ or this check (F-212 broke it and
# nothing ran it for the next commit to see).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
share="$here/../ios/Share"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
xcrun swiftc -swift-version 5 -o "$out/check" \
  "$share/UploadViewModel.swift" "$share/ShelfPick.swift" \
  "$share/PlaylistAnswer.swift" "$share/ResumableUpload.swift" \
  "$share/UploadClient.swift" "$share/CaptureWrite.swift" "$share/URLContentType.swift" \
  "$here/share_body_check/stubs.swift" "$here/share_body_check/main.swift"
"$out/check"
