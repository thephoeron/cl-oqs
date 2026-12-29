;;;; tests/tools/breaks.sexp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The breaks that deliberate-breaks.lisp makes: a description, the file, the text to replace, what comes in
;;;; its place, and the suites that should notice.  The text has to be in the file once.

;;; ------------------------------------------------------------------
;;; Conditions

("a report leaves out the name of the argument" "src/conditions.lisp"
 "the argument ~A should be ~A, but it is ~S." "the argument ~*should be ~A, but it is ~S." conditions)
("a reader gives another slot" "src/conditions.lisp"
 ":initarg :expected :reader dimension-mismatch-expected" ":initarg :actual :reader dimension-mismatch-expected" conditions)
("a pivot is left out of a report" "src/conditions.lisp"
 "(several-steady-states-smallest-kept condition)" "nil" conditions)
("an example of a condition is forgotten" "tests/conditions.lisp"
 "(no-steady-state (:smallest-kept nil) (no-steady-state-smallest-kept)" "(leaked-weight (:smallest-kept nil) (no-steady-state-smallest-kept)" conditions)
("the main package doesn't export a condition" "src/evolution.lisp"
 ("(unexport 'leaked-weight '#:cl-oqs)" "(export 'leaked-weight '#:cl-oqs)") nil conditions)

;;; ------------------------------------------------------------------
;;; Matrices

("arrays lose their imaginary part on the way in" "src/matrices.lisp"
 "(aref (float-matrix-im result) i) (%finite-double (imagpart value)))" "(aref (float-matrix-im result) i) 0d0)" contract)
("any float is taken for a rational" "src/matrices.lisp"
 "(and (numberp value) (rationalp (realpart value)) (rationalp (imagpart value)))" "(numberp value)" contract)
("infinite entries pass" "src/matrices.lisp"
 "\"an array of finite numbers\"" "nil" contract)
("the identity has a 2" "src/matrices.lisp"
 "(setf (svref (exact-matrix-entries result) place) 1)
            (setf (aref (float-matrix-re result) place) 1d0))))))" "(setf (svref (exact-matrix-entries result) place) 2)
            (setf (aref (float-matrix-re result) place) 1d0))))))" contract)
("a dense copy is the matrix itself" "src/matrices.lisp"
 "(copy-into (zero-like matrix) matrix)" "matrix" contract)
("the imaginary part of a factor is dropped" "src/matrices.lisp"
 "(coerce (imagpart scale) 'double-float)" "0d0" contract)
("a dense product leaves out its last terms" "src/matrices.lisp"
 "(min inner (+ first +inner-block+))" "(min (1- inner) (+ first +inner-block+))" contract)
("a Kronecker product has its factors the other way round" "src/matrices.lisp"
 "(+ (* (+ (* i (matrix-rows b)) k) columns)" "(+ (* (+ (* k (matrix-rows a)) i) columns)" contract)
("the adjoint isn't conjugated" "src/matrices.lisp"
 "(%flipped matrix t)" "(%flipped matrix nil)" contract)
