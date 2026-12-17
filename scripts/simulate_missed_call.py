"""Simulate a missed call to the deployed /v1/intake/missed-call endpoint."""

import argparse
import json
import sys
import urllib.request
from datetime import datetime, timezone


def main() -> int:
    parser = argparse.ArgumentParser(description="Simulate a missed call")
    parser.add_argument("--api-url", required=True, help="Base HTTP API URL (e.g. https://xxx.execute-api.ap-south-1.amazonaws.com)")
    parser.add_argument("--api-key", required=True, help="Phone bridge x-api-key")
    parser.add_argument("--phone", default="+919876543210", help="Caller phone number")
    parser.add_argument("--device-id", default="sim-android-01", help="Phone bridge device ID")
    args = parser.parse_args()

    url = args.api_url.rstrip("/") + "/v1/intake/missed-call"
    payload = json.dumps(
        {
            "caller_number": args.phone,
            "occurred_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "device_id": args.device_id,
        }
    ).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=payload,
        method="POST",
        headers={"Content-Type": "application/json", "x-api-key": args.api_key},
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        body = resp.read().decode("utf-8")
        print(f"HTTP {resp.status}: {body}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
