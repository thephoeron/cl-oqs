;;;; tests/channels.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

(defun mapped (kraus state)
  "The sum of W K S K* over KRAUS, conses (W . K) with arrays, for the array STATE."
  (apply #'plain-sum 0 state
         (loop for (weight . matrix) in kraus
               collect weight
               collect (plain-product matrix state (plain-adjoint matrix)))))

(defun weighted-square (kraus)
  "The sum of W K* K over KRAUS, conses (W . K) with arrays."
  (apply #'plain-sum (loop for (weight . matrix) in kraus
                           collect weight
                           collect (plain-product (plain-adjoint matrix) matrix))))

(defun drawn-kraus (prng size count &key floats)
  "COUNT conses of a drawn positive weight and a drawn matrix with SIZE rows."
  (loop repeat count
        collect (cons (let ((weight (/ (1+ (prng-below prng 20)) 7))) (if floats (float weight 1d0) weight))
                      (drawn-array prng size size :floats floats))))

(defun plain-choi (kraus size)
  "The sum over I and J of E(|I><J|) (x) |I><J| for the map with KRAUS."
  (apply #'plain-sum
         (loop for i below size
               append (loop for j below size
                            for unit = (table size size (lambda (a b) (if (and (= a i) (= b j)) 1 0)))
                            collect 1
                            collect (plain-kronecker (mapped kraus unit) unit)))))

(defun exactly-one-p (array)
  "True when ARRAY is the identity in rationals."
  (and (exact-number-p (aref array 0 0)) (same-p (plain-identity (rows array)) array)))

(deftest forms-of-a-channel
    (:suite channels :trials 30 :claim "The matrix, the Choi matrix and the Kraus matrices of a channel all are the map that made it, exactly in rationals")
  (with-factors ((seed (integers 0 *seeds*)) (size (integers 1 3)) (count (integers 1 4)) (floats (booleans)))
    (let* ((prng (make-prng seed))
           (kraus (drawn-kraus prng size count :floats floats))
           (channel (make-quantum-channel kraus))
           (state (drawn-state prng size :floats floats))
           (image (mapped kraus state)))
      (flet ((agree (a b) (if floats (close-p a b (* 1d-11 (max 1 (largest a)))) (same-p a b))))
        (expect-equal size (quantum-channel-dimension channel))
        (expect (agree image (apply-channel channel state)))
        (expect (agree (as-row image)
                       (plain-product (quantum-channel-matrix channel) (as-row state))))
        (expect (agree (plain-choi kraus size) (quantum-channel-choi channel)))
        (let ((again (quantum-channel-kraus channel)))
          (expect (agree image (mapped again state)))
          (expect (every (lambda (pair) (plusp (car pair))) again))
          (expect (<= (length again) (min count (* size size)))))
        (expect (eq (not floats) (and (search "exact" (princ-to-string channel)) t)))))))

