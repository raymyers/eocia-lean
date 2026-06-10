# Intermediate languages

The compiler lowers the source language through a series of intermediate
representations, mirroring *Essentials of Compilation*. Each lives in its own
module under [`../EociaLean/IR/`](../EociaLean/IR/). This document is a quick
reference for what each IR contains and where it sits in the pipeline; for the
passes that connect them see [`passes.md`](passes.md).

## `L_int` — [`IR/LInt.lean`](../EociaLean/IR/LInt.lean)

The Chapter 1 source language: integer arithmetic only.

- `Exp` = `int` literal or a primitive `Op`.
- `Op` = `read`, `add`, `sub`, `neg`.
- Includes `interpret : Exp → IO Int` and a single-level partial evaluator
  (`evaluate`, with `peAdd`/`peSub`/`peNeg`). Predicates `leaf?`/`exp?` describe
  well-formedness.

## `L_var` — [`IR/LVar.lean`](../EociaLean/IR/LVar.lean)

The Chapter 2 source language: `L_int` plus variables and `let`.

- `Exp` = `int`, `var`, `let_`, or `op`; `Op` = `read`/`add`/`sub`/`neg`.
- Environment `Env = RBMap Var Exp`.
- Includes `interpret`, a partial evaluator (`evaluate`), `rebind`, and the
  `uniquify` pass (pass 1).
- Has `ToString` instances rendering the book's S-expression syntax.

## `L_var^mon` — [`IR/LVarMon.lean`](../EociaLean/IR/LVarMon.lean)

`L_var` in **monadic normal form**: operands of primitives must be atoms.

- `Atom` = `int` or `var`.
- `Op` operates on `Atom`s (not arbitrary `Exp`s).
- `Exp` = `atm`, `let_`, or `op`.
- Includes an `interpret`.
- Produced by `remove_complex_operands` (pass 2).

## `C_var` — [`IR/CVar.lean`](../EociaLean/IR/CVar.lean)

A flat, C-like intermediate language with explicit control flow.

- `Atom`/`Op`/`Exp` mirror `L_var^mon`'s atomic forms.
- `Stmt` = `assign`.
- `Tail` = `ret` or `seq` (a statement followed by a tail).
- Defines a `CVar` program structure with `blocks : RBMap Label Tail` — currently
  **unused** (see the `explicate_control` note in [`passes.md`](passes.md)).
- Produced by `explicate_control` (pass 3).

## `x86` (shared) — [`IR/x86.lean`](../EociaLean/IR/x86.lean)

Shared x86-64 definitions reused by the variable and integer x86 IRs.

- `Reg` — the 16 general-purpose registers.
- `Instr arg` — an instruction shell parameterized over its argument type
  (`addq`, `subq`, `negq`, `movq`, `pushq`, `popq`, `callq`, `jmp`, `syscall`,
  `retq`), with a `ToString` instance emitting AT&T syntax.
- `SysV.sys_exit` — the Linux `exit` syscall number.

## `x86_var` — [`IR/x86Var.lean`](../EociaLean/IR/x86Var.lean)

x86 whose operands may still be **variables** (before homes are assigned).

- `Arg` = `imm`, `reg`, `var`, or `deref`.
- `Instr = x86.Instr Arg`.
- Produced by `select_instructions` (pass 4).

## `x86_int` — [`IR/x86Int.lean`](../EociaLean/IR/x86Int.lean)

Concrete x86: every operand is an immediate, register, or stack reference.

- `Arg` = `imm`, `reg`, or `deref` (no `var`).
- `Frame` tracks variable→slot assignments and the current offset;
  `frameSize` rounds up to a 16-byte boundary.
- `Program` = a global label plus `blocks : RBMap Label Block`, with a
  `ToString` instance emitting a full assembly listing.
- Produced by `assign_homes` (pass 5) and refined by `patch_instructions` (pass
  6) and `prelude_and_conclusion` (pass 7).
