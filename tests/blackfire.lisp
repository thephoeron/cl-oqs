;;;; tests/blackfire.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; What this library makes, used in OPEN-BLACKFIRE and HYPERLATTICES as it is.

(defpackage #:cl-oqs/blackfire-tests
  (:use #:cl #:cl-falsify)
  (:shadowing-import-from #:cl-oqs #:generator)
  (:import-from #:cl-oqs/tests
                #:plain-product #:plain-adjoint #:plain-identity #:plain-kronecker #:plain-sum
                #:drawn-channel #:drawn-hermitian #:drawn-array #:mapped #:same-p #:exact-number-p #:*seeds*)
  (:export #:all))
(setf (documentation (find-package '#:cl-oqs/blackfire-tests) t)
      "Tests of what CL-OQS hands to OPEN-BLACKFIRE and HYPERLATTICES.")

(in-package #:cl-oqs/blackfire-tests)

(defsuite all :documentation "Exact channels and steady states in OPEN-BLACKFIRE and HYPERLATTICES.")

(defun final-state (qubits &rest circuit)
  "The density matrix that OPEN-BLACKFIRE has after CIRCUIT on a new register of QUBITS."
  (hyperlattices:density-matrix
   (blackfire/register:register-hyperlattice
    (blackfire/register:run-circuit (blackfire/register:make-register qubits) circuit))))

(defun ground-state (size)
  "The first basis state of SIZE as a density matrix."
  (cl-oqs:density-operator (cl-oqs:basis-vector (cl-oqs:make-levels size) 0)))

(deftest channels-run-in-open-blackfire
    (:suite all :trials 10 :claim "An exact channel of a drawn evolution is an operation of OPEN-BLACKFIRE as it is, and gives the same rational state there")
  (with-factors ((seed (integers 0 *seeds*)) (bits (one-of '(8 30))))
    (let* ((prng (make-prng seed))
           (kraus (cl-oqs:exact-channel (drawn-channel prng 2) :bits bits))
           (operation (blackfire/register:make-quantum-operation kraus))
           (gate #2A((3/5 4/5) (-4/5 3/5)))
           (expected (mapped kraus (plain-product gate (ground-state 2) (plain-adjoint gate)))))
      (expect (same-p expected (final-state 1 (list (blackfire/register:make-gate gate) 0) (list operation 0))))
      (expect (exact-number-p (aref expected 0 1))))))

(deftest channels-on-two-qubits
    (:suite all :trials 4 :claim "Factors of a product space are qubits of a register in the same order, so a channel of two atoms gives the same state there")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed))
           (space (cl-oqs:make-product-space (cl-oqs:qubit) (cl-oqs:qubit)))
           (kraus (cl-oqs:exact-channel
                   (cl-oqs:evolution-channel
                    (cl-oqs:make-lindblad-generator
                     (drawn-hermitian prng 4)
                     (list (cons 1/2 (cl-oqs:operator-on space 1 (cl-oqs:lowering-operator (cl-oqs:qubit))))))
                    0 1/2)
                   :bits 12))
           (flip #2A((0 1) (1 0)))
           (both (plain-kronecker (plain-identity 2) flip)))
      (expect (same-p (mapped kraus (plain-product both (ground-state 4) both))
                      (final-state 2 (list (blackfire/register:make-gate flip) 1)
                                   (list (blackfire/register:make-quantum-operation kraus) 0 1)))))))

(deftest lost-weight-is-a-run-that-does-not-count
    (:suite all :claim "What leaks out under :LOST is the part of the runs that OPEN-BLACKFIRE counts as failed")
  (let* ((channel (cl-oqs/tests::leaky-transmon))
         (operation (blackfire/register:make-quantum-operation
                     (cl-oqs:exact-channel channel :levels '(0 1) :leakage :lost)))
         (register (blackfire/register:run-circuit (blackfire/register:make-register 1) (list '(:x 0) (list operation 0)))))
    (expect-equal 24/25 (blackfire/register:register-success-probability register))))

(deftest steady-states-in-hyperlattices
    (:suite all :trials 10 :claim "An exact steady state is a state on projections in HYPERLATTICES, with the same probabilities")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed))
           (state (cl-oqs:steady-state (cl-oqs:make-lindblad-generator
                                        (drawn-hermitian prng 3)
                                        (list (cons 1/2 (drawn-array prng 3 3)) (cons 1/3 #2A((0 1 0) (0 0 2) (0 0 0)))))))
           (projections (hyperlattices:make-projection-hyperlattice 3))
           (known (hyperlattices:make-projection-quantum-hyperlattice projections state)))
      (expect (same-p state (hyperlattices:density-matrix known)))
      (dotimes (level 3)
        (expect-equal (aref state level level)
                      (hyperlattices:probability
                       known (hyperlattices:projection-onto projections
                                                            (list (loop for i below 3 collect (if (= i level) 1 0))))))))))
