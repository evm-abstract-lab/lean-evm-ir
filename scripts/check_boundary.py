#!/usr/bin/env python3
"""Check the independently versioned language boundary and extraction provenance.

Pass --upstream /path/to/lean-evm-decompiler to additionally compare preserved
source bodies against the recorded upstream checkout. Hashes identify preserved
bodies; an intentional language upgrade must update this manifest in its PR.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def extracted(module: str, text: str) -> str:
    text = text.replace("import Decompiler.", "import EvmIR.")
    if module == "EvmIR.Word":
        return text.split("\nnamespace Decompiler.Graph\n", 1)[0]
    if module == "EvmIR.Failure":
        return text.split("/-- Bounded backward closure on basic-block successors.", 1)[0] + "end Decompiler.Failure\n"
    return text


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--upstream", type=Path)
    args = parser.parse_args()
    provenance = json.loads((ROOT / "provenance.json").read_text())
    expected = {entry["module"] for entry in provenance["modules"]} | set(provenance["adapted_modules"])
    files = {".".join(p.relative_to(ROOT).with_suffix("").parts): p for p in (ROOT / "EvmIR").rglob("*.lean")}
    if set(files) != expected:
        raise SystemExit(f"unexpected language modules: {set(files) ^ expected}")
    forbidden = re.compile(r"\b(?:Activation|MemoryMode|MemoryValue|Graph\.Words|Failure\.ranks)\b")
    for module, path in files.items():
        text = path.read_text()
        # The independent language may import its own modules, the EVM model,
        # and Lean's standard libraries, never the contract or implementation.
        for imported in re.findall(r"^import +([A-Za-z0-9_.]+)", text, re.MULTILINE):
            if not imported.startswith(("EvmIR.", "EvmSemantics.", "Init", "Std", "Batteries")):
                raise SystemExit(f"forbidden import in {module}: {imported}")
            if imported.startswith("EvmIR.") and imported not in files:
                raise SystemExit(f"missing language import in {module}: {imported}")
        # Comments document excluded implementations; only declarations and
        # executable text are tested here.
        without_comments = re.sub(r"/\*.*?\*/|/--.*?-/|/-.*?-/", "", text, flags=re.DOTALL)
        without_comments = re.sub(r"--[^\n]*", "", without_comments)
        if forbidden.search(without_comments):
            raise SystemExit(f"implementation-only dependency in {module}")
    if args.upstream:
        head = subprocess.check_output(["git", "-C", str(args.upstream), "rev-parse", "HEAD"], text=True).strip()
        if head != provenance["upstream_revision"]:
            raise SystemExit("upstream checkout is not the recorded revision")
    for entry in provenance["modules"]:
        actual = files[entry["module"]].read_bytes()
        if hashlib.sha256(actual).hexdigest() != entry["sha256"]:
            raise SystemExit(f"preserved body changed without provenance update: {entry['module']}")
        if args.upstream:
            original = (args.upstream / entry["source"]).read_text()
            if actual.decode() != extracted(entry["module"], original):
                raise SystemExit(f"extraction mismatch: {entry['module']}")
    print(f"Verified {len(provenance['modules'])} preserved bodies, 2 adapted language modules, and the closed semantic dependency boundary.")


if __name__ == "__main__":
    main()
