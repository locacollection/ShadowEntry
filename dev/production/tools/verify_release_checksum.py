#!/usr/bin/env python3
"""Verify a named release asset against its publisher checksum manifest."""
import argparse, hashlib, re
from pathlib import Path

def verify(path, manifest, filename, algorithm):
    if algorithm not in ("sha256", "sha512"):
        raise ValueError("unsupported algorithm")
    if not filename or "/" in filename or "\\" in filename:
        raise ValueError("expected an exact release asset basename")
    n=hashlib.new(algorithm).digest_size*2
    matches=[]
    for line in manifest.read_text(encoding="utf-8").splitlines():
        m=re.fullmatch(r"([0-9a-fA-F]{"+str(n)+r"})\s+\*?(.+)",line.strip())
        if m and m.group(2)==filename:
            matches.append(m.group(1).lower())
    if len(matches)!=1:
        raise ValueError("missing or ambiguous publisher checksum: "+filename)
    h=hashlib.new(algorithm)
    with path.open("rb") as f:
        for chunk in iter(lambda:f.read(1024*1024),b""):
            h.update(chunk)
    if h.hexdigest()!=matches[0]:
        raise ValueError("publisher checksum mismatch: "+filename)
    print(f"{algorithm} {h.hexdigest()} {filename}")
    return h.hexdigest()

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("archive",type=Path)
    p.add_argument("manifest",type=Path)
    p.add_argument("filename")
    p.add_argument("algorithm",choices=["sha256","sha512"])
    a=p.parse_args()
    verify(a.archive,a.manifest,a.filename,a.algorithm)
