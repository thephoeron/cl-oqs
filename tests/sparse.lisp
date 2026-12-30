;;;; tests/sparse.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

;;; ------------------------------------------------------------------
;;; The contract of the maps between Hermitian matrices.  Like contract.lisp these tests see only what is exported.

(defun plain-image (left jumps state)
  "K S + S K* and the sum of R L S L* for the arrays LEFT and STATE and the lists (R L) in JUMPS, by the definition."
  (apply #'plain-sum 1 (plain-product left state) 1 (plain-product state (plain-adjoint left))
         (loop for (rate jump) in jumps collect rate collect (plain-product jump state (plain-adjoint jump)))))

(defun map-of (left jumps &rest options)
  "The HERMITIAN-MAP of the array LEFT and the lists (R L) in JUMPS."
  (apply #'call 'hermitian-map (dense left) (loop for (rate jump) in jumps collect (list rate (dense jump))) options))

(defun lindblad-pieces (hamiltonian jumps)
  "The LEFT and JUMPS of the generator in Lindblad form with the arrays HAMILTONIAN and the lists (R L) in JUMPS."
  (values (apply #'plain-sum #C(0 -1) hamiltonian
                 (loop for (rate jump) in jumps collect (* -1/2 rate) collect (plain-product (plain-adjoint jump) jump)))
          jumps))

(defun lindblad-map (hamiltonian &rest jumps)
  "The HERMITIAN-MAP of the generator in Lindblad form with the arrays HAMILTONIAN and the lists (R L) in JUMPS."
  (multiple-value-call #'map-of (lindblad-pieces hamiltonian jumps)))

(defun drawn-sparse-array (prng rows columns)
  "An array of floats about half of which are 0."
  (let ((array (drawn-array prng rows columns :floats t)))
    (table rows columns (lambda (i j) (if (booleans-from prng) 0 (aref array i j))))))

(defun hermitian-units (size)
  "The Hermitian arrays whose real numbers are all 0 but for one 1."
  (loop for i below size
        nconc (loop for j from i below size
                    collect (table size size (lambda (k l) (if (or (and (= k i) (= l j)) (and (= k j) (= l i))) 1 0)))
                    unless (= i j)
                      collect (table size size (lambda (k l) (cond ((and (= k i) (= l j)) #C(0 1)) ((and (= k j) (= l i)) #C(0 -1)) (t 0)))))))

(deftest hermitian-maps-by-the-definition
    (:suite sparse :trials 40 :claim "A map does to a Hermitian matrix what its formula says, and to another matrix what it does to the Hermitian part")
  (with-prng (prng)
    (let* ((n (1+ (prng-below prng 5))) (left (if floats (drawn-sparse-array prng n n) (drawn-array prng n n)))
           (jumps (loop repeat (prng-below prng 3)
                        collect (list (- (prng-below prng 5) 1) (if floats (drawn-sparse-array prng n n) (drawn-array prng n n)))))
           (map (map-of left jumps)) (any (drawn-array prng n n :floats floats)) (state (plain-sum 1/2 any 1/2 (plain-adjoint any)))
           (image (plain-image left jumps state)))
      (expect (close-p (back (call 'map-image map (dense any))) image (* 1d-13 (max 1 (largest image)))))
      (expect-equal (list (* n n) (* n n)) (list (call 'matrix-rows map) (call 'matrix-columns map)))
      ;; its largest column sum, over the images of the units
      (let ((norm (loop for unit in (hermitian-units n)
                        for image = (plain-image left jumps unit)
                        maximize (loop for i below n
                                       sum (loop for j from i below n
                                                 sum (+ (abs (realpart (aref image i j))) (if (= i j) 0 (abs (imagpart (aref image i j))))))))))
        (expect (<= (abs (- norm (call 'map-norm map))) (* 1d-13 (max 1 norm))))))))

(deftest maps-within-limits
    (:suite sparse :claim "A map that needs more room than allowed isn't made, and wrong sizes are errors")
  (let ((left (table 3 3 (lambda (i j) (+ 1 i j)))) (jumps (list (list 1 (table 3 3 (lambda (i j) (+ 1 (* 2 i) j)))))))
    (flet ((made-p (most) (and (map-of left jumps :most most) t)))
      ;; four numbers for each entry of LEFT and each state on the other side, and two for each pair of entries of a jump
      (expect-equal '(nil t) (mapcar #'made-p (list (1- (+ (* 4 3 9) (* 2 81))) (+ (* 4 3 9) (* 2 81)))))))
  (expect-signals dimension-mismatch (map-of (plain-identity 2) (list (list 1 (plain-identity 3)))))
  (expect-signals dimension-mismatch (map-of (table 2 3 #'+) '()))
  (expect-signals dimension-mismatch (call 'map-image (map-of (plain-identity 2) '()) (dense (plain-identity 3))))
  (expect-signals dimension-mismatch (call 'map-image (map-of (plain-identity 2) '()) (dense (table 2 3 #'+)))))

(defun drawn-blocks (prng sizes)
  "The arrays of a Hamiltonian and of two jumps, drawn within each of the blocks of SIZES along the diagonal and 0 elsewhere."
  (let ((n (reduce #'+ sizes)) (block-of (coerce (loop for size in sizes for name from 0 nconc (make-list size :initial-element name)) 'vector)))
    (flet ((cut (array) (table n n (lambda (i j) (if (= (aref block-of i) (aref block-of j)) (aref array i j) 0)))))
      (values (cut (drawn-hermitian prng n :floats t))
              (list 1 (cut (drawn-array prng n n :floats t)))
              (list 1/2 (cut (drawn-array prng n n :floats t)))))))

(defun directions (map &rest options)
  "The values of STEADY-DIRECTIONS as a list, with an array for the matrix."
  (destructuring-bind (count matrix kept dropped) (multiple-value-list (apply #'call 'steady-directions map options))
    (list count (back matrix) kept dropped)))

(deftest steady-directions-are-counted
    (:suite sparse :trials 40 :claim "There is a steady direction for each block that keeps to itself, and coherences between blocks of one level count too")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (sizes (loop repeat (1+ (prng-below prng 3)) collect (1+ (prng-below prng 3)))) (n (reduce #'+ sizes)))
      (multiple-value-bind (hamiltonian first second) (drawn-blocks prng sizes)
        (let* ((map (lindblad-map hamiltonian first second)) (terms (* 2 (largest (lindblad-pieces hamiltonian (list first second))))) (rank (call 'factorisation-rank (call 'factorise (dense (matrix-by-images map n)) :scale terms))))
          ;; the terms of a system of one level cancel, up to their rounding
          (destructuring-bind (count matrix kept dropped) (directions map :size (max terms (call 'map-norm map)))
            (expect-equal (- (* n n) rank) count)
            (expect (>= count (length sizes)))
            (expect (<= 0 dropped 1d-12))
            (when kept (expect (< 1d-9 kept)))
            (expect (close-p matrix (plain-adjoint matrix) 0))
            (expect (<= (largest (back (call 'map-image map (dense matrix)))) (* 1d-13 (max terms (call 'map-norm map))))
                    "the direction isn't steady")))))))

(defun matrix-by-images (map size)
  "The array of the matrix of MAP on the real numbers of Hermitian matrices of SIZE rows, from the images of the units."
  (let ((columns (loop for unit in (hermitian-units size)
                       for image = (back (call 'map-image map (dense unit)))
                       collect (coerce (loop for i below size
                                             nconc (loop for j from i below size
                                                         collect (realpart (aref image i j))
                                                         unless (= i j) collect (imagpart (aref image i j))))
                                       'vector))))
    (table (* size size) (* size size) (lambda (i j) (aref (nth j columns) i)))))

(deftest rates-of-directions
    (:suite sparse :claim "The rates of the directions are about the eigenvalues, and what counts as 0 is up to the tolerance and the size of the terms")
  (let ((lower #2A((0 1) (0 0))) (z #2A((1 0) (0 -1))) (none #2A((0 0) (0 0))))
    ;; decay at the rate 1 has the eigenvalues 0, 1/2 twice and 1
    (destructuring-bind (count matrix kept dropped) (directions (lindblad-map none (list 1 lower)))
      (expect-equal 1 count)
      (expect (close-p matrix (table 2 2 (lambda (i j) (if (= 0 i j) (aref matrix 0 0) 0))) 1d-40))
      (expect (< 0.4d0 kept 1d0))
      (expect (<= dropped 1d-15)))
    ;; a leak of 1e-6 beside a dephasing of 2
    (let ((map (lindblad-map none (list 1 z) (list 1d-6 lower))))
      (destructuring-bind (count matrix kept dropped) (directions map)
        (declare (ignore matrix))
        (expect-equal 1 count)
        (expect (< 0.5d-6 kept 2d-6))
        (expect (<= dropped 1d-14)))
      (destructuring-bind (count matrix kept dropped) (directions map :tolerance 1d-5)
        (declare (ignore matrix))
        (expect-equal 2 count)
        (expect (< 0.5d-6 dropped 2d-6))
        (expect (< 1 kept 3)))
      (destructuring-bind (count matrix kept dropped) (directions map :size 1d6)
        (declare (ignore matrix kept dropped))
        (expect-equal 1 count))
      (expect-equal 2 (first (directions map :size 1d12)))
      (destructuring-bind (count matrix kept dropped) (directions map :tolerance -1)
        (declare (ignore matrix))
        (expect-equal 0 count)
        (expect (<= kept 1d-14))
        (expect-equal 0d0 dropped)))
    ;; nothing happens at all, or only from rounding
    (expect-equal '(4 nil 0d0) (destructuring-bind (count matrix kept dropped) (directions (lindblad-map none)) (declare (ignore matrix)) (list count kept dropped)))
    (expect-equal 4 (first (directions (lindblad-map none (list 1d-17 lower)) :size 1)))
    ;; an eigenvalue of just what is taken off the diagonal, as a rounding error could make one
    (let ((shift (* 64 double-float-epsilon)))
      (expect-equal 1 (first (directions (map-of (table 2 2 (lambda (i j) (cond ((/= i j) 0) ((= i 0) -0.5d0) (t (/ shift 2))))) '())
                                         :size 1 :tolerance 1d-9))))))

(deftest resolvents-solve
    (:suite sparse :trials 30 :claim "A resolvent gives the only X of the trace 0 with A(X) + i W X = R, at any frequency, for any R of the trace 0")
  (with-prng (prng)
    (with-factors ((frequency (one-of '(0 1/3 -2d0 1d-9 1d4))))
      (let* ((n (+ 2 (prng-below prng 3))) (jumps (list (list 1 (drawn-array prng n n :floats floats)) (list 1/2 (drawn-array prng n n :floats floats)))))
        (multiple-value-bind (left jumps) (lindblad-pieces (drawn-hermitian prng n :floats floats) jumps)
          (let* ((map (map-of left jumps)) (any (drawn-array prng n n :floats floats))
                 (right (plain-sum 1 any (/ (plain-trace any) (- n)) (plain-identity n)))
                 (x (funcall (call 'resolvent map) frequency (dense right))))
            (when (= 1 (first (directions map)))
              (let ((x (back x)))
                (expect (<= (abs (plain-trace x)) (* 1d-13 (max 1 (largest x)))))
                (expect (close-p (plain-sum 1 (plain-image left jumps x) (* #C(0 1) frequency) x) right
                                 (* 1d-12 (max 1 (largest right) (* (call 'map-norm map) (largest x))))))))))))))

(defun turned-levels (angle)
  "A real orthogonal array that turns the first of three levels into the second by ANGLE, and then the second into the third."
  (let ((c (cos angle)) (s (sin angle)))
    (plain-product (make-array '(3 3) :initial-contents (list (list c s 0) (list (- s) c 0) '(0 0 1)))
                   (make-array '(3 3) :initial-contents (list '(1 0 0) (list 0 c s) (list 0 (- s) c))))))

(deftest resolvents-that-are-none
    (:suite sparse :claim "At a frequency at which the system swings for ever there is no resolvent, and beside it there is one")
  (dolist (turn (list (plain-identity 3) (table 3 3 (lambda (i j) (- (/ 2 3) (if (= i j) 1 0)))) (turned-levels 1d0)))
    (flet ((turned (array) (plain-product turn array (plain-adjoint turn))))
      (let ((resolvent (call 'resolvent (lindblad-map (turned #2A((1 0 0) (0 3 0) (0 0 0))) (list 1 (turned #2A((0 0 1) (0 0 0) (0 0 0)))) (list 1 (turned #2A((0 0 0) (0 0 1) (0 0 0)))))))
            (right (dense (turned #2A((0 1 0) (0 0 0) (0 0 0))))))
        ;; two stable levels, 2 apart
        (expect-equal nil (funcall resolvent 2 right))
        (expect-equal nil (funcall resolvent -2d0 right)))))
  (let ((resolvent (call 'resolvent (lindblad-map #2A((1 0) (0 3)) (list 1d-3 #2A((0 1) (0 0)))))) (right (dense #2A((0 1) (0 0)))))
    (expect (close-p #2A((0 -2000) (0 0)) (back (funcall resolvent -2 right)) 1d-8))))

(deftest inverses-of-traced-maps
    (:suite sparse :trials 20 :claim "A map with the trace as its first number has an inverse, and factors without the small numbers come close to it")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (n (+ 2 (prng-below prng 3)))
           (map (lindblad-map (drawn-hermitian prng n :floats t) (list 1 (drawn-array prng n n)) (list 1/2 (lowering-operator (make-levels n))) (list 1/3 (raising-operator (make-levels n)))))
           (traced (call 'traced-map map 5)) (x (drawn-hermitian prng n :floats t)) (image (back (call 'map-image map (dense x)))) (right (back (call 'map-image traced (dense x)))))
      (expect (close-p right (table n n (lambda (i j) (if (= 0 i j) (* 5 (plain-trace x)) (aref image i j)))) 1d-12))
      (flet ((apart (&rest options)
               (let ((inverse (apply #'call 'approximate-inverse traced options)))
                 (largest (plain-sum 1 x -1 (back (funcall inverse (dense right))))))))
        (expect (<= (apart :drop 0) (* 1d-9 (max 1 (largest x)))))
        (expect (<= (apart) (max 1 (largest x)))))
      (expect-equal nil (call 'approximate-inverse traced :most (* n n))))))

;;; ------------------------------------------------------------------
;;; The parts of the solver, which only this library's own matrix package has

(defun map-array (map)
  "The array of the square matrix that a HERMITIAN-MAP keeps."
  (let ((array (make-array (list (cl-oqs/matrices:matrix-rows map) (cl-oqs/matrices:matrix-columns map)) :initial-element 0d0)))
    (dotimes (j (array-dimension array 1) array)
      (loop for n from (aref (cl-oqs/matrices::hermitian-map-starts map) j) below (aref (cl-oqs/matrices::hermitian-map-starts map) (1+ j))
            do (setf (aref array (aref (cl-oqs/matrices::hermitian-map-places map) n) j) (aref (cl-oqs/matrices::hermitian-map-values map) n))))))

(defun real-map (array)
  "A HERMITIAN-MAP that keeps the square ARRAY of real numbers, each of them in two halves."
  (let* ((size (array-dimension array 0)) (entries (loop for i below size
                                                         nconc (loop for j below size
                                                                     nconc (list (list i j (/ (aref array i j) 2)) (list i j (/ (aref array i j) 2)))))))
    (flet ((all (part type) (coerce (mapcar part entries) (list 'simple-array type '(*)))))
      (cl-oqs/matrices::%collected-map size (length entries) (all #'first '(signed-byte 32)) (all #'second '(signed-byte 32))
                                       (all (lambda (entry) (float (third entry) 1d0)) 'double-float)))))

(defun drawn-real-array (prng size share)
  "A square array of real numbers of which about SHARE in 10 aren't 0, on the diagonal too."
  (table size size (lambda (i j)
                     (declare (ignore i j))
                     (if (< (prng-below prng 10) share) (float (- (prng-below prng 199) 99) 1d0) 0d0))))

(deftest sparse-columns
    (:suite sparse :trials 20 :claim "A map keeps the sums of what is put at each place, in rising order, and no zeros")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (array (drawn-real-array prng (1+ (prng-below prng 8)) 4)) (map (real-map array)))
      (expect (close-p array (map-array map) 0))
      (expect (notany #'zerop (cl-oqs/matrices::hermitian-map-values map)))
      (dotimes (j (array-dimension array 1))
        (expect (apply #'< -1 (coerce (subseq (cl-oqs/matrices::hermitian-map-places map) (aref (cl-oqs/matrices::hermitian-map-starts map) j)
                                              (aref (cl-oqs/matrices::hermitian-map-starts map) (1+ j)))
                                      'list)))))))

(deftest orders-keep-factors-sparse
    (:suite sparse :trials 30 :claim "An order has each place once, and those that are to be last at the end")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (size (1+ (prng-below prng 30))) (map (real-map (drawn-real-array prng size (1+ (prng-below prng 5)))))
           (last (remove-duplicates (loop repeat (prng-below prng 3) collect (prng-below prng size))))
           (order (coerce (cl-oqs/matrices::%column-order map last) 'list)))
      (expect-equal (loop for i below size collect i) (sort (copy-list order) #'<))
      (expect-equal last (last order (length last)))))
  ;; a star is cheap when its middle goes last, and full when it goes first
  (let* ((star (real-map (table 40 40 (lambda (i j) (if (or (= i j) (= i 0) (= j 0)) 1 0))))) (order (cl-oqs/matrices::%column-order star)))
    (expect (< 37 (position 0 order))))
  ;; the driven oscillator: numbers in the factors, of 160000 when they were full
  (let* ((map (cl-oqs::%hermitian-map (driven-cavity 20 1/5 3/2 1) 0)) (order (cl-oqs/matrices::%column-order map)))
    (expect (< (factor-count (cl-oqs/matrices::%shifted-factors map 1d0 1d-9)) 13000))
    (expect (< (factor-count (cl-oqs/matrices::%factorise-columns (cl-oqs/matrices::%shifted-map map 1d0 1d-9) order)) 13000))))

(deftest twins-in-a-graph
    (:suite sparse :claim "Two places are twins when they have the same neighbours and elements, in any order")
  (flet ((places (&rest places) (coerce places 'cl-oqs/matrices::place-vector)))
    (let ((graph (cl-oqs/matrices::%quotient-graph 5 (vector (places 3 4) (places 4 3) (places 3 2) (places 3) (places 3 4)))))
      (setf (subseq (cl-oqs/matrices::quotient-graph-elements graph) 0) (vector '(7 8) '(8 7) '(7 8) '(7 8) '(7 9)))
      (expect-equal '(1) (loop for i from 1 below 5 when (cl-oqs/matrices::%twins-p graph 0 i) collect i)))))

(defun factor-count (factors)
  "How many numbers FACTORS has."
  (let ((size (cl-oqs/matrices::column-factors-size factors)))
    (+ (aref (cl-oqs/matrices::column-factors-lower-starts factors) size) (aref (cl-oqs/matrices::column-factors-upper-starts factors) size))))

(defun factor-arrays (factors)
  "The arrays L, with its ones, and U of FACTORS, with the rows of L in the order of the pivots."
  (let* ((size (cl-oqs/matrices::column-factors-size factors)) (lower (table size size (lambda (i j) (if (= i j) 1 0))))
         (upper (table size size (constantly 0))) (pivots (cl-oqs/matrices::column-factors-pivots factors)))
    (dotimes (j size (values lower upper))
      (loop for n from (aref (cl-oqs/matrices::column-factors-lower-starts factors) j) below (aref (cl-oqs/matrices::column-factors-lower-starts factors) (1+ j))
            for row = (position (aref (cl-oqs/matrices::column-factors-lower-places factors) n) pivots)
            do (expect (> row j))
               (setf (aref lower row j) (aref (cl-oqs/matrices::column-factors-lower-values factors) n)))
      (loop for n from (aref (cl-oqs/matrices::column-factors-upper-starts factors) j) below (aref (cl-oqs/matrices::column-factors-upper-starts factors) (1+ j))
            for row = (aref (cl-oqs/matrices::column-factors-upper-places factors) n)
            do (expect (<= row j))
               (setf (aref upper row j) (aref (cl-oqs/matrices::column-factors-upper-values factors) n))))))

(deftest factors-by-columns
    (:suite sparse :trials 60 :claim "L U is the matrix with its rows and columns in the orders of the factors, whatever is 0 in it, and a solve undoes it")
  (with-factors ((seed (integers 0 *seeds*)))
    (let* ((prng (make-prng seed)) (size (1+ (prng-below prng 14))) (array (drawn-real-array prng size (+ 2 (prng-below prng 8)))) (map (real-map array))
           (late (and (> size 3) (list 1))) (order (cl-oqs/matrices::%column-order map late))
           (factors (cl-oqs/matrices::%factorise-columns map order :late late)) (rank (call 'factorisation-rank (call 'factorise (dense array)))))
      (expect (or factors (< rank size)))
      (when factors
        (let ((pivots (cl-oqs/matrices::column-factors-pivots factors)))
          (multiple-value-bind (lower upper) (factor-arrays factors)
            (expect (close-p (plain-product lower upper) (table size size (lambda (i j) (aref array (aref pivots i) (aref order j))))
                             (* 1d-13 (max 1 (largest lower)) (max 1 (largest upper)))))
            ;; a pivot is at least a tenth of what was left in its column, but for the row that waits
            (expect (notany (lambda (row) (and (not (and late (eql row (position 1 pivots)))) (loop for j below size thereis (> (abs (aref lower row j)) 10.000001d0))))
                            (loop for i below size collect i))
                    "a pivot is too small")
            (when late
              ;; the row that waits is the pivot of a column that has nothing else left but rounding
              (let ((k (position 1 pivots)))
                (expect (loop for i from (1+ k) below size always (<= (abs (* (aref upper k k) (aref lower i k))) 1d-10)) "a row went too early")))
            (expect-equal (loop for i below size minimize (abs (aref upper i i))) (cl-oqs/matrices::column-factors-smallest factors))))
        (when (= rank size)
          (let* ((x (coerce (loop repeat size collect (float (prng-below prng 9) 1d0)) '(simple-array double-float (*))))
                 (y (cl-oqs/matrices::%solve-columns factors (cl-oqs/matrices::%image map x))))
            (expect (<= (loop for a across x for b across y maximize (abs (- a b)))
                        (* 1d-12 (largest array) (largest (back (call 'solve (call 'factorise (dense array)) (dense (in-floats (plain-identity size)))))) size size)))))))))

(deftest rows-that-cannot-wait
    (:suite sparse :claim "A row that waits is a pivot early when the others have nothing but rounding for that column")
  ;; without the second row the columns 4, 0, 5 and 2 depend on each other
  (let* ((array #2A((0 -26 0 0 60 0) (0 0 0 -16 0 0) (0 0 87 42 0 0) (45 60 0 0 0 0) (-35 0 0 0 0 0) (19 0 48 -3 -82 -15)))
         (factors (cl-oqs/matrices::%factorise-columns (real-map array) (coerce '(4 0 5 3 2 1) 'cl-oqs/matrices::place-vector) :late '(1))))
    (expect (< 1 (cl-oqs/matrices::column-factors-smallest factors)))))

(deftest factors-within-limits
    (:suite sparse :claim "Factors that would need more room than allowed aren't made, small numbers can be left out, and sizes are checked")
  (let* ((map (cl-oqs/matrices::%shifted-map (cl-oqs::%hermitian-map (driven-cavity 12 1/5 3/2 1) 0) 1d0 1d0)) (order (cl-oqs/matrices::%column-order map))
         (whole (cl-oqs/matrices::%factorise-columns map order)) (part (cl-oqs/matrices::%factorise-columns map order :drop 1d-2)))
    (flet ((made-p (most) (and (cl-oqs/matrices::%factorise-columns map order :most most) t)))
      (expect-equal '(nil nil t) (mapcar #'made-p '(300 1500 20000))))
    ;; in a bad order they need more room than they get at first
    (let ((map (cl-oqs/matrices::%shifted-map (cl-oqs::%hermitian-map (driven-cavity 20 1/5 3/2 1) 0) 1d0 1d0))
          (order (coerce (loop for i below 400 collect (mod (* 151 i) 400)) 'cl-oqs/matrices::place-vector)))
      (expect-equal '(nil t) (loop for most in '(15000 200000) collect (and (cl-oqs/matrices::%factorise-columns map order :most most) t))))
    (expect (< (factor-count part) (* 9/10 (factor-count whole))))
    (expect-signals dimension-mismatch (cl-oqs/matrices::%solve-columns whole (cl-oqs/matrices::%doubles 3)))
    (expect-signals dimension-mismatch (cl-oqs/matrices::%image map (cl-oqs/matrices::%doubles 3))))
  ;; an empty column, and a waiting row that isn't in it
  (expect-equal nil (cl-oqs/matrices::%factorise-columns (real-map #2A((1 0 2) (0 0 1) (0 0 3))) (coerce '(0 1 2) 'cl-oqs/matrices::place-vector) :late '(2)))
  ;; the second row is empty, and then the two last columns depend on each other
  (expect-equal nil (cl-oqs/matrices::%factorise-columns (real-map #2A((1 2) (0 0))) (coerce '(0 1) 'cl-oqs/matrices::place-vector)))
  (expect-equal nil (cl-oqs/matrices::%factorise-columns (real-map #2A((1 2 2) (0 1 1) (0 0 0))) (coerce '(0 1 2) 'cl-oqs/matrices::place-vector) :late '(2))))
