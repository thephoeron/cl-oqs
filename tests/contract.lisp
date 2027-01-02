;;;; tests/contract.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

;;; Tests of the contract in docs/matrices.md.  They call the package in
;;; *MATRIX-PACKAGE* by name, so another package can be held to the same contract.
;;; Where an answer is unique it is compared, exactly in rationals, with the plain code
;;; of tests/reference.lisp.  Where it isn't, as with factors and eigenvectors, what has
;;; to be true of it is tested.

(defvar *matrix-package* '#:cl-oqs/matrices
  "The package that is held to the contract.")

(defun call (name &rest arguments)
  "The values of the operation NAME of the package under test on ARGUMENTS, called as the library calls it."
  (multiple-value-bind (symbol status) (find-symbol (symbol-name name) *matrix-package*)
    (unless (eq status :external) (error "~A isn't exported from ~A." name *matrix-package*))
    (cl-oqs/matrices:without-underflow (apply symbol arguments))))

(defun dense (array)
  "A dense matrix with the entries of ARRAY."
  (call 'matrix-of array))

(defun sparse (array)
  "A sparse matrix with the entries of ARRAY."
  (call 'sparse-of (dense array)))

(defun back (matrix)
  "The array with the entries of MATRIX."
  (call 'array-of matrix))

(defmacro with-prng ((prng) &body body)
  "Run BODY with PRNG bound to a generator whose seed is drawn as the factor SEED, and FLOATS
drawn as true or false."
  `(with-factors ((seed (integers 0 *seeds*)) (floats (booleans)))
     (let ((,prng (make-prng seed)))
       ,@body)))

(defun agree-p (matrix array floats)
  "True when MATRIX has the entries of ARRAY: to rounding when FLOATS is true, and exactly
otherwise."
  (if floats
      (close-p (back matrix) array (* 1d-13 (max 1 (largest array))))
      (same-p (back matrix) array)))

(deftest arrays-cross-over-unchanged
    (:suite contract :trials 40 :claim "A matrix made from an array gives the array back, in rationals when every entry is rational, dense or sparse")
  (with-prng (prng)
    (let* ((a (drawn-array prng (1+ (prng-below prng 5)) (1+ (prng-below prng 5)) :floats floats))
           (matrix (dense a)))
      (expect-equal (not floats) (and (call 'exact-p matrix) t))
      (expect-equal (array-dimensions a) (list (call 'matrix-rows matrix) (call 'matrix-columns matrix)))
      (expect (equalp a (back matrix)))
      (expect (equalp a (back (sparse a))))
      (expect-equal '(t nil) (list (call 'sparse-p (sparse a)) (call 'sparse-p matrix)))
      (expect-equal (not floats) (and (call 'exact-p (sparse a)) t))
      (expect (equalp (in-floats a) (back (call 'matrix-of a :kind :float))))
      (expect (equalp (in-floats a) (back (call 'floating matrix))))
      (expect (equalp (in-floats a) (back (call 'floating (sparse a)))))
      (expect (every (lambda (m) (not (call 'exact-p m)))
                     (list (call 'floating matrix) (call 'floating (sparse a)))))
      (expect (typep (back (call 'floating matrix)) '(array * (* *)))))))

(deftest one-float-makes-a-matrix-float
    (:suite contract :claim "An array with one float entry becomes a matrix of floats, and entries that no matrix can hold are refused")
  (expect (not (call 'exact-p (dense #2A((1 0.5d0) (1/3 2))))))
  (expect (call 'exact-p (dense #2A((1 #C(1/2 2)) (1/3 2)))))
  (dolist (bad (list 3 #(1 2) (make-array '(0 2)) (make-array '(2 2 2) :initial-element 0)
                     (make-array '(1 1) :initial-element :one)
                     (make-array '(1 1) :initial-element (expt 10 400))
                     (make-array '(1 1) :initial-element (complex 0 (expt 10 400)))))
    (expect-signals argument-error (dense bad)))
  (let ((c (handler-case (call 'matrix-of 3 :operator 'expectation :name 'state) (argument-error (c) c))))
    (expect-equal '(expectation state 3)
                  (list (oqs-condition-operator c) (argument-error-name c) (argument-error-value c)))))

(defun careful-array-problem (array)
  "What the library says of ARRAY, found by a look at each entry with an error handler of its own, and no quick look first."
  (cond ((not (and (arrayp array) (= 2 (array-rank array)) (plusp (array-total-size array)))) "a two-dimensional array with at least one row and column")
        ((loop for i below (array-total-size array)
               for value = (row-major-aref array i)
               thereis (not (and (numberp value) (cl-oqs/matrices::%finite-double (realpart value)) (cl-oqs/matrices::%finite-double (imagpart value)))))
         "an array of finite numbers")))

(defun infinities ()
  "An infinity of each sign and a NaN, where this Lisp makes them without an error."
  (loop for make in (list (lambda () (* 10 most-positive-double-float)) (lambda () (* -10 most-positive-double-float))
                          (lambda () (let ((x (* 10 most-positive-double-float))) (- x x))))
        for x = (ignore-errors #+sbcl (sb-int:with-float-traps-masked (:overflow :invalid :inexact) (funcall make)) #-sbcl (funcall make))
        when (floatp x) collect x))

(deftest quick-looks-refuse-nothing-new
    (:suite contract :trials 60 :claim "An array is refused exactly when one of its entries isn't a finite number, wherever it stands, with the condition and the words that it always had")
  (with-prng (prng)
    (with-factors ((rows (integers 1 4)) (columns (integers 1 4)) (kind (one-of '(:general :complex :double :adjustable))) (bad (booleans)))
      (let* ((array (let ((values (drawn-array prng rows columns :floats (not (eq kind :general)))))
                      (ecase kind
                        ((:general :complex) values)
                        (:double (make-array (list rows columns) :element-type 'double-float :initial-element 0.5d0))
                        (:adjustable (make-array (list rows columns) :adjustable t :initial-contents
                                                 (loop for i below rows collect (loop for j below columns collect (aref values i j))))))))
             (place (prng-below prng (* rows columns)))
             (wrong (append (list :one nil #\1 (expt 10 400) (complex 0 (- (expt 10 400))) (/ (expt 10 700) 3)) (infinities)
                            (loop for x in (infinities) collect (complex 0d0 x))))
             (value (elt wrong (prng-below prng (length wrong)))))
        (when (and bad (typep value (array-element-type array)))
          (setf (row-major-aref array place) value))
        (let ((problem (careful-array-problem array)))
          (handler-case (let ((matrix (call 'matrix-of array :operator 'evolve :name 'state)))
                          (expect-equal nil problem)
                          (expect (equalp (if (call 'exact-p matrix) array (in-floats array)) (back matrix))))
            (argument-error (condition)
              (expect-equal (list 'evolve 'state problem)
                            (list (oqs-condition-operator condition) (argument-error-name condition) (argument-error-expected condition)))
              (expect (eq array (argument-error-value condition))))))))))

(deftest rationals-of-any-size
    (:suite contract :claim "Rationals stay what they are, beyond fixnums too, and one that no double-float can hold is refused as before")
  (let* ((large (1+ (* 4 (abs most-negative-fixnum)))) (array (make-array '(2 2) :initial-contents (list (list large (/ 1 large)) (list (- large) (complex large 1/3)))))
         (matrix (dense array)))
    (expect (call 'exact-p matrix))
    (expect-equal array (back matrix) :test #'equalp)
    (expect-equal (list (+ large (complex large 1/3))) (list (call 'matrix-trace matrix)))
    (expect (equalp (plain-product array array) (back (call 'product matrix matrix))))
    (expect (equalp (in-floats array) (back (call 'matrix-of array :kind :float))))
    (dolist (value (list (expt 10 309) (- (expt 10 309)) (complex 1 (expt 10 309))))
      (let ((bad (make-array '(1 1) :initial-element value)))
        (handler-case (progn (dense bad) (expect nil))
          (argument-error (condition)
            (expect-equal "an array of finite numbers" (argument-error-expected condition))))))))

(deftest fresh-matrices
    (:suite contract :claim "Matrices of zeros, identities, unit columns and copies hold what they should, and a copy shares nothing")
  (dolist (exact '(t nil))
    (flet ((is (array matrix)
             (expect (equalp array (back matrix)))
             (expect-equal exact (and (call 'exact-p matrix) t))))
      (is #2A((0 0 0) (0 0 0)) (call 'zero-matrix 2 3 exact))
      (is #2A((1 0) (0 1)) (call 'identity-matrix 2 exact))
      (is #2A((0) (1) (0)) (call 'unit-column 3 1 exact))
      (let* ((a (if exact #2A((1 2) (3 4)) (in-floats #2A((1 2) (3 4)))))
             (matrix (dense a))
             (copy (call 'copy-of matrix))
             (thick (call 'copy-of (sparse a))))
        (is #2A((0 0) (0 0)) (call 'zero-like matrix))
        (is a copy)
        (is a thick)
        (expect (eq copy (call 'clear copy)) "CLEAR returns its target")
        (is #2A((0 0) (0 0)) copy)
        (is a matrix)
        (expect (eq copy (call 'copy-into copy matrix)) "COPY-INTO returns its target")
        (is a copy)
        (call 'clear matrix)
        (is a copy)))))

(deftest sums-by-the-definition
    (:suite contract :trials 40 :claim "Sums, multiples and combinations are those of the definition, for dense and sparse matrices, exactly in rationals")
  (with-prng (prng)
    (let* ((rows (1+ (prng-below prng 5))) (columns (1+ (prng-below prng 5)))
           (a (drawn-array prng rows columns :floats floats))
           (b (drawn-array prng rows columns :floats floats))
           (x (drawn-number prng)) (y (drawn-number prng))
           (sum (plain-sum x a y b)))
      (dolist (make '(dense sparse))
        (expect (agree-p (call 'combination (list x y) (list (dense a) (funcall make b))) sum floats))
        (expect (agree-p (call 'scaled x (funcall make a)) (plain-sum x a) floats))
        (let ((target (call 'scaled x (dense a))))
          (expect (eq target (call 'add-scaled target y (funcall make b))))
          (expect (agree-p target sum floats))))
      (expect (not (call 'exact-p (call 'scaled 1d0 (dense a)))) "a float scale makes floats")
      (expect (not (call 'exact-p (call 'combination '(1 1d0) (list (dense a) (dense b)))))))))

(deftest products-by-the-definition
    (:suite contract :trials 60 :claim "Products and Kronecker products are those of the definition, for every mixture of dense and sparse, exactly in rationals")
  (with-prng (prng)
    (let* ((n (1+ (prng-below prng 4))) (m (1+ (prng-below prng 4))) (l (1+ (prng-below prng 4)))
           (a (drawn-array prng n m :floats floats))
           (b (drawn-array prng m l :floats floats))
           (start (drawn-array prng n l :floats floats))
           (big (drawn-array prng (* n m) (* m l) :floats floats))
           (x (drawn-number prng))
           (square (drawn-array prng l l)))
      (dolist (make-a '(dense sparse))
        (dolist (make-b '(dense sparse))
          (let ((ma (funcall make-a a)) (mb (funcall make-b b)) (target (dense start)))
            (expect (agree-p (call 'product ma mb) (plain-product a b) floats))
            (expect (eq target (call 'add-product target x ma mb)))
            (expect (agree-p target (plain-sum 1 start x (plain-product a b)) floats))
            (expect (agree-p (call 'kronecker ma mb) (plain-kronecker a b) floats))
            (let ((target (dense big)))
              (expect (eq target (call 'add-kronecker target x ma mb)))
              (expect (agree-p target (plain-sum 1 big x (plain-kronecker a b)) floats))))))
      ;; three factors, of which the last is rational whatever the others are
      (expect (agree-p (call 'product (dense a) (dense b) (dense square)) (plain-product a b square) floats))
      (let* ((same (dense a)) (copy (call 'product same)))
        (expect (agree-p copy a floats))
        (expect (not (eq same copy)) "the product of one matrix is a copy")))))

(deftest adjoints-and-transposes
    (:suite contract :trials 30 :claim "Adjoints and transposes are those of the definition, and sparse for a sparse matrix; ADD-ADJOINT adds the adjoint in place")
  (with-prng (prng)
    (let* ((a (drawn-array prng (1+ (prng-below prng 4)) (1+ (prng-below prng 4)) :floats floats))
           (turned (table (columns a) (rows a) (lambda (i j) (aref a j i))))
           (square (drawn-array prng 4 4 :floats floats))
           (target (dense square)))
      (dolist (make '(dense sparse))
        (expect (equalp (plain-adjoint a) (back (call 'adjoint (funcall make a)))))
        (expect (equalp turned (back (call 'transposed (funcall make a)))))
        (expect (equalp (table (rows a) (columns a) (lambda (i j) (conjugate (aref a i j))))
                        (back (call 'conjugated (funcall make a)))))
        (expect-equal (eq make 'sparse) (call 'sparse-p (call 'adjoint (funcall make a)))))
      (expect (eq target (call 'add-adjoint target)))
      (expect (agree-p target (plain-sum 1 square 1 (plain-adjoint square)) floats)))))

(deftest entries-move-as-stated
    (:suite contract :trials 30 :claim "RESHAPED, REALIGNED, SUBMATRIX and TRACED-OUT put each entry where the contract says")
  (with-prng (prng)
    (flet ((size () (1+ (prng-below prng 3))))
      (let* ((k (size)) (l (size)) (i (size)) (j (size))
             (a (drawn-array prng (* k l) (* i j) :floats floats))
             (choi (call 'realigned (dense a) k l i j))
             (rows (loop repeat (size) collect (prng-below prng (* k l))))
             (columns (loop repeat (size) collect (prng-below prng (* i j)))))
        (expect (equalp (table (* k i) (* l j)
                               (lambda (r c)
                                 (multiple-value-bind (r1 r2) (floor r i)
                                   (multiple-value-bind (c1 c2) (floor c j)
                                     (aref a (+ (* r1 l) c1) (+ (* r2 j) c2))))))
                        (back choi)))
        (expect (equalp a (back (call 'realigned choi k i l j))) "it undoes itself")
        (expect (equalp (table (* i j) (* k l) (lambda (r c) (row-major-aref a (+ (* r k l) c))))
                        (back (call 'reshaped (dense a) (* i j) (* k l)))))
        (dolist (make '(dense sparse))
          (expect (equalp (table (length rows) (length columns)
                                 (lambda (r c) (aref a (nth r rows) (nth c columns))))
                          (back (call 'submatrix (funcall make a) rows columns)))))
        (let* ((a (drawn-array prng k k :floats floats)) (b (drawn-array prng l l :floats floats))
               (c (drawn-array prng i i :floats floats))
               (whole (plain-kronecker a (plain-kronecker b c))))
          (expect (agree-p (call 'traced-out (dense whole) k l i)
                           (plain-sum (plain-trace b) (plain-kronecker a c)) floats)))))))

(deftest numbers-by-the-definition
    (:suite contract :trials 40 :claim "Traces, inner products and norms are those of the definition")
  (with-prng (prng)
    (let* ((n (1+ (prng-below prng 5))) (m (1+ (prng-below prng 5)))
           (a (drawn-array prng n m :floats floats)) (b (drawn-array prng m n :floats floats))
           (c (drawn-array prng n m :floats floats)) (square (drawn-array prng n n :floats floats)))
      (flet ((is (expected value) (expect (if floats (close-p expected value) (eql expected value)))))
        (dolist (make '(dense sparse))
          (is (plain-trace (plain-product a b)) (call 'trace-of-product (funcall make a) (dense b))))
        (is (plain-trace square) (call 'matrix-trace (dense square)))
        (is (plain-trace (plain-product (plain-adjoint a) c)) (call 'inner-product (dense a) (dense c))))
      (let ((a (in-floats a)))
        (expect (close-p (largest a) (call 'largest-entry (dense a))))
        (expect (close-p (sqrt (loop for i below (* n m) sum (expt (abs (row-major-aref a i)) 2)))
                         (call 'frobenius-norm (dense a))))
        (expect (close-p (loop for j below m maximize (loop for i below n sum (abs (aref a i j))))
                         (call 'one-norm (dense a))))))))

(deftest distance-from-the-adjoint
    (:suite contract :trials 20 :claim "ASYMMETRY is the largest entry of the difference from the adjoint, and the integer 0 for an exact matrix that is its own")
  (with-prng (prng)
    (let ((a (drawn-array prng 3 3 :floats floats)) (h (drawn-hermitian prng 3)))
      (expect (close-p (distance (in-floats a) (in-floats (plain-adjoint a))) (call 'asymmetry (dense a))))
      (expect-equal 0 (call 'asymmetry (dense h)))
      (expect (close-p 0 (call 'asymmetry (dense (in-floats h))))))))

(deftest linear-systems
    (:suite contract :trials 60 :claim "SOLVE finds what it should, exactly in rationals, and refuses a matrix of lower rank, whose null vectors are as many as its rank falls short, independent, and taken to 0")
  (with-prng (prng)
    (let* ((n (1+ (prng-below prng 6)))
           (rank (1+ (prng-below prng n)))
           (a (if (= rank n)
                  (drawn-array prng n n :floats floats)
                  (plain-product (drawn-array prng n rank :floats floats) (drawn-array prng rank n :floats floats))))
           (b (drawn-array prng n 2 :floats floats))
           (factors (call 'factorise (dense a)))
           (found (call 'factorisation-rank factors))
           (x (call 'solve factors (dense b)))
           (nulls (call 'null-vectors factors))
           (scale (max 1 (largest a) (largest b))))
      (observe :rank (list n rank found))
      (expect (<= found rank))
      (expect-equal (plain-rank a floats) found :description "the rank of plain elimination in rationals")
      (expect-equal (- n found) (length nulls))
      (if (= found n)
          (let ((x (back x)))
            (expect (if floats
                        (close-p (plain-product a x) b (* 1d-12 scale (max 1 (largest x))))
                        (same-p (plain-product a x) b))))
          (expect-equal nil x))
      (dolist (v nulls)
        (expect (if floats
                    (close-p (plain-product a (back v)) (table n 1 (constantly 0)) (* 1d-12 scale (max 1 (largest (back v)))))
                    (same-p (plain-product a (back v)) (table n 1 (constantly 0))))))
      (when nulls
        (expect-equal (length nulls)
                      (plain-rank (table n (length nulls) (lambda (i j) (aref (back (nth j nulls)) i 0))) floats)
                      :description "the null vectors are independent"))
      (if floats
          (expect (and (<= 0 (call 'factorisation-largest-dropped factors))
                       (or (zerop found)
                           (< (call 'factorisation-largest-dropped factors)
                              (call 'factorisation-smallest-kept factors)))))
          (expect-equal '(nil nil) (list (call 'factorisation-largest-dropped factors)
                                         (call 'factorisation-smallest-kept factors)))))))

(defun plain-rank (array floats)
  "The rank of ARRAY by elimination in rationals, with its entries, or in floats their products'
rounding, taken as the nearest number with a small denominator."
  (let ((a (table (rows array) (columns array)
                  (lambda (i j)
                    (let ((value (aref array i j)))
                      (if floats
                          (complex (/ (round (* 3600 (rational (realpart value)))) 3600)
                                   (/ (round (* 3600 (rational (imagpart value)))) 3600))
                          value)))))
        (rank 0))
    (dotimes (j (columns a) rank)
      (let ((row (loop for i from rank below (rows a) unless (zerop (aref a i j)) return i)))
        (when row
          (dotimes (k (columns a)) (rotatef (aref a row k) (aref a rank k)))
          (loop for i from (1+ rank) below (rows a)
                for factor = (/ (aref a i j) (aref a rank j))
                do (dotimes (k (columns a)) (decf (aref a i k) (* factor (aref a rank k)))))
          (incf rank))))))

(deftest nearly-singular-systems
    (:suite contract :claim "The smallest pivot kept and the largest dropped tell a clear rank from a doubtful one, and the tolerance moves the cut")
  (flet ((facts (small &rest keys)
           (let ((f (apply #'call 'factorise (dense (table 3 3 (lambda (i j) (if (= i j) (nth i (list 2d0 1d0 small)) 0d0)))) keys)))
             (list (call 'factorisation-rank f) (call 'factorisation-smallest-kept f) (call 'factorisation-largest-dropped f)))))
    (expect-equal '(3 1d-9 0d0) (facts 1d-9))
    (expect-equal '(2 1d0 1d-15) (facts 1d-15))
    (expect-equal '(2 1d0 1d-9) (facts 1d-9 :tolerance 1d-6))
    (expect-equal '(2 1d0 0d0) (facts 0d0))))

(defun rebuilt (terms size)
  "The sum of D V V* over TERMS, conses (D . V), of SIZE rows."
  (reduce (lambda (sum term) (plain-sum 1 sum (car term) (plain-product (back (cdr term)) (plain-adjoint (back (cdr term))))))
          terms :initial-value (table size size (constantly 0))))

(deftest pivots-are-large
    (:suite contract :claim "A small number in the first place doesn't spoil a solution, as it does when it is the pivot")
  (let ((solution (call 'array-of (call 'solve (call 'factorise (call 'matrix-of #2A((1d-20 1d0) (1d0 1d0))))
                                    (call 'matrix-of #2A((1d0) (2d0)))))))
    (expect (close-p 1 (aref solution 0 0) 1d-14))
    (expect (close-p 1 (aref solution 1 0) 1d-14))))

(deftest hermitian-factors
    (:suite contract :trials 80 :claim "The terms of LDL add up to the matrix, exactly in rationals; there are as many as its rank; and those with a negative weight are as many as its negative eigenvalues")
  (with-prng (prng)
    (let* ((n (1+ (prng-below prng 5)))
           (kind (prng-below prng 3))
           (a (case kind
                (0 (drawn-hermitian prng n :floats floats))
                (1 (drawn-positive prng n (1+ (prng-below prng n)) :floats floats))
                ;; nothing on the diagonal, so that no step can start there
                (t (let ((h (drawn-hermitian prng n)))
                     (dotimes (i n) (setf (aref h i i) 0))
                     (if floats (in-floats h) h)))))
           (terms (call 'ldl (dense a))))
      (observe :kind kind)
      (expect (if floats
                  (close-p (rebuilt terms n) a (* 1d-12 (max 1 (largest a))))
                  (equalp (rebuilt terms n) a)))
      (expect-equal (plain-rank a floats) (length terms))
      (expect (notany #'zerop (mapcar #'car terms)))
      (expect-equal (count-if (lambda (value) (< value (* -1d-9 (max 1 (largest a)))))
                              (call 'hermitian-eigen (dense a)))
                    (count-if #'minusp (mapcar #'car terms)))
      (when (= kind 1) (expect (every #'plusp (mapcar #'car terms)))))))

(deftest hermitian-factors-by-hand
    (:suite contract :claim "LDL of [[1, 2], [2, 1]] has weights of both signs, and that of a zero matrix has no terms")
  (expect-equal '(-1 1) (sort (mapcar (lambda (term) (signum (car term))) (call 'ldl (dense #2A((1 2) (2 1))))) #'<))
  (expect-equal '() (call 'ldl (dense #2A((0 0) (0 0)))))
  (expect-equal '() (call 'ldl (dense #2A((0d0 0d0) (0d0 0d0))))))

(deftest known-exponentials
    (:suite contract :claim "The exponential has its closed form for a rotation, a nilpotent matrix and a diagonal one, small and large")
  (dolist (angle '(1d-9 1d-2 1/5 9/10 2 5 30))
    (expect (close-p (back (call 'exponential (dense (table 2 2 (lambda (i j) (* angle (- i j)))))))
                     (table 2 2 (lambda (i j) (if (= i j) (cos (float angle 1d0)) (* (- i j) (sin (float angle 1d0))))))
                     (* 1d-15 (max 8 (* 8 angle))))))
  (expect (close-p (back (call 'exponential (dense #2A((0 3 0) (0 0 4) (0 0 0))))) #2A((1 3 6) (0 1 4) (0 0 1)) 1d-14))
  (expect (close-p (back (call 'exponential (dense #2A((#C(0 1) 0) (0 -40)))))
                   (table 2 2 (lambda (i j) (cond ((/= i j) 0) ((= i 0) (exp #C(0d0 1d0))) (t (exp -40d0)))))
                   1d-15))
  (expect (equalp #2A((1 0) (0 1)) (back (call 'exponential (dense #2A((0 0) (0 0))))))))

(deftest exponentials-multiply
    (:suite contract :trials 40 :claim "The exponential of A times that of -A is 1, and that of 2 A is its square")
  (with-prng (prng)
    (let* ((n (1+ (prng-below prng 5)))
           (a (plain-sum (/ 1 (expt 3 (prng-below prng 5))) (drawn-array prng n n :floats floats)))
           (e (back (call 'exponential (dense a))))
           (inverse (back (call 'exponential (dense (plain-sum -1 a))))))
      (expect (close-p (plain-product e inverse) (plain-identity n)
                       (* 1d-13 (max 1 (* (largest e) (largest inverse))))))
      (expect (close-p (back (call 'exponential (dense (plain-sum 2 a)))) (plain-product e e)
                       (* 1d-12 (max 1 (expt (largest e) 2))))))))

(deftest hermitian-eigenvectors
    (:suite contract :trials 40 :claim "Eigenvalues come in rising order, their vectors are orthonormal, and the two rebuild the matrix")
  (with-prng (prng)
    (let* ((n (1+ (prng-below prng 7)))
           (a (if (booleans-from prng) (drawn-hermitian prng n :floats floats) (drawn-positive prng n 1 :floats floats))))
      (multiple-value-bind (values vectors) (call 'hermitian-eigen (dense a))
        (let ((v (back vectors)) (scale (* 1d-13 (max 1 (largest a)))))
          (expect-equal n (length values))
          (expect (apply #'<= values))
          (expect (close-p (plain-product (plain-adjoint v) v) (plain-identity n) 1d-13))
          (expect (close-p (plain-product v (table n n (lambda (i j) (if (= i j) (nth i values) 0))) (plain-adjoint v))
                           a scale)))))))

(defun booleans-from (prng)
  "True or false, drawn from PRNG."
  (zerop (prng-below prng 2)))

(deftest sizes-that-do-not-fit
    (:suite contract :claim "An operation on matrices of the wrong sizes signals DIMENSION-MISMATCH")
  (let ((a (dense #2A((1 2 3) (4 5 6)))) (b (dense #2A((1 2) (3 4)))))
    (macrolet ((refused (&rest forms)
                 `(progn ,@(loop for form in forms collect `(expect-signals dimension-mismatch ,form)))))
      (refused (call 'product a a) (call 'add-product (call 'zero-matrix 3 3 t) 1 b a)
               (call 'add-scaled a 1 b) (call 'copy-into a b) (call 'combination '(1 1) (list a b))
               (call 'matrix-trace a) (call 'add-adjoint a) (call 'reshaped a 2 2) (call 'realigned a 2 2 2 2)
               (call 'traced-out a 1 2 1) (call 'trace-of-product a a) (call 'inner-product a b)
               (call 'asymmetry a) (call 'factorise a) (call 'solve (call 'factorise b) (dense #2A((1))))
               (call 'ldl a) (call 'exponential a) (call 'hermitian-eigen a)
               (call 'add-kronecker (call 'zero-matrix 2 2 t) 1 b b)))
    (let ((c (handler-case (call 'product a a) (dimension-mismatch (c) c))))
      (expect-equal '((3 3) (2 3)) (list (dimension-mismatch-expected c) (dimension-mismatch-actual c))))))
