;;;; tests/loops.lisp

;;;; Copyright (c) 2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The forms of the innermost loops.  Each form that this processor can run has to give the bits of the plain ones, and those with a
;;;; fused multiply-add the same numbers but for the rounding (ROADMAP.md, D17).  On every Lisp but SBCL there is only the plain form,
;;;; and these tests compare it with itself.

(in-package #:cl-oqs/tests)

(defun drawn-numbers (prng count)
  "A vector of COUNT double-floats, from PRNG."
  (let ((numbers (make-array count :element-type 'double-float)))
    (dotimes (i count numbers)
      (setf (aref numbers i) (float (realpart (drawn-number prng)) 1d0)))))

(defun every-form ()
  "The forms of the loops that don't fuse, and then those that do, but for the plain ones."
  (append (remove cl-oqs/matrices::*plain-loops* cl-oqs/matrices::*loops-here*) cl-oqs/matrices::*fused-loops-here*))

(defun forms-agree-p (form expected results)
  "True when each vector in RESULTS has the bits of that in EXPECTED, or numbers near them when FORM fuses."
  (if (member form cl-oqs/matrices::*fused-loops-here*)
      (every (lambda (a b) (every (lambda (x y) (<= (abs (- x y)) (* 1d-13 (1+ (abs x))))) a b)) expected results)
      (equalp expected results)))

(defun with-form (form function)
  "The values of FUNCTION with the loops of FORM."
  (let ((cl-oqs/matrices::*loops* form)) (funcall function)))

(deftest forms-of-the-products
    (:suite contract :trials 40 :claim "Products with a dense or a sparse first factor are the same in every form of the loops, for any size")
  (with-prng (prng)
    (with-factors ((rows (integers 1 21)) (inner (one-of '(1 2 7 63 64 65))) (columns (integers 1 37)) (scale (one-of '(1 #C(1/2 -2)))))
      (let* ((a (dense (drawn-array prng rows inner :floats t))) (b (dense (drawn-array prng inner columns :floats t)))
             (start (dense (drawn-array prng rows columns :floats t))))
        (dolist (left (list a (call 'sparse-of a)))
          (flet ((computed () (halves (call 'add-product (call 'copy-of start) scale left b))))
            (let ((expected (with-form cl-oqs/matrices::*plain-loops* #'computed)))
              (dolist (form (every-form))
                (expect (forms-agree-p form expected (with-form form #'computed))
                        (string (cl-oqs/matrices::loops-name form)))))))))))

(deftest forms-of-the-sums
    (:suite contract :trials 40 :claim "Sums of states and the sizes of errors are the same in every form of the loops, for any length and place")
  (with-prng (prng)
    (with-factors ((count (one-of '(1 3 8 21 255 256 300))) (low (integers 0 9)) (terms (integers 0 7)) (in-place (booleans)))
      (let* ((size (+ low count 5)) (base (drawn-numbers prng size)) (rows (coerce (loop repeat terms collect (drawn-numbers prng size)) 'simple-vector))
             (weights (drawn-numbers prng 7)) (vectors (loop repeat 6 collect (drawn-numbers prng (+ size count)))))
        (flet ((sum ()
                 (let* ((base (copy-seq base)) (target (if in-place base (drawn-numbers prng 0)))
                        (target (if in-place target (copy-seq (first vectors)))))
                   (funcall (cl-oqs/matrices::loops-sum cl-oqs/matrices::*loops*) target base weights rows terms low (+ low count))
                   (list target)))
               (errors ()
                 (let ((sums (make-array 8 :element-type 'double-float :initial-element 0d0)))
                   (apply (cl-oqs/matrices::loops-errors cl-oqs/matrices::*loops*) sums (append vectors (list low count count 1d-3 1d-2)))
                   (list sums)))
               (products ()
                 (let ((sums (drawn-numbers prng 32)))
                   (fill sums 1d0)
                   (funcall (cl-oqs/matrices::loops-products cl-oqs/matrices::*loops*) sums (first vectors) (second vectors) count)
                   (list sums))))
          ;; the plain form is that of the definition
          (with-form cl-oqs/matrices::*plain-loops*
            (lambda () (expect (close-p (+ 32 (loop for i below count sum (* (aref (first vectors) i) (aref (second vectors) i)))) (reduce #'+ (first (products))) 1d-9))))
          (dolist (job (list #'sum #'errors #'products))
            (let ((expected (with-form cl-oqs/matrices::*plain-loops* job)))
              (dolist (form (every-form))
                (expect (forms-agree-p form expected (with-form form job))
                        (string (cl-oqs/matrices::loops-name form)))))))))))

(defun drawn-sliced-map (prng size)
  "A G and two jumps of SIZE levels, sparse and in floats, and their SLICED-MAP."
  (flet ((matrix ()
           (let ((array (drawn-array prng size size :floats t)))
             ;; a few entries in each row
             (dotimes (i size) (dotimes (j size) (unless (member (mod (- i j) size) '(0 1 3)) (setf (aref array i j) 0d0))))
             (call 'sparse-of (call 'floating (call 'matrix-of array))))))
    (let ((g (matrix)) (jumps (list (list 0.7d0 (matrix)) (list 1.3d0 (matrix)))))
      (values g jumps (call 'sliced-map size g jumps)))))

(deftest slices-are-the-generator
    (:suite contract :trials 40 :claim "A sliced map takes a state to G S + S G* + sum of R J S J*, and adds the two other terms, in every form of the loops")
  (with-prng (prng)
    (with-factors ((size (integers 1 9)) (padding (one-of '(0 32))))
      (multiple-value-bind (g jumps map) (drawn-sliced-map prng size)
        (flet ((states ()
                 ;; with more padding than it needs, or as much
                 (let ((state (call 'make-planes size (+ padding (call 'sliced-map-padding map))))) (values state (call 'zero-like state)))))
          (let* ((s (dense (drawn-hermitian prng size :floats t))) (other (dense (drawn-hermitian prng size :floats t)))
                 (expected (call 'zero-matrix size size)))
            (flet ((add (scale &rest factors) (call 'add-scaled expected scale (apply #'cl-oqs/matrices:product factors))))
              (add 1/2 g s)
              (add 1/2 s (call 'adjoint g))
              (loop for (rate jump) in jumps do (add (* 1/2 rate) jump s (call 'adjoint jump)))
              (call 'add-scaled expected -3 s)
              (call 'add-scaled expected 2 other))
            (flet ((computed ()
                     (multiple-value-bind (state target) (states)
                       (call 'copy-into state s)
                       (call 'copy-into target other)
                       (call 'map-planes map target state 0.5d0 -3d0 target 2d0)
                       (list (copy-seq (cl-oqs/matrices::planes-numbers target)) target))))
              (let ((plain (with-form cl-oqs/matrices::*plain-loops* #'computed)) (read (call 'zero-matrix size size)))
                (expect (<= (distance (call 'array-of expected) (call 'array-of (call 'copy-into read (second plain)))) 1d-12))
                (dolist (form (every-form))
                  (expect (forms-agree-p form (list (first plain)) (list (first (with-form form #'computed))))
                          (string (cl-oqs/matrices::loops-name form))))))))))))

(deftest full-matrices-have-no-slices
    (:suite contract :claim "A generator whose operators are full has no sliced map, since it would be larger than the operators")
  (let* ((size 40) (full (call 'sparse-of (call 'floating (call 'matrix-of (make-array (list size size) :initial-element 1))))))
    (expect-equal nil (call 'sliced-map size full '()))
    (expect-equal nil (call 'sliced-map size nil (list (list 1d0 full))))
    (expect (call 'sliced-map size (call 'sparse-of (call 'identity-matrix size)) '()))))

(defun fusing-problem ()
  "A function that gives the means of a driven atom at two times."
  (let ((generator (driven-atom 2)) (state (basis-vector (make-levels 2) 0)) (observables (list (pauli-operator :z))))
    (lambda () (evolve-means generator state '(1 3) observables))))

(deftest fused-results-are-near
    (:suite evolution :claim "With *FUSED-MULTIPLY-ADD* a solver gives the same means to a billionth, and where no such instruction is there, the same bits and one warning")
  (let* ((problem (fusing-problem)) (plain (funcall problem)) (*fused-multiply-add* t) (warnings '()))
    (flet ((with-warnings ()
             (handler-bind ((no-fused-multiply-add (lambda (warning) (push warning warnings) (muffle-warning warning))))
               (funcall problem))))
      (expect (<= (distance plain (with-warnings)) 1d-9))
      (expect-equal (if cl-oqs/matrices::*fused-loops-here* 0 1) (length warnings))
      (let ((cl-oqs/matrices::*fused-loops-here* '()))
        (setf warnings '())
        (expect (equalp plain (with-warnings)))
        (expect-equal 1 (length warnings))))))

(deftest loops-are-chosen-once
    (:suite evolution :claim "A public function chooses its loops when it is called, by *FUSED-MULTIPLY-ADD* then, and those that it calls use the same")
  (let ((seen '()) (fused (cl-oqs/matrices::make-loops :name :pretended)))
    (let* ((cl-oqs/matrices::*fused-loops-here* (list fused)) (*fused-multiply-add* t) (state (basis-vector (make-levels 2) 0))
           (generator (make-lindblad-generator
                       (list (cons (lambda (time)
                                     (setf *fused-multiply-add* nil)
                                     (push cl-oqs/matrices::*loops* seen)
                                     (float time 1d0))
                                   (pauli-operator :x)))
                       '())))
      (evolve generator state '(1))
      (expect (> (length seen) 1))
      (expect (every (lambda (loops) (eq loops fused)) seen))
      (setf seen '())
      (evolve generator state '(1))
      (expect (notany (lambda (loops) (eq loops fused)) seen)))))
