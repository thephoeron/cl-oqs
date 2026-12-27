# Systems that touch a bath weakly

For a system in Lindblad form you name the jumps and their rates. Here you name less: the operator A through which the system touches its
surroundings, and the spectrum S of these. S(W) is the rate at which they take the energy W from the system, through an entry of A of the
size 1. For a negative W they give it the energy -W.

```lisp
;; a bath at the temperature 1/2, as strong as the energy
(defun bath (w)
  (if (zerop w) 1/20 (/ w 10 (- 1 (exp (* -2 w))))))

(defparameter *hamiltonian* #2A((0 1/5 0) (1/5 1 1/3) (0 1/3 5/2)))
(defparameter *touch* #2A((0 1 1/2) (1 0 1) (1/2 1 0)))

(defparameter *full* (make-bloch-redfield-generator *hamiltonian* (list (cons *touch* #'bath))))
(defparameter *secular* (make-secular-generator *hamiltonian* (list (cons *touch* #'bath))))

;; both end in the state that is in equilibrium with the bath
(format nil "~,6F" (realpart (aref (steady-state *full*) 0 0)))      ; => "0.848452"
(format nil "~,6F" (realpart (aref (steady-state *secular*) 0 0)))   ; => "0.848452"
```

A bath in equilibrium at the temperature T has S(-W) = e^(-W/T) S(W). Energies, temperatures and rates are in the unit of the Hamiltonian.

## Two generators

| | `make-bloch-redfield-generator` | `make-secular-generator` |
| --- | --- | --- |
| The equation | Bloch (1957) and Redfield (1957): second order in the coupling, for surroundings that forget at once | What is left when the parts that turn fast are dropped (Davies 1974) |
| Good when | The rates are small beside the energies and beside what the bath forgets with | Besides that, all differences of frequencies that aren't 0 are large beside the rates |
| Keeps states positive | No | Yes: it is a [Lindblad generator](generators.md), with a jump for each frequency |
| Evolution, means and steady states | Yes | Yes |
| Trajectories, detectors, channels, `:kraus` | Refused, with an `unsupported-generator` | Yes |

A state that gets a negative probability under the full equation is a fault of the approximation and not of the solver. Nothing warns of it:
ask `state-positive-p`.

```lisp
(defparameter *cold*
  (make-bloch-redfield-generator #2A((1/4 0) (0 -1/4))
                                 (list (cons (pauli-operator :x) (lambda (w) (if (plusp w) 1 0))))))
(values (state-positive-p (first (evolve *cold* (vector (cos 1.2d0) (sin 1.2d0)) '(1/5)))))    ; => NIL
```

## What isn't covered

- Hamiltonians that change in time.
- The small shifts of the energies that a bath causes. They are left out, as in most codes. Put them into the Hamiltonian if you know them.
- Two operators that touch the same bath, whose noise is then correlated. Each coupling has a bath of its own.
