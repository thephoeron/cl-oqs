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

(defstruct (planes (:copier nil) (:constructor %make-planes (dimension count padding numbers)))
  "A state as a vector of COUNT reals, with PADDING zeros before and behind them: the real parts of its entries row by row, and the
imaginary parts.  The DIMENSION is NIL for some of these numbers alone."
  (dimension nil :type (or null index) :read-only t)
  (count 0 :type index :read-only t)
  (padding 0 :type index :read-only t)
  (numbers (%doubles 0) :type double-vector :read-only t))

(defun make-planes (dimension padding &optional (count (* 2 dimension dimension)))
  "A PLANES of zeros, for a state of DIMENSION levels, or for COUNT numbers when DIMENSION is NIL."
  (%make-planes dimension count padding (%doubles (+ count (* 2 padding)))))

(defmethod zero-like ((state planes))
  "Zeros, with the same padding."
  (make-planes (planes-dimension state) (planes-padding state) (planes-count state)))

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
             (+ low (planes-count target)))
    target))

(defmethod error-size (result (error planes) (a planes) (b planes) tolerances)
  "On vectors."
  (let ((count (floor (planes-count error) 2)) (sums (%doubles 8))
        (e (planes-numbers error)) (a (planes-numbers a)) (b (planes-numbers b)))
    (funcall (loops-errors (loops-in-use)) sums e e a a b b (planes-padding error) count count (aref tolerances 0) (aref tolerances 1))
    (setf (aref result 0) (%mean-of-sums sums count))
    result))

;;; ------------------------------------------------------------------
;;; The matrix

(defstruct (sliced-map (:copier nil) (:constructor %make-sliced-map))
  "A real matrix on the COUNT numbers of a PLANES, in slices."
  (count 0 :type index :read-only t)
  (padding 0 :type index :read-only t)
  (starts nil :type place-vector :read-only t)
  (offsets nil :type place-vector :read-only t)
  (numbers nil :type double-vector :read-only t))

(setf (documentation 'sliced-map-padding 'function) "The least padding of a PLANES for the SLICED-MAP.")

(defconstant +most-offsets+ 64
  "The offsets that a slice may have.  With more, products with the operators themselves are faster.")

