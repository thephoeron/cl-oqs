;;;; src/conditions.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The condition hierarchy.  Every condition that CL-OQS signals is an
;;;; OQS-CONDITION, so a caller can handle all of the library's at once.  Errors
;;;; mean that the call can't go on as asked.
;;;;
;;;;   oqs-condition
;;;;     oqs-error
;;;;       argument-error
;;;;       dimension-mismatch
;;;;       not-hermitian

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
             (format stream "the argument ~A should be ~A, but it is ~S."
                     (argument-error-name condition)
                     (argument-error-expected condition)
                     (argument-error-value condition))))
  (:documentation "Signalled when an operator gets an argument that it can't accept."))

(define-condition dimension-mismatch (oqs-error)
  ((expected :initarg :expected :reader dimension-mismatch-expected
             :documentation "The dimensions that the operation needs, as a list.")
   (actual :initarg :actual :reader dimension-mismatch-actual
           :documentation "The dimensions that it was given, as a list."))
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
