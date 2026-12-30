;;;; src/generators.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Generators: what a state changes by in a moment of time.
;;;;
;;;; An EVOLUTION-GENERATOR is any linear map on states, which may change in time (ROADMAP.md, D2).
;;;; Evolution, steady states and correlations need no more.  A LINDBLAD-GENERATOR has a
;;;; Hamiltonian H and jumps, each a rate R and an operator L, and takes the state S to
;;;;
;;;;   -i [H, S] + sum of R (L S L* - (L* L S + S L* L) / 2).
;;;;
;;;; Channels and trajectories need that form.  With G = -i H - (sum of R L* L) / 2, it is
;;;; G S + S G* + (sum of R L S L*), which is how it is computed.
;;;;
;;;; The matrix of a map on states lists the entries of a state row by row, so that the
;;;; matrix of S -> A S B is the Kronecker product of A and the transpose of B.

(in-package #:cl-oqs)

;;; ------------------------------------------------------------------
;;; Any generator

(defclass evolution-generator ()
  ((dimension :initarg :dimension :reader evolution-generator-dimension
              :documentation "The dimension of the space.")
   (time-dependence :initarg :time-dependence :initform :constant :reader evolution-generator-time-dependence
                    :documentation ":CONSTANT, :PIECEWISE-CONSTANT, when it changes only at
the breakpoints, or :SMOOTH.")
   (breakpoints :initarg :breakpoints :initform '() :reader %breakpoints
                :documentation "The times, in rising order, at which it may jump or have a
kink.  Each solver ends a step there."))
  (:documentation "A linear map on states that says how they change in time.  A new kind of
generator is a subclass with a method on EVOLUTION-GENERATOR-ACTION."))

(defun evolution-generator-breakpoints (generator)
  "A fresh list of the times at which GENERATOR may jump or have a kink, in rising order."
  (copy-list (%breakpoints generator)))

(defgeneric evolution-generator-action (generator state &optional time)
  (:documentation "What GENERATOR gives for STATE at TIME: a fresh array.  STATE is a
two-dimensional array and needn't be a density matrix.  A method on a new kind of generator
gets an array and a real number, has to be linear in STATE, and changes nothing."))

(defgeneric evolution-generator-matrix (generator &optional time)
  (:documentation "The matrix of GENERATOR at TIME, as a fresh array.  It acts on the entries of a
state in row-major order, and has as many rows as there are."))

(defgeneric %action (generator exact)
  (:documentation "A function of a time, a target and a state, dense matrices in rationals when
EXACT is true and in floats otherwise.  It adds the action on the state to the target, and
returns the target.  It may keep work space, so only one thread can use it.")
  (:method ((generator evolution-generator) exact)
    "By EVOLUTION-GENERATOR-ACTION, through ordinary arrays."
    (lambda (time target state)
      (let ((action (matrix-of (evolution-generator-action generator (array-of state) time)
                               :operator 'evolution-generator-action)))
        (add-scaled target 1 (if exact action (floating action)))))))

(defgeneric %superoperator (generator time exact)
  (:documentation "EVOLUTION-GENERATOR-MATRIX as a dense matrix, in rationals when EXACT is true.")
  (:method ((generator evolution-generator) time exact)
    "Column by column, by the action on each matrix with a single 1."
    (let* ((size (evolution-generator-dimension generator))
           (entries (* size size))
           (action (%action generator exact))
           (result (zero-matrix entries entries exact)))
      (dotimes (place entries result)
        (let ((image (funcall action time (zero-matrix size size exact)
                              (reshaped (unit-column entries place exact) size size))))
          (add-product result 1 (reshaped image entries 1)
                       (transposed (unit-column entries place exact))))))))

(defgeneric evolution-generator-exact-p (generator)
  (:documentation "True when GENERATOR is computed in rationals on rational states.")
  (:method ((generator evolution-generator))
    "False, unless a kind of generator says otherwise."
    nil))

(defun %check-generator (operator value)
  "VALUE, a generator.  Anything else is an ARGUMENT-ERROR."
  (if (typep value 'evolution-generator) value (%refuse operator 'generator value "a generator")))

(defun %check-lindblad (operator value)
  "VALUE, a generator in Lindblad form.  Another generator is an UNSUPPORTED-GENERATOR."
  (%check-generator operator value)
  (unless (typep value 'lindblad-generator)
    (error 'unsupported-generator :operator operator :generator value
                                  :reason "it isn't in Lindblad form, with a Hamiltonian and jumps"))
  value)

(defmethod print-object ((generator evolution-generator) stream)
  "The class, the dimension and how GENERATOR changes in time."
  (print-unreadable-object (generator stream :type t)
    (format stream "of dimension ~D, ~(~A~)"
            (evolution-generator-dimension generator) (evolution-generator-time-dependence generator))))

;;; ------------------------------------------------------------------
;;; Generators in Lindblad form

(defclass lindblad-generator (evolution-generator)
  ((terms :initarg :terms :reader %terms
          :documentation "The terms of the Hamiltonian, conses (COEFFICIENT . MATRIX) of a real
number or a function of time, and a sparse Hermitian matrix.")
   (jumps :initarg :jumps :reader %jumps
          :documentation "The jumps, conses (RATE . MATRIX) of a real number that isn't negative,
or a function of time, and a sparse matrix.")
   (parts :initform '() :accessor %parts-made
          :documentation "The LINDBLAD-PARTS made so far, in a list with those in rationals or NIL
first, and those in floats or NIL second."))
  (:documentation "A generator with a Hamiltonian and jumps, each a rate and an operator."))

(defstruct (lindblad-parts (:copier nil) (:predicate nil))
  "What the action of a Lindblad generator is computed from: G as the sparse matrix CONSTANT and
conses (FUNCTION . MATRIX) in VARYING, and the jumps as lists (RATE L L*)."
  (constant nil :read-only t)
  (varying '() :read-only t)
  (jumps '() :read-only t))

(defun %function-designator-p (value)
  "True when VALUE is a function or a symbol that names one."
  (or (functionp value) (and (symbolp value) value (fboundp value) t)))

(defun %coefficient-at (coefficient time)
  "The value at TIME of COEFFICIENT, a number or a function of time."
  (if (numberp coefficient)
      coefficient
      (let ((value (funcall coefficient time)))
        (if (%finite-real-p value)
            value
            (%refuse 'make-lindblad-generator 'coefficient value
                     (format nil "a finite real number at the time ~S" time))))))

(defun %rate-at (rate time)
  "The value at TIME of RATE, a number or a function of time.  A negative one is a NEGATIVE-RATE."
  (let ((value (%coefficient-at rate time)))
    (when (minusp value) (error 'negative-rate :rate value :time time))
    value))

(defun %check-term (term)
  "TERM of a Hamiltonian, an array or a cons (COEFFICIENT . ARRAY), as a cons (COEFFICIENT . MATRIX)
with a sparse matrix."
  (let* ((coefficient (if (consp term) (car term) 1))
         (array (if (consp term) (cdr term) term)))
    (unless (or (%finite-real-p coefficient) (%function-designator-p coefficient))
      (%refuse 'make-lindblad-generator 'hamiltonian coefficient
               "a real number or a function of time as the coefficient of a term"))
    (cons coefficient
          (sparse-of (%check-hermitian 'make-lindblad-generator
                                       (%square-matrix 'make-lindblad-generator 'hamiltonian array))))))

(defun %check-jump (jump)
  "JUMP, a cons (RATE . ARRAY), with a sparse matrix in place of the array."
  (unless (and (consp jump) (or (%finite-real-p (car jump)) (%function-designator-p (car jump))))
    (%refuse 'make-lindblad-generator 'jumps jump
             "a cons (RATE . OPERATOR) with a real number or a function of time as its rate"))
  (when (and (realp (car jump)) (minusp (car jump)))
    (error 'negative-rate :operator 'make-lindblad-generator :rate (car jump) :time nil))
  (cons (car jump)
        (sparse-of (%square-matrix 'make-lindblad-generator 'jumps (cdr jump)))))

(defun %check-breakpoints (operator breakpoints)
  "The times in the list BREAKPOINTS in rising order, each once."
  (%check-list operator 'breakpoints breakpoints)
  (dolist (time breakpoints) (%check-real operator 'breakpoints time))
  (remove-duplicates (sort (copy-list breakpoints) #'<) :test #'=))

(defun make-lindblad-generator (hamiltonian jumps &key breakpoints piecewise-constant)
  "The generator with HAMILTONIAN and the list JUMPS, in units in which h-bar is 1.

HAMILTONIAN is a Hermitian array, or a list of terms that are added up, or NIL for none.  A term is
an array, or a cons (COEFFICIENT . ARRAY) of a Hermitian array and a real number or a function that
gives one for a time.  Each member of JUMPS is a cons (RATE . OPERATOR) of a real number that isn't
negative, or a function that gives one for a time, and an array.

BREAKPOINTS is a list of the times at which a coefficient or a rate jumps or has a kink.  Every
solver ends a step there.  With PIECEWISE-CONSTANT the functions are constant between them, and are
only called at times in between.

Signals NOT-HERMITIAN, NEGATIVE-RATE, DIMENSION-MISMATCH or ARGUMENT-ERROR."
  (without-underflow
    (let* ((terms (mapcar #'%check-term
                          (cond ((null hamiltonian) '())
                                ((and (consp hamiltonian) (arrayp (cdr hamiltonian))) (list hamiltonian))
                                ((listp hamiltonian)
                                 (%check-list 'make-lindblad-generator 'hamiltonian hamiltonian))
                                (t (list hamiltonian)))))
           (jumps (mapcar #'%check-jump (%check-list 'make-lindblad-generator 'jumps jumps)))
           (breakpoints (%check-breakpoints 'make-lindblad-generator breakpoints))
           (all (append terms jumps)))
      (unless all
        (%refuse 'make-lindblad-generator 'hamiltonian hamiltonian "a Hamiltonian when there are no jumps"))
      (let ((size (matrix-rows (cdr (first all)))))
        (loop for (nil . matrix) in all
              unless (= size (matrix-rows matrix))
                do (error 'dimension-mismatch :operator 'make-lindblad-generator
                                              :expected (list size size)
                                              :actual (list (matrix-rows matrix) (matrix-rows matrix))))
        (make-instance 'lindblad-generator
                       :dimension size :terms terms :jumps jumps :breakpoints breakpoints
                       :time-dependence (cond ((every #'numberp (mapcar #'car all)) :constant)
                                              (piecewise-constant :piecewise-constant)
                                              (t :smooth)))))))

(defmethod evolution-generator-exact-p ((generator lindblad-generator))
  "True when every operator, coefficient and rate is rational, and none depends on time."
  (loop for (weight . matrix) in (append (%terms generator) (%jumps generator))
        always (and (rationalp weight) (exact-p matrix))))

(defun %make-parts (generator exact)
  "The LINDBLAD-PARTS of GENERATOR, in rationals when EXACT is true."
  (let ((size (evolution-generator-dimension generator)) (constant '()) (varying '()) (jumps '()))
    (flet ((kind (matrix) (if exact matrix (floating matrix)))
           (part (weight factor matrix)
             ;; FACTOR times WEIGHT times MATRIX, a part of G
             (if (numberp weight)
                 (push (scaled (* weight factor) matrix) constant)
                 (push (cons weight (sparse-of (scaled factor matrix))) varying))))
      (loop for (coefficient . matrix) in (%terms generator)
            do (part coefficient #C(0 -1) (kind matrix)))
      (loop for (rate . matrix) in (%jumps generator)
            for operator = (kind matrix)
            for adjoint = (adjoint operator)
            do (part rate -1/2 (product adjoint operator))
               (unless (eql rate 0) (push (list rate operator adjoint) jumps)))
      (make-lindblad-parts
       :constant (sparse-of (combination (cons 1 (loop for nil in constant collect 1))
                                         (cons (zero-matrix size size exact) constant)))
       :varying (nreverse varying)
       :jumps (nreverse jumps)))))

(defun %lindblad-parts (generator exact)
  "The LINDBLAD-PARTS of GENERATOR, in rationals when EXACT is true, made only once."
  (let ((made (%parts-made generator)))
    (or (getf made (if exact :exact :float))
        (let ((parts (%make-parts generator exact)))
          (setf (%parts-made generator) (list* (if exact :exact :float) parts made))
          parts))))

(defun %add-effective (parts time target scale state)
  "Add SCALE times G STATE to TARGET, for G of PARTS at TIME."
  (add-product target scale (lindblad-parts-constant parts) state)
  (loop for (weight . matrix) in (lindblad-parts-varying parts)
        do (add-product target (* scale (%coefficient-at weight time)) matrix state))
  target)

(defun %add-jumps (parts time target scale state work)
  "Add SCALE times the sum of R L STATE L* over the jumps of PARTS at TIME to TARGET, with the matrix
WORK as work space."
  (loop for (rate operator adjoint) in (lindblad-parts-jumps parts)
        for value = (%rate-at rate time)
        do (unless (zerop value)
             (clear work)
             (add-product work 1 operator state)
             (add-product target (* scale value) work adjoint)))
  target)

(defun %parts-action (parts size exact)
  "G S + S G*, and the jumps, for any matrix S and the G and jumps of PARTS: a function like that of %ACTION."
  (let ((work (zero-matrix size size exact)))
    (lambda (time target state)
      (%add-effective parts time target 1 state)
      ;; S G* is the adjoint of G S*
      (clear work)
      (%add-effective parts time work 1 (adjoint state))
      (add-scaled target 1 (adjoint work))
      (%add-jumps parts time target 1 state work))))

(defmethod %action ((generator lindblad-generator) exact)
  "From its parts."
  (%parts-action (%lindblad-parts generator exact) (evolution-generator-dimension generator) exact))

(defmethod %superoperator ((generator lindblad-generator) time exact)
  "By Kronecker products."
  (let* ((parts (%lindblad-parts generator exact))
         (size (evolution-generator-dimension generator))
         (one (identity-matrix size exact))
         (target (zero-matrix (* size size) (* size size) exact)))
    (flet ((effective (scale matrix)
             (add-kronecker target scale matrix one)
             (add-kronecker target scale one (conjugated matrix))))
      (effective 1 (lindblad-parts-constant parts))
      (loop for (weight . matrix) in (lindblad-parts-varying parts)
            do (effective (%coefficient-at weight time) matrix)))
    (loop for (rate operator nil) in (lindblad-parts-jumps parts)
          do (add-kronecker target (%rate-at rate time) operator (conjugated operator)))
    target))

(defmethod evolution-generator-action ((generator lindblad-generator) state &optional (time 0))
  "In rationals when GENERATOR and STATE are, and in floats otherwise."
  (without-underflow
    (let* ((size (evolution-generator-dimension generator))
           (state (%matrix 'evolution-generator-action 'state state :dimension size))
           (exact (and (exact-p state) (evolution-generator-exact-p generator))))
      (%check-real 'evolution-generator-action 'time time)
      (array-of (funcall (%action generator exact) time (zero-matrix size size exact)
                         (if exact state (floating state)))))))

(defmethod evolution-generator-matrix ((generator evolution-generator) &optional (time 0))
  "In rationals when GENERATOR is, and in floats otherwise."
  (without-underflow
    (%check-real 'evolution-generator-matrix 'time time)
    (array-of (%superoperator generator time (evolution-generator-exact-p generator)))))

(defun evolution-generator-hamiltonian (generator &optional (time 0))
  "The Hamiltonian of the Lindblad GENERATOR at TIME, as a fresh array."
  (without-underflow
    (%check-lindblad 'evolution-generator-hamiltonian generator)
    (%check-real 'evolution-generator-hamiltonian 'time time)
    (let ((size (evolution-generator-dimension generator)) (terms (%terms generator)))
      (array-of (combination (cons 1 (loop for (weight) in terms collect (%coefficient-at weight time)))
                             (cons (zero-matrix size size t) (mapcar #'cdr terms)))))))

(defun evolution-generator-jumps (generator &optional (time 0))
  "The jumps of the Lindblad GENERATOR at TIME, in the order in which they were given: a fresh list
of conses (RATE . OPERATOR) of a real number and a fresh array."
  (%check-lindblad 'evolution-generator-jumps generator)
  (%check-real 'evolution-generator-jumps 'time time)
  (loop for (rate . matrix) in (%jumps generator)
        collect (cons (%rate-at rate time) (array-of matrix))))

(defun evolution-generators-equal-p (a b &key (time 0) (tolerance 1d-12))
  "True when the generators A and B do the same to every state at TIME.  Their Hamiltonians and
jumps may still differ, since one generator can be split into them in many ways.  In floats the
largest difference between their matrices may be TOLERANCE times the largest entry; when both are
exact there may be none."
  (without-underflow
    (%check-generator 'evolution-generators-equal-p a)
    (%check-generator 'evolution-generators-equal-p b)
    (%check-real 'evolution-generators-equal-p 'time time)
    (%check-real 'evolution-generators-equal-p 'tolerance tolerance :least 0)
    (and (= (evolution-generator-dimension a) (evolution-generator-dimension b))
         (let* ((exact (and (evolution-generator-exact-p a) (evolution-generator-exact-p b)))
                (first (%superoperator a time exact))
                (second (%superoperator b time exact))
                (difference (largest-entry (combination '(1 -1) (list first second)))))
           (<= difference (if exact 0 (* tolerance (max (largest-entry first) (largest-entry second)))))))))

;;; ------------------------------------------------------------------
;;; Generators from a matrix of coefficients

(defun %check-traceless (operators)
  "Signal NOT-TRACELESS unless each of the matrices OPERATORS has the trace 0."
  (loop for matrix in operators
        for index from 0
        for trace = (matrix-trace matrix)
        for limit = (if (exact-p matrix) 0 (* *hermitian-tolerance* (largest-entry matrix)))
        when (> (abs trace) limit)
          do (error 'not-traceless :operator 'make-evolution-generator-from-coefficients :index index :trace trace)))

(defun %check-independent (arrays operators)
  "Signal ARGUMENT-ERROR, with ARRAYS as the value, unless the matrices OPERATORS are linearly
independent: when the matrix of their inner products has full rank."
  (let ((gram (make-array (list (length operators) (length operators)))))
    (loop for a in operators
          for i from 0
          do (loop for b in operators
                   for j from 0
                   do (setf (aref gram i j) (inner-product a b))))
    (unless (= (length operators) (factorisation-rank (factorise (matrix-of gram))))
      (%refuse 'make-evolution-generator-from-coefficients 'operators arrays "a list of linearly independent arrays"))))

(defun make-evolution-generator-from-coefficients (hamiltonian coefficients operators)
  "The Lindblad generator with HAMILTONIAN, as in MAKE-LINDBLAD-GENERATOR, and the rest
sum of A[i, j] (F_i S F_j* - (F_j* F_i S + S F_j* F_i) / 2) on a state S, where A is the Hermitian
array COEFFICIENTS and F_i the members of the list OPERATORS, linearly independent arrays of trace 0.
It is a generator of channels exactly when A has no negative eigenvalue, and signals NOT-POSITIVE
otherwise.  Its jumps come from A = sum of D V V*: each has the rate D and the operator
sum of V_i F_i.  They are rational when all of the input is."
  (without-underflow
    (%check-list 'make-evolution-generator-from-coefficients 'operators operators)
    (unless operators
      (%refuse 'make-evolution-generator-from-coefficients 'operators operators "a list of at least one array"))
    (let* ((matrices (loop for array in operators
                           collect (%square-matrix 'make-evolution-generator-from-coefficients 'operators array)))
           (exact (every #'exact-p matrices))
           (matrices (if exact matrices (mapcar #'floating matrices)))
           (size (matrix-rows (first matrices)))
           (a (%check-hermitian 'make-evolution-generator-from-coefficients
                                (%matrix 'make-evolution-generator-from-coefficients 'coefficients coefficients
                                         :dimension (length operators)))))
      (dolist (matrix matrices)
        (unless (= size (matrix-rows matrix))
          (error 'dimension-mismatch :operator 'make-evolution-generator-from-coefficients
                                     :expected (list size size)
                                     :actual (list (matrix-rows matrix) (matrix-rows matrix)))))
      (%check-traceless matrices)
      (%check-independent operators matrices)
      (make-lindblad-generator
       hamiltonian
       (loop for (rate . column) in (ldl a)
             do (when (minusp rate)
                  (error 'not-positive :operator 'make-evolution-generator-from-coefficients :weight rate))
             collect (cons rate (array-of (combination (coerce (%column-vector column) 'list) matrices))))))))
