;;;; src/slices.lisp

;;;; Copyright (c) 2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; A generator in Lindblad form as one sparse real matrix, for following states fast.
;;;;
;;;; A state of D levels is a vector of 2 D^2 real numbers here: the real parts of its entries, row by row, and then the imaginary
;;;; parts.  The generator L(S) = G S + S G* + sum of R J S J* is a real matrix on such vectors, and a sparse one for systems whose
;;;; parts each touch few others.  One product with it does what takes two or more products with each operator otherwise.
;;;;
;;;; The matrix is stored in slices of 32 rows.  Neighbouring rows mostly have their entries at the same distances from the diagonal, so
;;;; a slice has one list of such offsets, and 32 numbers for each of them, some of which may be 0.  Then a processor can compute
;;;; neighbouring rows at once, without looking up where each number of the state is.  A row's offset may lead outside the vector where its
;;;; number is 0, so a vector has padding, whose numbers stay 0, at both ends.
;;;;
;;;; A generator that depends on time is a sum of a few such matrices, each times a function of the time.

(in-package #:cl-oqs/matrices)

;;; ------------------------------------------------------------------
;;; States

(defstruct (planes (:copier nil) (:constructor %make-planes (dimension padding numbers)))
  "A state as a vector of reals: PADDING zeros, the real parts of its entries row by row, the imaginary parts, and zeros."
  (dimension 0 :type index :read-only t)
  (padding 0 :type index :read-only t)
  (numbers (%doubles 0) :type double-vector :read-only t))

(defun make-planes (dimension padding)
  "A PLANES of zeros."
  (%make-planes dimension padding (%doubles (+ (* 2 dimension dimension) (* 2 padding)))))

(defmethod zero-like ((state planes))
  "Zeros, with the same padding."
  (make-planes (planes-dimension state) (planes-padding state)))

(defmethod copy-into ((target planes) (source planes))
  "Number by number."
  (replace (planes-numbers target) (planes-numbers source))
  target)

(defmethod copy-into ((target planes) (source float-matrix))
  "The entries of a dense matrix of the same size."
  (let ((low (planes-padding target)) (numbers (planes-numbers target)))
    (%check-size source (planes-dimension target) (planes-dimension target))
    (replace numbers (float-matrix-re source) :start1 low)
    (replace numbers (float-matrix-im source) :start1 (+ low (length (float-matrix-re source))))
    target))

(defmethod copy-into ((target float-matrix) (source planes))
  "The mean of SOURCE and its adjoint, which is its own adjoint to the last digit."
  (let* ((size (planes-dimension source)) (from (planes-padding source)) (distance (* size size))
         (numbers (planes-numbers source)) (re (float-matrix-re target)) (im (float-matrix-im target)))
    (declare (type index size from distance) (type double-vector numbers re im))
    (%check-size target size size)
    (dotimes (i size target)
      (loop for j of-type index from i below size
            do (let* ((here (+ (the index (* i size)) j)) (there (+ (the index (* j size)) i)) (a (+ from here)) (b (+ from there))
                      (x (* 0.5d0 (+ (aref numbers a) (aref numbers b))))
                      (y (* 0.5d0 (- (aref numbers (+ a distance)) (aref numbers (+ b distance))))))
                 (declare (type index here there a b))
                 (setf (aref re here) x (aref re there) x
                       (aref im here) y (aref im there) (- y)))))))

(defmethod clear ((target planes))
  "Every number."
  (fill (planes-numbers target) 0d0)
  target)

(defmethod combine-into ((target planes) (base planes) weights matrices count)
  "On vectors."
  (let ((rows (make-array count)) (low (planes-padding target)))
    (declare (dynamic-extent rows))
    (dotimes (k count) (setf (svref rows k) (planes-numbers (svref matrices k))))
    (funcall (loops-sum (loops-in-use)) (planes-numbers target) (planes-numbers base) weights rows count low
             (+ low (* 2 (expt (planes-dimension target) 2))))
    target))

(defmethod error-size (result (error planes) (a planes) (b planes) tolerances)
  "On vectors."
  (let ((count (expt (planes-dimension error) 2)) (sums (%doubles 8))
        (e (planes-numbers error)) (a (planes-numbers a)) (b (planes-numbers b)))
    (funcall (loops-errors (loops-in-use)) sums e e a a b b (planes-padding error) count count (aref tolerances 0) (aref tolerances 1))
    (setf (aref result 0) (%mean-of-sums sums count))
    result))

;;; ------------------------------------------------------------------
;;; The matrix

(defstruct (sliced-map (:copier nil) (:constructor %make-sliced-map))
  "A real matrix on the numbers of a PLANES, in slices."
  (dimension 0 :type index :read-only t)
  (padding 0 :type index :read-only t)
  (starts nil :type place-vector :read-only t)
  (offsets nil :type place-vector :read-only t)
  (numbers nil :type double-vector :read-only t))

(setf (documentation 'sliced-map-padding 'function) "The least padding of a PLANES for the SLICED-MAP.")

(defconstant +most-offsets+ 64
  "The offsets that a slice may have.  With more, products with the operators themselves are faster.")

(defstruct (%slicer (:copier nil) (:constructor %make-slicer (size starts)))
  "A SLICED-MAP in the making."
  (size 0 :type index :read-only t)
  (starts nil :type place-vector :read-only t)
  (offsets (make-array 16 :element-type '(signed-byte 32)) :type place-vector)
  (numbers (%doubles (* +slice+ 16)) :type double-vector)
  (count 0 :type index)                 ; the offsets so far
  (first 0 :type index)                 ; the first one of this slice
  (hint 0 :type index))                 ; where the next one probably is

(defun %make-room (slicer slice)
  "Make at least twice the room in SLICER, which is at the slice numbered SLICE, and as much as all of them need if they are alike."
  (let* ((room (length (%slicer-offsets slicer)))
         (room (max (* 2 room) (ceiling (* 9/8 room (1- (length (%slicer-starts slicer)))) (1+ slice)))))
    (setf (%slicer-offsets slicer) (replace (make-array room :element-type '(signed-byte 32)) (%slicer-offsets slicer))
          (%slicer-numbers slicer) (replace (%doubles (* +slice+ room)) (%slicer-numbers slicer)))))

(declaim (inline %put))
(defun %put (slicer row column value)
  "Add VALUE to the number in ROW, which is in the last slice of SLICER, and COLUMN."
  (declare (type index row column) (type double-float value) (optimize (speed 3) (safety 0)))
  (unless (zerop value)
    (let* ((offset (- column row)) (offsets (%slicer-offsets slicer)) (count (%slicer-count slicer)) (hint (%slicer-hint slicer))
           (place (if (and (< hint count) (= offset (aref offsets hint)))
                      hint
                      ;; neighbouring rows list their entries in the same order, so this is rare
                      (loop for p of-type index from (%slicer-first slicer) below count
                            when (= offset (aref offsets p)) return p
                            finally (return count)))))
      (declare (type fixnum offset) (type index count hint place))
      (when (= place count)
        (when (= count (length offsets)) (%make-room slicer (ash row #.(- (integer-length (1- +slice+))))))
        (setf (aref (%slicer-offsets slicer) count) offset
              (%slicer-count slicer) (1+ count)))
      (setf (%slicer-hint slicer) (1+ place))
      (let ((numbers (%slicer-numbers slicer)) (at (+ (the index (* place +slice+)) (logand row (1- +slice+)))))
        (declare (type double-vector numbers) (type index at))
        (setf (aref numbers at) (+ (aref numbers at) value))))))

(defun %put-row (slicer g jumps i j imaginary)
  "Add what G and JUMPS, as in SLICED-MAP, do to the real part of entry (I, J), or to the imaginary one when IMAGINARY is true."
  (declare (type index i j) (optimize (speed 3) (safety 0)))
  (let* ((size (%slicer-size slicer)) (plane (* size size)) (row (+ (the index (* i size)) j (if imaginary plane 0))))
    (declare (type index size plane row))
    (flet ((term (k l x y)
             ;; X + i Y times entry (K, L)
             (declare (type index k l) (type double-float x y))
             (let ((column (+ (the index (* k size)) l)))
               (declare (type index column))
               (cond (imaginary (%put slicer row (+ column plane) x)
                                (%put slicer row column y))
                     (t (%put slicer row column x)
                        (%put slicer row (+ column plane) (- y)))))))
      (when g
        (let ((starts (sparse-matrix-starts g)) (places (sparse-matrix-places g)) (re (float-sparse-re g)) (im (float-sparse-im g)))
          (declare (type index-vector starts places) (type double-vector re im))
          (loop for n of-type index from (aref starts i) below (aref starts (1+ i))
                do (term (aref places n) j (aref re n) (aref im n)))
          (loop for n of-type index from (aref starts j) below (aref starts (1+ j))
                do (term i (aref places n) (aref re n) (- (aref im n))))))
      (loop for (rate jump) in jumps
            do (let ((starts (sparse-matrix-starts jump)) (places (sparse-matrix-places jump))
                     (re (float-sparse-re jump)) (im (float-sparse-im jump)) (rate rate))
                 (declare (type index-vector starts places) (type double-vector re im) (type double-float rate))
                 (loop for n of-type index from (aref starts i) below (aref starts (1+ i))
                       for x of-type double-float = (* rate (aref re n))
                       for y of-type double-float = (* rate (aref im n))
                       do (loop for m of-type index from (aref starts j) below (aref starts (1+ j))
                                do (let ((u (aref re m)) (v (aref im m)))
                                     (term (aref places n) (aref places m)
                                           (+ (* x u) (* y v)) (- (* y u) (* x v)))))))))))

(defun sliced-map (dimension g jumps)
  "L(S) = G S + S G* + sum of R J S J* as a SLICED-MAP on states of DIMENSION, or NIL when it isn't sparse enough for one.  G is a
sparse matrix in floats, or NIL for 0, and JUMPS a list of lists (R J) of a double-float and a sparse matrix in floats."
  (let* ((plane (* dimension dimension)) (rows (* 2 plane)) (slices (ceiling rows +slice+))
         (slicer (%make-slicer dimension (make-array (1+ slices) :element-type '(signed-byte 32) :initial-element 0)))
         (starts (%slicer-starts slicer)) (row 0))
    (declare (type index plane rows slices row))
    (dolist (imaginary '(nil t))
      (dotimes (i dimension)
        (dotimes (j dimension)
          (when (zerop (logand row (1- +slice+)))
            (setf (aref starts (ash row (- (integer-length (1- +slice+))))) (%slicer-count slicer)
                  (%slicer-first slicer) (%slicer-count slicer)))
          (setf (%slicer-hint slicer) (%slicer-first slicer))
          (%put-row slicer g jumps i j imaginary)
          (when (> (- (%slicer-count slicer) (%slicer-first slicer)) +most-offsets+)
            (return-from sliced-map nil))
          (incf row))))
    (setf (aref starts slices) (%slicer-count slicer))
    (let* ((offsets (%slicer-offsets slicer))
           (largest (loop for p below (%slicer-count slicer) maximize (abs (aref offsets p)))))
      (%make-sliced-map :dimension dimension
                        :padding (* +slice+ (1+ (ceiling (or largest 0) +slice+)))
                        :starts starts :offsets offsets :numbers (%slicer-numbers slicer)))))

(defun map-planes (map target source &optional (a 1d0) (b 0d0) (other source) (c 0d0))
  "Set TARGET to A times the image of SOURCE under MAP, plus B times SOURCE, plus C times OTHER, all PLANES with one padding, enough
for MAP.  TARGET may be OTHER, but not SOURCE.  Returns TARGET."
  (funcall (loops-slices (loops-in-use)) (planes-numbers target) (planes-numbers source)
           (sliced-map-starts map) (sliced-map-offsets map) (sliced-map-numbers map) (planes-padding source)
           a b (planes-numbers other) c)
  target)
