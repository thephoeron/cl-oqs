;;;; src/weak-coupling.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Generators for a system that touches a bath weakly.
;;;;
;;;; The bath is coupled through a Hermitian operator A of the system, and is known by its spectrum S(w): the rate, for
;;;; an operator A with entries of size 1, at which it takes the energy w from the system.  For a bath at the inverse
;;;; temperature b, S(-w) = exp(-b w) S(w).  In the eigenbasis of the Hamiltonian, with energies E_i, let
;;;;
;;;;   Q_ij = A_ij S(E_j - E_i) / 2.
;;;;
;;;; To second order in the coupling, with a bath that forgets at once, and without the small shifts of the energies, the
;;;; state changes as (Bloch 1957, Phys. Rev. 105, 1206; Redfield 1957, IBM J. Res. Dev. 1, 19)
;;;;
;;;;   dS/dt = -i [H, S] + Q S A + A S Q* - A Q S - S Q* A,
;;;;
;;;; summed over the couplings.  That keeps the trace and the state Hermitian, but it can make probabilities negative.  For baths in
;;;; equilibrium at one temperature the thermal state R is steady, since then Q R = R Q*, and the terms cancel in pairs.
;;;;
;;;; The secular approximation drops what turns fast.  With A(w) the part of A that takes the energy w from the system, what is
;;;; left is the generator in Lindblad form with a jump A(w) at the rate S(w) for each w (Davies 1974, Commun. Math.
;;;; Phys. 39, 91).

