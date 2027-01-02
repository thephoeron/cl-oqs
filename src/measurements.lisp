;;;; src/measurements.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Runs of a system that is watched by detectors, and the state that belongs to what they showed.
;;;;
;;;; A detector looks at the light, or whatever else, that one of the jumps of the generator sends out.  With L = the root of the rate
;;;; times the operator of the jump, and E the part of the light that it catches, in a time dt:
;;;;
;;;; - a homodyne detector shows dy = E^1/2 tr(X S) dt + dW, with X = e^(-i P) L + e^(i P) L* for its phase P, and dW a normal deviate
;;;;   of the variance dt;
;;;; - a heterodyne detector is two homodyne ones, at the phases P and P + pi/2, with half of the light each;
;;;; - a counter clicks with the probability E tr(L* L S) dt.
;;;;
;;;; A step takes the state S to N(S) / tr N(S) with
;;;;
;;;;   N(S) = M S M* + dt times the sum of (1 - E) L S L* over all jumps, E being 0 for one that nobody watches,
;;;;   M = 1 + K dt + (K dt)^2 / 2 + the sum over j of B_j dy_j + 1/2 the sum over j and k of B_j B_k (dy_j dy_k - [j = k] dt),
;;;;
;;;; where K = -i H - 1/2 the sum of L* L, and B_j = E^1/2 e^(-i P) L for the homodyne detector j.  That is the scheme of Rouchon and
;;;; Ralph (2015, Phys. Rev. A 91, 012118), with one more term of the exponential of K dt.  N(S) is a sum of terms A S A*, so no state
;;;; gets a negative probability however long the step.  When a counter clicks, S becomes L S L* over its trace instead.
;;;;
;;;; The state after a step depends on the numbers that the detectors showed and on nothing else that is random.  So a record of them
;;;; gives the same states again.

