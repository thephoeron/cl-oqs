;;;; tests/evolution.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

;;; ------------------------------------------------------------------
;;; Systems with known solutions

(defparameter *lower* #2A((0 1) (0 0))
  "The operator that takes the upper level of a qubit to the lower.")

(defparameter *upper* #2A((0 0) (0 1))
  "The projection on the upper level of a qubit.")

(defparameter *lower-adjoint* #2A((0 0) (1 0))
  "What takes an atom from its lower level to its upper one.")

(defun driven-atom (rabi &optional (decay 1))
  "A qubit driven on resonance at the frequency RABI, which decays at the rate DECAY."
  (make-lindblad-generator (plain-sum (/ rabi 2) (pauli-operator :x)) (list (cons decay *lower*))))

(defun driven-atom-population (rabi decay time)
  "The population of the upper level at TIME of a DRIVEN-ATOM that starts in the lower (Torrey's
solution on resonance), for RABI above DECAY / 4."
  (let ((k (sqrt (- (* rabi rabi) (/ (* decay decay) 16d0)))))
    (* (/ (* rabi rabi) (+ (* 2 rabi rabi) (* decay decay)))
       (- 1 (* (exp (* -3/4 decay time))
               (+ (cos (* k time)) (* (/ (* 3 decay) (* 4 k)) (sin (* k time)))))))))

(defun driven-cavity (levels detuning drive loss)
  "A cavity with LEVELS levels, DETUNING, a coherent DRIVE and the LOSS rate of its energy."
  (let* ((space (make-oscillator levels)) (a (lowering-operator space)))
    (make-lindblad-generator (plain-sum detuning (number-operator space) drive a drive (plain-adjoint a))
                             (list (cons loss a)))))

