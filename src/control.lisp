;;;; src/control.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Pulses that make a system do what is wanted.
;;;;
;;;; The system has the Hamiltonian H0 + the sum over k of u_k(t) H_k, and jumps that don't change.  A
;;;; pulse is the amplitudes u_k.  OPTIMISE-SLICES (GRAPE: Khaneja and others 2005, J. Magn. Reson. 172, 296)
;;;; keeps them constant in each of many slices and searches by the gradient.  OPTIMISE-FUNCTIONS (CRAB:
;;;; Caneva, Calarco and Montangero 2011, Phys. Rev. A 84, 022326) makes them sums of a few functions and
;;;; searches without it.
;;;;
;;;; Both work on a matrix X that starts as X_0 and is multiplied by exponentials, X_k = exp(A_k) X_(k-1).
;;;;
;;;; - Without jumps, A is -i H times the length of the slice, and the columns of X are the vectors that the
;;;;   goal starts from.
;;;; - With jumps, or for a goal that is no pure state or gate, A is the matrix of the generator, and the
;;;;   columns are matrices in row-major order.
;;;;
;;;; The cost is C = f(X_N) + the mean over k of g(X_k), for a goal f and a penalty g.  Write each derivative
;;;; as a matrix G with df = Re tr(G* dX).  Going back from B_N = G_N, B_(k-1) = exp(A_k)* B_k + G_(k-1), the
;;;; change of the cost with A_k is
;;;;
;;;;   dC = Re tr(B_k* L(A_k, dA) X_(k-1)) = Re tr(L(A_k, X_(k-1) B_k*) dA),
;;;;
;;;; where L(A, E) is the derivative of the exponential at A along E.  The second form holds because
;;;; tr(M L(A, E)) = tr(L(A, M) E), and needs one L for each slice, however many controls there are.  It is exact,
;;;; and not an expansion for short slices.

