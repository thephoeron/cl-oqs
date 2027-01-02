;;;; tests/sources.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

(deftest rule-of-gauss
    (:suite sources :claim "The rule for a panel integrates polynomials up to the degree 15 to rounding, and the weights add up to 1")
  (let ((rule cl-oqs::*pulse-rule*))
    (expect-equal 8 (length rule))
    (expect (apply #'< 0 (append (mapcar #'car rule) '(1))))
    (dotimes (power 16)
      (expect (close-p (/ (1+ power)) (loop for (node . weight) in rule sum (* weight (expt node power))) 1d-14)))
    (expect (not (close-p 1/17 (loop for (node . weight) in rule sum (* weight (expt node 16))) 1d-14)))))

(deftest an-emitter-with-dephasing
    (:suite sources :trials 3 :claim "An excited atom that decays at R and dephases at D sends out one photon and never two, and its overlap has the closed form that tends to R / (R + 2 D)")
  (with-factors ((decay (floats 0.5d0 3d0)) (dephasing (floats 0d0 2d0)) (end (floats 1d0 6d0)))
    ;; a jump on the upper level at the rate 2 D takes the coherence down at the rate D
    (let ((g (make-lindblad-generator nil (list (cons decay *lower*) (cons (* 2 dephasing) *upper*))))
          (all (+ decay (* 2 dephasing))) (mean (- 1 (exp (- (* decay end))))))
      (multiple-value-bind (photons g2 overlap) (photon-pulse-figures g #(0 1) *lower* 0 end :rate decay :tolerance 1d-7)
        (expect (close-p mean photons 1d-7))
        (expect (close-p 0 g2 1d-7))
        (let ((difference (- all (* 2 decay))))
          (when (> (abs difference) 1/100)
            (expect (close-p (/ (* 2 decay decay (- (/ (- 1 (exp (* -2 decay end))) (* 2 decay))
                                                    (/ (* (exp (- (* all end))) (- (exp (* difference end)) 1)) difference)))
                                (* all mean mean))
                             overlap 1d-6)))))))
  (multiple-value-bind (photons g2 overlap)
      (photon-pulse-figures (make-lindblad-generator nil (list (cons 1 *lower*) (cons 1/4 *upper*))) #(0 1) *lower* 0 40)
    (expect (close-p 1 photons 1d-6))
    (expect (close-p 0 g2 1d-6))
    (expect (close-p 4/5 overlap 1d-5))))

(deftest light-from-a-cavity
    (:suite sources :claim "N photons that leave a cavity have g2 = 1 - 1 / N and all overlap, and a coherent state has g2 = 1")
  (let* ((space (make-oscillator 4)) (a (lowering-operator space)) (g (make-lindblad-generator nil (list (cons 2 a)))))
    (dolist (count '(1 3))
      (multiple-value-bind (photons g2 overlap) (photon-pulse-figures g (basis-vector space count) a 0 9 :rate 2)
        (expect (close-p count photons 1d-6))
        (expect (close-p (- 1 (/ count)) g2 1d-6))
        (expect (close-p 1 overlap 1d-6)))))
  (let* ((space (make-oscillator 7)) (a (lowering-operator space)) (g (make-lindblad-generator nil (list (cons 2 a)))))
    (multiple-value-bind (photons g2 overlap) (photon-pulse-figures g (coherent-vector space 0.3d0) a 0 9 :rate 1)
      ;; at half of the rate of the jump half of the light is collected, which changes no other figure
      (expect (close-p 0.045d0 photons 1d-6))
      (expect (close-p 1 g2 1d-5))
      (expect (close-p 1 overlap 1d-5)))))

(defun kicked-atom (phase)
  "An atom that decays at the rate 1 under a short pulse of about half a turn with a PHASE."
  (list (cons (lambda (time) (* 5/4 (cos phase) (exp (- (expt (- time 1.5d0) 2))))) (pauli-operator :x))
        (cons (lambda (time) (* 5/4 (sin phase) (exp (- (expt (- time 1.5d0) 2))))) (pauli-operator :y))))

(deftest two-emitters-on-a-beam-splitter
    (:suite sources :claim "The overlap less g2 is the visibility that two emitters and a beam splitter show when all is computed as one system, on average over the phase between them")
  (multiple-value-bind (photons g2 overlap)
      (photon-pulse-figures (make-lindblad-generator (kicked-atom 0) (list (cons 1 *lower*))) #(1 0) *lower* 0 9 :tolerance 1d-5)
    (expect (< 0.05 g2 0.6))
    (let* ((space (make-product-space (qubit) (qubit))) (step 1/8) (count 72)
           (times (loop for k to count collect (* k step)))
           (first (operator-on space 0 *lower*)) (second (operator-on space 1 *lower*)) (root (sqrt 0.5d0))
           (c (plain-sum root first root second)) (d (plain-sum root first (- root) second)))
      (flet ((simpson (k last) (/ (cond ((or (= k 0) (= k last)) 1) ((oddp k) 4) (t 2)) 3))
             (coincidences (phase)
               (let ((g (make-lindblad-generator
                         (append (loop for (f . array) in (kicked-atom 0) collect (cons f (operator-on space 0 array)))
                                 (loop for (f . array) in (kicked-atom phase) collect (cons f (operator-on space 1 array))))
                         (list (cons 1 first) (cons 1 second)))))
                 (list (two-time-means g #(1 0 0 0) times times (plain-adjoint c) (plain-product (plain-adjoint d) d) c :tolerance 1d-6)
                       (two-time-means g #(1 0 0 0) times times (plain-adjoint d) (plain-product (plain-adjoint c) c) d :tolerance 1d-6)))))
        ;; the light is gone after the last time, so the delays may run beyond it
        (let ((mean (/ (loop for phase in (list 0 (/ pi 2) pi (* 3/2 pi))
                             sum (loop for means in (coincidences phase)
                                       sum (loop for i to count
                                                 sum (loop for j to count
                                                           sum (* step step (simpson i count) (simpson j count)
                                                                  (realpart (aref means i j)))))))
                       4)))
          (expect (close-p (- 1 (/ (* 2 mean) (expt photons 2))) (- overlap g2) 2d-3)))))))

(defun near-diagonal (array)
  "ARRAY with 0 in place of what isn't on the diagonal or beside it."
  (table (array-dimension array 0) (array-dimension array 1) (lambda (i j) (if (<= (abs (- i j)) 1) (aref array i j) 0))))

(defun above-diagonal (array)
  "ARRAY with 0 in place of what isn't just above the diagonal."
  (table (array-dimension array 0) (array-dimension array 1) (lambda (i j) (if (= j (1+ i)) (aref array i j) 0))))

(deftest pairs-of-times-at-once
    (:suite sources :trials 6 :claim "The integrals over all pairs of times are the same from one solution back in time as from one solution for each time of the first photon, for any operator and for a Hamiltonian and rates that change and jump in time")
  (with-prng (prng)
    (with-factors ((size (integers 2 3)) (counts (one-of '((2) (4 2)))))
      (let* ((g (make-lindblad-generator (list (cons 1 (near-diagonal (drawn-hermitian prng size)))
                                               (cons (lambda (time) (if (< time 1/2) (sin time) 1)) (near-diagonal (drawn-hermitian prng size))))
                                         (list (cons 1/8 (above-diagonal (drawn-array prng size size)))
                                               (cons (lambda (time) (if (< time 1/2) 0 (/ time 8))) (plain-adjoint (above-diagonal (drawn-array prng size size)))))
                                         :breakpoints '(1/2)))
             (v (call 'floating (call 'matrix-of (drawn-array prng size size)))) (state (drawn-state prng size)))
       (multiple-value-bind (maps added) (cl-oqs::%back-in-time g (call 'sparse-of v))
        (expect maps)
        (loop for count in counts
              for (mean pairs overlap) in (cl-oqs::%figures-for-counts g maps added state v 0.1d0 1d0 counts 1d-10 100000)
              do (multiple-value-bind (m g2 j) (cl-oqs::%pulse-integrals g state v 0.1d0 (cl-oqs::%panels (cl-oqs::%parts-of-time g 0.1d0 1d0) count) 1d-10 100000)
                   (expect (close-p m mean (* 1d-7 m)))
                   (expect (close-p g2 pairs (* 1d-6 (+ 1 g2))))
                   (expect (close-p j overlap (* 1d-6 (+ 1 j)))))))))))

(deftest breakpoints-in-a-pulse
    (:suite sources :claim "A pulse that is switched on and off is cut there, and few panels are enough")
  (let* ((g (make-lindblad-generator (cons (lambda (time) (if (< 1 time 2) (/ pi 2) 0)) (pauli-operator :x)) (list (cons 1 *lower*))
                                     :breakpoints '(1 2) :piecewise-constant t))
         (means (evolve-means g #(1 0) (loop for k to 800 collect (/ k 40)) (list *upper*) :tolerance 1d-10)))
    (multiple-value-bind (photons g2) (photon-pulse-figures g #(1 0) *lower* 0 20 :tolerance 1d-7)
      ;; Simpson's rule, on parts that end at the breakpoints
      (expect (close-p photons (/ (loop for k to 800 sum (* (cond ((member k '(0 800)) 1) ((oddp k) 4) (t 2)) (aref means k 0))) 120) 1d-5))
      (expect (< 0.01 g2 1)))))

(deftest figures-of-nothing
    (:suite sources :claim "Without light there are no figures, and wrong arguments are named")
  (let ((g (driven-atom 1)))
    (loop for (name thunk)
            in (list (list 'operator (lambda () (photon-pulse-figures (make-lindblad-generator nil (list (cons 1 *lower*))) #(1 0) *lower* 0 1)))
                     (list 'operator (lambda () (photon-pulse-figures g #(1 0) 1 0 1)))
                     (list 'generator (lambda () (photon-pulse-figures 1 #(1 0) *lower* 0 1)))
                     (list 'rate (lambda () (photon-pulse-figures g #(1 0) *lower* 0 1 :rate -1)))
                     (list 'tolerance (lambda () (photon-pulse-figures g #(1 0) *lower* 0 1 :tolerance 0)))
                     (list 'mean-photons (lambda () (photon-source-arguments -1 0 1)))
                     (list 'overlap (lambda () (photon-source-arguments 1 0 -1)))
                     (list 'g2 (lambda () (photon-source-arguments 1 "0" 1)))
                     (list 'extra-photon (lambda () (photon-source-arguments 1 0 1 :extra-photon :blue))))
          do (handler-case (progn (funcall thunk) (expect-equal name 'no-error))
               (argument-error (condition) (expect-equal (symbol-name name) (symbol-name (argument-error-name condition))))))
    (expect-signals dimension-mismatch (photon-pulse-figures g #(1 0) #2A((1)) 0 1))
    ;; a drive that jumps, and nobody says where
    (expect-signals step-limit-reached
      (photon-pulse-figures (make-lindblad-generator (cons (lambda (time) (if (< time 0.3d0) 1 0)) (pauli-operator :x)) (list (cons 1 *lower*)))
                     #(1 0) *lower* 0 1 :tolerance 1d-12))))

(deftest arguments-of-a-source
    (:suite sources :trials 30 :claim "The arguments for CL-PHOTONIC give back the visibility: M - g2 for extra photons like the main one, and M / (1 + r)^2 - g2 for others, with g2 = 2 r / (1 + r)^2; and what no such source can do is refused")
  (with-factors ((ratio (floats 0d0 1d0)) (overlap (floats 0d0 0.2d0)))
    (let ((g2 (/ (* 2 ratio) (expt (1+ ratio) 2))))
      (expect-equal (list :mean-photons 1/2 :g2 g2 :overlap overlap :extra-photon :identical) (photon-source-arguments 1/2 g2 overlap))
      (destructuring-bind (&key ((:overlap main)) &allow-other-keys)
          (photon-source-arguments 1/2 g2 overlap :extra-photon :distinguishable)
        (expect (close-p overlap (/ main (expt (1+ ratio) 2)) 1d-7)))
      (expect (photon-source-arguments (- (1+ ratio) 1d-6) g2 overlap))
      (expect-signals no-such-source (photon-source-arguments (+ ratio 1.0001d0) g2 overlap))))
  (expect-equal '(:mean-photons 1 :g2 0 :overlap 1 :extra-photon :identical)
                (photon-source-arguments (+ 1 1d-9) -1d-9 (+ 1 1d-9)))
  (expect-signals no-such-source (photon-source-arguments 1 2/3 1))
  (expect-signals no-such-source (photon-source-arguments 1 0 1.1d0))
  (expect-signals no-such-source (photon-source-arguments 1/2 1/3 0.9d0 :extra-photon :distinguishable)))
