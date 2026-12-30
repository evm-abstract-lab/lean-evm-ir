# Lean EVM high-level IR

This repository defines the existing Lean EVM decompiler's structured IR and
its reference meaning. It is independent of the algorithms that recover and
optimize programs. **No additional Core IR is introduced.**

The four responsibilities are:

| Repository | Responsibility |
| --- | --- |
| [evm-semantics](https://github.com/evm-abstract-lab/evm-semantics) | Fork of the external EVM reference model |
| **lean-evm-ir** | IR syntax, source admission, and reference execution |
| [lean-evm-decompiler-base](https://github.com/evm-abstract-lab/lean-evm-decompiler-base) | Fixed source/IR soundness contract and independent acceptance |
| [lean-evm-decompiler](https://github.com/evm-abstract-lab/lean-evm-decompiler) | Recovery, abstract interpretation, optimization, and implementation proofs |

## Language and reference execution

Import `EvmIR`. The language's public program type is
`Decompiler.HIR.Program`. It contains the existing executable `IR.Body`, the
structured `Region` layout, source SSA definitions, and the existing layout
recovery flag. Existing word, region, instruction, and reference-runtime
declarations keep their `Decompiler.*` namespaces to preserve proof and client
compatibility; their owning module paths are now `EvmIR.*`.

`Decompiler.HIR.assemble` admits the layout and source SSA against the exact
source image. `Decompiler.HIR.prepare` creates a reference machine, and
`Decompiler.HIR.Allows` defines its finite observations. The reference runtime
executes the actual editable `executable.statements`; retaining source bytes for
`CODESIZE`, `CODECOPY`, dynamic destination checks, and child calls does not
replace those statements with an execution of the original source image.

This preserves the project's existing combination of structured regions and
executable SSA operations. It does not claim that arbitrary pretty-printed text
has an independently verified semantics. The implementation still has to bind
its actual output and optimized runner to this program and its reference
meaning; the separate base contract fixes the full-state observation and other
soundness requirements.

## What stays outside this package

Abstract domains and transfer algorithms, failure-rank discovery, memory
analysis plans, budgets and reports, optimized memory representations, and the
`Activation` executor belong to the implementation. The word-operation
semantics remain here, while the `Graph.Words` abstract domain remains there.
The fixed source-layout admission checks remain here; the algorithms that
search for admitted layouts do not.

Ordinary analysis improvements should only change the implementation and its
proofs. New language constructs or changes to reference meaning are explicit IR
version changes. The base must pin the approved IR and EVM revisions; moving
files to another repository is not an access-control mechanism.

## Provenance and dependencies

The starting point is decompiler commit
`80c9adde9302d768e3d2cb47caa1c344a5362c1b`. The original extraction rewrote
import prefixes in 21 modules and excluded implementation algorithms from
`Word` and `Failure`. The two adapted modules `DSL` and `Semantics` remove
analysis metadata and define the reference-runtime boundary.

The toolchain is Lean `v4.37.1`. The organization maintains a compatibility
port of the EVM model from upstream commit
`2f8714d6ba960a3de67720019b54513f5bc1a2e3`. `lakefile.toml` pins the fork
commit and `lake-manifest.json` records the exact EVM and Batteries revisions.
The toolchain update preserves the IR language, admission checks and reference
execution.

Two proofs use the new Lean lemma names. In `EvmIR.Target`, the proof of
`step_append` replaces `if_true`, `if_neg` and `if_pos` with `ite_true`,
`ite_eq_right` and `ite_eq_left`. In `EvmIR.Payload`, the proof of
`matchBytes_exact` replaces `if_neg` with `ite_eq_right`.

The checker verifies each of the 21 extracted files against its `sha256` in
`provenance.json`. For the two updated files it also reverses only the specified
proof edits and checks the original `extracted_sha256`. With `--upstream`, it
compares all 21 original extractions with the recorded decompiler checkout.

```sh
lake build
lake env leanchecker --fresh EvmIR
python3 scripts/check_boundary.py
lake env lean --run Tests.lean
# Optional exact comparison against the recorded decompiler source:
python3 scripts/check_boundary.py --upstream /path/to/lean-evm-decompiler
```

The independent base verifier, not this repository's CI alone, accepts a
concrete decompiler implementation against the approved semantic versions.
