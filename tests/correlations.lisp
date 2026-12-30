;;;; tests/correlations.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

(defun photon-pairs (rabi decay delay)
  "g2 at DELAY for the light of an atom that decays at the rate DECAY and is driven on resonance at the
frequency RABI, above a quarter of DECAY (H. J. Carmichael, Statistical Methods in Quantum Optics 1,
chapter 2)."
  (let ((turning (sqrt (- (expt (float rabi 1d0) 2) (/ (expt decay 2) 16)))) (rate (* 3/4 decay)))
    (- 1 (* (exp (- (* rate delay)))
            (+ (cos (* turning delay)) (* (/ rate turning) (sin (* turning delay))))))))

(deftest photons-come-one-by-one
    (:suite correlations :trials 6 :claim "The rate of a second photon after a first from a driven atom has its closed form, with both kinds of method")
  (with-factors ((rabi (floats 0.5d0 6d0)) (method (one-of '(:runge-kutta :exponential))))
    (let* ((g (driven-atom rabi)) (steady (steady-state g)) (n (realpart (aref steady 1 1))) (delays '(0 1/3 1 2 5))
           (pairs (two-time-means g steady '(0 1) delays *lower-adjoint* *upper* *lower* :method method :tolerance 1d-9)))
      (loop for delay in delays
            for column from 0
            for expected = (* n n (photon-pairs rabi 1 delay))
            do (expect (close-p expected (aref pairs 0 column) 1d-7))
               ;; nothing changes from one time to the next in a steady state
               (expect (close-p expected (aref pairs 1 column) 1d-7))))))

(deftest means-at-two-times-by-the-definition
    (:suite correlations :trials 12 :claim "<A(t) B(t + s) C(t)> is the trace of B with the evolution of C S(t) A, for generators that are constant and that change in time, and is <A B C> without a delay")
  (with-factors ((seed (integers 0 *seeds*)) (method (one-of '(:runge-kutta :exponential))) (constant (booleans)))
    (let* ((prng (make-prng seed)) (state (drawn-state prng 2 :floats t))
           (operators (loop repeat 3 collect (drawn-array prng 2 2 :floats t)))
           (g (if constant (driven-atom 2) (pulsed-atom))))
      (destructuring-bind (a b c) operators
        (let ((means (two-time-means g state '(1 2) '(0 1/2 3/2) a b c :start 1/2 :method method :tolerance 1d-10)))
          (expect-equal '(2 3) (array-dimensions means))
          (loop for time in '(1 2)
                for row from 0
                for now = (plain-product (evolution-matrix g 1/2 time) (as-row state))
                for start = (plain-product c (as-square now) a)
                do (loop for delay in '(0 1/2 3/2)
                         for column from 0
                         for end = (as-square (plain-product (evolution-matrix g time (+ time delay)) (as-row start)))
                         do (expect (close-p (plain-trace (plain-product b end)) (aref means row column) 1d-7)))))))))

(defun as-square (column)
  "The square array whose entries, row by row, are those of COLUMN."
  (let ((size (isqrt (rows column))))
    (table size size (lambda (i j) (aref column (+ (* i size) j) 0)))))

(defun atom-spectrum (rabi decay frequency)
  "The spectrum of the light of an atom that decays at the rate DECAY and is driven on resonance at the
frequency RABI, without the line at 0.  It comes from Bloch's equations, solved by hand: X, along the
drive, decays by itself, and Y and Z turn into each other.  In rationals for rational input."
  (let* ((z (/ (expt decay 2) (+ (expt decay 2) (* 2 (expt rabi 2)))))
         (y (/ (* -2 rabi z) decay)) (n (/ (- 1 z) 2))
         (s (complex 0 (- frequency)))
         (denominator (+ (* (+ s (/ decay 2)) (+ s decay)) (expt rabi 2))))
    (realpart (+ (/ n (+ s (/ decay 2)))
                 (/ (- (* (+ s decay) (- n (/ (* y y) 2))) (* rabi y n)) denominator)))))

(deftest mollow-triplet
    (:suite correlations :trials 30 :claim "The spectrum of a driven atom is that of Bloch's equations, exactly in rationals, with |<V>|^2 in the line at 0")
  (with-factors ((rabi (integers 1 20)) (decay (integers 1 9)) (frequency (integers -30 30)))
    (let ((rabi (/ rabi 3)) (decay (/ decay 4)) (frequency (/ frequency 5)))
      (multiple-value-bind (values line) (emission-spectrum (driven-atom rabi decay) *lower* (list frequency 1.5d0))
        (expect-equal (atom-spectrum rabi decay frequency) (aref values 0))
        (expect (close-p (atom-spectrum rabi decay 3/2) (aref values 1) 1d-12))
        (expect-equal (expt (/ (* rabi decay) (+ (expt decay 2) (* 2 (expt rabi 2)))) 2) line)))))

(deftest three-peaks
    (:suite correlations :claim "Driven hard, an atom sends out three lines, those at the sides at the Rabi frequency and a third as high as the one in the middle (Mollow 1969)")
  (let ((values (emission-spectrum (driven-atom 1000) *lower* '(-1000 -500 0 500 1000))))
    (destructuring-bind (left between middle other right) (coerce values 'list)
      (expect-equal left right)
      (expect-equal between other)
      (expect (< between (* 1/1000 middle)))
      (expect (close-p 3 (/ middle right) 1d-4)))))

(deftest spectra-are-transforms
    (:suite correlations :trials 6 :claim "The spectrum is the Fourier transform of the correlation in the steady state, for drawn systems of three levels")
  (with-factors ((seed (integers 0 *seeds*)) (frequency (floats -2d0 2d0)))
    (let* ((prng (make-prng seed)) (step 1/80) (count 4800)
           (g (make-lindblad-generator (drawn-hermitian prng 3 :floats t)
                                       (list (cons 1 (lowering-operator (make-levels 3))) (cons 1/2 (raising-operator (make-levels 3))))))
           (v (drawn-array prng 3 3 :floats t)) (steady (steady-state g))
           (g1 (two-time-means g steady '(0) (loop for k to count collect (* k step)) (plain-adjoint v) v (plain-identity 3)
                               :method :exponential))
           (line (expt (abs (expectation v steady)) 2))
           ;; Simpson's rule
           (sum (loop for k to count
                      sum (* (cond ((or (= k 0) (= k count)) 1) ((oddp k) 4) (t 2))
                             (realpart (* (cis (* frequency k step)) (- (aref g1 0 k) line))))))
           (integral (* 2 (/ step 3) sum)))
      (multiple-value-bind (values own-line) (emission-spectrum g v (list frequency))
        (expect (close-p integral (aref values 0) (* 3d-4 (max 1 (abs integral)))))
        (expect (close-p line own-line 1d-10))))))

(deftest spectra-by-both-ways
    (:suite correlations :trials 10 :claim "A rational spectrum is that in floats, for drawn systems, whatever is rational and what is not")
  (with-factors ((seed (integers 0 *seeds*)) (frequency (one-of '(0 1/2 -3/2 7/3))))
    (let* ((prng (make-prng seed)) (n (+ 2 (prng-below prng 2))) (h (drawn-hermitian prng n)) (v (drawn-array prng n n))
           (jumps (list (cons 1 (transition-operator (make-levels n) 0 (1- n))) (cons 1/2 (transition-operator (make-levels n) 1 0)) (cons 1/3 (drawn-array prng n n))))
           (exact (make-lindblad-generator h jumps)) (floating (make-lindblad-generator (in-floats h) jumps)))
      (flet ((value (g v frequency) (aref (emission-spectrum g v (list frequency)) 0)))
        (let ((expected (value exact v frequency)))
          (expect (rationalp expected))
          (loop for value in (list (value exact v (float frequency 1d0)) (value exact (in-floats v) frequency) (value floating v frequency)
                                   (aref (emission-spectrum exact v (list 100d0 frequency)) 1))
                do (expect (close-p value expected (* 1d-11 (max 1 (abs expected)))))))))))

(deftest spectra-of-changing-generators
    (:suite correlations :claim "A generator that changes in time has a spectrum only at a time, and is then taken as it is there")
  (let ((g (make-lindblad-generator (cons (lambda (time) (float time 1d0)) (pauli-operator :x)) (list (cons 1 *lower*)))))
    (expect (close-p (atom-spectrum 3 1 1/2) (aref (emission-spectrum g *lower* '(1/2) :time 3/2) 0) 1d-12))
    (expect-signals argument-error (emission-spectrum g *lower* '(0)))))

(defclass swinging-generator (evolution-generator)
  ()
  (:documentation "The diagonal of a state goes to 3/4 and 1/4, and the rest turns for ever."))

(defmethod evolution-generator-action ((generator swinging-generator) state &optional (time 0))
  "The generator of SWINGING-GENERATOR."
  (declare (ignore time))
  (let ((trace (plain-trace state)))
    (table 2 2 (lambda (i j)
                 (cond ((= i j) (- (* trace (if (= i 0) 3/4 1/4)) (aref state i i)))
                       ((= i 0) (* #C(0 1) (aref state i j)))
                       (t (* #C(0 -1) (aref state i j))))))))

(deftest lines-that-never-end
    (:suite correlations :claim "At a frequency at which the system swings for ever there is no value, and the call says so")
  (let ((g (make-instance 'swinging-generator :dimension 2)))
    (expect (realp (aref (emission-spectrum g *lower* '(2)) 0)))
    (handler-case (progn (emission-spectrum g *lower* '(2 -1)) (expect nil))
      (argument-error (condition)
        (expect-equal -1 (argument-error-value condition))
        (expect-equal 'emission-spectrum (oqs-condition-operator condition))))))

(deftest correlations-refuse-nonsense
    (:suite correlations :claim "Wrong arguments are errors that name the operator and the argument")
  (let ((g (driven-atom 1)) (one (plain-identity 2)))
    (loop for (operator name thunk)
            in (list (list 'two-time-means 'delays (lambda () (two-time-means g #(1 0) '(0) '(-1) one one one)))
                     (list 'two-time-means 'delays (lambda () (two-time-means g #(1 0) '(0) '(2 1) one one one)))
                     (list 'two-time-means 'delays (lambda () (two-time-means g #(1 0) '(0) 3 one one one)))
                     (list 'two-time-means 'times (lambda () (two-time-means g #(1 0) '(2 1) '(0) one one one)))
                     (list 'two-time-means 'b (lambda () (two-time-means g #(1 0) '(0) '(0) one 1 one)))
                     (list 'two-time-means 'method (lambda () (two-time-means g #(1 0) '(0) '(0) one one one :method :euler)))
                     (list 'two-time-means 'generator (lambda () (two-time-means 1 #(1 0) '(0) '(0) one one one)))
                     (list 'emission-spectrum 'generator (lambda () (emission-spectrum 1 one '(0))))
                     (list 'emission-spectrum 'operator (lambda () (emission-spectrum g 1 '(0))))
                     (list 'emission-spectrum 'frequencies (lambda () (emission-spectrum g one 0)))
                     (list 'emission-spectrum 'frequencies (lambda () (emission-spectrum g one '(#C(0 1)))))
                     (list 'emission-spectrum 'time (lambda () (emission-spectrum g one '(0) :time "now"))))
          do (handler-case (progn (funcall thunk) (expect-equal name 'no-error))
               (argument-error (condition)
                 (expect-equal operator (oqs-condition-operator condition))
                 (expect-equal (symbol-name name) (symbol-name (argument-error-name condition))))))
    (expect-signals dimension-mismatch (two-time-means g #(1 0) '(0) '(0) one one #2A((1))))
    (expect-signals dimension-mismatch (emission-spectrum g #2A((1)) '(0)))
    (handler-case (emission-spectrum (make-lindblad-generator nil (list (cons 1 *upper*))) *lower* '(0))
      (several-steady-states (condition) (expect-equal 'emission-spectrum (oqs-condition-operator condition)))
      (:no-error (&rest values) (declare (ignore values)) (expect nil)))))
