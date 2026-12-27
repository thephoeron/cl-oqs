;;;; src/arguments.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Checks of what a caller hands in, and the crossing between ordinary arrays, which
;;;; the exported operators take and return, and the matrices of the internal package.

(in-package #:cl-oqs)

(defun %refuse (operator name value expected)
  "Signal ARGUMENT-ERROR from OPERATOR about its argument NAME."
  (error 'argument-error :operator operator :name name :value value :expected expected))

(defun %check-count (operator name value &optional (least 1))
  "VALUE, an integer that is at least LEAST.  Anything else is an ARGUMENT-ERROR."
  (if (and (integerp value) (>= value least))
      value
      (%refuse operator name value (format nil "an integer that is at least ~D" least))))

(defun %finite-real-p (value)
  "True when VALUE is a real that a double-float can hold."
  (and (realp value)
       (handler-case (<= (- most-positive-double-float) (coerce value 'double-float)
                         most-positive-double-float)
         (error () nil))))

(defun %check-real (operator name value &key (least nil) (above nil))
  "VALUE, a finite real, at least LEAST and more than ABOVE where they are given.  Anything
else is an ARGUMENT-ERROR."
  (if (and (%finite-real-p value) (or (null least) (>= value least)) (or (null above) (> value above)))
      value
      (%refuse operator name value
               (format nil "a finite real number~@[ that is at least ~D~]~@[ above ~D~]" least above))))

(defun %proper-list-p (object)
  "True when OBJECT is a list that ends in NIL."
  (and (listp object) (ignore-errors (list-length object)) (null (cdr (last object)))))

(defun %check-list (operator name value)
  "VALUE, a proper list.  Anything else is an ARGUMENT-ERROR."
  (if (%proper-list-p value) value (%refuse operator name value "a list")))

(defun %matrix (operator name array &key (kind :any) dimension)
  "The matrix with the entries of ARRAY, square with DIMENSION rows when that is given.  KIND is
as in MATRIX-OF.  The conditions name OPERATOR and its argument NAME."
  (let ((matrix (matrix-of array :kind kind :operator operator :name name)))
    (when (and dimension (not (equal (array-dimensions array) (list dimension dimension))))
      (error 'dimension-mismatch :operator operator :expected (list dimension dimension)
                                 :actual (array-dimensions array)))
    matrix))

(defun %square-matrix (operator name array &key (kind :any))
  "The matrix with the entries of ARRAY, which has as many rows as columns."
  (let ((matrix (matrix-of array :kind kind :operator operator :name name)))
    (unless (= (matrix-rows matrix) (matrix-columns matrix))
      (%refuse operator name array "a square matrix"))
    matrix))

(defparameter *hermitian-tolerance* 1d-10
  "How far a matrix that has to be its own adjoint may be from it, as a part of its largest
entry.  In rationals nothing but the adjoint itself will do.")

(defun %check-hermitian (operator matrix)
  "MATRIX, when it is its own adjoint within the tolerance.  Anything else is a NOT-HERMITIAN."
  (let ((deviation (asymmetry matrix))
        (tolerance (if (exact-p matrix) 0 (* *hermitian-tolerance* (largest-entry matrix)))))
    (when (> deviation tolerance)
      (error 'not-hermitian :operator operator :deviation deviation :tolerance tolerance))
    matrix))

(defun %vector-column (operator name vector &key (kind :any))
  "The matrix of one column with the entries of VECTOR."
  (unless (and (vectorp vector) (plusp (length vector)) (every #'numberp vector))
    (%refuse operator name vector "a vector of numbers"))
  (let ((array (make-array (list (length vector) 1))))
    (dotimes (i (length vector)) (setf (aref array i 0) (aref vector i)))
    (matrix-of array :kind kind :operator operator :name name)))

(defun %column-vector (column)
  "A fresh vector with the entries of COLUMN, a matrix of one column."
  (let* ((array (array-of column))
         (vector (make-array (array-dimension array 0) :element-type (array-element-type array)
                                                       :initial-element (aref array 0 0))))
    (dotimes (i (length vector) vector) (setf (aref vector i) (aref array i 0)))))

(defun %state-matrix (operator name state &key (kind :any) dimension)
  "The density matrix of STATE: a square Hermitian array, or a vector V, which stands for
V V*.  With DIMENSION it has that many rows."
  (let ((matrix (if (vectorp state)
                    (let ((column (%vector-column operator name state :kind kind)))
                      (product column (adjoint column)))
                    (%square-matrix operator name state :kind kind))))
    (when (and dimension (/= dimension (matrix-rows matrix)))
      (error 'dimension-mismatch :operator operator :expected (list dimension dimension)
                                 :actual (list (matrix-rows matrix) (matrix-columns matrix))))
    (%check-hermitian operator matrix)))

(defun %copied-doubles (operator name array &optional columns rows)
  "A copy of the two-dimensional ARRAY of finite reals, with double-floats in it, of ROWS and COLUMNS if given."
  (unless (and (arrayp array) (= 2 (array-rank array)) (plusp (array-total-size array))
               (loop for i below (array-total-size array) always (%finite-real-p (row-major-aref array i))))
    (%refuse operator name array "a two-dimensional array of finite reals"))
  (loop for (wanted axis) in (list (list rows 0) (list columns 1))
        do (when (and wanted (/= wanted (array-dimension array axis)))
             (error 'dimension-mismatch :operator operator :expected wanted :actual (array-dimension array axis))))
  (let ((copy (make-array (array-dimensions array) :element-type 'double-float)))
    (dotimes (i (array-total-size array) copy) (setf (row-major-aref copy i) (%double (row-major-aref array i))))))

(defun %check-seed (operator seed run)
  "Check SEED and the number RUN."
  (unless (typep seed 'seed) (%refuse operator 'seed seed "an integer from 0 below 2 to the 8128"))
  (unless (typep run 'run-number) (%refuse operator 'run run "an integer from 0 below 2 to the 64")))