(in-package #:cl-oqs)

;;; ------------------------------------------------------------------
;;; Goals

(defclass control-goal ()
  ((dimension :initarg :dimension :reader %goal-dimension
              :documentation "The dimension of the system, or NIL when any will do that has the levels.")
   (levels :initarg :levels :reader %goal-levels
           :documentation "The levels that the goal is about, in their order, or NIL for all."))
  (:documentation "What a pulse should do.  Its cost is 0 when it is reached and more otherwise."))

(defclass state-goal (control-goal)
  ((from :initarg :from :reader %goal-from :documentation "The column or matrix of the state at the start.")
   (to :initarg :to :reader %goal-to :documentation "That of the state to be reached."))
  (:documentation "To take one state to another."))

(defclass gate-goal (control-goal)
  ((gate :initarg :gate :reader %goal-gate :documentation "A unitary matrix on the levels."))
  (:documentation "To act as a gate on some of the levels."))

(defclass channel-goal (control-goal)
  ((channel :initarg :channel :reader %goal-channel :documentation "The channel on the levels."))
  (:documentation "To act as a channel on some of the levels."))

(defmethod print-object ((goal control-goal) stream)
  "Print the class and the levels of GOAL, unreadably."
  (print-unreadable-object (goal stream :type t)
    (format stream "~:[on all levels~;~:*on the levels ~{~D~^, ~}~]" (%goal-levels goal))))

(defun %check-levels (operator levels &optional count)
  "Check LEVELS, NIL or a list of different numbers from 0 on, COUNT of them when that is given."
  (unless (or (null levels)
              (and (%proper-list-p levels)
                   (every (lambda (level) (typep level '(integer 0))) levels)
                   (= (length levels) (length (remove-duplicates levels)))
                   (or (null count) (= count (length levels)))))
    (%refuse operator 'levels levels (format nil "NIL, or a list of~@[ ~D~] different numbers from 0 on" count))))

(defun make-state-goal (from to &key levels)
  "The goal to take the state FROM to the state TO, each a vector or a density matrix.  When TO is a vector the
cost is 1 less the probability of finding it, and when it is a matrix, half of the square of the Frobenius norm
of the difference.  LEVELS, a list, are the levels that the system should stay on meanwhile, for a
problem with a :LEAKAGE-PENALTY."
  (without-underflow
    (unless (and (arrayp from) (<= 1 (array-rank from) 2)) (%refuse 'make-state-goal 'from from "a vector or a density matrix"))
    (let* ((size (array-dimension from 0))
           (columns (loop for (name state) in (list (list 'from from) (list 'to to))
                          collect (if (vectorp state)
                                      (floating (%vector-column 'make-state-goal name state))
                                      (floating (%state-matrix 'make-state-goal name state :dimension size))))))
      (unless (= (matrix-rows (second columns)) size)
        (error 'dimension-mismatch :operator 'make-state-goal :expected size :actual (matrix-rows (second columns))))
      (%check-levels 'make-state-goal levels)
      (make-instance 'state-goal :dimension size :levels levels :from (first columns) :to (second columns)))))

(defun make-gate-goal (gate &key levels)
  "The goal to act as the unitary array GATE on the basis vectors in the list LEVELS, or on all.  The cost is 1 less the
AVERAGE-FIDELITY, for which a state that leaves the levels is lost."
  (without-underflow
    (let ((matrix (%unitary-matrix 'make-gate-goal 'gate gate)))
      (%check-levels 'make-gate-goal levels (matrix-rows matrix))
      (make-instance 'gate-goal :dimension (unless levels (matrix-rows matrix)) :levels levels :gate (floating matrix)))))

(defun make-channel-goal (channel &key levels)
  "The goal to act as CHANNEL on the basis vectors in the list LEVELS, or on all.  The cost is the square of the
Frobenius norm of the difference of the Choi matrices, over 2 D^2 for the dimension D of CHANNEL."
  (without-underflow
    (%check-channel 'make-channel-goal 'channel channel)
    (%check-levels 'make-channel-goal levels (channel-dimension channel))
    (make-instance 'channel-goal :dimension (unless levels (channel-dimension channel)) :levels levels :channel channel)))

;;; ------------------------------------------------------------------
;;; Problems

(defclass control-problem ()
  ((goal :initarg :goal :reader control-problem-goal :documentation "What a pulse should do.")
   (drift :initarg :drift :reader %drift :documentation "The array of the Hamiltonian without a pulse.")
   (controls :initarg :controls :reader %controls :documentation "The arrays that the amplitudes multiply, in a list.")
   (jumps :initarg :jumps :reader %problem-jumps :documentation "The jumps, as for MAKE-LINDBLAD-GENERATOR.")
   (bounds :initarg :bounds :reader %bounds
           :documentation "For each control a cons of the least and the largest amplitude, or NIL.")
   (penalty :initarg :penalty :reader %penalty :documentation "The weight of the time spent off the levels.")
   (dimension :initarg :dimension :reader %problem-dimension :documentation "The dimension of the system.")
   (columns-p :initarg :columns-p :reader %columns-p
              :documentation "True when vectors are enough, and matrices on states aren't needed.")
   (start :accessor %start :documentation "X_0 of the head of this file, a dense float matrix.")
   (parts :accessor %exponent-parts
          :documentation "The matrices that make up A for a unit of time: that of the drift, and that of each control."))
  (:documentation "A system, the terms of its Hamiltonian that a pulse can change, and a goal."))

(defmethod print-object ((problem control-problem) stream)
  "Print the dimension of PROBLEM and the number of its controls, unreadably."
  (print-unreadable-object (problem stream :type t)
    (format stream "of dimension ~D with ~D control~:P" (%problem-dimension problem) (length (%controls problem)))))

(defun %check-bounds (bounds count)
  "BOUNDS for each of COUNT controls, conses of double-floats or NIL."
  (flet ((bound (value)
           (unless (or (null value) (and (consp value) (%finite-real-p (car value)) (%finite-real-p (cdr value))
                                         (< (car value) (cdr value))))
             (%refuse 'make-control-problem 'bounds bounds "conses of two reals, the lower one first"))
           (and value (cons (%double (car value)) (%double (cdr value))))))
    (if (and (consp bounds) (listp (cdr bounds)) (or (null (first bounds)) (consp (first bounds))))
        (progn (unless (= count (length bounds))
                 (error 'dimension-mismatch :operator 'make-control-problem :expected count :actual (length bounds)))
               (mapcar #'bound bounds))
        (make-list count :initial-element (bound bounds)))))

(defun make-control-problem (drift controls goal &key jumps bounds (leakage-penalty 0))
  "The problem of reaching GOAL with a system whose Hamiltonian is DRIFT and the sum of an amplitude times
each of the arrays in the list CONTROLS.  DRIFT is a Hermitian array or NIL for none.  JUMPS are as for
MAKE-LINDBLAD-GENERATOR, with rates that don't change in time.

BOUNDS is a cons of the least and the largest amplitude, for all controls, or a list with such a cons or NIL for each.

LEAKAGE-PENALTY times the part of the time that the system spends off the levels of GOAL is added to the cost in
a search.  For a goal that starts from many states it is the mean over them."
  (without-underflow
    (%check-list 'make-control-problem 'controls controls)
    (unless (and controls (every (lambda (control) (and (arrayp control) (= 2 (array-rank control)))) controls))
      (%refuse 'make-control-problem 'controls controls "a list of at least one Hermitian array"))
    (unless (typep goal 'control-goal) (%refuse 'make-control-problem 'goal goal "a goal"))
    (%check-real 'make-control-problem 'leakage-penalty leakage-penalty :least 0)
    (let* ((drift (or drift (let ((size (array-dimension (first controls) 0)))
                              (make-array (list size size) :initial-element 0))))
           (generator (make-lindblad-generator (cons drift (loop for control in controls collect (cons 1 control))) jumps))
           (size (generator-dimension generator)) (levels (%goal-levels goal)))
      (unless (eq :constant (generator-time-dependence generator))
        (%refuse 'make-control-problem 'jumps jumps "jumps with constant rates"))
      (when (and (%goal-dimension goal) (/= size (%goal-dimension goal)))
        (error 'dimension-mismatch :operator 'make-control-problem :expected size :actual (%goal-dimension goal)))
      (when (and levels (>= (reduce #'max levels) size))
        (%refuse 'make-control-problem 'goal goal (format nil "a goal on levels below ~D" size)))
      (let ((problem (make-instance 'control-problem
                                    :goal goal :drift drift :controls controls :jumps jumps :dimension size
                                    :bounds (%check-bounds bounds (length controls)) :penalty (%double leakage-penalty)
                                    :columns-p (and (null jumps) (%pure-p goal)))))
        (setf (%start problem) (%start-of goal problem)
              (%exponent-parts problem) (%parts-of-exponent problem))
        problem))))

(defun %parts-of-exponent (problem)
  "The matrices that make up A of the head of this file for a unit of time."
  (if (%columns-p problem)
      (loop for array in (cons (%drift problem) (%controls problem))
            collect (sparse-of (floating (scaled #C(0 -1) (matrix-of array)))))
      (cons (%superoperator (make-lindblad-generator (%drift problem) (%problem-jumps problem)) 0 nil)
            (loop for array in (%controls problem)
                  collect (sparse-of (%superoperator (make-lindblad-generator array '()) 0 nil))))))

(defun %all-levels (goal problem)
  "The levels of GOAL, all of those of PROBLEM when it names none."
  (or (%goal-levels goal) (loop for level below (%problem-dimension problem) collect level)))

(defun %pairs-of (levels size)
  "The places in a matrix of SIZE rows, row by row, of the entries with a row and a column in LEVELS."
  (loop for row in levels append (loop for column in levels collect (+ (* row size) column))))

(defun %embedding (places rows)
  "The matrix with ROWS rows that takes the unit vector K to the unit vector at the Kth of PLACES."
  (submatrix (identity-matrix rows) (loop for row below rows collect row) places))

;;; ------------------------------------------------------------------
;;; Costs and their derivatives

(defgeneric %pure-p (goal)
  (:documentation "True when GOAL can be judged by what becomes of vectors, so that a system without jumps
needs no density matrix.")
  (:method ((goal control-goal)) "Not in general." nil)
  (:method ((goal gate-goal)) "Always." t)
  (:method ((goal state-goal)) "When both states are vectors."
    (and (= 1 (matrix-columns (%goal-from goal))) (= 1 (matrix-columns (%goal-to goal))))))

(defgeneric %start-of (goal problem)
  (:documentation "The matrix X_0 with what GOAL starts from in its columns, for PROBLEM."))

(defgeneric %judge (goal problem x)
  (:documentation "The cost of the final matrix X, and its derivative G, for which the change of the cost is
Re tr(G* dX)."))

(defun %as-density (state)
  "STATE, a column or a matrix, as a density matrix."
  (if (= 1 (matrix-columns state)) (product state (adjoint state)) state))

(defmethod %start-of ((goal state-goal) problem)
  "One column."
  (if (%columns-p problem)
      (dense-of (%goal-from goal))
      (let ((size (%problem-dimension problem))) (dense-of (reshaped (%as-density (%goal-from goal)) (* size size) 1)))))

(defmethod %start-of ((goal control-goal) problem)
  "Every level of the goal, or every matrix with a single 1 on them."
  (let ((levels (%all-levels goal problem)) (size (%problem-dimension problem)))
    (if (%columns-p problem)
        (%embedding levels size)
        (%embedding (%pairs-of levels size) (* size size)))))

(defmethod %judge ((goal state-goal) problem x)
  "The probability of the target, or the distance from it."
  (let ((target (%goal-to goal)) (size (%problem-dimension problem)))
    (cond ((%columns-p problem)
           (let ((overlap (inner-product target x)))
             (values (- 1 (expt (abs overlap) 2)) (scaled (* -2 overlap) target))))
          ((= 1 (matrix-columns target))
           (let ((column (reshaped (%as-density target) (* size size) 1)))
             (values (- 1 (realpart (inner-product column x))) (scaled -1 column))))
          (t (let ((difference (combination '(1 -1) (list x (reshaped target (* size size) 1)))))
               (values (/ (expt (frobenius-norm difference) 2) 2) difference))))))

(defmethod %judge ((goal gate-goal) problem x)
  "1 less the average fidelity.  For the part M of X on the levels, a square matrix of size D, and the gate W that
fidelity is (tr(M M*) + |tr(W* M)|^2) / (D (D + 1)).  In matrices on states it is linear."
  (let* ((gate (%goal-gate goal)) (count (matrix-rows gate)) (size (%problem-dimension problem))
         (levels (%all-levels goal problem)) (own (loop for k below (matrix-columns x) collect k))
         (weight (/ (* count (1+ count)))))
    (if (%columns-p problem)
        (let* ((part (submatrix x levels own)) (overlap (inner-product gate part)))
          (values (- 1 (* weight (+ (expt (frobenius-norm part) 2) (expt (abs overlap) 2))))
                  (product (%embedding levels size)
                           (combination (list (* -2 weight) (* -2 weight overlap)) (list part gate)))))
        (let* ((one (reshaped (identity-matrix count) (* count count) 1))
               (wanted (combination '(1 1) (list (kronecker gate (conjugated gate)) (product one (adjoint one)))))
               (part (submatrix x (%pairs-of levels size) own)))
          (values (- 1 (* weight (realpart (trace-of-product (adjoint wanted) part))))
                  (product (%embedding (%pairs-of levels size) (* size size)) (scaled (- weight) wanted)))))))

(defmethod %judge ((goal channel-goal) problem x)
  "The distance of the matrices of the two channels.  Those of Choi have the same entries in another order."
  (let* ((places (%pairs-of (%all-levels goal problem) (%problem-dimension problem)))
         (count (channel-dimension (%goal-channel goal)))
         (difference (combination '(1 -1) (list (submatrix x places (loop for k below (matrix-columns x) collect k))
                                                (%channel-map (%goal-channel goal))))))
    (values (/ (expt (frobenius-norm difference) 2) (* 2 count count))
            (product (%embedding places (matrix-rows x)) (scaled (/ (* count count)) difference)))))

(defun %leakage (problem x)
  "The mean probability in X of being off the levels of the goal of PROBLEM, and its derivative."
  (let* ((size (%problem-dimension problem)) (levels (%all-levels (control-problem-goal problem) problem))
         (others (loop for level below size unless (member level levels) collect level)))
    (cond ((null others) (values 0 (zero-like x)))
          ((%columns-p problem)
           (let ((part (submatrix x others (loop for k below (matrix-columns x) collect k))) (count (matrix-columns x)))
             (values (/ (expt (frobenius-norm part) 2) count)
                     (product (%embedding others size) (scaled (/ 2 count) part)))))
          (t ;; the entries on the diagonal, for the starts that are a state and not a coherence
           (let* ((count (isqrt (matrix-columns x)))
                  (states (loop for k below count collect (* k (1+ count))))
                  (rows (loop for level in others collect (* level (1+ size))))
                  (ones (zero-matrix (length rows) count)))
             (dotimes (row (length rows))
               (dotimes (column count)
                 (add-product ones 1 (unit-column (length rows) row) (transposed (unit-column count column)))))
             (values (/ (realpart (trace-of-product (transposed ones) (submatrix x rows states))) count)
                     (product (%embedding rows (* size size))
                              (scaled (/ count) ones)
                              (transposed (%embedding states (matrix-columns x))))))))))

;;; ------------------------------------------------------------------
;;; The cost of a sequence of exponentials

(defun %exponent (problem weights)
  "The sum of WEIGHTS, a list of reals, times the parts of the exponent of PROBLEM, as a dense matrix."
  (dense-of (combination weights (%exponent-parts problem))))

(defun %cost-of-sequence (problem weights &key gradient)
  "The cost of the sequence of exponentials that WEIGHTS give, a list with the weights of each %EXPONENT: the
sum of the cost of the goal and the penalty.  The second value is the first of these alone.  When GRADIENT is true
the third is a list with the derivatives by the weights of each exponent but the first of them, that of the drift."
  (let* ((goal (control-problem-goal problem)) (count (length weights)) (penalty (/ (%penalty problem) count))
         (exponents (loop for list in weights collect (%exponent problem list)))
         (work (* 10 (expt (matrix-rows (first exponents)) 3)))
         (factors (mapcar-tasks #'exponential exponents work)) (before '()) (off '()) (x (%start problem)) (total 0))
    (dolist (factor factors)
      (push x before)
      (setf x (product factor x))
      (when (plusp penalty)
        (multiple-value-bind (part derivative) (%leakage problem x)
          (incf total (* penalty part))
          (push (scaled penalty derivative) off))))
    (multiple-value-bind (cost derivative) (%judge goal problem x)
      (values (+ cost total) cost
              (when gradient
                (loop with jobs = '()
                      with back = (dense-of (floating derivative))
                      for exponent in (reverse exponents)
                      for factor in (reverse factors)
                      for x in before
                      do (when off (setf back (combination '(1 1) (list back (pop off)))))
                         (push (list exponent x back) jobs)
                         (setf back (product (adjoint factor) back))
                      finally (return (mapcar-tasks (lambda (job)
                                                      (destructuring-bind (exponent x back) job
                                                        (let ((change (nth-value 1 (exponential-derivative exponent (product x (adjoint back))))))
                                                          (loop for part in (rest (%exponent-parts problem))
                                                                collect (realpart (trace-of-product change part))))))
                                                    jobs (* 3 work)))))))))

;;; ------------------------------------------------------------------
;;; Pulses

(defclass pulse ()
  ((duration :initarg :duration :reader pulse-duration :documentation "How long it takes, a double-float.")
   (count :initarg :count :reader %control-count :documentation "The number of controls that it is for."))
  (:documentation "The amplitudes of some controls from the time 0 to a duration."))

(defclass sliced-pulse (pulse)
  ((amplitudes :initarg :amplitudes :reader %amplitudes
               :documentation "A two-dimensional array of double-floats, a row for each slice."))
  (:documentation "A pulse whose amplitudes are constant in each of a number of slices of the same length."))

(defclass function-pulse (pulse)
  ((functions :initarg :functions :reader pulse-functions
              :documentation "The functions of time whose sums the amplitudes are, in a list.")
   (coefficients :initarg :coefficients :reader %coefficients
                 :documentation "Their coefficients, a row for each control and a column for each function.")
   (bounds :initarg :bounds :initform nil :reader %bounds
           :documentation "Bounds that the sums never reach, as those of a CONTROL-PROBLEM, or NIL."))
  (:documentation "A pulse whose amplitudes are sums of a few functions of time, bent to stay between bounds if there are any."))

(defmethod print-object ((pulse pulse) stream)
  "Print the duration of PULSE, unreadably."
  (print-unreadable-object (pulse stream :type t)
    (format stream "of the duration ~S" (pulse-duration pulse))))

(defun %check-pulse (operator pulse)
  "Refuse PULSE when it isn't one."
  (unless (typep pulse 'pulse) (%refuse operator 'pulse pulse "a pulse")))

(defun %copied-doubles (operator name array &optional columns rows)
  "A copy of the two-dimensional ARRAY of finite reals, with double-floats in it, of ROWS and COLUMNS if given."
  (unless (and (arrayp array) (= 2 (array-rank array)) (plusp (array-total-size array))
               (loop for i below (array-total-size array) always (%finite-real-p (row-major-aref array i))))
    (%refuse operator name array "a two-dimensional array of finite reals"))
  (loop for (wanted axis) in (list (list rows 0) (list columns 1))
        do (when (and wanted (/= wanted (array-dimension array axis)))
             (error 'dimension-mismatch :operator operator :expected wanted :actual (array-dimension array axis))))
  (let ((copy (make-array (array-dimensions array) :element-type 'double-float)))
    (dotimes (i (array-total-size array) copy) (setf (row-major-aref copy i) (%double (row-major-aref array i))))))

(defun make-sliced-pulse (duration amplitudes)
  "The pulse from the time 0 to DURATION with AMPLITUDES, an array of reals with a row for each slice and a
column for each control."
  (%check-real 'make-sliced-pulse 'duration duration :above 0)
  (let ((amplitudes (%copied-doubles 'make-sliced-pulse 'amplitudes amplitudes)))
    (make-instance 'sliced-pulse :duration (%double duration) :amplitudes amplitudes :count (array-dimension amplitudes 1))))

(defun make-function-pulse (duration functions coefficients)
  "The pulse from the time 0 to DURATION whose amplitudes are sums of FUNCTIONS, a list of functions of time, with
COEFFICIENTS, an array of reals with a row for each control and a column for each function."
  (%check-real 'make-function-pulse 'duration duration :above 0)
  (%check-functions 'make-function-pulse functions)
  (let ((coefficients (%copied-doubles 'make-function-pulse 'coefficients coefficients (length functions))))
    (make-instance 'function-pulse :duration (%double duration) :functions functions :coefficients coefficients
                                   :count (array-dimension coefficients 0))))

(defun %check-functions (operator functions)
  "Refuse FUNCTIONS unless it is a list of at least one function or name of one."
  (%check-list operator 'functions functions)
  (unless (and functions (every #'%function-designator-p functions))
    (%refuse operator 'functions functions "a list of at least one function")))

(defun pulse-amplitudes (pulse)
  "The amplitudes of the sliced PULSE as a fresh array: a row for each slice, a column for each control."
  (unless (typep pulse 'sliced-pulse) (%refuse 'pulse-amplitudes 'pulse pulse "a sliced pulse"))
  (%copied-doubles 'pulse-amplitudes 'pulse (%amplitudes pulse)))

(defun pulse-coefficients (pulse)
  "The coefficients of the functions of PULSE, made of functions, as a fresh array: a row for each control."
  (unless (typep pulse 'function-pulse) (%refuse 'pulse-coefficients 'pulse pulse "a pulse made of functions"))
  (%copied-doubles 'pulse-coefficients 'pulse (%coefficients pulse)))

(defgeneric %amplitude (pulse control time)
  (:documentation "The amplitude of the control with the number CONTROL at TIME, for checked arguments."))

(defmethod %amplitude ((pulse sliced-pulse) control time)
  "That of the slice around TIME."
  (let ((count (array-dimension (%amplitudes pulse) 0)))
    (aref (%amplitudes pulse) (max 0 (min (1- count) (floor (* count time) (pulse-duration pulse)))) control)))

(defmethod %amplitude ((pulse function-pulse) control time)
  "The sum S, or for bounds with the middle M and half of the distance D, M + D tanh((S - M) / D).  That is smooth, as solvers need it."
  (let ((sum (loop for function in (pulse-functions pulse)
                   for column from 0
                   sum (* (aref (%coefficients pulse) control column) (funcall function time))))
        (bound (nth control (%bounds pulse))))
    (%double (if bound
                 (let ((middle (/ (+ (car bound) (cdr bound)) 2)) (half (/ (- (cdr bound) (car bound)) 2)))
                   (+ middle (* half (tanh (/ (- sum middle) half)))))
                 sum))))

(defun pulse-amplitude (pulse control time)
  "The amplitude that PULSE gives the control with the number CONTROL, from 0 on, at TIME."
  (without-underflow
    (%check-pulse 'pulse-amplitude pulse)
    (%check-count 'pulse-amplitude 'control control 0)
    (unless (< control (%control-count pulse))
      (%refuse 'pulse-amplitude 'control control (format nil "a number below ~D" (%control-count pulse))))
    (%check-real 'pulse-amplitude 'time time)
    (%amplitude pulse control time)))

(defgeneric %pulse-breakpoints (pulse)
  (:documentation "The times within PULSE at which a step of a solver should end.")
  (:method ((pulse pulse)) "None." '())
  (:method ((pulse sliced-pulse))
    "The ends of the slices."
    (loop with count = (array-dimension (%amplitudes pulse) 0)
          for k from 1 below count collect (/ (* k (pulse-duration pulse)) count))))

(defun pulse-generator (problem pulse)
  "The generator of the system of PROBLEM under PULSE, for EVOLVE, EVOLUTION-CHANNEL and the other solvers."
  (%check-problem 'pulse-generator problem)
  (%check-fit 'pulse-generator problem pulse)
  (make-lindblad-generator (cons (%drift problem)
                                 (loop for array in (%controls problem)
                                       for control from 0
                                       collect (cons (let ((control control)) (lambda (time) (%amplitude pulse control time)))
                                                     array)))
                           (%problem-jumps problem)
                           :breakpoints (%pulse-breakpoints pulse) :piecewise-constant (typep pulse 'sliced-pulse)))

(defun %check-problem (operator problem)
  "Refuse PROBLEM when it isn't one."
  (unless (typep problem 'control-problem) (%refuse operator 'problem problem "a control problem")))

(defun %check-fit (operator problem pulse)
  "Check that PULSE is for as many controls as PROBLEM has."
  (%check-pulse operator pulse)
  (unless (= (%control-count pulse) (length (%controls problem)))
    (error 'dimension-mismatch :operator operator :expected (length (%controls problem)) :actual (%control-count pulse))))

;;; ------------------------------------------------------------------
;;; A result, run again

(defun pulse-cost (problem pulse &key (tolerance 1d-10))
  "The cost of the goal of PROBLEM under PULSE, without any penalty, from the solvers and channels that know nothing of the
search: EVOLUTION-MATRIX to within TOLERANCE.  For a goal that is a vector or a gate, 1 less this is the fidelity."
  (without-underflow
    (%check-problem 'pulse-cost problem)
    (%check-options 'pulse-cost :tolerance tolerance)
    (let ((channel (evolution-channel (pulse-generator problem pulse) 0 (pulse-duration pulse) :tolerance tolerance)))
      (%cost-of-channel (control-problem-goal problem) channel))))

(defgeneric %cost-of-channel (goal channel)
  (:documentation "The cost of GOAL when the whole evolution is CHANNEL.")
  (:method ((goal state-goal) channel)
    "From the final state."
    (let* ((target (%goal-to goal))
           (state (matrix-of (apply-channel channel (array-of (%as-density (%goal-from goal)))))))
      (if (= 1 (matrix-columns target))
          (- 1 (realpart (trace-of-product (%as-density target) state)))
          (/ (expt (frobenius-norm (combination '(1 -1) (list state target))) 2) 2))))
  (:method ((goal gate-goal) channel)
    "From the average fidelity."
    (- 1 (average-fidelity (%on-levels channel goal) (array-of (%goal-gate goal)))))
  (:method ((goal channel-goal) channel)
    "From the Choi matrices."
    (let ((own (%on-levels channel goal)) (size (channel-dimension (%goal-channel goal))))
      (/ (expt (frobenius-norm (combination '(1 -1) (list (%choi own) (%choi (%goal-channel goal))))) 2) (* 2 size size)))))

(defun %on-levels (channel goal)
  "CHANNEL on the levels of GOAL."
  (if (%goal-levels goal) (values (restrict-channel channel (%goal-levels goal) :lost)) channel))

;;; ------------------------------------------------------------------
;;; GRAPE

(defun %limits (problem repeat place)
  "The lower or upper bounds of the controls of PROBLEM, PLACE being #'CAR or #'CDR, REPEAT times in a vector."
  (let* ((row (loop for bound in (%bounds problem)
                    collect (cond (bound (funcall place bound))
                                  ((eq place #'car) most-negative-double-float)
                                  (t most-positive-double-float)))))
    (coerce (loop repeat repeat append row) '(simple-array double-float (*)))))

(defun %flat (array)
  "The entries of ARRAY, row by row, as a vector of double-floats."
  (let ((vector (make-array (array-total-size array) :element-type 'double-float)))
    (dotimes (i (length vector) vector) (setf (aref vector i) (row-major-aref array i)))))

(defun %slice-weights (vector controls length)
  "The weights for %COST-OF-SEQUENCE of slices of LENGTH with the amplitudes in VECTOR, CONTROLS for each slice."
  (loop for start from 0 below (length vector) by controls
        collect (cons length (loop for k from start below (+ start controls) collect (* length (aref vector k))))))

(defun optimise-slices (problem pulse &key (target 1d-10) (tolerance 0) (iterations 1000) (check-tolerance 1d-10))
  "Improve the sliced PULSE for PROBLEM, by the gradient of the cost with every amplitude (GRAPE).  Returns the new pulse, its
PULSE-COST, which comes from a separate evolution to within CHECK-TOLERANCE, and a property list of the search:

- :SEARCH-COST, the cost at its end, with the penalty;
- :ITERATIONS, how many steps it took, of at most ITERATIONS;
- :ENDED-BY, :TARGET when the cost was TARGET or less, :FLAT when no amplitude had a slope of more than TOLERANCE,
  :NO-GAIN when no step made the cost less, or :ITERATIONS.

The pulse is the best that this search found from the PULSE given, and not the best there is.  Start from several.  Where
the gradient is exactly 0, as for a pulse of zeros at times, it can't begin."
  (without-underflow
    (%check-problem 'optimise-slices problem)
    (%check-fit 'optimise-slices problem pulse)
    (unless (typep pulse 'sliced-pulse) (%refuse 'optimise-slices 'pulse pulse "a sliced pulse"))
    (%check-real 'optimise-slices 'target target)
    (%check-real 'optimise-slices 'tolerance tolerance :least 0)
    (%check-count 'optimise-slices 'iterations iterations 0)
    (let* ((controls (%control-count pulse)) (slices (array-dimension (%amplitudes pulse) 0))
           (length (/ (pulse-duration pulse) slices)))
      (multiple-value-bind (best cost count reason)
          (minimise-within-bounds
           (lambda (vector)
             (multiple-value-bind (cost own gradient)
                 (%cost-of-sequence problem (%slice-weights vector controls length) :gradient t)
               (declare (ignore own))
               (values cost (coerce (loop for slice in gradient append (loop for slope in slice collect (* length slope)))
                                    '(simple-array double-float (*))))))
           (%flat (%amplitudes pulse)) (%limits problem slices #'car) (%limits problem slices #'cdr)
           :iterations iterations :tolerance tolerance :target target)
        (let ((new (make-sliced-pulse (pulse-duration pulse) (%array-of-rows best controls))))
          (values new (pulse-cost problem new :tolerance check-tolerance)
                  (list :search-cost cost :iterations count :ended-by reason)))))))

(defun %array-of-rows (vector columns)
  "The entries of VECTOR as an array with COLUMNS columns."
  (let ((array (make-array (list (/ (length vector) columns) columns) :element-type 'double-float)))
    (dotimes (i (length vector) array) (setf (row-major-aref array i) (aref vector i)))))

;;; ------------------------------------------------------------------
;;; CRAB

(defun random-harmonics (duration count &key (seed 0) (run 0))
  "A list of 2 COUNT functions of time that are 0 at the time 0 and at DURATION: a sine and a cosine for each K from 1 to
COUNT, which make K + R turns in DURATION with a random R between -1/2 and 1/2, times sin(pi t / DURATION).  SEED and RUN
give the random numbers, as for RUN-TRAJECTORY."
  (%check-real 'random-harmonics 'duration duration :above 0)
  (%check-count 'random-harmonics 'count count)
  (%check-seed 'random-harmonics seed run)
  (%harmonics duration count (make-source seed run)))

(defun %check-seed (operator seed run)
  "Check SEED and the number RUN."
  (unless (typep seed 'seed) (%refuse operator 'seed seed "an integer from 0 below 2 to the 8128"))
  (unless (typep run 'run-number) (%refuse operator 'run run "an integer from 0 below 2 to the 64")))

(defun %harmonics (duration count source)
  "The functions that RANDOM-HARMONICS returns, with random numbers from SOURCE."
  (loop for k from 1 to count
        for turns = (%double (* 2 pi (/ (+ k (random-part source) -0.5d0) duration)))
        append (loop for wave in (list #'sin #'cos)
                     collect (let ((turns turns) (wave wave))
                               (lambda (time) (* (sin (/ (* pi time) duration)) (funcall wave (* turns time))))))))

(defun %function-weights (pulse steps scheme)
  "The weights for %COST-OF-SEQUENCE of the function PULSE, cut into STEPS steps of SCHEME."
  (destructuring-bind (nodes rows) scheme
    (loop with length = (/ (pulse-duration pulse) steps)
          for step below steps
          for amplitudes = (loop for node in nodes
                                 collect (loop for control below (%control-count pulse)
                                               collect (%amplitude pulse control (* length (+ step node)))))
          append (loop for row in rows
                       collect (cons (* length (reduce #'+ row))
                                     (loop for control below (%control-count pulse)
                                           collect (* length (loop for weight in row for list in amplitudes
                                                                   sum (* weight (nth control list))))))))))

(defun optimise-functions (problem duration functions &key coefficients (size 1) (starts 1) (seed 0) (steps 32)
                                                        (target 1d-10) (evaluations 10000) (check-tolerance 1d-10))
  "Look for a pulse of DURATION for PROBLEM whose amplitudes are sums of a few FUNCTIONS, by a direct search over their
coefficients (CRAB).  FUNCTIONS is a list of functions of time, or a positive integer N for the RANDOM-HARMONICS with
the count N, which are drawn anew for each start.  Returns the values of OPTIMISE-SLICES: the best pulse, its
PULSE-COST, and a property list with :SEARCH-COST, :EVALUATIONS, :ENDED-BY, which is :TARGET, :SIZE or :EVALUATIONS, :SEED, and
:RUN, the number of the start that led to the pulse.

There are up to STARTS searches of up to EVALUATIONS costs each, and no more once the cost is TARGET or less.  Each starts from random
coefficients of up to SIZE, the first from the array COEFFICIENTS when that is given, with a row for each control.  A start draws its
random numbers from SEED and its own number, so that a search with the same SEED finds the same pulse again.

In the search, time is cut into STEPS steps of an exponential method of order 4, and into 2, 4 and up to 64 times as many when a search ends
at a pulse for which that isn't enough: when twice the steps change its cost by more than the largest of a tenth of it, a tenth of TARGET
and 1e-13.  When PROBLEM has bounds, with the middle M and the distance 2 D, an amplitude is M + D tanh((S - M) / D) for the sum S, which
is close to S well inside the bounds and never beyond them.

The pulse is the best that these searches found, and not the best there is."
  (without-underflow
    (%check-problem 'optimise-functions problem)
    (%check-real 'optimise-functions 'duration duration :above 0)
    (unless (typep functions '(integer 1)) (%check-functions 'optimise-functions functions))
    (%check-real 'optimise-functions 'size size :above 0)
    (%check-real 'optimise-functions 'target target)
    (loop for (name value) in (list (list 'starts starts) (list 'steps steps) (list 'evaluations evaluations))
          do (%check-count 'optimise-functions name value))
    (%check-seed 'optimise-functions seed (1- starts))
    (let* ((controls (length (%controls problem))) (columns (if (listp functions) (length functions) (* 2 functions)))
           (first (and coefficients (%copied-doubles 'optimise-functions 'coefficients coefficients columns controls)))
           (scheme (%scheme 'optimise-functions :two-exponentials :smooth)) (best nil))
      (dotimes (run starts)
        (let* ((source (make-source seed run))
               (functions (if (listp functions) functions (%harmonics duration functions source)))
               (start (%vector-of (* controls columns)
                                  (if (and first (zerop run))
                                      (lambda (i) (row-major-aref first i))
                                      (lambda (i) (declare (ignore i)) (* size (- (* 2 (random-part source)) 1)))))))
          (flet ((pulse (vector)
                   (make-instance 'function-pulse :duration (%double duration) :functions functions :count controls
                                                  :coefficients (%array-of-rows vector columns) :bounds (%bounds problem))))
            (multiple-value-bind (vector cost count reason)
                (%search-in-finer-steps (lambda (vector steps)
                                          (values (%cost-of-sequence problem (%function-weights (pulse vector) steps scheme))))
                                        start (/ size 4) steps evaluations target)
              (when (or (null best) (< cost (getf (rest best) :search-cost)))
                (setf best (list (pulse vector) :search-cost cost :evaluations count :ended-by reason :seed seed :run run)))
              (when (<= cost target) (return))))))
      (values (first best) (pulse-cost problem (first best) :tolerance check-tolerance) (rest best)))))

(defun %search-in-finer-steps (cost start size steps evaluations target)
  "MINIMISE-BY-SIMPLEX from START with first steps of SIZE, for COST, a function of a point and a number of steps in time.  While the
cost found changes too much with twice the STEPS, the search goes on from there with that many."
  (loop with count = 0
        for first = size then (/ size 100)
        repeat 7
        do (multiple-value-bind (point value calls reason)
               (minimise-by-simplex (lambda (point) (funcall cost point steps)) start
                                    (%vector-of (length start) (lambda (i) (declare (ignore i)) first))
                                    :evaluations (max 1 (- evaluations count)) :target target)
             (let ((finer (funcall cost point (* 2 steps))))
               (incf count (1+ calls))
               (when (or (<= (abs (- finer value)) (/ (max (abs target) (abs finer) 1d-12) 10)) (>= count evaluations))
                 (return (values point finer count reason)))
               (setf start point steps (* 2 steps))))
        finally (return (values start (funcall cost start steps) count :evaluations))))

(defun %vector-of (count function)
  "A vector of COUNT double-floats, the values of FUNCTION at the numbers from 0."
  (let ((vector (make-array count :element-type 'double-float)))
    (dotimes (i count vector) (setf (aref vector i) (%double (funcall function i))))))
