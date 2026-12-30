# Averages at two times, and spectra

What light tells about the system that sent it out is often a mean at two times: how the light at one moment goes with
that at another. The state at one time doesn't hold it. CL-OQS works it out by the quantum regression theorem: act on
the state at the first time, let the result evolve like a state, and take a mean of it at the second. That is right for the same
systems as the master equation itself, those whose surroundings forget at once.

## Means at two times

`two-time-means` returns the numbers ⟨A(t) B(t+s) C(t)⟩, with a row for each time t and a column for each delay s.

```lisp
(defparameter *lower* (lowering-operator (qubit)))
(defparameter *raise* (raising-operator (qubit)))
(defparameter *upper* (number-operator (qubit)))

;; an atom driven at the Rabi frequency 3, which decays at the rate 1
(defparameter *atom* (make-lindblad-generator #2A((0 3/2) (3/2 0)) (list (cons 1 *lower*))))
(defparameter *steady* (steady-state *atom*))

;; g2: how likely a second photon is, S after a first one, against two that come at random
(defparameter *pairs*
  (two-time-means *atom* *steady* '(0) '(0 1 20) *raise* *upper* *lower*))
(defparameter *excited* (realpart (aref *steady* 1 1)))
(loop for column below 3
      collect (format nil "~,3F" (/ (realpart (aref *pairs* 0 column)) (expt *excited* 2))))
; => ("0.000" "1.449" "1.000")
```

One atom can't send out two photons at once, so the first number is 0. For a mean of two operators only,
⟨A(t) B(t+s)⟩, give the identity as C. For ⟨A(t+s) C(t)⟩ give it as A.

## The spectrum of the light

`emission-spectrum` needs no evolution in time. It solves one linear system for each frequency, and in rationals when the
generator, the operator and the frequency are rational. For many frequencies, or more than a few levels, give the frequencies in floats: a
generator in Lindblad form then goes through sparse factors, which takes a small part of the time. This is Mollow's triplet at its three peaks, 0 being
the frequency of the laser:

```lisp
(emission-spectrum *atom* *lower* '(-3 0 3))      ; => #(9396/28823 7128/6859 9396/28823), 9/361
```

The second value is the light that the atom only scatters, |⟨σ₋⟩|². It is a line without width at 0, and the
values leave it out.

The integral of the values over all frequencies, divided by 2π, is ⟨V\*V⟩ - |⟨V⟩|² for the operator V. Times the rate of the jump, that
is how many photons come in a unit of time, without the scattered ones. When a system can swing for ever, there is no value at
the frequency of the swing, and an `argument-error` says so.
