/-
A minimal, dependency-free framework for operational semantics as labelled
transition systems (LTS), plus the simulation machinery used in
compiler-correctness proofs.

This deliberately avoids Mathlib: everything here is standard textbook material
(an LTS, its reflexive-transitive/trace closure, and forward simulation), small
enough to own outright. If the deeper bisimulation theory is ever needed
(bisimilarity as an equivalence, up-to techniques, Hennessy-Milner logic), reach
for `leanprover/cslib` instead -- the `step` relations defined against this file
carry over unchanged.
-/

namespace Semantics

/-- A labelled transition system: a `step` relation over states `S` whose
transitions are tagged with labels of type `L`. -/
structure LTS (S L : Type _) where
  step : S → L → S → Prop

namespace LTS

variable {S L : Type _}

/-- The trace closure of an LTS: `Star r s μs s'` holds when `s` reaches `s'` by
a sequence of transitions emitting exactly the labels `μs` (in order). -/
inductive Star (r : LTS S L) : S → List L → S → Prop where
  | refl (s : S) : Star r s [] s
  | step {s s' s'' : S} {μ : L} {μs : List L} :
      r.step s μ s' → Star r s' μs s'' → Star r s (μ :: μs) s''

/-- Two traces compose by concatenating their label lists. -/
theorem Star.trans {r : LTS S L} {s s' s'' : S} {μs νs : List L}
    (h₁ : Star r s μs s') (h₂ : Star r s' νs s'') : Star r s (μs ++ νs) s'' := by
  induction h₁ with
  | refl _ => exact h₂
  | step hstep _ ih => exact .step hstep (ih h₂)

end LTS

/-- A shared observable alphabet: a silent step, an input consumed (e.g. by
`read`), or a value emitted as the program's result. Using one label type for
source and target lets a simulation relate their observable behaviour. -/
inductive Obs where
  | τ
  | input (n : Int)
  | output (n : Int)
  deriving DecidableEq, Repr

/-- `R` is a (forward, lock-step) simulation from `src` to `tgt`: related states
match each other's transitions one-for-one, preserving the label. -/
def Simulation {S T L : Type _} (src : LTS S L) (tgt : LTS T L)
    (R : S → T → Prop) : Prop :=
  ∀ {s t}, R s t → ∀ {μ s'}, src.step s μ s' → ∃ t', tgt.step t μ t' ∧ R s' t'

/-- A simulation lifts from single steps to whole traces: related states produce
the same label trace, ending in related states. This is the workhorse lemma for
semantic-preservation proofs. -/
theorem Simulation.star {S T L : Type _} {src : LTS S L} {tgt : LTS T L}
    {R : S → T → Prop} (h : Simulation src tgt R)
    {s s' : S} {μs : List L} (hs : src.Star s μs s') :
    ∀ {t}, R s t → ∃ t', tgt.Star t μs t' ∧ R s' t' := by
  induction hs with
  | refl s => intro t hR; exact ⟨t, .refl t, hR⟩
  | step hstep _ ih =>
      intro t hR
      obtain ⟨t₁, hstep', hR₁⟩ := h hR hstep
      obtain ⟨t', hstar', hR'⟩ := ih hR₁
      exact ⟨t', .step hstep' hstar', hR'⟩

/-- A bisimulation is a relation that is a simulation in both directions. -/
def Bisimulation {S T L : Type _} (src : LTS S L) (tgt : LTS T L)
    (R : S → T → Prop) : Prop :=
  Simulation src tgt R ∧ Simulation tgt src (fun t s => R s t)

end Semantics