(defstruct (%slicer (:copier nil) (:constructor %make-slicer (count starts)))
  "A SLICED-MAP in the making, on vectors of COUNT numbers."
  (count 0 :type index :read-only t)
  (starts nil :type place-vector :read-only t)
  (offsets (make-array 16 :element-type '(signed-byte 32)) :type place-vector)
  (numbers (%doubles (* +slice+ 16)) :type double-vector)
  (end 0 :type index)                   ; the offsets so far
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
    (let* ((offset (- column row)) (offsets (%slicer-offsets slicer)) (end (%slicer-end slicer)) (hint (%slicer-hint slicer))
           (place (if (and (< hint end) (= offset (aref offsets hint)))
                      hint
                      ;; neighbouring rows list their entries in the same order, so this is rare
                      (loop for p of-type index from (%slicer-first slicer) below end
                            when (= offset (aref offsets p)) return p
                            finally (return end)))))
      (declare (type fixnum offset) (type index end hint place))
      (when (= place end)
        (when (= end (length offsets)) (%make-room slicer (ash row #.(- (integer-length (1- +slice+))))))
        (setf (aref (%slicer-offsets slicer) end) offset
              (%slicer-end slicer) (1+ end)))
      (setf (%slicer-hint slicer) (1+ place))
      (let ((numbers (%slicer-numbers slicer)) (at (+ (the index (* place +slice+)) (logand row (1- +slice+)))))
        (declare (type double-vector numbers) (type index at))
        (setf (aref numbers at) (+ (aref numbers at) value))))))

(defun %begin-slicer (count)
  "A slicer for a map on COUNT numbers."
  (%make-slicer count (make-array (1+ (ceiling count +slice+)) :element-type '(signed-byte 32) :initial-element 0)))

(declaim (inline %begin-row))
(defun %begin-row (slicer row)
  "Go on to ROW.  The rows have to come in their order."
  (declare (type index row))
  (when (zerop (logand row (1- +slice+)))
    (setf (aref (%slicer-starts slicer) (ash row #.(- (integer-length (1- +slice+))))) (%slicer-end slicer)
          (%slicer-first slicer) (%slicer-end slicer)))
  (setf (%slicer-hint slicer) (%slicer-first slicer)))

(defun %finished-map (slicer)
  "The SLICED-MAP whose rows SLICER has."
  (let* ((starts (%slicer-starts slicer)) (offsets (%slicer-offsets slicer)) (end (%slicer-end slicer)) (largest 0))
    (declare (type index end largest))
    (setf (aref starts (1- (length starts))) end)
    (dotimes (p end) (setf largest (max largest (abs (aref offsets p)))))
    (%make-sliced-map :count (%slicer-count slicer) :padding (* +slice+ (1+ (ceiling largest +slice+)))
                      :starts starts :offsets offsets :numbers (%slicer-numbers slicer))))

(defun %put-row (slicer size g jumps i j imaginary)
  "Add what G and JUMPS, as in SLICED-MAP, do to the real part of entry (I, J), or to the imaginary one when IMAGINARY is true."
  (declare (type index size i j) (optimize (speed 3) (safety 0)))
  (let* ((plane (* size size)) (row (+ (the index (* i size)) j (if imaginary plane 0))))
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
sparse matrix in floats, or NIL for 0, and JUMPS a list of lists (R J) of a real number and a sparse matrix in floats."
  (let ((slicer (%begin-slicer (* 2 dimension dimension))) (row 0)
        (jumps (loop for (rate . matrix) in jumps collect (cons (coerce rate 'double-float) matrix))))
    (declare (type index row))
    (dolist (imaginary '(nil t))
      (dotimes (i dimension)
        (dotimes (j dimension)
          (%begin-row slicer row)
          (%put-row slicer dimension g jumps i j imaginary)
          (when (> (- (%slicer-end slicer) (%slicer-first slicer)) +most-offsets+)
            (return-from sliced-map nil))
          (incf row))))
    (%finished-map slicer)))

(defun sliced-map-size (map)
  "The largest absolute value of the numbers in the SLICED-MAP MAP."
  (largest-part (sliced-map-numbers map)))

(defun map-planes (map target source &optional (a 1d0) (b 0d0) (other source) (c 0d0))
  "Set TARGET to A times the image of SOURCE under MAP, plus B times SOURCE, plus C times OTHER, all PLANES with one padding, enough
for MAP.  TARGET may be OTHER, but not SOURCE.  Returns TARGET."
  (funcall (loops-slices (loops-in-use)) (planes-numbers target) (planes-numbers source)
           (sliced-map-starts map) (sliced-map-offsets map) (sliced-map-numbers map) (planes-padding source)
           a b (planes-numbers other) c)
  target)

;;; ------------------------------------------------------------------
;;; Other maps from one

(declaim (inline %map-row))
(defun %map-row (function map row)
  "Call FUNCTION with the column and the value of each number that isn't 0 in ROW of MAP."
  (declare (type function function) (type index row))
  (let* ((slice (ash row #.(- (integer-length (1- +slice+))))) (lane (logand row (1- +slice+)))
         (starts (sliced-map-starts map)) (offsets (sliced-map-offsets map)) (numbers (sliced-map-numbers map)))
    (loop for p of-type index from (aref starts slice) below (aref starts (1+ slice))
          do (let ((value (aref numbers (+ (the index (* +slice+ p)) lane))))
               (unless (zerop value)
                 (funcall function (the index (+ row (aref offsets p))) value))))))

(defun transposed-map (map)
  "The transpose of the SLICED-MAP MAP."
  (declare (optimize (speed 3) (safety 0)))
  (let* ((count (sliced-map-count map)) (slicer (%begin-slicer count)) (starts (make-array (+ 2 count) :element-type 'fixnum :initial-element 0)))
    (declare (type index count) (type index-vector starts))
    (dotimes (row count)
      (%map-row (lambda (column value) (declare (ignore value)) (incf (aref starts (+ 2 (the index column))))) map row))
    (loop for c of-type index from 2 to (1+ count)
          do (setf (aref starts c) (the index (+ (aref starts (1- c)) (aref starts c)))))
    ;; (AREF STARTS (1+ C)) is where the next number of column C goes, and at the end where those of column C + 1 begin
    (let* ((rows (make-array (aref starts (1+ count)) :element-type 'fixnum)) (values (%doubles (length rows))))
      (declare (type index-vector rows) (type double-vector values))
      (dotimes (row count)
        (%map-row (lambda (column value)
                    (declare (type index column) (type double-float value))
                    (let ((place (aref starts (1+ column))))
                      (setf (aref rows place) row
                            (aref values place) value
                            (aref starts (1+ column)) (the index (1+ place)))))
                  map row))
      (dotimes (row count (%finished-map slicer))
        (%begin-row slicer row)
        (loop for n of-type index from (aref starts row) below (aref starts (1+ row))
              do (%put slicer row (aref rows n) (aref values n)))))))

(defun needed-numbers (map seeds most)
  "The numbers of a state, in rising order, on which those in the list SEEDS depend when the state changes by MAP, or NIL when they are
more than MOST."
  (let ((marks (make-array (sliced-map-count map) :element-type 'bit :initial-element 0)) (left '()) (count 0))
    (declare (type index count most) (optimize (speed 3) (safety 0)))
    (flet ((mark (place)
             (declare (type index place))
             (when (zerop (aref marks place))
               (setf (aref marks place) 1)
               (push place left)
               (incf count))))
      (dolist (seed seeds) (mark seed))
      (loop while (and left (<= count most))
            do (%map-row (lambda (column value) (declare (ignore value)) (mark column)) map (pop left))))
    (when (<= count most)
      (let ((places (make-array count :element-type 'fixnum)) (n 0))
        (declare (type index n))
        (dotimes (place (length marks) places)
          (when (= 1 (aref marks place))
            (setf (aref places n) place
                  n (1+ n))))))))

(defun restricted-map (map places)
  "The SLICED-MAP that MAP is on the numbers at PLACES, a vector as NEEDED-NUMBERS gives it, in their order."
  (declare (type index-vector places) (optimize (speed 3) (safety 0)))
  (let ((slicer (%begin-slicer (length places))) (new (make-array (sliced-map-count map) :element-type 'fixnum :initial-element -1)))
    (declare (type index-vector new))
    (dotimes (n (length places)) (setf (aref new (aref places n)) n))
    (dotimes (n (length places) (%finished-map slicer))
      (%begin-row slicer n)
      (%map-row (lambda (column value)
                  (declare (type index column) (type double-float value))
                  (unless (minusp (aref new column))
                    (%put slicer n (aref new column) value)))
                map (aref places n)))))

(defun some-numbers (state places padding)
  "The numbers of STATE, a PLANES, at PLACES, as one with PADDING."
  (let ((result (make-planes nil padding (length places))) (from (planes-padding state)))
    (loop for place across (the index-vector places)
          for to from padding
          do (setf (aref (planes-numbers result) to) (aref (planes-numbers state) (+ from place))))
    result))

;;; ------------------------------------------------------------------
;;; Means

(defun mean-rows (matrix)
  "Two lists of conses (PLACE . WEIGHT): the real and the imaginary part of tr(MATRIX S) is the sum over them of WEIGHT times the number of
the state S at PLACE among those of a PLANES.  MATRIX is sparse and in floats."
  (let* ((size (matrix-rows matrix)) (plane (* size size)) (real '()) (imaginary '()))
    (flet ((term (place re im)
             (unless (zerop re) (push (cons place re) real))
             (unless (zerop im) (push (cons place im) imaginary))))
      (dotimes (i size (values real imaginary))
        (loop for n from (aref (sparse-matrix-starts matrix) i) below (aref (sparse-matrix-starts matrix) (1+ i))
              for place = (+ (* size (aref (sparse-matrix-places matrix) n)) i)
              for x = (aref (float-sparse-re matrix) n)
              for y = (aref (float-sparse-im matrix) n)
              do (term place x y)
                 (term (+ plane place) (- y) x))))))

(defun new-places (row places)
  "ROW, a list as MEAN-ROWS gives it, for the numbers at PLACES alone, which are in rising order."
  (flet ((find-place (place)
           (let ((low 0) (high (length places)))
             (loop while (< (1+ low) high)
                   do (let ((middle (ash (+ low high) -1)))
                        (if (<= (aref places middle) place) (setf low middle) (setf high middle))))
             low)))
    (loop for (place . weight) in row collect (cons (find-place place) weight))))

;;; ------------------------------------------------------------------
;;; A turning frame

(defstruct (turner (:copier nil) (:constructor %make-turner (frequencies)))
  "What turns entry (I, J) of a state by exp(-i (F_I - F_J) T), for the FREQUENCIES F, in which a Hamiltonian with F on its diagonal and
nothing else changes it in the time T.  The PHASES for the times that come again are kept."
  (frequencies nil :type double-vector :read-only t)
  (phases (make-hash-table :test 'eql) :read-only t))

(defconstant +most-phases+ 64
  "How many times a TURNER keeps the phases for.")

(defun make-turner (frequencies)
  "A TURNER for the list FREQUENCIES of reals."
  (let ((numbers (%doubles (length frequencies))))
    (loop for frequency in frequencies for i from 0 do (setf (aref numbers i) (coerce frequency 'double-float)))
    (%make-turner numbers)))

(defun %phases (turner time)
  "The cosines and the sines for each entry of a state that TURNER turns for TIME, as a cons of two vectors."
  (let ((phases (turner-phases turner)))
    (or (gethash time phases)
        (let* ((frequencies (turner-frequencies turner)) (size (length frequencies)) (c (%doubles size)) (s (%doubles size))
               (cosines (%doubles (* size size))) (sines (%doubles (* size size))))
          (declare (type double-vector frequencies c s cosines sines) (type double-float time) (type index size))
          (dotimes (i size)
            (let ((angle (* time (aref frequencies i))))
              (setf (aref c i) (cos angle) (aref s i) (- (sin angle)))))
          (dotimes (i size)
            (let ((x (aref c i)) (y (aref s i)) (row (the index (* i size))))
              (dotimes (j size)
                (let ((place (the index (+ row j))))
                  (setf (aref cosines place) (+ (* x (aref c j)) (* y (aref s j)))
                        (aref sines place) (- (* y (aref c j)) (* x (aref s j))))))))
          (when (>= (hash-table-count phases) +most-phases+) (clrhash phases))
          (setf (gethash time phases) (cons cosines sines))))))

(defun turn-into (target source turner time &optional back)
  "Give TARGET, a PLANES, the numbers of SOURCE turned by TURNER for TIME, or back when BACK is true.  TARGET may be SOURCE.  Returns
TARGET."
  (destructuring-bind (cosines . sines) (%phases turner time)
    (funcall (loops-turn (loops-in-use)) (planes-numbers target) (planes-numbers source) cosines sines
             (planes-padding target) (length cosines) back)
    target))
