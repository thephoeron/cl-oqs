;;;; tests/optimisers.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The searches of cl-oqs/optimisers, on functions whose least values are known.

(in-package #:cl-oqs/tests)

(defun doubles (&rest numbers)
  "A vector of double-floats."
  (map '(simple-array double-float (*)) (lambda (number) (coerce number 'double-float)) numbers))

(defun wide (count sign)
  "A bound that bounds nothing, COUNT times."
  (make-array count :element-type 'double-float :initial-element (* sign 1d300)))

(defun rosenbrock (x)
  "Rosenbrock's function of 1960, 100 (y - x^2)^2 + (1 - x)^2, and its gradient.  Its least value is 0 at (1, 1)."
  (let* ((a (aref x 0)) (b (aref x 1)) (bend (- b (* a a))))
    (values (+ (* 100 bend bend) (expt (- 1 a) 2))
            (doubles (- (* -400 a bend) (* 2 (- 1 a))) (* 200 bend)))))

(defun near-p (expected point tolerance)
  "True when each number of POINT is within TOLERANCE of that in EXPECTED."
  (every (lambda (a b) (<= (abs (- a b)) tolerance)) expected point))

(deftest the-valley-of-rosenbrock
    (:suite optimisers :claim "Both searches follow Rosenbrock's bent valley to its least value")
  (multiple-value-bind (point value count reason)
      (cl-oqs/optimisers:minimise-within-bounds #'rosenbrock (doubles -1.2d0 1) (wide 2 -1) (wide 2 1) :target 1d-20)
    (expect (near-p '(1 1) point 1d-8))
    (expect (<= value 1d-20))
    (expect-equal :target reason)
    ;; far fewer steps than the thousands that steps along the gradient need
    (observe :steps count)
    (expect (< count 80)))
  (multiple-value-bind (point value count reason)
      (cl-oqs/optimisers:minimise-by-simplex (lambda (x) (values (rosenbrock x))) (doubles -1.2d0 1) (doubles 0.5d0 0.5d0) :least-size 1d-9)
    (expect (near-p '(1 1) point 1d-6))
    (expect (< value 1d-12))
    (expect-equal :size reason)
    (observe :calls count)
    (expect (< count 2000))))

(deftest least-values-at-a-bound
    (:suite optimisers :trials 20 :claim "Within bounds the least value of a convex quadratic is found, with the slope 0 in the free numbers and outward at a bound")
  (with-factors ((seed (integers 0 100000)) (size (integers 1 8)))
    (let* ((prng (make-prng seed)) (random (lambda () (/ (- (prng-below prng 2001) 1000) 500d0)))
           (root (let ((a (make-array (list size size))))
                   (dotimes (i (* size size) a) (setf (row-major-aref a i) (funcall random)))))
           (centre (apply #'doubles (loop repeat size collect (funcall random)))))
      ;; (x - c)* (R* R + 1) (x - c)
      (flet ((quadratic (x)
               (let* ((d (map 'list #'- x centre))
                      (r (loop for i below size collect (loop for j below size for e in d sum (* (aref root i j) e))))
                      (g (loop for j below size for e in d
                               collect (* 2 (+ e (loop for i below size for q in r sum (* (aref root i j) q)))))))
                 (values (+ (reduce #'+ (mapcar #'* d d)) (reduce #'+ (mapcar #'* r r))) (apply #'doubles g)))))
        (let ((low (make-array size :element-type 'double-float :initial-element -1d0))
              (high (make-array size :element-type 'double-float :initial-element 0.5d0)))
          (multiple-value-bind (point value count reason)
              (cl-oqs/optimisers:minimise-within-bounds #'quadratic (wide size 1) low high :tolerance 1d-5)
            (declare (ignore value count))
            (expect-equal :flat reason)
            (expect (every #'<= low point high))
            (let ((gradient (nth-value 1 (quadratic point))))
              (expect (loop for x across point for g across gradient
                            always (cond ((= x -1) (>= g -1d-5)) ((= x 1/2) (<= g 1d-5)) (t (<= (abs g) 1d-5)))))
              ;; the search without a gradient can't do better from there
              (expect (>= (nth-value 1 (cl-oqs/optimisers:minimise-by-simplex
                                        (lambda (x) (if (every #'<= low x high) (values (quadratic x)) 1d9))
                                        point (make-array size :element-type 'double-float :initial-element 0.1d0) :evaluations 2000))
                          (- (quadratic point) 1d-9))))))))))

(defun mckinnon (tau theta phi)
  "McKinnon's function of 1998, whose least value is -1/4 at (0, -1/2)."
  (lambda (x)
    (let ((a (aref x 0)) (b (aref x 1)))
      (+ (* theta (if (minusp a) phi 1) (expt (abs a) tau)) b (* b b)))))

(defun plain-simplex (function points steps)
  "The best point after STEPS moves of Nelder and Mead's own method, which shrinks when nothing else helps."
  (let ((simplex (loop for point in points collect (cons (funcall function point) point))))
    (flet ((evaluate (point) (cons (funcall function point) point)))
      (loop repeat steps
            do (setf simplex (sort simplex #'< :key #'car))
               (let ((new (cl-oqs/optimisers::%move-of-simplex #'evaluate simplex 0)))
                 (setf simplex (if new
                                   (append (butlast simplex) (list new))
                                   (loop with best = (cdr (first simplex))
                                         for (nil . point) in simplex
                                         collect (evaluate (map '(simple-array double-float (*))
                                                                (lambda (a b) (/ (+ a b) 2)) best point)))))))
      (cdr (first (sort simplex #'< :key #'car))))))

(deftest where-a-simplex-goes-flat
    (:suite optimisers :claim "On McKinnon's functions the method of Nelder and Mead stops at the origin, where the slope isn't 0, and the search here goes on to the least value")
  (let ((a (/ (+ 1 (sqrt 33d0)) 8)) (b (/ (- 1 (sqrt 33d0)) 8)))
    (loop for (tau theta phi) in '((2 6 60) (3 6 400))
          for function = (mckinnon tau theta phi)
          do (expect (near-p '(0 0) (plain-simplex function (list (doubles 1 1) (doubles a b) (doubles 0 0)) 200) 1d-6))
             (multiple-value-bind (point value count reason)
                 (cl-oqs/optimisers:minimise-by-simplex function (doubles 0 0) (doubles 1 1) :least-size 1d-7
                                                                 :corners (list (doubles 1 1) (doubles a b)))
               (expect (near-p '(0 -1/2) point 1d-2))
               (expect (close-p -1/4 value 1d-10))
               ;; it ends by itself, also where rounding hides every gain
               (expect-equal :size reason)
               (expect (< count 1000))))))

(deftest how-a-search-ends
    (:suite optimisers :claim "A search says why it ended")
  (flet ((bowl (x) (values (+ 1 (expt (aref x 0) 2)) (doubles (* 2 (aref x 0)))))
         (reason (&rest options)
           (nth-value 3 (apply #'cl-oqs/optimisers:minimise-within-bounds #'rosenbrock (doubles -1.2d0 1) (wide 2 -1) (wide 2 1) options))))
    (expect-equal :target (reason :target 5))
    (expect-equal :iterations (reason :iterations 3))
    (expect-equal :flat (reason :tolerance 1d-3))
    ;; the gradient has the wrong sign, so no step along it helps
    (multiple-value-bind (point value count reason)
        (cl-oqs/optimisers:minimise-within-bounds (lambda (x) (multiple-value-bind (value slope) (bowl x)
                                                                (values value (doubles (- (aref slope 0))))))
                                                  (doubles 1) (wide 1 -1) (wide 1 1))
      (expect-equal '(1d0 2d0 0 :no-gain) (list (aref point 0) value count reason)))
    ;; forty lengths from 0 are all a loss, and forty along a line that never ends are all a gain
    (flet ((searched (function)
             (multiple-value-list (cl-oqs/optimisers:minimise-within-bounds function (doubles 0) (wide 1 -1) (wide 1 1) :iterations 1))))
      (destructuring-bind (point value count reason) (searched (lambda (x) (values (abs (aref x 0)) (doubles 1))))
        (expect-equal '(0d0 0d0 0 :no-gain) (list (aref point 0) value count reason)))
      (expect (< 1d8 (aref (first (searched (lambda (x) (values (- (aref x 0)) (doubles -1))))) 0))))
    (flet ((reason (&rest options)
             (nth-value 3 (apply #'cl-oqs/optimisers:minimise-by-simplex (lambda (x) (values (bowl x))) (doubles 3) (doubles 1) options))))
      (expect-equal :target (reason :target 1.5d0))
      (expect-equal :evaluations (reason :evaluations 5))
      (expect-equal :size (reason))
      (flet ((calls (size) (nth-value 2 (cl-oqs/optimisers:minimise-by-simplex (lambda (x) (values (bowl x))) (doubles 3) (doubles 1) :least-size size))))
        (expect (< (calls 1/2) 35))
        (expect (< (calls 1/2) (calls 1d-3) (calls 1d-6)))))))

(deftest a-bound-can-turn-a-step-uphill
    (:suite optimisers :claim "When a bound cuts off the part of a step that goes down, a shorter step is tried until one gains")
  (flet ((sum (x) (values (reduce #'+ x) (doubles 1 1))))
    ;; down along (-2, 1), but the first number can fall by 1/2 only
    (multiple-value-bind (point value)
        (cl-oqs/optimisers::%search-along #'sum (doubles 0 0) 0d0 (doubles 1 1) (doubles -2 1) 1d0 (doubles -1/2 -9) (doubles 9 9))
      (expect (< value 0))
      (expect (<= -1/2 (aref point 0) 0)))))
