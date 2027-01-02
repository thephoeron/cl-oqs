;;;; src/series.lisp

;;;; Copyright (c) 2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The exponential of a generator that doesn't change, by a series of polynomials.
;;;;
;;;; For a region of the complex plane inside an ellipse, Faber's polynomials F_0, F_1 and so on play the part that Chebyshev's play for an
;;;; interval.  If the numerical range of L, all the values V* L V for unit vectors V, is inside, then no F_K(L) is large, and
;;;;
;;;;   exp(T L) = the sum over K of W_K(T) F_K(L)
;;;;
;;;; needs about as many terms as T times the size of the ellipse, and few more for every further digit.  Each polynomial comes from the two
;;;; before it, with one product with L, which is much less work than that of Runge-Kutta steps, whose length the largest rates and
;;;; frequencies limit.  And the polynomials don't depend on the time, so means at many times need the polynomials only once.
;;;;
;;;; For an ellipse with the centre C and the half axes A along the real axis and B along the imaginary one, and with G = (A + B) / 2 and
;;;; H = (A^2 - B^2) / (4 G^2):
;;;;
;;;;   F_0 = 1,  F_1 = (L - C) / G,  F_2 = (L - C) F_1 / G - 2 H F_0,  F_K+1 = (L - C) F_K / G - H F_K-1,
;;;;
;;;; and the weights obey W_K-1 = (K / (T G)) W_K + H W_K+1, which is stable from large K down.
;;;;
;;;; The ellipse comes from a few steps of Lanczos's method on the symmetric and on the skew part of L, which bound the numerical range on
;;;; the two axes, and a margin.  The steps give estimates, so the norms of the polynomials are watched: if one grows, something of L is
;;;; outside, and the sum starts again with a larger ellipse.
;;;;
;;;; A generator isn't a normal matrix, and its numerical range may reach to the right of 0 although no state grows.  There terms of the size
;;;; of exp(T B), for the right end B, cancel each other.  So a long time is cut into parts for which that stays small.

