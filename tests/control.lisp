;;;; tests/control.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

(defun random-pulse (prng duration slices controls)
  "A pulse with random amplitudes between -2 and 2."
  (let ((amplitudes (make-array (list slices controls))))
    (dotimes (i (array-total-size amplitudes) (make-sliced-pulse duration amplitudes))
      (setf (row-major-aref amplitudes i) (/ (- (prng-below prng 4001) 2000) 1000)))))

(defun three-level-problem (goal &rest options)
  "Three levels, the upper two shifted, with two controls like those of a transmon."
  (let* ((space (make-oscillator 3)) (a (lowering-operator space)) (up (raising-operator space)))
    (apply #'make-control-problem #2A((0 0 0) (0 1/5 0) (0 0 -3/2))
           (list (plain-sum 1/2 a 1/2 up) (plain-sum #C(0 1/2) a #C(0 -1/2) up)) goal options)))

(defun goals-of-every-kind ()
  "Goals of all kinds for three levels, each with the jumps and options for a problem."
  (let ((lower (lowering-operator (make-oscillator 3)))
        (mixed #2A((1/2 1/8 0) (1/8 1/3 0) (0 0 1/6))) (gate #2A((0 1) (#C(0 1) 0))))
    (list (list (make-state-goal #(1 0 0) #(0 #C(0 1) 0) :levels '(0 1)) :leakage-penalty 1/3)
          (list (make-state-goal #(1 0 0) (vector 0.6d0 0.8d0 0) :levels '(0 1)) :leakage-penalty 1/3 :jumps (list (cons 1/9 lower)))
          (list (make-state-goal #(0 1 0) mixed) :jumps (list (cons 1/9 lower)))
          (list (make-state-goal mixed #(0 1 0)))
          (list (make-gate-goal gate :levels '(0 1)) :leakage-penalty 1/2)
          (list (make-gate-goal gate :levels '(1 0)))
          (list (make-gate-goal (identity-operator (make-levels 3))) :leakage-penalty 7)
          (list (make-gate-goal gate :levels '(0 2)) :leakage-penalty 1/2 :jumps (list (cons 1/9 lower)))
          (list (make-channel-goal (make-quantum-channel (list (cons 3/4 gate) (cons 1/4 (pauli-operator :z)))) :levels '(0 1))
                :leakage-penalty 1/5 :jumps (list (cons 1/9 lower)))
          (list (make-channel-goal (make-quantum-channel (list (cons 1 (identity-operator (make-levels 3))))))))))

(defun costs (problem pulse &optional gradient)
  "What %COST-OF-SEQUENCE returns for a sliced PULSE."
  (let* ((amplitudes (pulse-amplitudes pulse)) (slices (array-dimension amplitudes 0)))
    (cl-oqs::%cost-of-sequence problem (cl-oqs::%slice-weights (cl-oqs::%flat amplitudes) (array-dimension amplitudes 1)
                                                               (/ (pulse-duration pulse) slices))
                               :gradient gradient)))

(deftest slopes-of-a-cost
    (:suite control :trials 12 :claim "For every kind of goal, with and without jumps and a penalty, the derivative with an amplitude is what differences of the cost say")
  (with-factors ((seed (integers 0 100000)))
    (let* ((prng (make-prng seed)) (pulse (random-pulse prng 3 4 2)) (length 3/4) (h 1d-4))
      (loop for (goal . options) in (goals-of-every-kind)
            for problem = (apply #'three-level-problem goal options)
            for gradient = (nth-value 2 (costs problem pulse t))
            for slice = (prng-below prng 4) for control = (prng-below prng 2)
            do (flet ((moved (by)
                        (let ((amplitudes (pulse-amplitudes pulse)))
                          (incf (aref amplitudes slice control) by)
                          (values (costs problem (make-sliced-pulse 3 amplitudes))))))
                 ;; the formula with four points, whose error goes as h^4
                 (expect (close-p (/ (- (* 8 (- (moved h) (moved (- h)))) (- (moved (* 2 h)) (moved (* -2 h)))) (* 12 h))
                                  (* length (nth control (nth slice gradient))) 1d-9)))))))

(deftest slopes-of-an-exponential
    (:suite control :trials 20 :claim "The derivative of the exponential is the corner of the exponential of a matrix twice the size, small or large")
  (with-factors ((seed (integers 0 100000)) (size (integers 1 5)) (scale (one-of '(1/1000 1/10 1 5 40))))
    (let* ((prng (make-prng seed)) (a (drawn-array prng size size :floats t)) (e (drawn-array prng size size :floats t))
           (double (make-array (list (* 2 size) (* 2 size)) :initial-element 0)))
      (dotimes (i size)
        (dotimes (j size)
          (setf (aref a i j) (/ (* scale (aref a i j)) (* 5 size))
                (aref double i j) (aref a i j)
                (aref double (+ size i) (+ size j)) (aref a i j)
                (aref double i (+ size j)) (aref e i j))))
      (multiple-value-bind (value derivative) (call 'exponential-derivative (call 'matrix-of a) (call 'matrix-of e))
        (let ((whole (call 'array-of (call 'exponential (call 'matrix-of double)))) (value (call 'array-of value)) (derivative (call 'array-of derivative)))
          (let ((most (loop for i below (array-total-size whole) maximize (abs (row-major-aref whole i)))))
            (dotimes (i size)
              (dotimes (j size)
                (expect (close-p (aref whole i j) (aref value i j) (* 1d-13 (max 1 most))))
                (expect (close-p (aref whole i (+ size j)) (aref derivative i j) (* 1d-12 (max 1 most))))))))))))

(deftest cost-in-the-search-and-after-it
    (:suite control :trials 4 :claim "The cost that a search sees is that of the solvers, channels and fidelities, for every kind of goal")
  (with-factors ((seed (integers 0 100000)))
    (let ((pulse (random-pulse (make-prng seed) 3 4 2)))
      (loop for (goal . options) in (goals-of-every-kind)
            for problem = (apply #'three-level-problem goal options)
            do (expect (close-p (pulse-cost problem pulse) (nth-value 1 (costs problem pulse)) 1d-9))
               ;; vectors and density matrices tell the same
               (expect (close-p (costs problem pulse)
                                (costs (apply #'three-level-problem goal :jumps (or (getf options :jumps) (list (cons 0 (pauli-like 3)))) options) pulse)
                                1d-11))))))

(defun pauli-like (size)
  "The diagonal array with the numbers from 0."
  (let ((array (make-array (list size size) :initial-element 0)))
    (dotimes (k size array) (setf (aref array k k) k))))

(deftest time-off-the-levels
    (:suite control :claim "The penalty is its weight times the mean over the slices of the probability off the levels at their ends")
  ;; the lower two levels of three; a pulse of area theta on the upper two moves sin^2 of the atom from 1 to 2
  (let* ((swap #2A((0 0 0) (0 0 1/2) (0 1/2 0)))
         (pulse (make-sliced-pulse 2 #2A((0.3d0) (0.5d0)))) (angles '(0.15d0 0.4d0)))
    (loop for (goal share) in (list (list (make-gate-goal #2A((1 0) (0 1)) :levels '(0 1)) 1/2)
                                    (list (make-state-goal #(0 1 0) #(0 1 0) :levels '(0 1)) 1))
          do (multiple-value-bind (total cost) (costs (make-control-problem nil (list swap) goal :leakage-penalty 3) pulse)
               (expect (close-p (* 3 share (/ (reduce #'+ (mapcar (lambda (angle) (expt (sin angle) 2)) angles)) 2)) (- total cost) 1d-14))))))

(defun transmon-problem (&rest options)
  "The X gate on the lower two of five levels of a transmon with an anharmonicity of -2 pi 0.3 per ns."
  (let* ((space (make-oscillator 5)) (a (lowering-operator space)) (up (raising-operator space))
         (drift (make-array '(5 5) :initial-element 0)))
    (dotimes (n 5) (setf (aref drift n n) (* -0.3d0 pi n (1- n))))
    (apply #'make-control-problem drift (list (plain-sum 1/2 a 1/2 up) (plain-sum #C(0 1/2) a #C(0 -1/2) up))
           (make-gate-goal (pauli-operator :x) :levels '(0 1)) options)))

(defun half-turn-pulse (duration slices)
  "A pulse of half a sine and the area pi on the first of two controls."
  (let ((amplitudes (make-array (list slices 2) :initial-element 0d0)))
    (dotimes (k slices (make-sliced-pulse duration amplitudes))
      (setf (aref amplitudes k 0) (* (/ (* pi pi) 2 duration) (sin (/ (* pi (+ k 1/2)) slices)))))))

(deftest a-gate-of-ten-nanoseconds
    (:suite control :claim "Slices for the X gate of a transmon in 10 ns reach an infidelity below 1e-9, from a plain pulse that leaks, and the solvers find the same")
  (let ((problem (transmon-problem :bounds '(-2 . 2))) (start (half-turn-pulse 10 20)))
    (expect (< 1d-3 (pulse-cost problem start)))
    (multiple-value-bind (pulse cost report) (optimise-slices problem start :target 1d-9)
      (expect (< (abs cost) 1.01d-9))
      (expect-equal :target (getf report :ended-by))
      (expect (close-p cost (getf report :search-cost) 1d-11))
      (observe :iterations (getf report :iterations))
      (let ((amplitudes (pulse-amplitudes pulse)))
        (expect (loop for i below (array-total-size amplitudes) always (<= -2 (row-major-aref amplitudes i) 2))))
      ;; with decay the same pulse is worse, by about the rate times the time
      (let ((lossy (transmon-problem :jumps (list (cons 1d-4 (lowering-operator (make-oscillator 5)))))))
        (expect (< 1d-4 (pulse-cost lossy pulse) 1d-3))))))

(deftest slices-with-decay
    (:suite control :claim "With decay a pulse is found that is no worse than the start, the reported cost is that of a separate evolution, and no slope is left")
  (let ((problem (make-control-problem nil (list (plain-sum 1/2 (pauli-operator :x)) (plain-sum 1/2 (pauli-operator :y)))
                                       (make-gate-goal (pauli-operator :x)) :jumps (list (cons 1/50 *lower*)) :bounds '(-3 . 3)))
        (start (half-turn-pulse 2 5)))
    (multiple-value-bind (pulse cost report) (optimise-slices problem start :target -1 :tolerance 1d-7 :iterations 200)
      (expect (member (getf report :ended-by) '(:flat :no-gain)))
      (expect (< 0 cost (pulse-cost problem start)))
      (expect (close-p cost (getf report :search-cost) 1d-9))
      ;; the state itself, sent through another solver, tells the same as the channel
      (let ((state (first (evolve (pulse-generator problem pulse) #(1 0) '(2) :tolerance 1d-10))))
        (expect (close-p 1 (+ (aref state 0 0) (aref state 1 1)) 1d-8))
        (expect (< 0.96d0 (realpart (aref state 1 1)) 1))))))

(deftest amplitudes-at-their-bounds
    (:suite control :claim "When the bounds allow no half turn in the time, the pulse is at the bound throughout")
  (let ((problem (make-control-problem nil (list (plain-sum 1/2 (pauli-operator :x)) (plain-sum 1/2 (pauli-operator :y)))
                                       (make-state-goal #(1 0) #(0 1)) :bounds (list nil '(-1 . 1)))))
    (multiple-value-bind (pulse cost) (optimise-slices problem (make-sliced-pulse 2 #2A((1/2 1/10) (1/3 0) (1/9 0) (1/2 0))))
      ;; the first control has no bound, so it finishes the turn
      (expect (< (abs cost) 1d-9))
      (let ((amplitudes (pulse-amplitudes pulse)))
        (expect (> (loop for slice below 4 maximize (abs (aref amplitudes slice 0))) 1))
        (expect (loop for slice below 4 always (<= -1 (aref amplitudes slice 1) 1))))))
  (let ((problem (make-control-problem nil (list (plain-sum 1/2 (pauli-operator :x))) (make-state-goal #(1 0) #(0 1)) :bounds '(-1 . 1))))
    (multiple-value-bind (pulse cost report) (optimise-slices problem (make-sliced-pulse 2 #2A((1/2) (1/3) (1/9) (1/2))))
      (expect-equal :flat (getf report :ended-by))
      (expect (equalp #2A((1d0) (1d0) (1d0) (1d0)) (pulse-amplitudes pulse)))
      (expect (close-p (expt (cos 1d0) 2) cost 1d-9)))))

(deftest a-pulse-of-functions
    (:suite control :claim "The direct search reaches a state with smooth functions, finds the same pulse from the same seed, and tells what the solvers find")
  (let ((problem (make-control-problem (plain-sum 1/4 (pauli-operator :z)) (list (plain-sum 1/2 (pauli-operator :x)))
                                       (make-state-goal #(1 0) #(0 1)) :bounds '(-4 . 4))))
    (multiple-value-bind (pulse cost report) (optimise-functions problem 3 2 :seed 2 :starts 4 :size 1 :target 1d-7)
      (expect (< cost 1d-6))
      (expect-equal :target (getf report :ended-by))
      (expect-equal 2 (getf report :seed))
      (expect (close-p cost (getf report :search-cost) 1d-6))
      (expect (<= -4 (pulse-amplitude pulse 0 3/2) 4))
      (expect (close-p 0 (pulse-amplitude pulse 0 3) 1d-12))
      ;; with too few evaluations more starts still can't be worse than one
      (flet ((search-cost (starts)
               (let ((report (nth-value 2 (optimise-functions problem 3 1 :seed 2 :starts starts :target 0 :evaluations 20 :steps 8))))
                 (expect-equal :evaluations (getf report :ended-by))
                 (getf report :search-cost))))
        (expect (<= (search-cost 6) (search-cost 1))))
      (expect (equalp (pulse-coefficients pulse)
                      (pulse-coefficients (optimise-functions problem 3 2 :seed 2 :starts 4 :size 1 :target 1d-7))))
      ;; the run that found it, made again by itself
      (expect (equalp (mapcar (lambda (function) (funcall function 1)) (pulse-functions pulse))
                      (mapcar (lambda (function) (funcall function 1)) (random-harmonics 3 2 :seed 2 :run (getf report :run)))))))
  ;; one function whose coefficient has a known best value: sin(pi t / 2) has the area 4 / pi
  (let ((problem (make-control-problem nil (list (plain-sum 1/2 (pauli-operator :x))) (make-state-goal #(1 0) #(0 1)))))
    (let ((pulse (optimise-functions problem 2 (list (lambda (time) (sin (/ (* pi time) 2)))) :coefficients #2A((2)) :target 0)))
      (expect (close-p (/ (* pi pi) 4) (aref (pulse-coefficients pulse) 0 0) 1d-6)))))

(deftest what-a-search-in-steps-misses
    (:suite control :claim "The search with functions cuts time into steps of a method of order 4")
  (let* ((problem (make-control-problem (plain-sum 1 (pauli-operator :z)) (list (pauli-operator :x)) (make-gate-goal (pauli-operator :x))))
         (pulse (make-function-pulse 2 (list #'sin (lambda (time) (* time (cos time)))) #2A((1 -1/2))))
         (best (pulse-cost problem pulse :tolerance 1d-13)))
    (flet ((miss (steps)
             (abs (- best (cl-oqs::%cost-of-sequence problem (cl-oqs::%function-weights pulse steps
                                                                                        (cl-oqs::%scheme 'miss :two-exponentials :smooth)))))))
      (loop for steps in '(8 16 32)
            do (expect (< 3.7d0 (log (/ (miss steps) (miss (* 2 steps))) 2) 4.3d0))))))

(deftest pulses-and-their-amplitudes
    (:suite control :claim "A pulse gives the amplitude of the slice, or the sum of the functions, and its arrays are copies")
  (let* ((given (make-array '(2 1) :initial-contents '((1) (2)))) (pulse (make-sliced-pulse 4 given)))
    (setf (aref given 0 0) 9 (aref (pulse-amplitudes pulse) 1 0) 9d0)
    (expect-equal '(1d0 1d0 2d0 2d0 2d0) (loop for time in '(0 1 2 3 4) collect (pulse-amplitude pulse 0 time)))
    (expect-equal 4d0 (pulse-duration pulse))
    (expect (string-equal "#<SLICED-PULSE of the duration 4.0d0>" (string-with-double pulse))))
  (let ((pulse (make-function-pulse 1 (list #'identity (constantly 1)) #2A((2 3) (0 -1)))))
    (expect-equal '(4d0 -1d0) (loop for control below 2 collect (pulse-amplitude pulse control 1/2)))
    (expect (equalp #2A((2d0 3d0) (0d0 -1d0)) (pulse-coefficients pulse)))
    (expect-equal 2 (length (pulse-functions pulse)))))

(defun string-with-double (object)
  "How OBJECT prints when floats show their format."
  (let ((*read-default-float-format* 'single-float) (*package* (find-package '#:cl-oqs)))
    (princ-to-string object)))

(deftest wrong-arguments-of-control
    (:suite control :claim "Wrong arguments of the functions for control are named")
  (let* ((x (pauli-operator :x)) (goal (make-gate-goal x)) (problem (make-control-problem nil (list x) goal))
         (pulse (make-sliced-pulse 1 #2A((1)))) (smooth (make-function-pulse 1 (list #'sin) #2A((1)))))
    (expect (string-equal "#<CONTROL-PROBLEM of dimension 2 with 1 control>" (string-with-double problem)))
    (expect (string-equal "#<GATE-GOAL on all levels>" (string-with-double goal)))
    (expect (string-equal "#<GATE-GOAL on the levels 2, 0>" (string-with-double (make-gate-goal x :levels '(2 0)))))
    (expect-equal goal (control-problem-goal problem))
    (loop for (name thunk)
            in (list (list 'gate (lambda () (make-gate-goal #2A((1 1) (0 1)))))
                     (list 'levels (lambda () (make-gate-goal x :levels '(0 0))))
                     (list 'levels (lambda () (make-gate-goal x :levels '(0 1 2))))
                     (list 'levels (lambda () (make-gate-goal x :levels '(0 -1))))
                     (list 'levels (lambda () (make-state-goal #(1 0) #(0 1) :levels 1)))
                     (list 'from (lambda () (make-state-goal :ground #(0 1))))
                     (list 'channel (lambda () (make-channel-goal x)))
                     (list 'controls (lambda () (make-control-problem nil '() goal)))
                     (list 'controls (lambda () (make-control-problem nil x goal)))
                     (list 'controls (lambda () (make-control-problem nil (list x :z) goal)))
                     (list 'goal (lambda () (make-control-problem nil (list x) x)))
                     (list 'goal (lambda () (make-control-problem nil (list x) (make-gate-goal x :levels '(1 2)))))
                     (list 'jumps (lambda () (make-control-problem nil (list x) goal :jumps (list (cons #'abs *lower*)))))
                     (list 'bounds (lambda () (make-control-problem nil (list x) goal :bounds '(1 . 1))))
                     (list 'bounds (lambda () (make-control-problem nil (list x) goal :bounds 3)))
                     (list 'bounds (lambda () (make-control-problem nil (list x) goal :bounds '(3 4))))
                     (list 'bounds (lambda () (make-control-problem nil (list x x) goal :bounds '((0 . 1) 4))))
                     (list 'bounds (lambda () (make-control-problem nil (list x) goal :bounds '((:low . 1)))))
                     (list 'bounds (lambda () (make-control-problem nil (list x) goal :bounds '((0 . :high)))))
                     (list 'leakage-penalty (lambda () (make-control-problem nil (list x) goal :leakage-penalty -1)))
                     (list 'duration (lambda () (make-sliced-pulse 0 #2A((1)))))
                     (list 'amplitudes (lambda () (make-sliced-pulse 1 #(1))))
                     (list 'amplitudes (lambda () (make-sliced-pulse 1 #2A((#C(0 1))))))
                     (list 'functions (lambda () (make-function-pulse 1 '() #2A((1)))))
                     (list 'coefficients (lambda () (make-function-pulse 1 (list #'sin) 1)))
                     (list 'pulse (lambda () (pulse-amplitudes smooth)))
                     (list 'pulse (lambda () (pulse-coefficients pulse)))
                     (list 'control (lambda () (pulse-amplitude pulse 1 0)))
                     (list 'pulse (lambda () (pulse-amplitude 1 1 0)))
                     (list 'problem (lambda () (pulse-generator goal pulse)))
                     (list 'pulse (lambda () (pulse-generator problem 1)))
                     (list 'pulse (lambda () (optimise-slices problem smooth)))
                     (list 'iterations (lambda () (optimise-slices problem pulse :iterations -1)))
                     (list 'functions (lambda () (optimise-functions problem 1 0)))
                     (list 'starts (lambda () (optimise-functions problem 1 1 :starts 0)))
                     (list 'seed (lambda () (optimise-functions problem 1 1 :seed -1)))
                     (list 'run (lambda () (random-harmonics 1 1 :run -1)))
                     (list 'count (lambda () (random-harmonics 1 0))))
          do (handler-case (progn (funcall thunk) (expect-equal name 'no-error))
               (argument-error (condition) (expect-equal (symbol-name name) (symbol-name (argument-error-name condition))))))
    (dolist (thunk (list (lambda () (make-state-goal #(1 0) #(1 0 0)))
                         (lambda () (make-control-problem nil (list x) (make-state-goal #(1 0 0) #(0 1 0))))
                         (lambda () (make-control-problem nil (list x) goal :bounds '((0 . 1) (0 . 1))))
                         (lambda () (make-function-pulse 1 (list #'sin) #2A((1 2))))
                         (lambda () (pulse-cost problem (make-sliced-pulse 1 #2A((1 2)))))
                         (lambda () (optimise-functions problem 1 1 :coefficients #2A((1))))))
      (expect-signals dimension-mismatch (funcall thunk)))))

(deftest functions-between-bounds
    (:suite control :claim "A sum of functions stays between the bounds of its problem, and is itself where it is small beside them")
  (let* ((problem (make-control-problem nil (list (pauli-operator :x) (pauli-operator :y)) (make-state-goal #(1 0) #(0 1))
                                        :bounds '((-1 . 2) nil)))
         (pulse (optimise-functions problem 1 (list (lambda (time) (* 100 (- time 1/2)))) :coefficients #2A((1) (1)) :evaluations 1 :size 1/1000 :steps 4)))
    (let ((first (loop for k to 20 collect (pulse-amplitude pulse 0 (/ k 20)))) (second (loop for k to 20 collect (pulse-amplitude pulse 1 (/ k 20)))))
      (expect (apply #'<= -1 (append first '(2))))
      (expect (< (first first) -0.99d0))
      (expect (> (first (last first)) 1.99d0))
      (expect (< (first second) -40)))
    ;; in the middle, at 1/2, the slope is 1
    (let* ((c (aref (pulse-coefficients pulse) 0 0)) (sum 0.51d0) (time (+ 1/2 (/ sum 100 c))))
      (expect (close-p sum (pulse-amplitude pulse 0 time) 1d-3)))))