(in-package #:cl-oqs)

;;; ------------------------------------------------------------------
;;; Detectors

(defclass detector ()
  ((jump :initarg :jump :reader detector-jump :documentation "The place of the jump in the generator's list.")
   (kind :initarg :kind :reader detector-kind :documentation ":HOMODYNE, :HETERODYNE or :COUNTER.")
   (efficiency :initarg :efficiency :reader detector-efficiency :documentation "The part of the light that it catches.")
   (phase :initarg :phase :reader detector-phase :documentation "The phase of its laser."))
  (:documentation "A detector of what one jump of a generator sends out."))

(defmethod print-object ((detector detector) stream)
  "Print the kind of DETECTOR and the place of its jump, unreadably."
  (print-unreadable-object (detector stream :type t)
    (format stream "~S of the jump ~D" (detector-kind detector) (detector-jump detector))))

(defun make-detector (kind jump &key (efficiency 1) (phase 0))
  "A detector of the jump with the number JUMP, from 0 on, in the list of a generator.  KIND is

- :HOMODYNE, which shows the part of the light in phase with a laser of the phase PHASE, in radians;
- :HETERODYNE, which shows that part and the one a quarter of a turn on, with half of the light each;
- :COUNTER, which clicks for single photons.

It catches the part EFFICIENCY of the light, from 0 to 1."
  (without-underflow
    (unless (member kind '(:homodyne :heterodyne :counter))
      (%refuse 'make-detector 'kind kind ":HOMODYNE, :HETERODYNE or :COUNTER"))
    (%check-count 'make-detector 'jump jump 0)
    (%check-real 'make-detector 'efficiency efficiency :least 0)
    (unless (<= efficiency 1) (%refuse 'make-detector 'efficiency efficiency "a real from 0 to 1"))
    (%check-real 'make-detector 'phase phase)
    (make-instance 'detector :kind kind :jump jump :efficiency efficiency :phase phase)))

(defun %check-detectors (operator generator detectors)
  "Refuse DETECTORS unless it is a list of detectors of different jumps of GENERATOR."
  (%check-list operator 'detectors detectors)
  (unless (and (every (lambda (detector) (typep detector 'detector)) detectors)
               (= (length detectors) (length (remove-duplicates detectors :key #'detector-jump)))
               (every (lambda (detector) (< (detector-jump detector) (length (%jumps generator)))) detectors))
    (%refuse operator 'detectors detectors
             (format nil "a list of detectors of different jumps below ~D" (length (%jumps generator))))))

(defun %channels-of (detectors)
  "What DETECTORS show, a list with (:NORMAL jump amplitude phase) or (:COUNT jump efficiency) for each number."
  (loop for detector in detectors
        for jump = (detector-jump detector) for efficiency = (%double (detector-efficiency detector))
        for phase = (%double (detector-phase detector))
        append (ecase (detector-kind detector)
                 (:homodyne (list (list :normal jump (sqrt efficiency) phase)))
                 (:heterodyne (loop for more in (list 0 (/ pi 2))
                                    collect (list :normal jump (sqrt (/ efficiency 2)) (+ phase more))))
                 (:counter (list (list :count jump efficiency))))))

;;; ------------------------------------------------------------------
;;; Records

(defclass measurement-record ()
  ((detectors :initarg :detectors :reader measurement-record-detectors :documentation "The detectors, in a list.")
   (times :initarg :times :reader %record-times :documentation "The ends of the steps, the start first, in a list of double-floats.")
   (numbers :initarg :numbers :reader %record-numbers
            :documentation "What the detectors showed: a row for each step, and a column for each number."))
  (:documentation "What detectors showed in each of a sequence of short steps in time."))

(defmethod print-object ((record measurement-record) stream)
  "Print the number of steps in RECORD and of its detectors, unreadably."
  (print-unreadable-object (record stream :type t)
    (format stream "of ~D step~:P by ~D detector~:P" (1- (length (%record-times record))) (length (measurement-record-detectors record)))))

(defun measurement-record-times (record)
  "The ends of the steps of RECORD, the start first: a fresh list."
  (copy-list (%record-times (%check-record 'measurement-record-times record))))

(defun measurement-record-numbers (record)
  "What the detectors showed, as a fresh array: a row for each step, and a column for each homodyne detector or counter and two for a
heterodyne one, in the order of the detectors.  A homodyne detector shows in a step of the length D the number
E^1/2 <X> D + W, where E is its efficiency, X the operator L e^(-i P) + L* e^(i P) with L the root of the rate times that of
the jump, and W a normal deviate of the variance D.  A counter shows 0 or 1."
  (let* ((numbers (%record-numbers (%check-record 'measurement-record-numbers record)))
         (copy (make-array (array-dimensions numbers) :element-type 'double-float)))
    (dotimes (i (array-total-size numbers) copy) (setf (row-major-aref copy i) (row-major-aref numbers i)))))

(defun %check-record (operator value)
  "Return VALUE when it is a record, and refuse it otherwise."
  (unless (typep value 'measurement-record) (%refuse operator 'record value "a measurement record"))
  value)

(defun make-measurement-record (detectors times numbers)
  "The record in which DETECTORS showed NUMBERS, an array as MEASUREMENT-RECORD-NUMBERS returns it, in the steps between TIMES, a list that
rises.  STATES-OF-RECORD turns it into states, for instance one that comes from an experiment."
  (%check-list 'make-measurement-record 'detectors detectors)
  (unless (every (lambda (detector) (typep detector 'detector)) detectors)
    (%refuse 'make-measurement-record 'detectors detectors "a list of detectors"))
  (%check-list 'make-measurement-record 'times times)
  (dolist (time times) (%check-real 'make-measurement-record 'times time))
  (unless (and (rest times) (loop for (low high) on times always (or (null high) (< low high)))) (%refuse 'make-measurement-record 'times times "a list of at least two times, that rises"))
  (let* ((channels (%channels-of detectors))
         (numbers (if channels
                      (%copied-doubles 'make-measurement-record 'numbers numbers (length channels) (1- (length times)))
                      (make-array (list (1- (length times)) 0) :element-type 'double-float))))
    (loop for (kind) in channels
          for column from 0
          do (when (eq kind :count)
               (dotimes (row (array-dimension numbers 0))
                 (unless (member (aref numbers row column) '(0d0 1d0))
                   (%refuse 'make-measurement-record 'numbers (aref numbers row column) "0 or 1 from a counter")))))
    (make-instance 'measurement-record :detectors detectors :times (mapcar #'%double times) :numbers numbers)))

;;; ------------------------------------------------------------------
;;; Steps

(defun %seen-operator (jumps channel)
  "For CHANNEL (:NORMAL jump amplitude phase), the matrix B of the head of this file, less the root of the rate."
  (destructuring-bind (jump amplitude phase) (rest channel)
    (scaled (* amplitude (cis (- phase))) (floating (cdr (nth jump jumps))))))

(defun %first-factor (parts time length size)
  "1 + K LENGTH + (K LENGTH)^2 / 2 for K at TIME, as a dense matrix."
  (let* ((one (identity-matrix size)) (first (dense-of (%add-effective parts time (zero-matrix size size) length one)))
         (result (copy-of (dense-of one))))
    (add-scaled result 1 first)
    (add-product result 1/2 first first)))

(defun %watching (generator detectors length)
  "The CONGRUENCES of a step of LENGTH under GENERATOR, which doesn't change in time, while DETECTORS watch.  With numbers s_j for the
detectors that show a part of the light, M is A_0 + the sum of s_j B_j + the sum over j and k >= j of s_j s_k C_jk.  The terms are the
B_j and then the C_jk, j going slowest."
  (let* ((parts (%lindblad-parts generator nil)) (size (evolution-generator-dimension generator)) (jumps (%jumps generator))
         (first (%first-factor parts 0 length size))
         (seen (loop for channel in (%channels-of detectors)
                     when (eq (first channel) :normal)
                       collect (scaled (sqrt (%double (car (nth (second channel) jumps)))) (%seen-operator jumps channel))))
         (pairs (loop for (b . others) on seen
                      collect (scaled 1/2 (product b b))
                      append (loop for c in others collect (combination '(1/2 1/2) (list (product b c) (product c b)))))))
    (dolist (b seen) (add-product first (* -1/2 length) b b))
    (make-congruences (sparse-of first) (mapcar #'sparse-of (append seen pairs))
                      ;; what nobody catches
                      (loop for (rate . matrix) in jumps
                            for number from 0
                            for detector = (find number detectors :key #'detector-jump)
                            for part = (if detector (- 1 (%double (detector-efficiency detector))) 1)
                            unless (or (zerop part) (eql rate 0))
                              collect (sparse-of (scaled (sqrt (%double (* length part rate))) (floating matrix)))))))

(defconstant +most-lengths+ 8
  "For how many different lengths of a step %STEPS-OF-CONSTANT keeps the matrices.")

(defun %watching-by-length (generator detectors)
  "A function that returns %WATCHING for a length, kept for the first lengths that it meets.  Lengths that differ only by the rounding of a list
of times have those of the first of them, and so the same ones in every run."
  (let ((kept '()) (last nil) (watching nil))
    (lambda (length)
      (let ((old (find length kept :key #'car :test (lambda (a b) (<= (abs (- a b)) (* 1d-10 a))))))
        (cond (old (cdr old))
              ((eql length last) watching)
              (t (setf watching (%watching generator detectors length) last length)
                 (when (< (length kept) +most-lengths+) (setf kept (append kept (list (cons length watching)))))
                 watching))))))

(defun %steps-of-constant (generator detectors)
  "What %MEASURING-STEPS returns, for a GENERATOR that doesn't change in time: with matrices that are made once for each length."
  (let* ((size (evolution-generator-dimension generator)) (jumps (%jumps generator)) (given (zero-matrix size size))
         (watching-for (%watching-by-length generator detectors)) (watching nil)
         (channels (loop for channel in (%channels-of detectors)
                         collect (destructuring-bind (kind jump efficiency &rest phase) channel
                                   (declare (ignore phase))
                                   (let ((rate (%double (car (nth jump jumps)))))
                                     (if (eq kind :normal)
                                         (list :normal (* 2 (sqrt rate)) (sparse-of (%seen-operator jumps channel)))
                                         (list :count (* rate efficiency) (sparse-of (floating (cdr (nth jump jumps))))))))))
         (count (count :normal channels :key #'first)) (weights (make-numbers (+ count (floor (* count (1+ count)) 2)))))
    (lambda (time length state show wanted)
      (declare (ignore time))
      (let ((next (funcall watching-for length)))
        ;; what was returned last may stand for the state without having its entries
        (when (and (eq state given) (not (eq next watching))) (leave-state given watching))
        (unless (and (eq state given) (eq next watching)) (enter-state next state))
        (setf watching next))
      (let ((click nil) (number 0))
        (loop for (kind rate operator) in channels
              for place from 0
              do (cond ((eq kind :normal)
                        (setf (aref weights number) (funcall show place :normal (* length rate (mean-now watching operator))))
                        (incf number))
                       (t (let ((after (congruence-of watching operator)))
                            (when (and (plusp (funcall show place :count (* length rate (realpart (matrix-trace after))))) (null click))
                              (setf click after))))))
        (cond (click
               (enter-state watching (scaled (/ (realpart (matrix-trace click))) (scaled 1/2 (add-adjoint click)))))
              (t (let ((pair count))
                   (dotimes (j count)
                     (loop for k from j below count
                           do (setf (aref weights pair) (* (aref weights j) (aref weights k)))
                              (incf pair))))
                 (take-congruences watching weights)))
        (if wanted (leave-state given watching) given)))))

(defun %measuring-steps (generator detectors)
  "What makes a step under GENERATOR while DETECTORS watch, as %STEPS-IN-GENERAL describes it.  The state that it returns may change
with the next step."
  (if (eq :constant (evolution-generator-time-dependence generator))
      (%steps-of-constant generator detectors)
      (%steps-in-general generator detectors)))

(defun %steps-in-general (generator detectors)
  "A function that makes a step under GENERATOR while DETECTORS watch.  It takes the time at the middle of the step, its
length, the state at its start, a dense float matrix, and a function that says what the detectors show: that is called for each number
with its place, :NORMAL and the mean, or :COUNT and the rate times the length.  The last argument is false when nobody will read the state at
the end, which has the trace 1.  It returns that state, or else what stands for it as the argument of the next step."
  (let* ((parts (%lindblad-parts generator nil)) (size (evolution-generator-dimension generator)) (jumps (%jumps generator))
         (constant (eq :constant (evolution-generator-time-dependence generator))) (last nil) (factor nil)
         (channels (loop for channel in (%channels-of detectors)
                         collect (if (eq (first channel) :normal)
                                     (list :normal (car (nth (second channel) jumps)) (%seen-operator jumps channel))
                                     (let ((operator (floating (cdr (nth (second channel) jumps)))))
                                       (list :count (car (nth (second channel) jumps)) operator (third channel))))))
         (missed (loop for (rate . matrix) in jumps
                       for number from 0
                       for detector = (find number detectors :key #'detector-jump)
                       for part = (if detector (- 1 (%double (detector-efficiency detector))) 1)
                       unless (or (zerop part) (eql rate 0))
                         collect (list rate part (floating matrix) (adjoint (floating matrix))))))
    (lambda (time length state show wanted)
      (declare (ignore wanted))
      (unless (and constant (eql length last))
        (setf factor (%first-factor parts time length size) last length))
      (let ((seen (zero-matrix size size)) (squares (zero-matrix size size)) (click nil))
        (loop for (kind rate operator efficiency) in channels
              for place from 0
              for root = (sqrt (%double (%rate-at rate time)))
              do (if (eq kind :normal)
                     (let ((number (funcall show place :normal (* 2 length root (realpart (trace-of-product operator state))))))
                       (add-scaled seen (* root number) operator)
                       (add-product squares (* -1/2 length root root) operator operator))
                     (let ((after (product operator state (adjoint operator))))
                       (when (plusp (funcall show place :count (* efficiency length root root (realpart (matrix-trace after)))))
                         (unless click (setf click after))))))
        (let ((new (or click
                       (let ((matrix (copy-of factor)) (result (zero-matrix size size)))
                         (add-scaled matrix 1 seen)
                         (add-scaled matrix 1 squares)
                         (add-product matrix 1/2 seen seen)
                         (add-product result 1 (product matrix state) (adjoint matrix))
                         (loop for (rate part operator adjoint) in missed
                               do (add-product result (* length part (%rate-at rate time)) (product operator state) adjoint))
                         result))))
          ;; its own adjoint to the last digit, and with the trace 1
          (scaled (/ (realpart (matrix-trace new))) (scaled 1/2 (add-adjoint new))))))))

(defun %grid (generator start times step)
  "The ends of steps of at most STEP from START through TIMES and the breakpoints of GENERATOR, START first: a list of double-floats."
  (let* ((last (first (last times)))
         (ends (remove-duplicates (sort (append (list start) (copy-list times)
                                                (remove-if-not (lambda (time) (< start time last))
                                                               (mapcar #'%double (%breakpoints generator))))
                                        #'<))))
    (cons start (loop for (low high) on ends
                      while high
                      append (loop with count = (max 1 (ceiling (- (- high low) (* 1d-9 step)) step))
                                   for k from 1 to count
                                   collect (if (= k count) high (+ low (* k (/ (- high low) count)))))))))

(defun %walk (steps state times grid show report)
  "Go through GRID, times of which TIMES are some, with the function STEPS from STATE.  SHOW is called with the number of the step, its length
and the three arguments that STEPS gives, and REPORT with the number of each of TIMES and the state then, which it may read until it returns."
  (let ((left times) (next 0))
    (flet ((here-p (time) (and left (= (first left) time)))
           (report-at (time state)
             (loop while (and left (= (first left) time))
                   do (funcall report next state)
                      (pop left)
                      (incf next))))
      (report-at (first grid) state)
      (loop for (low high) on grid
            for number from 0
            while high
            do (let ((length (- high low)) (number number))
                 (setf state (funcall steps (/ (+ low high) 2) length state
                                      (lambda (place kind mean) (funcall show number length place kind mean))
                                      (here-p high)))
                 (report-at high state))))))

(defun %showing (source numbers)
  "A function for %WALK that draws what the detectors show from SOURCE, and puts it in NUMBERS."
  (lambda (step length place kind mean)
    (setf (aref numbers step place)
          (ecase kind
            (:normal (+ mean (* (sqrt length) (normal-deviate source))))
            ;; at most one click in a step: the odds are those of a click or none in the time
            (:count (if (< (random-part source) (/ mean (1+ mean))) 1d0 0d0))))))

;;; ------------------------------------------------------------------
;;; Runs

(defclass measured-run ()
  ((times :initarg :times :reader %run-times :documentation "The times that were asked for, in a list.")
   (states :initarg :states :reader %run-states :documentation "The states then, a list of arrays.")
   (record :initarg :record :reader measured-run-record :documentation "What the detectors showed."))
  (:documentation "One run of a system that detectors watch."))

(defmethod print-object ((run measured-run) stream)
  "Print the number of times of RUN, unreadably."
  (print-unreadable-object (run stream :type t)
    (format stream "with ~D time~:P" (length (%run-times run)))))

(defun measured-run-times (run)
  "The times at which RUN has a state, in a fresh list."
  (copy-list (%run-times run)))

(defun measured-run-states (run)
  "The states of RUN at its times, a fresh list of density matrices."
  (mapcar (lambda (state) (%tabulated (array-dimension state 0) (array-dimension state 1) (lambda (i j) (aref state i j))))
          (%run-states run)))

(defun %check-measurement (operator generator state times detectors start step seed run)
  "Check the arguments of a run.  Returns the state as a dense float matrix, and the grid of its steps."
  (%check-lindblad operator generator)
  (%check-detectors operator generator detectors)
  (%check-seed operator seed run)
  (%check-real operator 'step step :above 0)
  (let ((times (%check-times operator times start)))
    (values (dense-of (floating (%state-matrix operator 'state state :dimension (evolution-generator-dimension generator))))
            (%grid generator (%double start) times step)
            times)))

(defun run-measurement (generator state times detectors &key (start 0) (step 1/100) (seed 0) (run 0))
  "One run of a system under GENERATOR, in Lindblad form, from STATE at the time START, while DETECTORS, a list, watch some of its
jumps: a MEASURED-RUN with the states at TIMES, a list that never falls, and the record of what the detectors showed.  A jump that nobody
watches acts as in the master equation, and so does the light that a detector misses.

Time is cut into steps of at most STEP, which has to be short beside every rate and frequency.  The error of the states goes as
STEP.  When several counters click in one step, the state follows the first of them in DETECTORS.  SEED and RUN are as for RUN-TRAJECTORY."
  (without-underflow
    (multiple-value-bind (state grid times)
        (%check-measurement 'run-measurement generator state times detectors start step seed run)
      (let ((numbers (make-array (list (1- (length grid)) (length (%channels-of detectors))) :element-type 'double-float)))
        (make-instance 'measured-run
                       :times times
                       :states (%states-at times grid (%measuring-steps generator detectors) state
                                           (%showing (make-source seed run) numbers))
                       :record (make-instance 'measurement-record :detectors detectors :times grid :numbers numbers))))))

(defun %states-at (times grid steps state show)
  "The states at TIMES, which are in GRID, as a list of arrays, by %WALK."
  (let ((states '()))
    (%walk steps state times grid show (lambda (number state) (declare (ignore number)) (push (array-of state) states)))
    (nreverse states)))

(defun states-of-record (generator state record &key (times (last (%record-times (%check-record 'states-of-record record)))))
  "The states at TIMES, a list, that a system under GENERATOR had when its detectors showed RECORD, from STATE at the time when RECORD
starts.  They are those of the run that made the record, to the last bit.  TIMES has to be some of the MEASUREMENT-RECORD-TIMES, and is the last one
when it isn't given."
  (without-underflow
    (%check-record 'states-of-record record)
    (%check-lindblad 'states-of-record generator)
    (%check-detectors 'states-of-record generator (measurement-record-detectors record))
    (let* ((grid (%record-times record)) (numbers (%record-numbers record))
           (times (%check-times 'states-of-record times (first grid))))
      (unless (every (lambda (time) (member time grid)) times)
        (%refuse 'states-of-record 'times times "some of the times of the record"))
      (%states-at times grid (%measuring-steps generator (measurement-record-detectors record))
                  (dense-of (floating (%state-matrix 'states-of-record 'state state :dimension (evolution-generator-dimension generator))))
                  (lambda (step length place kind mean) (declare (ignore length kind mean)) (aref numbers step place))))))

(defun measurement-means (generator state times observables detectors &key (runs 512) (start 0) (step 1/100) (seed 0))
  "The means of the arrays in the list OBSERVABLES at TIMES over RUNS runs, at least 2, of RUN-MEASUREMENT with SEED and the run numbers
from 0 on.  They estimate what EVOLVE-MEANS gives, whatever the DETECTORS.  Returns two fresh arrays, with a row for each time and a
column for each observable: the means and their standard errors."
  (without-underflow
    (multiple-value-bind (state grid times)
        (%check-measurement 'measurement-means generator state times detectors start step seed 0)
      (%check-count 'measurement-means 'runs runs 2)
      (let* ((observables (%check-observables 'measurement-means observables (evolution-generator-dimension generator)))
             (columns (length (%channels-of detectors)))
             (total (make-sums (length times) (length observables) 0)))
        (flet ((group (number)
                 (let ((steps (%measuring-steps generator detectors)) (sums (make-sums (length times) (length observables) 0))
                       (first (* number +group-size+)))
                   (loop for run from first below (min runs (+ first +group-size+))
                         do (%walk steps state times grid
                                   (%showing (make-source seed run)
                                             (make-array (list (1- (length grid)) columns) :element-type 'double-float))
                                   (lambda (row state)
                                     (loop for (matrix . real) in observables
                                           for place from 0
                                           for mean = (trace-of-product matrix state)
                                           do (%count-value sums row place (if real (realpart mean) mean))))))
                   sums)))
          (loop for sums across (map-tasks #'group (ceiling runs +group-size+)
                                           (* +group-size+ (length grid) (expt (evolution-generator-dimension generator) 3)))
                do (%add-sums total sums)))
        (%means-and-errors total runs)))))
