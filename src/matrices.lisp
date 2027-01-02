;;;; src/matrices.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The storage of matrices, their arithmetic, and how they are made from
;;;; ordinary arrays.  Internal to the library.  docs/matrices.md has the
;;;; contract of each operation that the rest of the library may call.
;;;;
;;;; There are four kinds, by two choices:
;;;;
;;;;   FLOAT-MATRIX   dense, two vectors of double-floats, real and imaginary
;;;;   EXACT-MATRIX   dense, one vector of rationals and complex rationals
;;;;   FLOAT-SPARSE   rows of nonzero entries, as two vectors of double-floats
;;;;   EXACT-SPARSE   the same with a vector of rationals
;;;;
;;;; All are stored row by row.  An operation on a float and an exact matrix
;;;; first turns the exact one into floats.

(in-package #:cl-oqs/matrices)

;;; ------------------------------------------------------------------
;;; Results too small for a double-float
;;;
;;; Tails of pulses and states that have nearly decayed give products below 1e-308.  Most Lisps make them 0, or nearly so.  CLISP and
;;; ABCL signal an error by default.  CLISP's switch is a special variable.  ABCL's is one for the whole program, so it is off for
;;; as long as any thread is within the macro below.

#+abcl
(progn
  (defvar *within* (cons 0 t) "How many calls are within WITHOUT-UNDERFLOW, and the switch as it was before the first.")
  (defvar *within-lock* (threads:make-thread-lock) "To be held by who changes *WITHIN*.")
  (defun %enter ()
    "Turn the switch off."
    (threads:with-thread-lock (*within-lock*)
      (when (= 1 (incf (car *within*)))
        (setf (cdr *within*) (sys:float-underflow-mode))
        (sys:float-underflow-mode nil))))
  (defun %leave ()
    "Turn the switch to what it was, after the last call."
    (threads:with-thread-lock (*within-lock*)
      (when (zerop (decf (car *within*)))
        (sys:float-underflow-mode (cdr *within*))))))

(defmacro without-underflow (&body body)
  "The values of BODY, in which a result too small for a double-float is 0 on every Lisp, and no error.  Every public function that
computes is in one, so the outermost one also chooses the loops for all of them, by *FUSED-MULTIPLY-ADD*."
  (let ((body `(let ((*loops* (or *loops* (chosen-loops)))) ,@body)))
    #+clisp `(ext:without-floating-point-underflow ,body)
    #+abcl `(progn (%enter) (unwind-protect ,body (%leave)))
    #-(or clisp abcl) body))

;;; ------------------------------------------------------------------
;;; Storage

(defstruct (matrix (:constructor nil) (:copier nil))
  "A matrix of any kind."
  (rows 0 :type fixnum :read-only t)
  (columns 0 :type fixnum :read-only t))

(setf (documentation 'matrix-rows 'function) "The number of rows of a matrix."
      (documentation 'matrix-columns 'function) "The number of columns of a matrix.")

(defstruct (float-matrix (:include matrix) (:copier nil)
                         (:constructor %float-matrix (rows columns re im)))
  "A dense matrix of complex double-floats, their parts in two vectors."
  (re (error "no real parts") :type double-vector :read-only t)
  (im (error "no imaginary parts") :type double-vector :read-only t))

(defstruct (exact-matrix (:include matrix) (:copier nil)
                         (:constructor %exact-matrix (rows columns entries)))
  "A dense matrix of rationals and complex rationals."
  (entries (error "no entries") :type simple-vector :read-only t))

(defstruct (sparse-matrix (:include matrix) (:constructor nil) (:copier nil))
  "A matrix kept as the nonzero entries of its rows.  Those of row I are numbered from
(AREF STARTS I) below (AREF STARTS (1+ I)), and PLACES has their columns, in rising order."
  (starts (error "no starts") :type index-vector :read-only t)
  (places (error "no places") :type index-vector :read-only t))

(defstruct (float-sparse (:include sparse-matrix) (:copier nil)
                         (:constructor %float-sparse (rows columns starts places re im)))
  "A sparse matrix of complex double-floats."
  (re (error "no real parts") :type double-vector :read-only t)
  (im (error "no imaginary parts") :type double-vector :read-only t))

(defstruct (exact-sparse (:include sparse-matrix) (:copier nil)
                         (:constructor %exact-sparse (rows columns starts places entries)))
  "A sparse matrix of rationals and complex rationals."
  (entries (error "no entries") :type simple-vector :read-only t))

(defmethod print-object ((matrix matrix) stream)
  "The kind and the size of MATRIX, and no entries."
  (print-unreadable-object (matrix stream :type t)
    (format stream "~D x ~D" (matrix-rows matrix) (matrix-columns matrix))))

(defun exact-p (matrix)
  "True when MATRIX holds rationals."
  (or (exact-matrix-p matrix) (exact-sparse-p matrix)))

(defun sparse-p (matrix)
  "True when MATRIX is sparse."
  (sparse-matrix-p matrix))

(defun %doubles (count)
  "A fresh vector of COUNT zeros."
  (make-array count :element-type 'double-float :initial-element 0d0))

(defun zero-matrix (rows columns &optional exact)
  "A fresh dense matrix of zeros, of rationals when EXACT is true."
  (let ((size (* rows columns)))
    (if exact
        (%exact-matrix rows columns (make-array size :initial-element 0))
        (%float-matrix rows columns (%doubles size) (%doubles size)))))

(defgeneric zero-like (matrix)
  (:documentation "A fresh dense matrix of zeros with the size and the kind of number of MATRIX.")
  (:method ((matrix matrix))
    "In floats or rationals."
    (zero-matrix (matrix-rows matrix) (matrix-columns matrix) (exact-p matrix))))

(defun %check-size (matrix rows columns)
  "Signal DIMENSION-MISMATCH unless MATRIX has the size ROWS by COLUMNS."
  (unless (and (= rows (matrix-rows matrix)) (= columns (matrix-columns matrix)))
    (error 'dimension-mismatch :expected (list rows columns)
                               :actual (list (matrix-rows matrix) (matrix-columns matrix)))))

(defun %check-square (matrix)
  "The number of rows of MATRIX.  Signal DIMENSION-MISMATCH unless it is square."
  (%check-size matrix (matrix-rows matrix) (matrix-rows matrix))
  (matrix-rows matrix))

(defun %check-same-kind (target &rest matrices)
  "Signal an error unless each of MATRICES has the kind of number of TARGET.  It would
be a fault of the library."
  (dolist (matrix matrices)
    (assert (eq (exact-p target) (exact-p matrix)) ()
            "~S and ~S hold different kinds of number." target matrix)))

;;; ------------------------------------------------------------------
;;; From arrays to matrices, and back

(defparameter *complex-arrays-p* (not (eq t (upgraded-array-element-type '(complex double-float))))
  "True when this Lisp has arrays that hold nothing but complex double-floats.  Where it has none, a general array is of their type too, so
no loop may take the type for a promise about the entries.")

(defun %exact-number-p (value)
  "True when VALUE is a rational or a complex rational.  The parts are checked themselves: a Lisp
may upgrade (COMPLEX RATIONAL) so far that every complex number is of that type."
  (typecase value
    (fixnum t)
    (float nil)
    (t (and (numberp value) (rationalp (realpart value)) (rationalp (imagpart value))))))

(defun %finite-double (value)
  "VALUE, a real, as a double-float, or NIL when it isn't a finite one.  Lisps differ
on overflow: some signal an error, and others return an infinity."
  (handler-case
      (let ((x (coerce value 'double-float)))
        (and (<= (- most-positive-double-float) x most-positive-double-float) x))
    (error () nil)))

(defun %plainly-finite-p (array)
  "True when the two-dimensional ARRAY is of a usual kind and a quick look finds only finite numbers in it.  NIL doesn't say that anything
is wrong: there may be ratios, large integers, or a kind of array that isn't looked at here."
  (flet ((fits (x)
           (declare (type double-float x))
           (<= (abs x) most-positive-double-float)))
    (declare (inline fits))
    ;; a Lisp may signal an error for a comparison with a NaN
    (handler-case
        (cond ((and *complex-arrays-p* (typep array '(simple-array (complex double-float) (* *))))
               (locally (declare (type (simple-array (complex double-float) (* *)) array) (optimize speed))
                 (dotimes (i (array-total-size array) t)
                   (let ((value (row-major-aref array i)))
                     (unless (and (fits (realpart value)) (fits (imagpart value))) (return nil))))))
              ((typep array '(simple-array t (* *)))
               (locally (declare (type (simple-array t (* *)) array) (optimize speed))
                 (dotimes (i (array-total-size array) t)
                   (let ((value (row-major-aref array i)))
                     (unless (typecase value
                               (fixnum t)
                               (double-float (fits value)))
                       (return nil)))))))
      (error () nil))))

(defun %array-problem (array)
  "NIL when ARRAY is a two-dimensional array of numbers with at least one row and column,
all finite in double-floats, or else a string that says what it should be."
  (cond ((not (and (arrayp array) (= 2 (array-rank array)) (plusp (array-total-size array))))
         "a two-dimensional array with at least one row and column")
        ((%plainly-finite-p array) nil)
        ((loop for i below (array-total-size array)
               for value = (row-major-aref array i)
               thereis (not (and (numberp value)
                                 (%finite-double (realpart value))
                                 (%finite-double (imagpart value)))))
         "an array of finite numbers")))

(defun %exact-array-p (array)
  "True when every entry of ARRAY is a rational or a complex rational."
  (flet ((exact-p (array)
           (loop for i below (array-total-size array)
                 always (%exact-number-p (row-major-aref array i)))))
    (declare (inline exact-p))
    ;; the usual kind of array, whose entries a compiler reaches faster when it knows that
    (if (typep array '(simple-array t (* *)))
        (exact-p (the (simple-array t (* *)) array))
        (exact-p array))))

(defun matrix-of (array &key (kind :any) (operator nil) (name 'matrix))
  "A fresh dense matrix with the entries of ARRAY, a two-dimensional array of numbers.
KIND is :FLOAT, or :ANY for rationals when every entry is rational and floats otherwise.
Signals ARGUMENT-ERROR for anything else, about the argument NAME of OPERATOR."
  (let ((problem (%array-problem array)))
    (when problem
      (error 'argument-error :operator operator :name name :value array :expected problem)))
  (let* ((rows (array-dimension array 0))
         (columns (array-dimension array 1))
         (result (zero-matrix rows columns (and (eq kind :any) (%exact-array-p array)))))
    (if (exact-p result)
        (let ((entries (exact-matrix-entries result)))
          (declare (type simple-vector entries))
          (if (typep array '(simple-array t (* *)))
              (locally (declare (type (simple-array t (* *)) array))
                (dotimes (i (length entries) result) (setf (svref entries i) (row-major-aref array i))))
              (dotimes (i (length entries) result) (setf (svref entries i) (row-major-aref array i)))))
        (let ((re (float-matrix-re result)) (im (float-matrix-im result)))
          (declare (type double-vector re im))
          (if (and *complex-arrays-p* (typep array '(simple-array (complex double-float) (* *))))
              (locally (declare (type (simple-array (complex double-float) (* *)) array) (optimize speed))
                (dotimes (i (length re) result)
                  (let ((value (row-major-aref array i)))
                    (setf (aref re i) (realpart value)
                          (aref im i) (imagpart value)))))
              (dotimes (i (length re) result)
                (let ((value (row-major-aref array i)))
                  (typecase value
                    (fixnum (setf (aref re i) (coerce value 'double-float)))
                    (double-float (setf (aref re i) value))
                    (t (setf (aref re i) (%finite-double (realpart value))
                             (aref im i) (%finite-double (imagpart value))))))))))))

(defun array-of (matrix)
  "A fresh two-dimensional array with the entries of MATRIX: complex double-floats, or
rationals and complex rationals."
  (let ((dimensions (list (matrix-rows matrix) (matrix-columns matrix)))
        (dense (dense-of matrix)))
    (if (exact-p dense)
        (let ((array (make-array dimensions :initial-element 0)) (entries (exact-matrix-entries dense)))
          (declare (type (simple-array t (* *)) array) (type simple-vector entries))
          (dotimes (i (length entries) array)
            (setf (row-major-aref array i) (svref entries i))))
        (let ((array (make-array dimensions :element-type '(complex double-float)
                                            :initial-element #C(0d0 0d0)))
              (re (float-matrix-re dense))
              (im (float-matrix-im dense)))
          (declare (type (simple-array (complex double-float) (* *)) array) (type double-vector re im) (optimize speed))
          (dotimes (i (length re) array)
            (setf (row-major-aref array i) (complex (aref re i) (aref im i))))))))

(defun %sparse-pattern (rows columns nonzero-p)
  "The starts and the places of a sparse matrix of ROWS and COLUMNS whose entry at a place in
row-major order is kept when NONZERO-P is true of that place."
  (declare (type function nonzero-p) (type index rows columns))
  (let ((starts (make-array (1+ rows) :element-type 'fixnum :initial-element 0)) (count 0) (place 0))
    (declare (type index count place))
    (dotimes (i rows)
      (dotimes (j columns)
        (when (funcall nonzero-p place) (incf count))
        (incf place))
      (setf (aref starts (1+ i)) count))
    (let ((places (make-array count :element-type 'fixnum)))
      (setf count 0
            place 0)
      (dotimes (i rows (values starts places))
        (dotimes (j columns)
          (when (funcall nonzero-p place)
            (setf (aref places count) j)
            (incf count))
          (incf place))))))

(defgeneric sparse-of (matrix)
  (:documentation "MATRIX as a sparse matrix of the same kind of number.")
  (:method ((matrix sparse-matrix))
    "MATRIX itself."
    matrix)
  (:method ((matrix float-matrix))
    "A sparse matrix of floats."
    (let* ((rows (matrix-rows matrix))
           (columns (matrix-columns matrix))
           (re (float-matrix-re matrix))
           (im (float-matrix-im matrix)))
      (declare (type double-vector re im))
      (multiple-value-bind (starts places)
          (%sparse-pattern rows columns
                           (lambda (i)
                             (declare (type index i))
                             (not (and (zerop (aref re i)) (zerop (aref im i))))))
        (let ((new-re (%doubles (length places)))
              (new-im (%doubles (length places))))
          (dotimes (i rows)
            (loop for n from (aref starts i) below (aref starts (1+ i))
                  for place = (+ (* i columns) (aref places n))
                  do (setf (aref new-re n) (aref re place)
                           (aref new-im n) (aref im place))))
          (%float-sparse rows columns starts places new-re new-im)))))
  (:method ((matrix exact-matrix))
    "A sparse matrix of rationals."
    (let* ((rows (matrix-rows matrix))
           (columns (matrix-columns matrix))
           (entries (exact-matrix-entries matrix)))
      (multiple-value-bind (starts places)
          (%sparse-pattern rows columns (lambda (i) (not (or (eql 0 (svref entries i)) (zerop (svref entries i))))))
        (let ((new (make-array (length places) :initial-element 0)))
          (dotimes (i rows)
            (loop for n from (aref starts i) below (aref starts (1+ i))
                  do (setf (svref new n) (svref entries (+ (* i columns) (aref places n))))))
          (%exact-sparse rows columns starts places new))))))

(defgeneric dense-of (matrix)
  (:documentation "MATRIX as a dense matrix of the same kind of number.  It may be MATRIX
itself, so the caller must not change it.")
  (:method ((matrix matrix))
    "MATRIX itself, which is dense."
    matrix)
  (:method ((matrix sparse-matrix))
    "A fresh dense matrix."
    (let ((result (zero-like matrix)))
      (add-scaled result 1 matrix)
      result)))

(defgeneric floating (matrix)
  (:documentation "MATRIX in double-floats, sparse when it is sparse.  It may be MATRIX itself.")
  (:method ((matrix matrix))
    "MATRIX itself, which holds floats."
    matrix)
  (:method ((matrix exact-matrix))
    "A fresh dense matrix of floats."
    (let ((result (zero-matrix (matrix-rows matrix) (matrix-columns matrix))))
      (loop for value across (exact-matrix-entries matrix)
            for i from 0
            unless (eql 0 value)
            do (setf (aref (float-matrix-re result) i) (coerce (realpart value) 'double-float)
                     (aref (float-matrix-im result) i) (coerce (imagpart value) 'double-float)))
      result))
  (:method ((matrix exact-sparse))
    "A fresh sparse matrix of floats."
    (let* ((entries (exact-sparse-entries matrix))
           (re (%doubles (length entries)))
           (im (%doubles (length entries))))
      (loop for value across entries
            for i from 0
            do (setf (aref re i) (coerce (realpart value) 'double-float)
                     (aref im i) (coerce (imagpart value) 'double-float)))
      (%float-sparse (matrix-rows matrix) (matrix-columns matrix)
                     (sparse-matrix-starts matrix) (sparse-matrix-places matrix) re im))))

(defun %same-kind (a b)
  "A and B, both in floats unless both are exact."
  (if (eq (exact-p a) (exact-p b))
      (values a b)
      (values (floating a) (floating b))))

(defun identity-matrix (size &optional exact)
  "A fresh dense identity matrix, of rationals when EXACT is true."
  (let ((result (zero-matrix size size exact)))
    (dotimes (i size result)
      (let ((place (* i (1+ size))))
        (if exact
            (setf (svref (exact-matrix-entries result) place) 1)
            (setf (aref (float-matrix-re result) place) 1d0))))))

(defun unit-column (size place &optional exact)
  "A fresh matrix of one column and SIZE rows, with a 1 in row PLACE."
  (let ((result (zero-matrix size 1 exact)))
    (if exact
        (setf (svref (exact-matrix-entries result) place) 1)
        (setf (aref (float-matrix-re result) place) 1d0))
    result))

(defgeneric copy-into (target source)
  (:documentation "Give the dense matrix TARGET the entries of SOURCE, a dense matrix of the same kind and
size.  Returns TARGET.")
  (:method ((target matrix) (source matrix))
    "In floats or rationals."
    (%check-size source (matrix-rows target) (matrix-columns target))
    (%check-same-kind target source)
    (if (exact-p target)
        (replace (exact-matrix-entries target) (exact-matrix-entries source))
        (progn
          (replace (float-matrix-re target) (float-matrix-re source))
          (replace (float-matrix-im target) (float-matrix-im source))))
    target))

(defun copy-of (matrix)
  "A fresh dense matrix with the entries of MATRIX."
  (if (and (matrix-p matrix) (sparse-p matrix))
      (dense-of matrix)
      (copy-into (zero-like matrix) matrix)))

(defgeneric clear (target)
  (:documentation "Make every entry of the dense matrix TARGET 0.  Returns TARGET.")
  (:method ((target matrix))
    "In floats or rationals."
    (if (exact-p target)
        (fill (exact-matrix-entries target) 0)
        (progn
          (fill (float-matrix-re target) 0d0)
          (fill (float-matrix-im target) 0d0)))
    target))

;;; ------------------------------------------------------------------
;;; Sums

(defun %parts (scale)
  "The real and imaginary part of SCALE as double-floats."
  (values (coerce (realpart scale) 'double-float) (coerce (imagpart scale) 'double-float)))

(defgeneric add-scaled (target scale matrix)
  (:documentation "Add SCALE times MATRIX to the dense matrix TARGET, and return TARGET.
Both hold the same kind of number, and SCALE is a rational number when they are exact.")
  (:method :before (target scale matrix)
    "Check the sizes and the kinds."
    (%check-size matrix (matrix-rows target) (matrix-columns target))
    (%check-same-kind target matrix)))

(defmethod add-scaled ((target float-matrix) scale (matrix float-matrix))
  "Dense, in floats."
  (multiple-value-bind (sr si) (%parts scale)
    (declare (type double-float sr si))
    (let ((tr (float-matrix-re target)) (ti (float-matrix-im target))
          (mr (float-matrix-re matrix)) (mi (float-matrix-im matrix)))
      (declare (type double-vector tr ti mr mi))
      (add-row tr ti 0 sr si mr mi 0 (length tr))
      target)))

(defmethod add-scaled ((target float-matrix) scale (matrix float-sparse))
  "Sparse, in floats."
  (multiple-value-bind (sr si) (%parts scale)
    (declare (type double-float sr si))
    (let ((tr (float-matrix-re target)) (ti (float-matrix-im target))
          (mr (float-sparse-re matrix)) (mi (float-sparse-im matrix))
          (starts (sparse-matrix-starts matrix)) (places (sparse-matrix-places matrix))
          (columns (matrix-columns matrix)))
      (declare (type double-vector tr ti mr mi) (type index-vector starts places))
      (dotimes (i (matrix-rows matrix) target)
        (loop for n of-type fixnum from (aref starts i) below (aref starts (1+ i))
              do (let ((x (aref mr n)) (y (aref mi n))
                       (place (+ (the fixnum (* i columns)) (aref places n))))
                   (declare (type fixnum place))
                   (incf (aref tr place) (- (* sr x) (* si y)))
                   (incf (aref ti place) (+ (* sr y) (* si x)))))))))

(defmethod add-scaled ((target exact-matrix) scale (matrix exact-matrix))
  "Dense, in rationals."
  (let ((entries (exact-matrix-entries target)))
    (dotimes (i (length entries) target)
      (incf (svref entries i) (* scale (svref (exact-matrix-entries matrix) i))))))

(defmethod add-scaled ((target exact-matrix) scale (matrix exact-sparse))
  "Sparse, in rationals."
  (let ((entries (exact-matrix-entries target))
        (starts (sparse-matrix-starts matrix)))
    (dotimes (i (matrix-rows matrix) target)
      (loop for n from (aref starts i) below (aref starts (1+ i))
            do (incf (svref entries (+ (* i (matrix-columns matrix))
                                       (aref (sparse-matrix-places matrix) n)))
                     (* scale (svref (exact-sparse-entries matrix) n)))))))

(defun scaled (scale matrix)
  "SCALE times MATRIX, as a fresh dense matrix.  A float SCALE makes it floats."
  (let ((matrix (if (%exact-number-p scale) matrix (floating matrix))))
    (add-scaled (zero-like matrix) scale matrix)))

(defun combination (weights matrices)
  "The sum of MATRICES, a list that isn't empty, each times its member of the list WEIGHTS,
as a fresh dense matrix.  It holds rationals when all of them do."
  (let* ((exact (and (every #'exact-p matrices) (every #'%exact-number-p weights)))
         (first (first matrices))
         (target (zero-matrix (matrix-rows first) (matrix-columns first) exact)))
    (loop for weight in weights
          for matrix in matrices
          do (add-scaled target weight (if exact matrix (floating matrix))))
    target))

(defun %mapped (matrix rows columns place conjugate)
  "A fresh dense matrix of ROWS and COLUMNS with each entry of the dense MATRIX at the place
that the function PLACE gives for its own, conjugated when CONJUGATE is true."
  (let ((result (zero-matrix rows columns (exact-p matrix)))
        (size (* rows columns)))
    (if (exact-p matrix)
        (dotimes (i size result)
          (let ((value (svref (exact-matrix-entries matrix) i)))
            (setf (svref (exact-matrix-entries result) (funcall place i))
                  (if conjugate (conjugate value) value))))
        (dotimes (i size result)
          (let ((to (funcall place i)) (y (aref (float-matrix-im matrix) i)))
            (setf (aref (float-matrix-re result) to) (aref (float-matrix-re matrix) i)
                  (aref (float-matrix-im result) to) (if conjugate (- y) y)))))))

(defun %flipped (matrix conjugate)
  "The transpose of MATRIX, conjugated when CONJUGATE is true, sparse when MATRIX is."
  (let* ((rows (matrix-rows matrix))
         (columns (matrix-columns matrix))
         (result (%mapped (dense-of matrix) columns rows
                          (lambda (i)
                            (multiple-value-bind (row column) (floor i columns)
                              (+ (* column rows) row)))
                          conjugate)))
    (if (sparse-p matrix) (sparse-of result) result)))

(defun adjoint (matrix)
  "The conjugate transpose of MATRIX, fresh, and sparse when MATRIX is."
  (%flipped matrix t))

(defun transposed (matrix)
  "The transpose of MATRIX, fresh, and sparse when MATRIX is."
  (%flipped matrix nil))

(defun conjugated (matrix)
  "MATRIX with each entry conjugated, fresh, and sparse when MATRIX is."
  (transposed (adjoint matrix)))

(defgeneric add-adjoint (target)
  (:documentation "Add to the dense square matrix TARGET its own adjoint, in place.
Returns TARGET.")
  (:method ((target float-matrix))
    "In floats."
    (let ((size (%check-square target))
          (re (float-matrix-re target))
          (im (float-matrix-im target)))
      (declare (type double-vector re im) (type fixnum size))
      (dotimes (i size target)
        (loop for j of-type fixnum from i below size
              do (let* ((here (+ (the fixnum (* i size)) j))
                        (there (+ (the fixnum (* j size)) i))
                        (x (+ (aref re here) (aref re there)))
                        (y (- (aref im here) (aref im there))))
                   (setf (aref re here) x
                         (aref re there) x
                         (aref im here) y
                         (aref im there) (- y)))))))
  (:method ((target exact-matrix))
    "In rationals."
    (let ((size (%check-square target))
          (entries (exact-matrix-entries target)))
      (dotimes (i size target)
        (loop for j from i below size
              do (let* ((here (+ (* i size) j))
                        (there (+ (* j size) i))
                        (value (+ (svref entries here) (conjugate (svref entries there)))))
                   (setf (svref entries here) value
                         (svref entries there) (conjugate value))))))))

;;; ------------------------------------------------------------------
;;; Products

(defgeneric %add-product (target scale a b)
  (:documentation "ADD-PRODUCT, once the sizes and kinds are checked."))

(defun add-product (target scale a b)
  "Add SCALE times the product of A and B to the dense matrix TARGET, and return TARGET.
Either of A and B may be sparse, and neither may be TARGET.  All hold the same kind of
number, and SCALE is a rational number when they are exact."
  (unless (= (matrix-columns a) (matrix-rows b))
    (error 'dimension-mismatch :expected (list (matrix-columns a) (matrix-columns b))
                               :actual (list (matrix-rows b) (matrix-columns b))))
  (%check-size target (matrix-rows a) (matrix-columns b))
  (%check-same-kind target a b)
  (%add-product target scale a b))

(defconstant +row-block+ 16
  "The number of rows of a dense product that are computed together.")

(defun %scaled-numbers (scale re im)
  "The numbers of RE and IM times SCALE, as two vectors, which are RE and IM themselves when SCALE is 1."
  (multiple-value-bind (sr si) (%parts scale)
    (if (and (= sr 1) (zerop si))
        (values re im)
        (let* ((size (length re)) (x (%doubles size)) (y (%doubles size)))
          (declare (type double-vector re im x y) (type double-float sr si))
          (dotimes (i size (values x y))
            (setf (aref x i) (- (* sr (aref re i)) (* si (aref im i)))
                  (aref y i) (+ (* sr (aref im i)) (* si (aref re i)))))))))

(defmethod %add-product ((target float-matrix) scale (a float-matrix) (b float-matrix))
  "Dense by dense, in floats, by blocks of rows, which may be computed at the same time."
  (multiple-value-bind (ar ai) (%scaled-numbers scale (float-matrix-re a) (float-matrix-im a))
    (let ((rows (matrix-rows a)) (add-rows (loops-dense-rows (loops-in-use))))
      (flet ((block-of-rows (number)
               (let ((low (* number +row-block+)))
                 (funcall add-rows (float-matrix-re target) (float-matrix-im target) ar ai (float-matrix-re b) (float-matrix-im b)
                          (matrix-columns a) (matrix-columns b) low (min rows (+ low +row-block+)))
                 nil)))
        (if *runner*
            (map-tasks #'block-of-rows (ceiling rows +row-block+) (* +row-block+ (matrix-columns a) (matrix-columns b)))
            (dotimes (number (ceiling rows +row-block+)) (block-of-rows number)))
        target))))

(defmethod %add-product ((target float-matrix) scale (a float-sparse) (b float-matrix))
  "Sparse by dense, in floats."
  (multiple-value-bind (ar ai) (%scaled-numbers scale (float-sparse-re a) (float-sparse-im a))
    (funcall (loops-sparse-rows (loops-in-use))
             (float-matrix-re target) (float-matrix-im target) (sparse-matrix-starts a) (sparse-matrix-places a) ar ai
             (float-matrix-re b) (float-matrix-im b) (matrix-columns b) 0 (matrix-rows a))
    target))

(defmethod %add-product ((target float-matrix) scale (a float-matrix) (b float-sparse))
  "Dense by sparse, in floats."
  (multiple-value-bind (sr si) (%parts scale)
    (declare (type double-float sr si))
    (let ((tr (float-matrix-re target)) (ti (float-matrix-im target))
          (ar (float-matrix-re a)) (ai (float-matrix-im a))
          (br (float-sparse-re b)) (bi (float-sparse-im b))
          (starts (sparse-matrix-starts b)) (places (sparse-matrix-places b))
          (inner (matrix-columns a)) (columns (matrix-columns b)))
      (declare (type double-vector tr ti ar ai br bi)
               (type index-vector starts places) (type fixnum inner columns))
      (dotimes (i (matrix-rows a) target)
        (dotimes (k inner)
          (let* ((from (+ (the fixnum (* i inner)) k))
                 (x (- (* sr (aref ar from)) (* si (aref ai from))))
                 (y (+ (* sr (aref ai from)) (* si (aref ar from))))
                 (row (* i columns)))
            (declare (type fixnum from row) (type double-float x y))
            (add-scattered tr ti row x y br bi places (aref starts k) (aref starts (1+ k)))))))))

(defmethod %add-product ((target exact-matrix) scale (a matrix) (b matrix))
  "In rationals, with either factor sparse or dense."
  (let* ((a (sparse-of a))
         (b (sparse-of b))
         (entries (exact-matrix-entries target))
         (columns (matrix-columns b)))
    (dotimes (i (matrix-rows a) target)
      (loop for n from (aref (sparse-matrix-starts a) i)
              below (aref (sparse-matrix-starts a) (1+ i))
            for k = (aref (sparse-matrix-places a) n)
            for factor = (* scale (svref (exact-sparse-entries a) n))
            do (loop for m from (aref (sparse-matrix-starts b) k)
                       below (aref (sparse-matrix-starts b) (1+ k))
                     do (incf (svref entries (+ (* i columns) (aref (sparse-matrix-places b) m)))
                              (* factor (svref (exact-sparse-entries b) m))))))))

(defmethod %add-product ((target float-matrix) scale (a float-sparse) (b float-sparse))
  "Sparse by sparse, in floats."
  (%add-product target scale a (dense-of b)))

(defun product (a &rest more)
  "The product of the matrix A and MORE, from left to right, as a fresh dense matrix.  It
holds rationals when all of them do."
  (if (null more)
      (copy-of a)
      (reduce (lambda (a b)
                (multiple-value-bind (a b) (%same-kind a b)
                  (add-product (zero-matrix (matrix-rows a) (matrix-columns b) (exact-p a))
                               1 a b)))
              more :initial-value a)))

(defun %entry-list (matrix)
  "The nonzero entries of MATRIX as a list of (ROW COLUMN VALUE), row by row."
  (let ((sparse (sparse-of matrix)))
    (loop for i below (matrix-rows sparse)
          append (loop for n from (aref (sparse-matrix-starts sparse) i)
                         below (aref (sparse-matrix-starts sparse) (1+ i))
                       collect (list i (aref (sparse-matrix-places sparse) n)
                                     (if (exact-p sparse)
                                         (svref (exact-sparse-entries sparse) n)
                                         (complex (aref (float-sparse-re sparse) n)
                                                  (aref (float-sparse-im sparse) n))))))))

(defun add-kronecker (target scale a b)
  "Add SCALE times the Kronecker product of A and B to the dense matrix TARGET, and return
TARGET.  The entry in row (I, K) and column (J, L) of the product is A[I, J] B[K, L], and the
pair (I, K) counts K fastest."
  (%check-size target (* (matrix-rows a) (matrix-rows b))
               (* (matrix-columns a) (matrix-columns b)))
  (%check-same-kind target a b)
  (let ((others (%entry-list b))
        (columns (matrix-columns target)))
    (loop for (i j value) in (%entry-list a)
          do (loop for (k l other) in others
                   for place = (+ (* (+ (* i (matrix-rows b)) k) columns)
                                  (* j (matrix-columns b)) l)
                   for entry = (* scale value other)
                   do (if (exact-p target)
                          (incf (svref (exact-matrix-entries target) place) entry)
                          (multiple-value-bind (x y) (%parts entry)
                            (incf (aref (float-matrix-re target) place) x)
                            (incf (aref (float-matrix-im target) place) y)))))
    target))

(defun kronecker (a b)
  "The Kronecker product of A and B, as ADD-KRONECKER orders it, fresh and dense."
  (multiple-value-bind (a b) (%same-kind a b)
    (add-kronecker (zero-matrix (* (matrix-rows a) (matrix-rows b))
                                (* (matrix-columns a) (matrix-columns b))
                                (exact-p a))
                   1 a b)))

;;; ------------------------------------------------------------------
;;; Rearranging entries

(defun reshaped (matrix rows columns)
  "A fresh dense matrix of ROWS and COLUMNS with the entries of MATRIX in the same row-major
order."
  (unless (= (* rows columns) (* (matrix-rows matrix) (matrix-columns matrix)))
    (error 'dimension-mismatch :expected (list rows columns)
                               :actual (list (matrix-rows matrix) (matrix-columns matrix))))
  (%mapped (dense-of matrix) rows columns #'identity nil))

(defun realigned (matrix k l i j)
  "The matrix with the entry of MATRIX in row (A, B) and column (C, D) in row (A, C) and
column (B, D), fresh and dense.  A is below K, B below L, C below I and D below J, and the
second of each pair counts fastest.  With the sizes K, I, L and J it undoes itself.  It takes
the matrix of a map on states to its Choi matrix, and back."
  (%check-size matrix (* k l) (* i j))
  (%mapped (dense-of matrix) (* k i) (* l j)
           (lambda (place)
             (multiple-value-bind (rest d) (floor place j)
               (multiple-value-bind (rest c) (floor rest i)
                 (multiple-value-bind (a b) (floor rest l)
                   (+ (* (+ (* a i) c) l j) (* b j) d)))))
           nil))

(defun submatrix (matrix rows columns)
  "The entries of MATRIX in the lists ROWS and COLUMNS of row and column numbers, as a fresh
dense matrix in their order."
  (let ((dense (dense-of matrix))
        (result (zero-matrix (length rows) (length columns) (exact-p matrix)))
        (to 0))
    (dolist (row rows result)
      (dolist (column columns)
        (let ((from (+ (* row (matrix-columns matrix)) column)))
          (if (exact-p result)
              (setf (svref (exact-matrix-entries result) to)
                    (svref (exact-matrix-entries dense) from))
              (setf (aref (float-matrix-re result) to) (aref (float-matrix-re dense) from)
                    (aref (float-matrix-im result) to) (aref (float-matrix-im dense) from)))
          (incf to))))))

(defun traced-out (matrix before size after)
  "The trace of the square MATRIX over the middle one of three factors, whose dimensions are
BEFORE, SIZE and AFTER, as a fresh dense matrix."
  (%check-size matrix (* before size after) (* before size after))
  (let ((result (zero-matrix (* before after) (* before after) (exact-p matrix))))
    (flet ((places (k)
             (loop for a below before
                   append (loop for c below after collect (+ (* (+ (* a size) k) after) c)))))
      (dotimes (k size result)
        (add-scaled result 1 (submatrix matrix (places k) (places k)))))))

;;; ------------------------------------------------------------------
;;; Numbers from matrices

(defun trace-of-product (a b)
  "The trace of the product of A, which may be sparse, and the dense matrix B."
  (multiple-value-bind (a b) (%same-kind a b)
    (%check-size b (matrix-columns a) (matrix-rows a))
    (let ((a (sparse-of a)) (columns (matrix-columns b)) (b (dense-of b)))
      (if (exact-p a)
          (loop for i below (matrix-rows a)
                sum (loop for n from (aref (sparse-matrix-starts a) i)
                            below (aref (sparse-matrix-starts a) (1+ i))
                          sum (* (svref (exact-sparse-entries a) n)
                                 (svref (exact-matrix-entries b)
                                        (+ (* (aref (sparse-matrix-places a) n) columns) i)))))
          (%float-trace-of-product a b)))))

(defun %float-trace-of-product (a b)
  "TRACE-OF-PRODUCT of the sparse A and the dense B, in floats."
  (let ((ar (float-sparse-re a)) (ai (float-sparse-im a))
        (br (float-matrix-re b)) (bi (float-matrix-im b))
        (starts (sparse-matrix-starts a)) (places (sparse-matrix-places a))
        (columns (matrix-columns b))
        (re 0d0) (im 0d0))
    (declare (type double-vector ar ai br bi) (type index-vector starts places)
             (type fixnum columns) (type double-float re im))
    (dotimes (i (matrix-rows a) (complex re im))
      (loop for n of-type fixnum from (aref starts i) below (aref starts (1+ i))
            do (let* ((from (+ (the fixnum (* (aref places n) columns)) i))
                      (x (aref ar n)) (y (aref ai n)) (u (aref br from)) (v (aref bi from)))
                 (declare (type fixnum from))
                 (incf re (- (* x u) (* y v)))
                 (incf im (+ (* x v) (* y u))))))))

(defun matrix-trace (matrix)
  "The trace of the square dense matrix MATRIX."
  (let ((size (%check-square matrix)))
    (if (exact-p matrix)
        (loop for i below size sum (svref (exact-matrix-entries matrix) (* i (1+ size))))
        (complex (loop for i below size sum (aref (float-matrix-re matrix) (* i (1+ size))))
                 (loop for i below size sum (aref (float-matrix-im matrix) (* i (1+ size))))))))

(defun inner-product (a b)
  "The sum of the entries of the dense matrix B, each times the conjugate of the entry of the
dense matrix A in its place.  Both have the same size and kind."
  (%check-size b (matrix-rows a) (matrix-columns a))
  (%check-same-kind a b)
  (if (exact-p a)
      (loop for x across (exact-matrix-entries a)
            for y across (exact-matrix-entries b)
            sum (* (conjugate x) y))
      (let ((ar (float-matrix-re a)) (ai (float-matrix-im a))
            (br (float-matrix-re b)) (bi (float-matrix-im b)))
        (declare (type double-vector ar ai br bi))
        (multiple-value-call #'complex (row-inner-product ar ai br bi (length ar))))))

(defun %size (re im)
  "The absolute value of the complex number with the parts RE and IM, also where its square is too large or too small for a double-float.
ABS does that on most Lisps, but Clasp 3.0.1 squares the parts as they are."
  (declare (type double-float re im))
  (let ((most (max (abs re) (abs im))))
    (cond ((< 1d-140 most 1d140) (abs (complex re im)))
          ((zerop most) 0d0)
          (t (* most (abs (complex (/ re most) (/ im most))))))))

(defun %map-sizes (function matrix)
  "Call FUNCTION with the row, the column and the absolute value, in double-floats, of each
entry of the dense MATRIX."
  (let ((columns (matrix-columns matrix)) (floats (floating matrix)))
    (dotimes (i (matrix-rows matrix))
      (dotimes (j columns)
        (let ((place (+ (* i columns) j)))
          (funcall function i j (%size (aref (float-matrix-re floats) place) (aref (float-matrix-im floats) place))))))))

(defun largest-entry (matrix)
  "The largest absolute value among the entries of the dense MATRIX, a double-float."
  (let* ((floats (floating matrix)) (re (float-matrix-re floats)) (im (float-matrix-im floats)))
    (declare (type double-vector re im))
    (if (< 1d-140 (max (largest-part re) (largest-part im)) 1d140)
        (sqrt (the (double-float 0d0) (values (largest-square re im 0 (length re)))))
        ;; squares would lose digits, or be too large
        (let ((largest 0d0))
          (%map-sizes (lambda (i j size) (declare (ignore i j)) (setf largest (max largest size))) floats)
          largest))))

(defun one-norm (matrix)
  "The largest sum of the absolute values in a column of the dense MATRIX, a double-float."
  (let ((sums (%doubles (matrix-columns matrix))))
    (%map-sizes (lambda (i j size) (declare (ignore i)) (incf (aref sums j) size)) matrix)
    (reduce #'max sums)))

(defun frobenius-norm (matrix)
  "The root of the sum of the squared absolute values of the dense MATRIX, a double-float."
  (let ((sum 0d0))
    (%map-sizes (lambda (i j size) (declare (ignore i j)) (incf sum (* size size))) matrix)
    (sqrt sum)))

(defun asymmetry (matrix)
  "The largest absolute value in the difference between the square MATRIX and its adjoint: a
double-float, or the integer 0 when an exact MATRIX is its own adjoint."
  (%check-square matrix)
  (let ((difference (combination '(1 -1) (list matrix (adjoint matrix)))))
    (if (and (exact-p difference) (every #'zerop (exact-matrix-entries difference)))
        0
        (largest-entry difference))))

;;; ------------------------------------------------------------------
;;; Steps without garbage
;;;
;;; An integrator calls these several times a step.  Numbers that go in and out are in
;;; vectors of double-floats, since a double-float that is passed or returned by itself is
;;; a fresh object on most Lisps.

(defun make-numbers (count)
  "A fresh vector of COUNT zeros, for the numbers that COMBINE-INTO and ERROR-SIZE take."
  (%doubles count))

(defgeneric combine-into (target base weights matrices count)
  (:documentation "Give the dense float matrix TARGET the entries of BASE plus the sum of the first COUNT members of
the simple vector MATRICES, each times its member of the vector of double-floats WEIGHTS.  All are
dense, in floats and of one size, and TARGET may be BASE.  Returns TARGET."))

(defmethod combine-into ((target float-matrix) (base float-matrix) weights matrices count)
  "The real and the imaginary parts, one after the other."
  (let ((sum (loops-sum (loops-in-use))) (rows (make-array count)) (size (length (float-matrix-re target))))
    (declare (dynamic-extent rows))
    (dotimes (k count) (setf (svref rows k) (float-matrix-re (svref matrices k))))
    (funcall sum (float-matrix-re target) (float-matrix-re base) weights rows count 0 size)
    (dotimes (k count) (setf (svref rows k) (float-matrix-im (svref matrices k))))
    (funcall sum (float-matrix-im target) (float-matrix-im base) weights rows count 0 size)
    target))

(defgeneric error-size (result error a b tolerances)
  (:documentation "Set the first number of RESULT, a vector of double-floats, to the size of the dense float matrix
ERROR: the root of the mean over its entries of (|E| / (ABSOLUTE + RELATIVE M))^2, where M is the
larger absolute value of the entries of A and B in that place.  TOLERANCES holds ABSOLUTE and
RELATIVE.  Returns RESULT."))

(defun aligned (matrices)
  "Sparse float matrices with the entries of MATRICES, a list of sparse ones of one size, that all keep the same places, so that COMBINE-INTO
takes them.  Some of the entries that they keep are 0."
  (let* ((rows (matrix-rows (first matrices))) (columns (matrix-columns (first matrices))) (all (zero-matrix rows columns)))
    (dolist (matrix matrices)
      (dotimes (i rows)
        (loop for n from (aref (sparse-matrix-starts matrix) i) below (aref (sparse-matrix-starts matrix) (1+ i))
              do (setf (aref (float-matrix-re all) (+ (* i columns) (aref (sparse-matrix-places matrix) n))) 1d0))))
    (let* ((pattern (sparse-of all)) (starts (sparse-matrix-starts pattern)) (places (sparse-matrix-places pattern)))
      (loop for matrix in matrices
            collect (let* ((dense (dense-of matrix)) (re (%doubles (length places))) (im (%doubles (length places))))
                      (dotimes (i rows)
                        (loop for n from (aref starts i) below (aref starts (1+ i))
                              for place = (+ (* i columns) (aref places n))
                              do (setf (aref re n) (aref (float-matrix-re dense) place)
                                       (aref im n) (aref (float-matrix-im dense) place))))
                      (%float-sparse rows columns starts places re im))))))

(defmethod combine-into ((target float-sparse) (base float-sparse) weights matrices count)
  "Of matrices that ALIGNED made together."
  (let ((sum (loops-sum (loops-in-use))) (rows (make-array count)) (size (length (float-sparse-re target))))
    (declare (dynamic-extent rows))
    (dotimes (k count) (setf (svref rows k) (float-sparse-re (svref matrices k))))
    (funcall sum (float-sparse-re target) (float-sparse-re base) weights rows count 0 size)
    (dotimes (k count) (setf (svref rows k) (float-sparse-im (svref matrices k))))
    (funcall sum (float-sparse-im target) (float-sparse-im base) weights rows count 0 size)
    target))

(defmethod error-size (result (error float-matrix) (a float-matrix) (b float-matrix) tolerances)
  "Of dense matrices."
  (let ((count (length (float-matrix-re error))) (sums (%doubles 8)))
    (funcall (loops-errors (loops-in-use)) sums (float-matrix-re error) (float-matrix-im error)
             (float-matrix-re a) (float-matrix-im a) (float-matrix-re b) (float-matrix-im b) 0 0 count
             (aref tolerances 0) (aref tolerances 1))
    (setf (aref result 0) (%mean-of-sums sums count))
    result))

(defun %mean-of-sums (sums count)
  "The root of the sum of the eight numbers SUMS over COUNT."
  (declare (type double-vector sums) (type fixnum count))
  (let ((sum 0d0))
    (declare (type double-float sum))
    (dotimes (i 8) (setf sum (+ sum (aref sums i))))
    (sqrt (the (double-float 0d0) (/ sum count)))))
