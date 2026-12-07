import EvmIR.Region
import EvmIR.IR.Body

namespace Decompiler.HIR

/-- The existing structured IR: editable executable SSA operations, structured
    control regions, and the source SSA used by those regions. The source image
    remains available for EVM code introspection. Analysis reports, memory plans,
    and optimized execution representations are not part of this language. -/
structure Program where
  executable : IR.Body
  layout : Region
  sourceSSA : Array SSA.Line
  layoutRecovered : Bool := true

def Program.code (p : Program) := p.executable.image

def Program.source (p : Program) := p.code.source

def Program.successors (p : Program) (pc : EvmSemantics.UInt256) := p.executable.successors pc

/-- Admission ties structured layout and SSA operand names to the same source
    image. It does not replace the executable by that image: execution below
    reads and evaluates the editable `executable.statements`. -/
def assemble (p : Program) : Option ByteArray := do
  let ops ← p.layout.lower 0
  guard (p.sourceSSA = (SSA.fragment 0 ⟨0,0,[]⟩ ops).lines)
  let raw := ops.flatMap Instr.encode
  guard (decode raw = ops)
  guard (raw = p.source.toList)
  return p.source

end Decompiler.HIR
