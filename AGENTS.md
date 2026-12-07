# High-level IR maintenance

This repository owns the versioned IR language and reference semantics. It does
not own the decompiler's abstract interpretation or optimized memory execution.

- Preserve the actual executable operations, source admission, and complete EVM
  state checkpoints. Never define execution by ignoring the output IR and
  rerunning its attached source bytes.
- Do not import `Decompiler` implementation modules or `DecompilerBase` contract
  modules. The dependency direction is EVM model, then IR, then contract and
  implementation.
- Keep analysis algorithms, reports, budgets, certificates specific to memory
  optimizations, and `Activation` in the implementation repository.
- Language or semantic changes require an explicit reviewed IR revision. Keep
  the EVM and Lean dependency revisions exact, and explain any intentional
  semantic or provenance update.
- Keep the existing IR language. Do not introduce an additional Core IR for
  this repository split.
- Run `lake build`, a fresh kernel check, and the boundary/provenance checker.
  The independent base verifier is responsible for accepting implementations.
- Repository separation does not itself enforce GitHub permissions or isolate
  hostile build-time processes; do not claim that it does.
