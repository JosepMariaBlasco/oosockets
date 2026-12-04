# Bug report (draft) for ooRexx's tracker

**Title:** RAISE SYNTAX can raise 98.941 instead, or crash the interpreter: its RC and default ADDITIONAL array are not protected from garbage collection

**Version:** ooRexx 5.3.0 beta: r13704 and r13718, and trunk of 4 December 2026 (r13781 or later; `RaiseInstruction.cpp` unchanged since 3 December).

**Platforms:** Linux x86_64 and aarch64, macOS ARM and Intel, FreeBSD 14; any platform should show it.

## What happens

Rarely, a SYNTAX condition raised by

```rexx
raise syntax 48.900 array(someRoutine(), self~someMethod, ...)
```

does not arrive as 48.900 but as 98.941 ("Unknown error number specified on RAISE SYNTAX"). The "number" is some other value, such as `0.0`, `1.518` or `539778.356`, and the 98.941 condition's `additional[1]` is that value.

**How often:**
- Josep Maria Blasco measured about 50 in 7 million calls with 16 activities, and a few with a single activity.
- With the method guarded it is more frequent than unguarded.
- It shows up in ooSockets' test suite now and then (macOS ARM, FreeBSD).

## Reproduction

All three were run on Ubuntu 24.04 x86_64 with ooRexx 5.3.0 r13718, and again with a build of trunk of 4 December 2026. Trunk without the fix behaves the same.

**`raisegc.rex`** (attached; a single activity, no framework): an ARRAY item, or the DESCRIPTION, calls a routine that allocates enough for a garbage collection and then fills the freed memory with new numbers.
- **ARRAY:** 47 and 51 of 200 rounds arrived as 98.941 ("Unknown error number specified on RAISE SYNTAX; found "0.0"").
- **DESCRIPTION:** 98.941, a wrong ADDITIONAL (the number `19094` instead of an empty array), then a **segmentation fault**.

**`RAISE_GC.testGroup`** (attached, ooRexxUnit, for `ooRexx/base/keyword`): the same as test cases. Without the fix the run ends in a segmentation fault.

**`plain.rex`** (attached, by Josep Maria Blasco): 16 activities each raise `SYNTAX 48.900 ARRAY(...)`, the items calling a routine and a method.
- His measurements: 200,000 rounds each on Linux x86_64 gave 4 failures unguarded and 12 guarded.
- Here: 20,000 rounds each gave 1 on r13718; 200,000 rounds each gave 16 on trunk.

## Cause

`RexxInstructionRaise::execute` (`interpreter/instructions/RaiseInstruction.cpp`):

```cpp
if (instructionFlags[raise_syntax])
{
    _additional = new_array();                  // (1) only in a C++ local
    ...
    wholenumber_t msgNum = Interpreter::syntaxErrorNumber(rc, instructionFlags[raise_throw]);
    rc = new_integer(msgNum);                   // (2) only in a C++ local
}
...
_additional = new_array(count);                 // ARRAY form: pushed on the stack, safe
stack->push(_additional);
for (...)
    RexxObject *arg = (additional[i])->evaluate(context, stack);   // runs methods, routines: may collect
...
context->raiseExit(conditionName, rc, _description, _additional, _result, conditionobj);   // (2) used here
```

**What goes wrong:**
- The new `Integer` for the RC (2) is referenced only by the C++ local `rc`. It is not on the expression stack, and no `ProtectedObject` holds it.
- Evaluating the ARRAY items (or DESCRIPTION, RESULT) can run methods and routines, and so a garbage collection: in this activity, or in another one while this one waits at a method call.
- That collection frees the `Integer`, and the next allocation of the same size takes its memory.
- `raiseExit` then raises with whatever object is there now. The message number is unknown, so the result is 98.941 with that object's value.

**The default ADDITIONAL array (1)** has the same problem while DESCRIPTION and RESULT are evaluated (`RAISE SYNTAX n DESCRIPTION expr`). So does the array returned by `requestArray()`.

## Fix

**Verified** with a build of trunk of 4 December 2026 with the fix (Ubuntu 24.04 x86_64, gcc 13):

| Test | Trunk without the fix | Trunk with the fix |
|---|---|---|
| `raisegc.rex`, ARRAY, 200 rounds | 44 wrong | 0 wrong |
| `raisegc.rex`, DESCRIPTION, 200 rounds | wrong, then a segmentation fault | 0 wrong |
| `RAISE_GC.testGroup` | segmentation fault | 3 tests, 0 failures |
| `plain.rex` 200000 16 | 16 wrong | 0 wrong |
| `RAISE`, `THROW`, `CATCH`, `FINALLY`, `SIGNAL` test groups | | 36, 67, 162, 215, 35 tests, 0 failures |
| ooSockets' test groups (all 10) | | 291 tests, 0 failures |

The fix:

Hold them in `ProtectedObject`s for the whole method:
- `raise-gc-fix-crlf.patch` and `raise-gc-fix-lf.patch`, from the root of `main/trunk`;
- the complete file in `files/`.

```cpp
ProtectedObject protectedRc;
ProtectedObject protectedAdditional;
...
_additional = new_array();
protectedAdditional = _additional;
...
rc = new_integer(msgNum);
protectedRc = rc;
...
_additional = _additional->requestArray();
protectedAdditional = _additional;
```

**Worth a look while at it:** other instructions that keep a newly created object only in a C++ local while they evaluate further expressions.
