;;;; src/vector-code.lisp

;;;; Copyright (c) 2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; What writes the vector code of src/vectors.lisp: one function for each loop of src/loops.lisp, which returns a LAMBDA expression for any
;;;; set of instructions that SBCL has for x86-64 processors.
;;;;
;;;; Only SBCL loads this file, and only when its contributed library sb-simd is there, which reaches the vector instructions from Lisp
;;;; (ROADMAP.md, D16).  The library works without it, only more slowly.
;;;;
;;;; A vector holds 8 or 4 double-floats.  The loops compute several neighbouring entries of the result at once, each of them as the plain
;;;; loop does, so the bits are the same.  What is left at the end of a row goes through the next shorter vectors, and then number by
;;;; number.  Sums stay in registers over a whole row of the sparse matrix or a block of the dense one, which is most of the gain.
;;;;
;;;; At its end every loop clears the upper parts of the registers, since the older instructions in the rest of a program would be slow
;;;; otherwise.  AREF of a double-float is such an instruction, so a loop takes single numbers from memory as it takes vectors.

(in-package #:cl-oqs/matrices)

;; an older SBCL has no sb-simd, and then no loop is written
(handler-case (require "SB-SIMD")
  (error ()))

;;; ------------------------------------------------------------------
;;; A vocabulary for writing the loops

(defun %instruction (width name)
  "The symbol for the operation NAME on vectors of WIDTH double-floats, or NIL when this sb-simd has none."
  (let ((type (ecase width (8 "F64.8") (4 "F64.4") (1 "F64")))
        (package (cond ((= width 8) "SB-SIMD-AVX512F")
                       ((member name '("-FMADD" "-FNMADD") :test #'string=) "SB-SIMD-FMA")
                       (t "SB-SIMD-AVX"))))
    (and (find-package package) (find-symbol (concatenate 'string type name) package))))

(defun %at (width pointer place)
  "The form for WIDTH numbers from PLACE on in the memory at POINTER, which SETF takes too."
  `(,(%instruction width "-SAP-REF") ,pointer ,place))

(defun %all (width number)
  "The form for a vector of WIDTH times the same NUMBER."
  (if (= width 1) number `(,(%instruction width "") ,number)))

(defun %declared (width variables)
  "The declaration that each of VARIABLES is a vector of WIDTH.  Without it SBCL may not see that, and call functions."
  `(declare (type ,(%instruction width "") ,@variables)))

(defun %each (width name &rest arguments)
  "The form for the operation NAME on vectors, from the left when it has more than two ARGUMENTS."
  (reduce (lambda (a b) `(,(%instruction width name) ,a ,b)) arguments))

(defun %plus-product (width fused sum a b)
  "The form for SUM + A B."
  (if fused `(,(%instruction width "-FMADD") ,a ,b ,sum) (%each width "+" sum (%each width "*" a b))))

(defun %minus-product (width fused sum a b)
  "The form for SUM - A B."
  (if fused `(,(%instruction width "-FNMADD") ,a ,b ,sum) (%each width "-" sum (%each width "*" a b))))

(defun %plus-complex-product (width fused re im x y u v)
  "The places and forms, for SETF, that add (X + i Y) (U + i V) to the variables RE and IM: each rounded as in ADD-ROW, or fused."
  (if fused
      `(,re ,(%minus-product width t (%plus-product width t re x u) y v)
        ,im ,(%plus-product width t (%plus-product width t im x v) y u))
      `(,re ,(%each width "+" re (%each width "-" (%each width "*" x u) (%each width "*" y v)))
        ,im ,(%each width "+" im (%each width "+" (%each width "*" x v) (%each width "*" y u))))))

(defun %names (prefix count)
  "COUNT symbols that begin with PREFIX."
  (loop for i below count collect (intern (format nil "~A~D" prefix i))))

(defun %clear-uppers ()
  "A list of the form that clears the upper parts of the registers."
  (when (find-package "SB-SIMD-AVX") `((,(find-symbol "VZEROUPPER" "SB-SIMD-AVX")))))

(defun %in-memory (vectors body)
  "BODY with each of VECTORS, a list of variables, held in place and under the name of a pointer to its first number.  At the end it
clears the upper parts of the registers."
  `(sb-sys:with-pinned-objects ,vectors
     (let ,(loop for vector in vectors collect `(,(%pointer vector) (sb-sys:vector-sap ,vector)))
       ,@body
       ,@(%clear-uppers)
       nil)))

(defun %pointer (vector)
  "The name of the pointer to the first number of VECTOR."
  (intern (format nil "~A-AT" vector)))

(defparameter *unsafe* '((optimize (speed 3) (safety 0) (debug 0)) (sb-ext:muffle-conditions sb-ext:compiler-note))
  "The declarations of every loop: it checks nothing, as the plain ones don't, and SBCL needn't say what it can't make faster.")

(defun %by-widths (variable end widths body)
  "Loops that go with VARIABLE, which is set already, up to END: one for each of WIDTHS, a list of (WIDTH COUNT), by steps of COUNT
vectors.  The function BODY gives the forms for a width and a count.  The upper parts of the registers are cleared before single numbers,
which SBCL may move with older instructions."
  (loop for (width count) in widths
        for step = (* width count)
        when (= step 1)
          collect `(when (< ,variable ,end) ,@(%clear-uppers))
        collect `(loop while (<= (the index (+ ,variable ,step)) ,end)
                       do (progn ,@(funcall body width count)
                                 (setf ,variable (the index (+ ,variable ,step)))))))

(defun %widths (width first)
  "The steps along a row for vectors of WIDTH, where FIRST vectors, a power of 2, go together as long as there are enough, and
then 2."
  (append (when (> first 2) `((,width ,first))) (when (> first 1) `((,width 2))) `((,width 1)) (when (= width 8) '((4 1))) '((1 1))))

;;; ------------------------------------------------------------------
;;; The loops

(defun %products-in-registers (width count fused rows a-place more)
  "The forms that add to COUNT vectors of each of ROWS rows, from COLUMN on, the products of a row of B with its number of A.  A-PLACE
gives the form for the place of the number of a row in A, and MORE the form around those for one row of B, which starts at FROM."
  (let ((re (loop for row below rows collect (%names (format nil "RE~D-" row) count)))
        (im (loop for row below rows collect (%names (format nil "IM~D-" row) count)))
        (u (%names "U" count)) (v (%names "V" count)))
    (flet ((place (row vector) `(the index (+ column ,(* vector width) (the index (+ base (the index (* ,row columns))))))))
      `((let ,(loop for row below rows
                    append (loop for vector below count
                                 collect `(,(nth vector (nth row re)) ,(%at width 'tr-at (place row vector)))
                                 collect `(,(nth vector (nth row im)) ,(%at width 'ti-at (place row vector)))))
          ,(%declared width (append (reduce #'append re) (reduce #'append im)))
          ,(funcall more
                    `(let ,(loop for vector below count
                                 collect `(,(nth vector u) ,(%at width 'br-at `(the index (+ from ,(* vector width)))))
                                 collect `(,(nth vector v) ,(%at width 'bi-at `(the index (+ from ,(* vector width))))))
                       ,(%declared width (append u v))
                       ,@(loop for row below rows
                               collect `(let ((x ,(%all width (%at 1 'ar-at (funcall a-place row))))
                                              (y ,(%all width (%at 1 'ai-at (funcall a-place row)))))
                                          ,(%declared width '(x y))
                                          (setf ,@(loop for vector below count
                                                        append (%plus-complex-product width fused
                                                                                      (nth vector (nth row re)) (nth vector (nth row im))
                                                                                      'x 'y (nth vector u) (nth vector v))))))))
          (setf ,@(loop for row below rows
                        append (loop for vector below count
                                     append `(,(%at width 'tr-at (place row vector)) ,(nth vector (nth row re))
                                              ,(%at width 'ti-at (place row vector)) ,(nth vector (nth row im)))))))))))

(defun %sparse-rows (width fused)
  "ADD-SPARSE-ROWS for vectors of WIDTH."
  `(lambda (tr ti starts places ar ai br bi columns low high)
     (declare (type double-vector tr ti ar ai br bi) (type index-vector starts places) (type index columns low high) ,@*unsafe*)
     ,(%in-memory '(tr ti ar ai br bi)
        `((loop for i of-type index from low below high
                do (let ((base (the index (* i columns))) (first (aref starts i)) (last (aref starts (1+ i))) (column 0))
                     (declare (type index base first last column))
                     (when (< first last)
                       ,@(%by-widths 'column 'columns (%widths width 2)
                           (lambda (width count)
                             (%products-in-registers
                              width count fused 1 (constantly 'n)
                              (lambda (form)
                                `(loop for n of-type index from first below last
                                       do (let ((from (the index (+ column (the index (* (the index (aref places n)) columns))))))
                                            ,form)))))))))))))

(defun %dense-rows (width fused)
  "ADD-DENSE-ROWS for vectors of WIDTH: four rows at a time, and then one by one."
  `(lambda (tr ti ar ai br bi inner columns low high)
     (declare (type double-vector tr ti ar ai br bi) (type index inner columns low high) ,@*unsafe*)
     ,(%in-memory '(tr ti ar ai br bi)
        `((loop for first of-type index from 0 below inner by +inner-block+
                do (let ((count (min +inner-block+ (- inner first))) (i low))
                     (declare (type index count i))
                     ,@(loop for rows in '(4 1)
                             collect `(loop while (<= (the index (+ i ,rows)) high)
                                            do (let ((base (the index (* i columns))) (column 0))
                                                 (declare (type index base column))
                                                 ,@(%by-widths 'column 'columns (%widths width (* (if (= width 8) 2 1) (if (= rows 1) 2 1)))
                                                     (lambda (width count)
                                                       (%products-in-registers
                                                        width count fused rows
                                                        (lambda (row) `(the index (+ n (the index (* ,row inner)))))
                                                        (lambda (form)
                                                          `(let ((n (the index (+ first (the index (* i inner)))))
                                                                 (from (the index (+ column (the index (* first columns))))))
                                                             (declare (type index n from))
                                                             (loop repeat count
                                                                   do (progn ,form
                                                                             (setf n (the index (1+ n))
                                                                                   from (the index (+ from columns)))))))))))
                                               (setf i (the index (+ i ,rows)))))))))))

(defun %real-products (width count fused rows)
  "The forms that add to COUNT vectors of each of ROWS rows of real numbers, from COLUMN on, the products of the LENGTH rows of B from FIRST on with
their numbers of A."
  (let ((sums (loop for row below rows collect (%names (format nil "SUM~D-" row) count))) (us (%names "U" count)))
    (flet ((place (row vector) `(the index (+ column ,(* vector width) (the index (+ base (the index (* ,row columns))))))))
      `((let ,(loop for row below rows
                    append (loop for vector below count collect `(,(nth vector (nth row sums)) ,(%at width 'target-at (place row vector)))))
          ,(%declared width (reduce #'append sums))
          (let ((n (the index (+ first (the index (* i across))))) (from (the index (+ column (the index (* first columns))))))
            (declare (type index n from))
            (loop repeat length
                  do (let ,(loop for vector below count collect `(,(nth vector us) ,(%at width 'b-at `(the index (+ from ,(* vector width))))))
                       ,(%declared width us)
                       ,@(loop for row below rows
                               collect `(let ((x ,(%all width (%at 1 'a-at `(the index (+ n (the index (* ,row across))))))))
                                          ,(%declared width '(x))
                                          (setf ,@(loop for vector below count
                                                        for sum = (nth vector (nth row sums))
                                                        append `(,sum ,(%plus-product width fused sum 'x (nth vector us)))))))
                       (setf n (the index (1+ n)) from (the index (+ from columns))))))
          (setf ,@(loop for row below rows
                        append (loop for vector below count
                                     append `(,(%at width 'target-at (place row vector)) ,(nth vector (nth row sums)))))))))))

(defun %real-rows (width fused)
  "ADD-REAL-ROWS for vectors of WIDTH: four rows at a time, and then one by one."
  `(lambda (target a b across inner columns low high)
     (declare (type double-vector target a b) (type index across inner columns low high) ,@*unsafe*)
     ,(%in-memory '(target a b)
        `((loop for first of-type index from 0 below inner by +inner-block+
                do (let ((length (min +inner-block+ (- inner first))) (i low))
                     (declare (type index length i))
                     ,@(loop for rows in '(4 1)
                             collect `(loop while (<= (the index (+ i ,rows)) high)
                                            do (let ((base (the index (* i columns))) (column 0))
                                                 (declare (type index base column))
                                                 ,@(%by-widths 'column 'columns (%widths width (if (= width 8) 4 2))
                                                     (lambda (width count) (%real-products width count fused rows)))
                                                 (setf i (the index (+ i ,rows))))))))))))

(defun %slices (width fused)
  "APPLY-SLICES for vectors of WIDTH, four of them at a time."
  (let ((sums (%names "SUM" 4)))
    `(lambda (target source starts offsets numbers pad a b other c)
       (declare (type double-vector target source numbers other) (type place-vector starts offsets) (type index pad)
                (type double-float a b c) ,@*unsafe*)
       ,(%in-memory '(target source numbers other)
          `((let ((a ,(%all width 'a)) (b ,(%all width 'b)) (c ,(%all width 'c)))
              (dotimes (s (1- (length starts)))
                (let ((base (the index (+ pad (the index (* +slice+ (the index s)))))) (first (aref starts s)) (last (aref starts (1+ s))))
                  (declare (type index base first last))
                  ,@(loop for row from 0 below +slice+ by (* 4 width)
                          collect `(let ((place (the index (+ base ,row))) (from (the index (+ ,row (the index (* first +slice+)))))
                                         ,@(loop for sum in sums collect `(,sum ,(%all width 0d0))))
                                     (declare (type index place from))
                                     ,(%declared width sums)
                                     (loop for p of-type index from first below last
                                           do (let ((column (the index (+ place (aref offsets p)))))
                                                (setf ,@(loop for sum in sums
                                                              for more from 0 by width
                                                              append `(,sum ,(%plus-product width fused sum
                                                                                            (%at width 'numbers-at `(the index (+ from ,more)))
                                                                                            (%at width 'source-at `(the index (+ column ,more)))))))
                                                (setf from (the index (+ from +slice+)))))
                                     (setf ,@(loop for sum in sums
                                                   for more from 0 by width
                                                   for here = `(the index (+ place ,more))
                                                   append `(,(%at width 'target-at here)
                                                            ,(%each width "+" (%each width "*" 'a sum)
                                                                    (%each width "*" 'b (%at width 'source-at here))
                                                                    (%each width "*" 'c (%at width 'other-at here)))))))))))))))) 

(defun %sum (width fused)
  "SUM-ROWS for vectors of WIDTH."
  `(lambda (target base weights rows count low high)
     (declare (type double-vector target base weights) (type simple-vector rows) (type index count low high) ,@*unsafe*)
     ,(%in-memory '(target base weights)
        `((loop for from of-type index from low below high by 256
                do (let ((end (min high (the index (+ from 256)))) (i from))
                     (declare (type index end i))
                     (unless (eq target base)
                       ,@(%by-widths 'i 'end (%widths width 1)
                           (lambda (width count) (declare (ignore count)) `((setf ,(%at width 'target-at 'i) ,(%at width 'base-at 'i))))))
                     (dotimes (k count)
                       (let ((weight ,(%at 1 'weights-at 'k)) (row (svref rows k)) (i from))
                         (declare (type double-vector row) (type index i))
                         (sb-sys:with-pinned-objects (row)
                           (let ((row-at (sb-sys:vector-sap row)))
                             ,@(%by-widths 'i 'end (%widths width 1)
                                 (lambda (width count)
                                   (declare (ignore count))
                                   `((setf ,(%at width 'target-at 'i)
                                           ,(%plus-product width fused (%at width 'target-at 'i)
                                                           (%all width 'weight) (%at width 'row-at 'i))))))))))))))))

(defun %turn (width fused)
  "TURN-NUMBERS for vectors of WIDTH."
  `(lambda (target source cosines sines from count back)
     (declare (type double-vector target source cosines sines) (type index from count) ,@*unsafe*)
     ,(%in-memory '(target source cosines sines)
        `((flet ((turn (back)
                   (let ((i 0))
                     (declare (type index i))
                     ,@(%by-widths 'i 'count (%widths width 1)
                         (lambda (width count)
                           (declare (ignore count))
                           (let ((re (%each width "*" 'x 'c)) (im (%each width "*" 'y 'c)))
                             `((let* ((p (the index (+ from i))) (q (the index (+ p count)))
                                      (x ,(%at width 'source-at 'p)) (y ,(%at width 'source-at 'q))
                                      (c ,(%at width 'cosines-at 'i)) (s ,(%at width 'sines-at 'i)))
                                 ,(%declared width '(x y c s))
                                 (if back
                                     (setf ,(%at width 'target-at 'p) ,(%plus-product width fused re 'y 's)
                                           ,(%at width 'target-at 'q) ,(%minus-product width fused im 'x 's))
                                     (setf ,(%at width 'target-at 'p) ,(%minus-product width fused re 'y 's)
                                           ,(%at width 'target-at 'q) ,(%plus-product width fused im 'x 's)))))))))))
            (declare (inline turn))
            ;; two loops, each without the question
            (if back (turn t) (turn nil)))))))

(defun %products (width fused)
  "ADD-PRODUCTS for vectors of WIDTH."
  (let ((lanes (%names "LANE" (/ +lanes+ width))))
    `(lambda (sums x y count)
       (declare (type double-vector sums x y) (type index count) ,@*unsafe*)
       ,(%in-memory '(sums x y)
          `((let (,@(loop for lane in lanes for from from 0 by width collect `(,lane ,(%at width 'sums-at from))) (i 0))
              (declare (type index i))
              ,(%declared width lanes)
              (loop while (<= (the index (+ i +lanes+)) count)
                    do (progn (setf ,@(loop for lane in lanes for from from 0 by width
                                            append `(,lane ,(%plus-product width fused lane (%at width 'x-at `(the index (+ i ,from)))
                                                                           (%at width 'y-at `(the index (+ i ,from)))))))
                              (setf i (the index (+ i +lanes+)))))
              (setf ,@(loop for lane in lanes for from from 0 by width append `(,(%at width 'sums-at from) ,lane)))
              ,@(%clear-uppers)
              (loop while (< i count)
                    do (let ((lane (logand i (1- +lanes+))))
                         (setf ,(%at 1 'sums-at 'lane) ,(%plus-product 1 fused (%at 1 'sums-at 'lane) (%at 1 'x-at 'i) (%at 1 'y-at 'i))
                               i (the index (1+ i)))))))))))

(defun %errors (width)
  "SUM-ERRORS for vectors of WIDTH.  The eight sums are in one vector or in two."
  (flet ((square (width re im)
           (%each width "+" (%each width "*" re re) (%each width "*" im im))))
    `(lambda (sums er ei ar ai br bi from distance count absolute relative)
       (declare (type double-vector sums er ei ar ai br bi) (type index from distance count) (type double-float absolute relative)
                ,@*unsafe*)
       ,(%in-memory '(sums er ei ar ai br bi)
          `((let ((i 0))
              (declare (type index i))
              ,@(%by-widths 'i 'count `((8 1) (1 1))
                  (lambda (step unused)
                    (declare (ignore unused))
                    (let ((width (min step width)))
                      (loop for more from 0 below step by width
                            for lane = (if (= step 1) '(logand i 7) more)
                            collect `(let* ((p (the index (+ from i ,more))) (q (the index (+ p distance)))
                                            (er ,(%at width 'er-at 'p)) (ei ,(%at width 'ei-at 'q))
                                            (ar ,(%at width 'ar-at 'p)) (ai ,(%at width 'ai-at 'q))
                                            (br ,(%at width 'br-at 'p)) (bi ,(%at width 'bi-at 'q))
                                            (square ,(%each width "-MAX" (square width 'ar 'ai) (square width 'br 'bi)))
                                            (scale ,(%each width "+" (%all width 'absolute)
                                                           (%each width "*" (%all width 'relative) `(,(%instruction width "-SQRT") square)))))
                                       (setf ,(%at width 'sums-at lane)
                                             ,(%each width "+" (%at width 'sums-at lane)
                                                     (%each width "/" (square width 'er 'ei) (%each width "*" 'scale 'scale)))))))))))))))

