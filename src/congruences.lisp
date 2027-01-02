;;;; src/congruences.lisp

;;;; Copyright (c) 2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Sums of terms A S A* for a small state S, again and again with other A, without garbage.
;;;;
;;;; A measurement takes thousands of steps, in each of which the state becomes M S M* + the sum of C S C* over fixed matrices C, scaled to
;;;; the trace 1, where M = A_0 + the sum of W_k A_k for numbers W that are new in each step.  All of the matrices are sparse and keep the
;;;; same places, so M is one sum of vectors.  And since S is its own adjoint, A S A* is A times the adjoint of A S: two products of a
;;;; sparse matrix with a dense one, for which there are fast loops.
;;;;
;;;; The rows of the dense matrices here are as long as the next multiple of 8, with zeros at the end, so that whole vectors go through
;;;; them.

(in-package #:cl-oqs/matrices)

(defstruct (congruences (:copier nil) (:constructor %make-congruences (size base terms factor others now next work turned)))
  "The matrices A_0, or BASE, the other TERMS A_k and the OTHERS C for states of SIZE levels; the space for M, or FACTOR; and states with
long rows: the one NOW, the NEXT one and two to WORK with."
  (size 0 :type index :read-only t)
  (base nil :type float-sparse :read-only t)
  (terms nil :type simple-vector :read-only t)
  (factor nil :type float-sparse :read-only t)
  (others '() :type list :read-only t)
  (now nil :type float-matrix)
  (next nil :type float-matrix)
  (work nil :type float-matrix :read-only t)
  (turned nil :type float-matrix :read-only t))

(defun make-congruences (base terms others)
  "The CONGRUENCES with the square sparse float matrices BASE for A_0, TERMS for the A_k and OTHERS for the C."
  (let* ((size (%check-square base)) (long (* 8 (ceiling size 8))) (all (aligned (list* base base terms))))
    (%make-congruences size (first all) (coerce (cddr all) 'simple-vector) (second all) others
                       (zero-matrix size long) (zero-matrix size long) (zero-matrix size long) (zero-matrix size long))))

(defun enter-state (congruences state)
  "Make the dense float matrix STATE the one that CONGRUENCES has now."
  (let* ((now (congruences-now congruences)) (size (congruences-size congruences)) (long (matrix-columns now)))
    (%check-size state size size)
    (dotimes (i size congruences)
      (replace (float-matrix-re now) (float-matrix-re state) :start1 (* i long) :start2 (* i size) :end2 (* (1+ i) size))
      (replace (float-matrix-im now) (float-matrix-im state) :start1 (* i long) :start2 (* i size) :end2 (* (1+ i) size)))))

(defun leave-state (target congruences)
  "Give the dense float matrix TARGET the entries of the state that CONGRUENCES has now.  Returns TARGET."
  (let* ((now (congruences-now congruences)) (size (congruences-size congruences)) (long (matrix-columns now)))
    (%check-size target size size)
    (dotimes (i size target)
      (replace (float-matrix-re target) (float-matrix-re now) :start1 (* i size) :start2 (* i long) :end2 (+ (* i long) size))
      (replace (float-matrix-im target) (float-matrix-im now) :start1 (* i size) :start2 (* i long) :end2 (+ (* i long) size)))))

(defun mean-now (congruences matrix)
  "The real part of the trace of the sparse float MATRIX times the state that CONGRUENCES has now."
  (let* ((now (congruences-now congruences)) (long (matrix-columns now)) (br (float-matrix-re now)) (bi (float-matrix-im now))
         (starts (sparse-matrix-starts matrix)) (places (sparse-matrix-places matrix)) (ar (float-sparse-re matrix)) (ai (float-sparse-im matrix))
         (sum 0d0))
    (declare (type index long) (type double-vector br bi ar ai) (type index-vector starts places) (type double-float sum)
             (optimize (speed 3) (safety 0)))
    (dotimes (i (congruences-size congruences) sum)
      (loop for n of-type index from (aref starts i) below (aref starts (1+ i))
            do (let ((place (the index (+ (the index (* (aref places n) long)) i))))
                 (setf sum (+ sum (- (* (aref ar n) (aref br place)) (* (aref ai n) (aref bi place))))))))))

(defun %turn-over (target source size)
  "Give TARGET the adjoint of SOURCE, both with long rows and SIZE levels."
  (let ((tr (float-matrix-re target)) (ti (float-matrix-im target)) (sr (float-matrix-re source)) (si (float-matrix-im source))
        (long (matrix-columns source)))
    (declare (type double-vector tr ti sr si) (type index size long) (optimize (speed 3) (safety 0)))
    (dotimes (i size target)
      (let ((from (the index (* i long))) (to i))
        (declare (type index from to))
        (dotimes (j size)
          (setf (aref tr to) (aref sr from)
                (aref ti to) (- (aref si from))
                from (the index (1+ from))
                to (the index (+ to long))))))))

(defun %add-congruence (congruences target matrix)
  "Add MATRIX S MATRIX* to TARGET, for the state S that CONGRUENCES has now and a sparse MATRIX."
  (let* ((size (congruences-size congruences)) (long (matrix-columns target)) (loop (loops-sparse-rows (loops-in-use)))
         (work (congruences-work congruences)) (turned (congruences-turned congruences))
         (starts (sparse-matrix-starts matrix)) (places (sparse-matrix-places matrix)) (re (float-sparse-re matrix)) (im (float-sparse-im matrix)))
    (declare (type function loop))
    (flet ((add (target source)
             (funcall loop (float-matrix-re target) (float-matrix-im target) starts places re im (float-matrix-re source) (float-matrix-im source)
                      long 0 size)))
      (fill (float-matrix-re work) 0d0)
      (fill (float-matrix-im work) 0d0)
      (add work (congruences-now congruences))
      (add target (%turn-over turned work size)))
    target))

(defun %finish-state (congruences)
  "Make the next state of CONGRUENCES its own adjoint to the last digit, and its trace 1, and make it the one now."
  (let* ((next (congruences-next congruences)) (size (congruences-size congruences)) (long (matrix-columns next))
         (re (float-matrix-re next)) (im (float-matrix-im next)) (trace 0d0))
    (declare (type double-vector re im) (type index size long) (type double-float trace) (optimize (speed 3) (safety 0)))
    (dotimes (i size) (setf trace (+ trace (aref re (the index (* i (the index (1+ long))))))))
    (let ((scale (/ 0.5d0 trace)))
      (dotimes (i size)
        (loop for j of-type index from i below size
              do (let* ((here (+ (the index (* i long)) j)) (there (+ (the index (* j long)) i))
                        (x (* scale (+ (aref re here) (aref re there)))) (y (* scale (- (aref im here) (aref im there)))))
                   ;; in this order the diagonal gets a 0 and no -0
                   (setf (aref re there) x (aref re here) x
                         (aref im there) (- y) (aref im here) y))))))
  (rotatef (congruences-now congruences) (congruences-next congruences))
  congruences)

(defun take-congruences (congruences weights)
  "Take the state of CONGRUENCES to M S M* + the sum of C S C*, over its trace, with the WEIGHTS of the terms of M, a vector."
  (let ((factor (congruences-factor congruences)) (next (clear (congruences-next congruences))) (terms (congruences-terms congruences)))
    (combine-into factor (congruences-base congruences) weights terms (length terms))
    (%add-congruence congruences next factor)
    (dolist (other (congruences-others congruences)) (%add-congruence congruences next other))
    (%finish-state congruences)))

(defun congruence-of (congruences matrix)
  "MATRIX S MATRIX* for the state S that CONGRUENCES has now, and a sparse MATRIX: a fresh dense matrix."
  (let* ((size (congruences-size congruences)) (target (zero-matrix size (matrix-columns (congruences-now congruences)))))
    (submatrix (%add-congruence congruences target matrix) (loop for i below size collect i) (loop for i below size collect i))))
