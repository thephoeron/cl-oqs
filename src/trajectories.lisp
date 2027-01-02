;;;; src/trajectories.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Quantum trajectories: pure states that jump at random, whose mean over many runs follows
;;;; the master equation (Dalibard, Castin and Molmer 1992, Phys. Rev. Lett. 68, 580).
;;;;
;;;; Between jumps the vector V obeys V' = G V, with G = -i H - (sum of R L* L) / 2, and its
;;;; norm falls.  The square of the norm at a time is the probability that no jump has come
;;;; yet.  So a jump comes when it falls to a number drawn from 0 to 1.  Then the jump K is
;;;; taken with a probability proportional to R_K |L_K V|^2, V becomes L_K V with norm 1, and a
;;;; new number is drawn.
;;;;
;;;; When nothing changes in time, the runs go by exp(H G), made once for each time H between outputs and for a half, a quarter and so on
;;;; of it (src/runs.lisp), and otherwise by Runge-Kutta steps.
;;;;
;;;; A run draws, in this order: the number for its first jump, and at each jump the number that
;;;; picks it and the number for the next.  Means over runs are added up in groups of a fixed
;;;; size, and the groups in the order of their numbers.  So neither the order in which runs are
;;;; made nor the thread that makes one can change a digit.

(in-package #:cl-oqs)

(defclass trajectory ()
  ((times :initarg :times :reader %trajectory-times :documentation "The times asked for.")
   (vectors :initarg :vectors :reader %trajectory-vectors
            :documentation "The state at each time, a vector of norm 1.")
   (jumps :initarg :jumps :reader %trajectory-jumps
          :documentation "The jumps, conses (TIME . NUMBER), in the order in which they came."))
  (:documentation "One run: a pure state at the times that were asked for, and the jumps."))

(defun trajectory-times (trajectory)
  "A fresh list of the times at which TRAJECTORY was asked for, in double-floats."
  (copy-list (%trajectory-times trajectory)))

(defun trajectory-vectors (trajectory)
  "A fresh list of the states of TRAJECTORY at its times: vectors of norm 1."
  (mapcar #'copy-seq (%trajectory-vectors trajectory)))

(defun trajectory-jumps (trajectory)
  "A fresh list of the jumps of TRAJECTORY in the order in which they came: conses (TIME . NUMBER) of
a double-float and the place of the jump in the generator's list, from 0 on."
  (copy-alist (%trajectory-jumps trajectory)))

(defmethod print-object ((trajectory trajectory) stream)
  "The numbers of times and of jumps."
  (print-unreadable-object (trajectory stream :type t)
    (format stream "with ~D time~:P and ~D jump~:P" (length (%trajectory-times trajectory))
            (length (%trajectory-jumps trajectory)))))

(defun %square-norm (column)
  "The square of the norm of COLUMN."
  (realpart (inner-product column column)))

(defun %set-to-jump (column parts time source)
  "Make a jump at TIME: replace COLUMN by what one of the jumps of PARTS takes it to, with norm 1, and
return the place of that jump among them.  SOURCE gives the number that picks it."
  (let* ((images (loop for (rate operator) in (lindblad-parts-jumps parts)
                       collect (cons (%rate-at rate time) (product operator column))))
         (weights (loop for (rate . image) in images collect (* rate (%square-norm image))))
         (mark (* (random-part source) (reduce #'+ weights)))
         ;; the last jump that is possible stands in when rounding leaves MARK beyond them all
         (place (or (loop with sum = 0
                          for weight in weights
                          for place from 0
                          do (incf sum weight)
                          when (and (plusp weight) (< mark sum)) return place)
                    (position-if #'plusp weights :from-end t))))
    (when place
      (let ((image (cdr (nth place images))))
        (clear column)
        (add-scaled column (/ (sqrt (%square-norm image))) image)))
    place))

(defun %jump-numbers (generator)
  "The places in the list of jumps of GENERATOR of those that its LINDBLAD-PARTS keep: all but those
with the rate 0."
  (coerce (loop for (rate) in (%jumps generator)
                for number from 0
                unless (eql rate 0) collect number)
          'simple-vector))

(defun %run (generator column start times source report on-jump tolerance step-limit)
  "One run from COLUMN at START.  REPORT is called with the number of each of TIMES, the state then,
which isn't normalised, and the square of its norm; and ON-JUMP with the time and the number of each
jump."
  (let* ((parts (%lindblad-parts generator nil))
         (numbers (%jump-numbers generator))
         (mark (random-part source)))
    (integrate (%derivative (lambda (time target state) (%add-effective parts time target 1 state))
                            (evolution-generator-time-dependence generator))
               column (cons (%double start) times)
               (lambda (number state)
                 (unless (zerop number)
                   (funcall report (1- number) state (%square-norm state))))
               :breakpoints (mapcar #'%double (%breakpoints generator))
               :relative tolerance :absolute (* 1d-2 tolerance) :step-limit step-limit
               :crossing (when (plusp (length numbers))
                           (lambda (state) (- (%square-norm state) mark)))
               :change (lambda (time state)
                         (let ((place (%set-to-jump state parts time source)))
                           (setf mark (random-part source))
                           (when place (funcall on-jump time (svref numbers place))))))))

(defun %make-run-maps (generator start times)
  "The RUN-MAPS for GENERATOR from START at TIMES, or NIL when it changes in time, or when MAKE-RUN-MAPS has none."
  (when (eq :constant (evolution-generator-time-dependence generator))
    (let ((parts (%lindblad-parts generator nil)))
      (make-run-maps (lindblad-parts-constant parts)
                   (loop for (rate operator nil) in (lindblad-parts-jumps parts) collect (list (%double rate) operator))
                   (%double start) times))))

(defun %follow-runs (operator maps generator column start times seed first count report on-jump step-limit)
  "Follow COUNT runs from the number FIRST on by MAPS.  REPORT and ON-JUMP are as in FOLLOW-RUNS, with the jumps numbered as in GENERATOR."
  (let* ((numbers (%jump-numbers generator)) (sources (map 'simple-vector (lambda (run) (make-source seed (+ first run))) (loop for run below count collect run)))
         (stop (follow-runs maps column (%double start) times count
                            (lambda (run) (random-part (svref sources run)))
                            report
                            (lambda (run time number) (funcall on-jump run time (svref numbers number)))
                            step-limit)))
    (when stop (error 'step-limit-reached :operator operator :time stop :steps step-limit))))

(defun %check-run (operator generator vector times start seed run tolerance step-limit)
  "Check the arguments of a run.  Returns the initial state as a column of norm 1, and TIMES in
double-floats."
  (%check-lindblad operator generator)
  (%check-options operator :tolerance tolerance :step-limit step-limit)
  (%check-seed operator seed run)
  (let* ((column (%vector-column operator 'vector vector :kind :float))
         (size (evolution-generator-dimension generator))
         (norm (sqrt (%square-norm column))))
    (unless (= size (matrix-rows column))
      (error 'dimension-mismatch :operator operator :expected (list size) :actual (list (matrix-rows column))))
    (when (zerop norm) (%refuse operator 'vector vector "a vector that isn't 0"))
    (values (scaled (/ norm) column) (%check-times operator times start))))

(defun run-trajectory (generator vector times &key (start 0) (seed 0) (run 0) (tolerance 1d-6)
                                                (step-limit 1000000))
  "One quantum trajectory under GENERATOR, in Lindblad form, from VECTOR at the time START: a
TRAJECTORY with the state at TIMES, a list that never falls, and the jumps.  VECTOR is scaled to norm 1.

SEED and RUN are integers that aren't negative.  The same pair always gives the same trajectory, and
other pairs give independent ones, so any run of TRAJECTORY-MEANS can be made again alone.  For a
generator that doesn't change in time there is no error but that of rounding, TOLERANCE has no effect, and
STEP-LIMIT is the most products of a matrix and the state.  For another one, or for more than 200 levels or
more than eight different times between outputs, both are as in EVOLVE.  Without jumps this solves Schrodinger's equation."
  (without-underflow
    (multiple-value-bind (column times)
        (%check-run 'run-trajectory generator vector times start seed run tolerance step-limit)
      (let ((vectors '()) (jumps '()) (maps (%make-run-maps generator start times)))
        (flet ((keep (state square) (push (%column-vector (scaled (/ (sqrt square)) state)) vectors))
               (jump (time number) (push (cons time number) jumps)))
          (if maps
              (%follow-runs 'run-trajectory maps generator column start times seed run 1
                            (lambda (number states squares) (declare (ignore number)) (keep (transposed states) (aref squares 0)))
                            (lambda (run time number) (declare (ignore run)) (jump time number))
                            step-limit)
              (%run generator column start times (make-source seed run)
                    (lambda (number state square) (declare (ignore number)) (keep state square))
                    #'jump tolerance step-limit)))
        (make-instance 'trajectory :times times :vectors (nreverse vectors) :jumps (nreverse jumps))))))

;;; ------------------------------------------------------------------
;;; Means over runs

(defconstant +group-size+ 32
  "The number of runs that are added up together.")

(defstruct (sums (:copier nil) (:predicate nil)
                 (:constructor %make-sums (values squares jumps)))
  "Sums over runs: of the VALUES of the observables, of their SQUARES, and of the numbers of JUMPS."
  (values nil :read-only t)
  (squares nil :read-only t)
  (jumps nil :read-only t))

(defun make-sums (times observables jumps)
  "Sums of 0 for a number of TIMES, of OBSERVABLES and of JUMPS."
  (%make-sums (make-array (list times observables) :initial-element 0d0)
              (make-array (list times observables) :initial-element 0d0)
              (make-array jumps :initial-element 0)))

(defun %add-sums (sums others)
  "Add the sums in OTHERS to SUMS, and return SUMS."
  (flet ((add (to from)
           (dotimes (i (array-total-size to)) (incf (row-major-aref to i) (row-major-aref from i)))))
    (add (sums-values sums) (sums-values others))
    (add (sums-squares sums) (sums-squares others))
    (add (sums-jumps sums) (sums-jumps others))
    sums))

(defun %count-value (sums row place value)
  "Add the VALUE of one run in ROW and PLACE to SUMS."
  (incf (aref (sums-values sums) row place) value)
  (incf (aref (sums-squares sums) row place) (expt (abs value) 2)))

(defun %sums-of-group (generator maps column start times observables seed first count tolerance step-limit)
  "The sums over COUNT runs from the number FIRST on, by MAPS when there is one."
  (let ((sums (make-sums (length times) (length observables) (length (%jumps generator)))))
    (if maps
        (%follow-runs 'trajectory-means maps generator column start times seed first count
                      (lambda (row states squares)
                        (loop for (matrix . real) in observables
                              for place from 0
                              do (loop for mean across (row-means matrix states squares)
                                       do (%count-value sums row place (if real (realpart mean) mean)))))
                      (lambda (run time number) (declare (ignore run time)) (incf (aref (sums-jumps sums) number)))
                      step-limit)
        (loop for run from first below (+ first count)
              do (%run generator column start times (make-source seed run)
                       (lambda (row state square)
                         (loop for (matrix . real) in observables
                               for place from 0
                               for mean = (/ (inner-product state (product matrix state)) square)
                               for value = (if real (realpart mean) mean)
                               do (%count-value sums row place value)))
                       (lambda (time number) (declare (ignore time)) (incf (aref (sums-jumps sums) number)))
                       tolerance step-limit)))
    sums))

(defun %standard-error (sum squares runs)
  "The standard error of the mean of RUNS values with SUM and with SQUARES as the sum of their squares:
for complex ones, the root of the sum of the variances of both parts over RUNS."
  (sqrt (/ (max 0d0 (- squares (/ (expt (abs sum) 2) runs)))
           (* runs (1- runs)))))

(defun %means-and-errors (sums runs)
  "The means over RUNS runs with SUMS, and their standard errors, as two fresh arrays."
  (let ((means (make-array (array-dimensions (sums-values sums)))) (errors (make-array (array-dimensions (sums-values sums)))))
    (dotimes (i (array-total-size means) (values means errors))
      (let ((sum (row-major-aref (sums-values sums) i)))
        (setf (row-major-aref means i) (/ sum runs)
              (row-major-aref errors i) (%standard-error sum (row-major-aref (sums-squares sums) i) runs))))))

(defun trajectory-means (generator vector times observables
                         &key (runs 512) (start 0) (seed 0) (tolerance 1d-6) (step-limit 1000000))
  "The means of the arrays in the list OBSERVABLES at TIMES over RUNS trajectories, at least 2, which
are those of RUN-TRAJECTORY with SEED and the run numbers from 0 on.  They estimate what EVOLVE-MEANS
gives, with vectors in place of matrices.

Returns three fresh arrays: the means, with a row for each time and a column for each observable; their
standard errors, in the same places; and the mean number of times that each of the generator's jumps came
up to the last time.  The errors are estimated from the same runs, so they are too small when only a few
of the runs have jumped.  TOLERANCE and STEP-LIMIT are as in RUN-TRAJECTORY."
  (without-underflow
    (%check-lindblad 'trajectory-means generator)
    (%check-count 'trajectory-means 'runs runs 2)
    (let ((observables (%check-observables 'trajectory-means observables (evolution-generator-dimension generator))))
      (multiple-value-bind (column times)
          (%check-run 'trajectory-means generator vector times start seed 0 tolerance step-limit)
        (let ((total (make-sums (length times) (length observables) (length (%jumps generator)))) (maps (%make-run-maps generator start times)))
          (loop for sums across (map-tasks (lambda (group)
                                             (let ((first (* group +group-size+)))
                                               (%sums-of-group generator maps column start times observables seed first
                                                               (min +group-size+ (- runs first)) tolerance step-limit)))
                                           (ceiling runs +group-size+)
                                           ;; a run takes hundreds of applications of the generator at least
                                           (* +group-size+ 1000 (evolution-generator-dimension generator)))
                do (%add-sums total sums))
          (multiple-value-bind (means errors) (%means-and-errors total runs)
            (values means errors (map 'vector (lambda (count) (/ count runs)) (sums-jumps total)))))))))
