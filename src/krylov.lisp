;;;; src/krylov.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; What a linear map does, when the map is a function and its matrix would be too large.
;;;;
;;;; An ACTION is a function of a target, a matrix of zeros, and a matrix X.  It returns the image of X, which may be
;;;; in the target.  X is never changed.  The matrices are dense and in floats.  With the inner product tr(X* Y) they
;;;; are vectors like any others.
;;;;
;;;; Both functions work in a Krylov space: they apply the map again and again to one matrix, make the results
;;;; orthonormal (Arnoldi 1951), and solve the small problem that is left.

(in-package #:cl-oqs/matrices)

(defun %arnoldi (action start most &optional (enough 0))
  "An orthonormal basis of the space of START, ACTION of START, and so on, up to MOST applications.  Returns a
list of the basis matrices, and an array H for which the image of the Jth is the sum over I of H[I, J] times the Ith.
There is one more basis matrix than columns are in use, unless the space is closed.  The third value is the
number of these columns, and the fourth is true when the space is closed.

It also ends when the image of some matrix in the space is as close to START as ENOUGH times its norm.  How close they get is known without
that matrix: the numbers Z with the sum over I of Z[I] H[I, J] = 0 for each J, and Z[0] = 1, make a vector of the length 1 / ENOUGH then."
  (let ((basis (list (scaled (/ (frobenius-norm start)) start)))
        (table (make-array (list (1+ most) most) :initial-element 0))
        (beside (list 1)) (square 1))
    (dotimes (column most (values basis table most nil))
      (let* ((image (copy-of (funcall action (zero-like start) (first (last basis))))) (size (frobenius-norm image)))
        ;; twice is enough, for the rounding errors of the first time
        (loop repeat 2
              do (loop for member in basis
                       for row from 0
                       do (let ((part (inner-product member image)))
                            (incf (aref table row column) part)
                            (add-scaled image (- part) member))))
        (let ((norm (frobenius-norm image)))
          (when (<= norm (* 1d-14 size))
            (return (values basis table (1+ column) t)))
          (setf (aref table (1+ column) column) norm
                basis (append basis (list (scaled (/ norm) image))))
          (when (plusp enough)
            (let ((next (/ (loop for z in beside for row from 0 sum (* z (aref table row column))) (- norm))))
              (setf beside (append beside (list next)))
              (incf square (expt (abs next) 2)))
            (when (>= (* square enough enough) 1)
              (return (values basis table (1+ column) nil)))))))))

(defun %small-exponential (table size length)
  "The exponential of LENGTH times the first SIZE rows and columns of TABLE, whose rows from SIZE on are kept but take no
part: an array of SIZE + 1 rows.  The last entry of its first column says how fast the result leaves the space."
  (let ((square (make-array (list (1+ size) (1+ size)) :initial-element 0)))
    (dotimes (i (1+ size)) (dotimes (j size) (setf (aref square i j) (* length (aref table i j)))))
    (array-of (exponential (matrix-of square)))))

(defun exponential-action (action state length &key (tolerance 1d-10) (dimension 24) (limit 100000))
  "The exponential of LENGTH times the map ACTION, of the dense float matrix STATE, as a fresh matrix.  LENGTH is cut into
steps, in each of which the estimated error is at most its share of TOLERANCE.  DIMENSION is the most applications of ACTION
for each step.  The second value is the number of them in all, or NIL, with NIL for the first value too, when there would
be more than LIMIT."
  (loop with state = (copy-of state)
        with left = length
        with count = 0
        while (plusp left)
        do (when (zerop (largest-entry state)) (return (values state count)))
           (when (>= count limit) (return (values nil nil)))
           (multiple-value-bind (basis table size closed) (%arnoldi action state dimension)
             (incf count size)
             (let ((norm (frobenius-norm state)))
               (loop for step = left then (/ step 2)
                     for column = (%small-exponential table size step)
                     until (or closed (<= (* norm (abs (aref column size 0))) (* tolerance (/ step length))))
                     finally (setf state (zero-like state))
                             (loop for member in basis
                                   for row from 0 to size
                                   do (add-scaled state (* norm (aref column row 0)) member))
                             ;; what rounding leaves of the time
                             (setf left (if (< (- left step) (* 1d-14 length)) 0 (- left step))))))
        finally (return (values state count))))

(defun %rotate-entries (table column row cosine sine)
  "Mix the entries of COLUMN of TABLE in ROW and the row after it."
  (let ((a (aref table row column)) (b (aref table (1+ row) column)))
    (setf (aref table row column) (+ (* cosine a) (* (conjugate sine) b))
          (aref table (1+ row) column) (- (* cosine b) (* sine a)))))

(defun %least-residual (table size norm)
  "The numbers Y for which the norm of NORM E_0 - TABLE Y is least, TABLE having SIZE columns with entries down to one below the
diagonal, and that norm.  TABLE is overwritten."
  (let ((right (make-array (1+ size) :initial-element 0)) (rotations '()))
    (setf (aref right 0) norm)
    (dotimes (column size)
      (loop for (cosine . sine) in (reverse rotations)
            for row from 0
            do (%rotate-entries table column row cosine sine))
      (let* ((a (aref table column column)) (b (aref table (1+ column) column)) (r (sqrt (+ (expt (abs a) 2) (expt (abs b) 2))))
             (cosine (/ (abs a) r)) (phase (if (zerop a) 1 (/ a (abs a)))) (sine (/ (* b (conjugate phase)) r)))
        (push (cons cosine sine) rotations)
        (%rotate-entries table column column cosine sine)
        (setf (aref right (1+ column)) (- (* sine (aref right column)))
              (aref right column) (* cosine (aref right column)))))
    (let ((result (make-array size)))
      (loop for row from (1- size) downto 0
            do (setf (aref result row)
                     (/ (- (aref right row) (loop for column from (1+ row) below size
                                                  sum (* (aref table row column) (aref result column))))
                        (aref table row row))))
      (values result (abs (aref right size))))))

(defun solve-by-iteration (action right start &key (tolerance 1d-10) (dimension 40) (limit 2000))
  "The matrix X, near START, for which ACTION of X is RIGHT, by the method of generalised minimal residuals (Saad and Schultz 1986,
SIAM J. Sci. Stat. Comput. 7, 856), started again after every DIMENSION applications of ACTION.  It ends when the
norm of the residual is TOLERANCE times that of RIGHT, after LIMIT applications, or when a round brings
less than a hundredth of an improvement.  Returns X, the norm of its residual over that of RIGHT, and the
number of applications."
  (loop with whole = (frobenius-norm right)
        with solution = (copy-of start)
        with count = 0
        with last = nil
        for residual = (combination '(1 -1) (list right (funcall action (zero-like solution) solution)))
        for norm = (frobenius-norm residual)
        do (incf count)
           (when (zerop whole) (return (values (zero-like solution) 0d0 count)))
           (when (or (<= norm (* tolerance whole)) (>= count limit) (and last (> norm (* 0.99d0 last))))
             (return (values solution (/ norm whole) count)))
           (setf last norm)
           (multiple-value-bind (basis table size) (%arnoldi action residual (min dimension (- limit count)) (/ (* tolerance whole) 2 norm))
             (incf count size)
             (loop for part across (%least-residual table size norm)
                   for member in basis
                   do (add-scaled solution part member)))))
