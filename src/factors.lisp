;;;; src/factors.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Factors of matrices: linear systems and null spaces by elimination, LDL* of
;;;; Hermitian matrices, the exponential, and the eigenvectors of Hermitian
;;;; matrices.  Internal to the library, like the rest of its package.

(in-package #:cl-oqs/matrices)

;;; ------------------------------------------------------------------
;;; Elimination that pivots over rows and columns

(defstruct (factorisation (:copier nil)
                          (:constructor %factorisation
                              (size factors row-order column-order rank
                               smallest-kept largest-dropped)))
  "The square matrix A of SIZE rows as P A Q = L U.  FACTORS has L below the diagonal,
without its ones, and U on it and above.  Row I of P A is row (SVREF ROW-ORDER I) of A, and
column J of A Q is column (SVREF COLUMN-ORDER J) of A.  Pivots from RANK on count as 0."
  (size 0 :type fixnum :read-only t)
  (factors nil :type matrix :read-only t)
  (row-order #() :type simple-vector :read-only t)
  (column-order #() :type simple-vector :read-only t)
  (rank 0 :type fixnum :read-only t)
  (smallest-kept nil :read-only t)
  (largest-dropped nil :read-only t))

(setf (documentation 'factorisation-rank 'function)
      "The number of pivots that count as different from 0."
      (documentation 'factorisation-smallest-kept 'function)
      "The absolute value of the smallest pivot that counts as different from 0, or NIL in rationals."
      (documentation 'factorisation-largest-dropped 'function)
      "The absolute value of the largest pivot that counts as 0, or NIL in rationals.  It is 0 when none does.")

(defun %counting (size)
  "A fresh simple vector of the integers from 0 below SIZE."
  (let ((vector (make-array size)))
    (dotimes (i size vector) (setf (svref vector i) i))))

(defgeneric %swap-rows (matrix a b)
  (:documentation "Exchange the rows A and B of the dense MATRIX.")
  (:method ((matrix float-matrix) a b)
    "In floats."
    (let ((columns (matrix-columns matrix)))
      (dolist (part (list (float-matrix-re matrix) (float-matrix-im matrix)))
        (dotimes (j columns)
          (rotatef (aref part (+ (* a columns) j)) (aref part (+ (* b columns) j)))))))
  (:method ((matrix exact-matrix) a b)
    "In rationals."
    (let ((columns (matrix-columns matrix)) (entries (exact-matrix-entries matrix)))
      (dotimes (j columns)
        (rotatef (svref entries (+ (* a columns) j)) (svref entries (+ (* b columns) j)))))))

(defgeneric %swap-columns (matrix a b)
  (:documentation "Exchange the columns A and B of the dense MATRIX.")
  (:method ((matrix float-matrix) a b)
    "In floats."
    (let ((columns (matrix-columns matrix)))
      (dolist (part (list (float-matrix-re matrix) (float-matrix-im matrix)))
        (dotimes (i (matrix-rows matrix))
          (rotatef (aref part (+ (* i columns) a)) (aref part (+ (* i columns) b)))))))
  (:method ((matrix exact-matrix) a b)
    "In rationals."
    (let ((columns (matrix-columns matrix)) (entries (exact-matrix-entries matrix)))
      (dotimes (i (matrix-rows matrix))
        (rotatef (svref entries (+ (* i columns) a)) (svref entries (+ (* i columns) b)))))))

(defun %largest-below (matrix step)
  "The row, the column and the absolute value of the largest entry of the float MATRIX in its rows and columns from STEP on, or STEP
twice and 0."
  (let ((size (matrix-rows matrix)) (re (float-matrix-re matrix)) (im (float-matrix-im matrix)) (row step) (column step) (best 0d0))
    (declare (type double-vector re im) (type fixnum size row column step) (type double-float best))
    (loop for i of-type fixnum from step below size
          for start of-type fixnum = (* i size)
          do (multiple-value-bind (square place) (largest-square re im (+ start step) (+ start size))
               (when (> square best)
                 (setf best square row i column (- place start)))))
    (values row column (sqrt (the (double-float 0d0) best)))))

(defgeneric %find-pivot (matrix step)
  (:documentation "The row and the column of the pivot to take from the rows and columns of
the square dense MATRIX from STEP on, and its size, which is 0 when all entries there are 0.")
  (:method ((matrix float-matrix) step)
    "The entry of largest absolute value."
    (%largest-below matrix step))
  (:method ((matrix exact-matrix) step)
    "The first entry that isn't 0, row by row."
    (let ((size (matrix-rows matrix)) (entries (exact-matrix-entries matrix)))
      (loop for i from step below size
            do (loop for j from step below size
                     do (let ((value (svref entries (+ (* i size) j))))
                          (unless (zerop value)
                            (return-from %find-pivot (values i j (abs value)))))))
      (values step step 0))))

(defgeneric %eliminate (matrix step)
  (:documentation "Clear the column STEP of the square dense MATRIX below its pivot, and keep
the factors there.  Returns the values of %FIND-PIVOT for the next step.")
  (:method ((matrix float-matrix) step)
    "In floats."
    (let* ((size (matrix-rows matrix))
           (re (float-matrix-re matrix)) (im (float-matrix-im matrix))
           (pivot-row (* step size))
           (inverse (/ (complex (aref re (+ pivot-row step)) (aref im (+ pivot-row step)))))
           (u (realpart inverse)) (v (imagpart inverse))
           (next-row (1+ step)) (next-column (1+ step)) (best 0d0))
      (declare (type double-vector re im) (type fixnum size step pivot-row next-row next-column)
               (type double-float u v best))
      (loop for i of-type fixnum from (1+ step) below size
            do (let* ((row (* i size))
                      (place (+ row step))
                      (a (aref re place)) (b (aref im place))
                      (x (- (* a u) (* b v))) (y (+ (* a v) (* b u))))
                 (declare (type fixnum row place) (type double-float a b x y))
                 (setf (aref re place) x
                       (aref im place) y)
                 (unless (and (zerop x) (zerop y))
                   (add-row re im (1+ place) (- x) (- y) re im (+ pivot-row step 1) (- size step 1)))
                 ;; the search for the next pivot costs less while the row is still in the cache
                 (multiple-value-bind (square place) (largest-square re im (1+ place) (+ row size))
                   (when (> square best)
                     (setf best square next-row i next-column (- place row))))))
      (values next-row next-column (sqrt (the (double-float 0d0) best)))))
  (:method ((matrix exact-matrix) step)
    "In rationals."
    (let* ((size (matrix-rows matrix))
           (entries (exact-matrix-entries matrix))
           (pivot (svref entries (+ (* step size) step))))
      (loop for i from (1+ step) below size
            for row = (* i size)
            for factor = (/ (svref entries (+ row step)) pivot)
            do (setf (svref entries (+ row step)) factor)
               (unless (zerop factor)
                 (loop for j from (1+ step) below size
                       do (decf (svref entries (+ row j))
                                (* factor (svref entries (+ (* step size) j)))))))
      (%find-pivot matrix (1+ step)))))

(defun factorise (matrix &key (tolerance (* 16 (matrix-rows matrix) double-float-epsilon)) (scale 0))
  "The FACTORISATION of the square MATRIX.  Each pivot in floats is the largest entry that is
left, and elimination stops at the first that is at most TOLERANCE times the first of all, or times SCALE
when that is larger: the size of the terms that MATRIX is a sum of, whose rounding it has.
FACTORISATION-SMALLEST-KEPT and FACTORISATION-LARGEST-DROPPED then tell how clear that cut
was.  In rationals only a pivot of 0 stops it, and both are NIL."
  (let* ((size (%check-square matrix))
         (work (copy-of matrix))
         (exact (exact-p matrix))
         (rows (%counting size))
         (columns (%counting size))
         (kept nil))
    (multiple-value-bind (row column pivot) (%find-pivot work 0)
      (loop with first = pivot
            for step below size
            do (when (if exact (zerop pivot) (<= pivot (* tolerance (max first scale))))
                 (return (%factorisation size work rows columns step kept (if exact nil pivot))))
               (unless exact (setf kept pivot))
               (unless (= row step)
                 (%swap-rows work row step)
                 (rotatef (svref rows row) (svref rows step)))
               (unless (= column step)
                 (%swap-columns work column step)
                 (rotatef (svref columns column) (svref columns step)))
               (setf (values row column pivot) (%eliminate work step))
            finally (return (%factorisation size work rows columns size kept (if exact nil 0d0)))))))

(defgeneric %subtract-row (target row factors from-row column)
  (:documentation "Subtract from the row ROW of the dense matrix TARGET its row COLUMN times
the entry of the dense matrix FACTORS in FROM-ROW and COLUMN.")
  (:method ((target float-matrix) row (factors float-matrix) from-row column)
    "In floats."
    (let* ((width (matrix-columns target))
           (place (+ (* from-row (matrix-columns factors)) column))
           (x (aref (float-matrix-re factors) place))
           (y (aref (float-matrix-im factors) place))
           (re (float-matrix-re target)) (im (float-matrix-im target))
           (to (* row width)) (from (* column width)))
      (declare (type double-vector re im) (type fixnum width to from) (type double-float x y))
      (unless (and (zerop x) (zerop y))
        (add-row re im to (- x) (- y) re im from width))))
  (:method ((target exact-matrix) row (factors exact-matrix) from-row column)
    "In rationals."
    (let ((width (matrix-columns target))
          (value (svref (exact-matrix-entries factors)
                        (+ (* from-row (matrix-columns factors)) column)))
          (entries (exact-matrix-entries target)))
      (unless (zerop value)
        (dotimes (j width)
          (decf (svref entries (+ (* row width) j))
                (* value (svref entries (+ (* column width) j)))))))))

(defgeneric %divide-row (target row factors)
  (:documentation "Divide the row ROW of the dense matrix TARGET by the entry of the dense
matrix FACTORS on the diagonal in that row.")
  (:method ((target float-matrix) row (factors float-matrix))
    "In floats."
    (let* ((width (matrix-columns target))
           (place (* row (1+ (matrix-columns factors))))
           (inverse (/ (complex (aref (float-matrix-re factors) place)
                                (aref (float-matrix-im factors) place))))
           (x (realpart inverse)) (y (imagpart inverse))
           (re (float-matrix-re target)) (im (float-matrix-im target)))
      (declare (type double-vector re im) (type fixnum width) (type double-float x y))
      (loop for j of-type fixnum from (* row width) below (* (1+ row) width)
            do (let ((u (aref re j)) (v (aref im j)))
                 (setf (aref re j) (- (* x u) (* y v))
                       (aref im j) (+ (* x v) (* y u)))))))
  (:method ((target exact-matrix) row (factors exact-matrix))
    "In rationals."
    (let ((width (matrix-columns target))
          (value (svref (exact-matrix-entries factors) (* row (1+ (matrix-columns factors))))))
      (loop for j from (* row width) below (* (1+ row) width)
            do (setf (svref (exact-matrix-entries target) j)
                     (/ (svref (exact-matrix-entries target) j) value))))))

(defun %inverse-order (order)
  "The list of the places of the integers from 0 on in ORDER, a permutation."
  (let ((inverse (make-list (length order))))
    (loop for value across order
          for place from 0
          do (setf (nth value inverse) place))
    inverse))

(defun %back-substitute (target factors rank)
  "Solve U X = TARGET in place, with U the first RANK rows and columns of FACTORS."
  (loop for i from (1- rank) downto 0
        do (loop for k from (1+ i) below rank
                 do (%subtract-row target i factors i k))
           (%divide-row target i factors))
  target)

(defun solve (factorisation right)
  "The matrix X with A X = RIGHT, fresh and dense, for the matrix A of FACTORISATION; or NIL
when its rank is below its size.  RIGHT is dense and has the kind of number of A."
  (let ((size (factorisation-size factorisation))
        (factors (factorisation-factors factorisation))
        (columns (loop for j below (matrix-columns right) collect j)))
    (%check-size right size (matrix-columns right))
    (%check-same-kind factors right)
    (when (= size (factorisation-rank factorisation))
      (let ((x (submatrix right (coerce (factorisation-row-order factorisation) 'list) columns)))
        (dotimes (i size)
          (dotimes (k i)
            (%subtract-row x i factors i k)))
        (%back-substitute x factors size)
        (submatrix x (%inverse-order (factorisation-column-order factorisation)) columns)))))

(defun null-vectors (factorisation)
  "A list of columns, fresh dense matrices, that span what the matrix of FACTORISATION takes
to 0.  There are as many as its rank falls short of its size."
  (let* ((size (factorisation-size factorisation))
         (rank (factorisation-rank factorisation))
         (factors (factorisation-factors factorisation))
         (order (%inverse-order (factorisation-column-order factorisation)))
         (kept (loop for i below rank collect i)))
    (loop for free from rank below size
          collect (let ((x (unit-column size free (exact-p factors))))
                    (when kept
                      ;; U X = -(column FREE of U), for the entries above RANK
                      (let ((top (scaled -1 (submatrix factors kept (list free)))))
                        (%back-substitute top factors rank)
                        (loop for i in kept do (%add-row x i top i))))
                    (submatrix x order '(0))))))

(defun %add-row (target row source from)
  "Add the row FROM of the dense matrix SOURCE to the row ROW of the dense matrix TARGET, of as
many columns."
  (let* ((width (matrix-columns target)) (to (* row width)) (from (* from width)))
    (dotimes (j width target)
      (if (exact-p target)
          (incf (svref (exact-matrix-entries target) (+ to j))
                (svref (exact-matrix-entries source) (+ from j)))
          (progn
            (incf (aref (float-matrix-re target) (+ to j))
                  (aref (float-matrix-re source) (+ from j)))
            (incf (aref (float-matrix-im target) (+ to j))
                  (aref (float-matrix-im source) (+ from j))))))))

;;; ------------------------------------------------------------------
;;; LDL* of Hermitian matrices

(defun %entry (matrix row column)
  "The entry of the dense MATRIX in ROW and COLUMN, as a number."
  (let ((place (+ (* row (matrix-columns matrix)) column)))
    (if (exact-p matrix)
        (svref (exact-matrix-entries matrix) place)
        (complex (aref (float-matrix-re matrix) place) (aref (float-matrix-im matrix) place)))))

(defun %largest-on-diagonal (matrix)
  "The row of the largest absolute value on the diagonal of the dense MATRIX, and that value."
  (let ((best 0) (size -1))
    (dotimes (i (matrix-rows matrix) (values best size))
      (let ((here (abs (realpart (%entry matrix i i)))))
        (when (> here size) (setf best i size here))))))

(defgeneric %largest-off-diagonal (matrix)
  (:documentation "The row and the column of the largest entry above the diagonal of the dense MATRIX, and the sum of the absolute values of its
parts, or 0 for all three when there is none.")
  (:method ((matrix matrix))
    "For any kind of number."
    (let ((row 0) (column 0) (size 0))
      (dotimes (i (matrix-rows matrix) (values row column size))
        (loop for j from (1+ i) below (matrix-rows matrix)
              for value = (%entry matrix i j)
              for here = (+ (abs (realpart value)) (abs (imagpart value)))
              when (> here size) do (setf row i column j size here)))))
  (:method ((matrix float-matrix))
    "In floats."
    (let ((row 0) (column 0) (size 0d0) (rows (matrix-rows matrix)) (re (float-matrix-re matrix)) (im (float-matrix-im matrix)))
      (declare (type index row column rows) (type double-float size) (type double-vector re im))
      (dotimes (i rows (values row column size))
        (loop for j of-type index from (1+ i) below rows
              do (let* ((place (+ (the index (* i rows)) j)) (here (+ (abs (aref re place)) (abs (aref im place)))))
                   (when (> here size) (setf row i column j size here))))))))

;;; Let Z be a column with D = Z* A Z not 0, and V = A Z / D.  Then A - D V V* takes Z to 0,
;;; and everything that A takes to 0, so its rank is one lower, and V isn't a combination of
;;; the columns that later steps give.  With Z a unit column this is the usual step, whose
;;; pivot is an entry on the diagonal.  When the diagonal is 0, or far too small, a Z with two
;;; entries does it, and the same formula holds.

(defun %pivot-column (matrix row column)
  "A column Z with Z* MATRIX Z far from 0, when the entry of the Hermitian MATRIX in ROW and
COLUMN is large and those on the diagonal in ROW and COLUMN are small."
  (let* ((value (%entry matrix row column))
         (size (+ (abs (realpart value)) (abs (imagpart value))))
         (rows (matrix-rows matrix))
         (exact (exact-p matrix)))
    (combination (list 1 (/ (conjugate value) size))
                 (list (unit-column rows row exact) (unit-column rows column exact)))))

(defun %take-term (rest z)
  "Subtract from the Hermitian matrix REST, in place, the term D V V* that Z leads to, and
return it as the cons (D . V)."
  (let* ((image (product rest z))
         (d (realpart (inner-product z image)))
         (v (scaled (/ d) image)))
    (add-product rest (- d) v (adjoint v))
    (cons d v)))

(defun ldl (matrix &key (tolerance (* 16 (matrix-rows matrix) double-float-epsilon)))
  "A list of conses (D . V) of a real number that isn't 0 and a fresh dense column, with the
square Hermitian MATRIX the sum of all D V V*.  The columns are independent, so MATRIX has as
many negative eigenvalues as there are negative Ds.  In floats what is left counts as 0 once no
entry of it is larger than TOLERANCE times the largest entry of MATRIX; in rationals the sum is
exact."
  (%check-square matrix)
  (let* ((rest (copy-of matrix))
         (exact (exact-p matrix))
         (limit (if exact 0 (* tolerance (largest-entry matrix)))))
    ;; each term lowers the rank by one, so there are no more terms than rows
    (loop repeat (matrix-rows matrix)
          for (pivot size) = (multiple-value-list (%largest-on-diagonal rest))
          for (row column other) = (multiple-value-list (%largest-off-diagonal rest))
          until (and (<= size limit) (<= other limit))
          collect (%take-term rest (if (> (* 8 size) other)
                                       (unit-column (matrix-rows rest) pivot exact)
                                       (%pivot-column rest row column))))))

;;; ------------------------------------------------------------------
;;; The exponential

(defun %pade-weights (order)
  "The coefficients of the numerator of the diagonal Pade approximant of e to the X of ORDER,
from that of X to the 0 on, scaled so that the first is 1."
  (loop with factorials = (loop for k from 0 to (* 2 order)
                                for f = 1 then (* f k) collect f)
        for j from 0 to order
        collect (/ (* (nth (- (* 2 order) j) factorials) (nth order factorials))
                   (* (nth (* 2 order) factorials) (nth (- order j) factorials)
                      (nth j factorials)))))

(defparameter *pade-orders*
  (loop for (order limit) in '((3 1.495585217958292d-2) (5 2.539398330063230d-1)
                               (7 9.504178996162932d-1) (9 2.097847961257068d0)
                               (13 5.371920351148152d0))
        collect (list order limit (%pade-weights order)))
  "The orders of the Pade approximants, the 1-norm up to which each is good to the last digit
of a double-float (Higham 2005, SIAM J. Matrix Anal. Appl. 26, 1179, table 2.3), and its
coefficients.")

(defun %pade (matrix weights)
  "The diagonal Pade approximant of the exponential of the dense MATRIX with the coefficients
WEIGHTS: with U the odd and V the even part of the numerator, (V - U)^-1 (V + U)."
  (let* ((square (product matrix matrix))
         (powers (loop for power = (identity-matrix (matrix-rows matrix)) then (product power square)
                       repeat (/ (length weights) 2)
                       collect power))
         (even (loop for (weight nil) on weights by #'cddr collect weight))
         (odd (loop for (nil weight) on weights by #'cddr collect weight))
         (u (product matrix (combination odd powers)))
         (v (combination even powers)))
    (solve (factorise (combination '(1 -1) (list v u)) :tolerance 0)
           (combination '(1 1) (list v u)))))

(defun exponential (matrix)
  "The exponential of the square MATRIX, in floats, as a fresh dense matrix, by scaling, a Pade
approximant and squaring."
  (%check-square matrix)
  (let* ((matrix (dense-of (floating matrix)))
         (norm (one-norm matrix))
         (choice (or (find-if (lambda (entry) (<= norm (second entry))) *pade-orders*)
                     (first (last *pade-orders*))))
         (halvings (loop for size = norm then (/ size 2)
                         while (> size (second choice))
                         count t))
         (result (%pade (if (zerop halvings) matrix (scaled (expt 2 (- halvings)) matrix))
                        (third choice))))
    (loop repeat halvings do (setf result (product result result)))
    result))

;;; ------------------------------------------------------------------
;;; The derivative of the exponential

(defun %pade-with-derivative (matrix direction weights)
  "What %PADE returns, and its derivative at MATRIX along DIRECTION: each product and the solution, by the rule for the derivative
of a product."
  (flet ((times (a b)
           ;; conses of a matrix and its derivative
           (cons (product (car a) (car b)) (combination '(1 1) (list (product (cdr a) (car b)) (product (car a) (cdr b))))))
         (sum (weights pairs)
           (cons (combination weights (mapcar #'car pairs)) (combination weights (mapcar #'cdr pairs)))))
    (let* ((own (cons matrix direction)) (square (times own own)) (size (matrix-rows matrix))
           (powers (loop for power = (cons (identity-matrix size) (zero-matrix size size)) then (times power square)
                         repeat (/ (length weights) 2)
                         collect power))
           (u (times own (sum (loop for (nil weight) on weights by #'cddr collect weight) powers)))
           (v (sum (loop for (weight nil) on weights by #'cddr collect weight) powers))
           (low (sum '(1 -1) (list v u))) (high (sum '(1 1) (list v u)))
           (factors (factorise (car low) :tolerance 0)) (value (solve factors (car high))))
      (values value (solve factors (combination '(1 -1) (list (cdr high) (product (cdr low) value))))))))

(defun exponential-derivative (matrix direction)
  "The exponential of the square MATRIX, and as the second value its derivative there along DIRECTION, a matrix of the same
size: the part of first order in H of the exponential of MATRIX + H DIRECTION.  Both are fresh dense matrices in floats.  It is
the derivative of the steps of EXPONENTIAL (Al-Mohy and Higham 2009, SIAM J. Matrix Anal. Appl. 30, 1639)."
  (%check-square matrix)
  (%check-size direction (matrix-rows matrix) (matrix-columns matrix))
  (let* ((matrix (dense-of (floating matrix))) (direction (dense-of (floating direction)))
         ;; the derivative converges more slowly than the exponential, so go by a larger norm
         (norm (* 3/2 (one-norm matrix)))
         (choice (or (find-if (lambda (entry) (<= norm (second entry))) *pade-orders*) (first (last *pade-orders*))))
         (halvings (loop for size = norm then (/ size 2) while (> size (second choice)) count t))
         (scale (expt 2 (- halvings))))
    (multiple-value-bind (result derivative)
        (%pade-with-derivative (scaled scale matrix) (scaled scale direction) (third choice))
      (loop repeat halvings
            do (setf derivative (combination '(1 1) (list (product derivative result) (product result derivative)))
                     result (product result result)))
      (values result derivative))))

;;; ------------------------------------------------------------------
;;; Eigenvectors of Hermitian matrices

(defun %rotate-columns (matrix p q c x y)
  "Replace the columns P and Q of the dense float MATRIX by C P - conj(S) Q and S P + C Q, for
the number S with the parts X and Y."
  (let ((columns (matrix-columns matrix))
        (re (float-matrix-re matrix)) (im (float-matrix-im matrix)))
    (declare (type double-vector re im) (type fixnum columns p q) (type double-float c x y))
    (dotimes (i (matrix-rows matrix))
      (let* ((to-p (+ (the fixnum (* i columns)) p)) (to-q (+ (the fixnum (* i columns)) q))
             (a (aref re to-p)) (b (aref im to-p)) (u (aref re to-q)) (v (aref im to-q)))
        (setf (aref re to-p) (- (* c a) (+ (* x u) (* y v)))
              (aref im to-p) (- (* c b) (- (* x v) (* y u)))
              (aref re to-q) (+ (* c u) (- (* x a) (* y b)))
              (aref im to-q) (+ (* c v) (+ (* x b) (* y a))))))))

(defun %jacobi-step (matrix vectors p q least)
  "Make the entry of the Hermitian float MATRIX in the row P and the column Q 0 by a rotation,
and turn the columns of VECTORS along with it.  Leave an entry of absolute value LEAST or less."
  (let* ((value (%entry matrix p q))
         (size (abs value)))
    (when (> size least)
      (let* ((ratio (/ (- (realpart (%entry matrix q q)) (realpart (%entry matrix p p)))
                       (* 2 size)))
             (tangent (/ (if (minusp ratio) -1d0 1d0) (+ (abs ratio) (sqrt (1+ (* ratio ratio))))))
             (cosine (/ (sqrt (1+ (* tangent tangent)))))
             (sine (* tangent cosine (/ value size))))
        ;; M R, and then R* M as (M R)* turned the same way
        (%rotate-columns matrix p q cosine (realpart sine) (imagpart sine))
        (let ((turned (adjoint matrix)))
          (%rotate-columns turned p q cosine (realpart sine) (imagpart sine))
          (copy-into matrix turned))
        (%rotate-columns vectors p q cosine (realpart sine) (imagpart sine))))))

(defun %off-diagonal-norm (matrix)
  "The Frobenius norm of the dense MATRIX without its diagonal."
  (let ((sum 0d0))
    (%map-sizes (lambda (i j size) (unless (= i j) (incf sum (* size size)))) matrix)
    (sqrt sum)))

(defun hermitian-eigen (matrix)
  "The eigenvalues of the Hermitian MATRIX, a list of double-floats in rising order, and a fresh
dense matrix whose columns are orthonormal eigenvectors in the same order, by Jacobi's
method."
  (let* ((size (%check-square matrix))
         (work (copy-of (floating matrix)))
         (vectors (identity-matrix size))
         (limit (* double-float-epsilon (frobenius-norm work))))
    ;; the off-diagonal part shrinks quadratically in the end: ten sweeps are plenty for any
    ;; size, and the bound only stops a matrix that isn't Hermitian from going on for ever
    (loop repeat 60
          until (<= (%off-diagonal-norm work) limit)
          do (dotimes (p size)
               (loop for q from (1+ p) below size do (%jacobi-step work vectors p q (/ limit size)))))
    (let ((order (sort (loop for i below size collect i) #'<
                       :key (lambda (i) (realpart (%entry work i i))))))
      (values (loop for i in order collect (realpart (%entry work i i)))
              (submatrix vectors (loop for i below size collect i) order)))))
