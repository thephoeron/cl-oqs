# Conditions

Every error of the library is an `oqs-error`, and says which operator signalled it. A reader for each slot is
exported, and the [reference](reference.md#the-conditions) lists them.

```lisp
(handler-case (basis-vector (qubit) 2)
  (argument-error (condition)
    (list (oqs-condition-operator condition) (argument-error-value condition))))
;; => (BASIS-VECTOR 2)
```

The order of the classes, with a line from each class up to the one that it is a kind of. The classes `error` and `warning`, in gray, are Common Lisp's own:

<!-- diagrams.lisp: conditions -->

![Hasse diagram of classes, the more general ones higher: oqs-error is a kind of error; oqs-error and oqs-warning are kinds of oqs-condition; oqs-warning is a kind of warning; argument-error, dimension-mismatch, not-hermitian, negative-rate, not-traceless, not-positive, unsupported-generator, step-limit-reached, several-steady-states, no-steady-state, leaked-weight, no-such-source and not-converged are kinds of oqs-error; no-fused-multiply-add and no-threads are kinds of oqs-warning](assets/images/hasse/conditions.svg)

<!-- end of conditions -->

| Condition | What to do about it |
| --- | --- |
| `argument-error`, `dimension-mismatch` | An argument is wrong. The report names it |
| `not-hermitian` | A Hamiltonian, a state or an observable has to be its own adjoint |
| `negative-rate` | Rates can't be negative. The report has the time for one that is a function |
| `not-traceless`, `not-positive` | The matrix of coefficients or its operators don't make a generator of channels |
| `unsupported-generator` | The operator needs jumps, and the generator isn't in Lindblad form |
| `step-limit-reached` | Raise `:step-limit`, ask for a larger tolerance, or take exponentials for a stiff problem |
| `several-steady-states` | The start decides where the system ends. Evolve it instead |
| `no-steady-state` | The `:tolerance` is too small for floats |
| `leaked-weight` | Say what becomes of [what leaks](channels.md#leakage) |
| `no-such-source` | The light has more in it than a main photon and one extra. Use the [figures](sources.md) themselves |
| `not-converged` | Give a larger `:dimension` or `:limit`, or a larger tolerance |
| `no-fused-multiply-add` | A warning. `*fused-multiply-add*` is true, and the processor or this Lisp has no [such instruction](speed.md#fused-multiply-add). The results are those without it |
| `no-threads` | A warning. This Lisp has no [threads](parallel.md) for the library, and the results are the same |
