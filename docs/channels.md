# Channels

A channel is what an evolution does to every state. This is how to get the noise of a whole gate, decay during the
pulse included, in the form that a circuit simulator takes.

```lisp
;; an atom that decays at the rate 1/100, under a pulse that should turn it over
(defparameter *atom*
  (make-lindblad-generator
   (cons (lambda (time)
           (/ (* pi (exp (* -1/2 (expt (/ (- time 10) 4) 2)))) (* 8 (sqrt (* 2 pi)))))
         (pauli-operator :x))
   (list (cons 1/100 (lowering-operator (qubit))))))

(defparameter *gate* (evolution-channel *atom* 0 20))
*gate*                                                               ; => #<QUANTUM-CHANNEL of dimension 2>
(format nil "~,4F" (average-fidelity *gate* (pauli-operator :x)))    ; => "0.9376"
```

## Forms

| Function | What it gives |
| --- | --- |
| `quantum-channel-matrix` | The matrix on the entries of a state, in row-major order |
| `quantum-channel-choi` | The Choi matrix, the sum of E(\|I⟩⟨J\|) ⊗ \|I⟩⟨J\|. It has no negative eigenvalue, and its trace is the dimension |
| `quantum-channel-kraus` | Conses (W . K), with the channel S → the sum of W K S K\* |

The weights W are apart from the matrices because their roots needn't be rational. `make-quantum-channel` takes such a list,
and `compose-channels` does one channel after another.

```lisp
(defparameter *flip* (make-quantum-channel '((9/10 . #2A((1 0) (0 1))) (1/10 . #2A((0 1) (1 0))))))
(apply-channel *flip* #(1 0))                         ; => #2A((9/10 0) (0 1/10))
(quantum-channel-kraus (compose-channels *flip* *flip*))      ; => ((41/50 . #2A((1 0) (0 1))) (9/50 . #2A((0 1) (1 0))))
(average-fidelity *flip* #2A((1 0) (0 1)))            ; => 14/15
```

`average-fidelity` is the mean over all pure states, and `process-fidelity` compares Choi matrices. For a gate on a
space of dimension D that loses nothing, the first is (D F + 1) / (D + 1) for the second, F (Nielsen 2002).

## Exact channels

A simulator in exact arithmetic, like [open-blackfire](https://github.com/thephoeron/open-blackfire), needs weights
and matrices in rationals whose sum of W K\*K is *exactly* 1. `exact-channel` makes them.

```lisp
(defparameter *exact* (multiple-value-list (exact-channel *gate* :bits 20)))
(length (first *exact*))                   ; => 6
(every (lambda (pair) (rationalp (car pair))) (first *exact*))  ; => T
(rationalp (second *exact*))               ; => T
(< (third *exact*) 1d-5)                   ; => T
```

The list goes into `blackfire/register:make-quantum-operation` as it is. The other values are a bound on the
probability of what was added to repair the sum, a bound on the distance from the channel in floats, and the weight that
leaves. The distance is the sum of the absolute values of the eigenvalues of the difference, for any state, also one of a
larger system that the channel acts on a part of.

*So the result is exactly a channel, and only close to the physical one.* The bound counts what the rounding did. It
doesn't count the error of the evolution, which `:tolerance` of `evolution-channel` sets, or how well your generator
describes the system.

## Leakage

A transmon has more than two levels, and a pulse can leave some weight outside the qubit. With `:levels`, both
`restrict-channel` and `exact-channel` take only some of the levels. If more than a small tolerance leaks out of them, you
have to say what becomes of it:

- `:lost` drops it. The sum of W K\*K is then less than 1, and open-blackfire counts the rest as runs that don't
  count. That is right when a leak is noticed.
- The number of a level returns it there. That is right for a readout that takes the outer levels for that one.

```lisp
(defparameter *leaky*
  (make-quantum-channel (list (cons 24/25 (identity-operator (make-levels 3)))
                              (cons 1/25 #2A((1 0 0) (0 0 1) (0 1 0))))))
(exact-channel *leaky* :levels '(0 1))
;; signals LEAKED-WEIGHT: EXACT-CHANNEL: a state leaves the levels with a probability of up to 0.04d0, and at most 1.0d-9 is accepted without saying what becomes of it. Give :LEAKAGE :LOST when such a run is noticed and doesn't count, or the level that it is taken for.
(first (multiple-value-list (exact-channel *leaky* :levels '(0 1) :leakage :lost)))
;; => ((1 . #2A((1 0) (0 24/25))) (24/625 . #2A((0 0) (0 1))))
```

Neither follows a leaked qubit into the next gate. No channel on two levels can.

## A channel for qvm

Rigetti's [qvm](https://github.com/quil-lang/qvm) takes Kraus matrices in floats without weights, so the root of each
weight goes into its matrix. qvm keeps matrices as MAGICL objects. This makes the list of arrays:

```lisp
(defun kraus-with-roots (channel)
  "The Kraus matrices of CHANNEL in double-floats, with the sum of K* K equal to 1 to rounding."
  (loop for (weight . matrix) in (quantum-channel-kraus channel)
        collect (operator-combination (list (sqrt (float weight 1d0))) (list matrix))))
(length (kraus-with-roots *gate*))  ; => 4
```
