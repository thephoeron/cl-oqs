;;;; tests/generators.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

(defun plain-lindblad (hamiltonian jumps state)
  "The Lindblad form by its definition: -i [H, S] and, for each cons (RATE . L) of JUMPS,
RATE (L S L* - (L* L S + S L* L) / 2)."
  (let ((sum (plain-sum #C(0 -1) (commutator hamiltonian state))))
    (loop for (rate . l) in jumps
          for square = (plain-product (plain-adjoint l) l)
          do (setf sum (plain-sum 1 sum rate (plain-product l state (plain-adjoint l))
                                  (* -1/2 rate) (plain-product square state)
                                  (* -1/2 rate) (plain-product state square))))
    sum))

(defun drawn-rate (prng)
  "A rational from 0 to 3, now and then 0."
  (/ (prng-below prng 10) 3))

(defun drawn-jumps (prng size &key floats)
  "Up to three drawn jumps on SIZE levels."
  (loop repeat (prng-below prng 4)
        collect (cons (if floats (float (drawn-rate prng) 1d0) (drawn-rate prng))
                      (drawn-array prng size size :floats floats))))

(defun as-row (array)
  "The entries of ARRAY in row-major order, as a matrix of one column."
  (table (array-total-size array) 1 (lambda (i j) (declare (ignore j)) (row-major-aref array i))))

(defclass plain-generator (evolution-generator)
  ((hamiltonian :initarg :hamiltonian :reader plain-hamiltonian :documentation "An array.")
   (jumps :initarg :jumps :reader plain-jumps :documentation "Conses of a rate and an array."))
  (:documentation "A generator as a user of the library would write one: with an action, and
nothing else."))

(defmethod evolution-generator-action ((generator plain-generator) state &optional (time 0))
  "By the definition."
  (declare (ignore time))
  (plain-lindblad (plain-hamiltonian generator) (plain-jumps generator) state))

(deftest lindblad-by-the-definition
    (:suite generators :trials 60 :claim "The action and the matrix of a Lindblad generator are those of the definition on any matrix, exactly in rationals")
  (with-prng (prng)
    (let* ((n (1+ (prng-below prng 4)))
           (h (drawn-hermitian prng n :floats floats)) (jumps (drawn-jumps prng n :floats floats))
           (state (drawn-array prng n n :floats floats))
           (g (make-lindblad-generator h jumps))
           (expected (plain-lindblad h jumps state))
           (matrix (evolution-generator-matrix g)))
      (expect-equal n (evolution-generator-dimension g))
      (expect-equal :constant (evolution-generator-time-dependence g))
      (expect-equal (not floats) (evolution-generator-exact-p g))
      (flet ((is (actual expected)
               (expect (if floats (close-p actual expected 1d-11) (same-p actual expected)))))
        (is (evolution-generator-action g state) expected)
        (is (plain-product matrix (as-row state)) (as-row expected))
        (is (evolution-generator-hamiltonian g) h)
        (loop for (rate . l) in jumps
              for (rate2 . l2) in (evolution-generator-jumps g)
              do (expect (= rate rate2))
                 (is l2 l))
        (expect-equal (length jumps) (length (evolution-generator-jumps g)))
        ;; a rational state and a generator in floats, and the other way round
        (expect (close-p (evolution-generator-action g (in-floats state)) expected 1d-11))))))

(deftest states-stay-states
    (:suite generators :trials 40 :claim "For rational input the change of a state has the trace 0 and is its own adjoint, exactly")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (n (1+ (prng-below prng 4)))
           (g (make-lindblad-generator (drawn-hermitian prng n) (drawn-jumps prng n)))
           (change (evolution-generator-action g (drawn-state prng n))))
      (expect-equal 0 (plain-trace change))
      (expect (same-p change (plain-adjoint change))))))

(deftest floats-agree-with-rationals
    (:suite generators :trials 30 :claim "The same generator in floats and in rationals has the same matrix, to rounding")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (n (1+ (prng-below prng 3)))
           (h (drawn-hermitian prng n)) (jumps (drawn-jumps prng n))
           (exact (make-lindblad-generator h jumps))
           (floating (make-lindblad-generator (in-floats h) jumps)))
      (expect (evolution-generator-exact-p exact))
      (expect (not (evolution-generator-exact-p floating)))
      (expect (close-p (evolution-generator-matrix exact) (evolution-generator-matrix floating) 1d-12)))))

(deftest a-generator-of-ones-own
    (:suite generators :trials 20 :claim "A subclass of EVOLUTION-GENERATOR with nothing but an action has the matrix of that action, and counts as equal to the same generator in Lindblad form")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (n (+ 2 (prng-below prng 2)))
           (h (drawn-hermitian prng n)) (jumps (drawn-jumps prng n))
           (own (make-instance 'plain-generator :dimension n :hamiltonian h :jumps jumps))
           (g (make-lindblad-generator h jumps)))
      (expect (not (evolution-generator-exact-p own)))
      (expect-equal '(:constant ()) (list (evolution-generator-time-dependence own) (evolution-generator-breakpoints own)))
      (expect (close-p (evolution-generator-matrix own) (evolution-generator-matrix g) 1d-12))
      (expect (evolution-generators-equal-p own g :tolerance 1d-10))
      (expect-signals unsupported-generator (evolution-generator-jumps own))
      (expect-signals unsupported-generator (evolution-generator-hamiltonian own)))))

