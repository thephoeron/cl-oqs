;;;; src/loops.lisp

;;;; Copyright (c) 2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The loops over whole matrices in which solvers spend their time, and the choice among their forms.
;;;;
;;;; This file has the plain form of each loop, in standard Common Lisp.  It is the reference: src/vectors.lisp, which only SBCL
;;;; loads, has the same loops in vector code, and they give the same numbers to the last bit (ROADMAP.md, D17), because every entry
;;;; is the same sum in the same order.  The forms with a fused multiply-add round once where the others round twice, so their last
;;;; digits differ.  They run only when *FUSED-MULTIPLY-ADD* is true.
;;;;
;;;; A LOOPS object holds one form of each loop.  A public function of the library chooses one when it is called, binds *LOOPS* to it,
;;;; and every function that it calls uses that one, in worker threads too.
;;;;
;;;; Like the loops of src/rows.lisp these check nothing.  Their callers have checked the sizes.

(in-package #:cl-oqs/matrices)

;;; ------------------------------------------------------------------
;;; The plain loops

(defun add-sparse-rows (tr ti starts places ar ai br bi columns low high)
  "Add to the rows from LOW below HIGH of T, each of COLUMNS numbers, those of the product of a sparse matrix A and B.  Row I of A
has the numbers of AR and AI from (AREF STARTS I) below (AREF STARTS (1+ I)), in the columns PLACES."
  (declare (type double-vector tr ti ar ai br bi) (type index-vector starts places) (type index columns low high)
           (optimize (speed 3) (safety 0)))
  (loop for i of-type index from low below high
        do (loop for n of-type index from (aref starts i) below (the index (aref starts (1+ i)))
                 do (add-row tr ti (the index (* i columns)) (aref ar n) (aref ai n)
                             br bi (the index (* (the index (aref places n)) columns)) columns))))

(defconstant +inner-block+ 64
  "The number of rows of the second factor of a dense product that are used together, so that they stay in the cache.")

(defun add-dense-rows (tr ti ar ai br bi inner columns low high)
  "Add to the rows from LOW below HIGH of T, each of COLUMNS numbers, those of the product of A and B, whose common size is INNER."
  (declare (type double-vector tr ti ar ai br bi) (type index inner columns low high) (optimize (speed 3) (safety 0)))
  (loop for first of-type index from 0 below inner by +inner-block+
        do (loop for i of-type index from low below high
                 do (loop for k of-type index from first below (min inner (+ first +inner-block+))
                          do (let* ((from (the index (+ (the index (* i inner)) k))) (x (aref ar from)) (y (aref ai from)))
                               (unless (and (zerop x) (zerop y))
                                 (add-row tr ti (the index (* i columns)) x y br bi (the index (* k columns)) columns)))))))

(defun add-real-rows (target a b across inner columns low high)
  "Add to the rows from LOW below HIGH of TARGET, each of COLUMNS numbers, those of the product of A, whose rows begin ACROSS numbers apart, and B,
whose rows have COLUMNS numbers.  All numbers are real, and the common size is INNER."
  (declare (type double-vector target a b) (type index across inner columns low high) (optimize (speed 3) (safety 0)))
  (loop for first of-type index from 0 below inner by +inner-block+
        do (loop for i of-type index from low below high
                 do (loop for k of-type index from first below (min inner (+ first +inner-block+))
                          do (let ((x (aref a (the index (+ (the index (* i across)) k)))) (to (the index (* i columns))) (from (the index (* k columns))))
                               (declare (type index to from))
                               (dotimes (j columns)
                                 (setf (aref target (+ to j)) (+ (aref target (+ to j)) (* x (aref b (+ from j)))))))))))

(defconstant +slice+ 32
  "The number of rows in a slice of a SLICED-MAP.")

(defun apply-slices (target source starts offsets numbers pad a b other c)
  "Set TARGET to A times M SOURCE plus B times SOURCE plus C times OTHER, all but for the PAD numbers at each end.  M is in slices of
+SLICE+ rows.  Slice S has the entries P from (AREF STARTS S) below (AREF STARTS (1+ S)), and entry P has for each row of the slice the
number in column row + (AREF OFFSETS P), from NUMBERS, where those of P begin at P times +SLICE+.  TARGET may be OTHER, but not
SOURCE."
  (declare (type double-vector target source numbers other) (type place-vector starts offsets) (type index pad)
           (type double-float a b c) (optimize (speed 3) (safety 0)))
  (let ((sums (make-array +slice+ :element-type 'double-float)))
    (dotimes (s (1- (length starts)) target)
      (let ((base (the index (+ pad (the index (* +slice+ (the index s)))))))
        (fill sums 0d0)
        (loop for p of-type index from (aref starts s) below (aref starts (1+ s))
              do (let ((from (the index (* p +slice+))) (column (the index (+ base (aref offsets p)))))
                   (dotimes (row +slice+)
                     (setf (aref sums row) (+ (aref sums row) (* (aref numbers (+ from row)) (aref source (+ column row))))))))
        (dotimes (row +slice+)
          (let ((place (+ base row)))
            (setf (aref target place) (+ (+ (* a (aref sums row)) (* b (aref source place))) (* c (aref other place))))))))))

(defun sum-rows (target base weights rows count low high)
  "Set the numbers of TARGET from LOW below HIGH to those of BASE plus the sum of the first COUNT vectors in ROWS, each times its
number in WEIGHTS.  TARGET may be BASE."
  (declare (type double-vector target base weights) (type simple-vector rows) (type index count low high)
           (optimize (speed 3) (safety 0)))
  ;; by blocks that stay in the cache
  (loop for from of-type index from low below high by 256
        do (let ((end (min high (+ from 256))))
             (declare (type index end))
             (loop for i of-type index from from below end do (setf (aref target i) (aref base i)))
             (dotimes (k count)
               (let ((weight (aref weights k)) (row (svref rows k)))
                 (declare (type double-vector row))
                 (loop for i of-type index from from below end
                       do (setf (aref target i) (+ (aref target i) (* weight (aref row i)))))))))
  target)

(defun turn-numbers (target source cosines sines from count back)
  "Set the COUNT complex numbers of TARGET from FROM on, whose imaginary parts come after all of the real ones, to those of SOURCE, each
times that of COSINES and SINES in its place, or the conjugate of that when BACK is true.  TARGET may be SOURCE."
  (declare (type double-vector target source cosines sines) (type index from count) (optimize (speed 3) (safety 0)))
  (dotimes (i count target)
    (let* ((p (+ from i)) (q (+ p count)) (x (aref source p)) (y (aref source q)) (c (aref cosines i)) (s (aref sines i)))
      (if back
          (setf (aref target p) (+ (* x c) (* y s))
                (aref target q) (- (* y c) (* x s)))
          (setf (aref target p) (- (* x c) (* y s))
                (aref target q) (+ (* y c) (* x s)))))))

(defconstant +lanes+ 32
  "The number of sums, side by side, into which ADD-PRODUCTS goes.")

(defun add-products (sums x y count)
  "Add to each of the +LANES+ numbers SUMS the products of the numbers of X and Y in the same places, those of place I to sum (MOD I +LANES+), for the first
COUNT places."
  (declare (type double-vector sums x y) (type index count) (optimize (speed 3) (safety 0)))
  (dotimes (i count sums)
    (let ((lane (logand i (1- +lanes+))))
      (setf (aref sums lane) (+ (aref sums lane) (* (aref x i) (aref y i)))))))

(defun sum-errors (sums er ei ar ai br bi from distance count absolute relative)
  "Add to the eight numbers SUMS the squares that ERROR-SIZE describes, for COUNT complex numbers, number I to the sum (MOD I 8).  Their
real parts begin at FROM, and the imaginary ones DISTANCE after them."
  (declare (type double-vector sums er ei ar ai br bi) (type index from distance count) (type double-float absolute relative)
           (optimize (speed 3) (safety 0)))
  (dotimes (i count sums)
    (let* ((p (+ from i)) (q (+ p distance)) (lane (logand i 7))
           (square (max (+ (* (aref ar p) (aref ar p)) (* (aref ai q) (aref ai q)))
                        (+ (* (aref br p) (aref br p)) (* (aref bi q) (aref bi q)))))
           (scale (+ absolute (* relative (sqrt (the (double-float 0d0) square))))))
      (setf (aref sums lane) (+ (aref sums lane) (/ (+ (* (aref er p) (aref er p)) (* (aref ei q) (aref ei q)))
                                                    (* scale scale)))))))

;;; ------------------------------------------------------------------
;;; The choice

(defstruct (loops (:copier nil))
  "One form of each loop of this file."
  (name :plain :type keyword :read-only t)
  (sparse-rows #'add-sparse-rows :type function :read-only t)
  (dense-rows #'add-dense-rows :type function :read-only t)
  (real-rows #'add-real-rows :type function :read-only t)
  (slices #'apply-slices :type function :read-only t)
  (sum #'sum-rows :type function :read-only t)
  (products #'add-products :type function :read-only t)
  (turn #'turn-numbers :type function :read-only t)
  (errors #'sum-errors :type function :read-only t))

(defvar *fused-multiply-add* nil
  "True to let SBCL compute a product and a sum in one instruction where the processor has one.  That is faster for dense systems, and
rounds once instead of twice, so that the last digits of results differ from those of every other Lisp and processor.  Each public
function of the library reads it once, when it is called, and its worker threads follow.  Where there is no such instruction, it signals
the warning NO-FUSED-MULTIPLY-ADD and runs the plain loops.")

(defvar *loops* nil
  "The LOOPS in use, or NIL outside a public function of the library.")

(defvar *plain-loops* (make-loops)
  "The loops of this file.")

(defvar *loops-here* (list *plain-loops*)
  "The LOOPS that this processor can run and that give the same bits, the fastest first.")

(defvar *fused-loops-here* '()
  "The LOOPS with a fused multiply-add that this processor can run, the fastest first.")

(defun chosen-loops ()
  "The fastest LOOPS that *FUSED-MULTIPLY-ADD* allows."
  (or (and *fused-multiply-add*
           (or (first *fused-loops-here*)
               (warn 'no-fused-multiply-add)))
      (first *loops-here*)))

(declaim (inline loops-in-use))
(defun loops-in-use ()
  "The LOOPS that the public function chose which is being called."
  (or *loops* (first *loops-here*)))

(pushnew '*loops* *followed-variables*)

(defun sum-of-products (x y sums)
  "The sum of the products of the numbers of X and Y, vectors of one length, with the space SUMS for +LANES+ numbers."
  (declare (type double-vector x y sums))
  (fill sums 0d0)
  (funcall (loops-products (loops-in-use)) sums x y (length x))
  (let ((sum 0d0))
    (declare (type double-float sum))
    (dotimes (lane +lanes+ sum) (setf sum (+ sum (aref sums lane))))))