(defun driven-cavity-amplitude (detuning drive loss time)
  "The amplitude at TIME of the coherent state that a DRIVEN-CAVITY is in when it starts empty."
  (let ((rate (complex (/ loss 2d0) detuning)))
    (* (/ (* #C(0 -1) drive) rate) (- 1 (exp (- (* rate time)))))))

(defun choi-of (matrix size)
  "The Choi matrix of the map on states of SIZE levels with MATRIX."
  (table (* size size) (* size size)
         (lambda (r c)
           (multiple-value-bind (k i) (floor r size)
             (multiple-value-bind (l j) (floor c size)
               (aref matrix (+ (* k size) l) (+ (* i size) j)))))))

(defun least-choi-eigenvalue (matrix size)
  "The least eigenvalue of the Choi matrix of the map with MATRIX."
  (first (cl-oqs/matrices:hermitian-eigen (cl-oqs/matrices:matrix-of (choi-of matrix size)))))

(defparameter *methods* '(:runge-kutta :exponential :one-exponential :two-exponentials :three-exponentials)
  "Every method of EVOLVE.")

;;; ------------------------------------------------------------------
;;; Evolution of states

(deftest decay-and-dephasing
    (:suite evolution :trials 10 :claim "Under decay and dephasing the upper level empties and the coherence fades as the closed forms say, by every method")
  (with-factors ((decay (floats 0d0 2d0)) (dephasing (floats 0d0 2d0)) (turn (floats -3d0 3d0)))
    (let ((g (make-lindblad-generator (plain-sum turn *upper*)
                                      (list (cons decay *lower*) (cons dephasing *upper*))))
          (start #2A((1/4 #C(1/5 1/10)) (#C(1/5 -1/10) 3/4)))
          (times '(0 1/2 1 3)))
      (dolist (method *methods*)
        (loop for state in (evolve g start times :method method :tolerance 1d-10)
              for time in times
              for left = (* 3/4 (exp (- (* decay time))))
              for coherence = (* #C(1/5 1/10) (exp (* time (complex (* -1/2 (+ decay dephasing)) turn))))
              do (expect (close-p state (table 2 2 (lambda (i j)
                                                     (cond ((/= i j) (if (< i j) coherence (conjugate coherence)))
                                                           ((= i 1) left)
                                                           (t (- 1 left)))))
                                  1d-9)))))))

(deftest a-driven-atom
    (:suite evolution :trials 5 :claim "A driven atom that decays follows Torrey's closed form")
  (with-factors ((rabi (floats 0.5d0 6d0)) (decay (floats 0.1d0 1.5d0)))
    (let* ((times (loop for k from 1 to 10 collect (/ k 2)))
           (g (driven-atom rabi decay)))
      (dolist (method '(:runge-kutta :exponential))
        (let ((means (evolve-means g #(1 0) times (list *upper* *lower*) :method method :tolerance 1d-10)))
          (loop for time in times
                for row from 0
                do (expect (close-p (driven-atom-population rabi decay time) (aref means row 0) 1d-8))))))))

(deftest a-driven-cavity
    (:suite evolution :trials 4 :claim "A damped driven cavity that starts empty stays in a coherent state, whose amplitude has the closed form")
  (with-factors ((detuning (floats -2d0 2d0)) (loss (floats 0.2d0 2d0)))
    (let ((times '(1/2 2 5)) (space (make-oscillator 14)))
      (loop for state in (evolve (driven-cavity 14 detuning 1/4 loss) (basis-vector space 0) times :tolerance 1d-10)
            for time in times
            do (expect (close-p state (density-operator (coherent-vector space (driven-cavity-amplitude detuning 1/4 loss time)))
                                1d-7))))))

(deftest closed-systems
    (:suite evolution :trials 20 :claim "Without jumps a state S turns into U S U*, with U the exponential of -i H t")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (n (+ 2 (prng-below prng 3)))
           (h (drawn-hermitian prng n)) (state (drawn-state prng n)) (g (make-lindblad-generator h nil))
           (time 7/10)
           (u (back (cl-oqs/matrices:exponential (dense (plain-sum (* #C(0 -1) time) h))))))
      (dolist (method '(:runge-kutta :exponential))
        (expect (close-p (first (evolve g state (list time) :method method :tolerance 1d-10))
                         (plain-product u state (plain-adjoint u)) 1d-8))))))

(defun pulse (time)
  "A smooth pulse around the time 1."
  (* 3 (exp (- (expt (* 2 (- time 1)) 2)))))

(defun pulsed-atom (&optional (rate 1/5))
  "A detuned qubit under a pulse, which decays and dephases at RATE, a number or a function of time."
  (make-lindblad-generator (list (cons 'pulse (pauli-operator :x))
                                 (cons (lambda (time) (- (* (- time 1) (pulse time)))) (pauli-operator :y))
                                 (plain-sum 1/2 (pauli-operator :z)))
                           (list (cons rate *lower*) (cons rate *upper*))))

(deftest methods-agree-on-a-pulse
    (:suite evolution :claim "Under a smooth pulse all methods reach the same states, each within its tolerance, at every time and from any start")
  (let* ((g (pulsed-atom)) (times '(1/3 1 2)) (start #2A((1 0) (0 0)))
         (fine (evolve g start times :tolerance 1d-12)))
    (dolist (method *methods*)
      (loop for state in (evolve g start times :method method :tolerance 1d-7)
            for expected in fine
            do (expect (close-p state expected 2d-6) (format nil "~S" method))))
    (expect (close-p (first (evolve g (second fine) '(2) :start 1 :tolerance 1d-12)) (third fine) 1d-10))))

(deftest generators-of-any-kind-evolve
    (:suite evolution :claim "A generator with nothing but an action evolves like the same one in Lindblad form")
  (let* ((h (plain-sum 1 (pauli-operator :x) 1/2 (pauli-operator :z))) (jumps (list (cons 1/3 *lower*)))
         (own (make-instance 'plain-generator :dimension 2 :hamiltonian h :jumps jumps))
         (g (make-lindblad-generator h jumps)))
    (dolist (method '(:runge-kutta :exponential))
      (expect (close-p (first (evolve own #(0 1) '(2) :method method :tolerance 1d-10))
                       (first (evolve g #(0 1) '(2) :tolerance 1d-10)) 1d-8)))
    (expect (close-p (steady-state own) (steady-state g) 1d-12))))

(deftest pieces-need-one-exponential-each
    (:suite evolution :claim "A generator that is constant between breakpoints takes one exponential for each part, which is right to rounding, and is never asked for its value at a breakpoint")
  (let* ((asked '())
         (g (make-lindblad-generator
             (list (cons (lambda (time) (push time asked) (cond ((< time 1) 1) ((< time 2) -3) (t 1/2))) (pauli-operator :x))
                   (pauli-operator :z))
             (list (cons 1/2 *lower*)) :breakpoints '(1 2) :piecewise-constant t))
         (parts (loop for value in '(1 -3 1/2)
                      collect (evolution-matrix (make-lindblad-generator (plain-sum value (pauli-operator :x) 1 (pauli-operator :z))
                                                                         (list (cons 1/2 *lower*)))
                                                0 1)))
         (expected (plain-product (third parts) (second parts) (first parts))))
    (expect (close-p (evolution-matrix g 0 3) expected 1d-13))
    (expect-equal 3 (length asked))
    (expect (close-p (evolution-matrix g 0 3 :method :two-exponentials :steps 1) expected 1d-13))
    (expect-equal 6 (length asked))
    ;; breakpoints outside the time that is asked for don't matter
    (expect (close-p (evolution-matrix g 1/4 3/4) (evolution-matrix (make-lindblad-generator
                                                                      (operator-combination '(1 1) (list (pauli-operator :x) (pauli-operator :z)))
                                                                      (list (cons 1/2 *lower*)))
                                                                     0 1/2)
                     1d-13))
    (setf asked '())
    (expect (close-p (as-row (first (evolve g #(1 0) '(3) :tolerance 1d-11)))
                     (plain-product expected (as-row #2A((1 0) (0 0)))) 1d-9))
    (expect (notany #'integerp (mapcar #'rational asked)))))

(deftest a-kink-needs-a-breakpoint
    (:suite evolution :claim "A drive that jumps inside a step spoils the result, and a breakpoint at the jump repairs it")
  (flet ((error-with (breakpoints)
           (let ((g (make-lindblad-generator (cons (lambda (time) (if (< time 0.7d0) 0 2)) (pauli-operator :x)) nil :breakpoints breakpoints)))
             (distance (evolution-matrix g 0 1 :steps 5)
                       (evolution-matrix (make-lindblad-generator (plain-sum 2 (pauli-operator :x)) nil) 0.7d0 1)))))
    (expect (> (error-with '()) 1d-2))
    (expect (< (error-with '(0.7d0)) 1d-13))))

;;; ------------------------------------------------------------------
;;; Exponentials

(defun orders (generator method fine)
  "The orders seen when METHOD takes 16, 32 and 64 steps for the matrix of GENERATOR over 2 units of
time, whose matrix is FINE."
  (let ((errors (loop for steps in '(16 32 64)
                      collect (distance (evolution-matrix generator 0 2 :method method :steps steps) fine))))
    (loop for (a b) on errors while b collect (/ (log (/ a b)) (log 2d0)))))

(deftest exponentials-have-their-order
    (:suite evolution :claim "Halving the step divides the error by 4 with one exponential, and by 16 with two or three")
  (let* ((g (pulsed-atom)) (fine (evolution-matrix g 0 2 :steps 600)))
    (loop for (method order) in '((:one-exponential 2) (:two-exponentials 4) (:three-exponentials 4))
          for seen = (orders g method fine)
          do (observe method seen)
             (expect (every (lambda (value) (< (abs (- value order)) 0.35d0)) seen) (format nil "~S" method)))
    (expect (equalp (evolution-matrix g 0 2 :steps 7) (evolution-matrix g 0 2 :steps 7 :method :three-exponentials)))))

(deftest maps-are-channels
    (:suite evolution :trials 6 :claim "The map of a pulse keeps the trace and has no negative Choi eigenvalue beyond rounding, however few the steps, for constant rates and for rates that change")
  (with-factors ((method (one-of '(:one-exponential :two-exponentials :three-exponentials))) (steps (integers 1 6))
                 (small (one-of '(1/5 1/100000))) (changing (booleans)))
    (let* ((rate (if changing (lambda (time) (* small (expt (sin (* 5 time)) 2))) small))
           (map (evolution-matrix (pulsed-atom rate) 0 2 :method method :steps steps)))
      (observe :least (least-choi-eigenvalue map 2))
      (expect (> (least-choi-eigenvalue map 2) -1d-14))
      (dotimes (j 4)
        (expect (close-p (+ (aref map 0 j) (aref map 3 j)) (if (member j '(0 3)) 1 0) 1d-13))))))

(defun narrow-rate (time)
  "A rate that is there only for a tenth of a unit around the time 1."
  (* 5 (exp (- (expt (* 12 (- time 1)) 2)))))

(defun hasty-atom ()
  "A qubit that turns fast while it decays at the NARROW-RATE."
  (make-lindblad-generator (plain-sum 2 (pauli-operator :x) 1 (pauli-operator :z)) (list (cons 'narrow-rate *lower*))))

(deftest rates-that-nearly-vanish
    (:suite evolution :claim "Near a zero of a rate the combined rates of a step fail their check, but the step is still a channel, so the order stays 4; and rates that stay within a factor of 2 never fail it")
  (flet ((scheme (method) (cl-oqs::%scheme 'evolution-matrix method :smooth))
         (failures (generator scheme steps)
           (loop with length = (/ 2d0 steps)
                 for i below steps
                 count (not (cl-oqs::%rates-hold-p generator (loop for node in (first scheme) collect (* length (+ i node)))
                                                   (second scheme))))))
    (let ((zero (pulsed-atom (lambda (time) (expt (- time 0.95d0) 2))))
          (mild (pulsed-atom (lambda (time) (+ 3/2 (* 1/2 (sin time)))))))
      (dolist (method '(:two-exponentials :three-exponentials))
        (expect (plusp (loop for steps in '(4 8 16 32) sum (failures zero (scheme method) steps))))
        (expect-equal 0 (loop for steps in '(1 4 8 16 32) sum (failures mild (scheme method) steps))))
      (expect-equal 0 (loop for steps in '(4 8 16 32)
                            sum (nth-value 1 (cl-oqs::%map-in-steps zero 0d0 2d0 (scheme :three-exponentials) steps))))
      (expect (every (lambda (order) (< 3.6d0 order 4.6d0))
                     (orders zero :three-exponentials (evolution-matrix zero 0 2 :steps 600)))))))

(deftest steps-that-would-be-no-channels
    (:suite evolution :claim "When a rate comes and goes within a step, a step of order 4 isn't a channel: it is told by its Choi matrix, and the exponential at the middle is taken")
  (dolist (method '(:two-exponentials :three-exponentials))
    (let ((scheme (cl-oqs::%scheme 'evolution-matrix method :smooth)) (g (hasty-atom)) (substituted 0))
      (dolist (steps '(2 3 5 6))
        (multiple-value-bind (map count) (cl-oqs::%map-in-steps g 0d0 2d0 scheme steps)
          (incf substituted count)
          (expect (> (least-choi-eigenvalue (back map) 2) -1d-14))))
      (expect (plusp substituted))
      ;; the same steps without the check
      (expect (< (loop with length = (/ 2d0 5)
                       for i below 5
                       for map = (reduce (lambda (total factor) (plain-product factor total))
                                         (loop for row in (second scheme)
                                               collect (back (cl-oqs/matrices:exponential
                                                              (dense (apply #'plain-sum
                                                                            (loop for weight in row
                                                                                  for node in (first scheme)
                                                                                  append (list (* weight length)
                                                                                               (evolution-generator-matrix g (* length (+ i node)))))))))))
                       minimize (least-choi-eigenvalue map 2))
                 -1d-9)))))

(deftest steps-double-until-they-agree
    (:suite evolution :claim "Without a number of steps the matrix is within the tolerance asked for, and a limit on them is kept")
  (let* ((g (pulsed-atom)) (fine (evolution-matrix g 0 2 :steps 800)))
    (dolist (tolerance '(1d-3 1d-6 1d-9))
      (dolist (method '(:one-exponential :two-exponentials :exponential))
        (unless (and (eq method :one-exponential) (= tolerance 1d-9))
          (expect (close-p (evolution-matrix g 0 2 :tolerance tolerance :method method) fine tolerance)))))
    (let ((c (handler-case (evolution-matrix g 0 2 :tolerance 1d-14 :step-limit 16 :method :one-exponential) (step-limit-reached (c) c))))
      (expect-equal '(16 2d0) (list (step-limit-reached-steps c) (step-limit-reached-time c))))
    (expect (equalp (plain-identity 4) (evolution-matrix g 1 1)))))

;;; ------------------------------------------------------------------
;;; Steady states

(deftest known-steady-states
    (:suite evolution :trials 10 :claim "A driven atom's steady state is exact for rational input, with the known population, and the same in floats")
  (with-factors ((top (integers 1 9)) (bottom (integers 1 9)))
    (let* ((rabi (/ top bottom)) (state (steady-state (driven-atom rabi))))
      (expect-equal (/ (* rabi rabi) (1+ (* 2 rabi rabi))) (aref state 1 1))
      (expect-equal 1 (plain-trace state))
      (expect (same-p state (plain-adjoint state)))
      (expect (same-p (evolution-generator-action (driven-atom rabi) state) #2A((0 0) (0 0))))
      (multiple-value-bind (floating kept dropped) (steady-state (driven-atom (float rabi 1d0)))
        (expect (close-p floating state 1d-14))
        (expect (< dropped 1d-14 1d-3 kept)))
      (expect-equal '(nil nil) (rest (multiple-value-list (steady-state (driven-atom rabi))))))))

(deftest steady-means-steady
    (:suite evolution :trials 20 :claim "What STEADY-STATE gives doesn't change, is a state, and is where evolution ends up")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (n (+ 2 (prng-below prng 2)))
           (g (make-lindblad-generator (drawn-hermitian prng n)
                                       (list (cons 1 (drawn-array prng n n)) (cons 1/2 (drawn-array prng n n)))))
           (state (handler-case (steady-state g) (several-steady-states () nil))))
      (when state
        (expect (same-p (evolution-generator-action g state) (table n n (constantly 0))))
        (expect (state-positive-p state))
        (expect-equal 1 (plain-trace state))))))

(deftest long-times-reach-the-steady-state
    (:suite evolution :claim "A driven atom left alone for 60 lifetimes is in its steady state, by an exponential in one step")
  (expect (close-p (first (evolve (driven-atom 2) #(0 1) '(60) :method :exponential)) (steady-state (driven-atom 2)) 1d-12)))

(deftest more-than-one-steady-state
    (:suite evolution :claim "When several states are steady they are counted and none is picked, in rationals and in floats")
  (flet ((count-of (&rest arguments)
           (handler-case (progn (apply #'steady-state arguments) 1)
             (several-steady-states (c) (several-steady-states-count c)))))
    (let ((dephasing (list (cons 1 (pauli-operator :z)))))
      (expect-equal 2 (count-of (make-lindblad-generator nil dephasing)))
      (expect-equal 2 (count-of (make-lindblad-generator (plain-sum 0.3d0 (pauli-operator :z)) dephasing)))
      (expect-equal 4 (count-of (make-lindblad-generator #2A((0 0) (0 0)) nil)))
      (expect-equal 1 (count-of (make-lindblad-generator (pauli-operator :x) (append dephasing (list (cons 1 *lower*)))))))
    ;; when the terms cancel, what rounding leaves of them is no relaxation
    (expect-equal 4 (count-of (make-lindblad-generator (plain-sum 1/7 (plain-identity 2)) (list (cons 0.3d0 (plain-sum #C(0.1d0 0.7d0) (plain-identity 2)))))))
    (expect-equal 4 (count-of (make-lindblad-generator nil (loop for k from 1 to 3 collect (cons (* k 0.7d0) (plain-sum (complex (* k 1.1d0) 0.9d0) (plain-identity 2)))))))
    (expect (= 1 (aref (steady-state (make-lindblad-generator nil (list (cons 0.3d0 #2A((#C(0.7d0 0.1d0))))))) 0 0)))
    ;; relaxation at 1e-9 is slow but there; a tolerance above it takes it for none
    (let ((slow (make-lindblad-generator nil (list (cons 1d0 (pauli-operator :z)) (cons 1d-9 *lower*)))))
      (expect-equal 1 (count-of slow))
      (expect-equal 2 (count-of slow :tolerance 1d-6))
      (let ((c (handler-case (steady-state slow :tolerance 1d-6) (several-steady-states (c) c))))
        (expect (< (several-steady-states-largest-dropped c) 2d-9 1d0 (several-steady-states-smallest-kept c)))))))

(defclass leaky-generator (evolution-generator)
  ()
  (:documentation "A generator that only takes away."))

(defmethod evolution-generator-action ((generator leaky-generator) state &optional (time 0))
  "Minus STATE."
  (declare (ignore time))
  (plain-sum -1 state))

(defclass turning-generator (evolution-generator)
  ()
  (:documentation "A generator that leaves only a matrix of trace 0 as it is."))

(defmethod evolution-generator-action ((generator turning-generator) state &optional (time 0))
  "Minus STATE, but for its part along Pauli's Z."
  (declare (ignore time))
  (plain-sum -1 state (/ (- (aref state 0 0) (aref state 1 1)) 2) (pauli-operator :z)))

(deftest no-steady-state-at-all
    (:suite evolution :claim "A generator that loses the trace has no steady state, and one whose only fixed matrix has the trace 0 has none either")
  (let ((c (handler-case (steady-state (make-instance 'leaky-generator :dimension 2)) (no-steady-state (c) c))))
    (expect-equal 1d0 (no-steady-state-smallest-kept c)))
  (expect-signals no-steady-state (steady-state (make-instance 'turning-generator :dimension 2))))

(deftest steady-states-in-time
    (:suite evolution :claim "A generator that changes has a steady state only at a time that is given")
  (let ((g (make-lindblad-generator (cons (lambda (time) (/ time 2)) (pauli-operator :x)) (list (cons 1 *lower*)))))
    (expect (close-p (steady-state g :time 3) (steady-state (driven-atom 3)) 1d-13))
    (expect-signals argument-error (steady-state g)))
  (let ((g (make-lindblad-generator (pauli-operator :x) (list (cons (lambda (time) time) *lower*)))))
    (expect (close-p (steady-state g :time 3) (steady-state (make-lindblad-generator (pauli-operator :x) (list (cons 3 *lower*)))) 1d-13))))

;;; ------------------------------------------------------------------
;;; Positivity and refusals

(deftest positive-states
    (:suite evolution :claim "Positivity is decided exactly in rationals and to the tolerance in floats")
  (expect-values '(t nil) (state-positive-p #2A((1/2 1/2) (1/2 1/2))))
  (expect-values '(nil nil) (state-positive-p #2A((1/2 1/2) (1/2 499999999999999/1000000000000000))))
  (multiple-value-bind (positive least) (state-positive-p #2A((0.5d0 0.6d0) (0.6d0 0.5d0)))
    (expect-equal nil positive)
    (expect (close-p -0.1d0 least 1d-15)))
  (expect (state-positive-p #2A((1 0) (0 -1d-13))))
  (expect (not (state-positive-p #2A((1 0) (0 -1d-13)) :tolerance 1d-14)))
  (expect-signals not-hermitian (state-positive-p #2A((1 1) (0 1)))))

(deftest evolution-refuses-nonsense
    (:suite evolution :claim "Times that fall, unknown methods and other arguments that make no sense are refused by name")
  (let ((g (driven-atom 1)))
    (macrolet ((refused (name &rest forms)
                 `(progn ,@(loop for form in forms
                                 collect `(let ((c (handler-case ,form (argument-error (c) c))))
                                            (expect-equal '(,(first form) ,name)
                                                          (list (oqs-condition-operator c) (argument-error-name c))))))))
      (refused cl-oqs::times (evolve g #(1 0) '(2 1)) (evolve g #(1 0) '()) (evolve g #(1 0) '(1 :later)) (evolve g #(1 0) 1)
               (evolve g #(1 0) '(1) :start 2) (evolve-means g #(1 0) 3 '()) (evolution-matrix g 1 0))
      (refused cl-oqs::start (evolve g #(1 0) '(1) :start nil))
      (refused cl-oqs::method (evolve g #(1 0) '(1) :method :euler) (evolution-matrix g 0 1 :method :runge-kutta))
      (refused cl-oqs::tolerance (evolve g #(1 0) '(1) :tolerance 0) (steady-state g :tolerance -1) (state-positive-p #2A((1)) :tolerance nil))
      (refused cl-oqs::steps (evolution-matrix g 0 1 :steps 0))
      (refused cl-oqs::step-limit (evolve g #(1 0) '(1) :step-limit 1/2))
      (refused cl-oqs::generator (evolve 3 #(1 0) '(1)) (steady-state nil) (evolve-means 3 #(1 0) '(1) '()) (evolution-matrix 3 0 1))
      (refused cl-oqs::observables (evolve-means g #(1 0) '(1) (list 3)) (evolve-means g #(1 0) '(1) #2A((1))))
      (refused cl-oqs::state (evolve g 3 '(1)) (evolve g #2A((1 0)) '(1)) (evolve g #() '(1)) (state-positive-p 3))
      (refused cl-oqs::time (steady-state g :time "now")))
    (expect-signals dimension-mismatch (evolve g #(1 0 0) '(1)))
    (expect-signals not-hermitian (evolve g #2A((1 1) (0 0)) '(1)))
    (expect-signals step-limit-reached (evolve g #(1 0) '(100) :method :runge-kutta :step-limit 5))
    (expect-equal '(1 0) (array-dimensions (evolve-means g #(1 0) '(1) '())))))

(deftest means-are-those-of-the-states
    (:suite evolution :trials 5 :claim "EVOLVE-MEANS has the means of the states that EVOLVE gives, real for a Hermitian observable and complex for others")
  (with-factors ((seed (integers 0 *seeds*)) (method (one-of '(:runge-kutta :exponential))))
    (let* ((prng (make-prng seed)) (g (driven-atom 2)) (times '(0 1 3/2))
           ;; the entries that are drawn have small denominators, so the second is never Hermitian
           (observables (list (drawn-hermitian prng 2) (plain-sum 1 (drawn-array prng 2 2) #C(0 1/101) (plain-identity 2))))
           (means (evolve-means g #(3/5 4/5) times observables :method method)))
      (loop for state in (evolve g #(3/5 4/5) times :method method)
            for row from 0
            do (loop for observable in observables
                     for column from 0
                     do (expect (close-p (expectation observable state) (aref means row column) 1d-13))))
      (expect-equal '(double-float t) (list (type-of (aref means 1 0)) (complexp (aref means 1 1)))))))

(deftest rounding-stays-small
    (:suite evolution :claim "States stay their own adjoints over many steps, on a system whose largest jump rate would blow up the smallest departure from it")
  (let* ((n (number-operator (make-levels 24)))
         (g (make-lindblad-generator n (list (cons 1/10 n))))
         (state (first (evolve g (table 24 24 (constantly 1/24)) '(20) :tolerance 1d-6))))
    (expect (close-p state (plain-adjoint state) 1d-16))
    (expect (close-p state (table 24 24 (lambda (i j) (* 1/24 (exp (complex (- (float (expt (- i j) 2) 1d0)) (* -20d0 (- i j))))))) 1d-4))))

(deftest as-many-times-as-anyone-likes
    (:suite evolution :claim "A list of times can be longer than the most arguments of a call on some Lisps")
  (let ((means (evolve-means (driven-atom 1) #(1 0) (make-list 5000 :initial-element 0) (list (identity-operator (qubit))))))
    (expect-equal '(5000 1) (array-dimensions means))
    (expect (close-p 1 (aref means 4999 0)))))

(deftest numbers-too-small-for-a-double-float
    (:suite evolution :claim "A pulse whose tails are too small for a double-float, and a state that is gone, are 0 and no error on any Lisp")
  (let* ((g (pulsed-atom (lambda (time) (* 3 (exp (- (* 1000 (expt (- time 1) 2))))))))
         (gone (first (evolve (make-lindblad-generator nil (list (cons 1 *lower*))) #(0 1) '(720) :method :exponential))))
    (dolist (method '(:runge-kutta :exponential))
      (expect (close-p 1 (plain-trace (first (evolve g #(1 0) '(3) :method method :start -1))) 1d-9)))
    (expect (<= 0 (realpart (aref gone 1 1)) 1d-300))
    (expect (close-p 1 (trace-distance gone #2A((0 0) (0 1)))))
    ;; a^100 over the root of 100! for a tiny a, and its square
    (expect (close-p 1 (plain-trace (density-operator (coherent-vector (make-oscillator 100) 1d-9))) 1d-9))
    ;; the pulse is still to come
    (expect-equal 2 (length (trajectory-vectors (run-trajectory g #(1 0) '(0 1/2) :start -1))))))
