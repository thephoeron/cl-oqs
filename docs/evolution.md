# Evolution and steady states

```lisp
(defparameter *atom*
  (make-lindblad-generator #2A((0 1/2) (1/2 0))
                           (list (cons 1/10 (lowering-operator (qubit))))))

;; the chance of finding the atom in its upper level at three times
(defparameter *means*
  (evolve-means *atom* (basis-vector (qubit) 0) '(1 2 3) (list (number-operator (qubit)))))
(array-dimensions *means*)                   ; => (3 1)
(format nil "~,6F" (aref *means* 2 0))       ; => "0.886522"

;; the states themselves
(length (evolve *atom* #(1 0) '(1 2 3)))     ; => 3
```

`evolve-means` keeps no state, so it takes less memory. `evolution-matrix` gives the matrix of the whole
evolution between two times, and `evolution-channel` the [channel](channels.md).

## Which method to take

| `:method` | What it does | Take it for |
| --- | --- | --- |
| `:runge-kutta`, the default of `evolve` and `evolve-means` | Steps of order 5 that adapt to `:tolerance` (Dormand and Prince 1980). Works on the state alone | Most things. Memory for a few states |
| `:exponential`, the default of `evolution-matrix` | Three exponentials for each step, of order 4, without a commutator (Alvermann, Fehske and Littlewood 2012) | Channels, rates of very different sizes, a state that has to stay positive |
| `:two-exponentials` | Two for each step, of order 4 | The same with less work for each step, but larger errors |
| `:one-exponential` | One for each step, at its middle, of order 2 | Comparison |

The exponentials work on the matrix of the evolution, which has as many entries as the fourth power of the
dimension. That is a limit in practice at a dimension of about 20 to 30. When the generator is constant, or
constant between its breakpoints, they are exact and take no steps.

## What each guarantees

**Runge-Kutta steps** keep the trace and keep a state Hermitian. They don't keep it positive: a state with an
eigenvalue of 0 can get one that is negative by about the tolerance. The tolerance bounds the *estimated* error
of each step, as a part of the size of each entry, and not the error at the end, which is a sum over all steps. To
know the error at the end, solve again with a tolerance that is a hundred times smaller.

**Exponentials** of a generator in Lindblad form give a channel in every step, so states stay positive to
rounding. Without `:steps` the number of steps doubles until the result changes by less than the tolerance. The two
methods of order 4 mix the generator at several times with weights of which some are negative. If a rate changes
fast within a step, the mixture may not be a channel. The library tests each step whose mixture has a negative
rate, and takes the exponential at the middle, of order 2, where the test fails. The result is still a channel, and
only the order is lower there.

**A function with a jump** in time spoils both unless its times are in
[`:breakpoints`](generators.md#coefficients-that-change-in-time). A pulse that is much shorter than the time asked
for can be missed altogether, as in any adaptive solver. Name a time near it in `:breakpoints` then.

`:step-limit` stops a run that would take too long, with a `step-limit-reached`.

## Steady states

`steady-state` solves L(S) = 0 with the trace 1 by one elimination. For an exact generator it does so in
rationals.

```lisp
(steady-state *atom*)
;; => #2A((101/201 #C(0 10/201)) (#C(0 -10/201) 100/201)), NIL, NIL
```

There can be more than one steady state, and then the library picks none:

```lisp
(steady-state (make-lindblad-generator nil (list (cons 1 (pauli-operator :z)))))
;; signals SEVERAL-STEADY-STATES: STEADY-STATE: 2 independent states are steady, so there is no single one.
```

In floats the count of steady states is a judgement, since a system that relaxes very slowly looks almost like one
that has two. The second and third values are the smallest pivot that counted as different from 0 and the largest
that counted as 0. If they are close to each other, don't trust the count, or give rationals.

The matrix has as many entries as the fourth power of the dimension, so this too is for dimensions up to
about 30.
