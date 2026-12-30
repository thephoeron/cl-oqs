# Systems that detectors watch

A jump of a generator sends something out, such as a photon. A detector that catches it learns about the system, and the state that
belongs to what it learned moves at random. `run-measurement` makes one such run, and returns what the detectors showed as well.

```lisp
(defparameter *atom*
  (make-lindblad-generator #2A((0 1) (1 0)) (list (cons 1 (lowering-operator (qubit))))))

(defparameter *run*
  (run-measurement *atom* #(1 0) '(1 2)
                   (list (make-detector :homodyne 0 :efficiency 9/10))
                   :step 1/200 :seed 7))
(length (measured-run-states *run*))                  ; => 2

;; what it showed: a number for each of the 400 steps
(defparameter *record* (measured-run-record *run*))
(array-dimensions (measurement-record-numbers *record*))          ; => (400 1)
```

## Detectors

`(make-detector kind jump)` watches the jump with that number, from 0 on, in the generator's list. With L the root of the rate times the
operator of the jump, E the `:efficiency` and P the `:phase`, in a step of the length D:

| `kind` | What it shows |
| --- | --- |
| `:homodyne` | √E ⟨e^(-iP) L + e^(iP) L\*⟩ D + W, with W a normal deviate of the variance D |
| `:heterodyne` | Two such numbers, at the phases P and P + π/2, with half of the light each |
| `:counter` | 1 when it clicks and 0 when it doesn't. A click has the probability E ⟨L\* L⟩ D |

A jump that nobody watches acts as in the master equation, and so does the light that a detector misses. With detectors that miss nothing on
every jump, a pure state stays pure.

## Records

The state after each step depends on the numbers that the detectors showed, and on nothing else that is random. So a record gives the states
again, to the last bit:

```lisp
(equalp (states-of-record *atom* #(1 0) *record* :times '(1 2))
        (measured-run-states *run*))                  ; => T
```

A record can come from elsewhere, an experiment for instance. `make-measurement-record` takes the detectors, the ends of the steps and an
array of numbers. This is what a counter means that has not clicked for a while:

```lisp
(defparameter *decay* (make-lindblad-generator nil (list (cons 1 (lowering-operator (qubit))))))
(defparameter *silence*
  (make-measurement-record (list (make-detector :counter 0))
                           (loop for k to 1000 collect (/ k 500))
                           (make-array '(1000 1) :initial-element 0)))

;; an atom that began half way up is now most likely down: e^-2 / (1 + e^-2) is left
(format nil "~,4F"
        (realpart (aref (first (states-of-record *decay* #(1 1) *silence*)) 1 1)))   ; => "0.1192"
```

## Many runs

`measurement-means` takes the means of observables over runs, with their standard errors. Whatever the detectors, these means estimate those
of the master equation, for which `evolve-means` is faster and exact. So it is a check on the steps, and shows how much single runs scatter.

## How good the states are

Time is cut into steps of at most `:step`, 1/100 unless you say otherwise. A step is that of Rouchon and Ralph (2015), with one more term
for the part without noise. Two things follow:

- **No state is wrong in kind.** Every step is a sum of terms A S A\*, so a state stays positive with the trace 1, for any step.
- **The states are off by about the step** times the rates and frequencies of the system. To see by how much, make the steps half as long: the
  error halves. The steps don't adapt, so `:step` has to be short beside the fastest rate and frequency.

When two counters click in the same step, the state follows the first of them in the list.

The random numbers come from `:seed` and `:run`, as for [trajectories](trajectories.md), so any run can be made again alone.
