;;;; benchmarks/problems.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The problems of the benchmark, which are also those of the comparison with other libraries.
;;;; benchmarks/README.md describes each in prose, with every parameter.  They were written from
;;;; the published parameters.  No code was copied.

(defpackage #:cl-oqs/benchmark
  (:use #:cl #:cl-oqs)
  (:export #:*problems*
           #:problem
           #:problem-name
           #:problem-sizes
           #:problem-release
           #:find-problem
           #:solve
           #:error-of
           #:standard-errors
           #:run-benchmark
           #:figures
           #:difference-from
           #:compare-with-figures))
(setf (documentation (find-package '#:cl-oqs/benchmark) t)
      "The problems on which CL-OQS is timed and compared with other libraries.")

(in-package #:cl-oqs/benchmark)

(defstruct problem
  "A problem of the benchmark: its NAME, the RELEASE that added it, the SIZES that are timed, and SOLVER, a
function of a size and a tolerance that returns a list of real numbers."
  (name "" :type string)
  (release "" :type string)
  (sizes '() :type list)
  (solver #'list :type function))

(defvar *problems* '()
  "The problems, in the order of the releases that added them.")

(defun add-problem (name release sizes solver)
  "Put the problem NAME of RELEASE, with SIZES and SOLVER, at its place in *PROBLEMS*, over any older one
of the name."
  (let ((new (make-problem :name name :release release :sizes sizes :solver solver))
        (old (position name *problems* :key #'problem-name :test #'string=)))
    (if old
        (setf (nth old *problems*) new)
        (setf *problems* (append *problems* (list new))))
    name))

(defun find-problem (name)
  "The problem called NAME."
  (or (find name *problems* :key #'problem-name :test #'string=)
      (error "There is no problem called ~A." name)))

(defun solve (name size tolerance)
  "The numbers of the problem called NAME at SIZE, with TOLERANCE: a list of double-floats."
  (mapcar (lambda (value) (float value 1d0)) (funcall (problem-solver (find-problem name)) size tolerance)))

(defun error-of (values expected)
  "The largest absolute difference between the lists of numbers VALUES and EXPECTED."
  (assert (= (length values) (length expected)))
  (loop for a in values for b in expected maximize (abs (- a b))))

(defun entries (array)
  "The entries of ARRAY row by row, as a list."
  (loop for i below (array-total-size array) collect (row-major-aref array i)))

(defun parts (array)
  "The real part and then the imaginary part of each entry of ARRAY, row by row, as a list."
  (loop for value in (entries array) collect (realpart value) collect (imagpart value)))

(defun whole-times ()
  "0, 1 and so on to 10."
  (loop for k to 10 collect k))

;;; ------------------------------------------------------------------
;;; A driven and damped cavity

(defun driven-cavity (size)
  "The generator, the first state and the photon number of the cavity with SIZE levels."
  (let* ((space (make-oscillator size)) (a (lowering-operator space)) (n (number-operator space)))
    (values (make-lindblad-generator (operator-combination '(1/5 3/2) (list n (operator-combination '(1 1) (list a (operator-adjoint a)))))
                                     (list (cons 1 a)))
            (coherent-vector space #C(0.3d0 -0.5d0))
            n)))

(add-problem "cavity" "0.1.0" '(8 20 40 80)
             (lambda (size tolerance)
               (multiple-value-bind (generator state n) (driven-cavity size)
                 (entries (evolve-means generator state (whole-times) (list n) :tolerance tolerance)))))

(add-problem "cavity-in-time" "0.1.0" '(8 20 40)
             (lambda (size tolerance)
               ;; the same cavity without the rotating frame, so that the Hamiltonian changes in time
               (let* ((space (make-oscillator size)) (a (lowering-operator space)) (up (operator-adjoint a))
                      (n (number-operator space)))
                 ;; A e^(2 I T) + UP e^(-2 I T), in Hermitian parts
                 (entries (evolve-means (make-lindblad-generator
                                         (list (cons 9/5 n)
                                               (cons (lambda (time) (* 3/2 (cos (* 2 (float time 1d0)))))
                                                     (operator-combination '(1 1) (list a up)))
                                               (cons (lambda (time) (* 3/2 (sin (* 2 (float time 1d0)))))
                                                     (operator-combination '(#C(0 1) #C(0 -1)) (list a up))))
                                         (list (cons 1 a)))
                                        (coherent-vector space #C(0.3d0 -0.5d0)) (whole-times) (list n)
                                        :tolerance tolerance)))))

;;; ------------------------------------------------------------------
;;; An atom in a warm cavity

(defun jaynes-cummings (levels)
  "The generator, the first state and the photon number of an atom in a cavity with LEVELS levels."
  (let* ((cavity (make-oscillator levels)) (space (make-product-space cavity (qubit)))
         (a (operator-on space 0 (lowering-operator cavity))) (up (operator-adjoint a))
         (n (operator-on space 0 (number-operator cavity)))
         (lower (operator-on space 1 (lowering-operator (qubit)))) (raise (operator-adjoint lower)))
    (values (make-lindblad-generator
             (operator-combination '(1 1/2 2 2)
                                   (list n (operator-combination '(-1) (list (operator-on space 1 (pauli-operator :z))))
                                         (operator-product up lower) (operator-product a raise)))
             (list (cons 7/8 a) (cons 3/8 up) (cons 1/10 lower)))
            (tensor-product (basis-vector cavity 0) (vector (sqrt 0.5d0) (sqrt 0.5d0)))
            n)))

(add-problem "jaynes-cummings" "0.1.0" '(4 10 20 40)
             (lambda (size tolerance)
               (multiple-value-bind (generator state n) (jaynes-cummings size)
                 (entries (evolve-means generator state (whole-times) (list n) :tolerance tolerance)))))

(add-problem "jaynes-cummings-steady" "0.1.0" '(5 10)
             (lambda (size tolerance)
               (declare (ignore tolerance))
               ;; the photon number, and the probability of no photon with the atom in either level
               (multiple-value-bind (generator state n) (jaynes-cummings size)
                 (declare (ignore state))
                 (let ((steady (steady-state generator)))
                   (list (realpart (expectation n steady))
                         (realpart (+ (aref steady 0 0) (aref steady 1 1))))))))

;;; ------------------------------------------------------------------
;;; A particle on a line

(defun particle (points)
  "The generator, the first state and the position of a particle on a line of POINTS points from -5 on, 10
over POINTS apart, with the momentum of a wave that repeats after 10."
  (let* ((step (/ 10d0 points)) (place (lambda (i) (+ -5 (* i step)))) (dp (/ (* 2 pi) 10))
         (x (make-array (list points points) :initial-element 0d0))
         (p (make-array (list points points) :initial-element 0d0)))
    (dotimes (i points)
      (setf (aref x i i) (funcall place i))
      (dotimes (j points)
        ;; the sum over all momenta q of q times e^(i q (x_i - x_j)) / POINTS
        (setf (aref p i j)
              (/ (loop for m below points
                       for q = (+ (- (/ pi step)) (* m dp))
                       sum (* q (cis (* q step (- i j)))))
                 points))))
    (dotimes (i points) (loop for j below i do (setf (aref p i j) (conjugate (aref p j i)))) (setf (aref p i i) (realpart (aref p i i))))
    (let ((state (make-array points)))
      (dotimes (i points)
        (let ((from (- (funcall place i) 0.3d0)))
          (setf (aref state i) (* (/ (sqrt step) (expt pi 0.25d0)) (exp (/ (* from from) -2)) (cis (* -0.2d0 from))))))
      (values (make-lindblad-generator (operator-combination '(1 2) (list (operator-product p p) (operator-product x x)))
                                       (list (cons 1 (operator-combination '(1 #C(0 1)) (list x p)))))
              state x))))

(add-problem "particle" "0.1.0" '(10 20 40)
             (lambda (size tolerance)
               (multiple-value-bind (generator state x) (particle size)
                 (entries (evolve-means generator state (whole-times) (list x) :tolerance tolerance)))))

;;; ------------------------------------------------------------------
;;; A driven oscillator that isn't harmonic

(defun driven-oscillator (size)
  "The generator, the first state and the photon number of the driven oscillator with SIZE levels."
  (let* ((space (make-oscillator size)) (a (lowering-operator space)) (up (operator-adjoint a)))
    (values (make-lindblad-generator
             (operator-combination '(1/10 1/40 2 2) (list (number-operator space) (operator-product up up a a) a up))
             (list (cons 6/5 a) (cons 1/5 up)))
            (basis-vector space 0)
            (number-operator space))))

(defun paper-times ()
  "A hundred times from 0 to 10, evenly spread."
  (loop for k below 100 collect (/ (* 10 k) 99)))

(add-problem "oscillator" "0.1.0" '(8 20 50)
             (lambda (size tolerance)
               (multiple-value-bind (generator state n) (driven-oscillator size)
                 (loop with means = (evolve-means generator state (paper-times) (list n) :tolerance tolerance)
                       for k from 0 below 100 by 11 collect (aref means k 0)))))

(add-problem "oscillator-steady" "0.1.0" '(10 20 100)
             (lambda (size tolerance)
               (declare (ignore tolerance))
               (multiple-value-bind (generator state n) (driven-oscillator size)
                 (declare (ignore state))
                 (let ((steady (steady-state generator)))
                   (list (realpart (expectation n steady)) (realpart (aref steady 0 0)))))))

(add-problem "oscillator-trajectories" "0.1.0" '(8 20 50)
             (lambda (size tolerance)
               ;; a hundred runs, as in the paper, so the numbers are good to their standard errors only
               (multiple-value-bind (generator state n) (driven-oscillator size)
                 (multiple-value-bind (means errors)
                     (trajectory-means generator state (paper-times) (list n) :runs 100 :tolerance tolerance)
                   (append (loop for k from 0 below 100 by 11 collect (aref means k 0))
                           (loop for k from 0 below 100 by 11 collect (aref errors k 0)))))))

(defun standard-errors (values)
  "The second half of VALUES, what SOLVE returns for a problem with trajectories."
  (nthcdr (floor (length values) 2) values))

;;; ------------------------------------------------------------------
;;; A gate with noise

(defun gate-generator ()
  "An atom that decays at the rate 1/100 and dephases, under a pulse that turns it by half a turn."
  (let ((width 4) (middle 10))
    (make-lindblad-generator
     (cons (lambda (time)
             (/ (* pi (exp (* -1/2 (expt (/ (- time middle) width) 2)))) (* 2 width (sqrt (* 2 pi)))))
           (pauli-operator :x))
     (list (cons 1/100 (lowering-operator (qubit))) (cons 3/200 #2A((0 0) (0 1)))))))

(add-problem "gate" "0.1.0" '(2)
             (lambda (size tolerance)
               (declare (ignore size))
               (let ((channel (evolution-channel (gate-generator) 0 20 :tolerance tolerance)))
                 (append (list (average-fidelity channel (pauli-operator :x))) (parts (quantum-channel-choi channel))))))

;;; ------------------------------------------------------------------
;;; Averages at two times, spectra, and a photon source

(add-problem "jaynes-cummings-pairs" "0.2.0" '(4 10 20)
             (lambda (size tolerance)
               (multiple-value-bind (generator state n) (jaynes-cummings size)
                 (let ((a (operator-on (make-product-space (make-oscillator size) (qubit)) 0 (lowering-operator (make-oscillator size)))))
                   (mapcar #'realpart (entries (two-time-means generator state '(1 2) '(0 1 2 3 4 5) (operator-adjoint a) n a
                                                               :tolerance tolerance)))))))

(add-problem "jaynes-cummings-spectrum" "0.2.0" '(3 8)
             (lambda (size tolerance)
               (declare (ignore tolerance))
               (let ((a (operator-on (make-product-space (make-oscillator size) (qubit)) 0 (lowering-operator (make-oscillator size)))))
                 (coerce (emission-spectrum (floating-jaynes-cummings size) a '(-4 -1 0 1 2 3 5)) 'list))))

(defun floating-jaynes-cummings (levels)
  "JAYNES-CUMMINGS with a rate in floats, since the linear systems in rationals would take long."
  (let ((generator (jaynes-cummings levels)))
    (make-lindblad-generator (evolution-generator-hamiltonian generator)
                             (loop for (rate . operator) in (evolution-generator-jumps generator) collect (cons (float rate 1d0) operator)))))

(defun excited-dot ()
  "An atom that decays at the rate 1 and dephases, under a pulse that turns it by half a turn around the time 2."
  (let ((width 0.25d0))
    (make-lindblad-generator
     (cons (lambda (time) (/ (* pi (exp (* -1/2 (expt (/ (- time 2) width) 2)))) (* 2 width (sqrt (* 2 pi)))))
           (pauli-operator :x))
     (list (cons 1 (lowering-operator (qubit))) (cons 1/10 #2A((0 0) (0 1)))))))

(add-problem "source" "0.2.0" '(2)
             (lambda (size tolerance)
               (declare (ignore size))
               (multiple-value-list (photon-pulse-figures (excited-dot) #(1 0) (lowering-operator (qubit)) 0 20 :tolerance tolerance))))

;;; ------------------------------------------------------------------
;;; A gate made of slices

(defun sliced-gate (levels)
  "The problem of a gate that turns the lower two of LEVELS of a transmon over, which decays, and a pulse for it that is not perfect."
  (let* ((space (make-oscillator levels)) (a (lowering-operator space)) (up (operator-adjoint a))
         (amplitudes (make-array '(20 2))))
    (dotimes (k 20)
      (setf (aref amplitudes k 0) (* 0.49d0 (sin (/ (* pi (+ k 1/2)) 20)))
            (aref amplitudes k 1) (* 0.1d0 (sin (/ (* pi (+ k 1/2)) 10)))))
    (values (make-control-problem (operator-combination (list (* -0.3d0 pi)) (list (operator-product up up a a)))
                                  (list (operator-combination '(1/2 1/2) (list a up)) (operator-combination '(#C(0 1/2) #C(0 -1/2)) (list a up)))
                                  (make-gate-goal (pauli-operator :x) :levels '(0 1)) :jumps (list (cons 1/1000 a)))
            (make-sliced-pulse 10 amplitudes))))

(add-problem "slices" "0.3.0" '(3 5)
             (lambda (size tolerance)
               (multiple-value-bind (problem pulse) (sliced-gate size)
                 (let ((state (first (evolve (pulse-generator problem pulse) (basis-vector (make-levels size) 0) '(10) :tolerance tolerance))))
                   (list (pulse-cost problem pulse :tolerance tolerance) (realpart (aref state 1 1)) (realpart (aref state 2 2)))))))

;;; ------------------------------------------------------------------
;;; Larger systems

(add-problem "jaynes-cummings-iterated" "0.4.0" '(5 10 25 50)
             (lambda (size tolerance)
               (multiple-value-bind (generator state n) (jaynes-cummings size)
                 (declare (ignore state))
                 (let ((steady (steady-state-by-iteration generator :tolerance (or tolerance 1d-10))))
                   (list (realpart (expectation n steady)) (realpart (+ (aref steady 0 0) (aref steady 1 1))))))))

(add-problem "oscillator-iterated" "0.9.0" '(20 100)
             (lambda (size tolerance)
               (multiple-value-bind (generator state n) (driven-oscillator size)
                 (declare (ignore state))
                 (let ((steady (steady-state-by-iteration generator :tolerance (or tolerance 1d-10))))
                   (list (realpart (expectation n steady)) (realpart (aref steady 0 0)))))))

(defun spin-chain (length)
  "The generator of LENGTH spins in a row, each of which falls to its lower level at the rate 1, the operator that tells whether the first is
up, and the product of Pauli's Z on the first two."
  (let ((space (apply #'make-product-space (loop repeat length collect (qubit)))))
    (flet ((on (place operator) (operator-on space place operator)))
      (let ((z (loop for k below length collect (on k (pauli-operator :z)))) (x (loop for k below length collect (on k (pauli-operator :x))))
            (lower (lowering-operator (qubit))))
        (values (make-lindblad-generator
                 (operator-combination (append (loop repeat (1- length) collect 1/2) (loop repeat length collect 3/4) (loop repeat length collect 1/5))
                                       (append (loop for (a b) on z when b collect (operator-product a b)) x z))
                 (loop for k below length collect (cons 1 (on k lower))))
                (on 0 (operator-product (operator-adjoint lower) lower))
                (operator-product (first z) (second z)))))))

(add-problem "chain-iterated" "0.9.0" '(3 6)
             (lambda (size tolerance)
               (multiple-value-bind (generator up both) (spin-chain size)
                 (let ((steady (steady-state-by-iteration generator :tolerance (or tolerance 1d-10))))
                   (list (realpart (expectation up steady)) (realpart (expectation both steady)))))))

(add-problem "oscillator-by-actions" "0.4.0" '(8 20 50)
             (lambda (size tolerance) (oscillator-means size :exponential-action tolerance)))

(add-problem "oscillator-by-kraus" "0.4.0" '(8)
             ;; the error of a state counts up to SIZE times in the number, so it is to be smaller
             (lambda (size tolerance) (oscillator-means size :kraus (/ tolerance size))))

(defun oscillator-means (size method tolerance)
  "What the problem \"oscillator\" asks for, by METHOD."
  (multiple-value-bind (generator state n) (driven-oscillator size)
    (entries (evolve-means generator state (loop for k from 0 below 100 by 11 collect (nth k (paper-times))) (list n) :method method :tolerance tolerance))))

;;; ------------------------------------------------------------------
;;; Systems that detectors watch, and systems in a bath

(add-problem "homodyne-trajectories" "0.6.0" '(6 12)
             (lambda (size tolerance)
               (declare (ignore tolerance))
               (let* ((space (make-oscillator size)) (a (lowering-operator space)) (n (number-operator space)))
                 (multiple-value-bind (means errors)
                     (measurement-means (make-lindblad-generator (operator-combination '(1/10 1/2 1/2) (list n a (raising-operator space)))
                                                                 (list (cons 1 a)))
                                        (basis-vector space 1) '(0 1/2 1 3/2 2) (list n)
                                        (list (make-detector :homodyne 0 :efficiency 3/4)) :runs 100 :step 1/100)
                   (append (entries means) (entries errors))))))

(defun warm-oscillator (size)
  "A nonlinear oscillator of SIZE levels that touches a bath of the temperature 1, whose spectrum goes with the energy: its
Bloch-Redfield generator, the state to start from and the number of photons."
  (let* ((space (make-oscillator size)) (n (number-operator space))
         (x (operator-combination '(1 1) (list (lowering-operator space) (raising-operator space)))))
    (values (make-bloch-redfield-generator
             (operator-combination '(1 1/10 1/5) (list n (operator-product n n) x))
             (list (cons x (lambda (w) (if (< (abs w) 1d-9) 1/10 (/ w 10 (- 1 (exp (- w)))))))))
            (basis-vector space 1) n)))

(add-problem "weak-coupling" "0.7.0" '(4 8 16)
             (lambda (size tolerance)
               (multiple-value-bind (generator state n) (warm-oscillator size)
                 (entries (evolve-means generator state (whole-times) (list n) :tolerance tolerance)))))
