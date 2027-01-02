;;;; parallel-tests/threads.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Tests on real threads, for the Lisps that load lparallel.  That the order of the tasks can't matter is tested in tests/tasks.lisp,
;;;; where a seed gives the order again; here the order is the scheduler's, and the claims are the same bits, whatever it is.

(in-package #:cl-oqs/parallel-tests)

(defmacro with-small-loops (&body body)
  "Run BODY with every loop worth handing out, however small."
  `(let ((cl-oqs/tasks:*least-work* 0)) ,@body))

(deftest threads-give-the-same-bits
    (:suite threads :trials 3 :claim "Trajectories, spectra, channels and searches have the same bits with 2, 4 and 7 workers as with one thread")
  (with-factors ((seed (integers 0 (1- (expt 2 31)))))
    (let* ((jobs (long-loops seed)) (expected (loop for (nil . job) in jobs collect (funcall job))))
      (dolist (count '(1 2 4 7))
        (with-workers (count)
          (with-small-loops
            (loop for (name . job) in jobs
                  for result in expected
                  do (expect (equalp result (funcall job)) (format nil "~A with ~D workers" name count)))))))))

(deftest threads-use-the-same-loops
    (:suite threads :claim "Worker threads use the loops that *FUSED-MULTIPLY-ADD* chose for the caller, so results have the bits of one thread with it too")
  (handler-bind ((no-fused-multiply-add #'muffle-warning))
    (let* ((*fused-multiply-add* t) (job (rest (first (long-loops 1)))) (expected (funcall job)))
      (with-workers (3)
        (with-small-loops
          (expect (equalp expected (funcall job)))
          (let* ((own (cl-oqs/matrices::make-loops :name :own)) (cl-oqs/matrices::*loops* own))
            (expect-equal '(t t t t) (cl-oqs/tasks:mapcar-tasks (lambda (i) (declare (ignore i)) (eq own cl-oqs/matrices::*loops*)) '(0 1 2 3) 1))))))))

(deftest threads-run-at-the-same-time
    (:suite threads :claim "Two tasks can wait for each other: each says that it has begun and then waits until the other has, which one thread could never finish")
  (let ((begun (list (bordeaux-threads:make-semaphore) (bordeaux-threads:make-semaphore))))
    (expect-equal '(t t)
                  (with-workers (2)
                    (with-small-loops
                      (cl-oqs/tasks:mapcar-tasks
                       (lambda (i)
                         (bordeaux-threads:signal-semaphore (nth i begun))
                         ;; the limit only stops a broken runner from hanging
                         (and (bordeaux-threads:wait-on-semaphore (nth (- 1 i) begun) :timeout 60) t))
                       '(0 1) 1))))))

(deftest threads-signal-the-first-error
    (:suite threads :trials 40 :claim "When several tasks signal errors, the caller gets the one that its own thread would have met first, in its own thread, and the workers can be used again")
  (with-factors ((count (integers 2 200)) (one (integers 0 199)) (other (integers 0 199)))
    (let ((bad (list (mod one count) (mod other count))) (here (bordeaux-threads:current-thread)) (seen nil))
      (with-workers (3)
        (with-small-loops
          (expect-equal (reduce #'min bad)
                        (handler-case
                            (handler-bind ((not-converged (lambda (c) (declare (ignore c)) (setf seen (bordeaux-threads:current-thread)))))
                              (cl-oqs/tasks:map-tasks
                               (lambda (i) (if (member i bad) (error 'not-converged :steps i :residual 1 :tolerance 0) i)) count 1))
                          (not-converged (c) (not-converged-steps c))))
          (expect (eq here seen) "the handler ran in the caller's thread")
          (expect (equalp (coerce (loop for i below count collect i) 'vector) (cl-oqs/tasks:map-tasks #'identity count 1))))))))

(deftest an-error-of-the-library
    (:suite threads :claim "An error of the library itself in some of the tasks comes out the same with workers as without")
  (flet ((attempt ()
           (handler-case (emission-spectrum (make-lindblad-generator (pauli-operator :z) '()) *lower* '(0 1/2 1 2))
             (oqs-error (condition) (princ-to-string condition)))))
    (let ((expected (attempt)))
      (expect (stringp expected))
      (expect-equal expected (with-workers (4) (with-small-loops (attempt)))))))

(deftest no-runner-within-a-task
    (:suite threads :claim "A task does its own loops itself")
  (with-workers (2)
    (with-small-loops
      (expect-equal '(1 1 1) (cl-oqs/tasks:mapcar-tasks (lambda (i) (declare (ignore i)) (worker-count)) '(1 2 3) 1)))))

(defun our-threads ()
  "The number of living threads that WITH-WORKERS started."
  (count-if (lambda (thread)
              (and (bordeaux-threads:thread-alive-p thread) (equal "cl-oqs" (bordeaux-threads:thread-name thread))))
            (bordeaux-threads:all-threads)))

(deftest threads-of-both-apis-are-waited-for
    (:suite threads :claim "A worker is waited for until it has ended, whether the first or the second of bordeaux-threads' APIs made it, also when it signals a condition that nothing handles")
  (dolist (make (list #'bordeaux-threads:make-thread #'bordeaux-threads-2:make-thread))
    (dolist (work (list (constantly nil) (lambda () (signal "a condition nothing handles"))))
      (let* ((begun (bordeaux-threads:make-semaphore)) (go-on (bordeaux-threads:make-semaphore))
             (threads (loop repeat 3
                            collect (funcall make (lambda ()
                                                    (bordeaux-threads:signal-semaphore begun)
                                                    ;; the limit only stops a broken test from hanging
                                                    (bordeaux-threads:wait-on-semaphore go-on :timeout 60)
                                                    (funcall work))))))
        (loop repeat 3 do (bordeaux-threads:wait-on-semaphore begun :timeout 60))
        (expect (notany #'cl-oqs/parallel::ended-p threads) "the threads have begun and wait")
        (bordeaux-threads:signal-semaphore go-on :count 3)
        (expect-equal '(nil nil nil) (mapcar #'cl-oqs/parallel::wait-for-thread threads))
        (expect (every #'cl-oqs/parallel::ended-p threads) "they have ended")))))

(deftest threads-end-with-the-body
    (:suite threads :claim "The threads exist only while the body runs, also when it is left early or by an error, inner workers are others than those around, and lparallel's own kernel is left as it was")
  (let ((kernel lparallel:*kernel*))
    (expect-equal 0 (our-threads))
    (expect-equal '(3 5 3) (with-workers (3) (list (our-threads) (with-workers (2) (our-threads)) (our-threads))))
    (expect-equal 0 (our-threads))
    (expect-equal :left (block early (with-workers (2) (return-from early :left))))
    (expect-equal :error (handler-case (with-workers (2) (error "an error of the body")) (error () :error)))
    (expect-equal 0 (our-threads))
    (expect (eq kernel (with-workers (2) lparallel:*kernel*)) "the caller's kernel stays bound")
    (expect (eq kernel lparallel:*kernel*))))
