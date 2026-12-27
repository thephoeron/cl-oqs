;;;; src/optimisers.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Search for the least value of a function of many numbers.  Nothing here knows of physics.
;;;;
;;;; MINIMISE-WITHIN-BOUNDS uses the gradient, by the method that Bertsekas (1982, SIAM J. Control Optim. 20,
;;;; 221) calls projected Newton, with the matrix of limited-memory BFGS (Nocedal 1980, Math. Comput. 35, 773)
;;;; in place of the second derivative.  Numbers that sit at a bound, and that the gradient pushes
;;;; against it, are held.  The others take the quasi-Newton step, and what goes beyond a bound is put on it.

(in-package #:cl-oqs/optimisers)

(deftype double-vector ()
  "A simple vector of double-floats."
  '(simple-array double-float (*)))

(defun %vector (count)
  "A fresh vector of COUNT zeros."
  (make-array count :element-type 'double-float :initial-element 0d0))

(defun %inner (a b free)
  "The inner product of A and B over the places where FREE has a 1."
  (declare (type double-vector a b) (type simple-bit-vector free))
  (loop with sum of-type double-float = 0d0
        for i below (length a)
        do (when (= 1 (sbit free i)) (incf sum (* (aref a i) (aref b i))))
        finally (return sum)))

(defun %add (target scale vector)
  "Add SCALE times VECTOR to TARGET."
  (declare (type double-vector target vector) (type double-float scale))
  (dotimes (i (length target) target) (incf (aref target i) (* scale (aref vector i)))))

(defun %clip (vector lower upper)
  "Put each entry of VECTOR that is beyond its bound on it."
  (declare (type double-vector vector lower upper))
  (dotimes (i (length vector) vector)
    (setf (aref vector i) (min (aref upper i) (max (aref lower i) (aref vector i))))))

(defun %moved (point step direction lower upper)
  "POINT plus STEP times DIRECTION, within the bounds, as a fresh vector."
  (%clip (%add (copy-seq point) step direction) lower upper))

(defun %difference (a b)
  "A - B as a fresh vector."
  (%add (copy-seq a) -1d0 b))

(defun %free-places (point gradient lower upper)
  "A bit for each entry of POINT: 0 when it is at a bound against which the step down the GRADIENT pushes."
  (declare (type double-vector point gradient lower upper))
  (let ((free (make-array (length point) :element-type 'bit :initial-element 1)))
    (dotimes (i (length point) free)
      (when (or (and (<= (aref point i) (aref lower i)) (plusp (aref gradient i)))
                (and (>= (aref point i) (aref upper i)) (minusp (aref gradient i))))
        (setf (sbit free i) 0)))))

(defun %largest-free (vector free)
  "The largest absolute value of the entries of VECTOR where FREE has a 1."
  (declare (type double-vector vector) (type simple-bit-vector free))
  (loop with most of-type double-float = 0d0
        for i below (length vector)
        do (when (= 1 (sbit free i)) (setf most (max most (abs (aref vector i)))))
        finally (return most)))

(defun %quasi-newton-direction (gradient free history)
  "Minus the BFGS estimate of the inverse second derivative times GRADIENT, over the places in FREE, from
HISTORY, a list of conses of a step and the change of the gradient over it, the newest first."
  (let ((direction (%vector (length gradient))) (used '()) (scale nil))
    (dotimes (i (length gradient))
      (when (= 1 (sbit free i)) (setf (aref direction i) (- (aref gradient i)))))
    (loop for (step . change) in history
          for curvature = (%inner step change free)
          do (when (> curvature (* 1d-12 (%inner change change free)))
               (let ((part (/ (%inner step direction free) curvature)))
                 (unless scale (setf scale (/ curvature (%inner change change free))))
                 (push (list step change curvature part) used)
                 (%add direction (- part) change))))
    (when scale (dotimes (i (length direction)) (setf (aref direction i) (* scale (aref direction i)))))
    (loop for (step change curvature part) in used
          do (%add direction (- part (/ (%inner change direction free) curvature)) step))
    (dotimes (i (length direction) direction)
      (when (= 0 (sbit free i)) (setf (aref direction i) 0d0)))))

(defun %first-length (point gradient free)
  "A length for a step along the GRADIENT that changes POINT by about a hundredth."
  (/ (* 1d-2 (max 1d0 (%largest-free point free))) (%largest-free gradient free)))

(defun %search-along (function point value gradient direction length lower upper)
  "Look for a lower VALUE of FUNCTION from POINT along DIRECTION, bent at the bounds, first at LENGTH.
Returns the point, its value and its gradient, or NIL when rounding hides any gain."
  (flet ((try (length)
           (let ((new (%moved point length direction lower upper)))
             (multiple-value-bind (new-value new-gradient) (funcall function new)
               (let ((gain (loop for i below (length new)
                                 sum (* (aref gradient i) (- (aref new i) (aref point i))))))
                 (values (and (minusp gain) (<= new-value (+ value (* 1d-4 gain)))) new new-value new-gradient gain))))))
    (loop with best = nil
          repeat 40
          do (multiple-value-bind (enough new new-value new-gradient gain) (try length)
               (cond ((and enough (or (null best) (< new-value (second best))))
                      (setf best (list new new-value new-gradient))
                      ;; go on while the slope at the new point still says that further is much better
                      (if (< (loop for i below (length new) sum (* (aref new-gradient i) (- (aref new i) (aref point i))))
                             (* 9d-1 gain))
                          (setf length (* 2 length))
                          (return (values-list best))))
                     (best (return (values-list best)))
                     ((zerop gain) (return nil))
                     (t (let ((bend (- new-value value gain)))
                          (setf length (* length (if (plusp bend) (min 0.5d0 (max 0.1d0 (/ gain -2 bend))) 0.1d0)))))))
          finally (return (and best (values-list best))))))

(defun minimise-within-bounds (function start lower upper &key (iterations 1000) (tolerance 0) (target nil) (memory 20))
  "Look for a least value of FUNCTION, from START, with each number between those in LOWER and UPPER, all
vectors of double-floats.  FUNCTION takes such a vector, which it may not change, and returns the value there
and the gradient as a fresh vector.  Returns four values: the best point, its value, the number of
iterations, and why the search ended:

- :TARGET, the value is TARGET or less;
- :FLAT, no number that is free to move has a slope of more than TOLERANCE;
- :NO-GAIN, no step made the value less, as happens when rounding hides the rest;
- :ITERATIONS, there were as many as were allowed.

MEMORY is how many steps the estimate of the second derivative remembers."
  (let ((point (%clip (copy-seq start) lower upper)) (history '()))
    (multiple-value-bind (value gradient) (funcall function point)
      (loop for count from 0
            for free = (%free-places point gradient lower upper)
            do (cond ((and target (<= value target)) (return (values point value count :target)))
                     ((<= (%largest-free gradient free) tolerance) (return (values point value count :flat)))
                     ((>= count iterations) (return (values point value count :iterations))))
               (let ((direction (%quasi-newton-direction gradient free history)))
                 (multiple-value-bind (new new-value new-gradient)
                     (%search-along function point value gradient direction
                                    (if history 1d0 (%first-length point gradient free)) lower upper)
                   (cond (new
                          (push (cons (%difference new point) (%difference new-gradient gradient)) history)
                          (when (> (length history) memory) (setf history (subseq history 0 memory)))
                          (setf point new value new-value gradient new-gradient))
                         ;; forget the steps, and try straight down once more
                         (history (setf history '()))
                         (t (return (values point value count :no-gain))))))))))

;;; ------------------------------------------------------------------
;;; Without the gradient
;;;
;;; The method of Nelder and Mead (1965, Comput. J. 7, 308) moves a simplex, N + 1 points for N numbers,
;;; downhill.  It can stop where no optimum is (McKinnon 1998, SIAM J. Optim. 9, 148), because its simplex
;;; goes flat.  So here, as in the variant of Price, Coope and Byatt (2002, J. Optim. Theory Appl. 113, 5),
;;; a point must be better by a least gain e(h) that goes with a size h, and when no move is, the function is
;;; polled at the distance h on both sides of the best point along every axis.  The polled points make the
;;; next simplex, which isn't flat.  Only a poll without a gain makes h smaller.
;;;
;;; This converges.  Each move takes at least e(h) from the sum of the values at the N + 1 points, and each poll with
;;; a gain takes that from the least value.  A function that is bounded below allows only finitely many of these for
;;; each h, so h goes to 0.  A poll at B without a gain says f(B + d) >= f(B) - e(h) for the 2 N steps d = +h or -h along
;;; an axis.  With a continuous derivative its part along each axis is then at most e(h) / h + o(1) in size, and that
;;; goes to 0 since e(h) goes as h squared.  So the derivative is 0 at every limit of such B.

(defun %worst-last (simplex)
  "SIMPLEX, a list of conses of a value and a point, with the lowest value first."
  (stable-sort (copy-list simplex) #'< :key #'car))

(defun %centre (points)
  "The mean of POINTS."
  (let ((centre (%vector (length (first points)))))
    (dolist (point points centre) (%add centre (/ 1d0 (length points)) point))))

(defun %diameter (simplex steps)
  "The largest difference of a point of SIMPLEX from the first in any number, in units of STEPS."
  (loop for (nil . point) in (rest simplex)
        maximize (loop for a across point for b across (cdr (first simplex)) for step across steps
                       maximize (/ (abs (- a b)) step))))

(defun %move-of-simplex (evaluate simplex gain)
  "The point that Nelder and Mead's method puts in place of the worst of SIMPLEX, as a cons of its value and
itself, or NIL when none is better by GAIN.  EVALUATE makes such a cons of a point."
  (let* ((worst (first (last simplex))) (others (butlast simplex)) (centre (%centre (mapcar #'cdr others)))
         (away (%difference centre (cdr worst))))
    (flet ((at (part) (funcall evaluate (%add (copy-seq centre) part away)))
           ;; better in floats too, where a small gain can vanish
           (enough (new) (and (< (car new) (- (car worst) gain)) new)))
      (let ((reflected (at 1d0)))
        (cond ((< (car reflected) (car (first simplex)))
               (let ((further (at 2d0))) (enough (if (< (car further) (car reflected)) further reflected))))
              ((and (< (car reflected) (car (first (last others)))) (enough reflected)))
              (t (let ((nearer (at (if (< (car reflected) (car worst)) 0.5d0 -0.5d0))))
                   (enough (if (< (car nearer) (car reflected)) nearer reflected)))))))))

(defun %polled (evaluate best steps size)
  "The better of the two points at SIZE times STEPS on either side of BEST along each axis, in a list."
  (loop for axis below (length steps)
        collect (flet ((at (sign)
                         (let ((point (copy-seq (cdr best))))
                           (incf (aref point axis) (* sign size (aref steps axis)))
                           (funcall evaluate point))))
                  (let ((up (at 1)) (down (at -1))) (if (<= (car up) (car down)) up down)))))

(defun minimise-by-simplex (function start steps &key (evaluations 10000) (target nil) (least-size 1d-8) (corners nil))
  "Look for a least value of FUNCTION, of a vector of double-floats, from START, without a gradient.  STEPS, a vector of
positive double-floats, says how far to go first in each number.  CORNERS, a list of as many points as there are numbers, makes the first
simplex with START, which is otherwise polled at STEPS.  Returns four values: the best point, its value, the number
of times that FUNCTION was called, and why the search ended:

- :TARGET, the value is TARGET or less;
- :SIZE, nothing better was found at LEAST-SIZE times STEPS around the point;
- :EVALUATIONS, there were about as many as were allowed."
  (let ((count 0) (size 1d0) (simplex '()) (scale 0d0))
    (flet ((evaluate (point) (incf count) (cons (funcall function point) point)))
      (let ((first (evaluate (copy-seq start))))
        (setf simplex (%worst-last (cons first (if corners (mapcar #'evaluate corners) (%polled #'evaluate first steps size))))
              scale (* 1d-6 (- (car (first (last simplex))) (car (first simplex))))))
      (loop
        (let ((gain (* scale size size)) (best (first simplex)))
          (cond ((and target (<= (car best) target)) (return (values (cdr best) (car best) count :target)))
                ((< size least-size) (return (values (cdr best) (car best) count :size)))
                ((>= count evaluations) (return (values (cdr best) (car best) count :evaluations))))
          (let ((new (%move-of-simplex #'evaluate simplex gain)))
            (if new
                (setf simplex (%worst-last (append (butlast simplex) (list new))))
                (let ((width (%diameter simplex steps)) (polled (%polled #'evaluate best steps size)))
                  (setf simplex (%worst-last (cons best polled)))
                  (unless (< (car (first simplex)) (- (car best) gain))
                    (setf size (max (/ size 1000) (min (/ size 2) width))))))))))))
