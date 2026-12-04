# Bug report (draft) for ooRexx's tracker

**Title:** RAISE SYNTAX n ARRAY(...) can raise 98.941 instead: the RC is not protected from garbage collection

**Version:** ooRexx 5.3.0 beta, trunk r13704 to r13781 at least (the code is unchanged in trunk of 3 December 2026).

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

- **`plain.rex`** (attached, by Josep Maria Blasco): 16 activities each raise `SYNTAX 48.900 ARRAY(...)` 200,000 times, the items calling a routine and a method. On Linux x86_64 it reported 4 failures unguarded and 12 guarded.
- **`RAISE_GC.testGroup`** (attached, ooRexxUnit) makes it likely in a single activity: an ARRAY item (or DESCRIPTION) calls a routine that allocates enough for a garbage collection, and then new numbers in the freed memory. *Written from the analysis below, not yet run.*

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
