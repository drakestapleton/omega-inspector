-- SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
-- Machine-checked Lean 4.36.0 bit-exact semantic equivalence between raw OSC1IR
-- before and after osc1ir_evolve.om binary superoptimization (0 sorry, 0 native_decide, core axioms only).

namespace StrideEvolveProof

private theorem ui64_eq_of_toNat {a b : UInt64} (h : a.toNat = b.toNat) : a = b := by
  cases a; cases b; congr; exact BitVec.eq_of_toNat_eq h

private theorem mul8_eq_shl3 (x : UInt64) : x * (8 : UInt64) = x <<< (3 : UInt64) := by
  apply ui64_eq_of_toNat
  simp [UInt64.toNat_mul, UInt64.toNat_shiftLeft, Nat.shiftLeft_eq]

private theorem div4_eq_shr2 (y : UInt64) : y / (4 : UInt64) = y >>> (2 : UInt64) := by
  apply ui64_eq_of_toNat
  simp [UInt64.toNat_div, UInt64.toNat_shiftRight, Nat.shiftRight_eq_div_pow]

private theorem rem16_eq_and15 (x : UInt64) : x % (16 : UInt64) = x &&& (15 : UInt64) := by
  apply ui64_eq_of_toNat
  simp [UInt64.toNat_mod, UInt64.toNat_and]
  exact (Nat.and_two_pow_sub_one_eq_mod x.toNat 4).symm

private theorem mul2_eq_shl1 (y : UInt64) : y * (2 : UInt64) = y <<< (1 : UInt64) := by
  apply ui64_eq_of_toNat
  simp [UInt64.toNat_mul, UInt64.toNat_shiftLeft, Nat.shiftLeft_eq]

theorem evolved_bit_exact_equiv (x y : UInt64) :
    (StrideOrigLifted.fn_0 16 { mem := fun _ _ => 0, trapped := 0 } x y).2 =
    (StrideEvolvedLifted.fn_0 16 { mem := fun _ _ => 0, trapped := 0 } x y).2 := by
  simp [StrideOrigLifted.fn_0, StrideOrigLifted.fn_0_exec, StrideOrigLifted.envSet,
        StrideOrigLifted.udiv, StrideOrigLifted.urem,
        StrideEvolvedLifted.fn_0, StrideEvolvedLifted.fn_0_exec, StrideEvolvedLifted.envSet,
        mul8_eq_shl3, div4_eq_shr2, rem16_eq_and15, mul2_eq_shl1]

theorem neg_ctrl_wrong_shift_not_equiv :
    ∃ x : UInt64, x * (8 : UInt64) ≠ x <<< (2 : UInt64) := by
  exact ⟨1, by decide⟩

#print axioms evolved_bit_exact_equiv
#print axioms neg_ctrl_wrong_shift_not_equiv
end StrideEvolveProof
