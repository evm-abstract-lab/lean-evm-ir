import EvmIR

open Decompiler EvmSemantics EVM

private def check (ok : Bool) (message : String) : IO Unit :=
  unless ok do throw (IO.userError message)

private def input : Invocation :=
  { environment :=
      { address := 0x1234, origin := 0x80, caller := 0x80, weiValue := 0
        calldata := .empty, code := .empty, codeAddr := 0x1234, gasPrice := 0
        header := default, depth := 0, permitStateMutation := true
        blobVersionedHashes := #[], fork := .Osaka }
    accounts := AccountMap.empty, substate := Substate.empty, gas := 100000 }

/-- A language regression, not a proof of decompiler correctness. Editing an IR
    constant while retaining its source must change execution. This catches the
    precise failure mode where an interpreter ignores the IR and reruns source. -/
def main : IO Unit := do
  let source : ByteArray := ⟨#[0x60,0x07,0x00]⟩
  let ops := decode source.toList
  let program : HIR.Program :=
    { executable := IR.Body.ofBytes source
      layout := .ops ops.toArray
      sourceSSA := (SSA.fragment 0 ⟨0,0,[]⟩ ops).lines }
  let edited := {program with executable := {program.executable with
    statements := program.executable.statements.modify 0 (fun i => {i with action := .constant 9})}}
  let some original := HIR.prepare program | throw (IO.userError "reference program rejected")
  let some changed := HIR.prepare edited | throw (IO.userError "editable IR rejected")
  let before := (original.start input).observe
  let after := (original.start input).step.observe
  let editedAfter := (changed.start input).step.observe
  check (program.source == edited.source) "fixture changed the source instead of the IR"
  check (before.pc == 0 && before.stack.isEmpty && before.gasAvailable == 100000)
    "reference initialization changed"
  check (after.pc == 2 && after.stack == [7] && after.gasAvailable == 99997)
    "reference checkpoint lost PC, stack, or gas"
  check (editedAfter.stack == [9] && editedAfter.pc == after.pc && editedAfter.gasAvailable == after.gasAvailable)
    "execution ignored the edited IR operation"
  let wrongFork := {program with executable := {program.executable with fork := .Cancun}}
  check (HIR.prepare wrongFork).isNone "Osaka admission accepted another fork"
  let wrongLayout := {program with layout := .ops #[]}
  check (HIR.prepare wrongLayout).isNone "source admission accepted a different layout"
  IO.println "IR execution, complete checkpoints, and source-admission regressions passed."
