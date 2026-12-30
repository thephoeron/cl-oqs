;;;; benchmarks/measure.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Measures one version of CL-OQS for benchmarks/figures/measurements.sexp, and prints a line for each time.  From the
;;;; root of the repository, on any Lisp with Quicklisp installed:
;;;;   sbcl --non-interactive --no-userinit --load benchmarks/measure.lisp
;;;; In the environment,
;;;;   TREE     is the folder of the version to measure, with its cl-oqs.asd: this repository when it isn't given;
;;;;   MEASURE  is problems, which it is when it isn't given, threads or pulses;
;;;;   NAMES    has the names of the problems to time, with spaces between them: all when it isn't given;
;;;;   SIZES    has the sizes to time them at: those of each problem when it isn't given;
;;;;   MEANS    says how many means to take the least of, 10 when it isn't given, and NO_ERRORS leaves the errors out;
;;;;   OWN      when it isn't empty, takes the problems as TREE has them, and not as they are in this repository.  Versions
;;;;            before 0.8.0 need that, since some names changed then.
;;;; To compare versions, run them one after the other for each problem, over and over, and keep the least of the times.  Other
;;;; work on the same machine can make a call take twice as long, so a few rounds aren't enough.

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))

(defpackage #:cl-oqs/measure
  (:documentation "The tool that measures the times of one version of CL-OQS.")
  (:use #:cl))
(in-package #:cl-oqs/measure)

(defparameter *tree* (uiop:ensure-directory-pathname (if (uiop:getenvp "TREE") (uiop:getenv "TREE") (uiop:getcwd)))
  "The folder of the version that is measured.")

(defparameter *measure* (if (uiop:getenvp "MEASURE") (uiop:getenv "MEASURE") "problems")
  "What to measure: problems, threads or pulses.")

(push *tree* asdf:*central-registry*)
(let ((*standard-output* (make-broadcast-stream)))
  (funcall (intern "QUICKLOAD" "QL") (if (string= *measure* "threads") '("cl-oqs/benchmark" "cl-oqs/parallel") "cl-oqs/benchmark"))
  (unless (uiop:getenvp "OWN")
    ;; Some Lisps don't compile onto a file that is there and empty.
    (let ((file (uiop:tmpize-pathname (merge-pathnames "cl-oqs-problems.fasl" (uiop:temporary-directory)))))
      (uiop:delete-file-if-exists file)
      (load (compile-file (merge-pathnames "benchmarks/problems.lisp" (uiop:getcwd)) :output-file file))
      (uiop:delete-file-if-exists file))))
(assert (equal (truename *tree*) (truename (asdf:system-source-directory "cl-oqs"))) () "Another copy of CL-OQS was loaded.")
(use-package '#:cl-oqs)

(defparameter *version* (asdf:component-version (asdf:find-system "cl-oqs"))
  "The version that is measured.")

(defun words-of (variable)
  "The words in VARIABLE of the environment, a list of strings, or NIL when it is empty."
  (when (uiop:getenvp variable) (uiop:split-string (uiop:getenv variable))))

(defun seconds-now ()
  "The time on a clock, in seconds.  GET-INTERNAL-REAL-TIME can move on in steps of 4 milliseconds on SBCL, so there it is another clock."
  #+sbcl (multiple-value-bind (seconds microseconds) (sb-ext:get-time-of-day) (+ seconds (/ microseconds 1d6)))
  #-sbcl (/ (get-internal-real-time) (float internal-time-units-per-second 1d0)))

(defparameter *means* (if (uiop:getenvp "MEANS") (parse-integer (uiop:getenv "MEANS")) 10)
  "How many means SECONDS-OF takes.")

(defun seconds-of (function &optional (means *means*))
  "The time in seconds that a call of FUNCTION takes: the least of MEANS means, each over as many calls as fill 0.2 seconds, after a call
that isn't counted.  There are fewer means of a call that takes long, but at least two."
  (funcall function)
  (loop with begin = (seconds-now)
        for number from 1 to means
        until (and (> number 2) (> (- (seconds-now) begin) (* 0.4d0 means)))
        minimize (loop with start = (seconds-now)
                       for count from 1
                       do (funcall function)
                          (let ((time (- (seconds-now) start)))
                            (when (>= time 0.2d0) (return (/ time count)))))))

;;; ------------------------------------------------------------------
;;; The problems

(defun measure-problems ()
  "Print the time of each problem at the relative tolerance 1e-6, and its error as RUN-BENCHMARK has it: against a run at 1e-11, or the
largest standard error of trajectories, or 0 for a steady state that was found directly."
  (dolist (name (or (words-of "NAMES") (mapcar #'cl-oqs/benchmark:problem-name cl-oqs/benchmark:*problems*)))
    (dolist (size (or (mapcar #'parse-integer (words-of "SIZES"))
                      (cl-oqs/benchmark:problem-sizes (cl-oqs/benchmark:find-problem name))))
      (flet ((solve (tolerance) (cl-oqs/benchmark:solve name size tolerance)))
        (let ((values (solve 1d-6)))
          (format t "~&| ~A | ~A | ~D | ~,7F | ~:[-~;~:*~,1E~] |~%" *version* name size (seconds-of (lambda () (solve 1d-6)))
                  (cond ((search "trajectories" name) (reduce #'max (cl-oqs/benchmark:standard-errors values)))
                        ((search "steady" name) 0)
                        ((uiop:getenvp "NO_ERRORS") nil)
                        (t (cl-oqs/benchmark:error-of values (solve 1d-11)))))
          (finish-output))))))

;;; ------------------------------------------------------------------
;;; Threads

(defun long-pulse ()
  "The problem of a gate on a transmon with 5 levels that decays, and a pulse for it with 100 slices."
  (let* ((space (make-oscillator 5)) (a (lowering-operator space)) (up (operator-adjoint a))
         (amplitudes (make-array '(100 2))))
    (dotimes (k 100)
      (setf (aref amplitudes k 0) (* 0.4d0 (sin (/ (* pi (+ k 1/2)) 100)))
            (aref amplitudes k 1) (* 0.1d0 (sin (/ (* pi (+ k 1/2)) 50)))))
    (values (make-control-problem (operator-combination (list (* -0.3d0 pi)) (list (operator-product up up a a)))
                                  (list (operator-combination '(1/2 1/2) (list a up))
                                        (operator-combination '(#C(0 1/2) #C(0 -1/2)) (list a up)))
                                  (make-gate-goal (pauli-operator :x) :levels '(0 1)) :jumps (list (cons 1/1000 a)))
            (make-sliced-pulse 10 amplitudes))))

(defun loops ()
  "The loops that threads share, each a list of its name and a function that runs it once."
  (list
   (list "trajectories"
         (multiple-value-bind (generator state n) (cl-oqs/benchmark::driven-oscillator 20)
           (lambda () (trajectory-means generator state '(1/4) (list n) :runs 4096))))
   (list "spectrum-8"
         (let ((generator (cl-oqs/benchmark::floating-jaynes-cummings 8))
               (a (operator-on (make-product-space (make-oscillator 8) (qubit)) 0 (lowering-operator (make-oscillator 8)))))
           (lambda () (emission-spectrum generator a (loop for k below 16 collect (- (/ k 2) 4))))))
   (list "spectrum-25"
         (let ((generator (cl-oqs/benchmark::floating-jaynes-cummings 25))
               (a (operator-on (make-product-space (make-oscillator 25) (qubit)) 0 (lowering-operator (make-oscillator 25)))))
           (lambda () (emission-spectrum generator a (loop for k below 16 collect (- (/ k 2) 4))))))
   (list "slices"
         (multiple-value-bind (problem pulse) (long-pulse)
           (lambda () (optimise-slices problem pulse :iterations 10 :target 0 :check-tolerance 1d-6))))
   (list "full-channel"
         (let ((generator (cl-oqs/benchmark::particle 16)))
           (lambda () (evolution-channel generator 0 1/10))))
   (list "sparse-channel"
         (let ((generator (cl-oqs/benchmark::driven-oscillator 20)))
           (lambda () (evolution-channel generator 0 1/10))))))

(defun measure-threads ()
  "Time each of LOOPS on one thread, and then with 2 and 4 of them, in four rounds, and print the least times."
  (loop with names = (words-of "NAMES")
        for (name function) in (loops)
        when (or (null names) (member name names :test #'string=))
          do (let ((least (make-hash-table)))
               (loop repeat 4
                     do (dolist (workers '(1 2 4))
                          (let ((time (if (= workers 1)
                                          (seconds-of function)
                                          (uiop:symbol-call '#:cl-oqs/parallel '#:call-with-workers workers
                                                            (lambda () (seconds-of function))))))
                            (setf (gethash workers least) (min time (gethash workers least time))))))
               (format t "~&| ~A | ~A |~{ ~,5F |~}~%" *version* name (loop for workers in '(1 2 4) collect (gethash workers least)))
               (finish-output))))

;;; ------------------------------------------------------------------
;;; The search for a pulse

(defun hadamard-problem ()
  "The problem of a Hadamard gate, up to a phase, by a pulse in H = Z/2 + u X/2."
  (let ((root (sqrt 0.5d0)))
    (make-control-problem (operator-combination '(1/2) (list (pauli-operator :z)))
                          (list (operator-combination '(1/2) (list (pauli-operator :x))))
                          (make-gate-goal (make-array '(2 2) :initial-contents (list (list root root) (list root (- root))))))))

(defun random-slices (count seed)
  "A pulse of the duration 5 with COUNT slices, whose amplitudes are drawn evenly between -1 and 1 from SEED."
  (let ((source (cl-isaac:make-isaac-ctx)) (amplitudes (make-array (list count 1))))
    (setf (aref (cl-isaac:isaac-ctx-randrsl source) 0) seed)
    (cl-isaac:scramble source)
    (dotimes (k count (make-sliced-pulse 5 amplitudes))
      (setf (aref amplitudes k 0) (- (* (cl-isaac:rand32 source) (expt 2d0 -31)) 1)))))

(defun measure-pulses ()
  "Time the searches for the pulse of HADAMARD-PROBLEM, from five starts in slices and from ten with functions, and print the time, the cost and the steps or costs taken."
  (let ((problem (hadamard-problem)))
    (flet ((report (name seed count search)
             (multiple-value-bind (pulse cost facts) (funcall search)
               (declare (ignore pulse))
               (format t "~&| ~A | ~A | ~D | ~,5F | ~,3E | ~D | ~A |~%" *version* name seed (seconds-of search) cost (getf facts count) (getf facts :ended-by))
               (finish-output))))
      (dolist (slices '(10 50))
        (loop for seed from 1 to 5
              for pulse = (random-slices slices seed)
              do (report (format nil "slices-~D" slices) seed :iterations (let ((pulse pulse)) (lambda () (optimise-slices problem pulse))))))
      (loop for seed from 0 to 9
            do (report "functions" seed :evaluations (let ((seed seed)) (lambda () (optimise-functions problem 5 2 :seed seed :target 1d-8))))))))

(format t "~&;; ~A ~A on ~A ~A~%" "CL-OQS" *version* (lisp-implementation-type) (lisp-implementation-version))
(cond ((string= *measure* "problems") (measure-problems))
      ((string= *measure* "threads") (measure-threads))
      ((string= *measure* "pulses") (measure-pulses))
      (t (format t "~&MEASURE is problems, threads or pulses, and not ~A.~%" *measure*) (uiop:quit 1)))
(uiop:quit 0)
