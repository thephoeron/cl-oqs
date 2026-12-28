;;;; src/channels.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Channels: what an evolution does to any state, in the forms in which it is used, and
;;;; exact ones.
;;;;
;;;; Three forms, for a space of dimension D.
;;;;
;;;; - The matrix M on states, as in src/generators.lisp.  It is the form that is kept.
;;;; - The Choi matrix C, with C[(K, I), (L, J)] = M[(K, L), (I, J)].  The map is completely
;;;;   positive when C has no negative eigenvalue.
;;;; - Weighted Kraus matrices, conses (W . K) for S -> sum of W K S K*.  They come from the LDL*
;;;;   of C, so no roots are taken: C = sum of W V V*, with the entries of K in V row by row.
;;;;
;;;; An exact channel (ROADMAP.md, D1 and F5.2).  Rounding the W and K to rationals breaks the sum
;;;; S = sum of W K* K, which is 1 for a channel, a little.  Let E be a bound on the largest
;;;; eigenvalue of S - 1, in absolute value.  With all weights times 1 - E, the sum (1 - E) S is
;;;; at most (1 - E)(1 + E), so R = 1 - (1 - E) S has no negative eigenvalue.  Its LDL* is exact,
;;;; R = sum of D L L*, and the matrices |0>L* with the weights D add exactly R.