(deftest one-generator-has-many-splits
    (:suite generators :trials 40 :claim "Shifting a jump by a multiple of 1 with the Hamiltonian that makes up for it, or turning two jumps into each other, gives an equal generator, exactly; another rate doesn't")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (n (+ 2 (prng-below prng 2)))
           (h (drawn-hermitian prng n)) (l (drawn-array prng n n)) (m (drawn-array prng n n))
           (rate (1+ (drawn-rate prng))) (c (drawn-number prng))
           (g (make-lindblad-generator h (list (cons rate l) (cons rate m))))
           ;; L + C and H + RATE (conj(C) L - C L*) / 2i do the same as L and H
           (shifted (make-lindblad-generator
                     (plain-sum 1 h (* rate (conjugate c) #C(0 -1/2)) l (* rate c #C(0 1/2)) (plain-adjoint l))
                     (list (cons rate (plain-sum 1 l c (plain-identity n))) (cons rate m))))
           (turned (make-lindblad-generator
                    h (list (cons rate (plain-sum 3/5 l #C(0 4/5) m)) (cons rate (plain-sum #C(0 4/5) l 3/5 m)))))
           (other (make-lindblad-generator h (list (cons (+ rate 1/1000000000) l) (cons rate m)))))
      (expect (evolution-generators-equal-p g shifted))
      (expect (evolution-generators-equal-p g turned))
      (expect-equal (equalp (evolution-generator-matrix g) (evolution-generator-matrix other)) (evolution-generators-equal-p g other))
      (expect (evolution-generators-equal-p g (make-lindblad-generator (in-floats h) (list (cons rate l) (cons (+ rate 1d-14) m)))))
      (expect (not (evolution-generators-equal-p g (make-lindblad-generator nil (list (cons 1 (plain-identity (1+ n)))))))))))

(deftest coefficients-by-the-definition
    (:suite generators :trials 40 :claim "A generator from a matrix of coefficients does what the double sum says, exactly in rationals")
  (with-prng (prng)
    (let* ((n (+ 2 (prng-below prng 2))) (count (1+ (prng-below prng 3)))
           (operators (loop repeat count
                            for a = (drawn-array prng n n)
                            for traceless = (plain-sum 1 a (- (/ (plain-trace a) n)) (plain-identity n))
                            collect (if floats (in-floats traceless) traceless)))
           (a (drawn-positive prng count count :floats floats))
           (h (drawn-hermitian prng n :floats floats))
           (state (drawn-array prng n n :floats floats)))
      ;; drawn operators are now and then dependent, and then they are refused
      (if (= count (plain-rank (table count (* n n) (lambda (i j) (row-major-aref (nth i operators) j))) floats))
        (let ((g (make-evolution-generator-from-coefficients h a operators))
              (expected (plain-sum #C(0 -1) (commutator h state))))
          (dotimes (i count)
            (dotimes (j count)
              (let* ((left (nth i operators)) (right (plain-adjoint (nth j operators)))
                     (square (plain-product right left)))
                (setf expected (plain-sum 1 expected (aref a i j) (plain-product left state right)
                                          (* -1/2 (aref a i j)) (plain-product square state)
                                          (* -1/2 (aref a i j)) (plain-product state square))))))
          (let ((actual (evolution-generator-action g state)))
            (expect (if floats (close-p actual expected 1d-10) (same-p actual expected)))))
          (expect-signals argument-error (make-evolution-generator-from-coefficients h a operators))))))

(deftest coefficients-that-make-no-generator
    (:suite generators :claim "A matrix of coefficients with a negative eigenvalue, operators with a trace and dependent operators are each refused in their own way")
  (let ((x (pauli-operator :x)) (y (pauli-operator :y)) (z (pauli-operator :z)))
    (flet ((made (a &rest operators) (make-evolution-generator-from-coefficients nil a operators)))
      (expect-signals not-positive (made #2A((1 2) (2 1)) x y))
      (expect-signals not-positive (made #2A((1d0 2) (2 1)) x y))
      (expect-signals not-positive (made #2A((-1/1000000000000)) x))
      (expect (made #2A((1 1) (1 1)) x y) "an eigenvalue of 0 is fine")
      (let ((c (handler-case (made #2A((1 0) (0 1)) x (plain-sum 1 z 1/2 (plain-identity 2))) (not-traceless (c) c))))
        (expect-equal '(1 1 make-evolution-generator-from-coefficients)
                      (list (not-traceless-index c) (not-traceless-trace c) (oqs-condition-operator c))))
      (expect-signals argument-error (made #2A((1 0 0) (0 1 0) (0 0 1)) x y (plain-sum 1 x -2 y)))
      (expect-signals argument-error (made #2A((1))))
      (expect-signals not-hermitian (made #2A((1 1) (0 1)) x y))
      (expect-signals dimension-mismatch (made #2A((1)) x y))
      (expect-signals dimension-mismatch (made #2A((1 0) (0 1)) x #2A((0 1 0) (0 0 0) (0 0 0)))))))

(deftest generators-in-time
    (:suite generators :trials 20 :claim "Coefficients and rates that are functions have their values of the moment, in the action, the matrix and the parts")
  (with-factors ((time (floats 0d0 3d0)) (seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (a (drawn-hermitian prng 2)) (b (drawn-hermitian prng 2))
           (l (drawn-array prng 2 2)) (state (drawn-array prng 2 2))
           (g (make-lindblad-generator (list a (cons #'sin b) (cons 2 b))
                                       (list (cons (lambda (time) (* time time)) l) (cons 1/2 a))
                                       :breakpoints '(2 1 1 1/2)))
           (h (plain-sum 1 a (+ 2 (sin time)) b))
           (jumps (list (cons (* time time) l) (cons 1/2 a)))
           (expected (plain-lindblad h jumps state)))
      (expect (close-p (evolution-generator-action g state time) expected 1d-11))
      (expect (close-p (plain-product (evolution-generator-matrix g time) (as-row state)) (as-row expected) 1d-11))
      (expect (close-p (evolution-generator-hamiltonian g time) h))
      (expect (close-p (* time time) (car (first (evolution-generator-jumps g time)))))
      (expect-equal '(:smooth (1/2 1 2) nil)
                    (list (evolution-generator-time-dependence g) (evolution-generator-breakpoints g) (evolution-generator-exact-p g))))))

(deftest what-a-generator-says-of-itself
    (:suite generators :claim "A generator says how it changes in time, prints it, and hands out copies")
  (let* ((x (pauli-operator :x))
         (g (make-lindblad-generator (cons 'signum x) nil :breakpoints '(1 2) :piecewise-constant t))
         (breaks (evolution-generator-breakpoints g)))
    (expect-equal :piecewise-constant (evolution-generator-time-dependence g))
    (setf (first breaks) 7)
    (expect-equal '(1 2) (evolution-generator-breakpoints g))
    (expect (typep g 'lindblad-generator))
    (expect (search "of dimension 2, piecewise-constant" (princ-to-string g)))
    (expect-equal :constant (evolution-generator-time-dependence (make-lindblad-generator x nil :piecewise-constant t)))
    (expect (same-p #2A((0 0) (0 0)) (evolution-generator-hamiltonian (make-lindblad-generator nil (list (cons 1 x))))))))

(deftest generators-refuse-nonsense
    (:suite generators :claim "What makes no generator is refused with the condition that says why")
  (let ((x (pauli-operator :x)) (g (make-lindblad-generator (pauli-operator :x) nil)))
    (flet ((made (h jumps &rest keys) (apply #'make-lindblad-generator h jumps keys)))
      (expect-signals not-hermitian (made #2A((0 1) (0 0)) nil))
      (expect-signals not-hermitian (made (list x #2A((0 1/1000000000000) (0 0))) nil))
      (expect-no-signal (made #2A((0 1d0) (1.00000000000001d0 0)) nil))
      (expect-signals not-hermitian (made #2A((0 1d0) (1.000001d0 0)) nil))
      (let ((c (handler-case (made x (list (cons -1/2 x))) (negative-rate (c) c))))
        (expect-equal '(-1/2 nil make-lindblad-generator)
                      (list (negative-rate-rate c) (negative-rate-time c) (oqs-condition-operator c))))
      (let ((c (handler-case (evolution-generator-action (made x (list (cons #'- x))) x 3) (negative-rate (c) c))))
        (expect-equal '(-3 3) (list (negative-rate-rate c) (negative-rate-time c))))
      (expect-signals dimension-mismatch (made x (list (cons 1 #2A((1))))))
      (expect-signals argument-error (made nil nil))
      (expect-signals argument-error (made #2A((1 0)) nil))
      (expect-signals argument-error (made (cons :fast x) nil))
      (expect-signals argument-error (made x (list x)))
      (expect-signals argument-error (made x (list (cons 'no-such-function x))))
      (expect-signals argument-error (made x '(1 . 2)))
      (expect-signals argument-error (made (cons (constantly #C(0 1)) x) nil :breakpoints 3))
      (expect-signals argument-error (evolution-generator-action (made (cons (constantly #C(0 1)) x) nil) x))
      (expect-signals argument-error (evolution-generator-action g 3))
      (expect-signals argument-error (evolution-generator-action g x #C(0 1)))
      (expect-signals dimension-mismatch (evolution-generator-action g #2A((1))))
      (expect-signals argument-error (evolution-generators-equal-p g 3))
      (expect-signals argument-error (evolution-generators-equal-p g g :tolerance -1))
      (expect-signals argument-error (evolution-generator-jumps 3)))))
