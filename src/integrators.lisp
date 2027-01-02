;;;; src/integrators.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Dormand and Prince's 5(4) pair with step control and dense output.  Internal to the
;;;; library.  It knows nothing of physics: it takes a matrix of numbers and a function that
;;;; adds their derivative to another.
;;;;
;;;; Tests check the coefficients exactly: the conditions for the orders 5 and 4, and those of
;;;; the dense output at every point of the step.

(in-package #:cl-oqs/integrators)

(defparameter *nodes* '(0 1/5 3/10 4/5 8/9 1 1)
  "The times of the stages, as parts of the step.")

(defparameter *rows*
  '(()
    (1/5)
    (3/40 9/40)
    (44/45 -56/15 32/9)
    (19372/6561 -25360/2187 64448/6561 -212/729)
    (9017/3168 -355/33 46732/5247 49/176 -5103/18656)
    (35/384 0 500/1113 125/192 -2187/6784 11/84))
  "The weights of the earlier stages in each stage.  The last row is also the result of order 5, so
the last stage of a step is the first one of the next.")

(defparameter *lower-order-weights*
  '(5179/57600 0 7571/16695 393/640 -92097/339200 187/2100 1/40)
  "The weights of the result of order 4, against which the error is estimated.")

(defparameter *dense-weights*
  '(-12715105075/11282082432 0 87487479700/32700410799 -10690763975/1880347072
    701980252875/199316789632 -1453857185/822651844 69997945/29380423)
  "The weights of the last term of the dense output of order 4, as in Hairer, Norsett and Wanner's
Solving Ordinary Differential Equations I.")

(defparameter *dense-coefficients*
  ;; at the part P of the step, stage I has the weight W[I] P^2 (3 - 2 P) + L[I] P^2 (1 - P)^2, for W the
  ;; last row and L the last weights, and the first stage has P (1 - P)^2 more, the last -P^2 (1 - P)
  (loop for weight in (append (seventh *rows*) '(0))
        for last in *dense-weights*
        for (p p2 p3) in '((1 -2 1) (0 0 0) (0 0 0) (0 0 0) (0 0 0) (0 0 0) (0 -1 1))
        collect (list p (+ p2 (* 3 weight) last) (+ p3 (* -2 weight) (* -2 last)) last))
  "For each stage, the coefficients of the first four powers of the part of the step in its weight in the
result there.")

(defun dense-weights-at (part)
  "The list of the weights of the seven stages in the result at PART of the step, from 0 to 1, in exact
arithmetic."
  (loop for coefficients in *dense-coefficients*
        collect (loop for coefficient in coefficients
                      for power = part then (* power part)
                      sum (* coefficient power))))

(defstruct (stepper (:copier nil) (:predicate nil)
                    (:constructor %make-stepper
                        (derivative state trial error output stages
                         &key times report crossing change step-limit tolerances turner
                         &aux (turned (and turner (zero-like state))) (raw (and turner (zero-like state))))))
  "An integration under way: what was asked for, how far it is, and the work space of a step."
  (derivative nil :type function :read-only t)
  (state nil)
  (trial nil)
  (error nil :read-only t)
  (output nil :read-only t)
  (stages #() :type simple-vector :read-only t)
  (times '())
  (report nil :read-only t)
  (crossing nil :read-only t)
  (change nil :read-only t)
  (step-limit 0 :read-only t)
  (turner nil :read-only t)
  (turned nil)                          ; the state of the last stage, and its derivative, outside the frame
  (raw nil)
  (tolerances nil :read-only t)
  (rows (map 'simple-vector #'%as-numbers *rows*) :type simple-vector :read-only t)
  (difference (%as-numbers (mapcar #'- (append (seventh *rows*) '(0)) *lower-order-weights*))
   :read-only t)
  (dense (%as-numbers (reduce #'append *dense-coefficients* :from-end t)) :read-only t)
  (weights (make-numbers 7) :read-only t)
  (clock (make-numbers 1) :read-only t)
  (size (make-numbers 1) :read-only t)
  (number 0 :type fixnum)
  (time 0d0 :type double-float)
  (step nil)
  (steps 0 :type fixnum)
  (rejected 0 :type fixnum)
  (rejected-p nil))

(defun %as-numbers (list)
  "The members of LIST in a vector of double-floats."
  (let ((numbers (make-numbers (length list))))
    (loop for value in list
          for i from 0
          do (setf (aref numbers i) (coerce value 'double-float)))
    numbers))

(defun make-stepper (derivative state &rest options)
  "A stepper that starts at STATE, a dense float matrix, which it copies.  The arguments are those of
INTEGRATE."
  (let ((stages (make-array 7)))
    (dotimes (i 7) (setf (svref stages i) (zero-like state)))
    (apply #'%make-stepper derivative (copy-of state) (zero-like state) (zero-like state)
           (zero-like state) stages options)))

(defun %stage (stepper number time state &optional (since 0d0))
  "Compute the stage NUMBER at TIME and STATE, which is the time SINCE after the beginning of the step.  With a turner, STATE and the
stage are in the frame that turns from there on."
  (declare (type double-float time since) (type fixnum number))
  (let ((stage (svref (stepper-stages stepper) number)) (turner (stepper-turner stepper)))
    (setf (aref (the (simple-array double-float (*)) (stepper-clock stepper)) 0) time)
    (flet ((derive (target state)
             (clear target)
             (funcall (stepper-derivative stepper) (stepper-clock stepper) target state)))
      (cond ((and turner (plusp since))
             (derive (stepper-raw stepper) (turn-into (stepper-turned stepper) state turner since))
             (turn-into stage (stepper-raw stepper) turner since t))
            (t (derive stage state))))))

(defun %weigh (stepper weights step count)
  "The first COUNT of WEIGHTS times STEP, in the work space."
  (declare (type (simple-array double-float (*)) weights) (type double-float step)
           (type fixnum count))
  (let ((own (stepper-weights stepper)))
    (declare (type (simple-array double-float (*)) own))
    (dotimes (i count own)
      (setf (aref own i) (* step (aref weights i))))))

(declaim (inline %inside))
(defun %inside (time low high)
  "TIME, moved just inside the part of time from LOW to HIGH.  A function that jumps at either end is
then taken from the right side."
  (declare (type double-float time low high))
  (let ((edge (* (- high low) #.(expt 2d0 -40))))
    (max (+ low edge) (min (- high edge) time))))

(defun %try-step (stepper time step low high)
  "Compute the stages and the result of a step of STEP from TIME, and the size of its error.  The
first stage is there already."
  (declare (type double-float time step low high))
  (let ((stages (stepper-stages stepper)) (trial (stepper-trial stepper)))
    (loop for number of-type fixnum from 1 below 7
          for node of-type double-float in '(#.(/ 1d0 5) #.(/ 3d0 10) #.(/ 4d0 5) #.(/ 8d0 9) 1d0 1d0)
          do (combine-into trial (stepper-state stepper)
                           (%weigh stepper (svref (stepper-rows stepper) number) step number)
                           stages number)
             (%stage stepper number (%inside (+ time (* step node)) low high) trial (* step node)))))

(defun %error-of-step (stepper step)
  "The size of the error of the step just computed, in the work space."
  (declare (type double-float step))
  (clear (stepper-error stepper))
  (combine-into (stepper-error stepper) (stepper-error stepper)
                (%weigh stepper (stepper-difference stepper) step 7) (stepper-stages stepper) 7)
  (error-size (stepper-size stepper) (stepper-error stepper) (stepper-state stepper)
              (stepper-trial stepper) (stepper-tolerances stepper)))

(defun dense-of-output (stepper part step)
  "The state at PART of the step just computed, whose length is STEP, before it is accepted."
  (declare (type double-float part step))
  (let ((weights (stepper-weights stepper)) (coefficients (stepper-dense stepper)))
    (declare (type (simple-array double-float (*)) weights coefficients))
    (dotimes (stage 7)
      (let ((sum 0d0) (place (* 4 stage)))
        (declare (type double-float sum) (type fixnum place))
        (loop for power of-type fixnum from 3 downto 0
              do (setf sum (* part (+ sum (aref coefficients (+ place power))))))
        (setf (aref weights stage) (* step sum))))
    (combine-into (stepper-output stepper) (stepper-state stepper) weights (stepper-stages stepper) 7)
    (if (and (stepper-turner stepper) (plusp part))
        (turn-into (stepper-output stepper) (stepper-output stepper) (stepper-turner stepper) (* part step))
        (stepper-output stepper))))

(defun %first-step (stepper low high)
  "A first step for the part of time from LOW to HIGH, by Hairer's rule: such that the state changes
by a hundredth of its size, or less when the derivative changes fast."
  (flet ((size (matrix)
           (aref (error-size (stepper-size stepper) matrix (stepper-state stepper) (stepper-state stepper)
                             (stepper-tolerances stepper))
                 0)))
    (let* ((state (size (stepper-state stepper)))
           (slope (size (svref (stepper-stages stepper) 0)))
           (first (min (- high low)
                       (if (or (< state 1d-5) (< slope 1d-5)) 1d-6 (/ (* 1d-2 state) slope))))
           (weights (%as-numbers (list first))))
      ;; an Euler step tells how fast the derivative changes
      (combine-into (stepper-trial stepper) (stepper-state stepper) weights (stepper-stages stepper) 1)
      (%stage stepper 1 (%inside (+ low first) low high) (stepper-trial stepper) first)
      (combine-into (stepper-error stepper) (svref (stepper-stages stepper) 1) (%as-numbers '(-1))
                    (stepper-stages stepper) 1)
      (let* ((bend (/ (size (stepper-error stepper)) first))
             (steepest (max slope bend)))
        (min (- high low) (* 100 first)
             (if (<= steepest 1d-15) (max 1d-6 (* 1d-3 first)) (expt (/ 1d-2 steepest) 1/5)))))))

(defun %limit-reached (stepper)
  "Signal STEP-LIMIT-REACHED at the time of STEPPER."
  (error 'step-limit-reached :time (stepper-time stepper) :steps (stepper-steps stepper)))

(defun %report-until (stepper limit state-at)
  "Report every time that is still wanted up to LIMIT, with the state that the function STATE-AT gives
for it."
  (loop while (and (stepper-times stepper) (<= (first (stepper-times stepper)) limit))
        do (funcall (stepper-report stepper) (stepper-number stepper)
                    (funcall state-at (pop (stepper-times stepper))))
           (incf (stepper-number stepper))))

(defun %part-of-step (stepper time length)
  "The state at TIME, inside the step of LENGTH just computed."
  (dense-of-output stepper (/ (- time (stepper-time stepper)) length) length))

(defun %time-of-crossing (stepper length)
  "The part of the step of LENGTH just computed at which the crossing function falls to 0.  It is
positive at the beginning of the step, and not at its end."
  (let ((low 0d0) (high 1d0))
    ;; halving finds the place to the last digits that matter, however the function bends
    (loop repeat 40
          for middle = (/ (+ low high) 2)
          do (if (plusp (funcall (stepper-crossing stepper) (dense-of-output stepper middle length)))
                 (setf low middle)
                 (setf high middle)))
    high))

(defun %stop-at-crossing (stepper length low high)
  "End the step of LENGTH just computed where the crossing function falls to 0, and change the state
there."
  (let* ((part (%time-of-crossing stepper length))
         (then (min high (+ (stepper-time stepper) (* part length)))))
    (%report-until stepper then (lambda (time) (%part-of-step stepper time length)))
    (copy-into (stepper-state stepper) (dense-of-output stepper part length))
    (funcall (stepper-change stepper) then (stepper-state stepper))
    (setf (stepper-time stepper) then)
    (%stage stepper 0 (%inside then low high) (stepper-state stepper))))

(defun %accept-step (stepper length factor high)
  "Go on to the end of the step of LENGTH just computed, which is HIGH when that is very near, and
choose the next step by FACTOR."
  (let* ((last (= length (- high (stepper-time stepper))))
         (next (if last high (+ (stepper-time stepper) length))))
    (%report-until stepper next
                   (lambda (time)
                     (cond ((/= time next) (%part-of-step stepper time length))
                           ((stepper-turner stepper) (stepper-turned stepper))
                           (t (stepper-trial stepper)))))
    (cond ((stepper-turner stepper)
           ;; the next step has its own frame, in which both are what they are outside
           (rotatef (stepper-state stepper) (stepper-turned stepper))
           (rotatef (svref (stepper-stages stepper) 0) (stepper-raw stepper)))
          (t (rotatef (stepper-state stepper) (stepper-trial stepper))
             (rotatef (svref (stepper-stages stepper) 0) (svref (stepper-stages stepper) 6))))
    (let ((new (* length (if (stepper-rejected-p stepper) (min 1 factor) factor))))
      ;; a step cut short at a breakpoint says little about the next
      (setf (stepper-step stepper) (if last (max new (stepper-step stepper)) new)
            (stepper-time stepper) next
            (stepper-rejected-p stepper) nil))))

(defun %reject-step (stepper length factor)
  "Stay, and try a shorter step than LENGTH next."
  (incf (stepper-rejected stepper))
  (setf (stepper-rejected-p stepper) t
        (stepper-step stepper) (* length (min 0.9d0 factor))))

(defun %step-on-ladder (step)
  "The largest power of the fourth root of 2 that isn't above STEP, so that steps come again and a turner has their phases."
  (declare (type double-float step))
  (let ((fourth (floor (* 4 (log step 2d0)))))
    (expt 2d0 (/ fourth 4d0))))

(defun %one-step (stepper low high)
  "Try one step in the part of time from LOW to HIGH, and take it when its error is small enough."
  (let ((time (stepper-time stepper)) (step (stepper-step stepper)))
    (when (or (>= (stepper-steps stepper) (stepper-step-limit stepper))
              (<= (+ time (/ step 10)) time))
      (%limit-reached stepper))
    (incf (stepper-steps stepper))
    (let ((length (cond ((>= (+ time (* 1.01d0 step)) high) (- high time))
                        ((stepper-turner stepper) (%step-on-ladder step))
                        (t step))))
      (%try-step stepper time length low high)
      (let* ((size (aref (%error-of-step stepper length) 0))
             (factor (max 0.2d0 (min 5d0 (* 0.9d0 (expt (max size 1d-10) -0.2d0))))))
        (cond ((> size 1)
               (%reject-step stepper length factor))
              ((and (stepper-crossing stepper)
                    (not (plusp (funcall (stepper-crossing stepper) (stepper-trial stepper)))))
               (%stop-at-crossing stepper length low high))
              (t (%accept-step stepper length factor high)))))))

(defun integrate (derivative state times report
                  &key breakpoints (relative 1d-8) (absolute 1d-10) (step-limit 1000000) crossing change turner)
  "Follow STATE, a dense float matrix, from the first of TIMES, a list of double-floats that never
fall, to the last.  DERIVATIVE is a function of a clock, a target and a state: it adds the derivative at
the time in the clock, a vector with one double-float, to the target.  REPORT is called with the number
of each time, from 0 on, and the state then, which it may read until it returns.  A step ends at each
of BREAKPOINTS, a rising list, and the derivative is only asked for between them.  The estimated error
of each step stays below 1 in the measure of ERROR-SIZE with the tolerances ABSOLUTE and RELATIVE.
Returns the numbers of steps tried and rejected.  Signals STEP-LIMIT-REACHED when STEP-LIMIT steps
aren't enough, or when a step would be too short to change the time.

CROSSING, when it is given, is a function of the state whose value is positive to begin with.  At the
time when it falls to 0 the function CHANGE is called with that time and the state, which it changes in
place so that CROSSING is positive again, and the integration goes on from there.

TURNER, when it is given, turns states as TURN-INTO does, and DERIVATIVE must leave out what it does.  Each step is then made in a frame
that turns with it from the beginning of the step on (Lawson 1967, SIAM J. Numer. Anal. 4, 372), so that fast turning alone doesn't
make steps short.  It doesn't go with CROSSING."
  (let* ((stepper (make-stepper derivative state
                                :times times :report report :crossing crossing :change change :turner turner
                                :step-limit step-limit :tolerances (%as-numbers (list absolute relative))))
         (start (first times))
         (end (car (last times)))
         (points (remove-if-not (lambda (point) (< start point end)) breakpoints)))
    (%report-until stepper start (constantly (stepper-state stepper)))
    (loop for (low high) on (append (list start) points (list end))
          while (and high (< low high))
          do (setf (stepper-time stepper) low)
             (%stage stepper 0 (%inside low low high) (stepper-state stepper))
             (setf (stepper-step stepper)
                   (min (- high low) (or (stepper-step stepper) (%first-step stepper low high))))
             (loop while (< (stepper-time stepper) high)
                   do (%one-step stepper low high)))
    (values (stepper-steps stepper) (stepper-rejected stepper))))
