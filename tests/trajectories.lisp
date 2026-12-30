;;;; tests/trajectories.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

(defun drawn-parts (seed run count)
  "The first COUNT random numbers of the source for SEED and RUN."
  (let ((source (cl-oqs/random:make-source seed run)))
    (loop repeat count collect (cl-oqs/random:random-part source))))

(deftest sources-of-random-numbers
    (:suite trajectories :claim "A seed and a run number give one sequence, the same on every Lisp, other pairs give others, and the numbers lie between 0 and 1 and are spread evenly")
  (expect-equal (drawn-parts 7 3 20) (drawn-parts 7 3 20))
  (let ((firsts (loop for (seed run) in '((0 0) (0 1) (1 0) (1 1) (4294967296 0) (0 4294967296))
                      collect (first (drawn-parts seed run 1)))))
    (expect-equal 6 (length (remove-duplicates firsts))))
  ;; the first two words of ISAAC-32 for a seed of zeros are 182600F3 and 300B4A8D (Jenkins)
  (expect-equal (/ (+ (ash (ash #x182600F3 -6) 26) (ash #x300B4A8D -6) 1/2) (expt 2 52))
                (rational (first (drawn-parts 0 0 1))))
  (let ((parts (drawn-parts 5 0 4000)))
    (expect (every (lambda (part) (< 0 part 1)) parts))
    (dotimes (tenth 10)
      ;; 400 are expected, with a standard deviation of 19
      (expect (< 300 (count-if (lambda (part) (= tenth (floor (* 10 part)))) parts) 500)))))

(deftest a-run-can-be-made-again
    (:suite trajectories :trials 10 :claim "The same seed and run give the same trajectory to the last bit, another run another, and its vectors have norm 1")
  (with-factors ((seed (integers 0 *seeds*)) (run (integers 0 1000)))
    (let ((times '(0 1 2 40)) (g (driven-atom 3)))
      (flet ((made (run) (run-trajectory g #(1 0) times :seed seed :run run)))
        (let ((a (made run)) (b (made run)) (c (made (1+ run))))
          (expect (typep a 'trajectory))
          (expect-equal '(0d0 1d0 2d0 40d0) (trajectory-times a))
          (expect (equalp (trajectory-vectors a) (trajectory-vectors b)))
          (expect-equal (trajectory-jumps a) (trajectory-jumps b))
          (expect (not (equalp (trajectory-vectors a) (trajectory-vectors c))))
          (dolist (vector (trajectory-vectors a))
            (expect (close-p 1 (plain-trace (density-operator vector)) 1d-14)))
          (expect (search "with 4 times and" (princ-to-string a)))
          ;; what is handed out is a copy
          (setf (aref (first (trajectory-vectors a)) 0) #C(7d0 0d0))
          (setf (first (trajectory-times a)) 7)
          (expect (equalp (trajectory-vectors a) (trajectory-vectors b)))
          (expect-equal 0d0 (first (trajectory-times a))))))))

(deftest a-jump-comes-when-the-norm-says
    (:suite trajectories :trials 10 :claim "An excited level that decays at the rate R jumps at -log(x) / R for the first number x that the run draws, and is in the lower level from then on")
  (with-factors ((seed (integers 0 *seeds*)) (rate (floats 0.5d0 3d0)))
    (let* ((expected (/ (- (log (first (drawn-parts seed 0 1)))) rate))
           (run (run-trajectory (make-lindblad-generator nil (list (cons 0 *upper*) (cons rate *lower*))) #(0 1)
                                (list (* 1/2 expected) (* 3/2 expected)) :seed seed :tolerance 1d-9)))
      (expect-equal 1 (length (trajectory-jumps run)))
      (destructuring-bind ((time . number)) (trajectory-jumps run)
        (expect (close-p expected time 1d-7))
        (expect-equal 1 number :description "the place in the generator's list, where the rate 0 counts"))
      (destructuring-bind (before after) (trajectory-vectors run)
        (expect (close-p 1 (abs (aref before 1)) 1d-12))
        (expect (close-p 1 (abs (aref after 0)) 1d-12))))))

(deftest without-jumps-it-is-schrodinger
    (:suite trajectories :trials 10 :claim "Without jumps, or with rates of 0, a run is the closed evolution of its vector, of whatever norm it was given")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (h (drawn-hermitian prng 3))
           (u (back (cl-oqs/matrices:exponential (dense (plain-sum #C(0 -1/2) h)))))
           (column (plain-product u #2A((3/5) (0) (4/5)))))
      (dolist (jumps (list '() (list (cons 0 (plain-identity 3)))))
        (let ((run (run-trajectory (make-lindblad-generator h jumps) #(3 0 4) '(1/2) :seed seed :tolerance 1d-10)))
          (expect-equal '() (trajectory-jumps run))
          (expect (every (lambda (x i) (close-p x (aref column i 0) 1d-8)) (first (trajectory-vectors run)) '(0 1 2))))))))

(defun within-errors-p (value expected error runs)
  "True when VALUE, a mean over RUNS of numbers up to 1, lies within five and a half standard errors of
EXPECTED: with this many comparisons a right answer fails about once in a million runs.  The ERROR is
estimated from the same runs, and comes out too small when what makes them differ is rare, so the weight
of five runs is added."
  (<= (abs (- value expected)) (+ (/ 5 runs) (* 5.5d0 error))))

(deftest means-follow-the-master-equation
    (:suite trajectories :trials 3 :claim "Means over runs agree with the master equation within their standard errors, for constant and for changing generators, and so do the numbers of jumps with the integral of their rates")
  (with-factors ((seed (integers 0 *seeds*)))
    (dolist (g (list (driven-atom 2)
                     (pulsed-atom (lambda (time) (1+ (sin (* 4 time)))))))
      (let ((times '(1 3/2 2)) (observables (list *upper* *lower* (pauli-operator :y))))
        (multiple-value-bind (means errors counts) (trajectory-means g #(1 0) times observables :runs 600 :seed seed)
          (let ((exact (evolve-means g #(1 0) times observables)))
            (dotimes (i (array-total-size exact))
              (expect (within-errors-p (row-major-aref means i) (row-major-aref exact i) (row-major-aref errors i) 600)))
            (expect-equal 'double-float (type-of (aref means 0 0)))
            (expect (complexp (aref means 0 1))))
          ;; each count is a sum of indicators with a variance not far above its mean here
          (let* ((fine (loop for k to 200 collect (/ k 100)))
                 (populations (evolve-means g #(1 0) fine (list *upper*)))
                 (expected (/ (loop for k from 1 to 200
                                    sum (+ (* (aref populations k 0) (car (first (evolution-generator-jumps g (nth k fine)))))
                                           (* (aref populations (1- k) 0) (car (first (evolution-generator-jumps g (nth (1- k) fine)))))))
                              200)))
            (expect (< (abs (- (aref counts 0) expected)) (* 6 (sqrt (/ (max expected 0.05d0) 600)))))))))))

(deftest means-are-made-of-the-runs
    (:suite trajectories :claim "The means over N runs are those of the runs 0 to N - 1 made one by one, with the usual standard error, across the groups in which they are added up")
  (let* ((g (driven-atom 3)) (runs 35)
         (values (loop for run below runs
                       collect (expectation *upper* (first (trajectory-vectors (run-trajectory g #(1 0) '(2) :seed 9 :run run))))))
         (mean (/ (reduce #'+ values) runs))
         (error (sqrt (/ (loop for value in values sum (expt (abs (- value mean)) 2)) (* runs (1- runs)))))
         (jumps (/ (loop for run below runs sum (length (trajectory-jumps (run-trajectory g #(1 0) '(2) :seed 9 :run run)))) runs)))
    (multiple-value-bind (means errors counts) (trajectory-means g #(1 0) '(2) (list *upper*) :runs runs :seed 9)
      (expect (close-p mean (aref means 0 0) 1d-13))
      (expect (close-p error (aref errors 0 0) 1d-13))
      (expect (equalp (vector jumps) counts)))))

(deftest jumps-are-picked-by-their-rates
    (:suite trajectories :claim "Of two ways to decay, each is taken as often as its share of the rate")
  (let* ((space (make-levels 4))
         (third (make-lindblad-generator nil (list ;; one that never happens, since level 3 stays empty
                                                   (cons 5 (transition-operator space 1 3))
                                                   (cons 1 (transition-operator space 0 2))
                                                   (cons 3 (transition-operator space 1 2))))))
    (multiple-value-bind (means errors counts) (trajectory-means third #(0 0 1 0) '(50) (list (plain-identity 4)) :runs 800 :seed 1)
      (declare (ignore errors))
      (expect (close-p 1 (aref means 0 0)))
      (expect-equal 1 (+ (aref counts 1) (aref counts 2)))
      ;; 1/4 with a standard deviation of 0.0153
      (expect (< 0.17 (aref counts 1) 0.33)))))

(deftest trajectories-refuse-nonsense
    (:suite trajectories :claim "Generators without jumps of their own, matrices for vectors, and seeds that are none are refused")
  (let ((g (driven-atom 1)) (own (make-instance 'plain-generator :dimension 2 :hamiltonian *upper* :jumps nil)))
    (expect-signals unsupported-generator (run-trajectory own #(1 0) '(1)))
    (expect-signals unsupported-generator (trajectory-means own #(1 0) '(1) nil))
    (macrolet ((refused (name &rest forms)
                 `(progn ,@(loop for form in forms
                                 collect `(let ((c (handler-case ,form (argument-error (c) c))))
                                            (expect-equal '(,(first form) ,name)
                                                          (list (oqs-condition-operator c) (argument-error-name c))))))))
      (refused cl-oqs::vector (run-trajectory g #2A((1 0) (0 0)) '(1)) (run-trajectory g #(0 0) '(1)))
      (refused cl-oqs::seed (run-trajectory g #(1 0) '(1) :seed -1) (trajectory-means g #(1 0) '(1) nil :seed (expt 2 8128)))
      (refused cl-oqs::run (run-trajectory g #(1 0) '(1) :run (expt 2 64)))
      (refused cl-oqs::runs (trajectory-means g #(1 0) '(1) nil :runs 1))
      (refused cl-oqs::times (run-trajectory g #(1 0) '(2 1)))
      (refused cl-oqs::observables (trajectory-means g #(1 0) '(1) 3)))
    (expect-signals dimension-mismatch (run-trajectory g #(1 0 0) '(1)))
    (expect-signals step-limit-reached (run-trajectory g #(1 0) '(500) :step-limit 10))))
