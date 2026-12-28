#!/usr/bin/env python3
"""Check the independently versioned language boundary and extraction provenance.

Pass --upstream /path/to/lean-evm-decompiler to additionally compare the
original extraction against the recorded upstream checkout. For Lean 4.37.1
proof updates, check both the current and original extracted bytes.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]

# Only these proof fragments changed in the Lean 4.37.1 port. Each pair maps
# the current spelling back to the exact spelling in the original extraction.
PROOF_RENAMES = {
    "EvmIR.Payload": (
        ("[matchBytes,ite_eq_right h]", "[matchBytes,if_neg h]"),
    ),
    "EvmIR.Target": (
        ("[step, push, ite_true, Option.some.injEq]", "[step, push, if_true, Option.some.injEq]"),
        ("[step,ite_eq_right push,ha,Option.bind_some,ite_eq_left ext,",
         "[step,if_neg push,ha,Option.bind_some,if_pos ext,"),
    ),
}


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
    ports = {entry["module"] for entry in provenance["modules"] if "extracted_sha256" in entry}
    if ports != PROOF_RENAMES.keys():
        raise SystemExit("proof rename list and extraction hashes disagree")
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
        module = entry["module"]
        actual = files[module].read_bytes()
        if hashlib.sha256(actual).hexdigest() != entry["sha256"]:
            raise SystemExit(f"preserved body changed without provenance update: {module}")
        body = actual.decode()
        if module in PROOF_RENAMES:
            for current, previous in PROOF_RENAMES[module]:
                if body.count(current) != 1:
                    raise SystemExit(f"expected exactly one proof rename in {module}: {current}")
                body = body.replace(current, previous, 1)
            if hashlib.sha256(body.encode()).hexdigest() != entry["extracted_sha256"]:
                raise SystemExit(f"original extraction hash mismatch: {module}")
        if args.upstream:
            original = (args.upstream / entry["source"]).read_text()
            if body != extracted(module, original):
                raise SystemExit(f"extraction mismatch: {module}")
    print(f"Verified {len(provenance['modules'])} extracted bodies including {len(PROOF_RENAMES)} "
          f"proof ports, {len(provenance['adapted_modules'])} adapted language modules, "
          "and the closed semantic dependency boundary.")


if __name__ == "__main__":
    main()
