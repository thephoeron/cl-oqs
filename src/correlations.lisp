;;;; src/correlations.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Averages of operators at two times, and spectra, by the quantum regression theorem (Lax 1963):
;;;;
;;;;   <A(t) B(t + s) C(t)> = tr(B V(t + s, t)(C S(t) A)),
;;;;
;;;; where S(t) is the state and V(u, t) the evolution from the time t to u.  It holds for the same
;;;; systems as the master equation, those that forget what they have lost.

(in-package #:cl-oqs)

(defun %means-after (operator generator series matrix observable time delays method steps tolerance step-limit)
  "The traces of OBSERVABLE and what MATRIX, any float matrix at TIME, has become after each of DELAYS: a
vector.  SERIES is a function for that, as %MEANS-BY-SERIES makes it, or NIL.  Without it, Runge-Kutta steps follow the two Hermitian
parts of MATRIX one after the other, since rounding errors in a matrix that isn't Hermitian can grow."
  (let ((row (make-array (length delays) :initial-element 0))
        (times (loop for delay in delays collect (+ time delay))))
    (flet ((follow (matrix factor)
             (%propagate operator generator matrix time times
                         (lambda (number state)
                           (incf (aref row number) (* factor (trace-of-product observable state))))
                         method steps tolerance step-limit)))
      (cond (series
             (funcall series operator matrix time times tolerance step-limit
                      (lambda (number means) (setf (aref row number) (first means)))))
            ((member method '(:automatic :runge-kutta))
             (loop for (weight factor) in '((1/2 1) (#C(0 -1/2) #C(0 1)))
                   for part = (add-adjoint (scaled weight matrix))
                   unless (zerop (largest-entry part)) do (follow part factor)))
            (t (follow matrix 1))))
    row))

(defun two-time-means (generator state times delays a b c
                       &key (start 0) (method :automatic) steps (tolerance 1d-8) (step-limit 1000000))
  "The means <A(t) B(t + s) C(t)> for each t of TIMES and each s of DELAYS, lists that never fall, the
second without a negative member, when STATE at the time START evolves under GENERATOR: a fresh array of
complex numbers with a row for each time and a column for each delay.

A, B and C are square arrays.  With C the identity these are the means <A(t) B(t + s)>.  With an operator
V that takes a photon from the system, A = V*, B = V* V and C = V give the rate of finding one photon at t
and another at t + s, up to the square of the rate of the jump.

The other arguments are those of EVOLVE.  They hold for the evolution from START to each t, and again for
that from t on, which starts from C S(t) A for the state S(t)."
  (without-underflow
    (%check-generator 'two-time-means generator)
    (%check-options 'two-time-means :tolerance tolerance :steps steps :step-limit step-limit)
    (let* ((size (evolution-generator-dimension generator))
           (operators (loop for (name . array) in (list (cons 'a a) (cons 'b b) (cons 'c c))
                            collect (sparse-of (floating (%matrix 'two-time-means name array :dimension size)))))
           (delays (%check-delays 'two-time-means delays))
           (means (make-array (list (length times) (length delays)) :initial-element 0))
           (map (and (eq method :automatic) (%map-for-series generator)))
           (series (and map (%means-by-series map (list (cons (second operators) nil))))))
      (destructuring-bind (a b c) operators
        (%follow 'two-time-means generator state times
                 (let ((times (%check-times 'two-time-means times start)))
                   (lambda (number state)
                     (let ((row (%means-after 'two-time-means generator series (product c state a) b (nth number times)
                                              delays method steps tolerance step-limit)))
                       (dotimes (column (length row))
                         (setf (aref means number column) (coerce (aref row column) '(complex double-float)))))))
                 start method steps tolerance step-limit))
      means)))

(defun %check-delays (operator delays)
  "DELAYS in double-floats: a list that never falls and starts at 0 or later."
  (%check-list operator 'delays delays)
  (handler-case (%check-times operator delays 0)
    (argument-error () (%refuse operator 'delays delays "a list of times that never falls, from 0 on"))))

;;; ------------------------------------------------------------------
;;; Spectra
;;;
;;; With X the part of S A that has the trace 0, for the steady state S, the spectrum at the frequency W is
;;; twice the real part of the integral over s from 0 on of e^(i W s) tr(B e^(L s) X), which is that of
;;; -tr(B (L + i W)^-1 X).  L takes S to 0, so at W = 0 there would be no inverse.  Taking S times the
;;; trace from L moves that eigenvalue to -1 and changes nothing for X, whose trace is 0.

(defun %without-steady-part (matrix steady)
  "MATRIX, the dense matrix of a generator, less the map that takes each state to its trace times STEADY."
  (let ((size (matrix-rows steady)))
    (add-product (copy-of matrix) -1
                 (reshaped steady (* size size) 1)
                 (reshaped (identity-matrix size (exact-p steady)) 1 (* size size)))))

(defun %resolvent-trace (matrix frequency right observable)
  "tr(OBSERVABLE X) for the X with (MATRIX + i FREQUENCY) X = RIGHT, a column, or NIL when there is none."
  (let* ((entries (matrix-rows matrix)) (size (matrix-rows observable))
         (shifted (combination (list 1 (complex 0 frequency)) (list matrix (identity-matrix entries (exact-p matrix)))))
         (right (if (exact-p shifted) right (floating right)))
         (solution (solve (factorise shifted) right)))
    (and solution (trace-of-product observable (reshaped solution size size)))))

(defun %spectrum-by-elimination (generator time steady right observable)
  "A function of a frequency W, whose value is tr(OBSERVABLE X) for the X of the trace 0 with (L + i W) X = RIGHT, or NIL when there
is none, for L the dense matrix of GENERATOR at TIME, with the STEADY state."
  (let ((matrix (%without-steady-part (%superoperator generator time (evolution-generator-exact-p generator)) steady))
        (right (reshaped right (expt (matrix-rows right) 2) 1)))
    (lambda (frequency) (%resolvent-trace matrix frequency right observable))))

(defun %spectrum-by-factors (generator map time right observable)
  "The same by the factors of MAP, the HERMITIAN-MAP of GENERATOR at TIME."
  (let ((solution (resolvent map :size (%map-size generator map time))))
    (lambda (frequency)
      (let ((x (funcall solution frequency right)))
        (and x (trace-of-product observable x))))))

(defun emission-spectrum (generator operator frequencies &key (time nil))
  "The spectrum of the light that a system sends out in its steady state under GENERATOR through OPERATOR,
which takes a photon from it, such as a lowering operator: the values at the numbers in the list
FREQUENCIES, as a fresh vector, in rationals when GENERATOR, OPERATOR and the frequency are rational.

For V = OPERATOR the value at W is the integral over all s of e^(i W s) (<V*(0) V(s)> - |<V>|^2).  So the
integral of all values over W, divided by 2 pi, is <V* V> - |<V>|^2.  Times the rate of the jump it is the
number of photons in a unit of time.  Frequencies are in the frame of the Hamiltonian: when that is written
without the frequency of a laser, 0 is the laser.

What the system only scatters, |<V>|^2, is a line without width at the frequency 0, and is no part of the
values.  It is the second value.

A generator that changes in time is taken as it is at TIME."
  (without-underflow
    (%check-generator 'emission-spectrum generator)
    (%check-list 'emission-spectrum 'frequencies frequencies)
    (dolist (frequency frequencies) (%check-real 'emission-spectrum 'frequencies frequency))
    (let* ((size (evolution-generator-dimension generator))
           (observable (%matrix 'emission-spectrum 'operator operator :dimension size))
           (steady (matrix-of (%steady-state 'emission-spectrum generator time nil)))
           (taking (product steady (adjoint observable)))
           (amplitude (matrix-trace taking))
           (right (combination (list -1 amplitude) (list taking steady)))
           (time (or time 0))
           (exact (and (evolution-generator-exact-p generator) (exact-p right)))
           (map (unless (and exact (every #'rationalp frequencies)) (%hermitian-map generator time)))
           (by-factors (and map (%spectrum-by-factors generator map time right observable)))
           (by-elimination (when (or (null map) (and exact (some #'rationalp frequencies)))
                             (%spectrum-by-elimination generator time steady right observable)))
           (values (mapcar-tasks (lambda (frequency)
                                   (let ((value (funcall (if (and by-factors (not (and exact (rationalp frequency))))
                                                             by-factors
                                                             by-elimination)
                                                         frequency)))
                                     (unless value
                                       (%refuse 'emission-spectrum 'frequencies frequency
                                                "a frequency at which the system doesn't swing for ever"))
                                     (* 2 (realpart value))))
                                 ;; about what the factors take, and the elimination takes more
                                 frequencies (expt size 5))))
      (values (coerce values 'vector)
              (realpart (* amplitude (conjugate amplitude)))))))
