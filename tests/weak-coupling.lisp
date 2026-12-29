;;;; tests/weak-coupling.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

(defun warm-bath (strength temperature)
  "The spectrum of a bath at TEMPERATURE that is as strong as the energy: STRENGTH W / (1 - e^(-W / TEMPERATURE))."
  (lambda (w) (if (< (abs w) 1d-9) (* strength temperature) (/ (* strength w) (- 1 (exp (- (/ w temperature))))))))

(defun thermal-state (hamiltonian temperature)
  "The state of a system with the real symmetric HAMILTONIAN in equilibrium at TEMPERATURE."
  (let ((array (back (call 'exponential (dense (plain-sum (/ -1d0 temperature) hamiltonian))))))
    (plain-sum (/ (plain-trace array)) array)))

(defun arrays-close-p (a b tolerance)
  "True when no entry of A differs from that of B by more than TOLERANCE."
  (loop for i below (array-total-size a) always (<= (abs (- (row-major-aref a i) (row-major-aref b i))) tolerance)))

(defparameter *three-energies* #2A((0 1/5 0) (1/5 1 1/3) (0 1/3 5/2))
  "A Hamiltonian of three levels with different gaps.")

(defparameter *touch* #2A((0 1 1/2) (1 1/4 1) (1/2 1 0))
  "How a bath touches those levels.")

(deftest pure-dephasing
    (:suite weak-coupling :trials 10 :claim "A bath that commutes with the Hamiltonian leaves the levels alone, and a coherence dies at half of S(0) times the square of the difference")
  (with-factors ((strength (floats 0.1d0 2d0)) (time (floats 0.1d0 3d0)))
    (let ((h #2A((0 0) (0 3))) (a #2A((1 0) (0 -1/2))) (state #2A((1/2 1/2) (1/2 1/2))))
      (dolist (maker (list #'make-bloch-redfield-generator #'make-secular-generator))
        (let ((final (first (evolve (funcall maker h (list (cons a (constantly strength)))) state (list time) :tolerance 1d-11))))
          (expect (close-p 1/2 (aref final 0 0) 1d-9))
          (expect (close-p (* 1/2 (exp (* time (- #C(0 3) (* 1/2 strength 9/4))))) (aref final 0 1) 1d-9)))))))

(deftest a-bath-in-equilibrium
    (:suite weak-coupling :trials 6 :claim "For a bath in equilibrium the steady state of both equations is the thermal one, however strong the coupling")
  (with-factors ((temperature (floats 0.3d0 3d0)))
    (let ((thermal (thermal-state *three-energies* temperature)))
      ;; with S(-w) = e^(-w / T) S(w) and the thermal state R, Q R = R Q*, so the four terms of the full equation cancel in pairs
      (dolist (maker (list #'make-secular-generator #'make-bloch-redfield-generator))
        (dolist (strength '(1/10 3))
          (expect (arrays-close-p thermal (steady-state (funcall maker *three-energies* (list (cons *touch* (warm-bath strength temperature))))) 1d-9)))))))

(deftest where-frequencies-are-far-apart
    (:suite weak-coupling :claim "The two equations agree as well as the rates are small beside the differences of the frequencies")
  (flet ((distance (strength)
           (let ((times (list (/ 1/2 strength))) (couplings (list (cons *touch* (warm-bath strength 1)))))
             (loop for a in (evolve (make-bloch-redfield-generator *three-energies* couplings) #(1 0 0) times)
                   for b in (evolve (make-secular-generator *three-energies* couplings) #(1 0 0) times)
                   maximize (loop for i below 9 maximize (abs (- (row-major-aref a i) (row-major-aref b i))))))))
    (expect (< (distance 1/500) 1d-2))
    (expect (< 3 (/ (distance 1/50) (distance 1/500)) 30))))

(deftest a-probability-below-zero
    (:suite weak-coupling :claim "The full equation can take a state to one with a negative probability, which the secular one never does; it keeps the trace and stays Hermitian")
  (let* ((h (plain-sum 1/4 (pauli-operator :z))) (couplings (list (cons (pauli-operator :x) (lambda (w) (if (plusp w) 1 0)))))
         (full (make-bloch-redfield-generator h couplings)) (secular (make-secular-generator h couplings))
         (state (vector (cos 0.3d0) (sin 0.3d0))) (times '(1/20 1/5 1/2 1 4)))
    (let ((states (evolve full state times :tolerance 1d-10)))
      (expect (notevery #'state-positive-p states))
      (dolist (state states)
        (expect (close-p 1 (plain-trace state) 1d-9))
        (expect (close-p (aref state 0 1) (conjugate (aref state 1 0)) 1d-12))))
    (expect (every #'state-positive-p (evolve secular state times)))))

(deftest solvers-of-a-full-equation
    (:suite weak-coupling :claim "Every solver for general generators takes the full equation, and they agree; those that need Lindblad form refuse it")
  (let* ((g (make-bloch-redfield-generator *three-energies* (list (cons *touch* (warm-bath 1/5 1)))))
         (by-steps (first (evolve g #(1 0 0) '(2) :tolerance 1d-11))) (by-exponential (first (evolve g #(1 0 0) '(2) :method :exponential))))
    (expect (arrays-close-p by-steps by-exponential 1d-9))
    (expect (close-p (aref by-steps 1 1) (aref (evolve-means g #(1 0 0) '(2) (list #2A((0 0 0) (0 1 0) (0 0 0))) :tolerance 1d-11) 0 0) 1d-9))
    (let ((steady (steady-state g)))
      (expect (arrays-close-p steady (first (evolve g steady '(5) :tolerance 1d-11)) 1d-9)))
    (loop for (name thunk) in (list (list 'generator (lambda () (run-trajectory g #(1 0 0) '(1))))
                                    (list 'generator (lambda () (evolution-channel g 0 1)))
                                    (list 'generator (lambda () (run-measurement g #(1 0 0) '(1) '()))))
          do (expect-signals unsupported-generator (funcall thunk)) (expect name))))

(deftest terms-of-a-bath-that-cancel
    (:suite weak-coupling :claim "Rounding that is left of terms which cancel is no relaxation")
  (let ((g (make-bloch-redfield-generator (plain-sum 0.1d0 (plain-identity 2))
                                          (loop for k from 1 to 3 collect (cons (plain-sum (* k 1.1d0) (plain-identity 2)) (constantly (/ 0.7d0 k)))))))
    (expect-equal 4 (handler-case (progn (steady-state g) 1) (several-steady-states (c) (several-steady-states-count c))))))

(deftest degenerate-levels
    (:suite weak-coupling :claim "Levels with the same energy, or the same gap, take part in one jump together")
  ;; an oscillator has one gap, so its bath gives the jumps a and a*, and nothing else
  (let* ((space (make-oscillator 4)) (h (number-operator space)) (x (plain-sum 1 (lowering-operator space) 1 (raising-operator space)))
         (g (make-secular-generator h (list (cons x (lambda (w) (if (plusp w) 2 1/3)))))))
    (expect-equal 2 (length (evolution-generator-jumps g)))
    (expect (evolution-generators-equal-p g (make-lindblad-generator h (list (cons 2 (lowering-operator space)) (cons 1/3 (raising-operator space)))) :tolerance 1d-9))))

(deftest wrong-arguments-of-weak-coupling
    (:suite weak-coupling :claim "Wrong arguments are named")
  (let ((h #2A((0 0) (0 1))) (x (pauli-operator :x)))
    (dolist (maker (list #'make-bloch-redfield-generator #'make-secular-generator))
      (loop for (name thunk)
              in (list (list 'hamiltonian (lambda () (funcall maker 1 '())))
                       (list 'couplings (lambda () (funcall maker h x)))
                       (list 'couplings (lambda () (funcall maker h (list x))))
                       (list 'couplings (lambda () (funcall maker h (list (cons x 1)))))
                       (list 'couplings (lambda () (funcall maker h (list (cons x (constantly :a)))))))
            do (handler-case (progn (funcall thunk) (expect-equal name 'no-error))
                 (argument-error (condition) (expect-equal (symbol-name name) (symbol-name (argument-error-name condition))))))
      (expect-signals not-hermitian (funcall maker *lower* '()))
      (expect-signals not-hermitian (funcall maker h (list (cons *lower* #'abs))))
      (expect-signals dimension-mismatch (funcall maker h (list (cons #2A((1)) #'abs))))
      (expect-signals negative-rate (funcall maker h (list (cons x (constantly -1))))))
    (expect-signals argument-error (make-secular-generator h '() :tolerance -1))
    (expect-signals argument-error (evolution-generator-matrix (make-bloch-redfield-generator h '()) :now))))
