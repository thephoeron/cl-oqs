;;;; tests/conditions.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

(defparameter *condition-examples*
  '((argument-error (:name size :value -1 :expected "a count")
     (argument-error-name argument-error-value argument-error-expected)
     "the argument SIZE should be a count, but it is -1.")
    (dimension-mismatch (:expected (2 2) :actual (3 3))
     (dimension-mismatch-expected dimension-mismatch-actual)
     "expected dimensions (2 2), but got (3 3).")
    (not-hermitian (:deviation 1/2 :tolerance 0)
     (not-hermitian-deviation not-hermitian-tolerance)
     "the matrix isn't Hermitian: it differs from its adjoint by 1/2, and at most 0 is accepted.")
    (negative-rate (:rate -1/2 :time 3) (negative-rate-rate negative-rate-time)
     "the rate of a jump is -1/2 at the time 3, and can't be negative.")
    (not-traceless (:index 1 :trace 1/2) (not-traceless-index not-traceless-trace)
     "the operator with the number 1 has the trace 1/2, and it has to be 0.")
    (not-positive (:weight -1) (not-positive-weight)
     "the matrix has a negative eigenvalue: a part of it has the weight -1.")
    (unsupported-generator (:generator nil :reason "it has no jumps")
     (unsupported-generator-generator unsupported-generator-reason)
     "NIL can't be used here: it has no jumps.")
    (step-limit-reached (:time 1 :steps 5) (step-limit-reached-time step-limit-reached-steps)
     "5 steps led no further than the time 1.  The problem may be too stiff for the method, or the tolerance too small.")
    (several-steady-states (:count 2 :smallest-kept nil :largest-dropped nil)
     (several-steady-states-count several-steady-states-smallest-kept several-steady-states-largest-dropped)
     "2 independent states are steady, so there is no single one.")
    (no-steady-state (:smallest-kept nil) (no-steady-state-smallest-kept)
     "no steady state was found.")
    (leaked-weight (:weight 1/50 :tolerance 1/100) (leaked-weight-weight leaked-weight-tolerance)
     "a state leaves the levels with a probability of up to 1/50, and at most 1/100 is accepted without saying what becomes of it.  Give :LEAKAGE :LOST when such a run is noticed and doesn't count, or the level that it is taken for.")
    (no-such-source (:value 2/3 :reason "g2 has to be small") (no-such-source-value no-such-source-reason)
     "g2 has to be small, and this is 2/3.")
    (not-converged (:residual 1/2 :tolerance 1/4 :steps 7) (not-converged-residual not-converged-tolerance not-converged-steps)
     "7 steps led to a residual of 1/2 and not to the 1/4 that was asked for.")
    (no-fused-multiply-add () ()
     "*FUSED-MULTIPLY-ADD* is true, but there is no such instruction here.  The plain loops do the work.")
    (no-threads (:requested 4) (no-threads-requested)
     "one thread does the work of the 4 that were asked for, since lparallel doesn't load on this Lisp."))
  "For each condition that can be signalled: its type, the arguments that make one, the readers
that give their values back in order, and its report.")

(defun report-of (type arguments)
  "The report of a condition of TYPE made with ARGUMENTS, on one line."
  (let ((*print-pretty* nil) (*package* (find-package '#:cl-oqs/tests)))
    (princ-to-string (apply #'make-condition type arguments))))

(deftest conditions-carry-what-they-are-given
    (:suite conditions :claim "Each reader gives back what its condition was made with, and OQS-CONDITION-OPERATOR the operator or NIL")
  (loop for (type arguments readers) in *condition-examples*
        for condition = (apply #'make-condition type :operator 'expectation arguments)
        do (expect-equal (loop for (nil value) on arguments by #'cddr collect value)
                         (loop for reader in readers collect (funcall reader condition)))
           (expect-equal 'expectation (oqs-condition-operator condition))
           (expect-equal nil (oqs-condition-operator (apply #'make-condition type arguments)))))

(deftest conditions-report-in-words
    (:suite conditions :claim "Each report says what was wrong, after the operator when it is known")
  (loop for (type arguments nil report) in *condition-examples*
        do (expect-equal report (report-of type arguments))
           (expect-equal (format nil "EXPECTATION: ~A" report)
                         (report-of type (list* :operator 'expectation arguments)))))

(deftest every-condition-is-covered
    (:suite conditions :claim "Each condition type is an OQS-CONDITION, and the examples above have every error of the package")
  (let ((types '()))
    (do-external-symbols (symbol '#:cl-oqs/conditions)
      (when (and (find-class symbol nil) (not (member symbol '(oqs-condition oqs-error oqs-warning))))
        (push symbol types)))
    (expect-equal '() (set-exclusive-or types (mapcar #'first *condition-examples*)))
    (expect (every (lambda (type) (subtypep type 'oqs-condition)) types) "one root")
    (expect (subtypep 'oqs-error 'error))
    (expect (subtypep 'no-fused-multiply-add 'warning))
    (expect (subtypep 'no-threads 'warning))
    (expect-equal '() (set-difference (remove-if (lambda (type) (subtypep type 'warning)) types)
                                      (remove-if-not (lambda (type) (subtypep type 'oqs-error)) types)))))

(deftest the-main-package-has-every-condition
    (:suite conditions :claim "CL-OQS exports each symbol that CL-OQS/CONDITIONS exports")
  (do-external-symbols (symbol '#:cl-oqs/conditions)
    (multiple-value-bind (found status) (find-symbol (symbol-name symbol) '#:cl-oqs)
      (expect (and (eq found symbol) (eq status :external)) (symbol-name symbol)))))

(deftest rates-in-reports
    (:suite conditions :claim "The reports about steady states give the rates when there are any")
  ;; 2^-50 has so many digits that every Lisp begins it alike, while 1d-15 is 1.d-15 for some
  (let ((report (report-of 'several-steady-states (list :count 2 :smallest-kept 1d0 :largest-dropped (scale-float 1d0 -50)))))
    (expect (search "the smallest that wasn't is 1.0" report))
    (expect (search "the largest rate taken for 0 is 8.88" report)))
  (expect (search "smallest rate, 1.0" (report-of 'no-steady-state '(:smallest-kept 1d0)))))
