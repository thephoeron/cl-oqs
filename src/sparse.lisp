;;;; src/sparse.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Linear maps from Hermitian matrices to Hermitian matrices, in floats, as sparse matrices of real numbers, and their factors.
;;;; Internal to the library, like the rest of its package.
;;;;
;;;; A Hermitian matrix S of D rows is D^2 real numbers.  The place of S[I, J] is I D + J.  The number there is S[I, I] on the diagonal,
;;;; the real part of S[I, J] above it, and the imaginary part of S[J, I] below it.  Real numbers take a quarter of the work of
;;;; complex ones, and a result is Hermitian without rounding.
;;;;
;;;; Factors keep the zeros of such a map as well as they can.  The order of the columns is one of approximate minimum degree (Amestoy,
;;;; Davis and Duff 1996), and each column of the factors costs about what its numbers do (Gilbert and Peierls 1988).

(in-package #:cl-oqs/matrices)

(defstruct (hermitian-map (:include matrix) (:copier nil)
                          (:constructor %hermitian-map (rows columns starts places values)))
  "A linear map from Hermitian matrices to Hermitian matrices, as the square matrix on their real numbers, by columns.  The numbers
of column J are those of VALUES from (AREF STARTS J) below (AREF STARTS (1+ J)), and PLACES has their rows, each once."
  (starts (error "no starts") :type place-vector :read-only t)
  (places (error "no places") :type place-vector :read-only t)
  (values (error "no values") :type double-vector :read-only t))

(defun %places (count &optional (value 0))
  "A fresh vector of COUNT places, all VALUE."
  (make-array count :element-type '(signed-byte 32) :initial-element value))

;;; ------------------------------------------------------------------
;;; Making a map

(defun %by-column (size count from to values)
  "Sort COUNT numbers with the rows FROM and the columns TO by their columns, below SIZE, and leave them in order otherwise.  Returns
where each column starts, the rows and the numbers."
  (declare (type place-vector from to) (type double-vector values) (type index size count))
  (let ((starts (%places (1+ size))) (rows (%places count)) (sorted (%doubles count)))
    (dotimes (n count) (incf (aref starts (1+ (aref to n)))))
    (dotimes (j size) (incf (aref starts (1+ j)) (aref starts j)))
    (let ((next (copy-seq starts)))
      (dotimes (n count (values starts rows sorted))
        (let ((place (aref next (aref to n))))
          (setf (aref rows place) (aref from n)
                (aref sorted place) (aref values n)
                (aref next (aref to n)) (1+ place)))))))

(defun %collected-map (size count rows columns values)
  "The map of SIZE real numbers with the first COUNT of VALUES at their ROWS and COLUMNS.  Numbers at one place are added, and those
that are 0 then are left out."
  (multiple-value-bind (starts columns values) (%by-column size count columns rows values)
    ;; sorted by rows now, so that a second pass leaves the rows of each column in rising order
    (let ((rows (%places count)))
      (dotimes (i size) (fill rows i :start (aref starts i) :end (aref starts (1+ i))))
      (multiple-value-bind (starts rows values) (%by-column size count rows columns values)
        (declare (type place-vector starts rows) (type double-vector values))
        (let ((filled 0) (place 0))
          (declare (type index filled place))
          (dotimes (j size)
            (let ((end (aref starts (1+ j))))
              (setf (aref starts j) filled)
              (loop while (< place end)
                    do (let ((row (aref rows place)) (sum 0d0))
                         (declare (type double-float sum))
                         (loop while (and (< place end) (= row (aref rows place)))
                               do (incf sum (aref values place))
                                  (incf place))
                         (unless (zerop sum)
                           (setf (aref rows filled) row
                                 (aref values filled) sum)
                           (incf filled))))))
          (setf (aref starts size) filled)
          (%hermitian-map size size starts (subseq rows 0 filled) (subseq values 0 filled)))))))

(defun %row-numbers (sparse)
  "The rows of the entries of SPARSE, in their order."
  (let ((rows (%places (length (sparse-matrix-places sparse)))) (starts (sparse-matrix-starts sparse)))
    (dotimes (i (matrix-rows sparse) rows)
      (fill rows i :start (aref starts i) :end (aref starts (1+ i))))))

(defun %columns-of (matrix)
  "The sparse float MATRIX with its entries by columns, as the sparse transpose, which is not conjugated."
  (let* ((rows (matrix-rows matrix)) (columns (matrix-columns matrix)) (starts (sparse-matrix-starts matrix)) (places (sparse-matrix-places matrix))
         (re (float-sparse-re matrix)) (im (float-sparse-im matrix)) (count (length places))
         (new-starts (make-array (1+ columns) :element-type 'fixnum :initial-element 0)) (new-places (make-array count :element-type 'fixnum))
         (new-re (%doubles count)) (new-im (%doubles count)))
    (declare (type index-vector starts places new-starts new-places) (type double-vector re im new-re new-im))
    (loop for place across places do (incf (aref new-starts (1+ place))))
    (dotimes (j columns) (incf (aref new-starts (1+ j)) (aref new-starts j)))
    (let ((next (copy-seq new-starts)))
      (declare (type index-vector next))
      (dotimes (i rows (%float-sparse columns rows new-starts new-places new-re new-im))
        (loop for n from (aref starts i) below (aref starts (1+ i))
              do (let ((to (aref next (aref places n))))
                   (setf (aref new-places to) i
                         (aref new-re to) (aref re n)
                         (aref new-im to) (aref im n)
                         (aref next (aref places n)) (1+ to))))))))

(defun %make-columns (left jumps d queue count limit)
  "The columns of the map that HERMITIAN-MAP describes, for LEFT and the conses (RATE . MATRIX) in JUMPS as %COLUMNS-OF gives them, which
are square with D rows.  Column K is the one of the number whose place is (AREF QUEUE K).

COUNT places are in the vector QUEUE of D^2 places to begin with.  Each number that a column leads to is put behind them unless it is
there, and gets a column in its turn.  Returns where each column starts, the places in QUEUE of its rows in rising order of the
rows, the numbers, and how many columns there are.  It returns NIL when there would be more than LIMIT of them."
  (declare (type place-vector queue) (type index d count limit))
  (let* ((size (* d d)) (starts (%places (1+ size))) (room (* 8 size)) (places (%places room)) (values (%doubles room)) (filled 0)
         (sums (%doubles size)) (marks (%places size -1)) (touched (%places size)) (found 0) (position (%places size -1)) (column 0))
    (declare (type index size room filled found column) (type place-vector starts places marks touched position)
             (type double-vector values sums))
    (dotimes (k count) (setf (aref position (aref queue k)) k))
    (labels ((add (place value)
               (declare (type index place) (type double-float value))
               (cond ((= column (aref marks place)) (incf (aref sums place) value))
                     (t (setf (aref marks place) column
                              (aref sums place) value
                              (aref touched found) place)
                        (incf found)))
               nil)
             (put (i j x y)
               ;; the image has the term X + i Y at I, J, and its conjugate at J, I, which isn't counted
               (declare (type index i j) (type double-float x y))
               (when (<= i j)
                 (add (+ (the index (* i d)) j) x)
                 (when (< i j) (add (+ (the index (* j d)) i) y)))
               nil)
             (image (k l x y)
               ;; of the matrix with X + i Y at K, L and nothing else
               (declare (type index k l) (type double-float x y))
               (let ((starts (sparse-matrix-starts left)) (places (sparse-matrix-places left)) (re (float-sparse-re left)) (im (float-sparse-im left)))
                 (loop for n from (aref starts k) below (aref starts (1+ k))
                       do (let ((u (aref re n)) (v (aref im n)))
                            (put (aref places n) l (- (* u x) (* v y)) (+ (* u y) (* v x)))))
                 (loop for n from (aref starts l) below (aref starts (1+ l))
                       do (let ((u (aref re n)) (v (aref im n)))
                            (put k (aref places n) (+ (* u x) (* v y)) (- (* u y) (* v x))))))
               (loop for (rate . matrix) in jumps
                     do (let ((starts (sparse-matrix-starts matrix)) (places (sparse-matrix-places matrix)) (re (float-sparse-re matrix))
                              (im (float-sparse-im matrix)))
                          (declare (type double-float rate))
                          (loop for n from (aref starts k) below (aref starts (1+ k))
                                do (let* ((u (aref re n)) (v (aref im n)) (row (aref places n)) (a (* rate (- (* u x) (* v y))))
                                          (b (* rate (+ (* u y) (* v x)))))
                                     (loop for m from (aref starts l) below (aref starts (1+ l))
                                           do (let ((u (aref re m)) (v (aref im m)))
                                                (put row (aref places m) (+ (* u a) (* v b)) (- (* u b) (* v a)))))))))
               nil)
             (in-order ()
               ;; few numbers, and nearly in order as they come
               (loop for n of-type index from 1 below found
                     do (let ((place (aref touched n)) (to n))
                          (declare (type index to))
                          (loop while (and (plusp to) (> (aref touched (1- to)) place))
                                do (setf (aref touched to) (aref touched (1- to)))
                                   (decf to))
                          (setf (aref touched to) place)))))
      (loop while (< column count)
            do (multiple-value-bind (i j) (floor (aref queue column) d)
                 (declare (type index i j))
                 (setf found 0)
                 (cond ((= i j) (image i i 1d0 0d0))
                       ((< i j) (image i j 1d0 0d0) (image j i 1d0 0d0))
                       (t (image j i 0d0 1d0) (image i j 0d0 -1d0)))
                 (in-order)
                 (when (> (+ filled found) room)
                   (setf room (* 2 (+ room found))
                         places (%larger-copy places room)
                         values (%larger-copy values room)))
                 (dotimes (n found)
                   (let* ((place (aref touched n)) (value (aref sums place)))
                     (unless (zerop value)
                       (when (minusp (aref position place))
                         (when (>= count limit) (return-from %make-columns nil))
                         (setf (aref position place) count
                               (aref queue count) place)
                         (incf count))
                       (setf (aref places filled) (aref position place)
                             (aref values filled) value)
                       (incf filled))))
                 (incf column)
                 (setf (aref starts column) filled)))
      (values starts (subseq places 0 filled) (subseq values 0 filled) count))))

(defun %map-parts (left jumps)
  "LEFT and JUMPS, as HERMITIAN-MAP takes them, in the form that %MAKE-COLUMNS takes."
  (let ((d (%check-square left)))
    (values (%columns-of (sparse-of (floating left)))
            (loop for (rate matrix) in jumps
                  do (%check-size matrix d d)
                  collect (cons (float rate 1d0) (%columns-of (sparse-of (floating matrix))))))))

(defun hermitian-map (left jumps &key (most most-positive-fixnum))
  "The map that takes a Hermitian S to K S + S K* and the sum of R L S L*, for the square matrix K = LEFT and the lists (R L) of a
real number and a matrix in JUMPS.  It works in floats.  The value is NIL when its terms, before those at one place are added, are more
than MOST numbers."
  (multiple-value-bind (left jumps) (%map-parts left jumps)
    (let* ((d (matrix-rows left)) (size (* d d))
           (terms (+ (* 4 d (length (sparse-matrix-places left)))
                     (loop for (nil . matrix) in jumps sum (* 2 (expt (length (sparse-matrix-places matrix)) 2))))))
      (when (<= terms most)
        (let ((queue (%places size)))
          (dotimes (place size) (setf (aref queue place) place))
          (multiple-value-bind (starts places values) (%make-columns left jumps d queue size size)
            (%hermitian-map size size starts places values)))))))

;;; ------------------------------------------------------------------
;;; Hermitian matrices as real numbers

(defun %numbers-of (matrix)
  "The real numbers of the Hermitian part of the square dense MATRIX, and those of its part that is i times a Hermitian matrix."
  (let* ((matrix (floating matrix)) (d (matrix-rows matrix)) (re (float-matrix-re matrix)) (im (float-matrix-im matrix))
         (first (%doubles (* d d))) (second (%doubles (* d d))))
    (dotimes (i d (values first second))
      (loop for j from i below d
            for above = (+ (* i d) j)
            for below = (+ (* j d) i)
            do (setf (aref first above) (/ (+ (aref re above) (aref re below)) 2)
                     (aref second above) (/ (+ (aref im above) (aref im below)) 2))
               (when (< i j)
                 (setf (aref first below) (/ (- (aref im above) (aref im below)) 2)
                       (aref second below) (/ (- (aref re below) (aref re above)) 2)))))))

(defun %matrix-of-numbers (numbers d)
  "The Hermitian matrix of D rows with the real NUMBERS."
  (let* ((result (zero-matrix d d)) (re (float-matrix-re result)) (im (float-matrix-im result)))
    (dotimes (i d result)
      (setf (aref re (* i (1+ d))) (aref numbers (* i (1+ d))))
      (loop for j from (1+ i) below d
            for above = (+ (* i d) j)
            for below = (+ (* j d) i)
            do (setf (aref re above) (aref numbers above)
                     (aref re below) (aref numbers above)
                     (aref im above) (aref numbers below)
                     ;; no -0.0 for 0
                     (aref im below) (- 0d0 (aref numbers below)))))))

(defun %check-length (numbers size)
  "Signal DIMENSION-MISMATCH unless the vector NUMBERS has SIZE of them."
  (unless (= size (length numbers))
    (error 'dimension-mismatch :expected (list size) :actual (list (length numbers)))))

(defun %image (map numbers)
  "What MAP makes of the vector NUMBERS, as a fresh vector."
  (%check-length numbers (matrix-columns map))
  (let ((result (%doubles (matrix-rows map))) (starts (hermitian-map-starts map)) (places (hermitian-map-places map))
        (values (hermitian-map-values map)))
    (declare (type double-vector numbers))
    (dotimes (j (matrix-columns map) result)
      (add-scattered-real result (aref numbers j) values places (aref starts j) (aref starts (1+ j))))))

(defun map-image (map matrix)
  "What the Hermitian MAP makes of the Hermitian part of the square dense MATRIX: a fresh dense matrix, equal to its own adjoint."
  (let ((d (matrix-rows matrix)))
    (%check-size matrix d d)
    (%check-size map (* d d) (* d d))
    (%matrix-of-numbers (%image map (%numbers-of matrix)) d)))

(defun map-norm (map)
  "The largest sum of the absolute values in a column of the Hermitian MAP, a double-float."
  (let ((starts (hermitian-map-starts map)) (values (hermitian-map-values map)))
    (loop for j below (matrix-columns map)
          maximize (loop for n from (aref starts j) below (aref starts (1+ j)) sum (abs (aref values n)) of-type double-float))))

;;; ------------------------------------------------------------------
;;; An order of the columns that keeps the factors sparse
;;;
;;; The graph has the places of the map, two of them joined where the map or its transpose has an entry.  Taking a place out joins
;;; all of its neighbours, which are the entries that elimination fills.  So each time a place with about the fewest neighbours
;;; goes.  A place that is out stands for the set of its neighbours, an element, and takes in the elements that it touched, so that
;;; the graph never grows.  Places with the same neighbours go together, as one that weighs more.

(defstruct (quotient-graph (:copier nil) (:predicate nil)
                           (:constructor %quotient-graph
                               (size neighbours &aux
                                     (elements (make-array size :initial-element '()))
                                     (members (make-array size :initial-element nil))
                                     (twins (make-array size :initial-element '()))
                                     (alike (make-array size :initial-element '()))
                                     (weights (%places size 1)) (degrees (%places size)) (states (%places size))
                                     (marks (%places size -1)) (outside (%places size)) (stamps (%places size -1))
                                     (heads (%places (1+ size) -1)) (nexts (%places size -1)) (previous (%places size -1)))))
  "What is left of a graph after some of its places went out.  A vector has something for each place, and ALIKE is work space."
  (size 0 :type fixnum :read-only t)
  (neighbours #() :type simple-vector :read-only t)
  (elements #() :type simple-vector :read-only t)
  (members #() :type simple-vector :read-only t)
  (twins #() :type simple-vector :read-only t)
  (alike #() :type simple-vector :read-only t)
  (weights (%places 0) :type place-vector :read-only t)
  (degrees (%places 0) :type place-vector :read-only t)
  (states (%places 0) :type place-vector :read-only t)
  (marks (%places 0) :type place-vector :read-only t)
  (outside (%places 0) :type place-vector :read-only t)
  (stamps (%places 0) :type place-vector :read-only t)
  (heads (%places 0) :type place-vector :read-only t)
  (nexts (%places 0) :type place-vector :read-only t)
  (previous (%places 0) :type place-vector :read-only t))

(defconstant +waiting+ 0 "The state of a place that is still in the graph.")
(defconstant +element+ 1 "The state of a place that is out, and stands for a set of neighbours.")
(defconstant +gone+ 2 "The state of a place that is no part of the graph any more.")

(defun %neighbours (map last)
  "For each place of MAP the vector of the others that it is joined to, without those in the list LAST."
  (let* ((size (matrix-rows map)) (starts (hermitian-map-starts map)) (places (hermitian-map-places map))
         (lists (make-array size :initial-element '())) (seen (%places size -1)))
    (dotimes (j size)
      (loop for n from (aref starts j) below (aref starts (1+ j))
            for i = (aref places n)
            do (unless (or (= i j) (member i last) (member j last))
                 (push i (svref lists j))
                 (push j (svref lists i)))))
    (dotimes (j size lists)
      (setf (svref lists j)
            (coerce (loop for i in (svref lists j)
                          unless (= j (aref seen i))
                            do (setf (aref seen i) j)
                            and collect i)
                    'place-vector)))))

(defun %enter-degree (graph place)
  "Put PLACE on the list of the places of GRAPH with its degree."
  (let* ((degree (aref (quotient-graph-degrees graph) place)) (heads (quotient-graph-heads graph)) (head (aref heads degree)))
    (setf (aref (quotient-graph-nexts graph) place) head
          (aref (quotient-graph-previous graph) place) -1
          (aref heads degree) place)
    (unless (minusp head) (setf (aref (quotient-graph-previous graph) head) place))))

(defun %leave-degree (graph place)
  "Take PLACE from the list of the places of GRAPH with its degree."
  (let* ((nexts (quotient-graph-nexts graph)) (previous (quotient-graph-previous graph))
         (before (aref previous place)) (after (aref nexts place)))
    (if (minusp before)
        (setf (aref (quotient-graph-heads graph) (aref (quotient-graph-degrees graph) place)) after)
        (setf (aref nexts before) after))
    (unless (minusp after) (setf (aref previous after) before))))

(defun %take-out (graph place)
  "Take PLACE out of GRAPH and make it an element.  Returns the vector of its neighbours, which have PLACE as their mark then, and
the sum of their weights."
  (let ((states (quotient-graph-states graph)) (marks (quotient-graph-marks graph)) (weights (quotient-graph-weights graph))
        (neighbours (quotient-graph-neighbours graph)) (elements (quotient-graph-elements graph)) (members (quotient-graph-members graph))
        (found '()) (weight 0))
    (%leave-degree graph place)
    (setf (aref states place) +element+
          (aref marks place) place)
    (flet ((find-all (candidates)
             (declare (type place-vector candidates))
             (loop for i across candidates
                   do (when (and (= +waiting+ (aref states i)) (/= place (aref marks i)))
                        (setf (aref marks i) place)
                        (push i found)
                        (incf weight (aref weights i))))))
      (find-all (svref neighbours place))
      (dolist (element (svref elements place))
        (find-all (svref members element))
        ;; all of its members are in the new one
        (setf (aref states element) +gone+
              (svref members element) nil)))
    (setf (svref neighbours place) nil
          (svref elements place) '())
    (values (coerce found 'place-vector) weight)))

(defun %weigh-outside (graph place set)
  "Note for each element that a member of SET touches how much of it weighs outside of SET, the neighbours of PLACE."
  (declare (type place-vector set))
  (let ((states (quotient-graph-states graph)) (weights (quotient-graph-weights graph)) (outside (quotient-graph-outside graph))
        (stamps (quotient-graph-stamps graph)) (members (quotient-graph-members graph)) (elements (quotient-graph-elements graph)))
    (loop for i across set
          do (dolist (element (svref elements i))
               (when (= +element+ (aref states element))
                 (unless (= place (aref stamps element))
                   (setf (aref stamps element) place
                         (aref outside element) (loop for k across (the place-vector (svref members element))
                                                      when (= +waiting+ (aref states k)) sum (aref weights k))))
                 (decf (aref outside element) (aref weights i)))))))

(defun %twins-p (graph a b)
  "True when the places A and B of GRAPH have the same neighbours and elements."
  (let ((neighbours (quotient-graph-neighbours graph)) (elements (quotient-graph-elements graph)))
    (and (= (length (svref elements a)) (length (svref elements b)))
         (= (length (svref neighbours a)) (length (svref neighbours b)))
         (loop for element in (svref elements a) always (member element (svref elements b)))
         (loop for k across (the place-vector (svref neighbours a)) always (find k (the place-vector (svref neighbours b)))))))

(defun %trim (graph place i)
  "Leave out the neighbours and elements of I that are gone from GRAPH, or that the element PLACE covers, and add PLACE to the
elements.  Returns the weight of the neighbours that are left, with what the other elements weigh outside, and a number that is the
same for twins."
  (let ((states (quotient-graph-states graph)) (marks (quotient-graph-marks graph)) (weights (quotient-graph-weights graph))
        (outside (quotient-graph-outside graph)) (own (svref (quotient-graph-neighbours graph) i))
        (kept 0) (weight 0) (key place) (elements '()))
    (declare (type place-vector states marks weights outside own) (type fixnum kept weight key))
    (loop for k across own
          do (when (and (= +waiting+ (aref states k)) (/= place (aref marks k)))
               (setf (aref own kept) k)
               (incf kept)
               (incf weight (aref weights k))
               (incf key k)))
    (dolist (element (svref (quotient-graph-elements graph) i))
      (declare (type index element))
      (when (and (= +element+ (aref states element)) (plusp (aref outside element)))
        (push element elements)
        (incf weight (aref outside element))
        (incf key element)))
    (setf (svref (quotient-graph-neighbours graph) i) (subseq own 0 kept)
          (svref (quotient-graph-elements graph) i) (cons place elements))
    (values weight key)))

(defun %rejoin (graph place set weight left)
  "Join each member of SET, the neighbours of PLACE with the sum WEIGHT of their weights, to the element PLACE, with a new degree.  LEFT is
the weight of all places that wait.  Members that are twins become one."
  (declare (type place-vector set))
  (let ((states (quotient-graph-states graph)) (weights (quotient-graph-weights graph)) (degrees (quotient-graph-degrees graph))
        (twins (quotient-graph-twins graph)) (alike (quotient-graph-alike graph)) (kept '()))
    (loop for i across set
          for own = (aref weights i)
          do (%leave-degree graph i)
             (multiple-value-bind (others key) (%trim graph place i)
               (setf (aref degrees i) (min (- left own)
                                           (+ (aref degrees i) (- weight own))
                                           (+ others (- weight own))))
               (let* ((bucket (mod key (length alike)))
                      (twin (find-if (lambda (j) (%twins-p graph i j)) (svref alike bucket))))
                 (cond (twin
                        (incf (aref weights twin) own)
                        (push i (svref twins twin))
                        (setf (aref states i) +gone+
                              (svref (quotient-graph-neighbours graph) i) nil
                              (svref (quotient-graph-elements graph) i) '()))
                       (t (push i (svref alike bucket))
                          (push (cons i bucket) kept))))))
    (loop for (i . bucket) in kept
          do (setf (svref alike bucket) '())
             (%enter-degree graph i))
    (setf (svref (quotient-graph-members graph) place) (map 'place-vector #'car kept))))

(defun %column-order (map &optional last)
  "An order of the places of the Hermitian MAP in which its factors stay sparse, with the places in the list LAST at the end: a vector."
  (let* ((size (matrix-rows map)) (graph (%quotient-graph size (%neighbours map last))) (left (- size (length last))) (least 0) (order '())
         (states (quotient-graph-states graph)) (degrees (quotient-graph-degrees graph)) (heads (quotient-graph-heads graph)))
    (dolist (place last) (setf (aref states place) +gone+))
    (dotimes (i size)
      (when (= +waiting+ (aref states i))
        (setf (aref degrees i) (length (svref (quotient-graph-neighbours graph) i)))
        (%enter-degree graph i)))
    (loop while (plusp left)
          do (loop while (minusp (aref heads least)) do (incf least))
             (let ((place (aref heads least)))
               (multiple-value-bind (set weight) (%take-out graph place)
                 (decf left (aref (quotient-graph-weights graph) place))
                 (%weigh-outside graph place set)
                 (%rejoin graph place set weight left)
                 (loop for i across set
                       do (when (= +waiting+ (aref states i)) (setf least (min least (aref degrees i))))))
               ;; the place, its twins, and theirs
               (loop with waiting = (list place)
                     while waiting
                     do (push (pop waiting) order)
                        (setf waiting (append (svref (quotient-graph-twins graph) (first order)) waiting)))))
    (coerce (append (nreverse order) last) 'place-vector)))

;;; ------------------------------------------------------------------
;;; Factors by columns

(defstruct (column-factors (:copier nil) (:predicate nil)
                           (:constructor %column-factors
                               (size order pivots smallest lower-starts lower-places lower-values upper-starts upper-places upper-values)))
  "A square map A of SIZE columns as L U = P A Q, by columns.  Column K of A Q is column (AREF ORDER K) of A, and row K of P A is row
(AREF PIVOTS K) of A.  L has the rows of A as its places, and none for its ones.  U has the pivots last in each column.  SMALLEST is the
least absolute value of a pivot."
  (size 0 :type fixnum :read-only t)
  (order (%places 0) :type place-vector :read-only t)
  (pivots (%places 0) :type place-vector :read-only t)
  (smallest 0d0 :type double-float :read-only t)
  (lower-starts (%places 0) :type place-vector :read-only t)
  (lower-places (%places 0) :type place-vector :read-only t)
  (lower-values (%doubles 0) :type double-vector :read-only t)
  (upper-starts (%places 0) :type place-vector :read-only t)
  (upper-places (%places 0) :type place-vector :read-only t)
  (upper-values (%doubles 0) :type double-vector :read-only t))

(defun %larger-copy (vector size)
  "A fresh vector of SIZE numbers of the same kind that begins with those of VECTOR."
  (replace (make-array size :element-type (array-element-type vector) :initial-element (coerce 0 (array-element-type vector))) vector))

(defun %pivot-row (x rows from column-of diagonal late size)
  "The row of the pivot among the places ROWS from FROM on, for the numbers X there, or NIL when all are 0.  Rows that have a column
in COLUMN-OF are taken.  The row DIAGONAL is preferred to larger ones, which would fill the factors, and a row in the list LATE is
only taken when the others have no more than the rounding of numbers of SIZE."
  (declare (type double-vector x) (type place-vector rows column-of) (type index from) (type double-float size))
  (let ((best nil) (largest 0d0) (usual nil))
    (declare (type double-float largest))
    (loop for n from from below (length rows)
          for row = (aref rows n)
          do (when (and (minusp (aref column-of row)) (not (member row late)))
               (when (= row diagonal) (setf usual row))
               (when (> (abs (aref x row)) largest)
                 (setf largest (abs (aref x row))
                       best row))))
    (cond ((and (<= largest (* 1d-13 size))
                (find-if (lambda (row)
                           (and (minusp (aref column-of row)) (find row rows :start from) (> (abs (aref x row)) largest)))
                         late)))
          ((and best usual (>= (abs (aref x usual)) (* 1/10 largest))) usual)
          (t best))))

(defun %factorise-columns (map order &key late (drop 0d0) (most most-positive-fixnum))
  "The COLUMN-FACTORS of the square MAP with its columns in ORDER, or NIL when a column has no pivot.  The rows in the list LATE become
pivots last.  Numbers up to DROP times the largest in their column of MAP are left out, so that the factors are only about those
of MAP.  The value is NIL too when L or U would need room for more than MOST numbers."
  (declare (type place-vector order) (type double-float drop))
  (let* ((size (matrix-rows map))
         (starts (hermitian-map-starts map)) (places (hermitian-map-places map)) (values (hermitian-map-values map))
         (room (min (* 4 (+ size (length places))) most)) (x (%doubles size)) (smallest most-positive-double-float) (lower 0) (upper 0)
         (lower-starts (%places (1+ size))) (lower-places (%places room)) (lower-values (%doubles room))
         (upper-starts (%places (1+ size))) (upper-places (%places room)) (upper-values (%doubles room))
         (column-of (%places size -1)) (pivots (%places size))
         ;; what REACH works with
         (marks (%places size -1)) (stack (%places size)) (path (%places size)) (heads (%places size)))
    (declare (type index size room lower upper) (type double-vector x values lower-values upper-values) (type double-float smallest)
             (type place-vector starts places lower-starts lower-places upper-starts upper-places column-of stack))
    (dotimes (k size (%column-factors size order pivots smallest
                                      lower-starts lower-places lower-values upper-starts upper-places upper-values))
      (let* ((column (aref order k)) (from (aref starts column)) (end (aref starts (1+ column))) (top size) (largest 0d0) (cut 0d0))
        (declare (type index from end top) (type double-float largest cut))
        (when (> (+ (max lower upper) size) room)
          (setf room (min (max (* 2 room) (+ (max lower upper) size)) most))
          (when (> (+ (max lower upper) size) room) (return nil))
          (setf lower-places (%larger-copy lower-places room)
                lower-values (%larger-copy lower-values room)
                upper-places (%larger-copy upper-places room)
                upper-values (%larger-copy upper-values room)))
        (setf (aref lower-starts k) lower
              (aref upper-starts k) upper)
        ;; the places where L^-1 times the column can differ from 0, each before those that depend on it
        (loop for n from from below end
              do (setf top (reach (aref places n) k lower-starts lower-places column-of marks stack top path heads)))
        (loop for n from top below size do (setf (aref x (aref stack n)) 0d0))
        (loop for n from from below end
              do (setf (aref x (aref places n)) (aref values n)
                       largest (max largest (abs (aref values n)))))
        (setf cut (* drop largest))
        (loop for n from top below size
              do (let* ((row (aref stack n)) (done (aref column-of row)) (value (aref x row)))
                   (unless (or (minusp done) (<= (abs value) cut))
                     (setf (aref upper-places upper) done
                           (aref upper-values upper) value)
                     (incf upper)
                     (add-scattered-real x (- value) lower-values lower-places (aref lower-starts done) (aref lower-starts (1+ done))))))
        (let* ((row (or (%pivot-row x stack top column-of column late largest) (return nil))) (pivot (aref x row)))
          (setf (aref column-of row) k
                (aref pivots k) row
                (aref upper-places upper) k
                (aref upper-values upper) pivot
                smallest (min smallest (abs pivot)))
          (incf upper)
          (loop for n from top below size
                do (let* ((row (aref stack n)) (value (aref x row)))
                     (when (and (minusp (aref column-of row)) (> (abs value) cut))
                       (setf (aref lower-places lower) row
                             (aref lower-values lower) (/ value pivot))
                       (incf lower)))))
        (setf (aref lower-starts (1+ k)) lower
              (aref upper-starts (1+ k)) upper)))))

(defun %solve-columns (factors numbers)
  "The vector X with A X = NUMBERS, for the map A of the COLUMN-FACTORS."
  (let* ((size (column-factors-size factors)) (order (column-factors-order factors)) (pivots (column-factors-pivots factors))
         (lower-starts (column-factors-lower-starts factors)) (upper-starts (column-factors-upper-starts factors))
         (x (copy-seq numbers)) (y (%doubles size)))
    (declare (type double-vector x y) (type index size))
    (%check-length numbers size)
    (dotimes (k size)
      (let ((value (aref x (aref pivots k))))
        (setf (aref y k) value)
        (unless (zerop value)
          (add-scattered-real x (- value) (column-factors-lower-values factors) (column-factors-lower-places factors)
                              (aref lower-starts k) (aref lower-starts (1+ k))))))
    (loop for k from (1- size) downto 0
          for last of-type index = (1- (aref upper-starts (1+ k)))
          for value of-type double-float = (/ (aref y k) (aref (column-factors-upper-values factors) last))
          do (setf (aref y k) value)
             (unless (zerop value)
               (add-scattered-real y (- value) (column-factors-upper-values factors) (column-factors-upper-places factors)
                                   (aref upper-starts k) last)))
    (dotimes (k size x) (setf (aref x (aref order k)) (aref y k)))))

;;; ------------------------------------------------------------------
;;; Directions that a map takes to 0
;;;
;;; Let every eigenvalue of the map A have a real part of at most 0, and let 0 have as many eigenvectors as its multiplicity, as holds for
;;; the generator of any evolution that stays bounded.  Then A - E has an inverse for a small E > 0.  It makes vectors longer by 1 /
;;; E when A takes them to 0, and by about 1 / |W| when A has the eigenvalue W for them.  So a few solves with a block of vectors
;;; turn it into the directions with the smallest |W|, and their lengths tell the |W|.

(defun %shifted-map (map factor shift)
  "FACTOR times the square MAP, less SHIFT on the diagonal, which has a number in every column then."
  (let* ((size (matrix-rows map)) (starts (hermitian-map-starts map)) (places (hermitian-map-places map))
         (values (hermitian-map-values map)) (room (+ size (length places)))
         (new-starts (%places (1+ size))) (new-places (%places room)) (new-values (%doubles room)) (filled 0))
    (declare (type index filled) (type double-float factor shift))
    (dotimes (j size)
      ;; the diagonal comes first, since factors don't need rows in order
      (let ((diagonal filled))
        (setf (aref new-starts j) filled
              (aref new-places diagonal) j
              (aref new-values diagonal) (- shift))
        (incf filled)
        (loop for n from (aref starts j) below (aref starts (1+ j))
              do (let ((row (aref places n)) (value (* factor (aref values n))))
                   (cond ((= row j) (incf (aref new-values diagonal) value))
                         (t (setf (aref new-places filled) row
                                  (aref new-values filled) value)
                            (incf filled)))))))
    (setf (aref new-starts size) filled)
    (%hermitian-map size size new-starts (subseq new-places 0 filled) (subseq new-values 0 filled))))

(defun %shifted-factors (map factor shift)
  "The COLUMN-FACTORS of FACTOR times the square MAP, less SHIFT on the diagonal, and SHIFT.  It is doubled until the factors exist,
since by a rounding error it could be an eigenvalue."
  (loop with order = (%column-order map)
        for more = shift then (* 2 more)
        for factors = (%factorise-columns (%shifted-map map factor more) order)
        until factors
        finally (return (values factors more))))

(defun %drawn-numbers (size seed)
  "A vector of SIZE numbers between -1 and 1 that follow from the integer SEED, by the generator of S. K. Park and K. W. Miller
(1988, Commun. ACM 31, 1192).  They only have to have nothing to do with a map."
  (let ((numbers (%doubles size)) (state seed))
    (dotimes (i size numbers)
      (setf state (mod (* 16807 state) 2147483647)
            (aref numbers i) (- (/ state 1073741823.5d0) 1)))))

(defun %inner (x y)
  "The sum of the products of the numbers of the vectors X and Y."
  (declare (type double-vector x y))
  (let ((sum 0d0))
    (declare (type double-float sum))
    (dotimes (i (length x) sum) (incf sum (* (aref x i) (aref y i))))))

(defun %length (x)
  "The root of the sum of the squares of the numbers of the vector X."
  (sqrt (the (double-float 0d0) (%inner x x))))

(defun %longest (vectors)
  "The first of the VECTORS that are the longest."
  (loop with longest = (first vectors) and length = (%length (first vectors))
        for vector in (rest vectors)
        for next = (%length vector)
        do (when (< length next)
             (setf longest vector
                   length next))
        finally (return longest)))

(defun %orthonormal (vectors)
  "The VECTORS made orthogonal to those before them and of length 1, and a list of the lengths that they had then.  The first stays
the first, and the longest that is left always comes next.  The vectors are overwritten."
  (loop with left = vectors
        while left
        for vector = (if directions (%longest left) (first left))
        for length = (%length vector)
        do (setf left (remove vector left))
           (dotimes (i (length vector))
             (setf (aref vector i) (/ (aref vector i) (max length 1d-300))))
           ;; twice, for the rounding errors of the first time
           (loop repeat 2
                 do (dolist (other left) (add-real-row other (- (%inner vector other)) vector (length vector))))
        collect vector into directions
        collect length into lengths
        finally (return (values directions lengths))))

(defun %slowest-directions (factors block)
  "The vectors of BLOCK as three solves with the COLUMN-FACTORS leave them, orthonormal, and a list of the lengths that they had in
the last."
  (let ((lengths '()))
    (loop repeat 3
          do (setf (values block lengths) (%orthonormal (loop for x in block collect (%solve-columns factors x)))))
    (values block lengths)))

(defun steady-directions (map &key (size (map-norm map)) (tolerance (* 16 (matrix-rows map) double-float-epsilon)))
  "How many linearly independent Hermitian matrices the MAP takes to about 0, when none of its eigenvalues has a positive real part
and 0 has as many eigenvectors as its multiplicity.  One counts when its rate, about the absolute value of an eigenvalue, is at most
TOLERANCE times SIZE: the size of the terms that MAP is a sum of, whose rounding it has.

The second value is one of them, a dense matrix that comes from the identity by solves with MAP alone, so it has zeros where MAP
keeps them.  When there is none, it is for the smallest rate.  The third value is the smallest rate that didn't count, or NIL, and
the fourth the largest that did, or 0."
  (let* ((count (matrix-rows map)) (d (isqrt count)) (start (%numbers-of (identity-matrix d))) (size (float size 1d0)))
    (if (zerop size)
        (values count (%matrix-of-numbers start d) nil 0d0)
        (multiple-value-bind (factors shift) (%shifted-factors map (/ size) (* 16 count double-float-epsilon))
          (loop
            with block = (list start)
            for width = (min 2 count) then (min count (* 2 width))
            do (let ((more (loop for seed from (1+ (length block)) to width collect (%drawn-numbers count seed))) (lengths '()))
                 (setf (values block lengths) (%slowest-directions factors (append block more)))
                 (let* ((rates (loop for length in lengths collect (abs (- (/ (max length 1d-300)) shift))))
                        (steady (remove-if (lambda (rate) (> rate tolerance)) rates))
                        (moving (remove-if (lambda (rate) (<= rate tolerance)) rates)))
                   (when (or moving (= width count))
                     ;; one step of refinement
                     (let* ((x (first block)) (left (%solve-columns factors (%image map x))))
                       (map-into x (lambda (x y) (- x (/ y size))) x left)
                       (return (values (length steady) (%matrix-of-numbers x d) (and moving (* size (reduce #'min moving)))
                                       (* size (reduce #'max steady :initial-value 0d0)))))))))))))

;;; ------------------------------------------------------------------
;;; Linear systems with a map that keeps the trace
;;;
;;; Such a map A has no inverse, since the numbers on the diagonal of an image add up to 0.  So one of those rows says nothing
;;; that the others don't, and it can say instead what the trace of the solution is.  The row is full then, and goes last.

(defun %with-trace-row (map size diagonal)
  "The square MAP with SIZE in each column of the list DIAGONAL as its first row, and nothing else there."
  (let* ((count (matrix-rows map)) (starts (hermitian-map-starts map)) (places (hermitian-map-places map)) (values (hermitian-map-values map))
         (room (+ (length places) (length diagonal))) (new-starts (%places (1+ count))) (new-places (%places room)) (new-values (%doubles room))
         (full (%places count)) (filled 0))
    (declare (type index filled))
    (dolist (j diagonal) (setf (aref full j) 1))
    (flet ((put (row value)
             (setf (aref new-places filled) row
                   (aref new-values filled) value)
             (incf filled)))
      (dotimes (j count)
        (when (= 1 (aref full j)) (put 0 (float size 1d0)))
        (loop for n from (aref starts j) below (aref starts (1+ j))
              do (let ((row (aref places n)))
                   (unless (zerop row) (put row (aref values n)))))
        (setf (aref new-starts (1+ j)) filled)))
    (%hermitian-map count count new-starts (subseq new-places 0 filled) (subseq new-values 0 filled))))

(defun traced-map (map size)
  "The Hermitian MAP, but with SIZE times the trace of a matrix as the first entry of its image.  When MAP keeps the trace and takes
only one matrix, whose trace isn't 0, to 0, this map has an inverse."
  (let ((d (isqrt (matrix-rows map))))
    (%with-trace-row map size (loop for i below d collect (* i (1+ d))))))

(defun %paired-map (map frequency)
  "MAP + i FREQUENCY on pairs of real numbers, which are the parts of complex ones: the square map with [MAP, -FREQUENCY; FREQUENCY,
MAP] on them.  The first row stays that of MAP."
  (let* ((count (matrix-rows map)) (starts (hermitian-map-starts map)) (places (hermitian-map-places map)) (from (hermitian-map-values map))
         (room (* 2 (+ count (length places)))) (rows (%places room)) (columns (%places room)) (values (%doubles room)) (filled 0))
    (flet ((put (row column value)
             (setf (aref rows filled) row
                   (aref columns filled) column
                   (aref values filled) value)
             (incf filled)))
      (dotimes (j count)
        (loop for n from (aref starts j) below (aref starts (1+ j))
              for i = (aref places n)
              do (put (* 2 i) (* 2 j) (aref from n))
                 (put (1+ (* 2 i)) (1+ (* 2 j)) (aref from n)))
        (unless (zerop j)
          (put (* 2 j) (1+ (* 2 j)) (- frequency))
          (put (1+ (* 2 j)) (* 2 j) frequency))))
    (%collected-map (* 2 count) filled rows columns values)))

(defun %interleaved (first second)
  "The numbers of the vectors FIRST and SECOND in turns."
  (let ((result (%doubles (* 2 (length first)))))
    (dotimes (i (length first) result)
      (setf (aref result (* 2 i)) (aref first i)
            (aref result (1+ (* 2 i))) (aref second i)))))

(defun %refined-solution (map factors right)
  "The vector X with MAP X = RIGHT by its FACTORS, with one step of refinement."
  (let* ((x (%solve-columns factors right)) (rest (map 'double-vector #'- right (%image map x))))
    (map 'double-vector #'+ x (%solve-columns factors rest))))

(defun reached-steady-matrix (left jumps)
  "A Hermitian matrix of the trace 1 that the map of HERMITIAN-MAP for LEFT and JUMPS takes to about 0, when the map keeps the trace: a
dense matrix.  It is looked for among those with zeros where the map can't lead to from the matrix with a 1 in its first place alone.  A
symmetry leaves many such zeros.  The value is NIL when it leaves fewer than half of all numbers 0, when one of them is on the diagonal,
or when there isn't exactly one such matrix."
  (multiple-value-bind (left jumps) (%map-parts left jumps)
    (let* ((d (matrix-rows left)) (queue (%places (* d d))))
      (multiple-value-bind (starts places values count) (%make-columns left jumps d queue 1 (ceiling (* d d) 2))
        (when starts
          (let* ((map (%hermitian-map count count starts places values)) (size (map-norm map))
                 (diagonal (loop for k below count when (zerop (mod (aref queue k) (1+ d))) collect k)))
            (when (and (= d (length diagonal)) (plusp size))
              (let* ((traced (%with-trace-row map size diagonal)) (factors (%factorise-columns traced (%column-order traced '(0)) :late '(0)))
                     (right (%doubles count)))
                (setf (aref right 0) size)
                (when (and factors (> (column-factors-smallest factors) (* 32 count double-float-epsilon size)))
                  (let ((solution (%refined-solution traced factors right)) (numbers (%doubles (* d d))))
                    (declare (type double-vector solution numbers))
                    (dotimes (k count (%matrix-of-numbers numbers d))
                      (setf (aref numbers (aref queue k)) (aref solution k)))))))))))))

(defun approximate-inverse (map &key (drop 1d-3) (most most-positive-fixnum))
  "A function that takes a Hermitian matrix to about the one that MAP makes it from, or NIL when there are no such factors.  In them
numbers up to DROP times the largest in their column of MAP are left out (Saad 1994), but for a few steps of an iteration they are
often good enough.  Neither factor gets room for more than MOST numbers.  The first row of MAP may be full."
  (let ((factors (%factorise-columns map (%column-order map '(0)) :late '(0) :drop (float drop 1d0) :most most)))
    (and factors
         (lambda (matrix)
           (%matrix-of-numbers (%solve-columns factors (%numbers-of matrix)) (matrix-rows matrix))))))

(defun resolvent (map &key (size (map-norm map)))
  "A function that solves A(X) + i W X = R, for A the Hermitian MAP of SIZE that keeps the trace, so that A(X) has the trace 0.  Its
arguments are the real number W and the square matrix R of the trace 0.  Its value is the X of the trace 0, a dense matrix of any
kind, or NIL when there is no single one: when MAP takes a matrix of the trace 0 to about -i W times itself."
  (let* ((d (isqrt (matrix-rows map))) (traced (traced-map map size)) (order (%column-order (%paired-map traced 1d0) '(0 1)))
         (tolerance (* 32 (matrix-rows map) double-float-epsilon size)))
    (lambda (frequency right)
      (let* ((paired (%paired-map traced (float frequency 1d0))) (factors (%factorise-columns paired order :late '(0 1))))
        (when (and factors (> (column-factors-smallest factors) tolerance))
          (multiple-value-bind (first second) (%numbers-of right)
            (setf (aref first 0) 0d0
                  (aref second 0) 0d0)
            (let ((x (%refined-solution paired factors (%interleaved first second))))
              (flet ((every-other (from)
                       (let ((part (%doubles (* d d))))
                         (dotimes (i (* d d) (%matrix-of-numbers part d))
                           (setf (aref part i) (aref x (+ from (* 2 i))))))))
                (combination '(1 #C(0 1)) (list (every-other 0) (every-other 1)))))))))))
