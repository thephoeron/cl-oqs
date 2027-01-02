;;;; src/spaces.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Spaces of finite dimension and the operators on them.
;;;;
;;;; A space only says how many levels there are and what they mean, so that it can give
;;;; the operators that belong to it.  Operators are ordinary two-dimensional arrays and
;;;; vectors are ordinary vectors, so any others can be written by hand.  An operator holds
;;;; rationals when all of its entries are rational, and complex double-floats otherwise.
;;;; Units are such that h-bar is 1.

(in-package #:cl-oqs)

;;; ------------------------------------------------------------------
;;; Spaces

(defclass hilbert-space ()
  ()
  (:documentation "A space of finite dimension.  Its basis vectors are numbered from 0."))

(defgeneric space-dimension (space)
  (:documentation "The dimension of SPACE."))

(defclass levels (hilbert-space)
  ((dimension :initarg :dimension :reader space-dimension
              :documentation "The number of levels."))
  (:documentation "A ladder of levels, the lowest first, such as a qubit or a transmon."))

(defclass oscillator (levels)
  ()
  (:documentation "A harmonic oscillator cut off above a level.  Basis vector N has N quanta."))

(defclass spin (hilbert-space)
  ((quantum-number :initarg :quantum-number :reader spin-quantum-number
                   :documentation "The largest value J of the z component, a half or whole number."))
  (:documentation "A spin J.  Its basis vectors are those with the z component M, from J down
to -J."))

(defclass product-space (hilbert-space)
  ((factors :initarg :factors :reader %factors
            :documentation "The factors, a list of spaces."))
  (:documentation "The tensor product of several spaces.  The number of the last factor's basis
vector counts fastest."))

(defmethod space-dimension ((space spin))
  "2 J + 1."
  (1+ (* 2 (spin-quantum-number space))))

(defmethod space-dimension ((space product-space))
  "The product of the dimensions of the factors."
  (reduce #'* (%factors space) :key #'space-dimension))

(defmethod print-object ((space hilbert-space) stream)
  "The class and the dimension of SPACE."
  (print-unreadable-object (space stream :type t)
    (format stream "of dimension ~D" (space-dimension space))))

(defun make-levels (dimension)
  "A space of DIMENSION levels, an integer that is at least 1."
  (make-instance 'levels :dimension (%check-count 'make-levels 'dimension dimension)))

(defun qubit ()
  "A space of two levels.  Basis vector 0 is the lower one."
  (make-levels 2))

(defun make-oscillator (dimension)
  "A harmonic oscillator with its lowest DIMENSION levels, so from 0 to DIMENSION - 1 quanta."
  (make-instance 'oscillator :dimension (%check-count 'make-oscillator 'dimension dimension)))

(defun make-spin (quantum-number)
  "A spin with QUANTUM-NUMBER J, a multiple of 1/2 that is at least 1/2."
  (unless (and (rationalp quantum-number) (integerp (* 2 quantum-number)) (plusp quantum-number))
    (%refuse 'make-spin 'quantum-number quantum-number "a positive multiple of 1/2"))
  (make-instance 'spin :quantum-number quantum-number))

(defun %check-space (operator name value)
  "VALUE, a space.  Anything else is an ARGUMENT-ERROR."
  (if (typep value 'hilbert-space) value (%refuse operator name value "a space")))

(defun make-product-space (&rest factors)
  "The tensor product of the spaces FACTORS, of which there is at least one."
  (unless factors (%refuse 'make-product-space 'factors factors "at least one space"))
  (dolist (factor factors) (%check-space 'make-product-space 'factors factor))
  (make-instance 'product-space :factors (copy-list factors)))

(defun product-space-factors (space)
  "A fresh list of the factors of SPACE, or of SPACE alone when it isn't a product."
  (%check-space 'product-space-factors 'space space)
  (if (typep space 'product-space) (copy-list (%factors space)) (list space)))

;;; ------------------------------------------------------------------
;;; Operators on one space

(defun %exact-root (value)
  "The root of the rational VALUE, a rational when there is one, or a double-float."
  (let ((top (isqrt (numerator value))) (bottom (isqrt (denominator value))))
    (if (and (= (* top top) (numerator value)) (= (* bottom bottom) (denominator value)))
        (/ top bottom)
        (sqrt (coerce value 'double-float)))))

(defun %tabulated (rows columns function)
  "A fresh array of ROWS and COLUMNS with the values of FUNCTION on the row and the column:
rationals when all of them are, and complex double-floats otherwise."
  (let ((array (make-array (list rows columns) :initial-element 0)))
    (declare (type (simple-array t (* *)) array))
    (dotimes (i rows)
      (dotimes (j columns)
        (setf (aref array i j) (funcall function i j))))
    ;; small integers, as most operators have, need neither a check nor another form
    (if (loop for i below (array-total-size array) always (typep (row-major-aref array i) 'fixnum))
        array
        (array-of (matrix-of array)))))

(defun identity-operator (space)
  "The identity on SPACE, in integers."
  (let ((size (space-dimension (%check-space 'identity-operator 'space space))))
    (%tabulated size size (lambda (i j) (if (= i j) 1 0)))))

(defgeneric lowering-operator (space)
  (:documentation "The operator that takes one quantum from SPACE.  On an oscillator, or a ladder
of levels, it takes basis vector N to the root of N times basis vector N - 1.  On a spin it lowers
the z component by 1, with the usual factor.")
  (:method ((space levels))
    "The roots of 1, 2 and so on above the diagonal."
    (let ((size (space-dimension space)))
      (%tabulated size size (lambda (i j) (if (= j (1+ i)) (%exact-root j) 0)))))
  (:method ((space spin))
    "The root of J (J + 1) - M (M - 1) below the diagonal, from M to M - 1."
    (let ((size (space-dimension space)) (spin (spin-quantum-number space)))
      (%tabulated size size
                  (lambda (i j)
                    (let ((m (- spin j)))
                      (if (= i (1+ j))
                          (%exact-root (- (* spin (1+ spin)) (* m (1- m))))
                          0)))))))

(defun raising-operator (space)
  "The adjoint of the LOWERING-OPERATOR of SPACE."
  (operator-adjoint (lowering-operator space)))

(defun number-operator (space)
  "The number of quanta in SPACE, a ladder of levels or an oscillator: N on basis vector N."
  (unless (typep space 'levels)
    (%refuse 'number-operator 'space space "a ladder of levels or an oscillator"))
  (let ((size (space-dimension space)))
    (%tabulated size size (lambda (i j) (if (= i j) i 0)))))

(defun spin-operator (space component)
  "The COMPONENT :X, :Y or :Z of the spin SPACE, in units of h-bar."
  (unless (typep space 'spin)
    (%refuse 'spin-operator 'space space "a spin"))
  (let ((size (space-dimension space))
        (lowering (lowering-operator space)))
    (ecase (or (find component '(:x :y :z))
               (%refuse 'spin-operator 'component component ":X, :Y or :Z"))
      (:x (operator-combination '(1/2 1/2) (list (operator-adjoint lowering) lowering)))
      (:y (operator-combination '(#C(0 -1/2) #C(0 1/2)) (list (operator-adjoint lowering) lowering)))
      (:z (%tabulated size size (lambda (i j) (if (= i j) (- (spin-quantum-number space) i) 0)))))))

(defun pauli-operator (component)
  "The Pauli matrix COMPONENT, :X, :Y or :Z, in integers."
  (operator-combination
   '(1)
   (list (ecase (or (find component '(:x :y :z))
                    (%refuse 'pauli-operator 'component component ":X, :Y or :Z"))
           (:x #2A((0 1) (1 0)))
           (:y #2A((0 #C(0 -1)) (#C(0 1) 0)))
           (:z #2A((1 0) (0 -1)))))))

(defun %place (operator name space place)
  "The number of the basis vector PLACE of SPACE: an integer, or, in a product, a list with one
for each factor."
  (let ((size (space-dimension space)))
    (cond ((and (integerp place) (< -1 place size)) place)
          ((and (typep space 'product-space) (%proper-list-p place)
                (= (length place) (length (%factors space))))
           (loop with number = 0
                 for factor in (%factors space)
                 for part in place
                 do (setf number (+ (* number (space-dimension factor))
                                    (%place operator name factor part)))
                 finally (return number)))
          (t (%refuse operator name place
                      (format nil "the number of a basis vector, from 0 below ~D~:[~;, or a list ~
                                   with one for each factor~]"
                              size (typep space 'product-space)))))))

(defun transition-operator (space to from)
  "The operator on SPACE that takes basis vector FROM to basis vector TO, and all others to 0.
In a product each may be a list with a number for each factor."
  (%check-space 'transition-operator 'space space)
  (let ((to (%place 'transition-operator 'to space to))
        (from (%place 'transition-operator 'from space from))
        (size (space-dimension space)))
    (%tabulated size size (lambda (i j) (if (and (= i to) (= j from)) 1 0)))))

;;; ------------------------------------------------------------------
;;; Vectors and states

(defun basis-vector (space place)
  "Basis vector PLACE of SPACE, in integers.  In a product PLACE may be a list with a number for
each factor."
  (%check-space 'basis-vector 'space space)
  (%column-vector (unit-column (space-dimension space) (%place 'basis-vector 'place space place) t)))

(defun coherent-vector (space amplitude)
  "The coherent state of AMPLITUDE, a number, on the oscillator SPACE, in double-floats.  Its
entries go like the powers of AMPLITUDE over the roots of the factorials, and what the cut-off
leaves is scaled to norm 1.  So the cut-off has to be well above the square of AMPLITUDE."
  (without-underflow
    (unless (typep space 'oscillator)
      (%refuse 'coherent-vector 'space space "an oscillator"))
    (unless (and (numberp amplitude) (%finite-real-p (realpart amplitude))
                 (%finite-real-p (imagpart amplitude)))
      (%refuse 'coherent-vector 'amplitude amplitude "a finite number"))
    (let* ((amplitude (coerce amplitude '(complex double-float)))
           (entries (loop for n below (space-dimension space)
                          for entry = #C(1d0 0d0) then (/ (* entry amplitude) (sqrt (coerce n 'double-float)))
                          collect entry))
           (norm (sqrt (reduce #'+ entries :key (lambda (entry) (expt (abs entry) 2))))))
      (map '(simple-array (complex double-float) (*)) (lambda (entry) (/ entry norm)) entries))))

(defun density-operator (vector)
  "The state V V* of VECTOR V, rational when VECTOR is.  Its trace is 1 when VECTOR has norm 1."
  (without-underflow
    (let ((column (%vector-column 'density-operator 'vector vector)))
      (array-of (product column (adjoint column))))))

;;; ------------------------------------------------------------------
;;; Arithmetic on operators

(defun operator-product (operator &rest more)
  "The product of OPERATOR and MORE, from left to right, as a fresh array."
  (without-underflow
    (array-of (apply #'product
                     (loop for array in (cons operator more)
                           collect (%matrix 'operator-product 'operator array))))))

(defun operator-combination (weights operators)
  "The sum of the arrays in the list OPERATORS, each times the number in its place in the list
WEIGHTS, as a fresh array.  There is at least one."
  (without-underflow
    (%check-list 'operator-combination 'weights weights)
    (%check-list 'operator-combination 'operators operators)
    (unless (and operators (= (length weights) (length operators)))
      (%refuse 'operator-combination 'operators operators "a list with an array for each weight"))
    (dolist (weight weights)
      (unless (and (numberp weight) (%finite-real-p (realpart weight)) (%finite-real-p (imagpart weight)))
        (%refuse 'operator-combination 'weights weight "a finite number")))
    (array-of (combination weights (loop for array in operators
                                         collect (%matrix 'operator-combination 'operators array))))))

(defun operator-adjoint (operator)
  "The conjugate transpose of the array OPERATOR, fresh."
  (array-of (adjoint (%matrix 'operator-adjoint 'operator operator))))

(defun expectation (operator state)
  "The mean of the array OPERATOR in STATE, a density matrix or a vector: a complex
double-float, or a rational number when both are rational."
  (without-underflow
    (let* ((operator (%square-matrix 'expectation 'operator operator))
           (state (%state-matrix 'expectation 'state state :dimension (matrix-rows operator))))
      (trace-of-product operator state))))

;;; ------------------------------------------------------------------
;;; Products of spaces

(defun tensor-product (first &rest more)
  "The Kronecker product of FIRST and MORE, which are all two-dimensional arrays or all vectors,
fresh.  The last factor counts fastest, as in a PRODUCT-SPACE."
  (without-underflow
    (let ((all (cons first more)))
      (if (every #'vectorp all)
          (%column-vector (reduce #'kronecker (loop for vector in all
                                                    collect (%vector-column 'tensor-product 'first vector))))
          (array-of (reduce #'kronecker (loop for array in all
                                              collect (%matrix 'tensor-product 'first array))))))))

(defun %digits (number dimensions)
  "The digits of NUMBER in the mixed base DIMENSIONS, a list, the last of which counts fastest."
  (let ((digits '()))
    (dolist (dimension (reverse dimensions) digits)
      (multiple-value-bind (rest digit) (floor number dimension)
        (push digit digits)
        (setf number rest)))))

(defun %number (digits dimensions)
  "The number with DIGITS in the mixed base DIMENSIONS."
  (loop with number = 0
        for digit in digits
        for dimension in dimensions
        do (setf number (+ (* number dimension) digit))
        finally (return number)))

(defun %check-places (operator name places count)
  "PLACES, a list of different numbers of factors from 0 below COUNT, or one such number, as a
list."
  (let ((list (if (integerp places) (list places) places)))
    (unless (and (%proper-list-p list) list
                 (every (lambda (place) (and (integerp place) (< -1 place count))) list)
                 (= (length list) (length (remove-duplicates list))))
      (%refuse operator name places
               (format nil "the number of a factor, from 0 below ~D, or a list of different ones" count)))
    list))

(defun operator-on (space places operator)
  "The array OPERATOR, which acts on the factors of the product SPACE that PLACES names, as a
fresh array that acts on all of SPACE and leaves the other factors alone.  PLACES is the number of
a factor from 0 on, or a list of several, in the order in which OPERATOR has them."
  (%check-space 'operator-on 'space space)
  (let* ((dimensions (mapcar #'space-dimension (product-space-factors space)))
         (places (%check-places 'operator-on 'places places (length dimensions)))
         (own (loop for place in places collect (nth place dimensions)))
         (size (reduce #'* dimensions)))
    (%matrix 'operator-on 'operator operator :dimension (reduce #'* own))
    (flet ((parts (number)
             (let ((digits (%digits number dimensions)))
               (cons (%number (loop for place in places collect (nth place digits)) own)
                     (loop for digit in digits
                           for place from 0
                           unless (member place places) collect digit)))))
      (let ((parts (coerce (loop for i below size collect (parts i)) 'simple-vector)))
        (%tabulated size size
                    (lambda (i j)
                      (let ((row (svref parts i)) (column (svref parts j)))
                        (if (equal (rest row) (rest column))
                            (aref operator (first row) (first column))
                            0))))))))

(defun partial-trace (state space places)
  "The state of the factors of the product SPACE that PLACES names, when all of SPACE is in STATE,
a density matrix or a vector: a fresh array, with the factors in the order of SPACE.  PLACES is the
number of a factor from 0 on, or a list of several."
  (without-underflow
    (%check-space 'partial-trace 'space space)
    (let* ((dimensions (mapcar #'space-dimension (product-space-factors space)))
           (places (%check-places 'partial-trace 'places places (length dimensions)))
           (matrix (%state-matrix 'partial-trace 'state state :dimension (reduce #'* dimensions))))
      ;; from the last factor to the first, so that the factors before it are still all there
      (loop with after = 1
            for place from (1- (length dimensions)) downto 0
            for size = (nth place dimensions)
            for before = (reduce #'* (subseq dimensions 0 place))
            do (if (member place places)
                   (setf after (* after size))
                   (setf matrix (traced-out matrix before size after))))
      (array-of matrix))))
