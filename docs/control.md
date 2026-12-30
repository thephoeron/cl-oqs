# Control

What pulse makes a system do what is wanted? A **control problem** is a system, the parts of its Hamiltonian that a pulse can change, and
a **goal**. Two searches look for a pulse: one by the gradient, for pulses that are constant in many short slices (GRAPE), and one without
it, for sums of a few smooth functions (CRAB).

```lisp
;; a transmon with four levels, 300 MHz below the resonance from the second level on, in nanoseconds
(defparameter *levels* (make-oscillator 4))
(defparameter *a* (lowering-operator *levels*))
(defparameter *up* (raising-operator *levels*))

(defparameter *problem*
  (make-control-problem
   (operator-combination (list (* -0.3d0 pi)) (list (operator-product *up* *up* *a* *a*)))
   (list (operator-combination '(1/2 1/2) (list *a* *up*))
         (operator-combination '(#C(0 1/2) #C(0 -1/2)) (list *a* *up*)))
   (make-gate-goal (pauli-operator :x) :levels '(0 1))
   :bounds '(-2 . 2)))

;; a start: 20 slices in 10 ns, the first amplitude half a sine
(defparameter *start*
  (make-sliced-pulse 10 (let ((rows (make-array '(20 2) :initial-element 0)))
                          (dotimes (k 20 rows)
                            (setf (aref rows k 0) (* 0.49d0 (sin (/ (* pi (+ k 1/2)) 20))))))))

(defparameter *found* (multiple-value-list (optimise-slices *problem* *start*)))
(< (pulse-cost *problem* *start*) 1/10)   ; => T
(< (second *found*) 1d-9)                 ; => T
(getf (third *found*) :ended-by)          ; => :TARGET
```

The second value is the cost, here 1 less the average fidelity. It doesn't come from the search: the pulse is sent through the
[solvers](evolution.md) once more, as `pulse-cost` does for any pulse.

## Goals

| Goal | Cost |
| --- | --- |
| `(make-state-goal from to)` | 1 less the probability of the vector `to`, or half of the squared distance from the matrix `to` |
| `(make-gate-goal gate :levels list)` | 1 less the [average fidelity](channels.md) of the gate on those levels. What leaves them is lost |
| `(make-channel-goal channel :levels list)` | The squared distance of the Choi matrices, over 2 D² |

The order of the classes of goals and of pulses, with a line from each class up to the one that it is a kind of:

<!-- diagrams.lisp: control -->

![Hasse diagram of classes, the more general ones higher: state-goal, gate-goal and channel-goal are kinds of control-goal; sliced-pulse and function-pulse are kinds of pulse](assets/images/hasse/control.svg)

<!-- end of control -->

`:leakage-penalty` of `make-control-problem` adds the part of the time that the system spends off the levels, times that weight, to the
cost in a search. The reported cost is always without it.

## Two searches

**`optimise-slices`** improves a sliced pulse by the exact derivative of the cost with every amplitude, with or without jumps, and steps
of limited-memory BFGS inside the bounds. It is the one to try first. A real device smooths the slices, so check the
smoothed pulse as well.

**`optimise-functions`** looks for a few coefficients, by a variant of Nelder and Mead's simplex that can't stop short of a place where the
slope is 0. Give your own functions, or a number for as many random harmonics that vanish at both ends:

```lisp
(defparameter *half-turn*
  (make-control-problem nil (list (operator-combination '(1/2) (list (pauli-operator :x))))
                        (make-state-goal #(1 0) #(0 1))))

(defparameter *smooth*
  (multiple-value-list (optimise-functions *half-turn* 3 2 :seed 1 :starts 3 :size 2 :target 1d-8)))
(first *smooth*)                             ; => #<FUNCTION-PULSE of the duration 3.0d0>
(< (second *smooth*) 1d-7)                   ; => T
(pulse-amplitude (first *smooth*) 0 0)       ; => 0.0d0
(getf (third *smooth*) :seed)                ; => 1
```

With bounds, the sum of the functions is bent smoothly so that it never reaches them. The same seed finds the same pulse again. The property list has `:seed` and `:run`, the number of the start that led to it.

## What isn't promised

Both searches stop at a place where no small change helps. That is the best *found*, and not the best there is. Another start can lead
to a better one, so try several. A start where the slope is exactly 0, like a pulse of zeros for a gate that turns the qubit over, leads nowhere
at all, and is reported as `:flat`.

## The generator of a pulse

`pulse-generator` makes the generator of the system under a pulse, for every other solver:

```lisp
(defparameter *final*
  (first (evolve (pulse-generator *half-turn* (first *smooth*)) #(1 0) '(3))))
(format nil "~,4F" (realpart (aref *final* 1 1)))   ; => "1.0000"
```
