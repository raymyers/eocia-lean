# Compiler passes

This project follows the pass structure of *Essentials of Compilation* for the
`L_var` language (Chapter 2). The top-level driver is `Pass.compile` in
[`../EociaLean.lean`](../EociaLean.lean):

```
L_var source
  │  uniquify
  ▼
L_var
  │  remove_complex_operands
  ▼
L_var^mon  (monadic normal form)
  │  explicate_control
  ▼
C_var
  │  select_instructions
  ▼
x86_var
  │  assign_homes
  ▼
x86_int
  │  patch_instructions
  ▼
x86_int
  │  prelude_and_conclusion
  ▼
x86_int program
```

The order matches the book. Each pass is summarized below with its
implementation location and current status.

## Pass status

| # | Pass | Implementation | Status |
|---|---|---|---|
| 1 | `uniquify` | `LVar.Exp.uniquify` — [`EociaLean/IR/LVar.lean`](../EociaLean/IR/LVar.lean) | ✅ done |
| 2 | `remove_complex_operands` | `Pass.removeComplexOperands` — [`EociaLean.lean`](../EociaLean.lean) | ⚠️ done, over-eager (see notes) |
| 3 | `explicate_control` | `Pass.explicateControl` / `Pass.explicateAssign` — [`EociaLean.lean`](../EociaLean.lean) | ⚠️ done, no labeled blocks (see notes) |
| 4 | `select_instructions` | `Pass.selectInstructions` — [`EociaLean.lean`](../EociaLean.lean) | ✅ done |
| 5 | `assign_homes` | `Pass.assignHomes` / `Pass.x86VarEliminateVar` — [`EociaLean.lean`](../EociaLean.lean) | ✅ done (stack only, naive) |
| 6 | `patch_instructions` | `Pass.patchInstructions` — [`EociaLean.lean`](../EociaLean.lean) | ✅ done |
| 7 | `prelude_and_conclusion` | `Pass.preludeAndConclusion` — [`EociaLean.lean`](../EociaLean.lean) | ⚠️ done, discards result (see notes) |

Legend: ✅ matches the book · ⚠️ implemented but diverges from the book · ❌ not done.

---

## 1. `uniquify` — ✅ done

Renames every `let`-bound variable to a fresh, globally unique name so later
passes never have to reason about shadowing.

- Implemented as `LVar.Exp.uniquify : Exp → StateM (Env × Nat) Exp`.
- Fresh names are generated as `%0`, `%1`, … from the `Nat` counter in the state.
- A helper `LVar.Exp.rebind` propagates the new name through the body.
- Has `#eval` regression checks in
  [`EociaLean/IR/LVar.lean`](../EociaLean/IR/LVar.lean) (including a shadowing
  case).

Output stays in `L_var`.

## 2. `remove_complex_operands` — ⚠️ done, over-eager

Flattens nested expressions into *monadic normal form* (`L_var^mon`): the
operands of primitive operations become **atoms** (an integer or a variable),
with any non-trivial sub-expression hoisted into a `let`.

- Implemented as `Pass.removeComplexOperands : LVar.Exp → StateM LVarMonState
  LVarMon.Exp`.
- Produces `LVarMon` (see [`languages.md`](languages.md)).

**Divergence from the book.** The book splits this into `rco_exp` and `rco_atom`
and only hoists *complex* (non-atomic) operands; atomic operands are left in
place. This implementation unconditionally allocates a fresh temporary for
*every* operand, so e.g. `(+ 1 2)` becomes
`(let ([t1 1]) (let ([t2 2]) (+ t1 t2)))`. The result is semantically correct
but not the minimal normal form the book describes, and it produces extra
`movq`s downstream. The `addvar` bookkeeping into the state environment is
currently written but never read.

**To match the book:** introduce an `rco_atom` that returns the operand
unchanged when it is already an atom, and only emits a binding otherwise.

## 3. `explicate_control` — ⚠️ done, no labeled blocks

Makes execution order explicit, turning the nested `let` structure into a flat
sequence of assignment statements ending in a `return` (`C_var`).

- Implemented as `Pass.explicateControl : LVarMon.Exp → CVar.Tail`, with the
  helper `Pass.explicateAssign` threading the continuation (`acc`) so that
  `let` bodies are emitted in the right order.

**Divergence from the book.** The book's `explicate_control` produces a `C_var`
*program* — a dictionary of labeled basic blocks with an entry block named
`start` — which sets up the multi-block CFG used from Chapter 4 onward. Here the
pass returns a single bare `CVar.Tail`; the `CVar.CVar` structure with a
`blocks` map (defined in [`../EociaLean/IR/CVar.lean`](../EociaLean/IR/CVar.lean))
is unused, and block labels are only introduced later in
`prelude_and_conclusion`. Equivalent for `L_var`'s single block, but it will
need to grow the block map before conditionals/loops can be added.