(in-package #:cl-oqs/matrices)

(defstruct (region (:copier nil) (:constructor make-region (centre real imaginary)))
  "An ellipse: its CENTRE, on the real axis, and its half axes along the REAL and the IMAGINARY axis."
  (centre 0d0 :type double-float :read-only t)
  (real 0d0 :type double-float :read-only t)
  (imaginary 0d0 :type double-float :read-only t))

;;; ------------------------------------------------------------------
;;; The region

(defun %planes-product (a b)
  "The sum of the products of the numbers of the PLANES A and B, for which the padding is the same."
  (let ((x (planes-numbers a)) (y (planes-numbers b)) (sum 0d0) (more 0d0))
    (declare (type double-vector x y) (type double-float sum more) (optimize (speed 3) (safety 0)))
    ;; the padding holds zeros, and is even
    (loop for i of-type index from 0 below (1- (length x)) by 2
          do (setf sum (+ sum (* (aref x i) (aref y i)))
                   more (+ more (* (aref x (1+ i)) (aref y (1+ i))))))
    (+ sum more (if (oddp (length x)) (* (aref x (1- (length x))) (aref y (1- (length x)))) 0d0))))

(defun %add-planes (target scale source)
  "Add SCALE times SOURCE to TARGET, both PLANES."
  (let ((weight (make-numbers 1)))
    (setf (aref weight 0) scale)
    (combine-into target target weight (vector source) 1)))

(defun %scale-planes (planes scale)
  "Multiply PLANES by SCALE, in place."
  (let ((numbers (planes-numbers planes)))
    (declare (type double-vector numbers) (type double-float scale) (optimize (speed 3) (safety 0)))
    (dotimes (i (length numbers) planes)
      (setf (aref numbers i) (* scale (aref numbers i))))))

(defun %extremes (diagonal beside)
  "The least and the greatest eigenvalue of the symmetric tridiagonal matrix with the lists DIAGONAL and BESIDE of numbers on and beside the
diagonal, to a part in a million of its size, by halving."
  (let ((radius (loop for d in diagonal
                      for before = 0d0 then next
                      for (next) on (append beside (list 0d0))
                      maximize (+ (abs d) (abs before) (abs next)))))
    (flet ((below (x)
             ;; how many eigenvalues are below X: the negative pivots
             (loop with pivot = 1d0
                   for d in diagonal
                   for before = 0d0 then next
                   for (next) on (append beside (list 0d0))
                   do (setf pivot (- d x (/ (* before before) pivot)))
                      (when (zerop pivot) (setf pivot -1d-300))
                   count (minusp pivot))))
      (flet ((place (number)
               (let ((low (- radius)) (high radius))
                 (loop repeat 20
                       do (let ((middle (/ (+ low high) 2)))
                            (if (>= (below middle) number) (setf high middle) (setf low middle))))
                 (/ (+ low high) 2))))
        (values (place 1) (place (length diagonal)))))))

(defun %start-of-search (map)
  "A PLANES for MAP with numbers that have no pattern, always the same, and the norm 1."
  (let* ((start (make-planes nil (sliced-map-padding map) (sliced-map-count map))) (state 1) (numbers (planes-numbers start)))
    (loop for i from (planes-padding start) repeat (planes-count start)
          do (setf state (mod (+ 12345 (* 1103515245 state)) (ash 1 31))
                   (aref numbers i) (- (/ state (float (ash 1 31) 1d0)) 0.5d0)))
    (%scale-planes start (/ (sqrt (%planes-product start start))))))

(defun %part-extremes (map transpose sign steps)
  "The extremes of the eigenvalues of (L + SIGN L*) / 2, over the imaginary unit when SIGN is -1, as STEPS steps of Lanczos's method see
them, for the MAP L and its TRANSPOSE."
  (let* ((this (%start-of-search map)) (before (zero-like this)) (next (zero-like this)) (beta 0d0) (diagonal '()) (beside '()) (size 0d0))
    (loop repeat steps
          do (map-planes map next this 0.5d0)
             (map-planes transpose next this (* sign 0.5d0) 0d0 next 1d0)
             (%add-planes next (* (- sign) beta) before)
             (let ((a (if (plusp sign) (%planes-product next this) 0d0)))
               (push a diagonal)
               (%add-planes next (- a) this)
               (setf beta (sqrt (%planes-product next next)) size (max size (abs a) beta))
               (push beta beside))
             ;; the space is closed
             (when (<= beta (* 1d-10 size)) (return))
             (%scale-planes next (/ beta))
             (rotatef before this next))
    (%extremes (reverse diagonal) (reverse (rest beside)))))

(defun map-region (map)
  "An ellipse around the numerical range of MAP, as far as ten steps of Lanczos's method see it, with a margin."
  (let ((transpose (transposed-map map)))
    (multiple-value-bind (low high) (%part-extremes map transpose 1d0 10)
      (let ((low (min 0d0 (* 1.04d0 low))) (high (max 0d0 (* 1.04d0 high)))
            (side (* 1.04d0 (nth-value 1 (%part-extremes map transpose -1d0 10)))))
        (make-region (/ (+ low high) 2) (/ (- high low) 2) (max 0d0 side))))))

(defun larger-region (region)
  "An ellipse around REGION that is larger by a fifth, and by more where it is thin."
  (let* ((more (* 0.1d0 (+ (region-real region) (region-imaginary region)))))
    (make-region (region-centre region) (+ more (region-real region)) (+ more (region-imaginary region)))))

;;; ------------------------------------------------------------------
;;; The weights

(defun %weights-in (weights time region)
  "Set the numbers of WEIGHTS to the first weights of the series for exp(TIME L), and return how many there are.  TIME times the size of
REGION isn't 0."
  (let* ((count (length weights)) (g (/ (+ (region-real region) (region-imaginary region)) 2))
         (h (/ (- (expt (region-real region) 2) (expt (region-imaginary region) 2)) (* 4 g g)))
         (end (+ (region-centre region) (region-real region))) (f (/ (* time g))) (this 1d-280) (next 0d0) (sum 0d0) (power 1d0))
    (declare (type double-vector weights) (type index count) (type double-float time g h end f this next sum power)
             (optimize (speed 3) (safety 0)))
    (loop for k of-type fixnum from (+ count 40) downto 0
          do (when (< k count) (setf (aref weights k) this))
             (let ((new (+ (* (* k f) this) (* h next))))
               (setf next this this new))
             (when (> (abs this) 1d200)
               (setf this (* this 1d-200) next (* next 1d-200))
               (loop for j of-type index from k below count
                     while (/= 0 (aref weights j))
                     do (setf (aref weights j) (* (aref weights j) 1d-200)))))
    ;; at the right end of the ellipse the series is exp(TIME END), and F_K is 1 + H^K, but F_0 is 1
    (setf sum (aref weights 0))
    (loop for k of-type index from 1 below count
          do (setf power (* power h))
             (when (< (abs power) 1d-100) (setf power 0d0))
             (setf sum (+ sum (* (aref weights k) (+ 1 power)))))
    (let ((scale (/ (exp (* time end)) sum)))
      (dotimes (k count count) (setf (aref weights k) (* scale (aref weights k)))))))

(defun %series-length (time region tolerance)
  "The number of terms of the series for exp(TIME L) after which every weight is at most TOLERANCE, and the weights of these terms."
  (let* ((g (/ (+ (region-real region) (region-imaginary region)) 2)) (weights (%doubles (+ 60 (ceiling (* 2.8d0 time g))))))
    (%weights-in weights time region)
    (let ((count (+ 2 (or (position-if (lambda (weight) (> (abs weight) tolerance)) weights :from-end t) 0))))
      (values count (subseq weights 0 (min count (length weights)))))))

(defun longest-part (region)
  "The longest time for which the terms of the series are at most a few thousand and cancel no more than three digits."
  (let ((end (+ (region-centre region) (region-real region))) (size (+ (region-real region) (region-imaginary region))))
    (min (if (plusp end) (/ 7d0 end) most-positive-double-float)
         (if (plusp size) (/ 2000d0 size) most-positive-double-float))))

;;; ------------------------------------------------------------------
;;; The sum

(defun %polynomials (map start region count function)
  "Call FUNCTION with K and F_K(L) START for each K below COUNT, for the MAP L and the PLANES START.  False as soon as one is so large that
something of L is outside of REGION."
  (let* ((g (/ (+ (region-real region) (region-imaginary region)) 2))
         (h (/ (- (expt (region-real region) 2) (expt (region-imaginary region) 2)) (* 4 g g)))
         (a (/ g)) (b (- (/ (region-centre region) g)))
         (before start) (this (zero-like start)) (next (zero-like start)) (most (* 16 (%planes-product start start))))
    (funcall function 0 start)
    (map-planes map this start a b)
    (funcall function 1 this)
    (loop for k from 2 below count
          do (map-planes map next this a b before (if (= k 2) (* -2 h) (- h)))
             (when (and (zerop (mod k 8)) (> (%planes-product next next) most))
               (return nil))
             (funcall function k next)
             (if (= k 2)
                 ;; START isn't ours to write to
                 (setf before this this next next (zero-like start))
                 (rotatef before this next))
          finally (return t))))

(defun %dot-row (row numbers padding)
  "The sum of the weights in ROW, a list of conses (PLACE . WEIGHT), times the numbers at PADDING plus their places."
  (declare (type double-vector numbers) (type index padding))
  (let ((sum 0d0))
    (declare (type double-float sum))
    (loop for (place . weight) in row
          do (setf sum (+ sum (* (the double-float weight) (aref numbers (+ padding (the index place)))))))
    sum))

(defun follow-by-series (map region start times rows tolerance &key end-p)
  "Follow the PLANES START under MAP to each of TIMES, a rising list of double-floats from 0 on, which should be at most LONGEST-PART.  The
values are an array with a row for each time and a column for each of ROWS, lists of conses (PLACE . WEIGHT), that has the sum of each
WEIGHT times the number at its PLACE, then, when END-P is true, the state at the last time, and the number of terms.  The first value is NIL
when REGION is too small.  The weights that are left out are at most TOLERANCE."
  (let* ((last (car (last times))) (size (+ (region-real region) (region-imaginary region))) (means (make-array (list (length times) (length rows)))))
    (if (<= (* last size) 1d-9)
        ;; so short a time that one term of Taylor's series is enough, or a map that is 0
        (let ((end (zero-like start)))
          (loop for time in times
                for i from 0
                do (map-planes map end start time 1d0)
                   (loop for row in rows for j from 0 do (setf (aref means i j) (%dot-row row (planes-numbers end) (planes-padding end)))))
          (values means (and end-p end) 1))
        (multiple-value-bind (count weights) (%series-length last region tolerance)
          (let ((moments (loop repeat (length rows) collect (%doubles count))) (end (and end-p (zero-like start))) (own (%doubles count)))
            (when (%polynomials map start region count
                                (lambda (k term)
                                  (loop for row in rows
                                        for numbers in moments
                                        do (setf (aref numbers k) (%dot-row row (planes-numbers term) (planes-padding term))))
                                  (when (and end-p (< k (length weights)) (/= 0 (aref weights k)))
                                    (%add-planes end (aref weights k) term))))
              (loop for time in times
                    for i from 0
                    do (if (<= (* time size) 1d-9)
                           (loop for row in rows
                                 for j from 0
                                 do (setf (aref means i j) (%dot-row row (planes-numbers start) (planes-padding start))))
                           (progn
                             (%weights-in own time region)
                             (loop for numbers in moments
                                   for j from 0
                                   do (setf (aref means i j) (%sum-of-products own numbers))))))
              (values means end count)))))))

(defun %sum-of-products (a b)
  "The sum of the products of the numbers of A and B, two vectors of one length."
  (declare (type double-vector a b) (optimize (speed 3) (safety 0)))
  (let ((sum 0d0))
    (declare (type double-float sum))
    (dotimes (i (length a) sum) (setf sum (+ sum (* (aref a i) (aref b i)))))))