(in-package #:cl-oqs)

(defclass bloch-redfield-generator (evolution-generator)
  ((hamiltonian :initarg :hamiltonian :reader %constant-hamiltonian :documentation "The Hamiltonian, a sparse float matrix.")
   (couplings :initarg :couplings :reader %couplings
              :documentation "For each coupling a cons of the matrices A and Q of the head of this file, in the basis of the
Hamiltonian that was given."))
  (:documentation "A generator for weak coupling to baths, which isn't in Lindblad form: a state can get negative
probabilities.  So there are no trajectories and no channels for it."))

(defun %check-couplings (operator couplings size)
  "Refuse COUPLINGS unless it is a list of conses of a Hermitian array of SIZE and a function.  Returns the conses with float
matrices."
  (%check-list operator 'couplings couplings)
  (loop for coupling in couplings
        collect (progn
                  (unless (and (consp coupling) (%function-designator-p (cdr coupling)))
                    (%refuse operator 'couplings coupling "a cons of a Hermitian array and a function of an energy"))
                  (let ((matrix (floating (%matrix operator 'couplings (car coupling) :dimension size))))
                    (%check-hermitian operator matrix)
                    (cons matrix (cdr coupling))))))

(defun %spectrum-at (operator function energy)
  "The value of the spectrum FUNCTION at ENERGY, which may not be negative."
  (let ((value (funcall function energy)))
    (unless (and (%finite-real-p value) (>= value 0))
      (if (%finite-real-p value)
          (error 'negative-rate :operator operator :rate value :time nil)
          (%refuse operator 'couplings value "a spectrum whose values are finite reals")))
    (%double value)))

(defun %energies-and-vectors (operator hamiltonian)
  "The HAMILTONIAN, an array, as a float matrix, its eigenvalues as a list, and its eigenvectors in the columns of a matrix."
  (let ((matrix (floating (%square-matrix operator 'hamiltonian hamiltonian))))
    (%check-hermitian operator matrix)
    (multiple-value-bind (energies vectors) (hermitian-eigen (dense-of matrix))
      (values matrix energies vectors))))

(defun make-bloch-redfield-generator (hamiltonian couplings)
  "The generator of a system with the constant HAMILTONIAN that is weakly coupled to baths.  COUPLINGS is a list of
conses (A . S), for each bath a Hermitian array and a function: S(W) is the spectrum of the bath at W, the rate at which
it takes the energy W from the system through an entry of A of size 1. When W is negative it gives the system the energy -W.  For a bath
in equilibrium at the temperature T, S(-W) = exp(-W / T) S(W).

Shifts of the energies by the bath are left out.  The result needn't keep states positive: STATE-POSITIVE-P tells.  EVOLVE,
EVOLVE-MEANS, EVOLUTION-MATRIX and STEADY-STATE take it, but trajectories and channels need a generator in Lindblad form, which
MAKE-SECULAR-GENERATOR makes from the same arguments."
  (without-underflow
    (multiple-value-bind (matrix energies vectors) (%energies-and-vectors 'make-bloch-redfield-generator hamiltonian)
      (let ((size (matrix-rows matrix)))
        (make-instance
         'bloch-redfield-generator
         :dimension size :time-dependence :constant :breakpoints '()
         :hamiltonian (sparse-of matrix)
         :couplings (loop for (a . function) in (%check-couplings 'make-bloch-redfield-generator couplings size)
                          for own = (array-of (product (adjoint vectors) a vectors))
                          do (loop for i from 0 for low in energies
                                   do (loop for j from 0 for high in energies
                                            do (setf (aref own i j) (* 1/2 (aref own i j)
                                                                       (%spectrum-at 'make-bloch-redfield-generator function (- high low))))))
                          collect (cons a (product vectors (matrix-of own) (adjoint vectors)))))))))

(defun %left-of-couplings (generator)
  "P = -i H - the sum of A Q for the Bloch-Redfield GENERATOR, a fresh dense matrix."
  (let ((left (copy-of (dense-of (floating (scaled #C(0 -1) (%constant-hamiltonian generator)))))))
    (loop for (a . q) in (%couplings generator) do (add-product left -1 a q))
    left))

(defmethod %superoperator ((generator bloch-redfield-generator) time exact)
  "By Kronecker products, from the four terms."
  (declare (ignore time))
  (when exact (%refuse 'evolution-generator-matrix 'generator generator "a generator that is in rationals"))
  (let* ((size (evolution-generator-dimension generator)) (one (identity-matrix size)) (left (%left-of-couplings generator))
         (target (zero-matrix (* size size) (* size size))))
    (add-kronecker target 1 left one)
    (add-kronecker target 1 one (conjugated left))
    (loop for (a . q) in (%couplings generator)
          do (add-kronecker target 1 q (transposed a))
             (add-kronecker target 1 a (conjugated q)))
    target))

(defmethod %action ((generator bloch-redfield-generator) exact)
  "The four terms, as P S + S P* + the sum of Q S A and A S Q*, with P = -i H - A Q."
  (when exact (%refuse 'evolution-generator-action 'generator generator "a generator that is in rationals"))
  (let ((left (%left-of-couplings generator)))
    (let ((right (adjoint left)) (work (zero-like left)))
      (lambda (time target state)
        (declare (ignore time))
        (add-product target 1 left state)
        (add-product target 1 state right)
        (loop for (a . q) in (%couplings generator)
              do (add-product (clear work) 1 q state)
                 (add-product target 1 work a)
                 (add-product (clear work) 1 a state)
                 (add-product target 1 work (adjoint q)))
        target))))

(defmethod %real-parts ((generator bloch-redfield-generator))
  "One: it takes Hermitian matrices to Hermitian ones."
  (list (cons nil (real-map-of (%superoperator generator 0 nil) (evolution-generator-dimension generator)))))

(defun make-secular-generator (hamiltonian couplings &key (tolerance 1d-9))
  "The generator in Lindblad form for the arguments of MAKE-BLOCH-REDFIELD-GENERATOR, when all frequencies of the system that
differ do so by far more than the rates.  For each difference W of two energies there is a jump, the part of A that takes W from the
system, at the rate S(W).  Differences within TOLERANCE of each other, times the largest one, count as the same.

When the baths are in equilibrium at one temperature, so is the steady state, if there is only one."
  (without-underflow
    (%check-real 'make-secular-generator 'tolerance tolerance :least 0)
    (multiple-value-bind (matrix energies vectors) (%energies-and-vectors 'make-secular-generator hamiltonian)
      (let* ((size (matrix-rows matrix)) (energies (coerce energies 'vector))
             (couplings (%check-couplings 'make-secular-generator couplings size))
             (differences (sort (loop for i below size
                                      append (loop for j below size
                                                   collect (list (- (aref energies j) (aref energies i)) i j)))
                                #'< :key #'first))
             (width (* tolerance (max (abs (first (first differences))) 0d0)))
             (groups '()))
        (dolist (entry differences)
          (if (and groups (<= (- (first entry) (first (first (first groups)))) width))
              (push entry (first groups))
              (push (list entry) groups)))
        (make-lindblad-generator
         hamiltonian
         (loop for (a . function) in couplings
               for own = (array-of (product (adjoint vectors) a vectors))
               append (loop for group in groups
                            for energy = (/ (reduce #'+ (mapcar #'first group)) (length group))
                            for rate = (%spectrum-at 'make-secular-generator function energy)
                            for part = (let ((part (make-array (list size size) :initial-element 0)))
                                         (loop for (nil i j) in group do (setf (aref part i j) (aref own i j)))
                                         (product vectors (matrix-of part) (adjoint vectors)))
                            unless (or (zerop rate) (zerop (largest-entry part)))
                              collect (cons rate (array-of part)))))))))
