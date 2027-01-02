;;;; src/large-steps.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Ways to evolve a state that never make the matrix on states, which has D^4 entries for a system of dimension D.
;;;;
;;;; The action of an exponential.  The exponentials of evolution.lisp, each applied to the state in a Krylov space.  When a
;;;; combined rate of a step would be negative the step is halved, since testing the Choi matrix would need the map.
;;;;
;;;; Steps in Kraus form (Cao and Lu, J. Sci. Comput. 102, 27 (2025), read as arXiv 2103.01194v3).  Split the generator into K S + S
;;;; K*, K = -i H - 1/2 the sum of the rates times L* L, and the jumps J(S), the sum of the rates times L S L*.  With the propagator
;;;; U(t, s) of dV/dt = K V, the state is
;;;;
;;;;   S(h) = U(h, 0) S U(h, 0)* + the integral over s from 0 to h of U(h, s) J(S(s)) U(h, s)*.
;;;;
;;;; Take the integral by Gauss's rule, whose weights are positive, and put in for S(s) the same formula with one order less.  The
;;;; order 0 is the first term alone.  M times over, the error of a step goes as h^(M + 1) if the rule at the order m has at least m / 2
;;;; nodes.  Whatever comes out is a sum of terms A S A*, so no probability is negative, for any step and any error in
;;;; U.  The trace isn't kept by itself, so each step ends by dividing by it.

