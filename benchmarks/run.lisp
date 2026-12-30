;;;; benchmarks/run.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Times the problems and prints a table.

(in-package #:cl-oqs/benchmark)

(defun seconds-of (function &key (least 0.2d0) (rounds 3))
  "The time in seconds that a call of FUNCTION takes: the least of ROUNDS means, each over as many calls as
fill LEAST seconds, since the clock of a Lisp can be coarse."
  (loop with units = (float internal-time-units-per-second 1d0)
        repeat rounds
        minimize (loop with start = (get-internal-real-time)
                       for count from 1
                       do (funcall function)
                          (let ((time (/ (- (get-internal-real-time) start) units)))
                            (when (>= time least) (return (/ time count)))))))

(defun run-benchmark (&key (names (mapcar #'problem-name *problems*)) (tolerances '(1d-4 1d-6 1d-8)) sizes
                        (stream *standard-output*))
  "Time the problems called NAMES at each of TOLERANCES, for SIZES or else the sizes of each problem, and
print a table in Markdown on STREAM: the time in seconds, and the largest error against a run at
the tolerance 1d-11.  For a problem with trajectories the error is the largest standard error."
  (format stream "~&| Problem | Size | Tolerance | Seconds | Error |~%| --- | ---: | ---: | ---: | ---: |~%")
  (dolist (name names)
    (dolist (size (or sizes (problem-sizes (find-problem name))))
      (let* ((steady (search "steady" name)) (random (search "trajectories" name))
             (best (unless (or steady random) (solve name size 1d-11))))
        (dolist (tolerance (if steady '(nil) tolerances))
          (let ((values (solve name size tolerance)))
            (format stream "| ~A | ~D | ~:[-~;~:*~,0E~] | ~,5F | ~,1E |~%" name size tolerance
                    (seconds-of (lambda () (solve name size tolerance)))
                    (cond (random (reduce #'max (standard-errors values)))
                          (steady 0)
                          (t (error-of values best))))
            (finish-output stream)))))))

(defun figures (&optional (file "other-libraries"))
  "The results of other libraries that are kept in benchmarks/figures/FILE.sexp, a list of property lists."
  (with-open-file (in (asdf:system-relative-pathname "cl-oqs" (format nil "benchmarks/figures/~A.sexp" file)) :element-type 'character)
    (let ((*read-eval* nil) (*package* (find-package '#:cl-oqs/benchmark)))
      (loop for form = (read in nil) while form collect form))))

(defun difference-from (figure own)
  "How far the numbers OWN, which SOLVE returned, are from those in FIGURE, one of FIGURES for the same
problem and size: the largest absolute difference, or for means over trajectories the largest one in units
of its standard error."
  (destructuring-bind (&key problem ((:values expected)) &allow-other-keys) figure
    (if (search "trajectories" problem)
        (loop for a in own for b in expected
              for s in (standard-errors own) for z in (standard-errors expected)
              when (plusp s) maximize (/ (abs (- a b)) (sqrt (+ (* s s) (* z z)))))
        (error-of own expected))))

(defun compare-with-figures (&key (tolerance 1d-10) (stream *standard-output*))
  "Print a table in Markdown on STREAM with the DIFFERENCE-FROM every result of another library."
  (format stream "~&| Problem | Size | Library | Largest difference |~%| --- | ---: | --- | ---: |~%")
  (loop with figures = (figures)
        for problem in *problems*
        for name = (problem-name problem)
        do (dolist (size (problem-sizes problem))
             (let ((own (solve name size tolerance)))
               (dolist (figure figures)
                 (when (and (string= name (getf figure :problem)) (= size (getf figure :size)))
                   (format stream "| ~A | ~D | ~A | ~:[~,1E~;~,1F standard errors~] |~%" name size
                           (getf figure :library) (search "trajectories" name) (difference-from figure own)))))
             (finish-output stream))))
