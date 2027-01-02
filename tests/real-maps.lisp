;;;; tests/real-maps.lisp

;;;; Copyright (c) 2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Maps of a few levels as real matrices (src/real-maps.lisp), held against the same maps as complex ones.

(in-package #:cl-oqs/tests)

(defun drawn-real-map (prng levels)
  "The matrix of a drawn generator of LEVELS levels, and that as a REAL-MAP."
  (let ((matrix (dense (in-floats (evolution-generator-matrix (make-lindblad-generator (drawn-hermitian prng levels) (list (cons 1/2 (drawn-array prng levels levels)))))))))
    (values matrix (call 'real-map-of matrix levels))))

(defun as-complex (map)
  "The REAL-MAP MAP as an array of complex numbers."
  (back (call 'matrix-of-real-map map)))

(deftest real-maps-by-the-definition
    (:suite contract :trials 30 :claim "A map between Hermitian matrices as a real matrix comes back, and has the products, sums, images and exponential of the complex matrix, in every form of the loops")
  (with-prng (prng)
    (with-factors ((levels (integers 1 5)) (scale (one-of '(1d-3 1d0 40d0))))
      (multiple-value-bind (a first) (drawn-real-map prng levels)
        (multiple-value-bind (b second) (drawn-real-map prng levels)
          (let ((state (dense (drawn-hermitian prng levels :floats t))) (size (* levels levels)) (small (call 'scaled scale b)))
            (expect (close-p (back a) (as-complex first) 1d-12))
            (flet ((computed ()
                     (list (as-complex (call 'real-product first second))
                           (as-complex (call 'real-combination '(2d0 -3d0) (list first second)))
                           (back (call 'state-of-numbers (call 'real-image first (call 'numbers-of-state state)) levels))
                           (as-complex (call 'real-exponential (call 'real-combination (list scale) (list second)))))))
              (let ((plain (with-form cl-oqs/matrices::*plain-loops* #'computed)))
                (loop for found in plain
                      for expected in (list (call 'product a b) (call 'combination '(2 -3) (list a b))
                                            (call 'reshaped (call 'product a (call 'reshaped state size 1)) levels levels) (call 'exponential small))
                      do (expect (close-p (back expected) found (* 1d-11 (1+ (largest (back expected)))))))
                (dolist (form (every-form))
                  (let ((found (with-form form #'computed)))
                    (expect (if (member form cl-oqs/matrices::*fused-loops-here*)
                                (every (lambda (x y) (close-p x y (* 1d-11 (1+ (largest x))))) plain found)
                                (equalp plain found))
                            (string (cl-oqs/matrices::loops-name form)))))))))))))
