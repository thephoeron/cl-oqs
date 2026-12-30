# States and operators

A space says how many basis vectors there are and what they mean. Its operators and vectors are plain
arrays, so you can also write them by hand.

| Space | Basis vector N |
| --- | --- |
| `(qubit)`, `(make-levels D)` | level N of a ladder, the lowest first |
| `(make-oscillator D)` | N quanta, with a cut-off at D - 1 |
| `(make-spin J)` | the z component J - N |
| `(make-product-space A B …)` | a basis vector of each factor, the last one fastest |

The order of the classes, with a line from each class up to the one that it is a kind of:

<!-- diagrams.lisp: spaces -->

![Hasse diagram of classes, the more general ones higher: levels, spin and product-space are kinds of hilbert-space; oscillator is a kind of levels](assets/images/hasse/spaces.svg)

<!-- end of spaces -->

```lisp
(make-spin 1)                         ; => #<SPIN of dimension 3>
(lowering-operator (qubit))           ; => #2A((0 1) (0 0))
(spin-operator (make-spin 1/2) :y)    ; => #2A((0 #C(0 -1/2)) (#C(0 1/2) 0))
(basis-vector (qubit) 1)              ; => #(0 1)
```

Operators with rational entries are rational. The lowering operator of an oscillator has roots of
integers, so from the third level on it is in floats.

## Systems of several parts

`operator-on` puts an operator on one factor of a product, or on several, and `partial-trace` forgets the
factors that it isn't given.

```lisp
(defparameter *space* (make-product-space (make-oscillator 3) (qubit)))
(basis-vector *space* '(1 0))         ; => #(0 0 1 0 0 0)

;; Z on the second factor
(operator-on *space* 1 (pauli-operator :z))
;; => #2A((1 0 0 0 0 0) (0 -1 0 0 0 0) (0 0 1 0 0 0) (0 0 0 -1 0 0) (0 0 0 0 1 0) (0 0 0 0 0 -1))

;; the mean number of quanta in the first factor
(expectation (number-operator (make-oscillator 3))
             (partial-trace (basis-vector *space* '(2 1)) *space* 0))  ; => 2
```

`operator-product`, `operator-combination` and `operator-adjoint` are the arithmetic, and `tensor-product`
is the Kronecker product of matrices or of vectors.

## How far apart two states are

```lisp
(state-entropy #2A((1/2 0) (0 1/2)))  ; => 1.0d0
(format nil "~,4F" (state-fidelity #(1 0) #(3/5 4/5)))    ; => "0.3600"
(format nil "~,4F" (trace-distance #(1 0) #(3/5 4/5)))    ; => "0.8000"
```

The entropy is in bits. The fidelity is the one that is 1 for equal states and, for two vectors, the
square of their inner product. Some authors call the root of it the fidelity.

## What isn't checked

A state should have the trace 1 and no negative eigenvalue. The solvers check that it is Hermitian and has
the right size, and take it as it is otherwise, since they are linear. `state-positive-p` tests the
eigenvalues.
