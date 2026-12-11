#!/usr/bin/env python3
"""Offline test of upload_open_cloud.py against a local mock of the Open Cloud Assets API.
Verifies: multipart body shape (request JSON + fileContent), x-api-key header, operation polling,
AssetIds.luau output. Does NOT prove the real API accepts the request - run one real upload to confirm."""
import json
import os
import subprocess
import sys
import tempfile
import threading
from email import message_from_bytes
from http.server import BaseHTTPRequestHandler, HTTPServer

SEEN = {}


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def _json(self, code, obj):
        b = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def do_POST(self):
        n = int(self.headers.get("Content-Length", 0))
        body = self.rfile.read(n)
        SEEN["key"] = self.headers.get("x-api-key")
        ctype = self.headers.get("Content-Type", "")
        msg = message_from_bytes(b"Content-Type: " + ctype.encode() + b"\r\n\r\n" + body)
        parts = {p.get_param("name", header="content-disposition"): p for p in msg.get_payload()}
        SEEN["request"] = json.loads(parts["request"].get_payload(decode=True))
        SEEN.setdefault("files", []).append(parts["fileContent"].get_payload(decode=True))
        SEEN["file_ctype"] = parts["fileContent"].get_content_type()
        self._json(200, {"path": "operations/op1", "done": False})

    def do_GET(self):
        SEEN["polled"] = self.path
        self._json(200, {"done": True, "response": {"assetId": "987654321"}})


def main():
    srv = HTTPServer(("127.0.0.1", 0), H)
    port = srv.server_address[1]
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    here = os.path.dirname(os.path.abspath(__file__))
    script = os.path.join(here, "..", "tools", "upload_open_cloud.py")
    with tempfile.TemporaryDirectory() as d:
        payload = b"FBX-BINARY-\x00\x01\x02-END"
        with open(os.path.join(d, "Sword.fbx"), "wb") as fh:
            fh.write(payload)
        with open(os.path.join(d, "manifest.json"), "w") as fh:
            json.dump({"files": [{"name": "Sword", "file": "Sword.fbx"}]}, fh)
        lua = os.path.join(d, "AssetIds.luau")
        env = dict(os.environ, ROBLOX_API_KEY="k-test", ROBLOX_USER_ID="42",
                   ROBLOX_API_BASE=f"http://127.0.0.1:{port}")
        env.pop("ROBLOX_GROUP_ID", None)
        r = subprocess.run([sys.executable, script, "--manifest", os.path.join(d, "manifest.json"),
                            "--dir", d, "--lua-out", lua, "--prefix", "Prop_"],
                           env=env, capture_output=True, text=True)
        print(r.stdout, r.stderr)
        assert r.returncode == 0, "uploader exited non-zero"
        assert SEEN["key"] == "k-test"
        req = SEEN["request"]
        assert req["assetType"] == "Model" and req["displayName"] == "Prop_Sword", req
        assert req["creationContext"] == {"creator": {"userId": "42"}}, req
        assert SEEN["files"][0] == payload, "file bytes corrupted in multipart"
        assert SEEN["file_ctype"] == "model/fbx"
        assert SEEN["polled"].endswith("/assets/v1/operations/op1"), SEEN["polled"]
        out = open(lua).read()
        assert 'Prop_Sword = "rbxassetid://987654321",' in out and out.startswith("--!strict"), out
        # dry run needs no credentials
        env2 = {k: v for k, v in env.items() if not k.startswith("ROBLOX_")}
        r2 = subprocess.run([sys.executable, script, "--manifest", os.path.join(d, "manifest.json"),
                             "--dir", d, "--dry-run"], env=env2, capture_output=True, text=True)
        assert r2.returncode == 0 and "would upload" in r2.stdout, r2.stdout + r2.stderr
    srv.shutdown()
    print("upload mock test: OK")


if __name__ == "__main__":
    main()
