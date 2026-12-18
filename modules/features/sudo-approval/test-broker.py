"""Single-request localhost broker with a test-controlled simulated phone."""

import base64
import hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
from pathlib import Path

from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import ec, utils

ORDER = 0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551
phone = ec.derive_private_key(1, ec.SECP256R1())


def frame(value):
    raw = str(value).encode()
    return len(raw).to_bytes(4, "big") + raw


def answer(req, mode):
    key = ec.generate_private_key(ec.SECP256R1()) if mode == "wrong-key" else phone
    decision = "deny" if mode == "deny" else "approve"
    # What the phone signed. The other modes relay it as an approval of the
    # host's request, which the host must refuse.
    signed = dict(req)
    signed_decision = "deny" if mode == "swapped-decision" else decision
    if mode == "wrong-body":
        signed["body"] = "different command"
    if mode == "wrong-id":
        signed["id"] = "0" * 32
    if mode == "wrong-host":
        signed["host"] = "another-host"
    fields = ("id", "host", "agent", "title", "body", "expires_at")
    digest = hashlib.sha256(b"".join(frame(signed[k]) for k in fields)).digest()
    message = b"godkjenn/v1\0" + frame(signed["id"]) + frame(signed_decision) + digest
    r, s = utils.decode_dss_signature(key.sign(message, ec.ECDSA(hashes.SHA256())))
    raw = r.to_bytes(32, "big") + min(s, ORDER - s).to_bytes(32, "big")
    return json.dumps(dict(decision=decision, signature=base64.b64encode(raw).decode())).encode()


class Broker(BaseHTTPRequestHandler):
    def reply(self, status, data=b""):
        self.send_response(status)
        self.end_headers()
        self.wfile.write(data)

    def do_POST(self):
        if self.path != "/v1/requests" or self.headers.get("Authorization") != "Bearer test-token":
            return self.reply(403)
        req = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        self.server.pending = req
        Path("/run/request").write_text(req["body"])
        self.reply(201)

    def do_GET(self):
        req = self.server.pending
        if self.path != f"/v1/requests/{req['id']}/wait" or self.headers.get("Authorization") != "Bearer test-token":
            return self.reply(403)
        mode = Path("/run/answer").read_text().strip()
        if mode == "timeout":
            return self.reply(204)
        if mode == "broker-error":
            return self.reply(502)
        self.reply(200, answer(req, mode))


HTTPServer(("localhost", 8787), Broker).serve_forever()
