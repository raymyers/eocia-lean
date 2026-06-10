/-
A small-step operational semantics for L_var, packaged as an instance of the
generic `Semantics.LTS` framework.

Labels are the shared `Semantics.Obs` alphabet: arithmetic reductions and
let-binding are silent (`τ`), while `read` consumes an input value (`input n`).
This is the source-language semantics a future compiler-correctness proof would
relate, by simulation, to an x86 semantics over the same observable alphabet.
-/
import EociaLean.IR.LVar
import EociaLean.Semantics.LTS

namespace LVar
open Exp Op

/-- Capture-avoiding-enough substitution of the integer `n` for the variable `x`.
Variables are only ever bound to evaluated integers here, so substituting a
closed value needs no freshening; binders that shadow `x` stop the substitution. -/
def subst : Exp → Var → Int → Exp
  | int i, _, _ => int i
  | var y, x, n => if y == x then int n else var y
  | op .read, _, _ => op .read
  | op (.add l r), x, n => op (.add (subst l x n) (subst r x n))
  | op (.sub l r), x, n => op (.sub (subst l x n) (subst r x n))
  | op (.neg e), x, n => op (.neg (subst e x n))
  | let_ y v body, x, n =>
      if y == x then let_ y (subst v x n) body
      else let_ y (subst v x n) (subst body x n)

/-- Small-step reduction for L_var. Operands are evaluated left-to-right; a
`read` emits an `input` label and yields the value supplied; everything else is
silent. A free variable or a fully-reduced integer is stuck (terminal). -/
inductive Step : Exp → Semantics.Obs → Exp → Prop where
  | read (n : Int) : Step (op .read) (.input n) (int n)
  | negCong {e e' : Exp} {μ} : Step e μ e' → Step (op (.neg e)) μ (op (.neg e'))
  | negRed (i : Int) : Step (op (.neg (int i))) .τ (int (-i))
  | addL {l l' r : Exp} {μ} : Step l μ l' → Step (op (.add l r)) μ (op (.add l' r))
  | addR {a : Int} {r r' : Exp} {μ} : Step r μ r' → Step (op (.add (int a) r)) μ (op (.add (int a) r'))
  | addRed (a b : Int) : Step (op (.add (int a) (int b))) .τ (int (a + b))
  | subL {l l' r : Exp} {μ} : Step l μ l' → Step (op (.sub l r)) μ (op (.sub l' r))
  | subR {a : Int} {r r' : Exp} {μ} : Step r μ r' → Step (op (.sub (int a) r)) μ (op (.sub (int a) r'))
  | subRed (a b : Int) : Step (op (.sub (int a) (int b))) .τ (int (a - b))
  | letCong {x : Var} {v v' body : Exp} {μ} : Step v μ v' → Step (let_ x v body) μ (let_ x v' body)
  | letRed (x : Var) (i : Int) (body : Exp) : Step (let_ x (int i) body) .τ (subst body x i)

/-- The L_var labelled transition system. -/
def lts : Semantics.LTS Exp Semantics.Obs := { step := Step }

/-- Sanity check that the framework composes: `(let x = (read) in x + 1)` with
input `5` runs to `6`, emitting `[input 5, τ, τ]`. -/
example :
    lts.Star (let_ "x" (op .read) (op (.add (var "x") (int 1))))
      [.input 5, .τ, .τ] (int 6) := by
  apply Semantics.LTS.Star.step (Step.letCong (Step.read 5))
  apply Semantics.LTS.Star.step (Step.letRed "x" 5 (op (.add (var "x") (int 1))))
  apply Semantics.LTS.Star.step (Step.addRed 5 1)
  exact .refl _

end LVar
