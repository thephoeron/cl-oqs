# Photon sources

A pulse of a laser turns an atom, or a quantum dot, to its upper level, and it sends out a photon. Now and then it
decays while the pulse still plays, is turned again, and sends out two. Dephasing makes the photons of two pulses differ. What
such a source is worth is said by three numbers, and `photon-pulse-figures` works them out from the pulse itself.

```lisp
(defparameter *lower* (lowering-operator (qubit)))

;; a Gaussian pulse of area pi around the time 2, with the standard deviation 1/10, on an atom that decays
;; at the rate 1 and loses coherence at the further rate 1/20
(defun half-rabi (time)
  (/ (* pi (exp (* -1/2 (expt (* 10 (- time 2)) 2)))) (* 2/10 (sqrt (* 2 pi)))))

(defparameter *dot*
  (make-lindblad-generator (cons 'half-rabi (pauli-operator :x))
                           (list (cons 1 *lower*) (cons 1/10 (number-operator (qubit))))))

(defparameter *figures*
  (multiple-value-list (photon-pulse-figures *dot* #(1 0) *lower* 0 20 :tolerance 1d-5)))
(format nil "~{~,3F~^ ~}" *figures*)      ; => "1.027 0.063 0.857"
```

They are:

- **the mean number of photons** in a pulse. `:rate` is the rate of the jump, times the part of the light that is
  collected;
- **g2**, the mean number of pairs over the square of the mean number: 0 for a single photon, 1 for laser light;
- **the overlap** of the photons of two such pulses.

The overlap less g2 is the raw visibility of Hong, Ou and Mandel's interference, for the light of any system: let two pulses meet on a
balanced beam splitter, and count how much rarer coincidences are than for light that doesn't interfere. For an atom that only
decays, at the rate R, and loses coherence at the further rate D, the overlap is R / (R + 2 D).

The integrals run over both times of a pair of photons, cut at the breakpoints of the generator. The number of panels is doubled until
no figure changes by more than `:tolerance`. Give an end so late that the light has gone. Nothing checks that.

## A source for cl-photonic

[cl-photonic](https://github.com/thephoeron/cl-photonic) computes what photons do in a network of beam splitters. Its
sources are described by four numbers, and `photon-source-arguments` finds those that match an emitter:

```lisp
(format nil "~{~S ~@?~^ ~}"
        (loop for (key value) on (apply #'photon-source-arguments *figures*) by #'cddr
              collect key collect (if (realp value) "~,3F" "~S") collect value))
; => ":MEAN-PHOTONS 1.027 :G2 0.063 :OVERLAP 0.857 :EXTRA-PHOTON :IDENTICAL"
```

In a program, hand the list on as it is:

```text
(apply #'cl-photonic:make-photon-source
       (apply #'photon-source-arguments *figures*))
```

A pulse there holds a main photon and at times an extra one, never more. `:extra-photon` says whether that one is like the
main photon, or can be told from it. In both cases the source that comes out has the same mean number, g2 and raw
visibility as the emitter. Not every light can be described so. Where it can't, a `no-such-source` says which number is at
fault, and nothing is cut to fit.