("ADD-ADJOINT forgets the diagonal" "src/matrices.lisp"
 "(loop for j of-type fixnum from i below size
              do (let* ((here" "(loop for j of-type fixnum from (1+ i) below size
              do (let* ((here" contract)
("realigned entries go to the wrong row" "src/matrices.lisp"
 "(+ (* (+ (* a i) c) l j) (* b j) d)" "(+ (* (+ (* a i) c) l j) (* d l) b)" contract)
("a partial trace leaves out the last term" "src/matrices.lisp"
 "(dotimes (k size result)
        (add-scaled" "(dotimes (k (max 1 (1- size)) result)
        (add-scaled" contract)
("an inner product conjugates the wrong factor" "src/matrices.lisp"
 "sum (* (conjugate x) y))" "sum (* x (conjugate y)))" contract)
("the 1-norm goes along rows" "src/matrices.lisp"
 "(lambda (i j size) (declare (ignore i)) (incf (aref sums j) size))" "(lambda (i j size) (declare (ignorable i j)) (incf (aref sums (mod i (length sums))) size))" contract)
("a matrix that isn't its own adjoint passes" "src/matrices.lisp"
 "        0
        (largest-entry difference))))" "        0
        0d0)))" contract)
("sizes aren't checked" "src/matrices.lisp"
 "(unless (and (= rows (matrix-rows matrix)) (= columns (matrix-columns matrix)))" "(when nil" contract)
("the pivot is the first entry" "src/factors.lisp"
 "(setf best square next-row i next-column (- place row))" "(when (zerop best) (setf best square next-row i next-column (- place row)))" contract)
("elimination skips the last row" "src/factors.lisp"
 "(loop for i from (1+ step) below size
            for row = (* i size)" "(loop for i from (1+ step) below (1- size)
            for row = (* i size)" contract)
("null vectors have the wrong sign" "src/factors.lisp"
 "(scaled -1 (submatrix factors kept (list free)))" "(scaled 1 (submatrix factors kept (list free)))" contract)
("the tolerance of a pivot is ignored" "src/factors.lisp"
 "(<= pivot (* tolerance (max first scale)))" "(zerop pivot)" contract)
("LDL stops one term early" "src/factors.lisp"
 "(loop repeat (matrix-rows matrix)
          for (pivot size)" "(loop repeat (max 1 (1- (matrix-rows matrix)))
          for (pivot size)" contract)
("LDL loses the sign of a term" "src/factors.lisp"
 "    (cons d v)))" "    (cons (abs d) v)))" contract)
("the exponential is squared once too rarely" "src/factors.lisp"
 "(loop repeat halvings do" "(loop repeat (max 0 (1- halvings)) do" contract)
("a coefficient of the approximant is off" "src/factors.lisp"
 "collect (list order limit (%pade-weights order))" "collect (list order limit (let ((w (%pade-weights order))) (list* (first w) (* 101/100 (second w)) (cddr w))))" contract)
("eigenvalues come in falling order" "src/factors.lisp"
 "(let ((order (sort (loop for i below size collect i) #'<" "(let ((order (sort (loop for i below size collect i) #'>" contract)
("a sparse row starts one place late" "src/matrices.lisp"
 "(setf (aref starts (1+ i)) count))" "(setf (aref starts (1+ i)) (if (= i 1) (max 0 (1- count)) count)))" storage)
("a matrix prints without its size" "src/matrices.lisp"
 "(format stream \"~D x ~D\" (matrix-rows matrix) (matrix-columns matrix))" "(format stream \"~D\" (matrix-rows matrix))" storage)
("kinds of number may be mixed" "src/matrices.lisp"
 "(assert (eq (exact-p target) (exact-p matrix)) ()" "(assert (or t (exact-p matrix)) ()" storage)
("a file of the library uses the storage" "tests/storage.lisp"
 "'(\"matrices\" \"factors\" \"sparse\")" "'(\"factors\")" storage)

;;; ------------------------------------------------------------------
;;; Maps between Hermitian matrices, and their sparse factors

("a map leaves out the other side" "src/sparse.lisp"
 "(loop for h from 0 to i do (add h i h k x (- y)))" "nil" sparse)
("a jump isn't conjugated" "src/sparse.lisp"
 "(* rate (- (* y u) (* x v)))" "(* rate (+ (* y u) (* x v)))" sparse)
("a rate is left out" "src/sparse.lisp"
 "(* rate (+ (* x u) (* y v)))" "(+ (* x u) (* y v))" sparse)
("a map takes the lower half of a state for the upper" "src/sparse.lisp"
 "(sign (if (< k l) 1d0 -1d0))" "(sign 1d0)" sparse)
("a map has no limit" "src/sparse.lisp"
 "(when (<= room most)" "(when (or t (<= room most))" sparse)
("numbers at one place aren't added" "src/sparse.lisp"
 "do (incf sum (aref values place))" "do (setf sum (aref values place))" sparse)
("a map keeps zeros" "src/sparse.lisp"
 "(unless (zerop sum)" "(unless nil" sparse)
("a map takes one half of any matrix" "src/sparse.lisp"
 "(aref first above) (/ (+ (aref re above) (aref re below)) 2)" "(aref first above) (aref re above)" sparse)
("the part that isn't Hermitian has the wrong sign" "src/sparse.lisp"
 "(aref second below) (/ (- (aref re below) (aref re above)) 2)" "(aref second below) (/ (- (aref re above) (aref re below)) 2)" sparse)
("an image isn't Hermitian" "src/sparse.lisp"
 "(aref im below) (- 0d0 (aref numbers below))" "(aref im below) (aref numbers below)" sparse)
("the size of a vector isn't checked" "src/sparse.lisp"
 "(unless (= size (length numbers))" "(unless t" sparse)
("a norm is that of the last column" "src/sparse.lisp"
 "maximize (loop for n from (aref starts j)" "sum (loop for n from (aref starts j)" sparse)
("columns stay in their first order" "src/sparse.lisp"
 "(let ((place (aref heads least)))" "(let ((place (position +waiting+ states)))" sparse)
("a place that waits goes early" "src/sparse.lisp"
 "(coerce (append (nreverse order) last) 'place-vector)" "(coerce (append last (nreverse order)) 'place-vector)" sparse)
("a twin gets lost" "src/sparse.lisp"
 "(dolist (twin (reverse (svref (quotient-graph-twins graph) place))) (note twin))" "nil" sparse)
("any two places are twins" "src/sparse.lisp"
 "always (member element (svref elements b))" "always t" sparse)
("places with some neighbours in common are twins" "src/sparse.lisp"
 "always (find k (the place-vector (svref neighbours b)))" "always t" sparse)
("a small pivot is taken because it is on the diagonal" "src/sparse.lisp"
 "(>= (abs (aref x usual)) (* 1/10 largest))" "(/= 0 (aref x usual))" sparse)
("a row that waits isn't kept back" "src/sparse.lisp"
 "(not (member row late))" "(or t (member row late))" sparse)
("factors have no limit" "src/sparse.lisp"
 "(when (> (+ (max lower upper) size) room) (return nil))" "(setf room (max room (+ (max lower upper) size)))" sparse)
("small numbers stay in the factors" "src/sparse.lisp"
 "(setf cut (* drop largest))" "(setf cut (* 0 drop largest))" sparse)
("a row that waits isn't taken in need" "src/sparse.lisp"
 "(<= largest (* 1d-13 size))" "(<= largest (* 0 size))" sparse)
("a traced map has the trace in every row" "src/sparse.lisp"
 "(aref columns (+ kept i)) (* i (1+ d))" "(aref columns (+ kept i)) 0" sparse)
("an approximate inverse has no limit" "src/sparse.lisp"
 ":drop (float drop 1d0) :most most" ":drop (float drop 1d0)" sparse large-steps)
("an approximate inverse is exact" "src/sparse.lisp"
 ":drop (float drop 1d0) :most" ":drop (* 0 (float drop 1d0)) :most" sparse large-steps)
("L isn't divided by the pivot" "src/sparse.lisp"
 "(aref lower-values lower) (/ value pivot)" "(aref lower-values lower) value" sparse)
("a solution stays in the order of the pivots" "src/sparse.lisp"
 "(setf (aref x (aref order k)) (aref y k))" "(setf (aref x k) (aref y k))" sparse)
("a singular shift isn't noticed" "src/sparse.lisp"
 "then (* 2 more)" "then more repeat 3" sparse)
("the shift stays in the rates" "src/sparse.lisp"
 "collect (abs (- (/ (max length 1d-300)) shift))" "collect (/ (max length 1d-300))" sparse)
("a block of directions never grows" "src/sparse.lisp"
 "(when (or moving (= width count))" "(when t" sparse)
("directions aren't told apart" "src/sparse.lisp"
 "do (dolist (other left) (add-real-row other (- (%inner vector other)) vector (length vector)))" "do nil" sparse)
("the size of the terms is ignored" "src/sparse.lisp"
 "(size (float size 1d0)))
    (if (zerop size)" "(size (map-norm map)))
    (if (zerop size)" sparse)
("the direction isn't refined, but spoilt" "src/sparse.lisp"
 "(map-into x (lambda (x y) (- x (/ y size))) x left)" "(map-into x (lambda (x y) (+ x (/ y size) 1d-9)) x left)" sparse)
("a trace row beside the old row" "src/sparse.lisp"
 "(when (zerop (aref rows n)) (setf (aref values n) 0d0))" "nil" sparse)
("a frequency has the other sign" "src/sparse.lisp"
 "(put (* 2 j) (1+ (* 2 j)) (- frequency))
          (put (1+ (* 2 j)) (* 2 j) frequency)" "(put (* 2 j) (1+ (* 2 j)) frequency)
          (put (1+ (* 2 j)) (* 2 j) (- frequency))" sparse)
("a resolvent at a line without width" "src/sparse.lisp"
 "(> (column-factors-smallest factors) tolerance)" "(> (column-factors-smallest factors) -1)" sparse)
("the trace of a resolvent is that of its right side" "src/sparse.lisp"
 "(setf (aref first 0) 0d0
                  (aref second 0) 0d0)" "nil" sparse)
("no row leads to another" "src/rows.lisp"
 "(if (minusp column) 0 (aref starts (1+ column)))" "0" sparse)
("a multiple of a column is added in place of taken off" "src/rows.lisp"
 "(+ (aref target place) (* weight (aref values n)))" "(- (aref target place) (* weight (aref values n)))" sparse)

;;; ------------------------------------------------------------------
;;; Spaces

("an oscillator has a level more" "src/spaces.lisp"
 "(%check-count 'make-oscillator 'dimension dimension)" "(1+ (%check-count 'make-oscillator 'dimension dimension))" spaces)
("a spin can be any number" "src/spaces.lisp"
 "(integerp (* 2 quantum-number))" "t" spaces)
("roots of integers are taken in floats" "src/spaces.lisp"
 "(/ top bottom)
        (sqrt" "(sqrt (coerce value 'double-float))
        (sqrt" spaces)
("the lowering operator raises" "src/spaces.lisp"
 "(if (= j (1+ i)) (%exact-root j) 0)" "(if (= i (1+ j)) (%exact-root i) 0)" spaces)
("a spin's lowering has the wrong factor" "src/spaces.lisp"
 "(* m (1- m))" "(* m (1+ m))" spaces)
("Pauli's Y has the wrong sign" "src/spaces.lisp"
 "#2A((0 #C(0 -1)) (#C(0 1) 0))" "#2A((0 #C(0 1)) (#C(0 -1) 0))" spaces)
("the first factor counts fastest in a basis vector" "src/spaces.lisp"
 "(setf number (+ (* number (space-dimension factor))
                                    (%place operator name factor part)))" "(setf number (+ number (* (space-dimension factor)
                                    (%place operator name factor part))))" spaces)
("a coherent state isn't normalised" "src/spaces.lisp"
 "(lambda (entry) (/ entry norm))" "(lambda (entry) (/ entry (max norm 2)))" spaces)
("a mean is taken of the adjoint" "src/spaces.lisp"
 "(trace-of-product operator state)" "(trace-of-product (adjoint operator) state)" spaces)
("operators on several factors ignore their order" "src/spaces.lisp"
 "(cons (%number (loop for place in places collect (nth place digits)) own)" "(cons (%number (loop for place in (sort (copy-list places) #'<) collect (nth place digits)) own)" spaces)
("a partial trace keeps the wrong factors" "src/spaces.lisp"
 "do (if (member place places)" "do (if (not (member place places))" spaces)

;;; ------------------------------------------------------------------
;;; Generators

("the jumps have twice their rate" "src/generators.lisp"
 "(add-product target (* scale value) work adjoint)" "(add-product target (* 2 scale value) work adjoint)" generators evolution)
("a rate given as a rational becomes a float" "src/generators.lisp"
 "  (cons (car jump)
        (sparse-of" "  (cons (float (car jump) 1d0)
        (sparse-of" stable generators)
("the jumps in the matrix of a generator aren't conjugated" "src/generators.lisp"
 "operator (conjugated operator))" "operator (scaled 1/2 operator))" evolution generators)
("the matrix of a generator isn't conjugated" "src/generators.lisp"
 "(add-kronecker target scale one (conjugated matrix))" "(add-kronecker target scale one matrix)" generators)
("a generator always says that it is exact" "src/generators.lisp"
 "always (and (rationalp weight) (exact-p matrix))" "always (or t weight matrix)" generators stable)
("an own generator is built from the wrong columns" "src/generators.lisp"
 "(transposed (unit-column entries place exact))" "(transposed (unit-column entries (- entries place 1) exact))" generators evolution)
("generators are compared by nothing" "src/generators.lisp"
 "(defun evolution-generators-equal-p (a b &key (time 0) (tolerance 1d-12))" "(defun evolution-generators-equal-p (a b &key (time 0) (tolerance 1d-12)) \"\" (declare (ignorable a b time tolerance)) t)
(defun %unused (a b &key (time 0) (tolerance 1d-12))" generators)
("a negative part of the coefficients passes" "src/generators.lisp"
 "do (when (minusp rate)" "do (when (eql rate :never)" generators)
("operators with a trace pass" "src/generators.lisp"
 "when (> (abs trace) limit)" "when (> (abs trace) (+ limit 1000000))" generators)
("the coefficients are conjugated" "src/generators.lisp"
 "(combination (coerce (%column-vector column) 'list) matrices)" "(combination (map 'list #'conjugate (%column-vector column)) matrices)" generators)
("a coefficient that depends on time is taken at 0" "src/generators.lisp"
 "(let ((value (funcall coefficient time)))" "(let ((value (funcall coefficient (* 0 time))))" generators)
("a generator prints without its kind of change" "src/generators.lisp"
 "(format stream \"of dimension ~D, ~(~A~)\"" "(format stream \"of dimension ~D~*\"" generators)
("a rate may be negative" "src/generators.lisp"
 "(when (minusp value) (error 'negative-rate :rate value :time time))" "(progn)" generators evolution)
("the Hamiltonian acts with the wrong sign" "src/generators.lisp"
 "(part coefficient #C(0 -1) (kind matrix))" "(part coefficient #C(0 1) (kind matrix))" generators evolution comparison)

;;; ------------------------------------------------------------------
;;; Integration

("trees are counted twice" "tests/integrators.lisp"
 "(or (< size (car largest))" "(or (<= size (car largest))" integrators)
("a weight of the method is off" "src/integrators.lisp"
 "(35/384 0 500/1113 125/192 -2187/6784 11/84)" "(35/384 0 500/1113 125/192 -2187/6784 12/84)" integrators)
("the dense output has a wrong weight" "src/integrators.lisp"
 "(+ p2 (* 3 weight) last)" "(+ p2 (* 4 weight) last)" integrators)
("the error of a step isn't tested" "src/integrators.lisp"
 "(cond ((> size 1)" "(cond ((> size 1d30)" integrators evolution)
("breakpoints are ignored" "src/integrators.lisp"
 "(points (remove-if-not (lambda (point) (< start point end)) breakpoints))" "(points (remove-if (lambda (point) (numberp point)) breakpoints))" integrators evolution)
("the limit on steps isn't kept" "src/integrators.lisp"
 "(>= (stepper-steps stepper) (stepper-step-limit stepper))" "(>= (stepper-steps stepper) 10000)" integrators evolution trajectories)
("a time is reported twice" "src/integrators.lisp"
 "(%report-until stepper start (constantly (stepper-state stepper)))" "(progn (%report-until stepper start (constantly (stepper-state stepper))) (setf (stepper-number stepper) 0) (%report-until stepper start (constantly (stepper-state stepper))))" integrators)
("each step makes garbage" "src/integrators.lisp"
 "    (incf (stepper-steps stepper))" "    (copy-of (stepper-state stepper)) (incf (stepper-steps stepper))" integrators)
("times are taken a little late" "src/integrators.lisp"
 "(setf (aref weights stage) (* step sum))" "(setf (aref weights stage) (* step (* 1.0001d0 sum)))" integrators evolution trajectories)

;;; ------------------------------------------------------------------
;;; Evolution

("half of the jumps is missing" "src/evolution.lisp"
 "(%add-jumps parts time target 1/2 state work)" "(%add-jumps parts time target 1/4 state work)" evolution comparison)
("rounding errors aren't kept Hermitian" "src/evolution.lisp"
 "(%hermitian-parts-action (%lindblad-parts generator nil) (evolution-generator-dimension generator))" "(%action generator nil)" evolution)
("only generators in Lindblad form evolve" "src/evolution.lisp"
 "\"The one for any state.\"
    (%action generator nil)" "\"\" (lambda (time target state) (declare (ignore time state)) target)" evolution)
("only so many times are looked at" "src/evolution.lisp"
 "never falls\" start)))
  (mapcar #'%double times))" "never falls\" start)))
  (mapcar #'%double (subseq times 0 (min 4000 (length times)))))" evolution)
("a node of the exponentials is off" "src/evolution.lisp"
 "(s (sqrt 0.15d0))" "(s (sqrt 0.16d0))" evolution)
("breakpoints are ignored by the exponentials" "src/evolution.lisp"
 "when (< low time high) collect time" "when (< high time low) collect time" evolution)
("two exponentials act in the wrong order" "src/evolution.lisp"
 "(reduce (lambda (total factor) (product factor total))" "(reduce (lambda (total factor) (product total factor))" evolution)
("the map of a step is never tested" "src/evolution.lisp"
 "(or (%rates-hold-p generator times rows)" "(or t (%rates-hold-p generator times rows)" evolution)
("a step always falls back to the middle" "src/evolution.lisp"
 "(%channel-p map (evolution-generator-dimension generator))" "(and nil map)" evolution)
("steps stop doubling at once" "src/evolution.lisp"
 "(when (<= (largest-entry (combination '(1 -1) (list map last))) tolerance)" "(when (<= (largest-entry (combination '(1 -1) (list map last))) 1000)" evolution)
("pieces are cut into steps too" "src/evolution.lisp"
 "         :one-exponential)
                     *exponential-schemes*)" "         :two-exponentials)
                     *exponential-schemes*)" evolution)
("a steady state isn't scaled to the trace 1" "src/evolution.lisp"
 "(state (scaled (/ trace) matrix))" "(state (scaled 1 matrix))" evolution stable)
("the first of several steady states is taken" "src/evolution.lisp"
 "(cond ((> count 1)" "(cond ((> count 99)" evolution)
("a steady state is that of time 0" "src/evolution.lisp"
 "(let* ((time (or time 0)) (map (unless" "(let* ((time 0) (map (unless" evolution)
("rounding that is left of terms which cancel is taken for a pivot" "src/evolution.lisp"
 "(list :scale (%term-size generator time))" "nil" evolution weak-coupling)
("rounding that is left of terms which cancel is taken for a rate" "src/evolution.lisp"
 "(max (map-norm map) (%term-size generator time))" "(max (map-norm map) 0)" evolution)
("a tolerance for rates is ignored" "src/evolution.lisp"
 ":size (%map-size generator map time) (when tolerance (list :tolerance tolerance))" ":size (%map-size generator map time) nil" evolution)
("a map has the rates of time 0" "src/evolution.lisp"
 "collect (list (%rate-at rate time) operator)" "collect (list (%rate-at rate 0) operator)" evolution)
("a missing steady state is taken for something else" "src/evolution.lisp"
 "(error 'no-steady-state :operator operator :smallest-kept kept)" "(error 'several-steady-states :operator 'steady-state :count 0)" evolution)
("every state is called positive" "src/evolution.lisp"
 "(values (>= least (- tolerance)) least)" "(values t least)" evolution)
("times may fall" "src/evolution.lisp"
 "(defun %check-times (operator times start)" "(defun %check-times (operator times start) \"\" (declare (ignorable operator start)) (mapcar #'%double times))
(defun %unused (operator times start)" evolution trajectories)
("means are those of the first state" "src/evolution.lisp"
 "(%set-means means number observables state)" "(%set-means means 0 observables state)" evolution)
("a comparison is made against another problem" "benchmarks/problems.lisp"
 "'(1/10 1/40 2 2)" "'(1/10 1/50 2 2)" comparison)
("a size has no figures" "benchmarks/problems.lisp"
 "(add-problem \"gate\" \"0.1.0\" '(2)" "(add-problem \"gate\" \"0.1.0\" '(2 3)" comparison)

;;; ------------------------------------------------------------------
;;; Trajectories

("the number of the run isn't used" "src/random.lisp"
 "(bits (logior seed (ash run +seed-bits+)))" "(bits (logior seed (ash (* 0 run) +seed-bits+)))" trajectories)
("the time of a jump is that of the step" "src/trajectories.lisp"
 "(- (%square-norm state) mark)" "(- (expt (%square-norm state) 2) mark)" trajectories)
("the first jump is always taken" "src/trajectories.lisp"
 "when (and (plusp weight) (< mark sum)) return place" "when (plusp weight) return place" trajectories)
("rates are left out of the choice of a jump" "src/trajectories.lisp"
 "(* rate (%square-norm image))" "(* 1 rate (/ rate) (%square-norm image))" trajectories)
("a vector isn't scaled for the means" "src/trajectories.lisp"
 "(/ (inner-product state (product matrix state)) square)" "(/ (inner-product state (product matrix state)) 1)" trajectories comparison)
("a group of runs is left out" "src/trajectories.lisp"
 "(* group +group-size+)" "(* (1+ group) +group-size+)" trajectories)
("the standard error is that of one run" "src/trajectories.lisp"
 "(* runs (1- runs))" "(1- runs)" trajectories)
("a pure state loses norm without jumps" "src/generators.lisp"
 "do (part rate -1/2 (product adjoint operator))" "do (part rate -1/3 (product adjoint operator))" trajectories generators)
("the integrator stops at no crossing" "src/integrators.lisp"
 "(not (plusp (funcall (stepper-crossing stepper) (stepper-trial stepper))))" "nil" trajectories)
("without jumps the Hamiltonian doubles" "src/trajectories.lisp"
 "(%add-effective parts time target 1 state)" "(%add-effective parts time target 2 state)" trajectories)

;;; ------------------------------------------------------------------
;;; States and channels

("the entropy is in nats" "src/states.lisp"
 "(/ (log value) (log 2d0))" "(log value)" states)
("the trace distance isn't halved" "src/states.lisp"
 ":key #'abs) 2)" ":key #'abs) 1)" states)
("the fidelity is its root" "src/states.lisp"
 "sum (sqrt value)) 2)" "sum (sqrt value)) 1)" states channels)
("a Choi matrix is taken with rows and columns exchanged" "src/channels.lisp"
 "(realigned (%channel-map channel) size size size size)" "(transposed (realigned (%channel-map channel) size size size size))" channels)
("the first channel acts last" "src/channels.lisp"
 "(product (%channel-map channel) total)" "(product total (%channel-map channel))" channels)
("evolution channels are of twice the time" "src/channels.lisp"
 "(evolution-matrix generator start end :method" "(evolution-matrix generator start (* 2 end) :method" channels comparison)
("the average fidelity forgets what is lost" "src/channels.lisp"
 "(%survival channel)) (1+ size))" "1) (1+ size))" channels)
("the weights aren't scaled down" "src/channels.lisp"
 "(cons (* weight (- 1 shrink)) matrix)" "(cons weight matrix)" channels stable)
("a loss makes the weights far too small" "src/channels.lisp"
 "(if keep-loss (%least-shrink square bits)" "(if (and keep-loss (zerop (%least-shrink square bits))) 0" channels)
("the repair is left out" "src/channels.lisp"
 "(loop for (weight . column) in (ldl missing)" "(loop for (weight . column) in (rest (ldl missing))" channels stable)
("the bound on the distance is a tenth" "src/channels.lisp"
 "(* size (frobenius-norm" "(* 1/1000000 size (frobenius-norm" channels)
("a leak passes without a word" "src/channels.lisp"
 "(when (and (null leakage) (> leaked tolerance))" "(when nil" channels)
("what is lost by the channel itself passes" "src/channels.lisp"
 "(when (and (> lost leakage-tolerance) (not (eq leakage :lost)))" "(when nil" channels)
("a leak returns to the first level" "src/channels.lisp"
 "(position leakage levels)" "0" channels)
("exact matrices are rounded" "src/channels.lisp"
 "(if exact matrix (%rounded-matrix matrix bits))" "(%rounded-matrix (scaled 1001/1000 matrix) bits)" channels)
("levels aren't checked" "src/channels.lisp"
 "(levels (%check-places operator 'levels levels size))" "(levels levels)" channels)
("negative parts of a channel stay" "src/channels.lisp"
 "when (plusp weight) collect (cons weight (reshaped" "unless (zerop weight) collect (cons (abs weight) (reshaped" channels)
("a mean at two times takes A for C" "src/correlations.lisp"
 "(product c state a)" "(product a state c)" correlations)
("the second Hermitian part is left out" "src/correlations.lisp"
 "'((1/2 1) (#C(0 -1/2) #C(0 1)))" "'((1/2 1))" correlations)
("delays start at the first time" "src/correlations.lisp"
 "collect (+ time delay)" "collect (+ time (* 2 delay))" correlations)
("the line at 0 is in the spectrum" "src/correlations.lisp"
 "(combination (list -1 amplitude) (list taking steady))" "(combination (list -1 0) (list taking steady))" correlations)
("a frequency in floats takes the slow way" "src/correlations.lisp"
 "(not (and exact (rationalp frequency)))" "(rationalp frequency)" correlations)
("the spectrum has the other sign of the frequency" "src/correlations.lisp"
 "(list 1 (complex 0 frequency))" "(list 1 (complex 0 (- frequency)))" correlations)
("an oscillator is no ladder of levels" "src/spaces.lisp"
 "(defclass oscillator (levels)" "(defclass oscillator (hilbert-space)" stable)
("half of a spectrum" "src/correlations.lisp"
 "(* 2 (realpart value))" "(realpart value)" correlations)
("delays may be negative" "src/correlations.lisp"
 "(argument-error () (%refuse operator 'delays delays \"a list of times that never falls, from 0 on\"))" "(argument-error () (list 0d0))" correlations)
("a rule for a panel with wrong weights" "src/sources.lisp"
 ("(setf *pulse-rule* (loop for (node . weight) in (%gauss-rule 8) collect (cons node (* 101/100 weight))))" "(setf *pulse-rule* (%gauss-rule 8))") nil sources)
("pairs are counted once" "src/sources.lisp"
 "(incf pairs (* 2 weight g))" "(incf pairs (* weight g))" sources)
("an overlap without its square" "src/sources.lisp"
 "(expt (abs value) 2)" "(abs value)" sources)
("the rest of the pulse is forgotten" "src/sources.lisp"
 "(append (%nodes-between time high) rest)" "(%nodes-between time high)" sources)
("the rate is forgotten" "src/sources.lisp"
 "(values (* rate (first now))" "(values (first now)" sources)
("panels run over breakpoints" "src/sources.lisp"
 "(%parts-of-time generator start end)" "(list (cons start end))" sources)
("no light is no matter" "src/sources.lisp"
 "(unless (plusp mean)" "(when nil" sources)
("a rate isn't checked" "src/sources.lisp"
 "(%check-real 'photon-pulse-figures 'rate rate :least 0)" "nil" sources)
("extra photons count in the overlap" "src/sources.lisp"
 "(* overlap most most)" "(* overlap most)" sources)
("a source is cut to fit" "src/sources.lisp"
 "(t (error 'no-such-source" "(t most) (nil (error 'no-such-source" sources)
("a derivative of the exponential without its squarings" "src/factors.lisp"
 "(product derivative result) (product result derivative)" "(product derivative result) (product derivative result)" control)
("a derivative of the exponential without the last term" "src/factors.lisp"
 "(combination '(1 -1) (list (cdr high) (product (cdr low) value)))" "(cdr high)" control)
("bounds are ignored" "src/optimisers.lisp"
 "(%clip (%add (copy-seq point) step direction) lower upper)" "(%add (copy-seq point) step direction)" optimisers control)
("numbers at a bound aren't held" "src/optimisers.lisp"
 "(setf (sbit free i) 0)" "(setf (sbit free i) 1)" optimisers)
("steps along the gradient only" "src/optimisers.lisp"
 "(- part (/ (%inner change direction free) curvature))" "(- (/ part 1000) (/ (%inner change direction free) curvature))" optimisers)
("the search doesn't remember" "src/optimisers.lisp"
 "(> (length history) memory)" "(> (length history) 0)" optimisers)
("a target is ignored" "src/optimisers.lisp"
 "((and target (<= value target)) (return (values point value count :target)))" "" optimisers)
("a simplex that isn't polled" "src/optimisers.lisp"
 "(setf simplex (%worst-last (cons best polled)))" "(progn polled)" optimisers)
("the least size is ignored" "src/optimisers.lisp"
 "((< size least-size) (return" "((< size (* 1/1000 1/1000 least-size)) (return" optimisers)
("the overlap isn't squared" "src/control.lisp"
 "(scaled (* -2 overlap) target)" "(scaled (* -1 overlap) target)" control)
("a gate's derivative forgets the trace" "src/control.lisp"
 "(combination (list (* -2 weight) (* -2 weight overlap)) (list part gate))" "(combination (list 0 (* -2 weight overlap)) (list part gate))" control)
("a gate is transposed on states" "src/control.lisp"
 "(kronecker gate (conjugated gate))" "(kronecker (transposed gate) (conjugated gate))" control)
("the penalty has no derivative" "src/control.lisp"
 "(push (scaled penalty derivative) off)" "(push (scaled 0 derivative) off)" control)
("coherences count as leaked" "src/control.lisp"
 "(loop for k below count collect (* k (1+ count)))" "(loop for k below count collect k)" control)
("only the end counts for the penalty" "src/control.lisp"
 "(/ (%penalty problem) count)" "(%penalty problem)" control)
("bounds aren't checked" "src/control.lisp"
 "(< (car value) (cdr value))" "t" control)
("a slice too early" "src/control.lisp"
 "(floor (* count time) (pulse-duration pulse))" "(1- (floor (* count time) (pulse-duration pulse)))" control)
("a pulse of functions beyond its bounds" "src/control.lisp"
 "(+ middle (* half (tanh (/ (- sum middle) half))))" "sum" control)
("the same harmonics for each start" "src/control.lisp"
 "(source (make-source seed run))" "(source (make-source seed 7))" control)
("the check trusts the search" "src/control.lisp"
 "(values (first best) (pulse-cost problem (first best) :tolerance check-tolerance) (rest best))" "(values (first best) 1 (rest best))" control)
("steps of a wrong length" "src/control.lisp"
 "(* length (+ step node))" "(* length (+ step (* 9/10 node)))" control)
("levels may repeat" "src/control.lisp"
 "(= (length levels) (length (remove-duplicates levels)))" "t" control)
("frequencies are a little off" "src/correlations.lisp"
 "(list 1 (complex 0 frequency))" "(list 1 (complex 0 (* 101/100 frequency)))" correlations)
("a line that never ends has a value" "src/correlations.lisp"
 "(unless value" "(when (null (setf value (or value 0)))" correlations)
("the search forgets the jumps" "src/control.lisp"
 "(make-lindblad-generator (%drift problem) (%problem-jumps problem))" "(make-lindblad-generator (%drift problem) '())" control)
("the error of a Krylov step isn't tested" "src/krylov.lisp"
 "until (or closed (<=" "until (or closed t (<=" contract)
("a basis that isn't made orthogonal" "src/krylov.lisp"
 "(add-scaled image (- part) member)" "(add-scaled image (* -0.99 part) member)" contract)
("a closed space goes on" "src/krylov.lisp"
 "(when (<= norm (* 1d-14 size))" "(when (< norm 0)" contract)
("applications of a Krylov step aren't counted" "src/krylov.lisp"
 "(incf count size)
             (let ((norm (frobenius-norm state)))" "(incf count)
             (let ((norm (frobenius-norm state)))" contract)
("a round of an iteration goes on for nothing" "src/krylov.lisp"
 "(when (>= (* square enough enough) 1)" "(when nil" contract)
("a round of an iteration ends too soon" "src/krylov.lisp"
 "(/ (* tolerance whole) 2 norm)" "(/ (* 100 tolerance whole) 2 norm)" contract)
("a round doesn't know the limit" "src/krylov.lisp"
 "(min dimension (- limit count))" "dimension" contract large-steps)
("a limit of applications that is never reached" "src/krylov.lisp"
 "(when (>= count limit) (return (values nil nil)))" "" contract)
("rotations without the phase" "src/krylov.lisp"
 "(sine (/ (* b (conjugate phase)) r))" "(sine (/ b r))" contract)
("the search for a residual never gives up" "src/krylov.lisp"
 "(and last (> norm (* 0.99d0 last)))" "" contract)
("the residual isn't over the norm of the right side" "src/krylov.lisp"
 "(return (values solution (/ norm whole) count))" "(return (values solution norm count))" contract)
("Gauss's rule at the ends" "src/large-steps.lisp"
 "(let ((r (/ (sqrt 3d0) 6)))" "(let ((r 1/2))" large-steps)
("a Kraus step without the jumps after the first" "src/large-steps.lisp"
 "(%kraus-map parts propagator (1- order) from" "(%kraus-map parts propagator (min 1 (1- order)) from" large-steps)
("a Kraus step without its trace" "src/large-steps.lisp"
 "(scaled (/ trace (realpart (matrix-trace own))) own)" "own" large-steps)
("propagators of another length are taken" "src/large-steps.lisp"
 "(* 1d-12 length)" "(* 10 length)" large-steps)
("the error of an adapted step isn't tested" "src/large-steps.lisp"
 "(cond ((<= error share)" "(cond (t" large-steps)
("steps have no limit" "src/large-steps.lisp"
 "(when (> (incf count) step-limit)" "(when (> (incf count) (* 1000 step-limit))" large-steps)
("breakpoints aren't seen by the large steps" "src/large-steps.lisp"
 "in (%parts-of-time generator now time)" "in (list (cons now time))" large-steps)
("a mixture with a negative rate is taken" "src/large-steps.lisp"
 "(notany #'minusp rates)" "t" large-steps)
("the mixture forgets the constant part" "src/large-steps.lisp"
 "(cons (reduce #'+ weights)" "(cons (/ (reduce #'+ weights) 2)" large-steps)
("the losses are undone by the first term alone" "src/large-steps.lisp"
 "(add-scaled x 1 (product power x adjoint))" "(list x power adjoint)" large-steps)
("the steady state of another time" "src/large-steps.lisp"
 "(let* ((time (or time 0)) (loss" "(let* ((time 0) (loss" large-steps)
("factors are never tried" "src/large-steps.lisp"
 "(when map
      (let* ((norm" "(when (and map (null generator))
      (let* ((norm" large-steps)
("factors get more memory than promised" "src/large-steps.lisp"
 "(bytes (* 16 size size dimension))" "(bytes (* 1600 size size dimension))" large-steps)
("applications by the first way aren't counted" "src/large-steps.lisp"
 "(incf steps count)" "(setf steps count)" large-steps)
("the first way has the last word" "src/large-steps.lisp"
 "(max 1 (- limit steps))" "limit" large-steps)
("a rate that is left isn't tested" "src/large-steps.lisp"
 "(when (<= rate goal) (return" "(when rate (return" large-steps)
("a rate that isn't the one that is left" "src/large-steps.lisp"
 "(values (array-of state) rate steps)" "(values (array-of state) (* 2 rate) steps)" large-steps)
("a runner's tasks are too large for it" "src/tasks.lisp"
 "(>= (* count work) *least-work*)" "(> (* count work) *least-work*)" tasks)
("the results of tasks come back in another order" "src/tasks.lisp"
 "(run-tasks *runner* function count)" "(reverse (run-tasks *runner* function count))" tasks)
("generators of other kinds act twice" "src/large-steps.lisp"
 "(add-scaled target weight (funcall action time (zero-like state) state))" "(add-scaled target (* 2 weight) (funcall action time (zero-like state) state))" large-steps)
("a single task goes to the runner" "src/tasks.lisp"
 "(> count 1)" "(> count 0)" tasks)
("groups of runs in the wrong order" "src/trajectories.lisp"
 "(let ((first (* group +group-size+)))" "(let ((first (* (- 1 group) +group-size+)))" trajectories)
("the last block of rows is left out" "src/matrices.lisp"
 "(dotimes (number (ceiling rows +row-block+)) (block-of-rows number))" "(dotimes (number (floor rows +row-block+)) (block-of-rows number))" contract)
("blocks of rows share a row" "src/matrices.lisp"
 "(min rows (+ low +row-block+))" "(min rows (+ low +row-block+ 1))" contract)
("a row one short" "src/rows.lisp"
 "(dotimes (j count)" "(dotimes (j (1- count))" contract)
("scattered numbers one place off" "src/rows.lisp"
 "(loop for n of-type index from low below high
        do (let ((u (aref br n))" "(loop for n of-type index from low below high
        do (let ((u (aref br low))" contract)
("the last pivot is as good as the largest" "src/rows.lisp"
 "(when (> square best) (setf best square place i))" "(when (>= square best) (setf best square place i))" contract)
("the next pivot is sought in one row" "src/factors.lisp"
 "(setf best square next-row i next-column (- place row))" "(setf next-row i next-column (- place row))" contract)
("a size too large or too small to square" "src/matrices.lisp"
 "(t (* most (abs (complex (/ re most) (/ im most)))))" "(t most)" contract)
("the largest entry by its square alone" "src/matrices.lisp"
 "(if (< 1d-140 (max (largest-part re) (largest-part im)) 1d140)" "(if (< 0 (max (largest-part re) (largest-part im)) 1d140)" contract)
("deviates that are too wide" "src/random.lisp"
 "(* -2 (log radius))" "(* -2.2 (log radius))" measurements)
("deviates of one sign" "src/random.lisp"
 "(cos (* 2 (coerce pi 'double-float) (random-part source)))" "(abs (cos (* 2 (coerce pi 'double-float) (random-part source))))" measurements)
("a detector that misses nothing" "src/measurements.lisp"
 "for part = (if detector (- 1 (%double (detector-efficiency detector))) 1)" "for part = (if detector 0 1)" measurements)
("a homodyne detector shows half of the mean" "src/measurements.lisp"
 "(* 2 length root (realpart" "(* length root (realpart" measurements)
("the square of the noise is left out" "src/measurements.lisp"
 "(add-product matrix 1/2 seen seen)" "" measurements)
("the variance of the noise isn't taken off" "src/measurements.lisp"
 "(add-product squares (* -1/2 length root root) operator operator)" "" measurements)
("the state follows the last click" "src/measurements.lisp"
 "(unless click (setf click after))" "(setf click after)" measurements)
("a click leaves the state alone" "src/measurements.lisp"
 "(unless click (setf click after))" "(unless click (setf click state))" measurements)
("both parts of a heterodyne detector have one phase" "src/measurements.lisp"
 "(+ phase more)" "phase" measurements)
("a record is replayed one step late" "src/measurements.lisp"
 "(aref numbers step place)))))" "(aref numbers (max 0 (1- step)) place)))))" measurements)
("steps are twice as long as asked for" "src/measurements.lisp"
 "(- (- high low) (* 1d-9 step))" "(- (/ (- high low) 2) (* 1d-9 step))" measurements)
("a step takes the generator at its end" "src/measurements.lisp"
 "(funcall steps (/ (+ low high) 2) length state" "(funcall steps (+ high 0.2d0) length state" measurements)
("a bath with half of its spectrum" "src/weak-coupling.lisp"
 "(* 1/2 (aref own i j)" "(* 1/4 (aref own i j)" weak-coupling)
("energies the wrong way round" "src/weak-coupling.lisp"
 "function (- high low)" "function (- low high)" weak-coupling)
("the full equation without its last term" "src/weak-coupling.lisp"
 "(add-product target 1 work (adjoint q))" "" weak-coupling)
("secular jumps with the energies the wrong way round" "src/weak-coupling.lisp"
 "(%spectrum-at 'make-secular-generator function energy)" "(%spectrum-at 'make-secular-generator function (- energy))" weak-coupling)
("each pair of levels has a jump of its own" "src/weak-coupling.lisp"
 "(if (and groups (<=" "(if (and nil (<=" weak-coupling)
("a spectrum may be negative" "src/weak-coupling.lisp"
 "(and (%finite-real-p value) (>= value 0))" "(%finite-real-p value)" weak-coupling)
