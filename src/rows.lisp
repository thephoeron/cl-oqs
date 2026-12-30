;;;; src/rows.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The innermost loops of the linear algebra in floats, over a stretch of a row.  The benchmark spends most of its time here.
;;;;
;;;; They check nothing, so that a compiler can leave out its tests of types and bounds: every caller has to have checked, by the sizes
;;;; of its matrices, that all of the stretch is inside each vector.  Complex numbers are in two vectors, or two arguments, for the real
;;;; and the imaginary part.  tests/untuned.lisp has the same loops written plainly, and the suite compares the two bit by bit.

(in-package #:cl-oqs/matrices)

(deftype double-vector ()
  "A vector of double-floats, unboxed where the Lisp can."
  '(simple-array double-float (*)))

(deftype index-vector ()
  "A vector of indices."
  '(simple-array fixnum (*)))

(deftype index ()
  "A place in a vector, or how many there are, small enough that a sum of two is a fixnum."
  '(integer 0 #.(ash most-positive-fixnum -2)))

(declaim (inline add-row add-real-row add-scattered row-inner-product largest-square largest-part))

(defun add-row (tr ti to x y br bi from count)
  "Add X + i Y times the COUNT numbers of BR and BI from FROM on to those of TR and TI from TO on."
  (declare (type double-vector tr ti br bi) (type index to from count) (type double-float x y) (optimize (speed 3) (safety 0)))
  (dotimes (j count)
    (let ((u (aref br from)) (v (aref bi from)))
      (setf (aref tr to) (+ (aref tr to) (- (* x u) (* y v)))
            (aref ti to) (+ (aref ti to) (+ (* x v) (* y u))))
      (incf to)
      (incf from))))

(defun add-real-row (target weight source count)
  "Add the real WEIGHT times the first COUNT numbers of the vector SOURCE to those of TARGET."
  (declare (type double-vector target source) (type index count) (type double-float weight) (optimize (speed 3) (safety 0)))
  (dotimes (i count)
    (setf (aref target i) (+ (aref target i) (* weight (aref source i))))))

(defun add-scattered (tr ti to x y br bi places low high)
  "Add X + i Y times the numbers of BR and BI from LOW below HIGH to those of TR and TI at TO plus their PLACES."
  (declare (type double-vector tr ti br bi) (type index-vector places) (type index to low high) (type double-float x y)
           (optimize (speed 3) (safety 0)))
  (loop for n of-type index from low below high
        do (let ((u (aref br n)) (v (aref bi n)) (place (+ to (the index (aref places n)))))
             (setf (aref tr place) (+ (aref tr place) (- (* x u) (* y v)))
                   (aref ti place) (+ (aref ti place) (+ (* x v) (* y u)))))))

(defun row-inner-product (ar ai br bi count)
  "The sum of the first COUNT numbers of BR and BI, each times the conjugate of that of AR and AI, as two values."
  (declare (type double-vector ar ai br bi) (type index count) (optimize (speed 3) (safety 0)))
  (let ((re 0d0) (im 0d0))
    (declare (type double-float re im))
    (dotimes (i count (values re im))
      (let ((x (aref ar i)) (y (aref ai i)) (u (aref br i)) (v (aref bi i)))
        (setf re (+ re (+ (* x u) (* y v)))
              im (+ im (- (* x v) (* y u))))))))

(defun largest-part (vector)
  "The largest absolute value in VECTOR, or 0."
  (declare (type double-vector vector) (optimize (speed 3) (safety 0)))
  (let ((best 0d0))
    (declare (type double-float best))
    (dotimes (i (length vector) best)
      (let ((x (abs (aref vector i))))
        (when (> x best) (setf best x))))))

(defun largest-square (re im low high)
  "The largest square of an absolute value among the numbers of RE and IM from LOW below HIGH, or 0, and its first place, or LOW."
  (declare (type double-vector re im) (type index low high) (optimize (speed 3) (safety 0)))
  (let ((best 0d0) (place low))
    (declare (type double-float best) (type index place))
    (loop for i of-type index from low below high
          do (let* ((x (aref re i)) (y (aref im i)) (square (+ (* x x) (* y y))))
               (when (> square best) (setf best square place i))))
    (values best place)))

;;; ------------------------------------------------------------------
;;; Sparse columns
;;;
;;; Their callers have checked that a sparse matrix is square, and only src/sparse.lisp makes one, so every place in it is a row.

(deftype place-vector ()
  "A vector of places in a matrix, or of -1 for none, in half of the memory of an INDEX-VECTOR."
  '(simple-array (signed-byte 32) (*)))

(declaim (inline add-scattered-real))

(defun add-scattered-real (target weight values places low high)
  "Add the real WEIGHT times the numbers of VALUES from LOW below HIGH to those of TARGET at their PLACES."
  (declare (type double-vector target values) (type place-vector places) (type index low high) (type double-float weight)
           (optimize (speed 3) (safety 0)))
  (loop for n of-type index from low below high
        do (let ((place (aref places n)))
             (setf (aref target place) (+ (aref target place) (* weight (aref values n)))))))

(defun reach (root step starts places column-of marks stack top path heads)
  "Put ROOT, and each row that can be reached from it, on STACK below TOP, a row before those that it leads to, and return the new top.
Row I leads to the PLACES from (AREF STARTS C) below (AREF STARTS (1+ C)) for C = (AREF COLUMN-OF I), and to none when C is -1.  Rows
that have STEP in MARKS are left out, and get it there when they are found.  PATH and HEADS are work space."
  (declare (type place-vector starts places column-of marks stack path heads) (type (signed-byte 32) root step) (type index top)
           (optimize (speed 3) (safety 0)))
  (unless (= step (aref marks root))
    (let ((depth 0))
      (declare (type fixnum depth))
      (flet ((enter (row)
               (declare (type (signed-byte 32) row))
               (let ((column (aref column-of row)))
                 (setf (aref marks row) step
                       (aref path depth) row
                       (aref heads depth) (if (minusp column) 0 (aref starts column))))))
        (declare (inline enter))
        (enter root)
        (loop while (>= depth 0)
              do (let* ((row (aref path depth)) (column (aref column-of row)) (end (if (minusp column) 0 (aref starts (1+ column))))
                        (head (aref heads depth)))
                   (declare (type fixnum end head))
                   (loop while (and (< head end) (= step (aref marks (aref places head))))
                         do (incf head))
                   (cond ((< head end)
                          (setf (aref heads depth) (1+ head))
                          (incf depth)
                          (enter (aref places head)))
                         (t (decf depth)
                            (decf top)
                            (setf (aref stack top) row))))))))
  top)
