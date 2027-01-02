;;;; src/real-maps.lisp

;;;; Copyright (c) 2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Maps between Hermitian matrices of a few levels, as full matrices of real numbers.
;;;;
;;;; A Hermitian matrix of D levels is D^2 real numbers, as in src/sparse.lisp: the number in the place (I, J) is the real part of that entry
;;;; for I <= J, and the imaginary part of the entry (J, I) for I > J.  What a generator, or its exponential, does to a state is then
;;;; a real matrix of D^2 rows.  A product of two takes a quarter of the work of one with complex numbers, and the exponential nothing but
;;;; such products.
;;;;
;;;; The matrices are transposed: row K holds what the map makes of the Hermitian matrix with the number 1 in place K and 0 elsewhere.  So
;;;; a state is a row too, and every product goes along rows, which are as long as the next multiple of 8 for the sake of vector code.

(in-package #:cl-oqs/matrices)

(defstruct (real-map (:copier nil) (:constructor %make-real-map (levels &aux (size (* levels levels)) (stride (* 8 (ceiling size 8)))
                                                                         (numbers (%doubles (* size stride))))))
  "A map between Hermitian matrices of LEVELS levels: SIZE rows of STRIDE real NUMBERS, zeros after the first SIZE of them."
  (levels 0 :type index :read-only t)
  (size 0 :type index :read-only t)
  (stride 0 :type index :read-only t)
  (numbers nil :type double-vector))

(defun real-map-of (matrix levels)
  "The square dense float MATRIX, which takes the entries of a state of LEVELS levels, row by row, to those of another, as a REAL-MAP.  It has to
take Hermitian matrices to Hermitian ones."
  (let* ((map (%make-real-map levels)) (size (real-map-size map)) (stride (real-map-stride map)) (numbers (real-map-numbers map))
         (re (float-matrix-re matrix)) (im (float-matrix-im matrix)))
    (declare (type double-vector re im numbers) (type index size stride))
    (%check-size matrix size size)
    (dotimes (i levels map)
      (loop for j from i below levels
            for row of-type index = (* size (+ (* i levels) j))
            for real of-type index = (+ (* i levels) j)
            for imaginary of-type index = (+ (* j levels) i)
            do (flet ((put (k x y)
                        (setf (aref numbers (+ (the index (* k stride)) real)) x)
                        (when (< i j) (setf (aref numbers (+ (the index (* k stride)) imaginary)) y))))
                 (dotimes (k levels)
                   (let ((place (* k (1+ levels)))) (put place (aref re (+ row place)) (aref im (+ row place))))
                   (loop for l from (1+ k) below levels
                         do (let* ((a (+ (* k levels) l)) (b (+ (* l levels) k)) (x (+ row a)) (y (+ row b)))
                              (declare (type index a b x y))
                              ;; the matrix with 1 at (K, L) and (L, K), and that with i and -i there
                              (put a (+ (aref re x) (aref re y)) (+ (aref im x) (aref im y)))
                              (put b (- (aref im y) (aref im x)) (- (aref re x) (aref re y)))))))))))

(defun matrix-of-real-map (map)
  "The dense float matrix of which MAP was made by REAL-MAP-OF, or would be."
  (let* ((levels (real-map-levels map)) (size (real-map-size map)) (stride (real-map-stride map)) (numbers (real-map-numbers map))
         (matrix (zero-matrix size size)) (re (float-matrix-re matrix)) (im (float-matrix-im matrix)))
    (declare (type double-vector re im numbers) (type index size stride))
    (flet ((put (i j column x y) (let ((place (+ (* size (+ (* i levels) j)) column))) (setf (aref re place) x (aref im place) y))))
      (dotimes (i levels matrix)
        (loop for j from i below levels
              do (flet ((entry (k)
                          ;; that of the image of the matrix with the number 1 in place K
                          (values (aref numbers (+ (* k stride) (+ (* i levels) j)))
                                  (if (< i j) (aref numbers (+ (* k stride) (+ (* j levels) i))) 0d0))))
                   (dotimes (k levels)
                     (let ((place (* k (1+ levels))))
                       (multiple-value-bind (x y) (entry place)
                         (put i j place x y)
                         (when (< i j) (put j i place x (- 0d0 y)))))
                     (loop for l from (1+ k) below levels
                           do (let ((a (+ (* k levels) l)) (b (+ (* l levels) k)))
                                (multiple-value-bind (x y) (entry a)
                                  (multiple-value-bind (u v) (entry b)
                                    ;; half of the one, less or more i times half of the other
                                    (put i j a (/ (+ x v) 2) (/ (- y u) 2))
                                    (put i j b (/ (- x v) 2) (/ (+ y u) 2))
                                    (when (< i j)
                                      (put j i b (/ (+ x v) 2) (/ (- u y) 2))
                                      (put j i a (/ (- x v) 2) (/ (- 0d0 (+ y u)) 2)))))))))))))) 

(defun real-combination (weights maps)
  "The sum of MAPS, a list of REAL-MAPs of one size, each times its member of the list WEIGHTS of double-floats."
  (let* ((sum (%make-real-map (real-map-levels (first maps)))) (numbers (real-map-numbers sum)))
    (funcall (loops-sum (loops-in-use)) numbers numbers (coerce weights 'double-vector) (map 'simple-vector #'real-map-numbers maps) (length maps)
             0 (length numbers))
    sum))

(defun %real-product (target after before &optional (clear t))
  "Make TARGET the map BEFORE and then AFTER, all of them different REAL-MAPs.  CLEAR is false when TARGET is 0 already.  Returns TARGET."
  (when clear (fill (real-map-numbers target) 0d0))
  (let ((add-rows (loops-real-rows (loops-in-use))) (size (real-map-size after)) (stride (real-map-stride after)))
    (flet ((block-of-rows (number)
             (let ((low (* number +row-block+)))
               (funcall add-rows (real-map-numbers target) (real-map-numbers before) (real-map-numbers after) stride size stride
                        low (min size (+ low +row-block+))))
             nil))
      (if *runner*
          (map-tasks #'block-of-rows (ceiling size +row-block+) (* +row-block+ size stride))
          (dotimes (number (ceiling size +row-block+)) (block-of-rows number)))))
  target)

(defun real-product (after before)
  "The map BEFORE and then AFTER, a fresh REAL-MAP."
  (%real-product (%make-real-map (real-map-levels after)) after before nil))

(defun %real-norm (map)
  "The largest sum of the absolute values in a row of MAP."
  (let ((numbers (real-map-numbers map)) (stride (real-map-stride map)) (norm 0d0))
    (declare (type double-vector numbers) (type double-float norm) (type index stride))
    (dotimes (i (real-map-size map) norm)
      (let ((sum 0d0))
        (declare (type double-float sum))
        (loop for k of-type index from (* i stride) below (* (1+ i) stride) do (incf sum (abs (aref numbers k))))
        (setf norm (max norm sum))))))

(defun %add-identity (map weight)
  "Add WEIGHT times the identity to MAP, in place.  Returns MAP."
  (let ((numbers (real-map-numbers map)) (step (1+ (real-map-stride map))))
    (declare (type double-vector numbers) (type double-float weight) (type index step))
    (dotimes (i (real-map-size map) map)
      (incf (aref numbers (the index (* i step))) weight))))

(defparameter *taylor-weights*
  (let ((weights (make-array 17)) (factorial 1))
    (dotimes (k 17 weights)
      (when (plusp k) (setf factorial (* factorial k)))
      (setf (aref weights k) (/ 1d0 factorial))))
  "The coefficients of Taylor's series for the exponential, up to that of the power 16.")

(defun real-exponential (map)
  "The exponential of MAP, a fresh REAL-MAP: Taylor's series up to the power 16, for MAP over a power of 2, and then squares.  The series comes
from six products (Paterson and Stockmeyer 1973, SIAM J. Comput. 2, 60), and where the norm is below 0.78 what it leaves out is as
small as rounding (Al-Mohy and Higham 2011, SIAM J. Sci. Comput. 33, 488)."
  (let* ((norm (%real-norm map)) (halvings (loop for size = norm then (/ size 2) while (> size 0.78d0) count t))
         (first (real-combination (list (scale-float 1d0 (- halvings))) (list map)))
         (second (real-product first first)) (third (real-product second first)) (fourth (real-product second second))
         (powers (list first second third)) (work (%make-real-map (real-map-levels map)))
         (sum (%add-identity (%make-real-map (real-map-levels map)) (svref *taylor-weights* 16))))
    ;; ((1/16! A^4 + the terms from 12 to 15) A^4 + those from 8 to 11) and so on
    (loop for low from 12 downto 0 by 4
          do (%real-product work fourth sum)
             (let ((terms (real-combination (loop for k from 1 to 3 collect (svref *taylor-weights* (+ low k))) powers)))
               (%add-identity terms (svref *taylor-weights* low))
               (funcall (loops-sum (loops-in-use)) (real-map-numbers sum) (real-map-numbers terms) (coerce '(1d0) 'double-vector)
                        (vector (real-map-numbers work)) 1 0 (length (real-map-numbers work)))))
    (loop repeat halvings
          do (%real-product work sum sum)
             (rotatef (real-map-numbers work) (real-map-numbers sum)))
    sum))

(defun numbers-of-state (matrix)
  "The real numbers of the Hermitian part of the dense float MATRIX, as a row for REAL-IMAGE."
  (let* ((numbers (%numbers-of matrix)) (row (%doubles (* 8 (ceiling (length numbers) 8)))))
    (replace row numbers)))

(defun state-of-numbers (row levels)
  "The Hermitian matrix of LEVELS levels with the numbers of ROW."
  (%matrix-of-numbers row levels))

(defun real-image (map row)
  "What MAP makes of ROW, the numbers of a Hermitian matrix: a fresh row."
  (let ((image (%doubles (real-map-stride map))))
    (funcall (loops-real-rows (loops-in-use)) image row (real-map-numbers map) (real-map-stride map) (real-map-size map) (real-map-stride map) 0 1)
    image))
