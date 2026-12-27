;;;; tests/states.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

(defun mixed-qubit (x y z)
  "The state of a qubit with the Bloch vector X, Y, Z, which are rational."
  (table 2 2 (lambda (i j)
               (/ (cond ((/= i j) (complex x (if (= i 0) (- y) y)))
                        ((= i 0) (+ 1 z))
                        (t (- 1 z)))
                  2))))

(deftest entropy-of-known-states
    (:suite states :claim "The entropy is 0 bits for a pure state, the logarithm to the base 2 of D for no information in D dimensions, and adds up over a product")
  (expect (close-p 0 (state-entropy #(3/5 #C(0 4/5))) 1d-12))
  (expect (close-p 0 (state-entropy #(0 1)) 0))
  (loop for size from 1 to 5
        do (expect (close-p (log (float size 1d0) 2d0) (state-entropy (table size size (lambda (i j) (if (= i j) (/ size) 0)))) 1d-12)))
  (expect (close-p (- 2 (* 3/4 (log 3d0 2d0))) (state-entropy #2A((1/4 0) (0 3/4))) 1d-12))
  (let ((a (mixed-qubit 1/2 1/3 1/5)) (b #2A((1/4 0) (0 3/4))))
    (expect (close-p (+ (state-entropy a) (state-entropy b)) (state-entropy (tensor-product a b)) 1d-12))))

(deftest distances-of-qubits
    (:suite states :trials 30 :claim "For qubits with the Bloch vectors R and S the trace distance is |R - S| / 2, and the fidelity is (1 + R.S + sqrt((1 - R.R) (1 - S.S))) / 2")
  (with-factors ((seed (integers 0 *seeds*)))
    (let ((prng (make-prng seed)))
      (flet ((drawn () (loop repeat 3 collect (/ (- (prng-below prng 101) 50) 90))))
        (let* ((r (drawn)) (s (drawn)) (a (apply #'mixed-qubit r)) (b (apply #'mixed-qubit s)))
          (flet ((dot (x y) (reduce #'+ (mapcar #'* x y))))
            (let ((difference (mapcar #'- r s)))
              (expect (close-p (/ (sqrt (float (dot difference difference) 1d0)) 2) (trace-distance a b) 1d-12)))
            (expect (close-p (/ (+ 1 (dot r s) (sqrt (float (* (- 1 (dot r r)) (- 1 (dot s s))) 1d0))) 2)
                             (state-fidelity a b) 1d-12))
            (expect (close-p (state-fidelity a b) (state-fidelity b a) 1d-12))
            (expect (close-p 1 (state-fidelity a a) 1d-12))
            (expect (close-p 0 (trace-distance a a) 1d-12))))))))

(deftest distances-of-vectors
    (:suite states :claim "For vectors the fidelity is the square of their inner product, and sizes that differ are errors")
  (expect (close-p 9/25 (state-fidelity #(1 0) #(3/5 4/5)) 1d-12))
  (expect (close-p 4/5 (trace-distance #(1 0) #(3/5 4/5)) 1d-12))
  (expect (close-p 0 (state-fidelity #(1 0 0) #(0 1 0)) 1d-12))
  (expect-signals dimension-mismatch (state-fidelity #(1 0) #(1 0 0)))
  (expect-signals dimension-mismatch (trace-distance #(1 0) #(1 0 0)))
  (expect-signals argument-error (state-entropy "10")))
