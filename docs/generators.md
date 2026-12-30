# Generators

A state S changes as dS/dt = L(S), and a generator is L. For a system that forgets what it has lost to its
surroundings, L has the form of Lindblad, with a Hamiltonian H and *jumps*, each a rate R and an operator J:

> L(S) = -i (H S - S H) + the sum over all jumps of R (J S J\* - (J\*J S + S J\*J) / 2)

```lisp
;; an atom that decays at the rate 1/10, driven at the rate 1
(defparameter *atom*
  (make-lindblad-generator #2A((0 1/2) (1/2 0))
                           (list (cons 1/10 (lowering-operator (qubit))))))
*atom*  ; => #<LINDBLAD-GENERATOR of dimension 2, constant>
(evolution-generator-action *atom* #2A((0 0) (0 1)))  ; => #2A((1/10 #C(0 -1/2)) (#C(0 1/2) -1/10))
```

Rates are given apart from the operators and aren't absorbed in them as roots, so rational rates stay
rational.

## Coefficients that change in time

A Hamiltonian can be a list of terms, each a cons of a coefficient and a Hermitian array. A coefficient, and
a rate too, is a number or a function of the time that returns a real number.

```lisp
(defparameter *pulse*
  (make-lindblad-generator (cons (lambda (time) (exp (- (* time time)))) (pauli-operator :x))
                           nil))
(evolution-generator-time-dependence *pulse*)  ; => :SMOOTH
```

If a function jumps or has a kink, name the times in `:breakpoints`. Every solver ends a step there, and calls
the function only on the side that it is working on. If it is constant in between, say `:piecewise-constant
t`, and the exponentials are then exact.

```lisp
(defparameter *switched*
  (make-lindblad-generator (cons (lambda (time) (if (< time 1) 1 0)) (pauli-operator :x)) nil
                           :breakpoints '(1) :piecewise-constant t))
(evolution-generator-breakpoints *switched*)  ; => (1)
```

A rate may never be negative. For a function that is noticed when a solver first meets it, with a
`negative-rate`.

## From a matrix of coefficients

Physics often gives the dissipative part as a Hermitian matrix A over a set of operators F:

> the sum over i and j of A[i, j] (F_i S F_j\* - (F_j\* F_i S + S F_j\* F_i) / 2)

This generates channels exactly when A has no negative eigenvalue, given that the F are linearly independent
and have trace 0 (Gorini, Kossakowski and Sudarshan 1976; Lindblad 1976). `make-evolution-generator-from-coefficients`
tests that, in rationals when it can, and finds the jumps.

```lisp
(defparameter *up-and-down* (list (lowering-operator (qubit)) (raising-operator (qubit))))
(evolution-generator-jumps (make-evolution-generator-from-coefficients nil #2A((1/2 1/4) (1/4 1/2)) *up-and-down*))
;; => ((1/2 . #2A((0 1) (1/2 0))) (3/8 . #2A((0 0) (1 0))))

(make-evolution-generator-from-coefficients nil #2A((1/4 1/2) (1/2 1/4)) *up-and-down*)
;; signals NOT-POSITIVE: MAKE-EVOLUTION-GENERATOR-FROM-COEFFICIENTS: the matrix has a negative eigenvalue: a part of it has the weight -3/4.
```

One generator can be split into a Hamiltonian and jumps in many ways. `evolution-generators-equal-p` compares what two
generators do, and not how they are written.

## Exact arithmetic

A generator is exact when every coefficient, rate and matrix entry is rational. Its action, its matrix and its
[steady state](evolution.md#steady-states) are then computed without rounding.

```lisp
(evolution-generator-exact-p *atom*)  ; => T
(evolution-generator-matrix *atom*)
;; => #2A((0 #C(0 1/2) #C(0 -1/2) 1/10) (#C(0 1/2) -1/20 0 #C(0 -1/2)) (#C(0 -1/2) 0 -1/20 #C(0 1/2)) (0 #C(0 -1/2) #C(0 1/2) -1/10))
```

## A generator of your own

`evolution-generator` is the class of every linear map on states that can drive an evolution. A subclass needs only a
method on `evolution-generator-action`. Evolution and steady states then work, and what needs jumps, like trajectories and
channels, refuses it with an `unsupported-generator`.

```lisp
(defclass cooling (evolution-generator)
  ((target :initarg :target :reader cooling-target))
  (:documentation "Every state goes to the state TARGET at the rate 1."))

(defmethod evolution-generator-action ((generator cooling) state &optional (time 0))
  "The trace of STATE times the target, less STATE."
  (declare (ignore time))
  (operator-combination (list (+ (aref state 0 0) (aref state 1 1)) -1)
                        (list (cooling-target generator) state)))

(defparameter *cooling* (make-instance 'cooling :dimension 2 :target #2A((3/4 0) (0 1/4))))
(format nil "~,6F" (realpart (aref (steady-state *cooling*) 0 0)))  ; => "0.750000"
```

The order of the classes, with a line from each class up to the one that it is a kind of:

<!-- diagrams.lisp: generators -->

![Hasse diagram of classes, the more general ones higher: lindblad-generator and bloch-redfield-generator are kinds of evolution-generator](assets/images/hasse/generators.svg)

<!-- end of generators -->
