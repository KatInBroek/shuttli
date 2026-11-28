#!/usr/bin/env python3
"""Upload an Android App Bundle to a Google Play track.

Usage: play_upload.py BUNDLE.aab [--track internal] [--status draft|completed]

Reads the service-account JSON from GOOGLE_PLAY_SERVICE_ACCOUNT_JSON (never from a file in
the repository). Uses only the Python standard library and the openssl command, so CI needs
no extra packages and no third-party action sees the key.
"""
import argparse
import base64
import json
import os
import subprocess
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

PACKAGE = "org.katinbroek.shuttli"
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}"
UPLOAD = f"https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PACKAGE}"


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def access_token(account: dict) -> str:
    now = int(time.time())
    header = b64url(json.dumps({"alg": "RS256", "typ": "JWT"}).encode())
    claims = b64url(json.dumps({
        "iss": account["client_email"],
        "scope": "https://www.googleapis.com/auth/androidpublisher",
        "aud": account["token_uri"], "iat": now, "exp": now + 1800,
    }).encode())
    with tempfile.NamedTemporaryFile("w", delete=True) as key:
        os.chmod(key.name, 0o600)
        key.write(account["private_key"])
        key.flush()
        signature = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key.name],
                                   input=f"{header}.{claims}".encode(), capture_output=True, check=True).stdout
    body = urllib.parse.urlencode({"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
                                   "assertion": f"{header}.{claims}.{b64url(signature)}"}).encode()
    with urllib.request.urlopen(account["token_uri"], body) as response:
        return json.load(response)["access_token"]


def request(token: str, method: str, url: str, body=None, content_type="application/json"):
    data = json.dumps(body).encode() if isinstance(body, (dict, list)) else body
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"Authorization": f"Bearer {token}", "Content-Type": content_type})
    try:
        with urllib.request.urlopen(req, timeout=600) as response:
            raw = response.read()
            return json.loads(raw) if raw else None
    except urllib.error.HTTPError as error:
        message = json.loads(error.read() or b"{}").get("error", {}).get("message", "")
        raise SystemExit(f"{method} {url.split(PACKAGE)[-1]} failed: HTTP {error.code} {message}") from None


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("bundle")
    parser.add_argument("--track", default="internal")
    # Play accepts only draft releases until the app's first release has been rolled out
    # in Play Console; switch to "completed" afterwards.
    parser.add_argument("--status", default="draft", choices=["completed", "draft"])
    args = parser.parse_args()

    account = json.loads(os.environ["GOOGLE_PLAY_SERVICE_ACCOUNT_JSON"])
    token = access_token(account)
    edit = request(token, "POST", f"{API}/edits", {})["id"]
    try:
        with open(args.bundle, "rb") as bundle:
            uploaded = request(token, "POST", f"{UPLOAD}/edits/{edit}/bundles?uploadType=media",
                               bundle.read(), "application/octet-stream")
        version = str(uploaded["versionCode"])
        request(token, "PUT", f"{API}/edits/{edit}/tracks/{args.track}",
                {"track": args.track, "releases": [{"versionCodes": [version], "status": args.status}]})
        request(token, "POST", f"{API}/edits/{edit}:commit")
    except BaseException:
        request(token, "DELETE", f"{API}/edits/{edit}")
        raise
    print(f"Uploaded versionCode {version} to the {args.track} track ({args.status})")


if __name__ == "__main__":
    main()