(in-package #:cl-oqs)

(defclass quantum-channel ()
  ((dimension :initarg :dimension :reader quantum-channel-dimension :documentation "The dimension of the space.")
   (matrix :initarg :matrix :reader %channel-map
           :documentation "The matrix on states, dense, in floats or rationals."))
  (:documentation "A completely positive map on states."))

(defmethod print-object ((channel quantum-channel) stream)
  "The dimension of CHANNEL, and whether it is exact."
  (print-unreadable-object (channel stream :type t)
    (format stream "of dimension ~D~:[~;, exact~]" (quantum-channel-dimension channel) (exact-p (%channel-map channel)))))

(defun %check-channel (operator name value)
  "VALUE, a channel.  Anything else is an ARGUMENT-ERROR."
  (if (typep value 'quantum-channel) value (%refuse operator name value "a channel")))

;;; ------------------------------------------------------------------
;;; Making channels, and their forms

(defun evolution-channel (generator start end &key (method :exponential) steps (tolerance 1d-10)
                                                 (step-limit 100000))
  "The channel of the evolution under GENERATOR, in Lindblad form, from the time START to END.  The
arguments are those of EVOLUTION-MATRIX.  Runge-Kutta steps aren't offered, since they can leave the
set of channels."
  (without-underflow
    (%check-lindblad 'evolution-channel generator)
    (make-instance 'quantum-channel :dimension (evolution-generator-dimension generator)
                                    :matrix (matrix-of (evolution-matrix generator start end :method method :steps steps
                                                                                             :tolerance tolerance
                                                                                             :step-limit step-limit)))))

(defun %check-kraus (operator kraus)
  "KRAUS, a list of conses (WEIGHT . ARRAY), as conses of a number and a matrix."
  (unless (%check-list operator 'kraus kraus)
    (%refuse operator 'kraus kraus "a list of at least one cons (WEIGHT . MATRIX)"))
  (loop with size = nil
        for pair in kraus
        do (unless (and (consp pair) (%finite-real-p (car pair)) (>= (car pair) 0))
             (%refuse operator 'kraus pair "a cons (WEIGHT . MATRIX) with a real weight that isn't negative"))
        collect (let ((matrix (%square-matrix operator 'kraus (cdr pair))))
                  (unless size (setf size (matrix-rows matrix)))
                  (unless (= size (matrix-rows matrix))
                    (error 'dimension-mismatch :operator operator :expected (list size size)
                                               :actual (array-dimensions (cdr pair))))
                  (cons (car pair) matrix))))

(defun %map-of-kraus (kraus size)
  "The matrix on states of S -> sum of W K S K*, for KRAUS, conses (W . K) with matrices of SIZE rows."
  (combination (list* 0 (mapcar #'car kraus))
               (list* (zero-matrix (* size size) (* size size) t)
                      (loop for (nil . matrix) in kraus collect (kronecker matrix (conjugated matrix))))))

(defun make-quantum-channel (kraus)
  "The channel S -> sum of W K S K* for KRAUS, a list of conses (W . K) of a real number that isn't
negative and a square array.  It is exact when all of them are rational.  Nothing checks that the sum of
W K* K is 1: when it is less, the rest is lost."
  (without-underflow
    (let* ((kraus (%check-kraus 'make-quantum-channel kraus))
           (size (matrix-rows (cdr (first kraus)))))
      (make-instance 'quantum-channel :dimension size :matrix (%map-of-kraus kraus size)))))

(defun quantum-channel-matrix (channel)
  "The matrix of CHANNEL on states, a fresh array.  It acts on the entries of a state in row-major
order."
  (array-of (%channel-map (%check-channel 'quantum-channel-matrix 'channel channel))))

(defun %choi (channel)
  "The Choi matrix of CHANNEL."
  (let ((size (quantum-channel-dimension channel)))
    (realigned (%channel-map channel) size size size size)))

(defun quantum-channel-choi (channel)
  "The Choi matrix of CHANNEL, a fresh array: the sum over I and J of E(|I><J|) (x) |I><J|, for E the
channel.  Its trace is the dimension when nothing is lost."
  (array-of (%choi (%check-channel 'quantum-channel-choi 'channel channel))))

(defun %kraus (channel)
  "Conses (W . K) of a positive number and a matrix, with CHANNEL the map S -> sum of W K S K*.  What
rounding makes negative is left out."
  (let ((size (quantum-channel-dimension channel)))
    (loop for (weight . column) in (ldl (%choi channel))
          when (plusp weight) collect (cons weight (reshaped column size size)))))

(defun quantum-channel-kraus (channel)
  "Weighted Kraus matrices of CHANNEL: a fresh list of conses (W . K) of a positive number and an array,
with CHANNEL the map S -> sum of W K S K*.  There are as few as possible, and rational ones for an exact
channel.  The weights stay apart because their roots needn't be rational."
  (without-underflow
    (loop for (weight . matrix) in (%kraus (%check-channel 'quantum-channel-kraus 'channel channel))
          collect (cons weight (array-of matrix)))))

(defun apply-channel (channel state)
  "What CHANNEL makes of STATE, a density matrix or a vector: a fresh array."
  (without-underflow
    (let* ((size (quantum-channel-dimension (%check-channel 'apply-channel 'channel channel)))
           (state (%state-matrix 'apply-channel 'state state :dimension size)))
      (array-of (reshaped (product (%channel-map channel) (reshaped state (* size size) 1)) size size)))))

(defun compose-channels (first &rest more)
  "The channel that does FIRST and then MORE, in the order in which they are given."
  (without-underflow
    (let ((size (quantum-channel-dimension (%check-channel 'compose-channels 'first first))))
      (dolist (channel more)
        (unless (= size (quantum-channel-dimension (%check-channel 'compose-channels 'more channel)))
          (error 'dimension-mismatch :operator 'compose-channels :expected (list size size)
                                     :actual (list (quantum-channel-dimension channel) (quantum-channel-dimension channel)))))
      (make-instance 'quantum-channel :dimension size
                                      :matrix (reduce (lambda (total channel) (product (%channel-map channel) total))
                                                      more :initial-value (%channel-map first))))))

;;; ------------------------------------------------------------------
;;; Fidelities

(defun %survival (channel)
  "The part of the state with no information, 1 over its dimension, that is left after CHANNEL: 1 when
nothing is lost."
  (/ (realpart (matrix-trace (%choi channel))) (quantum-channel-dimension channel)))

(defun process-fidelity (channel target)
  "How close CHANNEL is to TARGET, a square array for the ideal gate U, or another channel: the fidelity
of their Choi matrices over the dimension.  For a gate it is the sum of W |tr(U* K)|^2 / D^2 over the
Kraus matrices of CHANNEL."
  (without-underflow
    (%check-channel 'process-fidelity 'channel channel)
    (let ((size (quantum-channel-dimension channel)))
      (if (typep target 'quantum-channel)
          (progn
            (unless (= size (quantum-channel-dimension target))
              (error 'dimension-mismatch :operator 'process-fidelity :expected (list size size)
                                         :actual (list (quantum-channel-dimension target) (quantum-channel-dimension target))))
            (/ (%fidelity (floating (%choi channel)) (floating (%choi target))) (* size size)))
          (let ((column (reshaped (%matrix 'process-fidelity 'target target :dimension size) (* size size) 1)))
            (/ (realpart (trace-of-product (adjoint column) (product (%choi channel) column))) (* size size)))))))

(defun %unitary-matrix (operator name array &optional dimension)
  "ARRAY as a matrix, of DIMENSION when that is given, after a check that it is unitary."
  (let ((matrix (%square-matrix operator name array)))
    (when dimension (setf matrix (%matrix operator name array :dimension dimension)))
    (unless (<= (largest-entry (combination '(1 -1) (list (product (adjoint matrix) matrix)
                                                          (identity-matrix (matrix-rows matrix) t))))
                1d-9)
      (%refuse operator name array "a unitary array"))
    matrix))

(defun average-fidelity (channel target)
  "The mean over all pure states V of the fidelity of what CHANNEL makes of V with what the gate TARGET, a
unitary array, makes of it: (D F + P) / (D + 1), for the dimension D, the PROCESS-FIDELITY F and the
probability P that nothing is lost."
  (without-underflow
    (%check-channel 'average-fidelity 'channel channel)
    (let ((size (quantum-channel-dimension channel)))
      (%unitary-matrix 'average-fidelity 'target target size)
      (/ (+ (* size (process-fidelity channel target)) (%survival channel)) (1+ size)))))

;;; ------------------------------------------------------------------
;;; Channels on some of the levels

(defun %weighted-square (kraus size)
  "The sum of W K* K over KRAUS, conses (W . K), for matrices with SIZE columns."
  (let ((sum (zero-matrix size size
                          (every (lambda (pair) (and (rationalp (car pair)) (exact-p (cdr pair)))) kraus))))
    (loop for (weight . matrix) in kraus
          for own = (if (exact-p sum) matrix (floating matrix))
          do (add-product sum weight (adjoint own) own))
    sum))

(defun %leaked-weight (kraus size)
  "The largest probability, over all states, with which a state is lost by the map with KRAUS."
  (let ((rest (combination '(1 -1) (list (identity-matrix size t) (%weighted-square kraus size)))))
    (max 0d0 (car (last (hermitian-eigen rest))))))

(defun %returned-kraus (kraus levels others target)
  "What the matrices of KRAUS take from LEVELS to the levels OTHERS, all of it sent to the one of LEVELS
whose place in the list is TARGET: more conses of weights and matrices."
  (let ((column (unit-column (length levels) target t)))
    (loop for (weight . matrix) in kraus
          append (loop for level in others
                       collect (cons weight (product column (submatrix matrix (list level) levels)))))))

(defun %restricted (operator channel levels leakage tolerance)
  "What RESTRICT-CHANNEL returns, with its errors in the name of OPERATOR."
  (let* ((size (quantum-channel-dimension channel))
         (levels (%check-places operator 'levels levels size))
         (kraus (%kraus channel))
         (kept (loop for (weight . matrix) in kraus
                     collect (cons weight (submatrix matrix levels levels))))
         (leaked (%leaked-weight kept (length levels))))
    (unless (or (member leakage '(nil :lost)) (member leakage levels))
      (%refuse operator 'leakage leakage (format nil "NIL, :LOST or one of the levels ~S" levels)))
    (when (and (null leakage) (> leaked tolerance))
      (error 'leaked-weight :operator operator :weight leaked :tolerance tolerance))
    (values (make-instance 'quantum-channel
                           :dimension (length levels)
                           :matrix (%map-of-kraus
                                    (append kept
                                            (when (integerp leakage)
                                              (%returned-kraus kraus levels
                                                               (loop for level below size
                                                                     unless (member level levels) collect level)
                                                               (position leakage levels))))
                                    (length levels)))
            leaked)))

(defun restrict-channel (channel levels leakage &key (tolerance 1d-9))
  "CHANNEL on the basis vectors in the list LEVELS alone, in that order, as for a qubit made of two levels
of a larger system.  The second value is the largest probability with which a state on LEVELS leaves them.

LEAKAGE says what becomes of it then.  :LOST drops it, so that the channel no longer keeps the trace.
That is right when a leak is noticed, and the run doesn't count.  A number of one of LEVELS returns it to
that level, which is right for a readout that takes the outer levels for it.  With NIL a leak of more than
TOLERANCE is an error, a LEAKED-WEIGHT, since neither is right without knowing."
  (without-underflow
    (%check-channel 'restrict-channel 'channel channel)
    (%check-real 'restrict-channel 'tolerance tolerance :least 0)
    (%restricted 'restrict-channel channel levels leakage tolerance)))

;;; ------------------------------------------------------------------
;;; Exact channels

(defun %rounded (value bits)
  "The nearest multiple of 2^-BITS to the number VALUE, as a rational or a complex rational."
  (flet ((part (x) (/ (round (* (rational x) (expt 2 bits))) (expt 2 bits))))
    (if (complexp value)
        (complex (part (realpart value)) (part (imagpart value)))
        (part value))))

(defun %rounded-matrix (matrix bits)
  "MATRIX with every entry %ROUNDED to BITS."
  (let ((array (array-of matrix)))
    (matrix-of (%tabulated-any (array-dimension array 0) (array-dimension array 1)
                               (lambda (i j) (%rounded (aref array i j) bits))))))

(defun %tabulated-any (rows columns function)
  "A fresh array of ROWS and COLUMNS with the values of FUNCTION, whatever they are."
  (let ((array (make-array (list rows columns))))
    (dotimes (i rows array)
      (dotimes (j columns)
        (setf (aref array i j) (funcall function i j))))))

(defun %row-bound (matrix)
  "A rational that no eigenvalue of the exact Hermitian MATRIX exceeds in absolute value: the largest sum
over a row of the absolute values of both parts."
  (let ((array (array-of matrix)))
    (loop for i below (array-dimension array 0)
          maximize (loop for j below (array-dimension array 1)
                         sum (+ (abs (realpart (aref array i j))) (abs (imagpart (aref array i j))))))))

(defun %least-shrink (square bits)
  "The first of 0, 2^-BITS and its doubles up to 1 for which the exact Hermitian matrix SQUARE times 1 less it is nowhere above 1."
  (flet ((enough (shrink)
           (let ((one (identity-matrix (matrix-rows square) t)))
             (notany #'plusp (mapcar #'car (ldl (combination (list (- 1 shrink) -1) (list square one))))))))
    (loop for shrink = 0 then (if (zerop shrink) (expt 2 (- bits)) (* 2 shrink))
          when (or (>= shrink 1) (enough shrink)) return shrink)))

(defun %repaired (kraus size keep-loss bits)
  "The exact KRAUS, conses (W . K), with the weights scaled down by a little and with matrices added such
that the sum of W K* K is exactly 1; or, with KEEP-LOSS, only scaled down so that it is nowhere above 1.
BITS is how finely they are rounded.  The second value is a rational bound on the probability of what was added."
  (let* ((one (identity-matrix size t))
         (square (%weighted-square kraus size))
         ;; with a loss the square is far below 1 in places, so a bound on its distance from 1 would be far too large
         (shrink (if keep-loss (%least-shrink square bits) (%row-bound (combination '(1 -1) (list square one)))))
         (scaled (loop for (weight . matrix) in kraus
                       unless (>= shrink 1) collect (cons (* weight (- 1 shrink)) matrix)))
         (missing (combination '(1 -1) (list one (%weighted-square scaled size))))
         (target (unit-column size 0 t)))
    (if keep-loss
        (values scaled 0)
        (values (append scaled
                        (loop for (weight . column) in (ldl missing)
                              collect (cons weight (product target (adjoint column)))))
                (%row-bound missing)))))

(defun %rounded-kraus (channel bits)
  "The Kraus matrices of CHANNEL in rationals, %ROUNDED to BITS unless they are exact already."
  (loop for (weight . matrix) in (%kraus channel)
        for exact = (exact-p matrix)
        for own = (if exact weight (%rounded weight bits))
        when (plusp own)
          collect (cons own (if exact matrix (%rounded-matrix matrix bits)))))

(defun exact-channel (channel &key (bits 40) levels leakage (leakage-tolerance 1d-9))
  "CHANNEL in rationals: a fresh list of conses (WEIGHT . MATRIX), of a positive rational number and an
array of rationals and complex rationals, for the map S -> sum of WEIGHT MATRIX S MATRIX*.  The sum of
WEIGHT MATRIX* MATRIX is exactly 1, so it is exactly a channel, close to CHANNEL.  This is the list that
OPEN-BLACKFIRE's MAKE-QUANTUM-OPERATION takes.

Entries and weights are rounded to multiples of 2^-BITS.  The weights are then scaled down by a little,
and a few matrices are added that bring the sum back to 1.

LEVELS, LEAKAGE and LEAKAGE-TOLERANCE take only some of the levels first, as RESTRICT-CHANNEL does with
the last as its tolerance.  When LEAKAGE is :LOST the sum is less than 1 by what is lost, and nothing is
added.  A CHANNEL that loses more than LEAKAGE-TOLERANCE by itself needs :LOST as well.

Returns four values: the list; a rational that bounds the probability of what was added; a double-float
that bounds the sum of the absolute values of the eigenvalues of the difference between what this channel
and CHANNEL, on LEVELS, make of any state, also of a part of a larger system; and the largest probability
with which a state leaks out of LEVELS, or is lost by CHANNEL when LEVELS is NIL."
  (without-underflow
    (%check-channel 'exact-channel 'channel channel)
    (%check-count 'exact-channel 'bits bits)
    (%check-real 'exact-channel 'leakage-tolerance leakage-tolerance :least 0)
    (unless (or levels (member leakage '(nil :lost)))
      (%refuse 'exact-channel 'leakage leakage "NIL or :LOST when there are no LEVELS"))
    (multiple-value-bind (channel leaked)
        (if levels
            (%restricted 'exact-channel channel levels leakage leakage-tolerance)
            channel)
      (let* ((size (quantum-channel-dimension channel))
             (lost (%leaked-weight (%kraus channel) size)))
        (when (and (> lost leakage-tolerance) (not (eq leakage :lost)))
          (error 'leaked-weight :operator 'exact-channel :weight lost :tolerance leakage-tolerance))
        (multiple-value-bind (kraus added) (%repaired (%rounded-kraus channel bits) size (eq leakage :lost) bits)
          (values (loop for (weight . matrix) in kraus collect (cons weight (array-of matrix)))
                  added
                  (* size (frobenius-norm (combination '(1 -1)
                                                       (list (%map-of-kraus kraus size) (%channel-map channel)))))
                  (or leaked lost)))))))