(in-package #:cl-oqs)

;;; ------------------------------------------------------------------
;;; Propagators of the part without jumps

(defun %effective-exponent (parts times weights size)
  "The sum of WEIGHTS times K at TIMES, for the K of PARTS: a dense matrix."
  (let ((target (zero-matrix size size)) (one (identity-matrix size)))
    (loop for time in times for weight in weights do (%add-effective parts time target weight one))
    target))

(defun %propagator-maker (generator scheme)
  "A function of two times that returns U from the first to the second, by SCHEME, a list of nodes and rows of weights.  For a constant
GENERATOR those of the last few lengths are kept."
  (let ((parts (%lindblad-parts generator nil)) (size (evolution-generator-dimension generator)) (kept '()))
    (destructuring-bind (nodes rows) scheme
      (flet ((made (from length)
               (let ((times (loop for node in nodes collect (+ from (* node length)))) (result nil))
                 (dolist (row rows result)
                   (let ((factor (exponential (%effective-exponent parts times (loop for weight in row collect (* weight length)) size))))
                     (setf result (if result (product factor result) factor)))))))
        (if (eq :constant (evolution-generator-time-dependence generator))
            (lambda (from to)
              (let* ((length (- to from)) (entry (find-if (lambda (entry) (<= (abs (- (car entry) length)) (* 1d-12 length))) kept)))
                (cdr (or entry
                         (progn (when (> (length kept) 40) (setf kept (subseq kept 0 20)))
                                (first (push (cons length (made 0d0 length)) kept)))))))
            (lambda (from to) (made from (- to from))))))))

;;; ------------------------------------------------------------------
;;; Steps in Kraus form

(defparameter *gauss-nodes*
  (let ((r (/ (sqrt 3d0) 6)))
    `(((1/2 . 1)) ((,(- 1/2 r) . 1/2) (,(+ 1/2 r) . 1/2))))
  "The nodes and weights of Gauss's rules with 1 and 2 nodes between 0 and 1.")

(defun %kraus-map (parts propagator order from length state)
  "The formula of the head of this file at ORDER, from the STATE at the time FROM, over LENGTH."
  (let* ((end (+ from length)) (whole (funcall propagator from end)) (result (product whole state (adjoint whole))))
    (when (plusp order)
      (loop for (node . weight) in (nth (1- (ceiling order 2)) *gauss-nodes*)
            for time = (+ from (* node length))
            for inner = (%kraus-map parts propagator (1- order) from (* node length) state)
            for jumped = (%add-jumps parts time (zero-like state) 1 inner (zero-like state))
            for rest = (funcall propagator time end)
            do (add-product result (* weight length) (product rest jumped) (adjoint rest))))
    result))

(defun %with-trace (matrix trace)
  "MATRIX, its own adjoint up to rounding, scaled to TRACE."
  (let ((own (scaled 1/2 (add-adjoint matrix))))
    (scaled (/ trace (realpart (matrix-trace own))) own)))

;;; ------------------------------------------------------------------
;;; Steps whose length adapts by halving

(defun %adapted (advance order low high state steps tolerance step-limit)
  "The state at HIGH, from STATE at LOW.  ADVANCE is a function of a time, a length and a state, that makes a step of ORDER.  With
STEPS there are so many equal steps.  Otherwise each step is made again as two halves, which are kept when the difference says that
their error is no more than their share of TOLERANCE, and the step is halved when it isn't.  All lengths are HIGH - LOW over a power of 2."
  (if steps
      (loop with length = (/ (- high low) steps)
            for k below steps
            do (setf state (funcall advance (+ low (* k length)) length state))
            finally (return state))
      (loop with whole = (- high low) with level = 1 with place = 0 with count = 0
            while (< place (expt 2 level))
            do (let* ((length (/ whole (expt 2 level))) (from (+ low (* place length)))
                      (once (funcall advance from length state))
                      (twice (funcall advance (+ from (/ length 2)) (/ length 2) (funcall advance from (/ length 2) state)))
                      (error (/ (largest-entry (combination '(1 -1) (list once twice))) (1- (expt 2 order))))
                      (share (/ tolerance (expt 2 level))))
                 (when (> (incf count) step-limit)
                   (error 'step-limit-reached :time from :steps step-limit))
                 (cond ((<= error share)
                        (setf state twice)
                        (incf place)
                        ;; a step twice as long has 2^(ORDER + 1) times the error, and twice the share
                        (when (and (evenp place) (plusp level) (<= (* error (expt 2 order) 4) share))
                          (setf place (/ place 2) level (1- level))))
                       (t (setf level (1+ level) place (* 2 place)))))
            finally (return state))))

(defun %in-parts (generator state start times report follow)
  "Call REPORT with the number of each of TIMES and the state then.  FOLLOW is a function of two times that no breakpoint of GENERATOR
divides, and the state at the first, which returns that at the second."
  (loop with now = (%double start)
        for time in times
        for number from 0
        do (when (> time now)
             (loop for (low . high) in (%parts-of-time generator now time)
                   do (setf state (funcall follow low high state)))
             (setf now time))
           (funcall report number state)))

(defun %by-kraus-steps (operator generator state start times report order steps tolerance step-limit)
  "Follow STATE by the steps in Kraus form of ORDER."
  (%check-lindblad operator generator)
  (let* ((propagator (%propagator-maker generator (%scheme operator (if (> order 2) :two-exponentials :one-exponential)
                                                           (evolution-generator-time-dependence generator))))
         (parts (%lindblad-parts generator nil)) (state (dense-of state)) (trace (realpart (matrix-trace state))))
    (%in-parts generator state start times report
               (lambda (low high state)
                 (%adapted (lambda (from length state) (%with-trace (%kraus-map parts propagator order from length state) trace))
                           order low high state steps tolerance step-limit)))))

;;; ------------------------------------------------------------------
;;; The action of an exponential

(defgeneric %mixed-action (generator times weights)
  (:documentation "The action of the sum of WEIGHTS times GENERATOR at TIMES, for EXPONENTIAL-ACTION, and as the second value true
when it is a generator of channels or none was promised.")
  (:method ((generator evolution-generator) times weights)
    "One after the other."
    (let ((action (%action generator nil)))
      (values (lambda (target state)
                (loop for time in times for weight in weights
                      do (add-scaled target weight (funcall action time (zero-like state) state)))
                target)
              t)))
  (:method ((generator lindblad-generator) times weights)
    "With the coefficients and rates mixed first, so that it takes no longer than the action at one time."
    (let ((parts (%lindblad-parts generator nil)) (size (evolution-generator-dimension generator)))
      (flet ((mixed (value) (loop for time in times for weight in weights sum (* weight (funcall value time)))))
        (let* ((rates (loop for (rate) in (lindblad-parts-jumps parts)
                            collect (let ((rate rate)) (mixed (lambda (time) (%rate-at rate time))))))
               (own (make-lindblad-parts
                     :constant (sparse-of (combination
                                           (cons (reduce #'+ weights)
                                                 (loop for (function) in (lindblad-parts-varying parts)
                                                       collect (let ((function function)) (mixed (lambda (time) (%coefficient-at function time))))))
                                           (cons (lindblad-parts-constant parts) (mapcar #'cdr (lindblad-parts-varying parts)))))
                     :jumps (loop for rate in rates for (nil l adjoint) in (lindblad-parts-jumps parts) collect (list rate l adjoint))))
               (hermitian (%hermitian-parts-action own size)) (any (%parts-action own size nil)))
          (values (lambda (target state)
                    (if (zerop (asymmetry state)) (funcall hermitian 0 target state) (funcall any 0 target state)))
                  (notany #'minusp rates)))))))

(defun %by-actions (operator generator state start times report steps tolerance step-limit)
  "Follow STATE by the exponentials of evolution.lisp with two factors, each by its action."
  (let ((scheme (%scheme operator :two-exponentials (evolution-generator-time-dependence generator))) (count 0))
    (labels ((act (time length state tolerance nodes row)
               (multiple-value-bind (action holds)
                   (%mixed-action generator (loop for node in nodes collect (+ time (* node length))) row)
                 (and holds
                      (multiple-value-bind (state applications)
                          (exponential-action action state length :tolerance tolerance :limit (- step-limit count))
                        (unless state (error 'step-limit-reached :operator operator :time time :steps step-limit))
                        (incf count applications)
                        state))))
             (advance (time length state tolerance)
               (or (loop with new = state
                         for row in (second scheme)
                         do (setf new (act time length new tolerance (first scheme) row))
                         while new
                         finally (return new))
                   ;; a mixture with a negative rate: the exponential at the middle
                   (act time length state tolerance '(1/2) '(1)))))
      (%in-parts generator (dense-of state) start times report
                 (lambda (low high state)
                   (if (eq :smooth (evolution-generator-time-dependence generator))
                       (let ((whole (- high low)))
                         (%adapted (lambda (time length state) (advance time length state (* 1/10 tolerance (/ length whole))))
                                   4 low high state steps tolerance step-limit))
                       (advance low (- high low) state tolerance)))))))

;;; ------------------------------------------------------------------
;;; Steady states by iteration
;;;
;;; Let R be the state that is a multiple of the identity.  The S with L(S) - R tr(S) = -R has the trace 1, since L(S) has the
;;; trace 0, and so it is the steady state.  This linear system is solved in a Krylov space.  That takes few steps only when the map
;;; is close to the identity, so it is solved for Y with S = P(Y), where P undoes most of L: the part K S + S K* without the jumps.
;;; The map that is left, jumps after P, is close to the one from a state to the next after a jump.
;;;
;;; P solves K X + X K* - A X = Y, with a small A since K can have the eigenvalue 0 in a dark state.  With K' = K - A / 2 and any P > 0 let
;;; C = (K' - P)^-1 (K' + P).  Then X = C X C* - 2 P (K' - P)^-1 Y (K' - P)^-1*, a series that needs only the powers C, C^2, C^4 and so
;;; on (R. A. Smith 1968, SIAM J. Appl. Math. 16, 198).  They are computed once.  P needn't be exact, since the residual is that of L.

(defgeneric %loss-matrix (generator time)
  (:documentation "The dense matrix K for which GENERATOR at TIME takes S to K S + S K* and terms that act on both sides of S.")
  (:method ((generator evolution-generator) time)
    "None is known."
    (declare (ignore time))
    (error 'unsupported-generator :operator 'steady-state-by-iteration :generator generator
                                  :reason "it isn't in Lindblad form, so there is no part without jumps to begin from")))

(defmethod %loss-matrix ((generator lindblad-generator) time)
  "-i H less half of the rates times L* L."
  (%effective-exponent (%lindblad-parts generator nil) (list time) '(1) (evolution-generator-dimension generator)))

(defun %loss-inverse (loss)
  "A function that solves K X + X K* - A X = Y for X, about, for K = LOSS, its largest column sum N and A = N / 5000."
  (let* ((size (matrix-rows loss)) (one (identity-matrix size)) (scale (one-norm loss)) (p (/ scale 8))
         (inverse (solve (factorise (combination (list 1 (- (+ p (/ scale 10000)))) (list loss one)) :tolerance 0) (dense-of one)))
         (powers (loop for power = (product inverse (combination (list 1 (- p (/ scale 10000))) (list loss one))) then (product power power)
                       repeat 40
                       while (> (frobenius-norm power) 1d-2)
                       collect (cons power (adjoint power)))))
    (lambda (y)
      (let ((x (scaled (* -2 p) (product inverse y (adjoint inverse)))))
        (loop for (power . adjoint) in powers do (add-scaled x 1 (product power x adjoint)))
        x))))

(defun %iterate-from-losses (generator loss changed goal dimension limit)
  "A matrix of the trace 1 that GENERATOR takes to about 0, and how often it was applied.  LOSS is its part without jumps, CHANGED the
function that applies it, and GOAL the largest rate to be left."
  (let* ((size (evolution-generator-dimension generator)) (mixed (dense-of (floating (scaled (/ size) (identity-matrix size))))))
    (if (zerop (one-norm loss))
        ;; nothing happens, so any state is steady
        (values mixed 0)
        (let ((inverse (%loss-inverse loss)))
          ;; the right side is a better start than nothing at all, which would have no trace
          (multiple-value-bind (solution residual count)
              (solve-by-iteration (lambda (target y)
                                    (declare (ignore target))
                                    (let ((x (funcall inverse y)))
                                      (add-scaled (funcall changed x) (- (matrix-trace x)) mixed)))
                                  (scaled -1 mixed) (scaled -1 mixed)
                                  ;; the goal is for the norm of L(S), and the solver's for a part of that of MIXED
                                  :tolerance (* goal (sqrt size) 1/2) :dimension dimension :limit limit)
            (declare (ignore residual))
            (values (%with-trace (funcall inverse solution) 1) count))))))

(defun %iterate-from-nothing (generator loss time goal limit)
  "The same by products of GENERATOR and states alone, or NIL when they don't lead there soon, or aren't likely to.  They do for systems of many
small parts that all lose something, whose factors would be nearly full, and hardly for a ladder of levels, whose factors are small."
  (let* ((size (matrix-rows loss)) (jumps (%jumps-at generator time)) (sparse (sparse-of loss)))
    (when (and (>= size 8) (<= (* 1/4 size) (widest-front (cons sparse (mapcar #'second jumps)))))
      (let ((map (sliced-map size sparse jumps)))
        (when map (stabilised-steady-state map size (one-norm loss) (/ goal 2) limit))))))

(defun %iterate-from-factors (generator time goal dimension limit)
  "The same by incomplete factors of the sparse matrix of GENERATOR, or NIL when they need more memory than DIMENSION states, or
don't exist.

A state of D levels has 2 D^2 floats, or 16 D^2 bytes.  A number of a factor has 12, and there are two factors, each with room for
up to twice of what it holds.  A number on the way to the matrix has 40."
  (let* ((size (evolution-generator-dimension generator)) (bytes (* 16 size size dimension))
         (map (%hermitian-map generator time (floor bytes 40))))
    (when map
      (let* ((norm (map-norm map)) (traced (traced-map map norm)) (inverse (approximate-inverse traced :most (floor bytes 24)))
             (unit (zero-matrix size size)))
        (when inverse
          (add-product unit norm (unit-column size 0) (transposed (unit-column size 0)))
          (multiple-value-bind (solution residual count)
              (solve-by-iteration (lambda (target y)
                                    (declare (ignore target))
                                    (map-image traced (funcall inverse y)))
                                  unit unit
                                  ;; the first entry of L(S) is the sum of the others on the diagonal
                                  :tolerance (/ goal norm (1+ (sqrt size))) :dimension (min 30 dimension) :limit limit)
            (declare (ignore residual))
            (values (%with-trace (funcall inverse solution) 1) count)))))))

(defun steady-state-by-iteration (generator &key (time nil) (tolerance 1d-10) (dimension 100) (limit 5000))
  "A steady state of GENERATOR, in Lindblad form, for systems that are too large for STEADY-STATE: a density matrix as a fresh array, in
floats.  The second value is the Frobenius norm of the rate at which it still changes, and the third how often the generator was applied.

The memory is that of about DIMENSION + 30 states.  A symmetry can leave few numbers of a state for which the state with everything in the
first level matters.  Then a steady state comes from these alone, by a direct solution.  A system of many small parts, as a chain of spins, usually needs nothing but
applications of the generator, and nine states.  Otherwise, when sparse factors of the generator fit into the memory, with their small numbers
left out, a few applications are enough.  And otherwise it starts from what the losses alone do to a state, which takes more of them.

It stops when the second value is
TOLERANCE times the largest column sum of the Hamiltonian and the losses, or signals a NOT-CONVERGED when LIMIT applications didn't lead
there, or when they make no more progress.  A larger DIMENSION helps then.  It doesn't check whether this is the only steady state,
and where there are several, which one it finds may differ between versions.
A generator that changes in time is taken as it is at TIME."
  (without-underflow
    (%check-generator 'steady-state-by-iteration generator)
    (%check-real 'steady-state-by-iteration 'tolerance tolerance :above 0)
    (%check-count 'steady-state-by-iteration 'dimension dimension)
    (%check-count 'steady-state-by-iteration 'limit limit)
    (%check-steady-time 'steady-state-by-iteration generator time)
    (let* ((time (or time 0)) (loss (%loss-matrix generator time)) (size (matrix-rows loss))
           (action (%action generator nil)) (goal (* tolerance (one-norm loss))) (steps 0) (rate nil))
      (flet ((changed (state) (funcall action time (zero-matrix size size) state)))
        (dolist (way (list (lambda () (values (reached-steady-matrix loss (%jumps-at generator time)) 1))
                           (lambda ()
                             (multiple-value-bind (state count) (%iterate-from-nothing generator loss time goal limit)
                               ;; steps that led nowhere count too
                               (when (and count (null state)) (incf steps count))
                               (values state count)))
                           (lambda () (%iterate-from-factors generator time goal dimension limit))
                           (lambda () (%iterate-from-losses generator loss #'changed goal dimension (max 1 (- limit steps)))))
                     (error 'not-converged :operator 'steady-state-by-iteration :residual rate :tolerance goal :steps steps))
          (multiple-value-bind (state count) (funcall way)
            (when state
              (incf steps count)
              (setf rate (frobenius-norm (changed state)))
              (when (<= rate goal) (return (values (array-of state) rate steps))))))))))
