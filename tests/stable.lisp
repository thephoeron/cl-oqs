;;;; tests/stable.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; What README.md promises to keep below 1.0.0.

(in-package #:cl-oqs/tests)

(defparameter *stable-symbols* '(make-lindblad-generator exact-channel)
  "The symbols of the stable surface.")

(deftest stable-generators
    (:suite stable :claim "MAKE-LINDBLAD-GENERATOR takes a Hamiltonian, an array or NIL or a list of (COEFFICIENT . ARRAY) with an array or a cons alone as well, and a list of (RATE . ARRAY), with rationals kept as they are and functions of the time")
  (let ((x #2A((0 1) (1 0))) (jumps (list (cons 1/2 *lower*))))
    (loop for hamiltonian in (list x (cons 1 x) (list (cons 1/2 x) (cons 1/2 x)) (list (cons (constantly 1) x)))
          do (let ((g (make-lindblad-generator hamiltonian jumps)))
               (expect (typep g 'generator))
               (expect (close-p x (generator-hamiltonian g 0)))
               (expect-equal 1/2 (car (first (generator-jumps g))))))
    (expect (generator-exact-p (make-lindblad-generator x jumps)))
    (expect (close-p (plain-sum 0 x) (generator-hamiltonian (make-lindblad-generator nil jumps))))))

(deftest stable-exact-channels
    (:suite stable :claim "EXACT-CHANNEL returns a list of conses of a positive rational and a square array of rationals and complex rationals, with the sum of W K* K exactly 1, and three numbers after it")
  (let ((values (multiple-value-list (exact-channel (evolution-channel (driven-atom 1) 0 1)))))
    (expect-equal 4 (length values))
    (destructuring-bind (kraus added bound leaked) values
      (expect (listp kraus))
      (loop for (weight . matrix) in kraus
            do (expect (and (rationalp weight) (plusp weight)))
               (expect-equal '(2 2) (array-dimensions matrix))
               (dotimes (i 4)
                 (expect (exact-number-p (row-major-aref matrix i)))))
      (expect (exactly-one-p (weighted-square kraus)))
      (expect (rationalp added))
      (expect (typep bound 'double-float))
      (expect (typep leaked 'double-float)))))
