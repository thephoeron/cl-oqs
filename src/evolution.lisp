;;;; src/evolution.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Evolution in time, by Runge-Kutta steps on the state or by exponentials of the
;;;; generator, and steady states.
;;;;
;;;; Exponentials.  The map of a short step H from the time T is a product of exponentials, each
;;;; of a sum of A_i L(T + C_i H) H, for the generator L at a few times in the step.  With one
;;;; exponential at the middle the method has order 2.  The methods with two and three have
;;;; order 4 (Alvermann, Fehske and Littlewood 2012, New J. Phys. 14, 105008, equations 21 and
;;;; 22).
;;;;
;;;; Every map that comes out is a product of channels, to rounding (ROADMAP.md, D3):
;;;;
;;;; - A factor is the channel of a valid generator when the sum has no jump with a negative
;;;;   rate.  That holds for constant rates, since the weights of each row add up to a positive
;;;;   number, and for rates that change little within a step.
;;;; - Where a rate is close to 0 somewhere in the step it may not hold.  Then the product of the
;;;;   factors is tested itself: it is a channel when its Choi matrix has no negative
;;;;   eigenvalue.  In most such steps it has none, and nothing is lost.
;;;; - If it has one, the step takes the exponential at the middle, whose only weight is 1.  Its
;;;;   error is of the order of the step cubed, so a few such steps make the method one of
;;;;   order 3.

