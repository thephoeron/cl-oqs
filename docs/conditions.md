# Conditions

Every error of the library is an `oqs-error`, and says which operator signalled it. A reader for each slot is
exported, and the [reference](reference.md#the-conditions) lists them.

```lisp
(handler-case (basis-vector (qubit) 2)
  (argument-error (condition)
    (list (oqs-condition-operator condition) (argument-error-value condition))))
;; => (BASIS-VECTOR 2)
```

The order of the classes, with a line from each class up to the one that it is a kind of:

```mermaid
graph BT
  oqs-error --> oqs-condition
  oqs-error --> error
  argument-error --> oqs-error
  dimension-mismatch --> oqs-error
  not-hermitian --> oqs-error
  negative-rate --> oqs-error
  not-traceless --> oqs-error
  not-positive --> oqs-error
  unsupported-generator --> oqs-error
  step-limit-reached --> oqs-error
  several-steady-states --> oqs-error
  no-steady-state --> oqs-error
  leaked-weight --> oqs-error
  no-such-source --> oqs-error
  not-converged --> oqs-error
  oqs-warning --> oqs-condition
  oqs-warning --> warning
  no-threads --> oqs-warning
```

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
| `no-threads` | A warning. This Lisp has no [threads](parallel.md) for the library, and the results are the same |
