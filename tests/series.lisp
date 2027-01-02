;;;; tests/series.lisp

;;;; Copyright (c) 2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The ways that :AUTOMATIC takes: a series of polynomials for a generator that doesn't change, the needed numbers alone for means, and a
;;;; frame that turns with the Hamiltonian's diagonal for a generator that does change.

(in-package #:cl-oqs/tests)

(defun sliced (array)
  "The G of a generator for ARRAY, without jumps, as a SLICED-MAP."
  (call 'sliced-map (rows array) (call 'sparse-of (call 'floating (call 'matrix-of array))) '()))

(defun map-entries (map)
  "The matrix of the SLICED-MAP MAP, as an array."
  (let* ((count (call 'sliced-map-count map)) (padding (call 'sliced-map-padding map)) (array (make-array (list count count))))
    (dotimes (column count array)
      (let* ((unit (call 'make-planes nil padding count)) (image (call 'zero-like unit)))
        (setf (aref (cl-oqs/matrices::planes-numbers unit) (+ padding column)) 1d0)
        (call 'map-planes map image unit)
        (dotimes (row count) (setf (aref array row column) (aref (cl-oqs/matrices::planes-numbers image) (+ padding row))))))))

(deftest maps-from-maps
    (:suite contract :trials 20 :claim "The transpose of a sliced map has its numbers the other way round, and a restricted map those of the rows and columns that are left")
  (with-prng (prng)
    (with-factors ((size (integers 1 7)))
      (let* ((map (nth-value 2 (drawn-sliced-map prng size))) (entries (map-entries map)) (count (rows entries)))
        (expect (equalp (plain-adjoint entries) (map-entries (cl-oqs/matrices::transposed-map map))))
        (let* ((places (coerce (loop for i below count when (zerop (mod i 3)) collect i) '(simple-array fixnum (*)))) (less (length places)))
          (expect (equalp (table less less (lambda (i j) (aref entries (aref places i) (aref places j))))
                          (map-entries (call 'restricted-map map places)))))))))

(deftest numbers-that-means-need
    (:suite contract :claim "The needed numbers are those that lead to the given ones, and too many of them are none")
  ;; the level 0 gets what 1 loses, and 1 what 2 loses; 3 is on its own
  (let* ((jumps (loop for (to from) in '((0 1) (1 2))
                      collect (list 1d0 (call 'sparse-of (call 'floating (call 'matrix-of (table 4 4 (lambda (i j) (if (and (= i to) (= j from)) 1 0)))))))))
         (loss (call 'sparse-of (call 'floating (call 'matrix-of (table 4 4 (lambda (i j) (if (and (= i j) (< 0 i 3)) -1/2 0)))))))
         (map (call 'sliced-map 4 loss jumps)))
    (flet ((needed (seeds most) (let ((places (call 'needed-numbers map seeds most))) (and places (coerce places 'list)))))
      ;; the place of entry (I, I) is 5 I
      (expect-equal '(0 5 10) (needed '(0) 3))
      (expect-equal nil (needed '(0) 2))
      (expect-equal '(5 10) (needed '(5) 32))
      (expect-equal '(10 15) (needed '(15 10) 32))
      (expect-equal '() (needed '() 32)))))

(deftest weights-of-the-series
    (:suite contract :trials 40 :claim "At each point of its ellipse the series of Faber's polynomials is the exponential")
  (with-factors ((centre (floats -5d0 0d0)) (real (one-of '(0d0 0.3d0 4d0))) (imaginary (one-of '(0d0 0.5d0 7d0))) (time (floats 0.1d0 9d0)) (angle (floats 0d0 6.28d0)))
    (let* ((real (if (zerop (+ real imaginary)) 1d0 real)) (region (cl-oqs/matrices::make-region centre real imaginary)))
      (multiple-value-bind (count weights) (cl-oqs/matrices::%series-length time region 1d-15)
        (let* ((z (complex (+ centre (* real (cos angle))) (* imaginary (sin angle)))) (g (/ (+ real imaginary) 2))
               (h (/ (- (* real real) (* imaginary imaginary)) (* 4 g g))) (before 1) (this (/ (- z centre) g)) (sum (+ (aref weights 0) (* this (aref weights 1)))))
          (loop for k from 2 below (min count (length weights))
                do (psetf before this
                          this (- (/ (* (- z centre) this) g) (* h (if (= k 2) 2 1) before)))
                   (incf sum (* this (aref weights k))))
          (expect (close-p (exp (* time z)) sum (+ 1d-13 (* 1d-10 (exp (* time (+ centre real))))))))))))

(defun drawn-decay (prng size)
  "A drawn generator with a full Hamiltonian and two jumps, for SIZE levels."
  (make-lindblad-generator (drawn-hermitian prng size) (list (cons 1/3 (drawn-array prng size size)) (cons 1/5 (drawn-array prng size size)))))

(defun followed-by-series (generator state times observables)
  "The states at TIMES that a series gives for the generator, from STATE at the time 0, and the means of OBSERVABLES in them, in a list of lists.  For
so few levels EVOLVE takes exponentials."
  (let* ((map (cl-oqs::%map-for-series generator)) (state (dense (in-floats state))) (times (mapcar (lambda (time) (float time 1d0)) times)) (states '()) (means '()))
    (cl-oqs/matrices:without-underflow
      (cl-oqs::%states-by-series 'test map state 0 times (lambda (number state) (declare (ignore number)) (push (back state) states)) 1d-8 100000)
      (funcall (cl-oqs::%means-by-series map (cl-oqs::%check-observables 'test observables (array-dimension (first states) 0)))
               'test state 0 times 1d-8 100000 (lambda (number values) (declare (ignore number)) (push values means))))
    (values (nreverse states) (nreverse means))))

(deftest series-and-exponential
    (:suite evolution :trials 20 :claim "The series gives the states of the exponential of the generator, for drawn generators and times, also later than one sum can reach")
  (with-prng (prng)
    (with-factors ((size (integers 1 4)) (end (one-of '(1/7 2 30))))
      (let* ((generator (drawn-decay prng size)) (state (drawn-state prng size)) (times (list 0 (/ end 3) (/ end 3) end)) (b (drawn-array prng size size)) (h (drawn-hermitian prng size))
             (expected (evolve generator state times :method :exponential)))
        (when (cl-oqs::%map-for-series generator)
          (multiple-value-bind (states means) (followed-by-series generator state times (list b h))
            (expect (= 4 (length states) (length means)))
            (loop for a in expected for b in states
                  do (expect (close-p a b 1d-7))
                     (expect (equalp b (plain-adjoint b))))
            (loop for state in expected for (first second) in means
                  do (expect (close-p (plain-trace (plain-product b state)) first 1d-6))
                     (expect (close-p (realpart (plain-trace (plain-product h state))) second 1d-6))
                     (expect (typep second 'double-float)))))))))

(deftest a-region-that-is-too-small
    (:suite evolution :claim "When the first ellipse leaves out a part of the spectrum, the series notices that and takes a larger one")
  ;; 24 levels whose coherences decay and turn at rates in the corner of a rectangle, which few steps of Lanczos's method miss
  (let* ((n (number-operator (make-levels 24))) (generator (make-lindblad-generator n (list (cons 1/10 n)))) (map (cl-oqs::%map-for-series generator))
         (region (call 'map-region map)) (state (table 24 24 (constantly 1/24))) (planes (call 'make-planes 24 (call 'sliced-map-padding map))))
    (call 'copy-into planes (dense (in-floats state)))
    (expect-equal nil (call 'follow-by-series map region planes '(20d0) '() 1d-9 :end-p t))
    (expect (call 'follow-by-series map (call 'larger-region (call 'larger-region region)) planes '(1d0) '() 1d-9 :end-p t))
    (expect (close-p (first (evolve generator state '(20)))
                     (table 24 24 (lambda (i j) (* 1/24 (exp (complex (- (float (expt (- i j) 2) 1d0)) (* -20d0 (- i j)))))))
                     1d-9))))

(deftest nothing-happens
    (:suite evolution :claim "A generator that does nothing, or a time of 0, leaves states and means as they are")
  (let ((still (make-lindblad-generator (make-array '(3 3) :initial-element 0) '())) (state (drawn-state (make-prng 7) 3)) (x (table 3 3 (lambda (i j) (if (= i j) i 1)))))
    (dolist (generator (list still (make-lindblad-generator x '())))
      (dolist (times (if (eq generator still) '((0 1 1000000)) '((0) (0 0))))
        (dolist (found (evolve generator state times)) (expect (close-p state found 1d-15)))
        (let ((means (evolve-means generator state times (list x (make-array '(3 3) :initial-element 0)))))
          (dotimes (i (length times))
            (expect (close-p (realpart (plain-trace (plain-product x state))) (aref means i 0) 1d-13))
            (expect-equal 0d0 (aref means i 1))))))))

(deftest series-have-a-limit
    (:suite evolution :claim "A series with more terms than six for each step of the limit is a STEP-LIMIT-REACHED, for states and for means")
  (multiple-value-bind (generator space) (fed-cavity 12)
    (let ((state (basis-vector space 1)) (x (number-operator space)))
      (expect-signals step-limit-reached (evolve generator state '(100) :step-limit 10))
      (expect-signals step-limit-reached (evolve-means generator state '(100) (list x) :step-limit 10))
      (expect (evolve-means generator state '(1/10) (list x) :step-limit 10)))))

(deftest a-few-levels
    (:suite evolution :trials 20 :claim "The states and means of a few levels are those of short Runge-Kutta steps, for few and for many different times between outputs, for a generator that jumps at breakpoints, and for one of weak coupling")
  (with-prng (prng)
    (with-factors ((size (integers 1 4)) (kind (one-of '(:constant :pieces :weak))) (gaps (one-of '(1 3 12))))
      (let* ((h (drawn-hermitian prng size)) (jump (cons 1/3 (drawn-array prng size size))) (state (drawn-state prng size)) (x (drawn-hermitian prng size))
             (generator (ecase kind
                          (:constant (make-lindblad-generator h (list jump)))
                          (:pieces (make-lindblad-generator (list (cons (lambda (time) (if (< 0.35d0 time 1) 2 -1)) h) (cons 1 x)) (list jump)
                                                            :breakpoints '(0.35d0 1) :piecewise-constant t))
                          (:weak (make-bloch-redfield-generator h (list (cons x (lambda (w) (/ 1/10 (1+ (exp (- w)))))))))))
             (times (loop with time = 0 for k below 14 collect time do (incf time (/ (1+ (mod k gaps)) 60)))))
        (let ((expected (evolve generator state times :method :runge-kutta :tolerance 1d-12 :start -1/10)) (means (evolve-means generator state times (list x) :start -1/10)))
          (loop for a in expected
                for b in (evolve generator state times :start -1/10)
                for row from 0
                do (expect (close-p a b 1d-9))
                   (expect (zerop (distance b (plain-adjoint b))))
                   (expect (close-p (realpart (plain-trace (plain-product x a))) (aref means row 0) 1d-7))))))))

(deftest methods-agree
    (:suite evolution :claim "Averages at two times are the same by the series, by Runge-Kutta steps and by exponentials")
  (let* ((generator (driven-atom 3 2)) (arguments (list generator #(0 1) '(0 1/2 2) '(0 1/3 4) *lower-adjoint* (pauli-operator :y) *lower*))
         (means (loop for method in '(:automatic :runge-kutta :exponential) collect (apply #'two-time-means (append arguments (list :method method :tolerance 1d-10))))))
    (expect (close-p (first means) (third means) 1d-8))
    (expect (close-p (second means) (third means) 1d-8))))

(defun fast-cavity (frequency &key (levels 6))
  "A cavity of LEVELS levels with FREQUENCY that a laser a little above it drives, without the rotating frame: the Hamiltonian has large numbers
on its diagonal and changes fast."
  (let* ((space (make-oscillator levels)) (a (lowering-operator space)) (up (operator-adjoint a)) (laser (+ frequency 1/5)))
    (make-lindblad-generator
     (list (cons frequency (number-operator space))
           (cons (lambda (time) (cos (* laser (float time 1d0)))) (operator-combination '(1 1) (list a up)))
           (cons (lambda (time) (sin (* laser (float time 1d0)))) (operator-combination '(#C(0 1) #C(0 -1)) (list a up))))
     (list (cons 1 a)))))

(deftest a-turning-frame
    (:suite evolution :claim "In a frame that turns with the Hamiltonian's diagonal a fast drive gives the states of plain Runge-Kutta steps, at times inside steps and at their ends, with far fewer steps")
  (let* ((generator (fast-cavity 40)) (state (basis-vector (make-levels 6) 1)) (times '(0 1/10 11/100 1 2))
         (steps (lambda (method limit) (evolve generator state times :method method :tolerance 1d-9 :step-limit limit)))
         (plain (funcall steps :runge-kutta 100000)))
    (loop for a in plain for b in (funcall steps :automatic 300) do (expect (close-p a b 1d-7)))
    (expect-signals step-limit-reached (funcall steps :runge-kutta 300))
    ;; where nothing turns fast, there is no frame
    (expect-equal nil (nth-value 1 (cl-oqs::%maps-in-frame (fast-cavity 1/100))))
    (expect (nth-value 1 (cl-oqs::%maps-in-frame generator)))))

(deftest a-frame-across-breakpoints
    (:suite evolution :claim "A drive that is switched on and off is followed in the turning frame too")
  (let* ((n (number-operator (make-levels 3))) (x (table 3 3 (lambda (i j) (if (= 1 (abs (- i j))) 1 0))))
         (generator (make-lindblad-generator (list (cons 30 n) (cons (lambda (time) (if (<= 1/2 time 1) 2 0)) x)) (list (cons 1/2 (lowering-operator (make-oscillator 3))))
                                             :breakpoints '(1/2 1))))
    (loop for a in (evolve generator #(0 1 0) '(1/4 3/4 2) :method :runge-kutta :tolerance 1d-10)
          for b in (evolve generator #(0 1 0) '(1/4 3/4 2) :tolerance 1d-10)
          do (expect (close-p a b 1d-8)))))

(deftest turning-and-back
    (:suite contract :trials 20 :claim "A turner gives each entry the phase of its two frequencies, in every form of the loops, and turning back undoes that")
  (with-prng (prng)
    (with-factors ((size (integers 1 9)) (time (floats 0.01d0 5d0)))
      (let* ((frequencies (loop repeat size collect (drawn-rational prng))) (array (drawn-hermitian prng size :floats t))
             (expected (table size size (lambda (i j) (* (aref array i j) (cis (- (* time (- (nth i frequencies) (nth j frequencies)))))))))
             (turner (call 'make-turner frequencies)))
        (dolist (form (cons cl-oqs/matrices::*plain-loops* (every-form)))
          (let* ((planes (call 'copy-into (call 'make-planes size 32) (dense array))) (target (call 'zero-like planes)) (read (call 'zero-matrix size size)))
            (with-form form (lambda () (call 'turn-into target planes turner time)))
            (expect (close-p expected (call 'array-of (call 'copy-into read target))))
            (with-form form (lambda () (call 'turn-into target target turner time t)))
            (expect (close-p array (call 'array-of (call 'copy-into read target))))))))))
