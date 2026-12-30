;;;; src/states.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Numbers that need the eigenvalues of a state: its entropy, and how far two states are
;;;; from each other.

(in-package #:cl-oqs)

(defun %positive-root (matrix)
  "The square root of the Hermitian MATRIX, whose negative eigenvalues count as 0."
  (multiple-value-bind (values vectors) (hermitian-eigen matrix)
    (let ((rows (loop for i below (matrix-rows matrix) collect i))
          (root (zero-matrix (matrix-rows matrix) (matrix-rows matrix))))
      (loop for value in values
            for i from 0
            for column = (submatrix vectors rows (list i))
            do (when (plusp value)
                 (add-product root (sqrt value) column (adjoint column))))
      root)))

(defun state-entropy (state)
  "The von Neumann entropy of STATE, a density matrix or a vector, in bits: minus the sum of P log P,
with logarithms to the base 2, over its eigenvalues P."
  (without-underflow
    (let ((values (hermitian-eigen (%state-matrix 'state-entropy 'state state :kind :float))))
      (loop for value in values
            when (plusp value) sum (- (* value (/ (log value) (log 2d0))))))))

(defun %two-states (operator a b)
  "The matrices of the states A and B, of one size, in floats."
  (let ((a (%state-matrix operator 'a a :kind :float)))
    (values a (%state-matrix operator 'b b :kind :float :dimension (matrix-rows a)))))

(defun trace-distance (a b)
  "Half of the sum of the absolute values of the eigenvalues of A - B, for the states A and B.  It is
the largest difference between the probabilities that any measurement gives in the two."
  (without-underflow
    (multiple-value-bind (a b) (%two-states 'trace-distance a b)
      (/ (reduce #'+ (hermitian-eigen (combination '(1 -1) (list a b))) :key #'abs) 2))))

(defun %fidelity (a b)
  "The square of the trace of the root of ROOT(A) B ROOT(A), for matrices without negative
eigenvalues."
  (let* ((root (%positive-root a))
         (values (hermitian-eigen (product root b root))))
    (expt (loop for value in values when (plusp value) sum (sqrt value)) 2)))

(defun state-fidelity (a b)
  "The fidelity of the states A and B: 1 when they are the same, and 0 when some measurement tells
them apart for certain.  For vectors it is the square of the absolute value of their inner product."
  (without-underflow
    (multiple-value-bind (a b) (%two-states 'state-fidelity a b)
      (%fidelity a b))))
