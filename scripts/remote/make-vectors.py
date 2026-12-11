#!/usr/bin/env python3
"""Independent (non-Swift) generator for Aide remote protocol test vectors.
Swift (AideCore) and Kotlin (android) tests must both reproduce these values."""
import base64, json, sys
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

def hkdf(secret, info):
    return HKDF(algorithm=hashes.SHA256(), length=32, salt=b"aide-remote-v1", info=info.encode()).derive(secret)

secret = bytes(range(32))
d = {k: hkdf(secret, k) for k in ("room", "mac", "phone", "key")}
key = d["key"]
nonce = bytes(range(12))
plain = '{"id":"a1","spoken":true,"t":"ask","text":"안녕"}'
role, seq = 1, 7  # phone, seq 7
head = bytes([role]) + seq.to_bytes(8, "big")
frame = head + nonce + AESGCM(key).encrypt(nonce, plain.encode(), head)
out = {
    "secretB64": base64.b64encode(secret).decode(),
    "roomId": d["room"][:16].hex(), "macToken": d["mac"][:16].hex(), "phoneToken": d["phone"][:16].hex(),
    "keyHex": key.hex(),
    "frame": {"role": "phone", "seq": seq, "nonceHex": nonce.hex(), "plainUtf8": plain,
              "frameB64": base64.b64encode(frame).decode()},
    "messages": [
        {"json": plain, "kind": "ask"},
        {"json": '{"chunks":3,"id":"f1","sha256":"ab","t":"fileEnd"}', "kind": "fileEnd"},
        {"json": '{"data":"AAEC","id":"f1","index":0,"t":"fileChunk"}', "kind": "fileChunk"},
        {"json": '{"messages":[{"date":1796980000000,"id":"m1","role":"user","text":"hi"}],"t":"history"}', "kind": "history"},
    ],
}
json.dump(out, sys.stdout, ensure_ascii=False, indent=2)
