;;;; tests/runs.lisp

;;;; Copyright (c) 2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Runs with jumps of systems that don't change in time, which go by matrices that are made once (src/runs.lisp).

(in-package #:cl-oqs/tests)

(defun drawn-system (prng size)
  "A Hamiltonian and three jumps with rates, of SIZE levels."
  (values (drawn-hermitian prng size) (loop for rate in '(1/2 1/5 1) collect (cons rate (plain-sum 1/4 (drawn-array prng size size))))))

(deftest runs-by-matrices-and-by-steps
    (:suite trajectories :trials 20 :claim "A run by matrices that are made once jumps when and where the same run by Runge-Kutta steps does, and has its vectors, for few and for many different times between outputs")
  (with-prng (prng)
    (with-factors ((size (integers 2 6)) (gaps (one-of '(1 3 12))) (seed (integers 0 *seeds*)))
      (multiple-value-bind (h jumps) (drawn-system prng size)
        (let ((vector (make-array size :initial-element 1)) (times (loop with time = 0 for k below 14 collect time do (incf time (/ (1+ (mod k gaps)) 10)))))
          (flet ((made (generator) (run-trajectory generator vector times :seed seed :tolerance 1d-11 :start -1/10)))
            (let ((a (made (make-lindblad-generator h jumps))) (b (made (hidden-constant h jumps))))
              (expect-equal (mapcar #'cdr (trajectory-jumps b)) (mapcar #'cdr (trajectory-jumps a)))
              (loop for (time) in (trajectory-jumps a) for (other) in (trajectory-jumps b) do (expect (close-p time other 1d-7)))
              (loop for x in (trajectory-vectors a) for y in (trajectory-vectors b)
                    do (expect (close-p (density-operator x) (density-operator y) 1d-6))))))))))

(deftest jumps-in-one-gap
    (:suite trajectories :trials 20 :claim "When the rate of all jumps together is R whatever the state, each jump comes -log(x) / R after the last for the next number x but one, however many there are between two outputs")
  (with-factors ((seed (integers 0 *seeds*)) (rate (floats 1d0 30d0)) (until (floats 0.5d0 2d0)))
    (let ((run (run-trajectory (make-lindblad-generator (pauli-operator :y) (list (cons (/ rate 4) (pauli-operator :x)) (cons (* rate 3/4) (pauli-operator :z))))
                               #(1 0) (list until) :seed seed)))
      (loop with time = 0d0
            for (x choice) on (drawn-parts seed 0 400) by #'cddr
            do (decf time (/ (log x) rate))
            while (< time until)
            collect (cons time (if (< choice 1/4) 0 1)) into expected
            finally (expect-equal (mapcar #'cdr expected) (mapcar #'cdr (trajectory-jumps run)))
                    (loop for (a) in expected for (b) in (trajectory-jumps run) do (expect (close-p a b 1d-10)))))))

(deftest runs-side-by-side
    (:suite trajectories :trials 10 :claim "A run has the same bits alone and among others, in any place")
  (with-prng (prng)
    (with-factors ((size (integers 1 9)) (seed (integers 0 *seeds*)) (count (one-of '(2 3 32))))
      (multiple-value-bind (h jumps) (drawn-system prng size)
        (let* ((g (make-lindblad-generator h jumps)) (times '(0.3d0 0.6d0 1d0 3d0))
               (maps (cl-oqs::%make-run-maps g 0 times))
               (column (call 'scaled (/ (sqrt (float size 1d0))) (dense (make-array (list size 1) :initial-element 1d0)))))
          (flet ((followed (first count)
                   ;; the vectors and jumps of each run
                   (let ((runs (make-array count :initial-element '())))
                     (cl-oqs::%follow-runs 'test maps g column 0 times seed first count
                                           (lambda (number rows squares)
                                             (let ((rows (back rows)))
                                               (dotimes (run count)
                                                 (push (list number (aref squares run) (loop for j below size collect (aref rows run j))) (aref runs run)))))
                                           (lambda (run time number) (push (cons time number) (aref runs run)))
                                           1000)
                     (coerce runs 'list))))
            (let ((together (followed 0 count)))
              (loop for run below count
                    for one in together
                    do (expect-same one (first (followed run 1)))))))))))

(deftest what-runs-need
    (:suite trajectories :claim "There are matrices for runs of a constant generator with few different times between outputs, and STEP-LIMIT counts their products")
  (flet ((maps (times &optional (g (driven-atom 1))) (cl-oqs::%make-run-maps g 0 (mapcar (lambda (time) (float time 1d0)) times))))
    (expect (maps '()))
    (expect (maps '(0 0 1)))
    (expect (maps (loop for k to 100 collect (* k 0.1d0))) "the gaps differ by rounding only")
    (expect (maps (loop for k to 8 collect (* k k))))
    (expect (not (maps (loop for k to 9 collect (* k k)))))
    (expect (not (maps '(1) (hidden-constant (pauli-operator :x) '())))))
  (handler-case (progn (run-trajectory (driven-atom 1) #(1 0) '(100) :step-limit 1) (expect nil "no error"))
    (step-limit-reached (condition) (expect-equal 1 (step-limit-reached-steps condition)))))

(deftest means-of-rows
    (:suite contract :trials 20 :claim "ROW-MEANS gives the mean of a matrix in the vector of each row, over the number beside it")
  (with-prng (prng)
    (with-factors ((rows (integers 1 5)) (size (integers 1 9)))
      (let* ((a (drawn-array prng size size :floats t)) (v (drawn-array prng rows size :floats t))
             (squares (coerce (loop repeat rows for k from 2 collect (float k 1d0)) '(simple-array double-float (*))))
             (means (call 'row-means (call 'sparse-of (dense a)) (dense v) squares)))
        (dotimes (row rows)
          (expect (close-p (/ (loop for i below size sum (loop for j below size sum (* (conjugate (aref v row i)) (aref a i j) (aref v row j)))) (aref squares row))
                           (aref means row) 1d-12)))))))
