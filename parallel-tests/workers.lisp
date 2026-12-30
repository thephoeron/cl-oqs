;;;; parallel-tests/workers.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Tests of WITH-WORKERS that hold on every Lisp, with threads or without.  No test here or in threads.lisp passes or fails by how
;;;; long something takes.

(in-package #:cl-oqs/parallel-tests)

(defsuite all :documentation "Every test of cl-oqs/parallel.")
(defsuite workers :parent all :documentation "WITH-WORKERS on every Lisp: its arguments, its values, one worker, and a Lisp without threads.")
(defsuite threads :parent all :documentation "The library's loops on real threads: the same bits as one thread, errors, and threads that run at the same time and end.")

(defmacro without-threads (&body body)
  "Run BODY as on a Lisp that can't load lparallel."
  `(let ((cl-oqs/parallel::*make-runner* nil)) ,@body))

(deftest workers-and-values
    (:suite workers :claim "WITH-WORKERS returns its body's values, binds the number of workers for the body alone, and with one worker leaves out any around it")
  (expect-equal 1 (worker-count))
  (without-threads
    (expect-equal '(1 2 3) (multiple-value-list (with-workers (1) (values 1 2 3))))
    (expect-equal 1 (with-workers (1) (worker-count))))
  (expect-equal '(:body 1) (multiple-value-list (call-with-workers 1 (lambda () (values :body (worker-count))))))
  (let ((cl-oqs/parallel::*make-runner* (lambda (count function) (funcall function (make-instance 'shuffled-runner :workers count)))))
    (expect-equal '(5 1 3 5)
                  (with-workers (5)
                    (list (worker-count) (with-workers (1) (worker-count)) (with-workers (3) (worker-count)) (worker-count)))))
  (expect-equal 1 (worker-count)))

(deftest numbers-of-workers
    (:suite workers :claim "A number of workers that isn't an integer from 1 to 1024 is refused before the body runs")
  (dolist (count (list 0 -1 1025 2.0 3/2 nil "4" 'four))
    (let ((ran nil))
      (expect-equal '(with-workers "COUNT")
                    (handler-case (with-workers (count) (setf ran t))
                      (argument-error (c) (list (oqs-condition-operator c) (symbol-name (argument-error-name c))))))
      (expect (not ran)))))

(deftest a-lisp-without-threads
    (:suite workers :claim "Where lparallel doesn't load, WITH-WORKERS warns once, for two workers or more, and runs its body on one thread with the same results")
  (let ((warnings '()) (job (cdr (first (long-loops 1)))))
    (without-threads
      (handler-bind ((no-threads (lambda (warning)
                                   (push (list (oqs-condition-operator warning) (no-threads-requested warning)) warnings)
                                   (muffle-warning warning))))
        (expect (equalp (list 1 (funcall job)) (with-workers (4) (list (worker-count) (funcall job)))))
        (with-workers (1) t)))
    (expect-equal '((with-workers 4)) warnings)))

(deftest every-export-of-the-package
    (:suite workers :claim "The package exports WITH-WORKERS, CALL-WITH-WORKERS and WORKER-COUNT, each with a docstring")
  (let ((package (find-package '#:cl-oqs/parallel)))
    (expect-equal '("CALL-WITH-WORKERS" "WITH-WORKERS" "WORKER-COUNT")
                  (sort (loop for symbol being the external-symbols of package collect (symbol-name symbol)) #'string<))
    (expect (stringp (documentation package t)))
    (dolist (symbol '(with-workers call-with-workers worker-count))
      (expect (stringp (documentation symbol 'function)) (symbol-name symbol)))))
