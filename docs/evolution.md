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
| `:exponential-action` | The exponentials of `:two-exponentials`, applied to the state in a Krylov space of up to 24 matrices, without the matrix of the evolution | Rates of very different sizes in a system that is too large for `:exponential`; small tolerances |
| `:second-order-kraus`, `:kraus` | Steps of order 2 or 4 that are a sum of terms A S A\* ([Cao and Lu 2025](https://doi.org/10.1007/s10915-024-02707-x)) | A state that has to stay positive in a system that is too large for `:exponential` |

The last three are for `evolve` and `evolve-means` only.

The first three exponentials work on the matrix of the evolution, which has as many entries as the fourth power of the
dimension. That is a limit in practice at a dimension of about 20 to 30. When the generator is constant, or
constant between its breakpoints, they are exact and take no steps. Runge-Kutta steps and the last three methods hold only
matrices of the size of the state.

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

**The action of an exponential** has the error that its estimate allows, for which `:tolerance` is a sum over the steps. States
stay positive to that, not to rounding. A step whose mixture has a negative rate takes the exponential at the middle at once,
since the test needs the matrix that this method avoids.

**Steps in Kraus form** can't give a negative probability, however long the step is and whatever its error. The trace isn't
kept by the formula, so each step ends by dividing by it. Their price is work: one step of order 4 applies the jumps 14 times and dense propagators 29 times, so other
methods are faster where they do as well. Rates have to be 0 or more.

```lisp
(defparameter *long-steps*
  (evolve *atom* #(1 0) '(40) :method :kraus :steps 4))
(plusp (realpart (aref (first *long-steps*) 1 1)))   ; => T
```

**A function with a jump** in time spoils all of them unless its times are in
[`:breakpoints`](generators.md#coefficients-that-change-in-time). A pulse that is much shorter than the time asked
for can be missed altogether, as in any adaptive solver. Name a time near it in `:breakpoints` then.

`:step-limit` stops a run that would take too long, with a `step-limit-reached`.

## Steady states

`steady-state` solves L(S) = 0 with the trace 1. For an exact generator it does so in rationals.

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
that has two. The second value is about the slowest rate at which the system relaxes, and the third the largest rate that counted as 0. If they are
close to each other, don't trust the count, or give rationals. `:tolerance` says what counts as 0, as a part of the largest column sum of the generator's
matrix. Here the relaxation at about half of the atom's decay is far from any doubt:

```lisp
(multiple-value-bind (state slowest dropped)
    (steady-state (make-lindblad-generator (operator-combination '(1d0) (list (pauli-operator :x)))
                                           (list (cons 1 (lowering-operator (qubit))))))
  (list (type-of (realpart (aref state 0 0))) (< 1/10 slowest 1) (< dropped 1d-12)))   ; => (DOUBLE-FLOAT T T)
```

How large a system may be depends on the numbers and on the generator:

- **In floats, in Lindblad form,** the library factorises a sparse matrix. When each level touches only a few others, as in an oscillator or an atom in a
  cavity, a hundred levels take about a tenth of a second. Many parts that all touch each other fill the factors: a chain of six spins, with 64 levels, takes ten
  seconds or so.
- **In rationals, and for [other kinds of generator](generators.md#a-generator-of-your-own),** it eliminates a full matrix with as many entries as the fourth power of the dimension, so
  this is for up to about 30 levels. For other kinds of generator the second and third values are pivots of that elimination, which only hint at the rates.

### Larger systems

`steady-state-by-iteration` needs memory for about 130 states, or for `:dimension` and 30 more. It starts from a state that is nearly right, and improves on it in a
Krylov space (GMRES). It is in floats, and for generators in Lindblad form. The start comes from one of two ways, and the library picks it:

- Factors of the generator's sparse matrix without their small numbers, when these fit into that memory. About ten applications of the generator are enough then.
- What the losses alone do to a state, which can be undone quickly and in little memory. This is the way for chains of five spins and more, and for whatever the first
  way doesn't solve.

```lisp
(defparameter *space* (make-oscillator 40))
(defparameter *cavity*
  (make-lindblad-generator (operator-combination '(1 1) (list (raising-operator *space*) (lowering-operator *space*)))
                           (list (cons 1 (lowering-operator *space*)))))
(defparameter *light* (steady-state-by-iteration *cavity*))

;; a driven cavity with loss holds |2 i|^2 = 4 photons
(format nil "~,6F" (realpart (expectation (number-operator *space*) *light*)))   ; => "4.000000"
```

The second value is how fast the state still changes, and the third how often the generator was applied. Three things to know:

- It doesn't say whether there is another steady state. It returns one of them.
- When it can't reach the tolerance it signals a `not-converged`, and returns nothing. A larger `:dimension` can help.
- A small second value bounds the error only through the slowest rate at which the system relaxes. If something in the system
  decays at the rate g, an error can be about the second value over g.
