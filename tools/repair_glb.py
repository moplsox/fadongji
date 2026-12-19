"""Minimal reader/writer for the embedded, single-buffer GLBs used by the repair tools."""
import json
import struct


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read_glb(path):
    with path.open("rb") as src:
        magic, version, size, length, kind = struct.unpack("<4sIII4s", src.read(20))
        require((magic, version, size, kind) == (b"glTF", 2, path.stat().st_size, b"JSON"),
                "Expected a binary glTF 2.0 file")
        doc = json.loads(src.read(length))
        length, kind = struct.unpack("<I4s", src.read(8))
        data = src.read()
        require(kind == b"BIN\0" and len(data) == length and len(doc["buffers"]) == 1,
                "Expected one embedded binary buffer")
    return doc, data


def write_glb(path, doc, data):
    header = json.dumps(doc, ensure_ascii=False, separators=(",", ":"), allow_nan=False).encode()
    header += b" " * (-len(header) % 4)
    with path.open("xb") as dst:
        dst.write(struct.pack("<4sIII4s", b"glTF", 2, 28+len(header)+len(data), len(header), b"JSON"))
        dst.write(header)
        dst.write(struct.pack("<I4s", len(data), b"BIN\0"))
        dst.write(data)
