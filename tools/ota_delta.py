"""Bounded, versioned binary PCK delta codec for the private OTA channel.

A patch reconstructs the exact target PCK from one exact base PCK. It is
not a Godot resource overlay or a dependency on the PCK internal format.
Publication and Android selection are separate integration steps.
"""
import argparse
import hashlib
import random
import struct
from pathlib import Path

MAGIC = b"SEDELTA1"
HEADER = struct.Struct("<8s32s32sII")
OP = struct.Struct("<BI")
OFFSET = struct.Struct("<I")
LIMIT = 256 * 1024 * 1024
MIN_CHUNK = 16 * 1024
MAX_CHUNK = 256 * 1024
MAX_OPS = 32768
ANCHOR = b"\x8f\x29"
COPY = 0
LITERAL = 1


def digest(data):
    return hashlib.sha256(data).digest()


def bounded(data):
    if not 0 < len(data) <= LIMIT:
        raise ValueError("pack size outside OTA limit")


def chunks(data):
    """Content anchors recover alignment after insertions or deletions."""
    start = 0
    while start < len(data):
        end = min(len(data), start + MAX_CHUNK)
        anchor = data.find(ANCHOR, min(end, start + MIN_CHUNK), end)
        if anchor >= 0:
            end = anchor + len(ANCHOR)
        yield start, end
        start = end


def make_delta(base, target):
    bounded(base)
    bounded(target)
    index = {}
    for start, end in chunks(base):
        index.setdefault((end - start, digest(base[start:end])), start)
    ops = []
    for start, end in chunks(target):
        length = end - start
        key = (length, digest(target[start:end]))
        offset = index.get(key)
        if offset is not None and base[offset:offset + length] == target[start:end]:
            if ops and ops[-1][0] == COPY and ops[-1][1] + ops[-1][2] == offset:
                kind, prior, size = ops[-1]
                ops[-1] = (kind, prior, size + length)
            else:
                ops.append((COPY, offset, length))
        elif ops and ops[-1][0] == LITERAL:
            kind, prior, size = ops[-1]
            ops[-1] = (kind, prior, size + length)
        else:
            ops.append((LITERAL, start, length))
    if not 0 < len(ops) <= MAX_OPS:
        raise ValueError("operation count outside limit")
    output = bytearray(HEADER.pack(MAGIC, digest(base), digest(target), len(target), len(ops)))
    for kind, offset, length in ops:
        output.extend(OP.pack(kind, length))
        if kind == COPY:
            output.extend(OFFSET.pack(offset))
        else:
            output.extend(target[offset:offset + length])
    # Do not publish a patch larger than the full-pack transport limit.
    if len(output) > LIMIT:
        raise ValueError("delta exceeds transport limit; use full pack")
    return bytes(output)


def apply_delta(base, patch):
    bounded(base)
    bounded(patch)
    if len(patch) < HEADER.size:
        raise ValueError("truncated header")
    magic, base_hash, target_hash, size, count = HEADER.unpack_from(patch)
    if magic != MAGIC or digest(base) != base_hash:
        raise ValueError("wrong format or base pack")
    if not 0 < size <= LIMIT or not 0 < count <= MAX_OPS:
        raise ValueError("invalid target size or operation count")
    cursor = HEADER.size
    output = bytearray()
    for _ in range(count):
        if cursor + OP.size > len(patch):
            raise ValueError("truncated operation")
        kind, length = OP.unpack_from(patch, cursor)
        cursor += OP.size
        if length == 0 or length > size - len(output):
            raise ValueError("invalid operation size")
        if kind == COPY:
            if cursor + OFFSET.size > len(patch):
                raise ValueError("truncated base offset")
            offset, = OFFSET.unpack_from(patch, cursor)
            cursor += OFFSET.size
            if offset > len(base) or length > len(base) - offset:
                raise ValueError("base copy outside file")
            output.extend(base[offset:offset + length])
        elif kind == LITERAL:
            if length > len(patch) - cursor:
                raise ValueError("truncated literal")
            output.extend(patch[cursor:cursor + length])
            cursor += length
        else:
            raise ValueError("unknown operation")
    if cursor != len(patch) or len(output) != size or digest(output) != target_hash:
        raise ValueError("target size, digest or trailing bytes mismatch")
    return bytes(output)


def read_bounded(path):
    if not 0 < path.stat().st_size <= LIMIT:
        raise ValueError("input outside size limit")
    return path.read_bytes()


def self_test():
    rng = random.Random(1701)
    base = rng.randbytes(4 * 1024 * 1024)
    target = base[:500000] + b"new-script" * 40 + base[500200:2500000] + base[2500123:]
    patch = make_delta(base, target)
    assert apply_delta(base, patch) == target
    assert len(patch) < len(target) * 0.30, "shifted data should reuse chunks"
    assert apply_delta(base, make_delta(base, base)) == base
    assert apply_delta(b"old", make_delta(b"old", b"new")) == b"new"
    assert apply_delta(base, make_delta(base, base[:1024])) == base[:1024]
    def reject(b, p):
        try:
            apply_delta(b, p)
        except ValueError:
            return
        raise AssertionError("invalid patch accepted")
    reject(b"wrong", patch)
    reject(base, patch[:-1])
    reject(base, patch + b"x")
    altered = bytearray(patch)
    altered[40] ^= 1
    reject(base, altered)
    altered = bytearray(patch)
    struct.pack_into("<I", altered, 72, LIMIT + 1)
    reject(base, altered)
    altered = bytearray(patch)
    altered[HEADER.size] = 7
    reject(base, altered)
    copy_only = bytearray(make_delta(base, base))
    struct.pack_into("<I", copy_only, HEADER.size + OP.size, len(base))
    reject(base, copy_only)
    literal = bytearray(make_delta(b"old", b"new"))
    literal[-1] ^= 1
    reject(b"old", literal)
    print(f"Delta self-test passed: synthetic shifted pack {len(target)} bytes, patch {len(patch)} bytes")
    return base, target, patch


def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="command", required=True)
    test = sub.add_parser("test")
    test.add_argument("--fixture-dir", type=Path)
    for name in ("make", "apply"):
        cmd = sub.add_parser(name)
        cmd.add_argument("base", type=Path)
        cmd.add_argument("input", type=Path)
        cmd.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.command == "test":
        base, target, patch = self_test()
        if args.fixture_dir:
            args.fixture_dir.mkdir(parents=True, exist_ok=True)
            for name, value in (("base.pck", base), ("target.pck", target), ("delta.bin", patch)):
                (args.fixture_dir / name).write_bytes(value)
        return
    if args.output.resolve() in (args.base.resolve(), args.input.resolve()):
        raise ValueError("output must not overwrite an input")
    base, value = read_bounded(args.base), read_bounded(args.input)
    if args.command == "make":
        result = make_delta(base, value)
        if apply_delta(base, result) != value:
            raise ValueError("generated delta failed round-trip")
        print(f"Target {len(value)} bytes; delta {len(result)} bytes")
    else:
        result = apply_delta(base, value)
    temp = args.output.with_name(args.output.name + ".tmp")
    temp.write_bytes(result)
    temp.replace(args.output)


if __name__ == "__main__":
    main()