(in-package #:cl-oqs)

;;; ------------------------------------------------------------------
;;; Arguments

(defun %double (value)
  "VALUE, a real, as a double-float."
  (coerce value 'double-float))

(defun %check-times (operator times start)
  "TIMES, a list of reals that starts at START or later and never falls, in double-floats."
  (%check-real operator 'start start)
  (%check-list operator 'times times)
  (dolist (time times) (%check-real operator 'times time))
  (unless (and times (loop for last = start then time for time in times always (<= last time)))
    (%refuse operator 'times times
             (format nil "a list of at least one time, that starts at ~S or later and never falls" start)))
  (mapcar #'%double times))

(defun %check-options (operator &key (tolerance 1) steps (step-limit 1))
  "Check the options that solvers share."
  (%check-real operator 'tolerance tolerance :above 0)
  (when steps (%check-count operator 'steps steps))
  (%check-count operator 'step-limit step-limit))

;;; ------------------------------------------------------------------
;;; Runge-Kutta steps

(defun %hermitian-parts-action (parts size)
  "X and its own adjoint, for X the sum of G S and half of the jumps, with the G and the jumps of PARTS, in floats.  The
result is its own adjoint to the last digit, which matters: the rounding error in a state that isn't would grow, at the rate
of the largest jump."
  (let ((work (zero-matrix size size)))
    (lambda (time target state)
      (%add-effective parts time target 1 state)
      (%add-jumps parts time target 1/2 state work)
      (add-adjoint target))))

(defgeneric %hermitian-action (generator)
  (:documentation "A function like that of %ACTION, in floats, for a target of zeros and a state that
is its own adjoint.")
  (:method ((generator evolution-generator))
    "The one for any state."
    (%action generator nil))
  (:method ((generator lindblad-generator))
    "From its parts."
    (%hermitian-parts-action (%lindblad-parts generator nil) (evolution-generator-dimension generator))))

(defun %weighted-parts (parts)
  "What PARTS, in floats, stand for, as a list of lists of a function of time for the weight, or NIL for the weight 1, and of G and the
jumps as SLICED-MAP takes them."
  (let ((varying '()) (jumps '()))
    (flet ((part-of (weight)
             ;; the operators with one function share a part
             (or (assoc weight varying)
                 (first (push (list weight nil '()) varying)))))
      (loop for (weight . matrix) in (lindblad-parts-varying parts)
            for part = (part-of weight)
            do (setf (second part) (if (second part) (sparse-of (combination '(1 1) (list (second part) matrix))) matrix)))
      (loop for (rate operator nil) in (lindblad-parts-jumps parts)
            do (if (numberp rate)
                   (push (list (%double rate) operator) jumps)
                   (push (list 1d0 operator) (third (part-of rate))))))
    (cons (list nil (lindblad-parts-constant parts) (nreverse jumps))
          (loop for (weight g own-jumps) in varying
                collect (let ((weight weight) (value (if own-jumps #'%rate-at #'%coefficient-at)))
                          (list (lambda (time) (%double (funcall value weight time))) g own-jumps))))))

(defun %split-diagonal (matrix)
  "The frequencies on the diagonal of the sparse G of a generator, a list, and G without them: with G = -i H - K / 2, the diagonal of H,
and the rest."
  (let* ((size (matrix-rows matrix)) (rest (dense-of matrix)) (diagonal (make-array (list size size) :initial-element 0)) (array (array-of rest)))
    (values (loop for i below size
                  for frequency = (- (imagpart (aref array i i)))
                  do (setf (aref diagonal i i) (complex 0 frequency))
                  collect frequency)
            (sparse-of (add-scaled rest 1 (floating (matrix-of diagonal)))))))

(defgeneric %sliced-maps (generator &optional split)
  (:documentation "GENERATOR as a list of conses (FUNCTION . MAP) of a function of time, or NIL for 1, and a SLICED-MAP: it is the sum of
the maps times the values of the functions.  The first has no function.  The value is NIL when GENERATOR isn't in Lindblad form or not
sparse enough.  When SPLIT is true, the diagonal of the constant part of the Hamiltonian is left out, and the second value is the list of
the frequencies on it.")
  (:method ((generator evolution-generator) &optional split)
    "None."
    (declare (ignore split))
    nil)
  (:method ((generator lindblad-generator) &optional split)
    "From its parts."
    (let ((parts (%weighted-parts (%lindblad-parts generator nil))) (frequencies '()))
      (when split
        (multiple-value-bind (diagonal rest) (%split-diagonal (second (first parts)))
          (setf frequencies diagonal (second (first parts)) rest)))
      (values (loop for (function g jumps) in parts
                    for map = (sliced-map (evolution-generator-dimension generator) g jumps)
                    unless map return nil
                    collect (cons function map))
              frequencies))))

(defun %maps-in-frame (generator)
  "The maps of GENERATOR as %SLICED-MAPS gives them without the diagonal of the Hamiltonian, and a turner for that, when its frequencies are
what makes the steps short, and otherwise all of GENERATOR."
  (multiple-value-bind (maps frequencies) (%sliced-maps generator t)
    (if (and maps (%frame-pays-p maps frequencies))
        (values maps (make-turner frequencies))
        (%sliced-maps generator))))

(defun %frame-pays-p (maps frequencies)
  "True when the FREQUENCIES lie so far apart, beside the numbers in MAPS, that a frame which turns with them should make longer steps.  A
step in the frame costs up to a third more."
  (>= (- (reduce #'max frequencies) (reduce #'min frequencies))
      (* 1/4 (reduce #'max maps :key (lambda (part) (sliced-map-size (cdr part)))))))

(defun %sliced-derivative (maps)
  "The derivative of a state in the form of PLANES under MAPS, as %SLICED-MAPS gives them, as the integrator calls it."
  (destructuring-bind ((nil . constant) . varying) maps
    (lambda (clock target state)
      (map-planes constant target state)
      (loop for (function . map) in varying
            do (map-planes map target state (funcall function (aref clock 0)) 0d0 target 1d0)))))

(defun %derivative (action time-dependence)
  "ACTION, a function of a time, a target and a state, as the integrator calls it, with a clock."
  (if (eq time-dependence :constant)
      (lambda (clock target state)
        (declare (ignore clock))
        (funcall action 0 target state))
      (lambda (clock target state)
        (funcall action (aref clock 0) target state))))

(defun %runge-kutta (generator state start times report tolerance step-limit &key frame)
  "Call REPORT with the number of each of TIMES and the state then, from STATE at START.  When FRAME is true, the steps may be made in a
frame that turns with the diagonal of the Hamiltonian."
  (multiple-value-bind (maps turner) (if frame (%maps-in-frame generator) (%sliced-maps generator))
    (flet ((follow (derivative state read)
             (integrate derivative state (cons (%double start) times)
                        (lambda (number state)
                          (unless (zerop number) (funcall report (1- number) (funcall read state))))
                        :breakpoints (mapcar #'%double (%breakpoints generator))
                        :relative tolerance :absolute (* 1d-2 tolerance) :step-limit step-limit :turner turner)))
      (if maps
          (let ((given (zero-like state)) (padding (reduce #'max maps :key (lambda (part) (sliced-map-padding (cdr part))))))
            (follow (%sliced-derivative maps)
                    (copy-into (make-planes (matrix-rows state) padding) state)
                    (lambda (state) (copy-into given state))))
          (follow (%derivative (%hermitian-action generator) (evolution-generator-time-dependence generator)) state #'identity)))))

;;; ------------------------------------------------------------------
;;; A series for generators that don't change

(defun %map-for-series (generator)
  "GENERATOR as one SLICED-MAP, or NIL when it changes in time or has none."
  (when (eq :constant (evolution-generator-time-dependence generator))
    (cdr (first (%sliced-maps generator)))))

(defun %by-series (operator map region state start times rows tolerance step-limit function)
  "Follow the PLANES STATE under MAP from START to each of TIMES, and call FUNCTION with the number of each time and the sums for ROWS as in
FOLLOW-BY-SERIES, a vector.  REGION is that of MAP.  Returns the state at the last time, or NIL when ROWS has some, the region in the
end, and the number of steps.  Six terms count as one of STEP-LIMIT steps."
  (let* ((steps 0) (number 0) (from start) (last (car (last times))) (row-count (length rows)) (sums (make-numbers row-count)))
    (loop
      ;; as far as one series goes, for which the end is the last of its times
      (let* ((longest (longest-part region)) (parts (max 1 (ceiling (- last from) longest)))
             (to (if (= parts 1) last (+ from (/ (- last from) parts))))
             (inside (loop for time in times while (<= time to) collect (- time from))))
        (multiple-value-bind (means end terms)
            (follow-by-series map region state (append inside (list (- to from))) rows (* 1d-3 tolerance) :end-p (or (null rows) (< to last)))
          (cond ((null means)
                 (setf region (larger-region region)))
                (t (incf steps (ceiling terms 6))
                   (when (> steps step-limit)
                     (error 'step-limit-reached :operator operator :time from :steps step-limit))
                   (loop for nil in inside
                         for row from 0
                         do (dotimes (column row-count) (setf (aref sums column) (aref means row column)))
                            (funcall function number sums)
                            (incf number)
                            (pop times))
                   (setf state end from to)
                   (when (= to last) (return (values state region steps))))))))))

(defun %states-by-series (operator map state start times report tolerance step-limit)
  "Call REPORT with the number of each of TIMES and the state then, from the float matrix STATE at START, under MAP."
  (let ((given (zero-like state)) (planes (copy-into (make-planes (matrix-rows state) (sliced-map-padding map)) state))
        (region (map-region map)) (now (%double start)) (left step-limit))
    (loop for time in times
          for number from 0
          do (when (> time now)
               (multiple-value-bind (end larger steps)
                   (%by-series operator map region planes now (list time) '() tolerance left (constantly nil))
                 (setf planes end region larger now time)
                 (decf left steps)))
             (funcall report number (copy-into given planes)))))

(defun %observable-rows (observables)
  "What a series needs of OBSERVABLES, as %CHECK-OBSERVABLES gives them: a list of rows for the real and the imaginary parts, the latter
only for those that aren't their own adjoint."
  (loop for (matrix . real) in observables
        append (multiple-value-bind (re im) (mean-rows matrix)
                 (if real (list re) (list re im)))))

(defun %means-by-series (map observables)
  "A function that follows means of OBSERVABLES, as %CHECK-OBSERVABLES gives them, under MAP.  Its arguments are the name of an operator, a
float matrix, which needn't be its own adjoint, the time at which that is the state, times, a tolerance, a limit to the steps, and a
function, which it calls with the number of each time and the list of the means then.

When the means depend on no more than half of the numbers of a state, it follows only those."
  (let* ((rows (%observable-rows observables)) (whole map) (region nil)
         (places (needed-numbers map (mapcar #'car (reduce #'append rows :from-end t)) (floor (sliced-map-count map) 2))))
    (when (and places (plusp (length places)))
      (setf map (restricted-map map places)
            rows (loop for row in rows collect (new-places row places))))
    (setf region (map-region map))
    (lambda (operator matrix start times tolerance step-limit function)
      (let ((planes (copy-into (make-planes (matrix-rows matrix) (sliced-map-padding whole)) matrix)))
        (setf region (nth-value 1 (%by-series operator map region
                                              (if (eq map whole) planes (some-numbers planes places (sliced-map-padding map)))
                                              (%double start) times rows tolerance step-limit
                                              (lambda (number sums)
                                                (funcall function number
                                                         (loop with column = 0
                                                               for (nil . real) in observables
                                                               collect (if real
                                                                           (aref sums column)
                                                                           (complex (aref sums column) (aref sums (1+ column))))
                                                               do (incf column (if real 1 2))))))))))))

;;; ------------------------------------------------------------------
;;; Exponentials

(defparameter *exponential-schemes*
  (let* ((r (/ (sqrt 3d0) 6)) (s (sqrt 0.15d0)) (q (* 10/87 (sqrt (/ 5d0 3))))
         (a (- 37/240 q)) (b -1/30) (c (+ 37/240 q)))
    `((:one-exponential (1/2) ((1)))
      (:two-exponentials (,(- 1/2 r) ,(+ 1/2 r))
                         ((,(+ 1/4 r) ,(- 1/4 r)) (,(- 1/4 r) ,(+ 1/4 r))))
      (:three-exponentials (,(- 1/2 s) 1/2 ,(+ 1/2 s))
                           ((,c ,b ,a) (-11/360 23/45 -11/360) (,a ,b ,c)))))
  "For each method: its name, the times at which it takes the generator, as parts of the step, and
the weights of each factor, in the order in which the factors act.")

(defun %scheme (operator method time-dependence)
  "The nodes and the rows of weights of METHOD for a generator with TIME-DEPENDENCE.  One exponential
is all that a generator needs that doesn't change between breakpoints."
  (let ((method (if (eq method :exponential) :three-exponentials method)))
    (rest (or (assoc (if (or (eq time-dependence :smooth) (null (assoc method *exponential-schemes*)))
                         method
                         :one-exponential)
                     *exponential-schemes*)
              (%refuse operator 'method method
                       (format nil "one of ~{~S~^, ~}"
                               (append (cons :exponential (mapcar #'first *exponential-schemes*))
                                       (and (member operator '(evolve evolve-means two-time-means)) '(:automatic :exponential-action :runge-kutta))
                                       (and (member operator '(evolve evolve-means)) '(:kraus :second-order-kraus)))))))))

(defgeneric %rates-hold-p (generator times rows)
  (:documentation "True when each row of weights in ROWS combines the rates of GENERATOR at TIMES into
rates that aren't negative.")
  (:method ((generator evolution-generator) times rows)
    "A generator that has no jumps promises no channel."
    (declare (ignore times rows))
    t)
  (:method ((generator lindblad-generator) times rows)
    "For each rate that changes in time."
    (loop for (rate) in (%jumps generator)
          always (or (numberp rate)
                     (let ((values (loop for time in times collect (%rate-at rate time))))
                       (loop for row in rows
                             always (>= (reduce #'+ (mapcar #'* row values)) 0)))))))

(defun %channel-p (map size)
  "True when MAP, the matrix of a map on states of dimension SIZE, has a Choi matrix without a
negative eigenvalue beyond rounding."
  (notany #'minusp (mapcar #'car (ldl (realigned map size size size size)))))

(defgeneric %real-parts (generator)
  (:documentation "GENERATOR as a list of conses (FUNCTION . MAP) of a function of time, or NIL for 1, and a REAL-MAP: it is the sum of the maps
times the values of the functions.  The value is NIL for a generator that may take Hermitian matrices to others.")
  (:method ((generator evolution-generator))
    "None."
    nil)
  (:method ((generator lindblad-generator))
    "From its parts."
    (let* ((levels (evolution-generator-dimension generator)) (one (identity-matrix levels)) (size (* levels levels)))
      (loop for (function g jumps) in (%weighted-parts (%lindblad-parts generator nil))
            collect (let ((matrix (zero-matrix size size)))
                      (when g
                        (add-kronecker matrix 1 g one)
                        (add-kronecker matrix 1 one (conjugated g)))
                      (loop for (rate operator) in jumps do (add-kronecker matrix rate operator (conjugated operator)))
                      (cons function (real-map-of matrix levels)))))))

(defun %exponential-of-parts (parts times weights)
  "The exponential of the sum of the generator with the PARTS of %REAL-PARTS at each of TIMES, times its member of WEIGHTS, as a REAL-MAP."
  (real-exponential (real-combination (loop for (function) in parts
                                            collect (loop for time in times for weight in weights
                                                          sum (if function (* weight (funcall function time)) weight)))
                                      (mapcar #'cdr parts))))

(defun %matrix-of-map (map)
  "MAP, a REAL-MAP or a dense float matrix, as the latter."
  (if (typep map 'matrix) map (matrix-of-real-map map)))

(defun %map-after (after before)
  "The map BEFORE and then AFTER, both of them REAL-MAPs or both dense float matrices."
  (if (typep after 'matrix) (product after before) (real-product after before)))

(defun %step-map (generator time step scheme &optional parts)
  "The map of GENERATOR over STEP from the time TIME, by SCHEME, from its PARTS as %REAL-PARTS gives them if there are any.  The second value is
true when it is the exponential at the middle instead, because the map of SCHEME wouldn't be a channel."
  (destructuring-bind (nodes rows) scheme
    (let* ((times (loop for node in nodes collect (+ time (* step node))))
           (generators (unless parts (loop for time in times collect (%superoperator generator time nil))))
           (map (reduce (lambda (total factor) (%map-after factor total))
                        (loop for row in rows
                              for weights = (loop for weight in row collect (%double (* weight step)))
                              collect (if parts
                                          (%exponential-of-parts parts times weights)
                                          (exponential (combination weights generators)))))))
      (if (or (%rates-hold-p generator times rows)
              (%channel-p (%matrix-of-map map) (evolution-generator-dimension generator)))
          (values map nil)
          (values (%step-map generator time step (rest (first *exponential-schemes*)) parts) t)))))

(defun %map-in-steps (generator low high scheme steps &optional parts)
  "The map of GENERATOR from LOW to HIGH in STEPS equal steps of SCHEME, and the number of steps that
took the exponential at the middle.  PARTS are as in %STEP-MAP."
  (loop with length = (/ (- high low) steps)
        with total = nil
        with substituted = 0
        for i below steps
        do (multiple-value-bind (map middle) (%step-map generator (+ low (* i length)) length scheme parts)
             (when middle (incf substituted))
             (setf total (if total (%map-after map total) map)))
        finally (return (values total substituted))))

(defun %map-between (generator low high scheme steps tolerance step-limit &optional parts)
  "The map of GENERATOR over the part of time from LOW to HIGH, which no breakpoint divides.  STEPS is
a number of equal steps, or NIL to double their number until doubling it changes no entry by more
than TOLERANCE.  PARTS are as in %STEP-MAP."
  (cond (steps (values (%map-in-steps generator low high scheme steps parts)))
        ((not (eq :smooth (evolution-generator-time-dependence generator)))
         (values (%map-in-steps generator low high scheme 1 parts)))
        (t (loop with last = (%map-in-steps generator low high scheme 4 parts)
                 for count = 8 then (* 2 count)
                 do (when (> count step-limit)
                      (error 'step-limit-reached :time high :steps (/ count 2)))
                    (let ((map (%map-in-steps generator low high scheme count parts)))
                      (when (<= (largest-entry (combination '(1 -1) (list (%matrix-of-map map) (%matrix-of-map last)))) tolerance)
                        (return map))
                      (setf last map))))))

(defun %parts-of-time (generator low high)
  "The parts of the time from LOW to HIGH between the breakpoints of GENERATOR, as conses."
  (let ((points (append (list low)
                        (loop for point in (%breakpoints generator)
                              for time = (%double point)
                              when (< low time high) collect time)
                        (list high))))
    (loop for (from to) on points
          while to collect (cons from to))))

(defun %total-map (generator low high scheme steps tolerance step-limit &optional (parts (%real-parts generator)))
  "The map of GENERATOR from LOW to HIGH, across its breakpoints, as a dense float matrix.  STEPS counts for each part, and PARTS are as in
%STEP-MAP."
  (let ((maps (loop for (from . to) in (%parts-of-time generator low high)
                    collect (%map-between generator from to scheme steps tolerance step-limit parts))))
    (%matrix-of-map (reduce (lambda (total map) (%map-after map total)) maps))))

(defun %by-exponentials (generator state start times report scheme steps tolerance step-limit)
  "Call REPORT with the number of each of TIMES and the state then, from STATE at START."
  (let* ((size (evolution-generator-dimension generator))
         (column (reshaped state (* size size) 1))
         (constant (eq :constant (evolution-generator-time-dependence generator))) (parts (%real-parts generator))
         (last-length nil)
         (map nil)
         (now (%double start)))
    (loop for time in times
          for number from 0
          for length = (- time now)
          do (when (plusp length)
               ;; equal steps in a list of times differ by rounding, and need only one map
               (unless (and constant last-length
                            (<= (abs (- length last-length)) (* 8 double-float-epsilon (abs time))))
                 (setf map (%total-map generator now time scheme steps tolerance step-limit parts)
                       last-length length))
               (setf column (product map column)
                     now time))
             (funcall report number (reshaped column size size)))))

(defun evolution-matrix (generator start end &key (method :exponential) steps (tolerance 1d-10)
                                                (step-limit 100000))
  "The matrix of the evolution under GENERATOR from the time START to END, as a fresh array.  It takes
the entries of a state in row-major order to those of the state that it becomes.

METHOD is :THREE-EXPONENTIALS, which :EXPONENTIAL means, or :TWO-EXPONENTIALS, both of order 4, or
:ONE-EXPONENTIAL of order 2.  A generator that doesn't change between its breakpoints takes one
exponential for each part, whatever METHOD is.  Otherwise each part between breakpoints is cut into
STEPS equal steps, or, without STEPS, into 4, 8, 16 and so on until twice as many change no entry by
more than TOLERANCE.  A STEP-LIMIT-REACHED is signalled when that would take more than STEP-LIMIT.

For a generator in Lindblad form each step is a channel, so the whole is one, to rounding.  Where a
step of order 4 wouldn't be a channel, because a rate changes fast, it is one of order 2."
  (without-underflow
    (%check-generator 'evolution-matrix generator)
    (%check-options 'evolution-matrix :tolerance tolerance :steps steps :step-limit step-limit)
    (let ((times (%check-times 'evolution-matrix (list end) start))
          (scheme (%scheme 'evolution-matrix method (evolution-generator-time-dependence generator))))
      (array-of (if (= start end)
                    (identity-matrix (expt (evolution-generator-dimension generator) 2))
                    (%total-map generator (%double start) (first times) scheme steps tolerance step-limit))))))

;;; ------------------------------------------------------------------
;;; A few levels

(defgeneric %most-levels (generator)
  (:documentation "For how many levels the exponentials for one or two different times between outputs are faster than any steps for a state under
GENERATOR.")
  (:method ((generator evolution-generator))
    "Steps are slow, since the generator isn't a sparse map."
    10)
  (:method ((generator lindblad-generator))
    "Found by measuring."
    6))

(defun %gaps (start times)
  "The times between START and the first of TIMES and between each of TIMES and the next, those that aren't 0 and differ by more than rounding, or
NIL when there are more than eight."
  (let ((gaps '()))
    (loop for last = start then time
          for time in times
          for gap = (- time last)
          do (when (and (plusp gap) (not (find-if (lambda (other) (<= (abs (- gap other)) (* 8 double-float-epsilon (max (abs time) gap)))) gaps)))
               (push gap gaps))
             (when (> (length gaps) 8) (return nil))
          finally (return gaps))))

(defun %exponentials-pay-p (generator start times)
  "True when a state is followed fastest by exponentials of GENERATOR, from START to each of TIMES."
  (let ((levels (evolution-generator-dimension generator)) (most (%most-levels generator)))
    (case (evolution-generator-time-dependence generator)
      ;; the work of an exponential goes at least as the fourth power of the levels
      (:constant (and (<= levels most) (<= (* (max 1 (length (%gaps start times))) (expt levels 4)) (* 2 (expt most 4)))))
      (:piecewise-constant (and (<= levels 4) (%real-parts generator) t)))))

(defun %by-few-numbers (generator parts state start times report)
  "Call REPORT with the number of each of TIMES and the state then, from the Hermitian float matrix STATE at START, by exponentials of GENERATOR,
which doesn't change between breakpoints and has the PARTS of %REAL-PARTS.  There is no error but that of rounding."
  (let ((constant (eq :constant (evolution-generator-time-dependence generator))) (known '()) (levels (matrix-rows state))
        (row (numbers-of-state state)) (now start))
    (flet ((map-for (low high)
             (let ((gap (- high low)))
               (or (and constant
                        (cdr (assoc gap known :test (lambda (a b) (<= (abs (- a b)) (* 8 double-float-epsilon (max (abs high) a)))))))
                   (let ((map (%exponential-of-parts parts (list (/ (+ low high) 2)) (list gap))))
                     (when constant (push (cons gap map) known))
                     map)))))
      (loop for time in times
            for number from 0
            do (when (< now time)
                 (loop for (low . high) in (%parts-of-time generator now time)
                       do (setf row (real-image (map-for low high) row)))
                 (setf now time))
               (funcall report number (state-of-numbers row levels))))))

;;; ------------------------------------------------------------------
;;; Evolution of a state

(defun %propagate (operator generator state start times report method steps tolerance step-limit)
  "Call REPORT with the number of each of TIMES, double-floats, and the state then, a dense float matrix
that it may read until it returns, from the Hermitian float matrix STATE at START.  Exponentials take
any STATE."
  (cond ((eq method :automatic)
         (let* ((parts (and (%exponentials-pay-p generator (%double start) times) (%real-parts generator)))
                (map (unless parts (%map-for-series generator))))
           (cond (parts (%by-few-numbers generator parts state (%double start) times report))
                 (map (%states-by-series operator map state start times report tolerance step-limit))
                 (t (%runge-kutta generator state start times report tolerance step-limit :frame t)))))
        ((eq method :runge-kutta)
         (%runge-kutta generator state start times report tolerance step-limit))
        ((eq method :exponential-action)
         (%by-actions operator generator state start times report steps tolerance step-limit))
        ;; steps in Kraus form are for states only
        ((and (member method '(:kraus :second-order-kraus)) (member operator '(evolve evolve-means)))
         (%by-kraus-steps operator generator state start times report (if (eq method :kraus) 4 2) steps tolerance step-limit))
        (t (%by-exponentials generator state start times report
                             (%scheme operator method (evolution-generator-time-dependence generator))
                             steps tolerance step-limit))))

(defun %check-following (operator generator state times start steps tolerance step-limit)
  "Check the arguments of OPERATOR.  Returns STATE as a Hermitian float matrix, and TIMES in double-floats."
  (%check-generator operator generator)
  (%check-options operator :tolerance tolerance :steps steps :step-limit step-limit)
  (values (floating (%state-matrix operator 'state state :dimension (evolution-generator-dimension generator)))
          (%check-times operator times start)))

(defun %follow (operator generator state times report start method steps tolerance step-limit)
  "Check the arguments of OPERATOR and call REPORT as %PROPAGATE does."
  (multiple-value-bind (state times) (%check-following operator generator state times start steps tolerance step-limit)
    (%propagate operator generator state start times report method steps tolerance step-limit)))

(defun evolve (generator state times &key (start 0) (method :automatic) steps (tolerance 1d-8)
                                       (step-limit 1000000))
  "The states at TIMES, a list that never falls, when STATE at the time START evolves under GENERATOR:
a list of fresh arrays of complex double-floats.  STATE is a density matrix, or a vector V for V V*.

METHOD is :AUTOMATIC by default.  A generator of a few levels that doesn't change between breakpoints gets one exponential for each
different time between outputs then, without any error but that of rounding, when that is fastest.  Any other generator in Lindblad form with
sparse operators that doesn't change in time gets a series of polynomials of the generator, which leaves out weights below a thousandth of
TOLERANCE, and the rest :RUNGE-KUTTA.

:RUNGE-KUTTA is Dormand and Prince's adaptive steps, with an estimated error below TOLERANCE
in each step, as a part of each entry.  Such a step keeps the trace, but it can make a state slightly
negative.  Or METHOD is one of those of EVOLUTION-MATRIX, which also says what STEPS and TOLERANCE
mean then.  Those keep states positive, and don't mind rates of very different sizes, but the matrix
of the evolution has as many entries as the fourth power of the dimension.

Three more methods need memory for a few dozen states only, for larger systems.  Each step is made again as two halves, and halved until the
two agree to within its share of TOLERANCE, or there are STEPS equal steps between breakpoints.

- :EXPONENTIAL-ACTION applies the exponentials of :TWO-EXPONENTIALS to the state without making them.  A generator that is constant between
  breakpoints takes one for each part.
- :KRAUS, of order 4, and :SECOND-ORDER-KRAUS, for generators in Lindblad form.  Every step is a sum of terms A S A*, so no state gets
  a negative probability beyond rounding, however long the steps.

Signals STEP-LIMIT-REACHED when more than STEP-LIMIT steps would be needed.  Six terms of a series count as a step, and
the exponentials for a few levels don't count."
  (without-underflow
    (let ((states '()))
      (%follow 'evolve generator state times
               (lambda (number state) (declare (ignore number)) (push (array-of state) states))
               start method steps tolerance step-limit)
      (nreverse states))))

(defun %check-observables (operator observables size)
  "The arrays in the list OBSERVABLES as conses (MATRIX . REAL), sparse and in floats, with REAL true
for one that is its own adjoint."
  (loop for array in (%check-list operator 'observables observables)
        for matrix = (floating (%matrix operator 'observables array :dimension size))
        collect (cons (sparse-of matrix)
                      (<= (asymmetry matrix) (* *hermitian-tolerance* (largest-entry matrix))))))

(defun %set-means (means row observables state)
  "Put the means of OBSERVABLES, as %CHECK-OBSERVABLES gives them, in STATE into the ROW of MEANS."
  (loop for (matrix . real) in observables
        for column from 0
        for mean = (trace-of-product matrix state)
        do (setf (aref means row column) (if real (realpart mean) mean))))

(defun evolve-means (generator state times observables
                     &key (start 0) (method :automatic) steps (tolerance 1d-8) (step-limit 1000000))
  "The means of the arrays in the list OBSERVABLES at TIMES, for the evolution that EVOLVE follows with
the same arguments: a fresh array with a row for each time and a column for each observable.  A
Hermitian observable has double-floats in its column, and any other complex double-floats.  No state is
kept, so this takes less memory than EVOLVE."
  (without-underflow
    (%check-generator 'evolve-means generator)
    (%check-list 'evolve-means 'times times)
    (let* ((observables (%check-observables 'evolve-means observables (evolution-generator-dimension generator)))
           (means (make-array (list (length times) (length observables)) :initial-element 0d0)))
      (multiple-value-bind (state times) (%check-following 'evolve-means generator state times start steps tolerance step-limit)
        (let ((map (and (eq method :automatic) (not (%exponentials-pay-p generator (%double start) times)) (%map-for-series generator))))
          (if map
              (funcall (%means-by-series map observables) 'evolve-means state start times tolerance step-limit
                       (lambda (number values)
                         (loop for value in values for column from 0 do (setf (aref means number column) value))))
              (%propagate 'evolve-means generator state start times
                          (lambda (number state) (%set-means means number observables state))
                          method steps tolerance step-limit))))
      means)))

;;; ------------------------------------------------------------------
;;; Steady states

(defun %without-imaginary-trace (matrix)
  "MATRIX, scaled to the trace 1, and made its own adjoint, or NIL when its trace is 0."
  (let ((trace (matrix-trace matrix)))
    (unless (if (exact-p matrix)
                (zerop trace)
                (<= (abs trace) (* 1d-12 (largest-entry matrix))))
      (let ((state (scaled (/ trace) matrix)))
        (scaled 1/2 (add-adjoint state))))))

(defun steady-state (generator &key (time nil) tolerance)
  "The state that GENERATOR leaves as it is, with the trace 1: a fresh array, in rationals when
GENERATOR is exact, and in floats otherwise.

In floats, a state is steady when it changes at no more than a rate that counts as 0: TOLERANCE times the size of GENERATOR, which is the
largest column sum of its matrix, or of its terms when they cancel.  By default it is 16 times the squared dimension times the rounding
error.  The second and third values are then rates: about the slowest at which the system relaxes, or NIL when it doesn't, and the
largest that counted as 0.  So a system which relaxes very slowly can be told from one with two steady states.  In rationals both are
NIL, and there is no doubt.

For a generator in Lindblad form in floats it works with sparse matrices, and takes little time as long as each level or part of the
system touches only a few others.  In rationals, and for generators of other kinds, it is one elimination on the full matrix.  For
other kinds the two values are pivots of that elimination, which are no more than hints at the rates.

When more than one state is steady, it signals SEVERAL-STEADY-STATES and picks none.  When none is
found, it signals NO-STEADY-STATE.  A generator that changes in time has a steady state only at a TIME."
  (without-underflow
    (%check-generator 'steady-state generator)
    (when tolerance (%check-real 'steady-state 'tolerance tolerance :least 0))
    (%steady-state 'steady-state generator time tolerance)))

(defun %check-steady-time (operator generator time)
  "Refuse a TIME that isn't a real, and none for a GENERATOR that depends on it."
  (when time (%check-real operator 'time time))
  (unless (or time (eq :constant (evolution-generator-time-dependence generator)))
    (%refuse operator 'time time "a time, since the generator depends on it")))

(defgeneric %term-size (generator time)
  (:documentation "About the largest column sum of the terms of GENERATOR at TIME, which may cancel in its matrix and leave their
rounding, or 0 when nothing is known of them.")
  (:method ((generator evolution-generator) time)
    "Nothing is known."
    (declare (ignore time))
    0)
  (:method ((generator lindblad-generator) time)
    "That of the part without jumps."
    (one-norm (%loss-matrix generator time)))
  (:method ((generator bloch-redfield-generator) time)
    "Those of the Hamiltonian and of the products for each coupling."
    (declare (ignore time))
    (flet ((size (matrix) (one-norm (dense-of matrix))))
      (reduce #'+ (%couplings generator) :key (lambda (coupling) (* (size (car coupling)) (size (cdr coupling))))
                                         :initial-value (size (%constant-hamiltonian generator))))))

(defun %jumps-at (generator time)
  "The jumps of the Lindblad GENERATOR at TIME, as lists of a rate and a matrix."
  (loop for (rate operator nil) in (lindblad-parts-jumps (%lindblad-parts generator nil))
        collect (list (%rate-at rate time) operator)))

(defgeneric %hermitian-map (generator time &optional most)
  (:documentation "GENERATOR at TIME as a HERMITIAN-MAP in floats, whose eigenvalues have no positive real part.  It is NIL when its kind
of generator promises less, or when more than MOST numbers would have to be kept on the way.")
  (:method ((generator evolution-generator) time &optional most)
    "Nothing is promised."
    (declare (ignore time most))
    nil)
  (:method ((generator lindblad-generator) time &optional (most most-positive-fixnum))
    "From the part without jumps, and the jumps."
    (hermitian-map (%loss-matrix generator time) (%jumps-at generator time) :most most)))

(defun %map-size (generator map time)
  "The largest column sum of the HERMITIAN-MAP of GENERATOR at TIME, or that of its terms when it is larger."
  (max (map-norm map) (%term-size generator time)))

(defun %steady-by-factors (generator map time tolerance)
  "How many states the HERMITIAN-MAP of GENERATOR at TIME leaves as they are, one of them, the smallest rate that didn't count as 0,
and the largest that did."
  (apply #'steady-directions map :size (%map-size generator map time) (when tolerance (list :tolerance tolerance))))

(defun %steady-by-elimination (generator time tolerance)
  "The same from the dense matrix of GENERATOR at TIME, but with pivots in place of rates."
  (let* ((size (evolution-generator-dimension generator))
         (exact (evolution-generator-exact-p generator))
         (factors (apply #'factorise (%superoperator generator time exact)
                         (append (unless exact (list :scale (%term-size generator time)))
                                 (when tolerance (list :tolerance tolerance)))))
         (nulls (null-vectors factors)))
    (values (length nulls)
            (and nulls (reshaped (first nulls) size size))
            (factorisation-smallest-kept factors)
            (factorisation-largest-dropped factors))))

(defun %steady-state (operator generator time tolerance)
  "What STEADY-STATE returns, with its errors in the name of OPERATOR."
  (%check-steady-time operator generator time)
  (let* ((time (or time 0)) (map (unless (evolution-generator-exact-p generator) (%hermitian-map generator time))))
    (multiple-value-bind (count matrix kept dropped)
        (if map
            (%steady-by-factors generator map time tolerance)
            (%steady-by-elimination generator time tolerance))
      (let ((state (and (= 1 count) (%without-imaginary-trace matrix))))
        (cond ((> count 1)
               (error 'several-steady-states :operator operator :count count :smallest-kept kept :largest-dropped dropped))
              ((null state)
               (error 'no-steady-state :operator operator :smallest-kept kept)))
        (values (array-of state) kept dropped)))))

;;; ------------------------------------------------------------------
;;; Positivity

(defun state-positive-p (state &key (tolerance 1d-12))
  "True when the Hermitian array STATE has no negative eigenvalue.  In rationals the answer is exact.
In floats an eigenvalue down to -TOLERANCE passes, and the second value is the least one."
  (without-underflow
    (%check-real 'state-positive-p 'tolerance tolerance :least 0)
    (let ((matrix (%check-hermitian 'state-positive-p (%square-matrix 'state-positive-p 'state state))))
      (if (exact-p matrix)
          (values (notany #'minusp (mapcar #'car (ldl matrix))) nil)
          (let ((least (first (hermitian-eigen matrix))))
            (values (>= least (- tolerance)) least))))))