(deftest what-is-negative-is-left-out
    (:suite channels :claim "The Kraus matrices of a map that isn't completely positive are those of its positive part: the transposition of a qubit's state has the Choi eigenvalues 1, 1, 1 and -1")
  (let ((transposition (make-instance 'quantum-channel :dimension 2
                                                       :matrix (call 'matrix-of #2A((1 0 0 0) (0 0 1 0) (0 1 0 0) (0 0 0 1))))))
    (expect-equal 3 (length (quantum-channel-kraus transposition)))))

(deftest channels-one-after-the-other
    (:suite channels :trials 20 :claim "COMPOSE-CHANNELS does the first one first")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed))
           (kraus (loop repeat 3 collect (drawn-kraus prng 2 2)))
           (channels (mapcar #'make-quantum-channel kraus))
           (state (drawn-state prng 2)))
      (expect (same-p (reduce (lambda (state kraus) (mapped kraus state)) kraus :initial-value state)
                      (apply-channel (apply #'compose-channels channels) state)))
      (expect (same-p (apply-channel (first channels) state)
                      (apply-channel (compose-channels (first channels)) state))))))

(deftest channel-of-an-evolution
    (:suite channels :claim "The channel of a decay is amplitude damping, that of a pulse agrees with the evolution of a state, and both have no negative Choi eigenvalue")
  (let* ((channel (evolution-channel (make-lindblad-generator nil (list (cons 2 *lower*))) 0 1/2))
         (left (exp -1d0)))
    (expect (close-p (table 2 2 (lambda (i j) (cond ((= i j 0) (- 1 (/ left 2)))
                                                    ((= i j) (/ left 2))
                                                    (t (/ (sqrt left) 2)))))
                     (apply-channel channel #2A((1/2 1/2) (1/2 1/2))) 1d-12))
    (expect-equal 2 (length (quantum-channel-kraus channel))))
  (let ((channel (evolution-channel (pulsed-atom) 0 6)))
    (expect (close-p (first (evolve (pulsed-atom) #(1 0) '(6) :tolerance 1d-11)) (apply-channel channel #(1 0)) 1d-8))
    (expect (> (least-choi-eigenvalue (quantum-channel-matrix channel) 2) -1d-14))
    (expect (close-p (plain-identity 2) (weighted-square (quantum-channel-kraus channel)) 1d-13))))

(deftest fidelities
    (:suite channels :claim "Fidelities with a gate have their closed forms: 1 for the gate itself, 1 - P for the process and 1 - 2 P / 3 on average when an X gate follows with the probability P, and 1/4 + 1/2 for one that loses a half")
  (let ((h (plain-sum (/ (sqrt 2d0)) #2A((1 1) (1 -1)))) (x #2A((0 1) (1 0))))
    (expect (close-p 1 (process-fidelity (make-quantum-channel (list (cons 1 h))) h) 1d-14))
    (expect (close-p 1 (average-fidelity (make-quantum-channel (list (cons 1 h))) h) 1d-14))
    (let ((noisy (make-quantum-channel (list (cons 4/5 #2A((1 0) (0 1))) (cons 1/5 x)))))
      (expect-equal 4/5 (process-fidelity noisy #2A((1 0) (0 1))) :description "exact when both are")
      (expect-equal 13/15 (average-fidelity noisy #2A((1 0) (0 1))))
      (expect-equal 1/5 (process-fidelity noisy x))
      ;; a gate as a channel is the same target
      (expect (close-p 1/5 (process-fidelity noisy (make-quantum-channel (list (cons 1 x)))) 1d-12)))
    (expect-equal 1/2 (average-fidelity (make-quantum-channel '((1/2 . #2A((1 0) (0 1))))) #2A((1 0) (0 1)))
                  :description "a channel that loses a half of the time")
    (expect-signals argument-error (average-fidelity (make-quantum-channel '((1 . #2A((1 0) (0 1))))) #2A((1 1) (0 1))))
    (expect-signals argument-error (average-fidelity (make-quantum-channel '((1 . #2A((1 0) (0 1))))) (make-quantum-channel '((1 . #2A((1 0) (0 1)))))))))

(deftest average-over-states
    (:suite channels :trials 10 :claim "AVERAGE-FIDELITY is the mean over the six eigenvectors of the Pauli matrices, which is the mean over all states of a qubit")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((kraus (drawn-kraus (make-prng seed) 2 2)) (gate #2A((3/5 #C(0 4/5)) (#C(0 4/5) 3/5)))
           (states (loop for (x y z) in '((1 0 0) (-1 0 0) (0 1 0) (0 -1 0) (0 0 1) (0 0 -1)) collect (mixed-qubit x y z))))
      (expect-equal (/ (loop for state in states
                             sum (realpart (plain-trace (plain-product gate state (plain-adjoint gate) (mapped kraus state)))))
                       6)
                    (average-fidelity (make-quantum-channel kraus) gate)))))

(defun drawn-channel (prng size)
  "The channel of an evolution under a drawn generator."
  (evolution-channel (make-lindblad-generator (drawn-hermitian prng size)
                                              (loop repeat (1+ (prng-below prng 3))
                                                    collect (cons (/ (1+ (prng-below prng 9)) 20) (drawn-array prng size size))))
                     0 1/3))

(deftest exact-channels-are-channels
    (:suite channels :trials 40 :claim "EXACT-CHANNEL gives rationals whose sum of W K* K is exactly 1, and stays within the bound that it reports, which falls with the bits")
  (with-factors ((seed (integers 0 *seeds*)) (size (integers 1 3)) (bits (one-of '(1 4 12 30 45))))
    (let* ((prng (make-prng seed)) (channel (drawn-channel prng size)) (state (drawn-state prng size)))
      (multiple-value-bind (kraus added bound leaked) (exact-channel channel :bits bits)
        (expect (every (lambda (pair) (and (rationalp (car pair)) (plusp (car pair)))) kraus))
        (expect (exactly-one-p (weighted-square kraus)))
        (expect (and (rationalp added) (<= 0 added)))
        (expect (close-p 0 leaked 1d-11))
        ;; the sum of the absolute eigenvalues of the difference is twice the trace distance
        (expect (<= (* 2 (trace-distance (apply-channel channel state) (mapped kraus state))) (+ bound 1d-14)))
        (when (>= bits 30) (expect (<= bound (* 1d5 (expt 2d0 (- bits))))))
        (observe 'bound bound)))))

(deftest exact-channels-of-exact-channels
    (:suite channels :claim "A channel that is exact already comes back as it is, with nothing added and the bound 0")
  (multiple-value-bind (kraus added bound leaked)
      (exact-channel (make-quantum-channel '((3/4 . #2A((1 0) (0 1))) (1/4 . #2A((1 0) (0 -1))))))
    (expect (same-p #2A((1/2 1/4) (1/4 1/2)) (mapped kraus #2A((1/2 1/2) (1/2 1/2)))))
    (expect-equal '(0 0 0) (mapcar #'rational (list added bound leaked)))))

(defun leaky-transmon ()
  "A channel of three levels that swaps the upper two with the probability 1/25, and is exact."
  (make-quantum-channel (list (cons 24/25 (plain-identity 3)) (cons 1/25 #2A((1 0 0) (0 0 1) (0 1 0))))))

(deftest leakage-has-to-be-named
    (:suite channels :claim "On two levels of three, a leak is an error until the caller says :LOST, which takes it away, or names a level, which returns it there (ROADMAP.md, D1)")
  (let ((channel (leaky-transmon)) (state #2A((1/3 1/4) (1/4 2/3))))
    (handler-case (progn (exact-channel channel :levels '(0 1)) (expect nil))
      (leaked-weight (condition)
        (expect (close-p 1/25 (leaked-weight-weight condition) 1d-14))
        (expect-equal 'exact-channel (oqs-condition-operator condition))))
    (expect-signals leaked-weight (restrict-channel channel '(0 1) nil))
    (multiple-value-bind (kraus added bound leaked) (exact-channel channel :levels '(0 1) :leakage :lost)
      (expect (same-p #2A((1 0) (0 24/25)) (weighted-square kraus)))
      (expect (same-p #2A((1/3 6/25) (6/25 16/25)) (mapped kraus state)))
      (expect-equal '(0 0) (mapcar #'rational (list added bound)))
      (expect (close-p 1/25 leaked 1d-14)))
    (loop for (level . image) in '((0 . #2A((27/75 6/25) (6/25 16/25))) (1 . #2A((1/3 6/25) (6/25 2/3))))
          do (multiple-value-bind (kraus added) (exact-channel channel :levels '(0 1) :leakage level)
               (expect (exactly-one-p (weighted-square kraus)))
               (expect (same-p image (mapped kraus state)))
               (expect-equal 0 added)))
    (multiple-value-bind (restricted leaked) (restrict-channel channel '(1 0) nil :tolerance 1/20)
      ;; a leak within the tolerance passes, and the levels come in the order given
      (expect (same-p #2A((24/25 0) (0 1)) (weighted-square (quantum-channel-kraus restricted))))
      (expect (close-p 1/25 leaked 1d-14)))
    (expect (close-p 0 (nth-value 1 (restrict-channel channel '(1 2) nil)) 1d-14))))

(deftest exact-channels-that-lose
    (:suite channels :trials 20 :claim "With :LOST the sum of W K* K is nowhere above 1, and as close to what the levels keep as the bits allow, for drawn channels in floats")
  (with-factors ((seed (integers 0 *seeds*)) (bits (one-of '(3 10 30))))
    (let ((channel (drawn-channel (make-prng seed) 3)))
      (multiple-value-bind (kraus added bound) (exact-channel channel :bits bits :levels '(0 1) :leakage :lost)
        (expect-equal 0 added)
        (expect (<= bound (* 8 (expt 2 (- bits)))))
        ;; with 3 bits nothing at all may be left of a small rest
        (let ((sum (if kraus (weighted-square kraus) #2A((0 0) (0 0)))))
          (expect (state-positive-p (plain-sum 1 (plain-identity 2) -1 sum) :tolerance 0))
          (expect (close-p (weighted-square (quantum-channel-kraus (restrict-channel channel '(0 1) :lost))) sum (+ bound 1d-12)))))
      (let ((returned (exact-channel channel :bits bits :levels '(0 1) :leakage 1)))
        (expect (exactly-one-p (weighted-square returned)))))))

(deftest a-channel-that-loses-by-itself
    (:suite channels :claim "A channel that loses weight by itself needs :LOST too, also with a level that takes the leak")
  (let ((half (make-quantum-channel '((1/2 . #2A((1 0) (0 1)))))))
    (expect-signals leaked-weight (exact-channel half))
    (expect-signals leaked-weight (exact-channel half :levels '(0 1) :leakage 0))
    (expect (same-p #2A((1/2 0) (0 1/2)) (weighted-square (exact-channel half :leakage :lost))))
    ;; one state is kept and another loses much: the weights are scaled down for the first, and no more than that takes
    (loop for angle from 1/10 to 3 by 1/10
          do (let* ((c (cos (float angle 1d0))) (s (sin (float angle 1d0))) (off (* 2/5 c s))
                    (kept (make-array '(2 2) :initial-contents (list (list (+ (* c c) (* 3/5 s s)) off) (list off (+ (* s s) (* 3/5 c c)))))))
               (loop for bits in '(3 10 30)
                     do (multiple-value-bind (kraus added bound) (exact-channel (make-quantum-channel (list (cons 1 kept))) :bits bits :leakage :lost)
                          (declare (ignore added))
                          (expect (<= bound (* 8 (expt 2 (- bits)))))
                          (expect (state-positive-p (plain-sum 1 (plain-identity 2) -1 (weighted-square kraus)) :tolerance 0))))))
    ;; rounding up would make the sum more than 1, so the weights are scaled down
    (let ((kraus (exact-channel (make-quantum-channel (list (cons 0.99d0 #2A((1 0) (0 1))))) :bits 3 :leakage :lost)))
      (expect (<= (aref (weighted-square kraus) 0 0) 1)))
    (expect-equal nil (exact-channel (make-quantum-channel '((0 . #2A((1 0) (0 1))))) :leakage :lost)
                  :description "nothing is left")
    (expect-equal nil (exact-channel (make-quantum-channel '((3 . #2A((1 0) (0 1))))) :leakage :lost)
                  :description "a map that gives more than it takes is no channel, and no small change makes it one")))

(deftest arguments-of-channels
    (:suite channels :claim "Wrong arguments are errors that name the operator and the argument")
  (let ((channel (make-quantum-channel '((1 . #2A((1 0) (0 1)))))) (atom (driven-atom 1)))
    (loop for (name . thunk)
            in (list (cons 'channel (lambda () (quantum-channel-matrix atom)))
                     (cons 'channel (lambda () (quantum-channel-choi 1)))
                     (cons 'channel (lambda () (quantum-channel-kraus nil)))
                     (cons 'channel (lambda () (apply-channel #2A((1 0) (0 1)) #(1 0))))
                     (cons 'first (lambda () (compose-channels 1)))
                     (cons 'more (lambda () (compose-channels channel 1)))
                     (cons 'channel (lambda () (process-fidelity 1 channel)))
                     (cons 'channel (lambda () (average-fidelity 1 channel)))
                     (cons 'channel (lambda () (restrict-channel 1 '(0) nil)))
                     (cons 'levels (lambda () (restrict-channel channel '(0 2) nil)))
                     (cons 'levels (lambda () (restrict-channel channel '(0 0) nil)))
                     (cons 'leakage (lambda () (restrict-channel channel '(0) 1)))
                     (cons 'tolerance (lambda () (restrict-channel channel '(0) nil :tolerance -1)))
                     (cons 'channel (lambda () (exact-channel atom)))
                     (cons 'bits (lambda () (exact-channel channel :bits 0)))
                     (cons 'leakage (lambda () (exact-channel channel :leakage 1)))
                     (cons 'leakage-tolerance (lambda () (exact-channel channel :leakage-tolerance "1")))
                     (cons 'kraus (lambda () (make-quantum-channel nil)))
                     (cons 'kraus (lambda () (make-quantum-channel '(#2A((1 0) (0 1))))))
                     (cons 'kraus (lambda () (make-quantum-channel '((-1 . #2A((1 0) (0 1)))))))
                     (cons 'kraus (lambda () (make-quantum-channel '((1 . #2A((1 0 0) (0 1 0))))))))
          do (handler-case (progn (funcall thunk) (expect-equal name 'no-error))
               (argument-error (condition)
                 (expect-equal (symbol-name name) (symbol-name (argument-error-name condition))))))
    (expect-signals dimension-mismatch (make-quantum-channel '((1 . #2A((1))) (1 . #2A((1 0) (0 1))))))
    (expect-signals dimension-mismatch (compose-channels channel (make-quantum-channel '((1 . #2A((1)))))))
    (expect-signals dimension-mismatch (process-fidelity channel (make-quantum-channel '((1 . #2A((1)))))))
    (expect-signals dimension-mismatch (process-fidelity channel #2A((1))))
    (expect-signals dimension-mismatch (apply-channel channel #(1 0 0)))
    (expect-signals unsupported-generator (evolution-channel (make-instance 'plain-generator :dimension 2) 0 1))))