## 4. `select_instructions` — ✅ done

Translates each `C_var` statement and tail into x86 instructions that still use
variables as operands (`x86_var`).

- Implemented as `Pass.selectInstructions : CVar.Tail → List x86Var.Instr`, plus
  `Coe` instances that lower `C_var` atoms/ops/statements to `x86_var`.
- `read` lowers to `callq read_int`; `+`/`-`/unary `-` lower to the expected
  `movq` + `addq`/`subq`/`negq` sequences through `%rax`; `return` leaves the
  result in `%rax`.

> Note: the emitted `callq read_int` assumes the book's C runtime is linked — see
> the inconsistency flagged under pass 7.

## 5. `assign_homes` — ✅ done (naive, stack only)

Assigns every `x86_var` variable a concrete location, lowering `x86_var` to
`x86_int`.

- Implemented as `Pass.assignHomes : List x86Var.Instr → StateM x86Int.Frame
  (List x86Int.Instr)`, with `Pass.x86VarEliminateVar` mapping each variable to a
  stack slot `-8(%rbp)`, `-16(%rbp)`, … via the `Frame` state.
- `x86Int.Frame.frameSize` rounds the used stack space up to a multiple of 16
  (the `(n % 16) + n` formula is correct because slot offsets are always
  multiples of 8).

This is the Chapter 2 strategy: **all** variables go on the stack. The smarter
register allocator (graph coloring, liveness, interference) is **Chapter 3 and is
not implemented**.

## 6. `patch_instructions` — ✅ done

Repairs instructions that would have two memory operands, which x86 forbids, by
staging through `%rax`.

- Implemented as `Pass.patchInstructions : List x86Int.Instr → List
  x86Int.Instr`.
- Covers `addq`, `subq`, and `movq` with two `deref` operands; all other
  instructions pass through unchanged.

## 7. `prelude_and_conclusion` — ⚠️ done, discards result

Generates the program's entry/exit code and assembles the final labeled
`x86_int` program.

- Implemented as `Pass.preludeAndConclusion : Int → List x86Int.Instr →
  x86Int.Program`.
- Emits three blocks: `_start` (prelude → jump to `main`), `main` (the program
  body → jump to `conclusion`), and `conclusion`.
- The prelude/`allocate` pushes `%rbp`, sets up the frame pointer, and reserves
  the frame; the conclusion/`deallocate` tears it down. Both are skipped when the
  frame size is 0.

**Divergences from the book.**

1. **The result is discarded.** The book makes the program's result observable —
   `main` leaves it in `%rax` and the conclusion returns (`retq`) it to the
   linked C runtime, which surfaces/prints it. Here, `Pass.exit` overwrites
   `%rax`/`%rdi` and issues a raw Linux `sys_exit(0)` syscall, so the computed
   value is thrown away and the process always exits 0. There is no `print_int`.
2. **Inconsistent runtime model.** The freestanding `_start`/syscall entry point
   deliberately avoids the book's C runtime, yet `select_instructions` still
   emits `callq read_int`, which only resolves if that runtime is linked. The two
   choices need to be reconciled (either link the runtime and `retq`/print, or go
   fully freestanding and implement `read` via syscalls).

---

## Not yet done

### Within Chapter 2

- **End-to-end driver.** `Main.lean` is a stub. Needs a CLI that parses or
  constructs an `LVar.Program`, runs `Pass.compile`, and writes the rendered
  assembly to a `.s` file.
- **Make the result observable** (fix pass 7 item 1) and reconcile the runtime
  model (item 2).
- **Minimal `remove_complex_operands`** (`rco_atom`/`rco_exp`).
- **Labeled-block `explicate_control`** producing a real `C_var` program.
- **Tests per pass.** Only `uniquify` has checks today. The book tests each pass
  against an interpreter; a `C_var` interpreter and an x86 emulator are missing.
- **Type checker for `L_var`** (optional in the book's earlier editions).

### Later chapters (entirely future work)

| Chapter | Topic | Status |
|---|---|---|
| 3 | Register allocation (liveness, interference graph, coloring) | ❌ |
| 4 | `L_if` — Booleans and conditionals | ❌ |
| 5 | `L_while` — loops and dataflow | ❌ |
| 6 | `L_vec` — tuples and garbage collection | ❌ |
| 7 | `L_fun` — functions | ❌ |
| 8 | `L_lambda` — lambdas / closure conversion | ❌ |
| 9 | `L_dyn` — dynamic typing | ❌ |
| 10 | `L_grad` — gradual typing | ❌ |
| 11 | `L_poly` — generics | ❌ |
