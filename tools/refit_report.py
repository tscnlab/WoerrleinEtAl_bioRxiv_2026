#!/usr/bin/env python3
"""Fit the evening models locally without exposing inputs to public build artifacts."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from check_report import check, scrub_images

ROOT=Path(__file__).resolve().parents[1]


def main():
    raw=os.getenv("OBSERVATIONS","")
    db=Path(raw).expanduser()
    if not raw or not db.is_absolute() or not db.is_file() or db.suffix.lower()!=".csv":
        raise SystemExit("Set OBSERVATIONS to a separately authorized absolute CSV path outside this repository.")
    db=db.resolve(strict=True)
    if db==ROOT or ROOT in db.parents:
        raise SystemExit("Keep private observations outside this repository.")
    # Verify the original public inputs before deriving private, strictly local
    # output. Never let a public render depend on this working directory.
    subprocess.run([sys.executable,str(ROOT/"tools/verify.py")],cwd=ROOT,check=True)
    dest=ROOT/"local-refit"
    if dest.is_symlink() or (dest.exists() and not dest.is_dir()):
        raise SystemExit("Refusing non-local private output directory.")
    dest.mkdir(mode=0o700,exist_ok=True)
    mask=os.umask(0o077)
    try:
        with tempfile.TemporaryDirectory(prefix="carryover-local-refit-") as tmp:
            isolated=Path(tmp)
            for name in json.loads((ROOT/"MANIFEST.json").read_text())["sha256"]:
                if name=="report.html":continue
                p=isolated/name;p.parent.mkdir(parents=True,exist_ok=True)
                shutil.copyfile(ROOT/name,p)
            # Pass the external path only in a private parameter file (no raw
            # CSV copy, no path on the command line or in the public report).
            params=isolated/"local-params.json"
            params.write_text(json.dumps({"observations":str(db)}))
            env=dict(os.environ,R_PROFILE_USER=os.devnull,R_ENVIRON_USER=os.devnull)
            if env.get("PUBLIC_R_LIB"):env["R_LIBS_USER"]=env["PUBLIC_R_LIB"]
            env.pop("OBSERVATIONS",None)
            run=subprocess.run([env.get("QUARTO") or "quarto","render","report.qmd","--to","html",
                "--execute-params",str(params),"--execute-dir",str(isolated)],
                env=env,cwd=isolated,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
            if run.returncode:
                # Do not echo console output wholesale: it can include an
                # input path, a failed row, person labels or other diagnostics.
                raise SystemExit("Local refit failed. Check the input schema, the model requirements and the installed locked R packages.")
            rebuilt=isolated/"outputs/html/report.html"
            finished=isolated/"safe-local.html"
            finished.write_text(scrub_images(rebuilt.read_text(encoding="utf-8")),encoding="utf-8")
            check(finished,"local")
            # Atomic replacement in a private dir cannot follow an existing
            # output-file symlink, including one targeting the public report.
            with tempfile.NamedTemporaryFile(dir=dest,prefix=".report-",delete=False) as t:
                t.write(finished.read_bytes()); temp_path=Path(t.name)
            os.replace(temp_path,dest/"report.html")
    finally:
        os.umask(mask)
    print("Private local analysis written to local-refit/report.html. The public report was not changed.")


if __name__=="__main__":
    main()
