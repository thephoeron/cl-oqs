;;;; src/conditions.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The condition hierarchy.  Every condition that CL-OQS signals is an
;;;; OQS-CONDITION, so a caller can handle all of the library's at once.  Errors
;;;; mean that the call can't go on as asked, and warnings that it goes on in another way.
;;;;
;;;;   oqs-condition
;;;;     oqs-error
;;;;       argument-error
;;;;       dimension-mismatch
;;;;       not-hermitian
;;;;       negative-rate
;;;;       not-traceless
;;;;       not-positive
;;;;       unsupported-generator
;;;;       step-limit-reached
;;;;       several-steady-states
;;;;       no-steady-state
;;;;       leaked-weight
;;;;       no-such-source
;;;;       not-converged
;;;;     oqs-warning
;;;;       no-fused-multiply-add
;;;;       no-threads

(in-package #:cl-oqs/conditions)

(defun %report-operator (condition stream)
  "Begin a report with the operator that signalled CONDITION, when it is known."
  (let ((operator (oqs-condition-operator condition)))
    (when operator
      (format stream "~S: " operator))))

(define-condition oqs-condition (condition)
  ((operator :initarg :operator :initform nil :reader oqs-condition-operator
             :documentation "The exported operator that signalled the condition, or NIL
when it isn't known."))
  (:documentation "The root of every condition that CL-OQS signals."))

(define-condition oqs-error (oqs-condition error)
  ()
  (:documentation "The root of the errors of CL-OQS: the call can't go on as asked."))

(define-condition argument-error (oqs-error)
  ((name :initarg :name :reader argument-error-name
         :documentation "The name of the argument that was wrong.")
   (value :initarg :value :reader argument-error-value
          :documentation "The value that was given.")
   (expected :initarg :expected :reader argument-error-expected
             :documentation "A string that says what was expected."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             ;; the value can be a large matrix
             (let ((*print-length* (or *print-length* 10)))
               (format stream "the argument ~A should be ~A, but it is ~S."
                       (argument-error-name condition)
                       (argument-error-expected condition)
                       (argument-error-value condition)))))
  (:documentation "Signalled when an operator gets an argument that it can't accept."))

(define-condition dimension-mismatch (oqs-error)
  ((expected :initarg :expected :reader dimension-mismatch-expected
             :documentation "The dimensions that the operation needs, as a list, or one number.")
   (actual :initarg :actual :reader dimension-mismatch-actual
           :documentation "The dimensions that it was given, in the same form."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "expected dimensions ~S, but got ~S."
                     (dimension-mismatch-expected condition)
                     (dimension-mismatch-actual condition))))
  (:documentation "Signalled when matrices, states or spaces don't have the
dimensions that an operation needs."))

(define-condition not-hermitian (oqs-error)
  ((deviation :initarg :deviation :reader not-hermitian-deviation
              :documentation "The largest absolute value in the difference from the adjoint.")
   (tolerance :initarg :tolerance :reader not-hermitian-tolerance
              :documentation "The largest deviation that is accepted."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "the matrix isn't Hermitian: it differs from its adjoint by ~S, ~
                             and at most ~S is accepted."
                     (not-hermitian-deviation condition)
                     (not-hermitian-tolerance condition))))
  (:documentation "Signalled when a Hamiltonian, a state or an observable has to be its
own adjoint and isn't."))

(define-condition negative-rate (oqs-error)
  ((rate :initarg :rate :reader negative-rate-rate
         :documentation "The rate, a negative real.")
   (time :initarg :time :reader negative-rate-time
         :documentation "The time at which the rate had that value, or NIL for a constant one."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "the rate of a jump is ~S~@[ at the time ~S~], and can't be negative."
                     (negative-rate-rate condition) (negative-rate-time condition))))
  (:documentation "Signalled when the rate of a jump is negative, as it is given or, for a rate
that depends on time, when a solver first meets it."))

(define-condition not-traceless (oqs-error)
  ((index :initarg :index :reader not-traceless-index
          :documentation "The place of the operator in the list, from 0 on.")
   (trace :initarg :trace :reader not-traceless-trace
          :documentation "Its trace."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "the operator with the number ~D has the trace ~S, and it has to be 0."
                     (not-traceless-index condition) (not-traceless-trace condition))))
  (:documentation "Signalled when an operator that goes with a matrix of coefficients has a trace
other than 0.  With such an operator the test on the matrix would refuse valid generators."))

(define-condition not-positive (oqs-error)
  ((weight :initarg :weight :reader not-positive-weight
           :documentation "A negative weight in the matrix's sum of weighted squares."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "the matrix has a negative eigenvalue: a part of it has the weight ~S."
                     (not-positive-weight condition))))
  (:documentation "Signalled when a Hermitian matrix has a negative eigenvalue where it can't
have one."))

(define-condition unsupported-generator (oqs-error)
  ((generator :initarg :generator :reader unsupported-generator-generator
              :documentation "The generator.")
   (reason :initarg :reason :reader unsupported-generator-reason
           :documentation "A string that says what it lacks."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "~A can't be used here: ~A."
                     (unsupported-generator-generator condition)
                     (unsupported-generator-reason condition))))
  (:documentation "Signalled when an operator is given a kind of generator that it can't
work with, such as one that isn't in Lindblad form for a trajectory."))

(define-condition step-limit-reached (oqs-error)
  ((time :initarg :time :reader step-limit-reached-time
         :documentation "The time that was reached.")
   (steps :initarg :steps :reader step-limit-reached-steps
          :documentation "The number of steps taken."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "~D steps led no further than the time ~S.  The problem may be too stiff ~
                             for the method, or the tolerance too small."
                     (step-limit-reached-steps condition) (step-limit-reached-time condition))))
  (:documentation "Signalled when a solver would need more steps than it is allowed, or steps so
short that they don't change the time."))

(define-condition several-steady-states (oqs-error)
  ((count :initarg :count :reader several-steady-states-count
          :documentation "The number of linearly independent ones.")
   (smallest-kept :initarg :smallest-kept :reader several-steady-states-smallest-kept
                  :documentation "About the smallest rate that wasn't taken for 0, or NIL.")
   (largest-dropped :initarg :largest-dropped :reader several-steady-states-largest-dropped
                    :documentation "The largest rate that was, or NIL in rationals."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "~D independent states are steady, so there is no single one~@[ (the largest rate ~
                             taken for 0 is ~S)~]~@[ (the smallest that wasn't is ~S)~]."
                     (several-steady-states-count condition)
                     (several-steady-states-largest-dropped condition)
                     (several-steady-states-smallest-kept condition))))
  (:documentation "Signalled when a generator has more than one steady state."))

(define-condition no-steady-state (oqs-error)
  ((smallest-kept :initarg :smallest-kept :reader no-steady-state-smallest-kept
                  :documentation "About the smallest rate, which wasn't taken for 0, or NIL."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "no steady state was found~@[: the smallest rate, ~S, isn't small enough to ~
                             count as 0~]."
                     (no-steady-state-smallest-kept condition))))
  (:documentation "Signalled when no state is steady to within the tolerance.  Every generator in
Lindblad form has one, so then the tolerance is too small."))

(define-condition leaked-weight (oqs-error)
  ((weight :initarg :weight :reader leaked-weight-weight
           :documentation "The largest probability with which a state is lost.")
   (tolerance :initarg :tolerance :reader leaked-weight-tolerance
              :documentation "The largest that passes without a word on what becomes of it."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "a state leaves the levels with a probability of up to ~S, and at most ~S is ~
                             accepted without saying what becomes of it.  Give :LEAKAGE :LOST when such a ~
                             run is noticed and doesn't count, or the level that it is taken for."
                     (leaked-weight-weight condition) (leaked-weight-tolerance condition))))
  (:documentation "Signalled when a channel on some of the levels of a system would lose weight to the
others, and the caller hasn't said what becomes of it."))

(define-condition no-such-source (oqs-error)
  ((value :initarg :value :reader no-such-source-value
          :documentation "The number that no such source can have.")
   (reason :initarg :reason :reader no-such-source-reason
           :documentation "A sentence that says what is wrong with it."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "~A, and this is ~S."
                     (no-such-source-reason condition) (no-such-source-value condition))))
  (:documentation "Signalled when the light of a system isn't that of a source with a main photon and at
times one extra photon in each pulse."))

(define-condition not-converged (oqs-error)
  ((residual :initarg :residual :reader not-converged-residual
             :documentation "How far from solved the problem was in the end.")
   (tolerance :initarg :tolerance :reader not-converged-tolerance
              :documentation "How close it should have been.")
   (steps :initarg :steps :reader not-converged-steps
          :documentation "The number of steps that were taken."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "~D steps led to a residual of ~S and not to the ~S that was asked for."
                     (not-converged-steps condition) (not-converged-residual condition) (not-converged-tolerance condition))))
  (:documentation "Signalled when an iteration ends before it is as close to the solution as it should be."))

(define-condition oqs-warning (oqs-condition warning)
  ()
  (:documentation "The root of the warnings of CL-OQS: the call goes on, but not quite as asked."))

(define-condition no-threads (oqs-warning)
  ((requested :initarg :requested :reader no-threads-requested
              :documentation "The number of threads that was asked for."))
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "one thread does the work of the ~D that were asked for, since lparallel doesn't load on this Lisp."
                     (no-threads-requested condition))))
  (:documentation "Signalled as a warning when a call asks for threads that this Lisp can't have.  The results are the same."))

(define-condition no-fused-multiply-add (oqs-warning)
  ()
  (:report (lambda (condition stream)
             (%report-operator condition stream)
             (format stream "*FUSED-MULTIPLY-ADD* is true, but there is no such instruction here.  The plain loops do the work.")))
  (:documentation "Signalled as a warning when *FUSED-MULTIPLY-ADD* is true where the library can't use such an instruction: on any Lisp
but SBCL, and on a processor that has none.  The results are those without it."))
