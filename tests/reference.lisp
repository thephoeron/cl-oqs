;;;; tests/reference.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Plain matrix code on ordinary arrays, by the definitions and in generic arithmetic,
;;;; to hold the library's against, and what the tests draw their matrices with.  It calls
;;;; nothing in the library.

(in-package #:cl-oqs/tests)

(defun table (rows columns function)
  "An array of ROWS and COLUMNS with the values of FUNCTION on the row and the column."
  (let ((array (make-array (list rows columns))))
    (dotimes (i rows array)
      (dotimes (j columns)
        (setf (aref array i j) (funcall function i j))))))

(defun rows (array)
  "The number of rows of ARRAY."
  (array-dimension array 0))

(defun columns (array)
  "The number of columns of ARRAY."
  (array-dimension array 1))

(defun plain-product (a b &rest more)
  "The product of the arrays A, B and MORE."
  (let ((c (table (rows a) (columns b)
                  (lambda (i j) (loop for k below (columns a) sum (* (aref a i k) (aref b k j)))))))
    (if more (apply #'plain-product c more) c)))

(defun plain-adjoint (a)
  "The conjugate transpose of the array A."
  (table (columns a) (rows a) (lambda (i j) (conjugate (aref a j i)))))

(defun plain-identity (size)
  "The identity with SIZE rows."
  (table size size (lambda (i j) (if (= i j) 1 0))))

(defun plain-sum (&rest weights-and-arrays)
  "The sum of arrays with weights, given in turn: weight, array and so on."
  (let ((first (second weights-and-arrays)))
    (table (rows first) (columns first)
           (lambda (i j) (loop for (w a) on weights-and-arrays by #'cddr sum (* w (aref a i j)))))))

(defun plain-kronecker (a b)
  "The Kronecker product of the arrays A and B."
  (table (* (rows a) (rows b)) (* (columns a) (columns b))
         (lambda (i j)
           (multiple-value-bind (i k) (floor i (rows b))
             (multiple-value-bind (j l) (floor j (columns b))
               (* (aref a i j) (aref b k l)))))))

(defun plain-trace (a)
  "The trace of the array A."
  (loop for i below (rows a) sum (aref a i i)))

(defun largest (a)
  "The largest absolute value in the array A."
  (loop for i below (array-total-size a) maximize (abs (row-major-aref a i))))

(defun distance (a b)
  "The largest absolute value in the difference of the arrays A and B, of one size."
  (if (equal (array-dimensions a) (array-dimensions b))
      (loop for i below (array-total-size a)
            maximize (abs (- (row-major-aref a i) (row-major-aref b i))))
      (error "The arrays have the dimensions ~S and ~S." (array-dimensions a) (array-dimensions b))))

(defun close-p (a b &optional (tolerance 1d-12))
  "True when the numbers or arrays A and B differ by at most TOLERANCE in every entry."
  (<= (if (arrayp a) (distance a b) (abs (- a b))) tolerance))

(defun same-p (a b)
  "True when A and B, arrays or numbers, hold the same rationals."
  (and (if (arrayp a) (loop for i below (array-total-size a) always (exact-number-p (row-major-aref a i)))
           (exact-number-p a))
       (equalp a b)))

(defun exact-number-p (value)
  "True when VALUE is a rational or a complex rational.  The parts are checked themselves: a Lisp
may upgrade (COMPLEX RATIONAL) so far that every complex number is of that type."
  (and (numberp value) (rationalp (realpart value)) (rationalp (imagpart value))))

(defun in-floats (a)
  "The array A with every entry a complex double-float."
  (table (rows a) (columns a) (lambda (i j) (coerce (aref a i j) '(complex double-float)))))

;;; Drawn matrices.  PRNG is one of cl-falsify's, seeded with a factor of the trial.

(defun drawn-rational (prng)
  "A rational between -3 and 3."
  (/ (- (prng-below prng 13) 6) (1+ (prng-below prng 4))))

(defun drawn-number (prng)
  "A complex rational, one time in four 0 and one time in four real."
  (case (prng-below prng 4)
    (0 0)
    (1 (drawn-rational prng))
    (t (complex (drawn-rational prng) (drawn-rational prng)))))

(defun drawn-array (prng rows columns &key floats)
  "An array of drawn numbers, in double-floats when FLOATS is true."
  (let ((array (table rows columns (lambda (i j) (declare (ignore i j)) (drawn-number prng)))))
    (if floats (in-floats array) array)))

(defun drawn-hermitian (prng size &key floats)
  "A drawn array that is its own adjoint."
  (let ((a (drawn-array prng size size)))
    (funcall (if floats #'in-floats #'identity) (plain-sum 1 a 1 (plain-adjoint a)))))

(defun drawn-positive (prng size rank &key floats)
  "A drawn Hermitian array of SIZE rows without negative eigenvalues, of at most RANK."
  (let ((a (drawn-array prng size rank)))
    (funcall (if floats #'in-floats #'identity) (plain-product a (plain-adjoint a)))))

(defun drawn-state (prng size &key (rank size) floats)
  "A drawn density matrix, of trace 1."
  (loop for a = (drawn-positive prng size rank)
        for trace = (plain-trace a)
        unless (zerop trace)
          return (funcall (if floats #'in-floats #'identity) (plain-sum (/ trace) a))))

(defparameter *seeds* (1- (expt 2 32))
  "The largest seed that the tests draw.")
