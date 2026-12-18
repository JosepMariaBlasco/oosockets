# Internationalized host names (R3)

`src/idna.h` converts a host name to its ASCII form (UTS #46, Punycode) and
back, with the Unicode data of `src/idna_data.h`, which
`scripts/make-idna-data.py` makes from Unicode's files. `run.sh` makes that
file again and runs Unicode's own tests on the conversion.

Unicode 18.0.0, 18/12/2026, Ubuntu 24.04, g++ 13 (also with
`-fsanitize=address,undefined`):

| Unicode's test | Cases | Failed |
|---|---|---|
| `IdnaTestV2.txt` (UTS #46) | 6,394 names | 0 |
| `NormalizationTest.txt` (NFC) | 20,171 lines | 0 |

Two more names of `IdnaTestV2.txt` cannot be written in UTF-8 (a surrogate
alone), and are skipped. Where ooSockets does not do what the tests' strictest
settings ask, as UTS #46 allows:

- hyphens at the ends of a label, or in its third and fourth place, are not
  errors (V2, V3: CheckHyphens is false, as in browsers; names in use have
  them);
- a name may end with the root's dot (A4_2).

1,500,000 random names (bytes, characters, `xn--` labels), under the same
sanitizers: no fault, and of the 152,579 that converted, each converts to
itself again, and goes to Unicode and back.

A new version of Unicode: run `run.sh`, then look at `git diff src/idna_data.h`.
