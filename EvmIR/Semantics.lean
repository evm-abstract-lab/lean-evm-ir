import EvmIR.DSL
import EvmIR.IR.Run
import EvmIR.Payload

namespace Decompiler.IR

open EvmSemantics EVM

/-- Every source checkpoint emits the complete EVM state. Internal names and
    execution schedules are not additional observations. -/
inductive Runtime.Trace : Runtime → List State → Prop where
  | nil (r) : Runtime.Trace r []
  | step {r tail} (active : ¬r.done) (rest : Runtime.Trace r.step tail) :
      Runtime.Trace r (r.step.observe :: tail)

inductive Runtime.Reaches (start : Runtime) : Runtime → Prop where
  | initial : Runtime.Reaches start start
  | step {r} : Runtime.Reaches start r → ¬r.done → Runtime.Reaches start r.step

end Decompiler.IR

namespace Decompiler.HIR

open EvmSemantics EVM

/-- Reference execution of the existing IR. The optimized memory executor lives
    in the decompiler implementation and must prove that it implements this
    meaning. No additional IR language is introduced by this boundary. -/
structure Machine where
  body : IR.Body
  suggestions : Std.HashMap Nat DispatchInfo
  payloads : Std.HashMap Nat (List (List UInt8)) := {}

def Machine.code (m : Machine) := m.body.image

def Machine.start (m : Machine) (input : Invocation) := IR.Runtime.start m.body input

def Machine.runtime (m : Machine) : ByteArray := m.code.source

def machine (program : Program) : Machine :=
  let hints := (program.layout.encode 0).map (·.dispatch) |>.getD #[]
  ⟨program.executable, Std.HashMap.ofList hints.toList, Std.HashMap.ofList program.layout.payloads⟩

def Machine.revertView (m : Machine) (s : State) (returned : ByteArray) : Payload.Matched :=
  let cases := if s.executionEnv.code == m.runtime then m.payloads.getD s.pc.toNat [] else []
  Payload.matchBytes cases returned.toList

theorem Machine.revertView_bytes (m : Machine) (s : State) (returned : ByteArray) :
    (m.revertView s returned).bytes = returned.toList := Payload.matchBytes_exact _ _

def prepare (program : Program) : Option Machine := do
  guard (program.executable.fork = .Osaka)
  let _ ← assemble program
  return machine program

/-- The same reference step is available for a supplied EVM checkpoint. -/
def Machine.step (m : Machine) (s : State) : State :=
  ((IR.Runtime.ofState m.body s).step).observe

/-- The reference meaning of the actual output IR. The caller supplies an
    observer here; the separately versioned soundness contract fixes it to
    `fullTrace` and quantifies over all invocations and finite prefixes. -/
def Allows {α : Type} (program : Program) (entry : Invocation)
    (observe : List State → Option α) (out : α) : Prop :=
  ∃ m, prepare program = some m ∧ ∃ tail, (m.start entry).Trace tail ∧
    observe ((m.start entry).observe :: tail) = some out

end Decompiler.HIR
