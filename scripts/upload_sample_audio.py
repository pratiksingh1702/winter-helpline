"""Create public tickets and upload sample audio clips A1-A8 via presigned URLs."""

import argparse
import json
import time
import urllib.request
from pathlib import Path

AUDIO_DIR = Path(__file__).resolve().parents[1] / "backend" / "tests" / "samples" / "audio"


def _post_json(url: str, payload: dict) -> dict:
    req = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        method="POST",
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.loads(r.read().decode("utf-8"))


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--api-url", required=True)
    parser.add_argument("--ids", nargs="*", help="Optional subset like A1 A4 A5")
    args = parser.parse_args()
    base = args.api_url.rstrip("/")

    manifest = json.loads((AUDIO_DIR / "manifest.json").read_text(encoding="utf-8"))
    for entry in manifest:
        if args.ids and entry["id"] not in args.ids:
            continue
        created = _post_json(f"{base}/v1/public/tickets", {"language": entry["language"][:2]})
        tid = created["ticket_id"]
        tok = created["tracking_token"]
        presign = _post_json(
            f"{base}/v1/public/tickets/{tid}/audio-url",
            {"tracking_token": tok, "content_type": "audio/mpeg"},
        )
        audio_bytes = (AUDIO_DIR / entry["file"]).read_bytes()
        put_req = urllib.request.Request(
            presign["upload_url"],
            data=audio_bytes,
            method="PUT",
            headers={"Content-Type": "audio/mpeg"},
        )
        with urllib.request.urlopen(put_req, timeout=30) as r:
            assert r.status in (200, 204)
        print(f"{entry['id']} -> ticket_id={tid} uploaded")
        time.sleep(0.5)


if __name__ == "__main__":
    main()
