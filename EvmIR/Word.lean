import EvmSemantics.Data.UInt256

namespace Decompiler.Word

open EvmSemantics

/-- EVM word operations in stack-pop order. Both abstract folding and the
    expression reader use the same Osaka word definitions as the reference. -/
def unary (op : UInt8) : Option (UInt256 → UInt256) :=
  match op with
  | 0x15 => some UInt256.isZero
  | 0x19 => some UInt256.lnot
  | 0x1e => some UInt256.clz
  | _ => none

def binary (op : UInt8) : Option (UInt256 → UInt256 → UInt256) :=
  match op with
  | 0x01 => some UInt256.add
  | 0x02 => some UInt256.mul
  | 0x03 => some UInt256.sub
  | 0x04 => some UInt256.div
  | 0x05 => some UInt256.sdiv
  | 0x06 => some UInt256.mod
  | 0x07 => some UInt256.smod
  | 0x0a => some UInt256.expFast
  | 0x0b => some UInt256.signExtend
  | 0x10 => some UInt256.lt
  | 0x11 => some UInt256.gt
  | 0x12 => some UInt256.slt
  | 0x13 => some UInt256.sgt
  | 0x14 => some UInt256.eq
  | 0x16 => some UInt256.land
  | 0x17 => some UInt256.lor
  | 0x18 => some UInt256.xor
  | 0x1a => some UInt256.byteAt
  | 0x1b => some fun shift v => UInt256.shiftLeft v shift
  | 0x1c => some fun shift v => UInt256.shiftRight v shift
  | 0x1d => some fun shift v => UInt256.sar v shift
  | _ => none

def eval (op : UInt8) : List UInt256 → Option UInt256
  | [a] => (unary op).map (· a)
  | [a,b] => (binary op).map (· a b)
  | [a,b,m] => if op == 0x08 then some (UInt256.addMod a b m)
    else if op == 0x09 then some (UInt256.mulMod a b m) else none
  | _ => none

end Decompiler.Word
