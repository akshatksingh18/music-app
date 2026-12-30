"""Signs the Android app (APK Signature Scheme v2) without Java, and makes or opens what goes with it.

  sign-apk.py key KEY.pem CERT.pem             a new key and its certificate (once; losing it means reinstalling)
  sign-apk.py sign KEY.pem CERT.pem IN OUT     signs a zip-aligned, unsigned APK

Needs the `cryptography` package. The real key stays in the ignored `local/android/`; CI signs only
its test copy, with a throwaway key.
"""
import datetime
import hashlib
import struct
import sys
from pathlib import Path

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa

RSA_SHA256 = 0x0103
V2_BLOCK = 0x7109871A
CHUNK = 1 << 20


def sized(data):
    return struct.pack("<I", len(data)) + data


def new_key(key_path, cert_path):
    if key_path.exists():
        sys.exit(f"{key_path} is already there; a new key could not update the installed app")
    key = rsa.generate_private_key(public_exponent=65537, key_size=3072)
    name = x509.Name([x509.NameAttribute(x509.NameOID.COMMON_NAME, "Encore")])
    start = datetime.datetime(2026, 1, 1, tzinfo=datetime.timezone.utc)
    cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(key.public_key())
            .serial_number(x509.random_serial_number()).not_valid_before(start)
            .not_valid_after(start + datetime.timedelta(days=365 * 30)).sign(key, hashes.SHA256()))
    key_path.parent.mkdir(parents=True, exist_ok=True)
    key_path.write_bytes(key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
    cert_path.write_bytes(cert.public_bytes(serialization.Encoding.PEM))


def digest(parts):
    chunks = []
    for part in parts:
        for start in range(0, len(part), CHUNK):
            chunk = part[start:start + CHUNK]
            chunks.append(hashlib.sha256(b"\xa5" + struct.pack("<I", len(chunk)) + chunk).digest())
    return hashlib.sha256(b"\x5a" + struct.pack("<I", len(chunks)) + b"".join(chunks)).digest()


def sign(key_path, cert_path, source, target):
    key = serialization.load_pem_private_key(key_path.read_bytes(), None)
    cert = x509.load_pem_x509_certificate(cert_path.read_bytes())
    apk = source.read_bytes()
    end = apk.rfind(b"PK\x05\x06")
    directory = struct.unpack_from("<I", apk, end + 16)[0]
    if end < 0 or directory > end or apk[directory - 16:directory] == b"APK Sig Block 42":
        sys.exit("Not an unsigned APK")
    entries, listing, tail = apk[:directory], apk[directory:end], apk[end:]
    digests = sized(struct.pack("<I", RSA_SHA256) + sized(digest([entries, listing, tail])))
    signed = sized(digests) + sized(sized(cert.public_bytes(serialization.Encoding.DER))) + sized(b"")
    signature = key.sign(signed, padding.PKCS1v15(), hashes.SHA256())
    public = key.public_key().public_bytes(serialization.Encoding.DER, serialization.PublicFormat.SubjectPublicKeyInfo)
    signer = sized(signed) + sized(sized(struct.pack("<I", RSA_SHA256) + sized(signature))) + sized(public)
    value = sized(sized(signer))
    pair = struct.pack("<QI", len(value) + 4, V2_BLOCK) + value
    size = struct.pack("<Q", len(pair) + 24)
    block = size + pair + size + b"APK Sig Block 42"
    tail = tail[:16] + struct.pack("<I", directory + len(block)) + tail[20:]
    target.write_bytes(entries + block + listing + tail)
    print(f"Signed {target} ({target.stat().st_size / 1e6:.1f} MB)")


if __name__ == "__main__":
    command, *paths = sys.argv[1:] or [""]
    paths = [Path(path) for path in paths]
    if command == "key" and len(paths) == 2:
        new_key(*paths)
    elif command == "sign" and len(paths) == 4:
        sign(*paths)
    else:
        sys.exit(__doc__)
