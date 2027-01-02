;;;; src/stabilised.lisp

;;;; Copyright (c) 2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; A steady state from nothing but products of the generator and states, for systems that forget fast, as a chain of spins that all lose
;;;; energy.
;;;;
;;;; For a generator L that keeps the trace, the equation L(X) + C tr(X) 1/D = C 1/D has the steady states with the trace 1 as its solutions, D being
;;;; the number of levels and C any number that isn't 0, here one as large as L.  The method is BiCGStab(2) (Sleijpen and Fokkema 1993,
;;;; Electron. Trans. Numer. Anal. 1, 11), which keeps nine states, however many steps it takes, and goes two steps of bi-conjugate gradients
;;;; before each polynomial of degree 2 that makes the residual small.

(in-package #:cl-oqs/matrices)

(defconstant +planned-products+ 1000
  "The most products after which STABILISED-STEADY-STATE has to be done.")

(defun widest-front (matrices)
  "How many levels can be reached at once, in the fewest steps, from the first level or the first of those that are never reached from there.  A step goes from
a level to another by an entry, in either direction, of one of MATRICES, a list of sparse ones.  A ladder has few at a time, and a product of
many small systems has a good part of all."
  (let* ((size (matrix-rows (first matrices))) (neighbours (make-array size :initial-element '())) (reached (make-array size :initial-element nil)) (widest 0))
    (dolist (matrix matrices)
      (dotimes (i size)
        (loop for n from (aref (sparse-matrix-starts matrix) i) below (aref (sparse-matrix-starts matrix) (1+ i))
              for j = (aref (sparse-matrix-places matrix) n)
              do (push j (svref neighbours i))
                 (push i (svref neighbours j)))))
    (dotimes (first size widest)
      (unless (svref reached first)
        (setf (svref reached first) t)
        (loop for front = (list first) then (loop for i in front
                                                  nconc (loop for j in (svref neighbours i)
                                                              unless (svref reached j) collect j and do (setf (svref reached j) t)))
              while front do (setf widest (max widest (length front))))))))

(defun %drawn-planes (planes)
  "Fill PLANES with numbers from -1/2 to 1/2 that depend on nothing but their number, by a linear congruential generator.  Returns PLANES."
  (let ((numbers (planes-numbers planes)) (state 1))
    (declare (type double-vector numbers) (type (unsigned-byte 32) state))
    (loop for i from (planes-padding planes) below (+ (planes-padding planes) (planes-count planes))
          do (setf state (logand #x7FFFFFFF (+ 12345 (* 1103515245 state)))
                   (aref numbers i) (- (/ state (expt 2d0 31)) 0.5d0)))
    planes))

(defun %vectors (count size)
  "A vector of COUNT vectors of SIZE zeros."
  (let ((vectors (make-array count))) (dotimes (i count vectors) (setf (svref vectors i) (%doubles size)))))

(defun stabilised-steady-state (map levels scale goal limit)
  "A steady state of the generator with the SLICED-MAP MAP for LEVELS levels, as a dense float matrix, and the number of products with MAP that it
took.  The state is its own adjoint and has the trace 1.  SCALE is about the size of the generator, and GOAL the norm of L(X) at which it
stops.  The state is NIL when the steps break down, or when they get on so slowly that LIMIT or +PLANNED-PRODUCTS+ products won't be enough."
  (let* ((padding (sliced-map-padding map)) (count 0) (share (/ scale levels)) (step (1+ levels)) (loops (loops-in-use))
         (weights (%doubles 2)) (rows (make-array 2)) (sums (%doubles +lanes+))
         (x (make-planes levels padding)) (shadow (planes-numbers (%drawn-planes (make-planes levels padding)))) (size (length shadow))
         ;; the vectors of the method, as plain numbers
         (r (%vectors 3 size)) (u (%vectors 3 size)) (spare (%doubles size))
         (rho 1d0) (alpha 0d0) (omega 1d0) (first 0d0))
    (declare (type double-float share rho alpha omega first) (type simple-vector r u rows) (type double-vector weights sums shadow spare)
             (type index padding count step size))
    (labels ((add-to-diagonal (numbers value)
               (declare (type double-vector numbers) (type double-float value))
               (dotimes (i levels) (incf (aref numbers (+ padding (the index (* i step)))) value)))
             (trace-of (numbers)
               (declare (type double-vector numbers))
               (let ((sum 0d0))
                 (declare (type double-float sum))
                 (dotimes (i levels sum) (incf sum (aref numbers (+ padding (the index (* i step))))))))
             (inner (a b) (the double-float (sum-of-products a b sums)))
             (apply-to (target source)
               (incf count)
               (funcall (loops-slices loops) target source (sliced-map-starts map) (sliced-map-offsets map) (sliced-map-numbers map) padding
                        1d0 0d0 source 0d0)
               (add-to-diagonal target (* share (the double-float (trace-of source)))))
             (add (target base a first &optional (b 0d0) second)
               ;; BASE + A FIRST + B SECOND
               (setf (aref weights 0) a (aref weights 1) b (svref rows 0) first (svref rows 1) second)
               (funcall (loops-sum loops) target base weights rows (if second 2 1) 0 size))
             (slow-p (norm)
               ;; the norm should fall in a straight line, on a scale of logarithms
               (and (>= count (min limit 100))
                    (or (>= count limit)
                        (>= norm first)
                        (> (* count (/ (log (/ goal first)) (log (/ norm first)))) +planned-products+))))
             (give-up () (return-from stabilised-steady-state (values nil count))))
      (add-to-diagonal (svref r 0) share)
      (setf first (sqrt (the (double-float 0d0) (inner (svref r 0) (svref r 0)))))
      (loop
        (let ((norm (sqrt (the (double-float 0d0) (inner (svref r 0) (svref r 0))))))
          (when (<= norm goal) (return))
          (when (slow-p norm) (give-up)))
        (setf rho (* (- omega) rho))
        (dotimes (j 2)
          (when (zerop rho) (give-up))
          (let* ((now (inner (svref r j) shadow)) (beta (* alpha (/ now rho))))
            (setf rho now)
            (loop for i to j
                  do (add spare (svref r i) (- beta) (svref u i))
                     (rotatef spare (svref u i)))
            (apply-to (svref u (1+ j)) (svref u j))
            (let ((divisor (inner (svref u (1+ j)) shadow)))
              (when (zerop divisor) (give-up))
              (setf alpha (/ rho divisor)))
            (loop for i to j do (add (svref r i) (svref r i) (- alpha) (svref u (1+ i))))
            (apply-to (svref r (1+ j)) (svref r j))
            (add (planes-numbers x) (planes-numbers x) alpha (svref u 0))))
        ;; the polynomial 1 - A L - B L^2 that leaves the least
        (let* ((xx (inner (svref r 1) (svref r 1))) (xy (inner (svref r 1) (svref r 2))) (yy (inner (svref r 2) (svref r 2)))
               (x0 (inner (svref r 1) (svref r 0))) (y0 (inner (svref r 2) (svref r 0))) (size (- (* xx yy) (* xy xy))))
          (declare (type double-float xx xy yy x0 y0 size))
          ;; parallel vectors leave no choice, and no next step
          (unless (> size (* 1d-14 xx yy)) (give-up))
          (let ((a (/ (- (* yy x0) (* xy y0)) size)) (b (/ (- (* xx y0) (* xy x0)) size)))
            (setf omega b)
            (add (planes-numbers x) (planes-numbers x) a (svref r 0) b (svref r 1))
            (add (svref u 0) (svref u 0) (- a) (svref u 1) (- b) (svref u 2))
            (add (svref r 0) (svref r 0) (- a) (svref r 1) (- b) (svref r 2)))))
      (let ((state (add-adjoint (copy-into (zero-matrix levels levels) x))))
        (values (scaled (/ (realpart (matrix-trace state))) state) count)))))
