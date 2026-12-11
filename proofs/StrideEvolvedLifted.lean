-- Mechanically lifted from canonical OSC1IR binary by omega-proc (Pure Seeded OM-2).
-- Zero sorry, zero native_decide, standard Lean 4 core axioms only.

namespace StrideEvolvedLifted

def omirSha256 : String := "99a61d5e3a01bff51b892774b2bb39bd709d3c48a9582ce68d7b6b0fcdd15144"
def omirVersion : Nat := 9
def omirNumGlobals : Nat := 0
def omirNumFuncs : Nat := 2

structure State where
  mem : Nat -> Nat -> UInt64
  trapped : Nat := 0

def State.load (s : State) (g idx : Nat) : UInt64 := s.mem g idx

def State.store (s : State) (g idx : Nat) (v : UInt64) : State :=
  { s with mem := fun g' i' => if g' = g ∧ i' = idx then v else s.mem g' i' }

def State.trap (s : State) (code : Nat) : State :=
  { s with trapped := code }

def envSet (e : Nat -> UInt64) (k : Nat) (v : UInt64) : Nat -> UInt64 :=
  fun i => if i = k then v else e i

def b2u (b : Bool) : UInt64 := if b then 1 else 0
def u2b (v : UInt64) : Bool := v != 0
def umin (a b : UInt64) : UInt64 := if a < b then a else b
def umax (a b : UInt64) : UInt64 := if a > b then a else b
def udiv (a b : UInt64) : UInt64 := if b = 0 then 0 else a / b
def urem (a b : UInt64) : UInt64 := if b = 0 then 0 else a % b

def globLen (g : Nat) : Nat :=
  match g with
  | _ => 0

def fn_0_exec (fuel : Nat) (blk : Nat) (st : State) (env : Nat -> UInt64) : State × UInt64 :=
  match fuel with
  | 0 => (st.trap 4, 0)
  | _ + 1 =>
    match blk with
    | 0 =>
      let env := envSet env 3 (UInt64.ofNat 3)
      let env := envSet env 4 ((env 1) <<< (env 3))
      let env := envSet env 5 (UInt64.ofNat 2)
      if (env 5) = 0 then (st.trap 2, 0) else
      let env := envSet env 7 ((env 2) >>> (env 5))
      let env := envSet env 8 (UInt64.ofNat 15)
      if (env 8) = 0 then (st.trap 2, 0) else
      let env := envSet env 10 ((env 1) &&& (env 8))
      let env := envSet env 11 (UInt64.ofNat 1)
      let env := envSet env 12 ((env 2) <<< (env 11))
      let env := envSet env 13 ((env 4) + (env 7))
      let env := envSet env 14 ((env 10) + (env 12))
      let env := envSet env 15 ((env 13) + (env 14))
      (st, (env 15))
    | _ => (st.trap 9, 0)

def fn_0 (fuel : Nat) (st : State) (p1 : UInt64) (p2 : UInt64) : State × UInt64 :=
  let env : Nat -> UInt64 := fun _ => 0
  let env := envSet env 1 p1
  let env := envSet env 2 p2
  fn_0_exec fuel 0 st env

def fn_1_exec (fuel : Nat) (blk : Nat) (st : State) (env : Nat -> UInt64) : State × UInt64 :=
  match fuel with
  | 0 => (st.trap 4, 0)
  | fuel' + 1 =>
    match blk with
    | 0 =>
      let env := envSet env 1 (UInt64.ofNat 10)
      let env := envSet env 2 (UInt64.ofNat 20)
      let (st, cr) := fn_0 fuel' st (env 1) (env 2)
      if st.trapped != 0 then (st, 0) else
      let env := envSet env 4 cr
      let env := envSet env 5 (UInt64.ofNat 135)
      let env := envSet env 6 (b2u ((env 4) != (env 5)))
      if u2b (env 6) then fn_1_exec fuel' 1 st env else fn_1_exec fuel' 2 st env
    | 1 =>
      let env := envSet env 8 (UInt64.ofNat 1)
      (st, (env 8))
    | 2 =>
      fn_1_exec fuel' 3 st env
    | 3 =>
      let env := envSet env 11 (UInt64.ofNat 17)
      let env := envSet env 12 (UInt64.ofNat 9)
      let (st, cr) := fn_0 fuel' st (env 11) (env 12)
      if st.trapped != 0 then (st, 0) else
      let env := envSet env 14 cr
      let env := envSet env 15 (UInt64.ofNat 157)
      let env := envSet env 16 (b2u ((env 14) != (env 15)))
      if u2b (env 16) then fn_1_exec fuel' 4 st env else fn_1_exec fuel' 5 st env
    | 4 =>
      let env := envSet env 18 (UInt64.ofNat 2)
      (st, (env 18))
    | 5 =>
      fn_1_exec fuel' 6 st env
    | 6 =>
      let env := envSet env 21 (UInt64.ofNat 0)
      let env := envSet env 22 (UInt64.ofNat 0)
      let (st, cr) := fn_0 fuel' st (env 21) (env 22)
      if st.trapped != 0 then (st, 0) else
      let env := envSet env 24 cr
      let env := envSet env 25 (UInt64.ofNat 0)
      let env := envSet env 26 (b2u ((env 24) != (env 25)))
      if u2b (env 26) then fn_1_exec fuel' 7 st env else fn_1_exec fuel' 8 st env
    | 7 =>
      let env := envSet env 28 (UInt64.ofNat 3)
      (st, (env 28))
    | 8 =>
      fn_1_exec fuel' 9 st env
    | 9 =>
      let env := envSet env 31 (UInt64.ofNat 15)
      let env := envSet env 32 (UInt64.ofNat 4)
      let (st, cr) := fn_0 fuel' st (env 31) (env 32)
      if st.trapped != 0 then (st, 0) else
      let env := envSet env 34 cr
      let env := envSet env 35 (UInt64.ofNat 144)
      let env := envSet env 36 (b2u ((env 34) != (env 35)))
      if u2b (env 36) then fn_1_exec fuel' 10 st env else fn_1_exec fuel' 11 st env
    | 10 =>
      let env := envSet env 38 (UInt64.ofNat 4)
      (st, (env 38))
    | 11 =>
      fn_1_exec fuel' 12 st env
    | 12 =>
      let env := envSet env 41 (UInt64.ofNat 1)
      let env := envSet env 42 (UInt64.ofNat 7)
      let (st, cr) := fn_0 fuel' st (env 41) (env 42)
      if st.trapped != 0 then (st, 0) else
      let env := envSet env 44 cr
      let env := envSet env 45 (UInt64.ofNat 24)
      let env := envSet env 46 (b2u ((env 44) != (env 45)))
      if u2b (env 46) then fn_1_exec fuel' 13 st env else fn_1_exec fuel' 14 st env
    | 13 =>
      let env := envSet env 48 (UInt64.ofNat 5)
      (st, (env 48))
    | 14 =>
      fn_1_exec fuel' 15 st env
    | 15 =>
      let env := envSet env 51 (UInt64.ofNat 0)
      (st, (env 51))
    | _ => (st.trap 9, 0)

def fn_1 (fuel : Nat) (st : State) : State × UInt64 :=
  let env : Nat -> UInt64 := fun _ => 0
  fn_1_exec fuel 0 st env


end StrideEvolvedLifted
