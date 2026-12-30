;;;; tests/krylov.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The operations of the matrix package on maps that are functions, as part of its contract.

(in-package #:cl-oqs/tests)

(defun acting (array)
  "The map X -> ARRAY X, as the operations of the matrix package take one, and a function that says how often it was called."
  (let ((matrix (call 'floating (dense array))) (count 0))
    (values (lambda (target x) (incf count) (call 'add-product target 1 matrix x)) (lambda () count))))

(deftest actions-of-exponentials
    (:suite contract :trials 25 :claim "The exponential of a map that is a function does to a matrix what the exponential of the map's matrix does, however long the step")
  (with-prng (prng)
    (with-factors ((size (integers 1 9)) (columns (integers 1 3)) (length (one-of '(1/100 1 8))))
      (let* ((map (drawn-array prng size size :floats floats)) (state (drawn-array prng size columns :floats t))
             (scale (loop for i below (* size size) sum (abs (row-major-aref map i))))
             ;; with this shift nothing grows, and so no error does
             (map (plain-sum (/ 3 (+ 1 scale)) map -3 (plain-identity size))) (given (dense state))
             (expected (back (call 'product (call 'exponential (call 'scaled length (dense map))) given))))
        (multiple-value-bind (action count) (acting map)
          (multiple-value-bind (result reported) (call 'exponential-action action given length :tolerance 1d-10 :dimension 5)
            (expect (close-p expected (back result) 1d-8))
            (expect-equal (funcall count) reported)
            ;; what was given is still the same
            (expect (equalp state (back given)))))))))

(deftest actions-that-end-early
    (:suite contract :claim "An eigenvector needs one application, a matrix of zeros none, and too many are no result")
  (let ((map #2A((2 0 0) (0 -1 1) (0 0 -1))))
    (multiple-value-bind (result count) (call 'exponential-action (acting map) (dense #2A((1d0) (0) (0))) 3)
      (expect (close-p (exp 6d0) (aref (back result) 0 0) 1d-10))
      (expect-equal 1 count))
    (multiple-value-bind (result count) (call 'exponential-action (acting map) (dense #2A((0d0) (0) (0))) 3)
      (expect (close-p #2A((0) (0) (0)) (back result)))
      (expect-equal 0 count))
    (expect-equal '(nil nil) (multiple-value-list (call 'exponential-action (acting (table 9 9 (lambda (i j) (if (= j (1+ i)) 1d0 (- i)))))
                                                        (dense (table 9 1 (constantly 1d0))) 50 :dimension 3 :limit 10)))))

(deftest linear-systems-by-iteration
    (:suite contract :trials 25 :claim "The solution by iteration is that by elimination, its residual is as reported, and it takes no more applications than allowed")
  (with-prng (prng)
    (with-factors ((size (integers 1 12)) (dimension (integers 3 12)))
      (let* ((map (plain-sum 1 (drawn-array prng size size :floats floats) 40 (plain-identity size)))
             (right (drawn-array prng size 1 :floats t)) (expected (back (call 'solve (call 'factorise (call 'floating (dense map))) (dense right)))))
        (multiple-value-bind (solution residual count)
            (call 'solve-by-iteration (acting map) (dense right) (dense (table size 1 (constantly 0d0))) :tolerance 1d-11 :dimension dimension :limit 200)
          (expect (<= residual 1d-11))
          (expect (< count 200))
          (expect (close-p expected (back solution) 1d-9))
          (let ((left (plain-sum 1 (plain-product map (back solution)) -1 right)))
            (flet ((norm (array) (sqrt (loop for i below size sum (expt (abs (aref array i 0)) 2)))))
              (expect (close-p residual (/ (norm left) (max 1d-300 (norm right))) 1d-12)))))
        (multiple-value-bind (solution residual) (call 'solve-by-iteration (acting map) (dense (table size 1 (constantly 0d0))) (dense right))
          (expect (close-p 0 residual))
          (expect (close-p (table size 1 (constantly 0)) (back solution))))
        ;; from the solution there is nothing to do
        (when (plusp (largest right))
          (expect-equal 1 (nth-value 2 (call 'solve-by-iteration (acting map) (dense right) (dense expected) :tolerance 1d-8))))))))

(deftest iterations-that-stop-in-time
    (:suite contract :claim "A round ends as soon as the solution is as close as it has to be")
  (let ((map (table 30 30 (lambda (i j) (cond ((= i j) (+ 1 (/ i 1000d0))) ((= j (1+ i)) #C(0 0.01d0)) (t 0))))) (right (dense (table 30 1 (constantly 1d0)))))
    (flet ((steps (tolerance)
             (multiple-value-bind (solution residual count) (call 'solve-by-iteration (acting map) right (dense (table 30 1 (constantly 0d0))) :tolerance tolerance)
               (declare (ignore solution))
               (expect (<= residual tolerance))
               count)))
      ;; two applications are for the residuals at the beginning and at the end, and a hundredth is gained by each other one
      (expect (<= 3 (steps 1d-3) 5))
      (expect (<= 6 (steps 1d-10) 9)))))

(deftest iterations-that-lead-nowhere
    (:suite contract :claim "When a round is no better than the one before, or the limit is reached, the residual says how far it came")
  ;; a cyclic shift: nothing is gained before the space has every direction
  (let* ((size 12) (shift (table size size (lambda (i j) (if (= i (mod (1+ j) size)) 1d0 0d0))))
         (right (dense (table size 1 (lambda (i j) (declare (ignore j)) (if (zerop i) 1d0 0d0))))) (zero (dense (table size 1 (constantly 0d0)))))
    (multiple-value-bind (solution residual count) (call 'solve-by-iteration (acting shift) right zero :dimension 5)
      (declare (ignore solution))
      (expect (close-p 1 residual 1d-12))
      (expect-equal 7 count))
    (expect (close-p 0 (nth-value 1 (call 'solve-by-iteration (acting shift) right zero :dimension 12)) 1d-12))
    ;; one round is enough when it can have every direction, in complex numbers too
    (let ((turned (plain-sum #C(1 2) shift #C(0 3) (table size size (lambda (i j) (if (= i j) (1+ i) 0))))))
      (multiple-value-bind (solution residual count) (call 'solve-by-iteration (acting turned) right zero :dimension 12)
        (declare (ignore solution))
        (expect-equal '(t 14) (list (< residual 1d-12) count))))
    (multiple-value-bind (solution residual count) (call 'solve-by-iteration (acting (plain-sum 1 shift 1.5d0 (plain-identity size))) right zero :dimension 3 :limit 9 :tolerance 1d-14)
      (declare (ignore solution))
      (expect (< 1d-14 residual 1))
      (expect (<= 9 count 13)))))
