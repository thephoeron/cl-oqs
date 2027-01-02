;;;; tests/large-steps.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

(defparameter *large-methods* '(:exponential-action :kraus :second-order-kraus)
  "The methods that need no matrix on states.")

(defun fed-cavity (levels)
  "A cavity of so many LEVELS with the drive 1/2 and a loss at the rate 1, and its space."
  (let* ((space (make-oscillator levels)) (a (lowering-operator space)))
    (values (make-lindblad-generator (plain-sum 1/2 a 1/2 (raising-operator space)) (list (cons 1 a))) space)))

(defun final (generator state time &rest options)
  "The state at TIME."
  (first (apply #'evolve generator state (list time) options)))

(defun apart (a b)
  "The largest difference of the entries of A and B."
  (loop for i below (array-total-size a) maximize (abs (- (row-major-aref a i) (row-major-aref b i)))))

(deftest one-state-by-every-method
    (:suite large-steps :claim "The methods for larger systems agree with the others, for generators that are constant, that jump, and that change all the time")
  (let ((steps (make-lindblad-generator (cons (lambda (time) (if (< 1/3 time 1) 2 0)) (pauli-operator :x)) (list (cons 1/2 *lower*))
                                        :breakpoints '(1/3 1) :piecewise-constant t)))
    (loop for (generator state) in (list (list (driven-atom 2) #(1 0)) (list (pulsed-atom) #(1 0)) (list steps #2A((1/2 1/4) (1/4 1/2)))
                                         (list (pulsed-atom (lambda (time) (expt (sin (* 5 time)) 2))) #(0 1))
                                         (list (fed-cavity 7) (vector 0 1 0 0 0 0 0)))
          for expected = (evolve generator state '(1/2 1/2 2) :tolerance 1d-11)
          do (dolist (method *large-methods*)
               (let ((tolerance (if (eq method :second-order-kraus) 1d-5 1d-8)))
                 (loop for a in expected for b in (evolve generator state '(1/2 1/2 2) :method method :tolerance tolerance)
                       do (expect (< (apart a b) (* 5 tolerance)) (format nil "~S" method))))))))

(deftest orders-of-the-large-steps
    (:suite large-steps :claim "The error of the steps goes as the length to the fourth power, or to the second, also for generators that change in time")
  (let ((g (pulsed-atom (lambda (time) (+ 1 (sin time))))))
    (flet ((order (method steps)
             (let ((best (final g #(1 0) 2 :tolerance 1d-12)))
               (log (/ (apart best (final g #(1 0) 2 :method method :steps steps :tolerance 1d-12))
                       (apart best (final g #(1 0) 2 :method method :steps (* 2 steps) :tolerance 1d-12)))
                    2))))
      (dolist (steps '(8 16))
        (expect (< 3.5d0 (order :exponential-action steps) 4.5d0))
        (expect (< 3.5d0 (order :kraus steps) 4.6d0))
        (expect (< 1.7d0 (order :second-order-kraus steps) 2.4d0))))))

(deftest states-of-kraus-steps
    (:suite large-steps :trials 12 :claim "Steps in Kraus form keep a state positive with the trace 1 after many steps, and however long the steps are")
  (with-factors ((seed (integers 0 *seeds*)) (steps (one-of '(1 2 40))) (method (one-of '(:kraus :second-order-kraus))) (time (one-of '(1 9))))
    (let ((prng (make-prng seed)))
      (loop for (generator size) in (list (list (hasty-atom) 2) (list (fed-cavity 5) 5))
            do (let ((state (final generator (drawn-state prng size) time :method method :steps steps)))
                 (expect (close-p 1 (plain-trace state) 1d-12))
                 (expect (state-positive-p state :tolerance 1d-13)))))))

(deftest a-stiff-system
    (:suite large-steps :claim "A rate a thousand times faster than the rest doesn't make the steps shorter once its work is done")
  (let* ((space (make-levels 3)) (g (make-lindblad-generator (plain-sum 1/2 (transition-operator space 0 1) 1/2 (transition-operator space 1 0))
                                                             (list (cons 1000 (transition-operator space 0 2)) (cons 1/10 (transition-operator space 0 1))))))
    (dolist (method '(:exponential-action :kraus))
      (expect (< (apart (final g #(1 0 0) 3 :tolerance 1d-10) (final g #(1 0 0) 3 :method method :tolerance 1d-8 :step-limit 1000)) 1d-7)))))

(deftest a-rate-that-comes-and-goes
    (:suite large-steps :claim "Where the mixed rates of a step would be negative the step takes the exponential at the middle, and the result is right")
  (let ((g (hasty-atom)))
    (expect-equal nil (nth-value 1 (cl-oqs::%mixed-action g '(0.7d0 1d0) '(1 -1/10))))
    (expect (nth-value 1 (cl-oqs::%mixed-action g '(0.7d0 1d0) '(-1/10 1))))
    (expect (< (apart (final g #(0 1) 2 :tolerance 1d-10) (final g #(0 1) 2 :method :exponential-action :tolerance 1d-7)) 2d-6))))

(deftest generators-of-any-kind
    (:suite large-steps :claim "A generator that isn't in Lindblad form takes the action of an exponential, and no steps in Kraus form")
  (let ((g (make-instance 'plain-generator :dimension 2 :hamiltonian (plain-sum 1/2 (pauli-operator :x)) :jumps (list (cons 1 *lower*)))))
    (expect (< (apart (final (driven-atom 1) #(1 0) 1 :tolerance 1d-11) (final g #(1 0) 1 :method :exponential-action)) 1d-7))
    (expect-signals unsupported-generator (final g #(1 0) 1 :method :kraus))
    (expect-signals unsupported-generator (steady-state-by-iteration g))
    (expect-signals argument-error (two-time-means g #(1 0) '(1) '(1) *lower* *lower* *lower* :method :kraus))))

(deftest steady-states-by-iteration
    (:suite large-steps :claim "The iteration finds the steady state that elimination finds, for losses, drives and dark states, and reports the rate that is left")
  (loop for generator in (list (driven-atom 3) (fed-cavity 8) (make-lindblad-generator nil (list (cons 1 (lowering-operator (make-oscillator 6)))))
                               (cl-oqs/benchmark::driven-oscillator 12))
        do (multiple-value-bind (state rate count) (steady-state-by-iteration generator)
             (expect (< (apart (steady-state generator) state) 1d-8))
             (expect (close-p 1 (plain-trace state) 1d-13))
             (expect (<= 1 count 150))
             (let ((change (evolution-generator-action generator state)))
               (expect (close-p rate (sqrt (loop for i below (array-total-size change) sum (expt (abs (row-major-aref change i)) 2))) 1d-12)))))
  ;; a rate that is far from 0 is reported as it is
  (multiple-value-bind (state rate) (steady-state-by-iteration (fed-cavity 9) :tolerance 1d-2 :dimension 1)
    (let ((change (evolution-generator-action (fed-cavity 9) state)))
      (expect (< 1d-7 rate))
      (expect (close-p rate (sqrt (loop for i below (array-total-size change) sum (expt (abs (row-major-aref change i)) 2))) 1d-12))))
  ;; at one time of a generator that changes
  (let ((g (pulsed-atom)))
    (expect (< (apart (steady-state g :time 1) (steady-state-by-iteration g :time 1)) 1d-8))
    (expect-signals argument-error (steady-state-by-iteration g))))

(deftest losses-undone
    (:suite large-steps :trials 10 :claim "What the losses do to a state is undone to a hundredth, but for a small shift")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (n (1+ (prng-below prng 6))) (lost (plain-sum 1 (drawn-positive prng n n) 1/7 (plain-identity n)))
           (loss (plain-sum #C(0 -1) (drawn-hermitian prng n :floats t) -1/2 lost)) (y (drawn-hermitian prng n :floats t))
           (shift (/ (cl-oqs/matrices:one-norm (dense loss)) 5000))
           (x (back (funcall (cl-oqs::%loss-inverse (dense (plain-sum 1 loss 1d-9 (plain-identity n)))) (dense y)))))
      (expect (close-p (plain-sum 1 (plain-product loss x) 1 (plain-product x (plain-adjoint loss)) (- shift) x) y
                       (* 3d-2 (max 1 (largest y))))))))

(deftest two-ways-to-iterate
    (:suite large-steps :claim "Both ways of the iteration lead to one state, and the one with factors is taken when they fit into the memory that is promised")
  (dolist (generator (list (fed-cavity 12) (cl-oqs/benchmark::driven-oscillator 14) (cl-oqs/benchmark::jaynes-cummings 5)))
    (let* ((d (evolution-generator-dimension generator)) (loss (cl-oqs::%loss-matrix generator 0)) (action (cl-oqs::%action generator nil))
           (goal (* 1d-11 (cl-oqs/matrices:one-norm loss))))
      (flet ((by-factors (dimension) (cl-oqs::%iterate-from-factors generator 0 goal dimension 5000)))
        (multiple-value-bind (state count) (by-factors 100)
          (multiple-value-bind (other others) (cl-oqs::%iterate-from-losses generator loss (lambda (state) (funcall action 0 (cl-oqs/matrices:zero-like state) state)) goal 100 5000)
            (expect (< (apart (back state) (back other)) 1d-9))
            (expect (< 1 count (min 15 others))))
          (expect (< (apart (back state) (steady-state generator)) 1d-9))
          ;; the symmetry of the atom in a cavity makes the iteration needless
          (expect-equal (if (= 10 d) 1 count) (nth-value 2 (steady-state-by-iteration generator :tolerance 1d-11))))
        ;; the way to the matrix of the generator needs more than 20 states
        (expect-equal nil (by-factors 20))
        (unless (= 10 d) (expect (< 15 (nth-value 2 (steady-state-by-iteration generator :tolerance 1d-11 :dimension 20))))))
      (expect-equal (* d d) (array-total-size (steady-state-by-iteration generator)))))
  ;; with two steady states there are no factors, or bad ones, and any of the states will do
  (multiple-value-bind (state rate) (steady-state-by-iteration (make-lindblad-generator (plain-sum 0.3d0 (pauli-operator :z)) (list (cons 1 (pauli-operator :z)))))
    (expect (close-p 1 (plain-trace state) 1d-13))
    (expect (< rate 1d-9)))
  ;; and when nothing happens at all, any state is steady
  (expect-values (list (plain-sum 0.5d0 (plain-identity 2)) 0d0 0) (steady-state-by-iteration (make-lindblad-generator #2A((0 0) (0 0)) '())) :test #'equalp))

(deftest steady-states-from-nothing
    (:suite large-steps :claim "For systems of many small parts the applications of the generator alone lead to the steady state, whose matrix is its own adjoint, and for ladders of levels they aren't tried")
  (flet ((from-nothing (generator tolerance limit)
           (let ((loss (cl-oqs::%loss-matrix generator 0)))
             (cl-oqs::%iterate-from-nothing generator loss 0 (* tolerance (cl-oqs/matrices:one-norm loss)) limit))))
    (dolist (length '(3 4))
      ;; in floats, since a direct solution in rationals takes long
      (let* ((chain (cl-oqs/benchmark::spin-chain length))
             (generator (make-lindblad-generator (in-floats (evolution-generator-hamiltonian chain)) (evolution-generator-jumps chain))))
        (multiple-value-bind (state count) (from-nothing generator 1d-11 5000)
          (expect (< 20 count 400))
          (expect (close-p (back state) (steady-state generator) 1d-9))
          (expect (zerop (distance (back state) (plain-adjoint (back state)))))
          (multiple-value-bind (same rate steps) (steady-state-by-iteration generator :tolerance 1d-11)
            (expect (close-p same (back state) 1d-13))
            (expect (plusp rate))
            (expect-equal count steps)))
        ;; what led nowhere is counted
        (multiple-value-bind (state count) (from-nothing generator 1d-11 10)
          (expect-equal nil state)
          (expect (<= 10 count 14)))))
    (expect-equal nil (from-nothing (fed-cavity 12) 1d-10 5000))
    (expect-equal nil (from-nothing (cl-oqs/benchmark::jaynes-cummings 10) 1d-10 5000)))
  (flet ((front (array) (call 'widest-front (list (sparse array)))))
    (expect-equal 1 (front (plain-identity 5)))
    (expect-equal 1 (front (table 5 5 (lambda (i j) (if (= i (1+ j)) 1 0)))))
    (expect-equal 4 (front (table 5 5 (lambda (i j) (if (zerop i) j 0)))))
    (expect-equal 2 (front (table 5 5 (lambda (i j) (if (= i (floor (1- j) 2)) 1 0)))))))

(defun warm-cavity-and-atom (levels drive)
  "An atom in a warm cavity of LEVELS levels, which keeps their number of excitations but for the jumps, and with a DRIVE that doesn't."
  (let* ((cavity (make-oscillator levels)) (space (make-product-space cavity (qubit))) (a (operator-on space 0 (lowering-operator cavity)))
         (lower (operator-on space 1 (lowering-operator (qubit)))) (up (operator-adjoint a)))
    (make-lindblad-generator (operator-combination (list 3/10 1 1 drive drive)
                                                   (list (operator-on space 0 (number-operator cavity)) (operator-product up lower)
                                                         (operator-product a (operator-adjoint lower)) a up))
                             (list (cons 0.7d0 a) (cons 0.2d0 up) (cons 0.1d0 lower)))))

(deftest needed-numbers
    (:suite large-steps :trials 12 :claim "Where a symmetry leaves most numbers of a state at 0, the steady state comes from the others, and is that of the other ways")
  (with-factors ((levels (integers 3 7)) (drive (one-of '(0 1/5))))
    (let* ((generator (warm-cavity-and-atom levels drive)) (loss (cl-oqs::%loss-matrix generator 0))
           (reached (cl-oqs/matrices:reached-steady-matrix loss (cl-oqs::%jumps-at generator 0))) (exact (steady-state generator)))
      (if (zerop drive)
          (expect (close-p (back reached) exact 1d-12))
          (expect-equal nil reached))
      (multiple-value-bind (state rate count) (steady-state-by-iteration generator :tolerance 1d-11)
        (expect (close-p state exact 1d-9))
        (expect (<= rate (* 1d-11 (cl-oqs/matrices:one-norm loss))))
        (expect-equal (zerop drive) (= 1 count))))))

(deftest needed-numbers-that-are-not-enough
    (:suite large-steps :claim "The short way isn't taken when a level can't be reached from the first, when nothing happens, or when there are several steady states")
  (flet ((reached (hamiltonian &rest jumps)
           (let ((generator (make-lindblad-generator hamiltonian jumps)))
             (cl-oqs/matrices:reached-steady-matrix (cl-oqs::%loss-matrix generator 0) (cl-oqs::%jumps-at generator 0))))
         (hop (to from) (table 4 4 (lambda (i j) (if (and (= i to) (= j from)) 1 0)))))
    (let ((none (table 4 4 (constantly 0))))
      ;; four levels in a ring, one way round: only the diagonal is needed, and each has a quarter
      (expect (close-p (back (apply #'reached none (loop for k below 4 collect (cons 1 (hop (mod (1+ k) 4) k))))) (plain-sum 1/4 (plain-identity 4)) 1d-14))
      (expect-equal nil (reached none (cons 1 (hop 0 1)) (cons 1 (hop 1 2)) (cons 1 (hop 2 3))))
      (expect-equal nil (reached none))
      ;; from level 0 to 1 and then to 2 or 3, which both stay
      (let ((jumps (list (cons 1 (hop 1 0)) (cons 1 (hop 2 1)) (cons 2 (hop 3 1)))))
        (expect-equal nil (apply #'reached none jumps))
        (multiple-value-bind (state rate) (steady-state-by-iteration (make-lindblad-generator none jumps))
          (expect (close-p 1 (plain-trace state) 1d-9))
          (expect (< rate 1d-9)))))))

(deftest iterations-that-fail
    (:suite large-steps :claim "An iteration that isn't done says how far it came, and steps have a limit")
  (handler-case (progn (steady-state-by-iteration (fed-cavity 12) :limit 5 :dimension 3) (expect nil))
    (not-converged (condition)
      (expect (> (not-converged-residual condition) (not-converged-tolerance condition)))
      (expect (<= 5 (not-converged-steps condition) 9))))
  ;; the applications of both ways are counted
  (handler-case (progn (steady-state-by-iteration (cl-oqs/benchmark::driven-oscillator 14) :limit 3) (expect nil))
    (not-converged (condition) (expect (<= 4 (not-converged-steps condition) 5))))
  (expect-signals not-converged (steady-state-by-iteration (fed-cavity 12) :limit 1))
  (dolist (method *large-methods*)
    (expect-signals step-limit-reached (evolve (pulsed-atom) #(1 0) '(2) :method method :tolerance 1d-12 :step-limit 3)))
  (loop for (name . options) in '((tolerance :tolerance 0) (dimension :dimension 0) (limit :limit 1/2))
        do (handler-case (progn (apply #'steady-state-by-iteration (driven-atom 1) options) (expect-equal name 'no-error))
             (argument-error (condition) (expect-equal (symbol-name name) (symbol-name (argument-error-name condition)))))))
