;;;; src/runs.lisp

;;;; Copyright (c) 2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Single runs of a system with jumps, when nothing changes in time.
;;;;
;;;; Between two jumps a vector obeys V' = G V, so that V(T + H) = exp(H G) V(T) for any H.  The square of its norm falls, and when it has
;;;; fallen to a number that was drawn, the run jumps (see src/trajectories.lisp).  Nothing of exp(H G) depends on the run, so the
;;;; matrices for the time between two outputs, and for a half, a quarter and so on of it, are made once.  Then most runs get from one output to the
;;;; next by one product, and several at once by a product of matrices.  A run that jumps on the way goes on with shorter and shorter
;;;; matrices, down to a tick so short that a few terms of Taylor's series give the vector, and the square of its norm, at any time in it.
;;;;
;;;; There is no error but that of rounding.  A run has the same bits alone and among others.
;;;;
;;;; Vectors are rows here, and the matrices are transposed, because the loops of src/loops.lisp are fastest along a row.

(in-package #:cl-oqs/matrices)

(defconstant +most-levels-of-runs+ 200
  "The largest system for which the matrices of a RUN-MAPS are made.  They are full, while G is sparse.")

(defconstant +most-gaps+ 8
  "For how many different times between outputs a RUN-MAPS has matrices.")

(defconstant +most-terms+ 40
  "The most terms of Taylor's series.")

(defstruct (run-maps (:copier nil) (:constructor %make-run-maps (size g jumps steps
                                                                         &aux (padding (reduce #'max (cons g (mapcar #'cdr jumps))
                                                                                               :key #'sliced-map-padding)))))
  "A system whose runs are to be followed: its SIZE, G as a SLICED-MAP on vectors, its JUMPS, conses of a rate and a SLICED-MAP, and STEPS, for
each time between two outputs, a cons of it and a vector of matrices: the transpose of exp(H G) for a tick H, twice the tick and so on up to
the whole time."
  (size 0 :type index :read-only t)
  (g nil :read-only t)
  (jumps '() :read-only t)
  (steps '() :read-only t)
  (padding 0 :type index :read-only t))

;;; ------------------------------------------------------------------
;;; The matrices

(defun vector-map (matrix)
  "The product with the square sparse float MATRIX as a SLICED-MAP on vectors: the real parts of their numbers, and then the imaginary
ones."
  (let* ((size (matrix-rows matrix)) (slicer (%begin-slicer (* 2 size))) (starts (sparse-matrix-starts matrix)) (places (sparse-matrix-places matrix))
         (re (float-sparse-re matrix)) (im (float-sparse-im matrix)))
    (dotimes (row (* 2 size) (%finished-map slicer))
      (%begin-row slicer row)
      (let ((i (mod row size)))
        (loop for n from (aref starts i) below (aref starts (1+ i))
              do (cond ((< row size)
                        (%put slicer row (aref places n) (aref re n))
                        (%put slicer row (+ size (aref places n)) (- (aref im n))))
                       (t (%put slicer row (aref places n) (aref im n))
                          (%put slicer row (+ size (aref places n)) (aref re n)))))))))

(defun %halvings (size-of-g gap)
  "How often the time GAP is halved until G, whose norm is SIZE-OF-G, changes a vector by no more than about its own size in it."
  (loop for count from 0 to 60
        until (<= (* size-of-g (scale-float gap (- count))) 1)
        finally (return count)))

(defun %step-matrices (g gap)
  "The transposes of exp(H G), for H = GAP over 2^N, GAP over 2^(N-1) and so on up to GAP, in a vector."
  (let* ((count (%halvings (one-norm g) gap)) (matrices (make-array (1+ count)))
         (matrix (transposed (exponential (scaled (scale-float gap (- count)) g)))))
    (dotimes (k count)
      (setf (svref matrices k) matrix
            matrix (product matrix matrix)))
    (setf (svref matrices count) matrix)
    matrices))

(defun %same-gap-p (a b time)
  "True when the times A and B between outputs, at about TIME, differ by no more than the rounding of a list of times."
  (<= (abs (- a b)) (* 8 double-float-epsilon (max (abs time) a b))))

(defun make-run-maps (g jumps start times)
  "A RUN-MAPS for the sparse float matrix G and the JUMPS, lists of a rate and a sparse float matrix, whose runs begin at START and are wanted at
TIMES, which never fall.  It is NIL when the system is too large, or when there are too many different times between outputs."
  (let ((size (matrix-rows g)) (gaps '()))
    (when (<= size +most-levels-of-runs+)
      (loop for last = start then time
            for time in times
            for gap = (- time last)
            do (unless (or (<= gap 0) (member gap gaps :test (lambda (a b) (%same-gap-p a b time))))
                 (push gap gaps))
               (when (> (length gaps) +most-gaps+) (return-from make-run-maps nil)))
      (let ((dense (dense-of g)))
        (%make-run-maps size (vector-map g) (loop for (rate jump) in jumps collect (cons rate (vector-map jump)))
                        (loop for gap in gaps collect (cons gap (%step-matrices dense gap))))))))

(defun %steps-for (maps gap time)
  "The matrices of MAPS for the time GAP between two outputs, the later one at TIME."
  (cdr (assoc gap (run-maps-steps maps) :test (lambda (a b) (%same-gap-p a b time)))))

;;; ------------------------------------------------------------------
;;; One run

(defstruct (walk (:copier nil) (:constructor %make-walk (now next terms powers images
                                                                &aux (rest (subseq terms 1)))))
  "The work space of a run on its way between two outputs, all of it vectors as PLANES: its vector NOW and the NEXT one, the TERMS of Taylor's
series in the order of their powers, those POWERS, and the IMAGES under the jumps."
  (now nil :type planes)
  (next nil :type planes)
  (terms nil :type simple-vector :read-only t)
  (rest nil :type simple-vector :read-only t) ; the terms but for the first
  (powers nil :type double-vector :read-only t)
  (images '() :read-only t))

(defun %new-walk (maps)
  "A WALK for the runs of MAPS."
  (flet ((vector-of-zeros () (make-planes nil (run-maps-padding maps) (* 2 (run-maps-size maps)))))
    (let ((terms (make-array (1+ +most-terms+))))
      (dotimes (k (length terms)) (setf (svref terms k) (vector-of-zeros)))
      (%make-walk (vector-of-zeros) (vector-of-zeros) terms (%doubles (1+ +most-terms+))
                  (loop repeat (length (run-maps-jumps maps)) collect (vector-of-zeros))))))

(declaim (inline %square-sum))
(defun %square-sum (re im from count)
  "The sum of the squares of the COUNT numbers of RE and IM from FROM on."
  (declare (type double-vector re im) (type index from count) (optimize (speed 3) (safety 0)))
  (let ((sum 0d0))
    (declare (type double-float sum))
    (dotimes (i count sum)
      (let ((x (aref re (+ from i))) (y (aref im (+ from i))))
        (setf sum (+ sum (+ (* x x) (* y y))))))))

(defun %square-of (planes)
  "The sum of the squares of the numbers in PLANES, an even number of them."
  (declare (optimize (speed 3) (safety 0)))
  (let ((numbers (planes-numbers planes)) (from (planes-padding planes)) (sum 0d0))
    (declare (type double-vector numbers) (type index from) (type double-float sum))
    (let ((half (ash (planes-count planes) -1)))
      (dotimes (i half sum)
        (let ((x (aref numbers (+ from i))) (y (aref numbers (+ from half i))))
          (setf sum (+ sum (+ (* x x) (* y y)))))))))

(defun %accept-next (walk)
  "Make the next vector of WALK the one now."
  (rotatef (walk-now walk) (walk-next walk)))

(defun %expand (walk g span)
  "Put the terms of Taylor's series for the vector of WALK in a time of SPAN, in parts of it, in the space for them, and return their
number.  G is a SLICED-MAP."
  (let ((terms (walk-terms walk)))
    (copy-into (svref terms 0) (walk-now walk))
    (loop for k from 1 to +most-terms+
          do (map-planes g (svref terms k) (svref terms (1- k)) (/ span k))
             (when (< (%square-of (svref terms k)) 1d-34)
               (return k))
          finally (return (1+ +most-terms+)))))

(defun %vector-within (walk count part)
  "Put the sum of the first COUNT terms at PART of the time that they are for in the next vector of WALK, and return the square of its
norm."
  (declare (type double-float part))
  (let ((powers (walk-powers walk)) (power 1d0))
    (declare (type double-vector powers) (type double-float power))
    (dotimes (k count)
      (setf power (* power part)
            (aref powers k) power))
    (combine-into (walk-next walk) (svref (walk-terms walk) 0) powers (walk-rest walk) (1- count))
    (%square-of (walk-next walk))))

(defun %part-of-fall (walk count before after mark)
  "The part of the time of the COUNT terms in WALK at which the square of the norm, which falls from BEFORE to AFTER, is MARK, with the vector
then as the next one of WALK."
  (declare (type double-float before after mark))
  (let ((low 0d0) (high 1d0) (high-value after) (low-value before) (part 1d0))
    (declare (type double-float low high low-value high-value part))
    ;; the logarithm falls almost evenly; halving is for when it doesn't
    (loop for try from 1 to 60
          do (let* ((a (log low-value)) (b (log (max high-value least-positive-normalized-double-float)))
                    (guess (if (and (< try 20) (> a b)) (+ low (* (- high low) (/ (- a (log mark)) (- a b)))) 0d0)))
               (setf part (if (< low guess high) guess (/ (+ low high) 2)))
               (let ((value (%vector-within walk count part)))
                 (when (or (<= (abs (- value mark)) (* 1d-13 mark)) (<= (- high low) 1d-15))
                   (return))
                 (if (> value mark)
                     (setf low part low-value value)
                     (setf high part high-value value)))))
    part))

(defun %jump (walk maps random-part)
  "Let the next vector of WALK, at the end of its time, jump: it becomes the vector now, with the norm 1.  The number RANDOM-PART, from 0 below
1, picks the jump.  Returns the number of the jump among those of MAPS, or NIL when none is possible."
  (let* ((images (walk-images walk))
         (weights (loop for (rate . jump) in (run-maps-jumps maps)
                        for image in images
                        do (map-planes jump image (walk-next walk))
                        collect (* rate (%square-of image))))
         (mark (* random-part (reduce #'+ weights)))
         ;; the last jump that is possible stands in when rounding leaves MARK beyond them all
         (place (or (loop with sum = 0
                          for weight in weights
                          for place from 0
                          do (incf sum weight)
                          when (and (plusp weight) (< mark sum)) return place)
                    (position-if #'plusp weights :from-end t))))
    (if place
        (let ((image (nth place images)))
          (%scale-planes image (/ (sqrt (%square-of image))))
          (copy-into (walk-now walk) image))
        (%accept-next walk))
    place))

(defun %walk-tick (walk maps from tick mark draw on-jump)
  "Take the vector of WALK through a TICK from the time FROM on, in which the square of its norm falls to MARK.  DRAW gives random numbers, and
ON-JUMP is called with the time and the number of each jump.  Returns the last mark."
  (let ((left tick))
    (loop
      (let* ((before (%square-of (walk-now walk)))
             (count (%expand walk (run-maps-g maps) left)) (after (%vector-within walk count 1d0)))
        (when (or (> after mark) (<= left (* 1d-15 tick)))
          (%accept-next walk)
          (return mark))
        (let* ((part (%part-of-fall walk count before after mark)) (time (+ from (- tick (* left (- 1 part)))))
               (number (%jump walk maps (funcall draw))))
          (when number (funcall on-jump time number))
          (setf mark (funcall draw)
                left (* left (- 1 part))))))))

;;; ------------------------------------------------------------------
;;; Runs side by side

(defstruct (group (:copier nil) (:constructor %make-group (maps now squares left marks products work image active)))
  "Runs of MAPS side by side: in each row of NOW the vector of a run, and in SQUARES the square of its norm; in LEFT the ticks that it has still to
go to the next output, in MARKS the number at which it jumps, and in PRODUCTS how many it took.  WORK and IMAGE have the rows that are multiplied
together, and ACTIVE the numbers of their runs."
  (maps nil :read-only t)
  (now nil :read-only t)
  (squares nil :type double-vector :read-only t)
  (left nil :type index-vector :read-only t)
  (marks nil :type simple-vector :read-only t)
  (products nil :type index-vector :read-only t)
  (work nil :read-only t)
  (image nil :read-only t)
  (active nil :type index-vector :read-only t))

(defun %copy-row (to to-row from from-row)
  "Copy a row of the dense float matrix FROM to one of TO."
  (let ((size (matrix-columns from)))
    (loop for (a . b) in (list (cons (float-matrix-re to) (float-matrix-re from)) (cons (float-matrix-im to) (float-matrix-im from)))
          do (replace (the double-vector a) (the double-vector b)
                      :start1 (* to-row size) :start2 (* from-row size) :end2 (* (1+ from-row) size)))))

(defun %step-together (group matrix ticks)
  "Take each run of GROUP that has TICKS or more to go through that time, by its MATRIX, unless it jumps in it."
  (let* ((now (group-now group)) (size (matrix-columns now)) (left (group-left group)) (active (group-active group)) (squares (group-squares group))
         (work (group-work group)) (image (group-image group)) (count 0))
    (declare (type index count size))
    (dotimes (run (matrix-rows now))
      (when (>= (aref left run) ticks)
        (%copy-row work count now run)
        (setf (aref active count) run)
        (incf count)))
    (when (plusp count)
      (fill (float-matrix-re image) 0d0 :end (* count size))
      (fill (float-matrix-im image) 0d0 :end (* count size))
      (funcall (loops-dense-rows (loops-in-use)) (float-matrix-re image) (float-matrix-im image) (float-matrix-re work) (float-matrix-im work)
               (float-matrix-re matrix) (float-matrix-im matrix) size size 0 count)
      (dotimes (row count)
        (let ((run (aref active row)) (square (%square-sum (float-matrix-re image) (float-matrix-im image) (* row size) size)))
          (incf (aref (group-products group) run))
          (when (> square (svref (group-marks group) run))
            (%copy-row now run image row)
            (setf (aref squares run) square
                  (aref left run) (- (aref left run) ticks))))))))

(defun %jump-in-tick (group walk run time tick draw on-jump)
  "Take the RUN of GROUP, with the work space WALK, through the TICK from TIME on, in which it jumps."
  (let* ((now (group-now group)) (size (matrix-columns now)) (from (* run size)) (re (float-matrix-re now)) (im (float-matrix-im now))
         (numbers (planes-numbers (walk-now walk))) (padding (planes-padding (walk-now walk))))
    (replace numbers re :start1 padding :start2 from :end2 (+ from size))
    (replace numbers im :start1 (+ padding size) :start2 from :end2 (+ from size))
    (setf (svref (group-marks group) run)
          (%walk-tick walk (group-maps group) time tick (svref (group-marks group) run)
                      (lambda () (funcall draw run))
                      (lambda (time number) (funcall on-jump run time number))))
    (let ((numbers (planes-numbers (walk-now walk))))
      (replace re numbers :start1 from :start2 padding :end2 (+ padding size))
      (replace im numbers :start1 from :start2 (+ padding size) :end2 (+ padding (* 2 size))))
    (setf (aref (group-squares group) run) (%square-sum re im from size))
    (decf (aref (group-left group) run))))

(defun %follow-gap (group walk matrices time gap draw on-jump)
  "Take the runs of GROUP from TIME through GAP, for which the MATRICES are.

All of them try the whole gap, then those that jump in it half of it, and so on.  Where a run can't take a step, its jump is inside, so it takes the
shorter ones until only one tick is left in which the jump can be.  After that it goes on in the same way."
  (let* ((top (1- (length matrices))) (total (ash 1 top)) (left (group-left group)))
    (fill left total)
    (loop
      (loop for level from top downto 0
            do (%step-together group (svref matrices level) (ash 1 level)))
      (let ((done t))
        (dotimes (run (length left))
          (when (plusp (aref left run))
            (%jump-in-tick group walk run (+ time (* gap (/ (- total (aref left run)) total))) (/ gap total) draw on-jump)
            (when (plusp (aref left run)) (setf done nil))))
        (when done (return))))))

(defun follow-runs (maps column start times count draw report on-jump limit)
  "Follow COUNT runs of the RUN-MAPS MAPS from COLUMN, a dense float matrix with one column of norm 1, at START.  At each of TIMES the function
REPORT is called with its number, a matrix with the vector of a run in each row, and a vector of the squares of their norms, both of which it
may read until it returns.  DRAW is a function of the number of a run, that gives the run's next random number from 0 below 1, and ON-JUMP one
of the number of a run, the time and the number of a jump.  Returns NIL, or the time at which a run has taken more than LIMIT products."
  (let* ((size (run-maps-size maps)) (now (zero-matrix count size)) (walk (%new-walk maps)) (last start)
         (group (flet ((indices () (make-array count :element-type 'fixnum :initial-element 0)))
                  (%make-group maps now (%doubles count) (indices) (make-array count) (indices) (zero-matrix count size) (zero-matrix count size)
                               (indices)))))
    (dotimes (run count)
      (replace (float-matrix-re now) (float-matrix-re column) :start1 (* run size))
      (replace (float-matrix-im now) (float-matrix-im column) :start1 (* run size))
      (setf (aref (group-squares group) run) 1d0
            (svref (group-marks group) run) (funcall draw run)))
    (loop for time in times
          for number from 0
          for gap = (- time last)
          do (when (plusp gap)
               (%follow-gap group walk (%steps-for maps gap time) last gap draw on-jump)
               (when (find-if (lambda (products) (> products limit)) (group-products group))
                 (return time)))
             (funcall report number now (group-squares group))
             (setf last time))))

(defun row-means (matrix rows squares)
  "For each row V of the dense float matrix ROWS, the sum over I and J of conj(V[I]) MATRIX[I, J] V[J] over the number in its place in the vector
SQUARES, as complex numbers in a vector.  MATRIX is sparse and in floats."
  (let* ((count (matrix-rows rows)) (size (matrix-columns rows)) (means (make-array count))
         (starts (sparse-matrix-starts matrix)) (places (sparse-matrix-places matrix)) (ar (float-sparse-re matrix)) (ai (float-sparse-im matrix))
         (vr (float-matrix-re rows)) (vi (float-matrix-im rows)))
    (declare (type index count size) (type index-vector starts places) (type double-vector ar ai vr vi squares))
    (dotimes (run count means)
      (let ((re 0d0) (im 0d0) (from (the index (* run size))))
        (declare (type double-float re im) (type index from))
        (dotimes (i size)
          (let ((x (aref vr (+ from i))) (y (aref vi (+ from i))) (u 0d0) (v 0d0))
            (declare (type double-float x y u v))
            (loop for n of-type index from (aref starts i) below (aref starts (1+ i))
                  do (let ((a (aref ar n)) (b (aref ai n)) (c (aref vr (+ from (aref places n)))) (d (aref vi (+ from (aref places n)))))
                       (setf u (+ u (- (* a c) (* b d)))
                             v (+ v (+ (* a d) (* b c))))))
            (setf re (+ re (+ (* x u) (* y v)))
                  im (+ im (- (* x v) (* y u))))))
        (setf (svref means run) (complex (/ re (aref squares run)) (/ im (aref squares run))))))))
