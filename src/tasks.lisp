;;;; src/tasks.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Numbered tasks: how the library's long loops say what may be computed in any order.  Internal to the library.  The design is
;;;; that of cl-photonic's file of the same name, by the same authors, less its sums over trees.
;;;;
;;;; A loop hands MAP-TASKS a function of a task's number, and gets the results back in order.  *RUNNER* says who computes them: NIL,
;;;; the default, the caller's own thread, one after another; otherwise an object with methods on RUNNER-WORKERS and RUN-TASKS.  The
;;;; system cl-oqs/parallel has one that uses threads, and the tests one that does the tasks in a drawn order.  This file starts no thread.
;;;;
;;;; Four loops use it: groups of trajectories, the frequencies of a spectrum, the slices of a pulse, and the rows of a large dense
;;;; product, which make the columns of a channel.  They nest.  The outermost one that is worth it gets the runner, and *RUNNER* is NIL within its
;;;; tasks.  No task reads what another writes, and sums over tasks are added in the order of their numbers, by the caller.  So nothing in
;;;; a result depends on who computes the tasks, or when.
;;;;
;;;; Work is counted in steps, each about one complex multiplication and addition, 1 ns on SBCL.  An estimate may be off by a few times: it
;;;; decides only whether a loop is worth handing out.

(in-package #:cl-oqs/tasks)

(defvar *runner* nil
  "Who computes the tasks of MAP-TASKS: NIL for the caller's thread, one after another, or an object with methods on RUNNER-WORKERS
and RUN-TASKS.")

(defgeneric runner-workers (runner)
  (:documentation "The number of tasks that RUNNER can compute at the same time.")
  (:method ((runner null)) "One." 1))

(defgeneric run-tasks (runner function count)
  (:documentation "The values of FUNCTION at the integers from 0 below COUNT, a simple vector in that order, computed by RUNNER in any
order.  *RUNNER* is NIL while a task runs.  When tasks signal errors, it signals the one of the lowest number, as the
caller's thread would have on its own."))

(defvar *least-work* (ash 1 19)
  "The steps below which a loop stays in the caller's thread, where handing it out would cost more than it saves.  Tests set it to 0.")

(defvar *followed-variables* '()
  "The special variables whose values in the caller's thread hold for its tasks too.")

(defun following (function)
  "A function that calls FUNCTION with the values that the variables in *FOLLOWED-VARIABLES* have now, in whatever thread."
  (let* ((variables *followed-variables*) (values (mapcar #'symbol-value variables)))
    (lambda (&rest arguments)
      (progv variables values (apply function arguments)))))

(defun map-tasks (function count work)
  "The values of FUNCTION at the integers from 0 below COUNT, as a simple vector in that order.  Each is about WORK steps.  They are
computed by *RUNNER* when there is one and all of them are worth it, and otherwise by the caller's thread, one after another."
  (if (and *runner* (> count 1) (>= (* count work) *least-work*))
      (run-tasks *runner* (following function) count)
      (let ((values (make-array count)))
        (dotimes (i count values)
          (setf (svref values i) (funcall function i))))))

(defun mapcar-tasks (function list work)
  "The values of FUNCTION at the members of LIST, as a fresh list in their order, by MAP-TASKS."
  (let ((items (coerce list 'simple-vector)))
    (coerce (map-tasks (lambda (i) (funcall function (svref items i))) (length items) work) 'list)))
