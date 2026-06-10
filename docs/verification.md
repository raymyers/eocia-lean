# Verifying compilation

The long-term goal is to prove that `Pass.compile` preserves program behaviour.
This is the standard CompCert/CakeML recipe: give each language an operational
semantics, then prove a **simulation** between the source and the compiled
target over a shared observable alphabet.

## Why a hand-rolled LTS (and not Mathlib / CSLib / Strata)

- **[`leanprover/cslib`](https://github.com/leanprover/cslib)** has a fine LTS +
  bisimulation + Hennessy-Milner development, but it sits on Mathlib — a heavy
  dependency, tightly coupled to the Lean release. We only need a thin slice
  (LTS, trace closure, forward simulation), which is standard textbook material
  and short enough to own. Copying CSLib's files wouldn't actually shed Mathlib
  (their files import it), so we reimplement the slice instead. If the deeper
  coinductive theory is ever needed, adopting CSLib later is cheap: the `step`
  relations defined here carry over unchanged.
- **[Strata](https://github.com/strata-org/Strata)** is a Boogie-style IVL with
  SMT-backed verification-condition generation — aimed at automated reasoning
  over programs written in its dialects, not at interactive metatheory about a
  hand-written compiler. Different problem.

## What's here

`EociaLean/Semantics/LTS.lean` — the dependency-free framework:

- `Semantics.LTS S L` — a `step : S → L → S → Prop` relation.
- `LTS.Star` — the trace closure (multistep, recording the label list), with
  `Star.trans`.
- `Semantics.Obs` — the shared observable alphabet (`τ`, `input n`, `output n`).
- `Semantics.Simulation` / `Simulation.star` — forward (lock-step) simulation
  and the lemma that lifts it from single steps to whole traces. This is the
  workhorse for semantic preservation.
- `Semantics.Bisimulation` — simulation in both directions.

`EociaLean/Semantics/LVarSmallStep.lean` — the first instance:

- `LVar.subst` — substitution of an integer for a variable.
- `LVar.Step` — small-step reduction for L_var: left-to-right operand
  evaluation, arithmetic and let-binding as `τ`, `read` emitting `input n`.
- `LVar.lts` — the L_var labelled transition system.
- A worked `example` showing `(let x = (read) in x + 1)` runs to `6` on input
  `5`, emitting `[input 5, τ, τ]`.

## Status / next steps

- [x] Dependency-free LTS + trace closure + forward simulation, with the
      step→trace lifting lemma.
- [x] Small-step semantics for L_var as an `LTS` instance.
- [ ] A program-level wrapper that emits the final value as `output`, so a whole
      run has an observable trace ending in `output result`.
- [ ] An operational semantics for the x86 target (`x86Int`) over the same
      `Obs` alphabet.
- [ ] Semantics for the intermediate languages (`L_var^mon`, `C_var`) — or skip
      them and relate source to target directly per pass.
- [ ] The simulation relation(s) and the per-pass preservation proofs, composed
      into end-to-end correctness for `Pass.compile`.

> Note: the current `Simulation` is **lock-step** (one target step per source
> step, same label). The real source↔x86 proof will need a *weak* simulation
> that collapses `τ`-steps (the target takes many instructions per source step),
> which is the natural next extension of this file.
