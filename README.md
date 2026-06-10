# eocia-lean

A [Lean 4](https://leanprover.github.io/) implementation of the compiler from
Jeremy G. Siek's *[Essentials of Compilation: An Incremental
Approach](https://github.com/IUCompilerCourse/Essentials-of-Compilation)* (MIT
Press, 2023).

The book builds a compiler incrementally, one source language at a time, lowering
each to x86-64 assembly. This project currently implements the first two
languages:

- **`L_int`** — integer arithmetic (Chapter 1), used to introduce ASTs,
  interpreters, and the partial-evaluator example.
- **`L_var`** — `L_int` plus `let`-bound variables (Chapter 2), compiled all the
  way down to x86 through the book's seven-pass pipeline.

See [`docs/passes.md`](docs/passes.md) for a pass-by-pass status table and
[`docs/languages.md`](docs/languages.md) for the intermediate languages.

## Status at a glance

| Chapter | Language | Status |
|---|---|---|
| 1 | `L_int` (+ partial evaluator) | ✅ implemented |
| 2 | `L_var` → x86 (7 passes) | ✅ pipeline implemented (see caveats below) |
| 3 | Register allocation | ❌ not started |
| 4 | `L_if` (conditionals) | ❌ not started |
| 5 | `L_while` (loops) | ❌ not started |
| 6 | `L_vec` (tuples + GC) | ❌ not started |
| 7 | `L_fun` (functions) | ❌ not started |
| 8 | `L_lambda` (lambdas) | ❌ not started |
| 9 | `L_dyn` (dynamic typing) | ❌ not started |
| 10 | `L_grad` (gradual typing) | ❌ not started |
| 11 | `L_poly` (generics) | ❌ not started |

Known caveats in the Chapter 2 pipeline (details in
[`docs/passes.md`](docs/passes.md)):

- The emitted program **discards its result** — the conclusion issues a raw
  `exit(0)` syscall instead of returning/printing the value in `%rax`.
- `select_instructions` still emits `callq read_int`, which assumes the book's C
  runtime, but the prelude/conclusion use a freestanding `_start`/syscall model
  that does not link that runtime.
- `remove_complex_operands` lifts *every* operand into a temporary instead of
  only the complex (non-atomic) ones.
- `explicate_control` returns a bare `C_var` tail rather than a labeled-block
  program; block labels are introduced later in `prelude_and_conclusion`.
- `Main.lean` is a stub — there is no CLI driver that reads a program and emits
  assembly yet.

## Requirements

- The Lean toolchain pinned in [`lean-toolchain`](lean-toolchain)
  (`leanprover/lean4:4.16.0-rc2`). The recommended way to get it is via
  [`elan`](https://github.com/leanprover/elan), which reads that file and
  installs the matching toolchain automatically.
- [`lake`](https://github.com/leanprover/lean4/tree/master/src/lake) (ships with
  the toolchain) for building and dependency management.

The only dependency is
[`batteries`](https://github.com/leanprover-community/batteries) (pinned in
[`lakefile.lean`](lakefile.lean) / [`lake-manifest.json`](lake-manifest.json)),
used for `RBMap`.

## Building

```sh
# Fetch dependencies (uses the versions in lake-manifest.json)
lake update     # only needed if the manifest is missing or you change deps

# Build the library and the executable
lake build
```

## Running

The executable entry point lives in [`Main.lean`](Main.lean) and is currently a
stub (`pure ()`), so `lake exe eocia-lean` does nothing yet — wiring up a real
driver is tracked in [`docs/passes.md`](docs/passes.md).

In the meantime you can exercise the compiler interactively from the Lean REPL /
editor with `#eval`. The full pipeline is `Pass.compile : LVar.Program →
x86Int.Program`, and `x86Int.Program` has a `ToString` instance that renders
assembly:

```lean
import EociaLean

open LVar Exp Op

-- (let ([x 21]) (+ x x))
def prog : LVar.Program :=
  ⟨∅, let_ "x" (int 21) (op (add (var "x") (var "x")))⟩

#eval IO.println (toString (Pass.compile prog))   -- prints x86 assembly
```

Individual passes can be run in isolation as well; for example the existing
`uniquify` checks in [`EociaLean/IR/LVar.lean`](EociaLean/IR/LVar.lean) use
`#eval`. There are also interpreters for `L_int`, `L_var`, and `L_var^mon`
(`*.interpret : ... → IO Int`) for testing intermediate stages against their
semantics.

## Project layout

```
EociaLean.lean              -- the Pass namespace: all L_var → x86 passes + `compile`
EociaLean/
  Basic.lean                -- shared defs (Var, Label, gensym, concatMap)
  IR/
    LInt.lean               -- L_int source language + interpreter + partial evaluator
    LVar.lean               -- L_var source language + interpreter + uniquify
    LVarMon.lean            -- L_var^mon (monadic / ANF normal form)
    CVar.lean               -- C_var intermediate language
    x86.lean                -- shared x86 registers + instruction shell
    x86Var.lean             -- x86_var (variables as args, pre-assign_homes)
    x86Int.lean             -- x86_int (stack/register args, post-assign_homes)
Main.lean                   -- executable entry point (stub)
docs/                       -- pass + language documentation
```

## License

See [`LICENSE`](LICENSE).
