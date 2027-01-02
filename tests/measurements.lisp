;;;; tests/measurements.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

(defun every-detector (jump efficiency)
  "Lists with one detector of each kind."
  (list (list (make-detector :homodyne jump :efficiency efficiency :phase 1/3))
        (list (make-detector :heterodyne jump :efficiency efficiency))
        (list (make-detector :counter jump :efficiency efficiency))))

(defun expect-same (a b)
  "Expect A and B to have the same bits."
  (expect (equalp a b)))

(deftest deviates-are-normal
    (:suite measurements :claim "The deviates have the moments of a normal distribution, 0, 1, 0 and 3, and the parts of it below three marks")
  (let* ((source (cl-oqs/random:make-source 3 0)) (count 20000)
         (numbers (loop repeat count collect (cl-oqs/random:normal-deviate source))))
    (flet ((mean (function) (/ (reduce #'+ (mapcar function numbers)) count)))
      ;; five standard errors each: the variances of x, x^2, x^3 and x^4 are 1, 2, 15 and 96
      (loop for power from 1 for expected in '(0 1 0 3) for variance in '(1 2 15 96)
            do (expect (close-p expected (mean (lambda (x) (expt x power))) (* 5 (sqrt (/ variance count))))))
      (loop for mark in '(-1 0 2) for part in '(0.158655d0 0.5d0 0.977250d0)
            do (expect (close-p part (mean (lambda (x) (if (< x mark) 1 0))) (* 5 (sqrt (/ (* part (- 1 part)) count)))))))))

(deftest means-of-watched-runs
    (:suite measurements :trials 3 :claim "The mean over runs follows the master equation, for a decaying atom under a drive and for a driven cavity, whichever detectors watch and however much they miss")
  (with-factors ((seed (integers 0 100000)))
    (loop for (generator state observable times step) in
          (list (list (driven-atom 2) #(0 1) *upper* '(1/2 3/2) 1/50)
                (multiple-value-bind (g space) (fed-cavity 6)
                  (list g (basis-vector space 1) (number-operator space) '(1) 1/40)))
          for exact = (evolve-means generator state times (list observable))
          do (dolist (detectors (cons '() (append (every-detector 0 1) (every-detector 0 1/2))))
               (multiple-value-bind (means errors) (measurement-means generator state times (list observable) detectors
                                                                      :runs 96 :seed seed :step step)
                 (dotimes (row (length times))
                   ;; six standard errors, and the error of the steps
                   (expect (close-p (aref exact row 0) (aref means row 0) (+ (* 6 (aref errors row 0)) 0.03d0)))
                   ;; the runs are all the same, and the root of a rounding error is left
                   (when (null detectors) (expect (close-p 0 (aref errors row 0) 1d-8)))))))))

(defun watched-dephasing (state rate time shown)
  "The STATE, an array, of a ladder of levels without a Hamiltonian whose jump is the number of the level at RATE, after TIME.  SHOWN has a
list of an efficiency, a phase and the sum of what the detector showed, for each homodyne detector.

Between the levels N and M the equation without the norm is dS = -G / 2 (N - M)^2 S dt + the sum of B S dy, with
B = (G E)^1/2 (e^(-i P) N + e^(i P) M).  Its solution is S e^(-G / 2 (N - M)^2 t) times the product of e^(B y - B^2 t / 2)."
  (let ((result (table (rows state) (rows state)
                       (lambda (n m)
                         (* (aref state n m) (exp (* -1/2 rate (expt (- n m) 2) time))
                            (loop with product = 1
                                  for (efficiency phase sum) in shown
                                  for b = (* (sqrt (* 1d0 rate efficiency)) (+ (* n (cis (- phase))) (* m (cis phase))))
                                  do (setf product (* product (exp (- (* b sum) (* 1/2 b b time)))))
                                  finally (return product)))))))
    (plain-sum (/ (plain-trace result)) result)))

(deftest a-measurement-without-a-drive
    (:suite measurements :trials 12 :claim "For a jump that commutes with everything the state after a record depends on the sum of its numbers alone, by a closed formula")
  (with-factors ((seed (integers 0 100000)) (rate (floats 0.2d0 1.5d0)) (efficiency (floats 0.1d0 1d0)) (phase (floats 0d0 6d0)))
    (let* ((state (drawn-state (make-prng seed) 3)) (g (make-lindblad-generator nil (list (cons rate (number-operator (make-levels 3)))))))
      (loop for (kind . parts) in (list (list :homodyne (list efficiency phase))
                                        (list :heterodyne (list (/ efficiency 2) phase) (list (/ efficiency 2) (+ phase (/ pi 2)))))
            do (let* ((run (run-measurement g state '(1) (list (make-detector kind 0 :efficiency efficiency :phase phase)) :step 1/2000 :seed seed))
                      (numbers (measurement-record-numbers (measured-run-record run)))
                      (sums (loop for column below (length parts) collect (loop for row below (array-dimension numbers 0) sum (aref numbers row column)))))
                 (expect (close-p (watched-dephasing state rate 1 (loop for part in parts for sum in sums collect (append part (list sum))))
                                  (first (measured-run-states run)) 0.03d0)))))))

(deftest what-detectors-show
    (:suite measurements :claim "In a state that the jump leaves alone a detector shows its mean and nothing but noise around it")
  (let* ((g (make-lindblad-generator nil (list (cons 4 (pauli-operator :z))))) (efficiency 1/4) (phase 0.7d0) (runs 60))
    (loop for (kind . means) in (list (list :homodyne (* 2 2 1/2 (cos phase)))
                                      (list :heterodyne (* 2 2 (sqrt 1/8) (cos phase)) (* -2 2 (sqrt 1/8) (sin phase)))
                                      (list :counter 1))
          do (let ((sums (loop with sums = (table 1 2 (constantly 0))
                               for run below runs
                               for numbers = (measurement-record-numbers (measured-run-record (run-measurement g #(1 0) '(5) (list (make-detector kind 0 :efficiency efficiency :phase phase))
                                                                                                   :step 1/100 :run run)))
                               do (dotimes (i (array-dimension numbers 0))
                                    (dotimes (j (array-dimension numbers 1)) (incf (aref sums 0 j) (aref numbers i j))))
                               finally (return sums))))
               ;; the noise of the sum over the time 5 has the variance 5; clicks come one by one, and one in a hundred is lost in a step with another
               (loop for mean in means
                     for column from 0
                     do (expect (close-p (* 5 mean) (/ (aref sums 0 column) runs) (+ (* 5 (sqrt (/ 5d0 runs))) (if (eq kind :counter) 0.05d0 0)))))))))

(deftest measurements-with-no-detector
    (:suite measurements :claim "Without a detector the steps follow the master equation, when the drive and the rates change in time too")
  (let ((g (make-lindblad-generator (cons (lambda (time) (* 3 (sin (* 4 time)))) (pauli-operator :x)) (list (cons (lambda (time) (* 2 time)) *lower*)))))
    (expect (close-p (first (evolve g #(1 0) '(3/2) :tolerance 1d-10)) (first (measured-run-states (run-measurement g #(1 0) '(3/2) '() :step 1/1000))) 2d-3))))

(deftest a-record-gives-its-states
    (:suite measurements :trials 4 :claim "A record fed back in gives the states of the run that made it, bit for bit, and states stay states")
  (with-factors ((seed (integers 0 100000)) (efficiency (one-of '(1 1/3))))
    (loop for (generator state) in (list (list (driven-atom 2) #(1 0)) (list (fed-cavity 5) (vector 1 0 0 0 0)))
          do (dolist (detectors (every-detector 0 efficiency))
               (let* ((run (run-measurement generator state '(1/4 1 1 2) detectors :step 1/20 :seed seed :run 3))
                      (record (measured-run-record run)))
                 (expect-same (measured-run-states run) (states-of-record generator state record :times '(1/4 1 1 2)))
                 (expect-same (last (measured-run-states run)) (states-of-record generator state record))
                 (expect-same (last (measured-run-states run))
                                (states-of-record generator state (make-measurement-record detectors (measurement-record-times record) (measurement-record-numbers record))))
                 (dolist (state (measured-run-states run))
                   (expect (state-positive-p state :tolerance 1d-12))
                   (expect (close-p 1 (plain-trace state) 1d-12))))))))

(defun hidden-constant (hamiltonian jumps)
  "The generator of HAMILTONIAN and JUMPS that doesn't tell that it is constant, so that no method for constant ones takes it."
  (make-lindblad-generator (cons (constantly 1) hamiltonian) jumps))

(deftest matrices-of-a-step-made-once
    (:suite measurements :trials 20 :claim "The states of a record are the same when the matrices of a step are made once for each length and when they are made in every step, for several detectors and for steps of few or many different lengths")
  (with-prng (prng)
    (with-factors ((size (integers 2 5)) (lengths (one-of '(1 3 12))) (clicks (booleans)))
      (let* ((h (drawn-hermitian prng size)) (jumps (loop for rate in '(1/2 1 2 1/3) collect (cons rate (drawn-array prng size size))))
             (state (drawn-state prng size)) (count 30)
             (times (loop with time = 0 repeat (1+ count) for k from 0 collect time do (incf time (/ (1+ (mod k lengths)) 400))))
             (detectors (list (make-detector :homodyne 1 :efficiency 3/4 :phase 1/3) (make-detector :counter 3 :efficiency 1/2)
                              (make-detector :heterodyne 0 :efficiency 1)))
             (numbers (make-array (list count 4)))
             (asked (list (nth 7 times) (nth 7 times) (nth 20 times) (nth count times))))
        (dotimes (row count)
          (dotimes (column 4)
            (setf (aref numbers row column) (if (= column 1) (if (and clicks (= row 11)) 1 0) (/ (realpart (drawn-number prng)) 40)))))
        (let ((record (make-measurement-record detectors times numbers)))
          (loop for a in (states-of-record (make-lindblad-generator h jumps) state record :times asked)
                for b in (states-of-record (hidden-constant h jumps) state record :times asked)
                do (expect (close-p a b 1d-11))
                   (expect (zerop (distance a (plain-adjoint a))))))))))

(deftest measured-runs-alone-and-together
    (:suite measurements :claim "The means over runs are those of the single runs, whatever the order of the lengths of their steps")
  (let* ((g (driven-atom 1)) (times '(1/3 1/2 1)) (runs 5) (detectors (list (make-detector :homodyne 0 :efficiency 1/2)))
         (means (measurement-means g #(1 0) times (list *upper*) detectors :runs runs :step 1/50 :seed 4))
         (single (loop for run below runs collect (measured-run-states (run-measurement g #(1 0) times detectors :step 1/50 :seed 4 :run run)))))
    (dotimes (row (length times))
      (expect (close-p (aref means row 0)
                       (/ (loop for states in single sum (realpart (expectation *upper* (nth row states)))) runs)
                       1d-15)))))

(deftest pure-states-stay-pure
    (:suite measurements :claim "Detectors that miss nothing keep a pure state pure, and those that miss some don't")
  (let ((g (driven-atom 2)))
    (flet ((purity (detectors)
             (let ((state (first (measured-run-states (run-measurement g #(1 0) '(2) detectors :step 1/100 :seed 8)))))
               (realpart (plain-trace (plain-product state state))))))
      (dolist (detectors (every-detector 0 1)) (expect (close-p 1 (purity detectors) 1d-9)))
      (dolist (detectors (every-detector 0 1/2)) (expect (< (purity detectors) 0.999d0))))))

(deftest errors-of-the-steps
    (:suite measurements :claim "With the same noise at every step, the mean error of the states is less than the step and is halved with it, for homodyne detection that misses some light")
  ;; the watched operator is its own square, so the squares of the noise count
  (let* ((g (make-lindblad-generator #2A((0 1) (1 0)) (list (cons 2 (number-operator (qubit)))))) (finest 1024) (runs 40)
         (detectors (list (make-detector :homodyne 0 :efficiency 3/4)))
         (state (cl-oqs/matrices:matrix-of #2A((1d0 0d0) (0d0 0d0)))) (errors '()))
    (let ((finals (loop for count in (list finest 128 64 32)
                        collect (loop for run below runs
                                      collect (let* ((source (cl-oqs/random:make-source 11 run)) (part (/ finest count)) (result nil)
                                                     (noise (coerce (loop repeat finest collect (/ (cl-oqs/random:normal-deviate source) (sqrt (float finest 1d0)))) 'vector)))
                                                (cl-oqs::%walk (cl-oqs::%measuring-steps g detectors) state '(1d0)
                                                               (loop for k to count collect (/ k (float count 1d0)))
                                                               (lambda (step length place kind mean)
                                                                 (declare (ignore length place kind))
                                                                 (+ mean (loop for k from (* step part) below (* (1+ step) part) sum (svref noise k))))
                                                               (lambda (number state) (declare (ignore number)) (setf result (back state))))
                                                result)))))
      (setf errors (loop for list in (rest finals)
                         collect (/ (loop for a in list for b in (first finals)
                                          sum (loop for i below 4 maximize (abs (- (row-major-aref a i) (row-major-aref b i)))))
                                    runs)))
      (observe :errors errors)
      (loop for error in errors
            for count in '(128 64 32)
            do (expect (< error (/ count))))
      (loop for (fine coarse) on errors
            while coarse do (expect (< 1.5d0 (/ coarse fine) 3d0))))))

(deftest spectrum-of-a-record
    (:suite measurements :claim "The spectrum of the noise in a homodyne record is 1 + E R times that of the light in phase, as the regression theorem gives it")
  ;; an atom under a drive: in the steady state the detector shows, at the frequency W, the noise
  ;; 1 + E times the integral over all S of e^(i W S) times what X does to itself, normally ordered
  (let* ((g (driven-atom 1)) (steady (steady-state g)) (efficiency 1) (step 1/20) (count 400) (runs 160)
         (detectors (list (make-detector :homodyne 0 :efficiency efficiency)))
         (x (plain-sum 1 *lower* 1 *lower-adjoint*)) (mean (realpart (expectation x steady)))
         (delays (loop for k to 400 collect (/ k 20)))
         ;; <: X(s) X(0) :> = 2 Re tr(X e^(L s) (L S)), for the jump operator L
         (pairs (two-time-means g steady '(0) delays (identity-operator (qubit)) x *lower*)))
    (dolist (w '(0.5d0 2d0))
      (let* ((expected (+ 1 (* efficiency 2 (/ step 3)
                               (loop for k from 0 to 400
                                     sum (* (cond ((member k '(0 400)) 1) ((oddp k) 4) (t 2)) (cos (* w k step))
                                            (- (* 2 (realpart (aref pairs 0 k))) (* mean mean)))))))
             (values (loop for run below runs
                           collect (let ((numbers (measurement-record-numbers (measured-run-record (run-measurement g steady (list (* count step)) detectors
                                                                                                        :step step :seed 21 :run run)))))
                                     (/ (expt (abs (loop for k below count sum (* (- (aref numbers k 0) (* mean step)) (cis (* w (+ k 1/2) step))))) 2)
                                        (* count step)))))
             (found (/ (reduce #'+ values) runs)))
        (observe :found (list w expected found))
        ;; each value scatters as much as it is large
        (expect (close-p expected found (* 5 expected (/ (sqrt (float runs 1d0))))))))))

(deftest clicks-of-a-counter
    (:suite measurements :claim "A counter clicks as often as light comes, times the part it catches, and a click leaves the atom in its lower level")
  (let* ((g (make-lindblad-generator nil (list (cons 1 *lower*)))) (runs 400)
         (records (loop for run below runs
                        collect (run-measurement g #(0 1) '(1) (list (make-detector :counter 0 :efficiency 3/4)) :step 1/100 :run run)))
         (clicks (loop for run in records
                       for numbers = (measurement-record-numbers (measured-run-record run))
                       for sum = (loop for k below (array-dimension numbers 0) sum (aref numbers k 0))
                       do (expect (member sum '(0d0 1d0)))
                          (when (= sum 1) (expect-equal 1d0 (realpart (aref (first (measured-run-states run)) 0 0))))
                       sum sum))
         (part (* 3/4 (- 1 (exp -1d0)))))
    (expect (close-p part (/ clicks runs) (* 5 (sqrt (/ (* part (- 1 part)) runs)))))
    ;; without a click the upper level holds e^-t / (1 - 3/4 (1 - e^-t)) of the state
    (let ((quiet (find-if (lambda (run) (zerop (reduce #'max (cl-oqs::%flat (measurement-record-numbers (measured-run-record run)))))) records)))
      (expect (close-p (/ (exp -1d0) (- 1 part)) (realpart (aref (first (measured-run-states quiet)) 1 1)) 5d-3)))))

(deftest two-clicks-in-a-step
    (:suite measurements :claim "When two counters click in one step the state follows the first of them")
  (let* ((space (make-levels 3)) (g (make-lindblad-generator nil (list (cons 1 (transition-operator space 0 2)) (cons 1 (transition-operator space 1 2))))))
    (loop for (numbers level) in '((#2A((1 1)) 0) (#2A((0 1)) 1) (#2A((1 0)) 0))
          for (state) = (states-of-record g #(0 0 1) (make-measurement-record (list (make-detector :counter 0) (make-detector :counter 1)) '(0 1/10) numbers))
          do (expect-equal 1d0 (realpart (aref state level level))))
    (let ((state (first (states-of-record g #(0 0 1) (make-measurement-record (list (make-detector :counter 1) (make-detector :counter 0)) '(0 1/10) #2A((1 1)))))))
      (expect-equal 1d0 (realpart (aref state 1 1))))))

(deftest steps-and-breakpoints-of-a-record
    (:suite measurements :claim "The steps end at the times, at the breakpoints, and are no longer than asked for")
  (let* ((g (make-lindblad-generator (cons (lambda (time) (if (< time 0.35d0) 1 0)) (pauli-operator :x)) (list (cons 1 *lower*))
                                     :breakpoints '(0.35d0 7) :piecewise-constant t))
         (times (measurement-record-times (measured-run-record (run-measurement g #(1 0) '(1/2 1/2 3/4) (list (make-detector :heterodyne 0)) :step 1/10 :start -1/10)))))
    (expect-equal -0.1d0 (first times))
    (expect-equal 0.75d0 (first (last times)))
    (expect (member 0.35d0 times))
    (expect (member 0.5d0 times))
    ;; 5, 2 and 3 steps
    (expect-equal 11 (length times))
    (expect (loop for (low high) on times while high always (< 0 (- high low) 0.1000001d0)))))

(deftest wrong-arguments-of-measurements
    (:suite measurements :claim "Wrong arguments of the functions for detectors, runs and records are named")
  (let* ((g (driven-atom 1)) (homodyne (make-detector :homodyne 0)) (counter (make-detector :counter 0))
         (run (run-measurement g #(1 0) '(1/10) (list homodyne) :step 1/20)) (record (measured-run-record run)))
    (expect (string-equal "#<DETECTOR :HOMODYNE of the jump 0>" (string-with-double homodyne)))
    (expect (string-equal "#<MEASURED-RUN with 1 time>" (string-with-double run)))
    (expect (string-equal "#<MEASUREMENT-RECORD of 2 steps by 1 detector>" (string-with-double record)))
    (expect-equal (list homodyne) (measurement-record-detectors record))
    (expect-equal '(0.1d0) (measured-run-times run))
    (expect-equal '(:homodyne 0 1 0) (list (detector-kind homodyne) (detector-jump homodyne) (detector-efficiency homodyne) (detector-phase homodyne)))
    (loop for (name thunk)
            in (list (list 'kind (lambda () (make-detector :eye 0)))
                     (list 'jump (lambda () (make-detector :counter -1)))
                     (list 'efficiency (lambda () (make-detector :counter 0 :efficiency 2)))
                     (list 'efficiency (lambda () (make-detector :counter 0 :efficiency -1)))
                     (list 'phase (lambda () (make-detector :homodyne 0 :phase :blue)))
                     (list 'detectors (lambda () (run-measurement g #(1 0) '(1) homodyne)))
                     (list 'detectors (lambda () (run-measurement g #(1 0) '(1) (list homodyne counter))))
                     (list 'detectors (lambda () (run-measurement g #(1 0) '(1) (list (make-detector :counter 1)))))
                     (list 'detectors (lambda () (run-measurement g #(1 0) '(1) (list 0))))
                     (list 'step (lambda () (run-measurement g #(1 0) '(1) '() :step 0)))
                     (list 'seed (lambda () (run-measurement g #(1 0) '(1) '() :seed -1)))
                     (list 'run (lambda () (run-measurement g #(1 0) '(1) '() :run 1/2)))
                     (list 'generator (lambda () (run-measurement 1 #(1 0) '(1) '())))
                     (list 'runs (lambda () (measurement-means g #(1 0) '(1) '() '() :runs 1)))
                     (list 'record (lambda () (measurement-record-times run)))
                     (list 'record (lambda () (measurement-record-numbers run)))
                     (list 'record (lambda () (states-of-record g #(1 0) run)))
                     (list 'times (lambda () (states-of-record g #(1 0) record :times '(1/30))))
                     (list 'detectors (lambda () (make-measurement-record (list 1) '(0 1) #2A((1)))))
                     (list 'times (lambda () (make-measurement-record (list counter) '(0) #2A((1)))))
                     (list 'times (lambda () (make-measurement-record (list counter) '(0 0) #2A((1)))))
                     (list 'numbers (lambda () (make-measurement-record (list counter) '(0 1) #2A((1/2)))))
                     (list 'numbers (lambda () (make-measurement-record (list counter) '(0 1) 1))))
          do (handler-case (progn (funcall thunk) (expect-equal name 'no-error))
               (argument-error (condition) (expect-equal (symbol-name name) (symbol-name (argument-error-name condition))))))
    (expect-signals dimension-mismatch (make-measurement-record (list homodyne) '(0 1 2) #2A((1))))
    ;; more times than some Lisps allow arguments
    (expect-equal 5000 (length (measurement-record-times (make-measurement-record '() (loop for k below 5000 collect k) nil))))
    (expect-signals dimension-mismatch (run-measurement g #(1 0 0) '(1) '()))))
