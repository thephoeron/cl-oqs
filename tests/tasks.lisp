;;;; tests/tasks.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; That the steps of the library's long loops may be done in any order.  cl-oqs/parallel-tests has the same loops on threads.

(in-package #:cl-oqs/tests)

(defclass shuffled-runner ()
  ((workers :initarg :workers :initform 2 :reader cl-oqs/tasks:runner-workers :documentation "How many it says there are.")
   (prng :initarg :prng :initform (make-prng 1) :reader runner-prng :documentation "Where the order comes from.")
   (loops :initform 0 :accessor runner-loops :documentation "How many loops it was given."))
  (:documentation "A runner that does the tasks one after another in a drawn order."))

(defmethod cl-oqs/tasks:run-tasks ((runner shuffled-runner) function count)
  "Each task once, in an order from the runner's numbers."
  (incf (runner-loops runner))
  (let ((values (make-array count)) (order (loop for i below count collect i)))
    (loop while order
          do (let ((next (nth (prng-below (runner-prng runner) (length order)) order)))
               (setf order (remove next order)
                     (svref values next) (let ((cl-oqs/tasks:*runner* nil)) (funcall function next)))))
    values))

(defun long-loops (seed)
  "Calls of the library that hand out loops: conses of a name and a function without arguments, with values that EQUALP compares."
  (let* ((prng (make-prng seed)) (atom (driven-atom 3)) (pulsed (pulsed-atom)) (n (number-operator (qubit)))
         (three (make-lindblad-generator (cons #'sin (drawn-hermitian prng 5)) (list (cons 1 (lowering-operator (make-levels 5)))))))
    (list (cons "trajectories" (lambda () (multiple-value-list (trajectory-means pulsed #(1 0) '(1/2 2) (list n) :runs 70 :seed seed))))
          (cons "a spectrum" (lambda () (multiple-value-list (emission-spectrum atom *lower* '(-1 0 1/2 1.5d0)))))
          (cons "a channel" (lambda () (evolution-matrix three 0 1/2 :steps 2)))
          (cons "a state" (lambda () (evolve three (basis-vector (make-levels 5) 0) '(1/3 1/2) :method :exponential :steps 2)))
          (cons "slices" (lambda ()
                           (multiple-value-bind (pulse cost) (optimise-slices (transmon-problem :bounds '(-2 . 2)) (half-turn-pulse 10 6) :iterations 3)
                             (list cost (pulse-amplitudes pulse))))))))

(deftest any-order-of-the-tasks
    (:suite tasks :trials 4 :claim "Trajectories, spectra, channels and searches have the same bits in whatever order their steps are done")
  (with-factors ((seed (integers 0 *seeds*)))
    (loop for (name . job) in (long-loops seed)
          for runner = (make-instance 'shuffled-runner :prng (make-prng seed))
          do (let ((expected (funcall job)))
               (expect (equalp expected (let ((cl-oqs/tasks:*runner* runner) (cl-oqs/tasks:*least-work* 0)) (funcall job))) (format nil "~A" name))
               (expect (plusp (runner-loops runner)) (format nil "~A hands out a loop" name))))))

(deftest tasks-that-are-too-small
    (:suite tasks :claim "A loop goes to the runner only when there is one, it has two steps or more, and they are worth it")
  (flet ((loops (count work)
           (let ((runner (make-instance 'shuffled-runner)))
             (let ((cl-oqs/tasks:*runner* runner) (cl-oqs/tasks:*least-work* 100))
               (expect (equalp (coerce (loop for i below count collect (* i i)) 'vector) (cl-oqs/tasks:map-tasks (lambda (i) (* i i)) count work))))
             (runner-loops runner))))
    (expect-equal '(1 0 0 0) (list (loops 10 10) (loops 10 9) (loops 1 1000) (loops 0 1000)))
    (expect-equal 1 (cl-oqs/tasks:runner-workers nil))
    (expect-equal '(2 3 4) (cl-oqs/tasks:mapcar-tasks #'1+ '(1 2 3) 1000))))
