# Public basic test cases

The following public examples use IEEE binary32 (`e = 8`, `m = 23`) and
round-to-nearest, ties-to-even. Operands and results are the packed 32-bit
`{sign, expo, mant}` values in hexadecimal. Flags are listed in the same order
as `FPException`: invalid, overflow, underflow, inexact.

| Case | Operand 1 | Operand 2 | Result | Flags `I O U X` |
|---|---:|---:|---:|:---:|
| Positive zeros | `00000000` | `00000000` | `00000000` | `0 0 0 0` |
| Negative zeros | `80000000` | `80000000` | `80000000` | `0 0 0 0` |
| Mixed-sign zeros | `00000000` | `80000000` | `00000000` | `0 0 0 0` |
| Zero identity (`+0 + -1.5`) | `00000000` | `BFC00000` | `BFC00000` | `0 0 0 0` |
| Ordinary exact (`1.5 + 2.25`) | `3FC00000` | `40100000` | `40700000` | `0 0 0 0` |
| Exact cancellation (`1 + -1`) | `3F800000` | `BF800000` | `00000000` | `0 0 0 0` |
| Exact subnormal addition | `00000001` | `00000001` | `00000002` | `0 0 0 0` |
| Exact subnormal-to-normal boundary | `007FFFFF` | `00000001` | `00800000` | `0 0 0 0` |
| Halfway tie rounds to even | `3F800000` | `33800000` | `3F800000` | `0 0 0 1` |
| Overflow | `7F7FFFFF` | `7F7FFFFF` | `7F800000` | `0 1 0 1` |
| Quiet NaN | `7FC12345` | `3F800000` | `7FC00000` | `0 0 0 0` |
| Signalling NaN | `7F800001` | `3F800000` | `7FC00000` | `1 0 0 0` |
| Opposite infinities | `7F800000` | `FF800000` | `7FC00000` | `1 0 0 0` |
| One infinity | `FF800000` | `3F800000` | `FF800000` | `0 0 0 0` |

`7FC00000` is the canonical quiet NaN required by this assignment. NumPy may
produce a different NaN payload or sign, so a raw NumPy NaN must be
canonicalized before comparison. NumPy also does not return the four exception
bits; those are checked using the explicit IEEE rules in the specification.

