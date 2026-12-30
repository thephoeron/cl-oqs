;;;; tests/untuned.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The loops of the linear algebra in floats as they were before they were tuned, written for reading, with every check that the Lisp
;;;; makes by itself.  The tuned ones do the same operations in the same order, so results have to agree to the last bit.

(in-package #:cl-oqs/tests)

(defun halves (matrix)
  "The vectors of the real and the imaginary parts of the dense float MATRIX."
  (list (cl-oqs/matrices::float-matrix-re matrix) (cl-oqs/matrices::float-matrix-im matrix)))

(defun untuned-add-product (target scale a b)
  "Add SCALE A B to TARGET, all dense and in floats."
  (destructuring-bind (tr ti) (halves target)
    (destructuring-bind (ar ai) (halves a)
      (destructuring-bind (br bi) (halves b)
        (let ((inner (call 'matrix-columns a)) (columns (call 'matrix-columns b))
              (sr (float (realpart scale) 1d0)) (si (float (imagpart scale) 1d0)))
          (dotimes (i (call 'matrix-rows a) target)
            (dotimes (k inner)
              (let* ((from (+ (* i inner) k))
                     (x (- (* sr (aref ar from)) (* si (aref ai from))))
                     (y (+ (* sr (aref ai from)) (* si (aref ar from)))))
                (unless (and (zerop x) (zerop y))
                  (dotimes (j columns)
                    (let ((u (aref br (+ (* k columns) j))) (v (aref bi (+ (* k columns) j))))
                      (incf (aref tr (+ (* i columns) j)) (- (* x u) (* y v)))
                      (incf (aref ti (+ (* i columns) j)) (+ (* x v) (* y u))))))))))))))

(defun untuned-factorise (matrix)
  "The entries of L and U in two vectors, and the orders of the rows and the columns, for the square dense float MATRIX."
  (destructuring-bind (re im) (mapcar #'copy-seq (halves matrix))
    ;; CMUCL divides complex numbers in one way when it knows their type and in another when it doesn't
    (declare (type (simple-array double-float (*)) re im))
    (let* ((size (call 'matrix-rows matrix)) (rows (coerce (loop for i below size collect i) 'vector)) (columns (copy-seq rows)))
      (flet ((square (i j) (+ (* (aref re (+ (* i size) j)) (aref re (+ (* i size) j))) (* (aref im (+ (* i size) j)) (aref im (+ (* i size) j))))))
        (dotimes (step size (list re im rows columns))
          (let ((row step) (column step) (best 0d0))
            (loop for i from step below size
                  do (loop for j from step below size
                           do (when (> (square i j) best)
                                (setf best (square i j) row i column j))))
            (rotatef (aref rows row) (aref rows step))
            (rotatef (aref columns column) (aref columns step))
            (dolist (part (list re im))
              (dotimes (j size) (rotatef (aref part (+ (* row size) j)) (aref part (+ (* step size) j))))
              (dotimes (i size) (rotatef (aref part (+ (* i size) column)) (aref part (+ (* i size) step)))))
            (let ((inverse (/ (complex (aref re (* step (1+ size))) (aref im (* step (1+ size)))))))
              (loop for i from (1+ step) below size
                    do (let* ((place (+ (* i size) step)) (a (aref re place)) (b (aref im place))
                              (x (- (* a (realpart inverse)) (* b (imagpart inverse)))) (y (+ (* a (imagpart inverse)) (* b (realpart inverse)))))
                         (setf (aref re place) x (aref im place) y)
                         (loop for j from (1+ step) below size
                               do (let ((c (aref re (+ (* step size) j))) (d (aref im (+ (* step size) j))))
                                    (decf (aref re (+ (* i size) j)) (- (* x c) (* y d)))
                                    (decf (aref im (+ (* i size) j)) (+ (* x d) (* y c))))))))))))))

(deftest tuned-products
    (:suite contract :trials 40 :claim "Products, sums and inner products have the bits of the plain loops, with either factor dense or sparse")
  (with-prng (prng)
    (with-factors ((rows (one-of '(1 2 5 16 17 40))) (inner (one-of '(1 3 8 32 35))) (columns (integers 1 9)) (scale (one-of '(1 -3/7 #C(1/3 2)))))
      (let* ((a (dense (drawn-array prng rows inner :floats t))) (b (dense (drawn-array prng inner columns :floats t)))
             (start (dense (drawn-array prng rows columns :floats t)))
             (expected (halves (untuned-add-product (call 'copy-of start) scale a b))))
        (loop for (left right) in (list (list a b) (list (call 'sparse-of a) b) (list a (call 'sparse-of b)))
              do (expect (equalp expected (halves (call 'add-product (call 'copy-of start) scale left right)))))
        (expect (equalp (halves (untuned-add-product (call 'copy-of a) scale (call 'identity-matrix rows) a))
                        (halves (call 'add-scaled (call 'copy-of a) scale a))))
        (destructuring-bind (re im) (halves a)
          (expect-equal (complex (loop for x across re for y across im sum (+ (* x x) (* y y))) 0d0) (call 'inner-product a a)))))))

(deftest tuned-elimination
    (:suite contract :trials 40 :claim "Elimination takes the pivots of the plain loops, in their order, and has their bits")
  (with-prng (prng)
    (with-factors ((size (integers 1 14)) (signs (booleans)))
      ;; among entries of 1 and -1 many are the largest
      (let* ((matrix (dense (if signs
                                (table size size (lambda (i j) (declare (ignore i j)) (if (zerop (prng-below prng 2)) 1d0 -1d0)))
                                (plain-sum 1 (drawn-array prng size size :floats t) 1/7 (plain-identity size)))))
             (result (call 'factorise matrix :tolerance 0)))
        ;; one in many of these has no inverse
        (expect (<= 1 (call 'factorisation-rank result) size))
        (when (= size (call 'factorisation-rank result))
          (destructuring-bind (re im rows columns) (untuned-factorise matrix)
            (expect (equalp (list re im) (halves (cl-oqs/matrices::factorisation-factors result))))
            (expect (equalp rows (cl-oqs/matrices::factorisation-row-order result)))
            (expect (equalp columns (cl-oqs/matrices::factorisation-column-order result)))))))))

(deftest largest-entries-of-any-size
    (:suite contract :claim "The largest entry is found where its square is too large or too small for a double-float, and in a matrix of zeros")
  (dolist (size '(0 1d-200 1d-160 1d-139 1d-3 1 1d139 1d160 1d200))
    (expect (close-p size (call 'largest-entry (dense (table 2 2 (lambda (i j) (* (if (= 1 i j) 1 -1/2) size #C(0.6d0 0.8d0)))))) (* 1d-12 size)))))

(deftest largest-of-a-stretch
    (:suite contract :trials 20 :claim "The loops that look for the largest number find the first of the largest in their stretch, and 0 in a stretch of nothing")
  (with-factors ((seed (integers 0 *seeds*)) (low (integers 0 5)) (count (integers 0 6)))
    (destructuring-bind (re im) (halves (dense (drawn-array (make-prng seed) 1 11 :floats t)))
      (let* ((high (+ low count)) (squares (loop for i from low below high collect (+ (expt (aref re i) 2) (expt (aref im i) 2))))
             (most (reduce #'max squares :initial-value 0d0)))
        ;; by FUNCALL, for the functions themselves and not their copies in the callers
        (expect-equal (list most (+ low (or (and (plusp most) (position most squares)) 0)))
                      (multiple-value-list (funcall 'cl-oqs/matrices::largest-square re im low high)))
        (expect-equal (reduce #'max (map 'list #'abs re)) (funcall 'cl-oqs/matrices::largest-part re))))))
