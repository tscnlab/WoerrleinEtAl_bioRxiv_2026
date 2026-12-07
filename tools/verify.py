#!/usr/bin/env python3
"""Verify the distributed inputs; optionally compare a rebuilt equipment inventory."""
import argparse
import csv
import hashlib
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def verify():
    manifest = json.loads((ROOT / "MANIFEST.json").read_text())
    for path, digest in manifest["sha256"].items():
        target = ROOT / path
        if target.is_symlink() or not target.is_file() or hashlib.sha256(target.read_bytes()).hexdigest() != digest:
            raise SystemExit(f"Input missing or changed: {path}")
    print(f"Verified {len(manifest['sha256'])} published files by SHA-256.")


def spectra():
    def rows(name):
        with (ROOT / name).open(newline="", encoding="utf-8") as f:
            return list(csv.DictReader(f))
    expected = rows("reference/jeti_spectra_inventory.csv")
    current = rows("outputs/tables/jeti_spectra_inventory.csv")
    if len(expected) != 13 or len(current) != len(expected):
        raise SystemExit("Incorrect instrument record count.")
    numeric = {"exported_total","integrated_total","recalculated_photopic_lx","melanopic_edi_lx",
               "illuminance_lx","luminance_cd_m2"}
    for a,b in zip(expected,current):
        if a.keys() != b.keys():
            raise SystemExit("Incorrect inventory schema.")
        for key in a:
            if a[key] == b[key]:
                continue
            if key not in numeric or not (a[key] and b[key]) or not math.isclose(
                float(a[key]),float(b[key]),rel_tol=1e-10,abs_tol=1e-10):
                raise SystemExit(f"Inventory mismatch: {a['filename']} {key}")
    print("All 13 instrument records match the archived inventory, including reconstructed illuminance and melanopic EDI.")


if __name__ == "__main__":
    arg=argparse.ArgumentParser(description=__doc__)
    arg.add_argument("--spectra",action="store_true")
    args=arg.parse_args()
    verify()
    if args.spectra:
        spectra()
