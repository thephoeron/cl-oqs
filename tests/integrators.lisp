;;;; tests/integrators.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

;;; The order conditions of a Runge-Kutta method, one for each rooted tree.  A tree is the list
;;; of the trees that hang from its root, so () is a single node.  A method has order P when the
;;; sum of b_i times the elementary weight of the tree at stage i is 1 over its density, for
;;; every tree with up to P nodes (Butcher; Hairer, Norsett and Wanner I, section II.2).

(defun trees (nodes)
  "Every rooted tree with NODES nodes, each once."
  (labels ((forests (total largest)
             ;; lists of trees with TOTAL nodes in all, in falling order of (nodes, position)
             (if (zerop total)
                 '(())
                 (loop for size from (min total (car largest)) downto 1
                       append (loop for tree in (trees size)
                                    for position from 0
                                    when (or (< size (car largest)) (<= position (cdr largest)))
                                      append (mapcar (lambda (rest) (cons tree rest))
                                                     (forests (- total size) (cons size position))))))))
    (forests (1- nodes) (cons nodes most-positive-fixnum))))

(defun tree-size (tree)
  "The number of nodes of TREE."
  (1+ (reduce #'+ tree :key #'tree-size)))

(defun tree-density (tree)
  "The density of TREE: its size times the densities of the trees that hang from its root."
  (* (tree-size tree) (reduce #'* tree :key #'tree-density)))

(defun stage-weight (tree stage rows)
  "The elementary weight of TREE at STAGE for the method with ROWS."
  (reduce #'* tree
          :key (lambda (branch)
                 (loop for weight in (nth stage rows)
                       for earlier from 0
                       sum (* weight (stage-weight branch earlier rows))))))

(defun conditions-hold-p (weights order &optional (part 1))
  "True when the result with WEIGHTS at PART of a step satisfies every condition up to ORDER."
  (loop for nodes from 1 to order
        always (loop for tree in (trees nodes)
                     always (= (loop for weight in weights
                                     for stage from 0
                                     sum (* weight (stage-weight tree stage cl-oqs/integrators::*rows*)))
                               (/ (expt part nodes) (tree-density tree))))))

(deftest the-trees-are-right
    (:suite integrators :claim "There are 1, 1, 2, 4, 9, 20 and 48 rooted trees with 1 to 7 nodes")
  (expect-equal '(1 1 2 4 9 20 48) (loop for nodes from 1 to 7 collect (length (trees nodes)))))

(deftest order-conditions-in-rationals
    (:suite integrators :claim "The coefficients satisfy, exactly, every condition of order 5 for the result, of order 4 for the one that estimates the error, and of order 4 for the dense output anywhere in the step, and none of a higher order")
  (let ((result (append (seventh cl-oqs/integrators::*rows*) '(0)))
        (lower cl-oqs/integrators::*lower-order-weights*))
    (expect (conditions-hold-p result 5))
    (expect (not (conditions-hold-p result 6)))
    (expect (conditions-hold-p lower 4))
    (expect (not (conditions-hold-p lower 5)))
    (dolist (part '(0 1/7 1/3 1/2 4/5 1))
      (expect (conditions-hold-p (cl-oqs/integrators::dense-weights-at part) 4 part)))
    (expect-equal result (cl-oqs/integrators::dense-weights-at 1))
    (loop for node in cl-oqs/integrators::*nodes*
          for row in cl-oqs/integrators::*rows*
          do (expect-equal node (reduce #'+ row)))))

(defun numbers (&rest values)
  "A dense float matrix with one row of VALUES."
  (cl-oqs/matrices:matrix-of (table 1 (length values) (lambda (i j) (declare (ignore i)) (nth j values)))
                             :kind :float))

(defun solved (derivative start times &rest options)
  "The states at TIMES of the equation y' = DERIVATIVE(t, y), a function of a time and a list of
numbers that gives such a list, from START at the first of TIMES: a list of lists.  The second value
is the list of the numbers of steps taken and rejected."
  (flet ((entries (matrix) (coerce (loop with a = (cl-oqs/matrices:array-of matrix)
                                         for j below (columns a) collect (aref a 0 j))
                                   'list)))
    (let* ((states '())
           (counts (multiple-value-list
                    (apply #'cl-oqs/integrators:integrate
                           (lambda (clock target state)
                             (cl-oqs/matrices:add-scaled
                              target 1 (apply #'numbers (funcall derivative (aref clock 0) (entries state)))))
                           (apply #'numbers start) times
                           (lambda (number state) (push (cons number (entries state)) states))
                           options))))
      (values (nreverse states) counts))))

(deftest closed-forms-of-equations
    (:suite integrators :claim "Growth, a rotation and an equation that depends on time reach their closed forms within a small multiple of the tolerance, at the steps' ends and between")
  (let ((times (loop for k to 20 collect (/ k 4d0))))
    (loop for (number y z w) in (solved (lambda (time y) (list (* #C(0 2) (first y)) (- (second y)) (* time (third y))))
                                        '(1 1 1) times :relative 1d-10 :absolute 1d-12)
          for time in times
          for expected from 0
          do (expect-equal expected number)
             (expect (close-p (exp (* #C(0 2) time)) y 1d-8))
             (expect (close-p (exp (- time)) z 1d-8))
             (expect (close-p (exp (/ (* time time) 2)) w (* 1d-8 (exp (/ (* time time) 2))))))))

(deftest tighter-tolerances-cost-more-and-give-more
    (:suite integrators :claim "Ten times the accuracy costs about 10^(1/5) times the steps, as for a method of order 5, and the error follows the tolerance")
  (flet ((facts (tolerance)
           (multiple-value-bind (states counts)
               (solved (lambda (time y) (declare (ignore time)) (list (* #C(0 1) (first y)))) '(1) '(0d0 30d0)
                       :relative tolerance :absolute tolerance)
             (cons (abs (- (second (second states)) (exp #C(0 30d0)))) (first counts)))))
    (destructuring-bind ((coarse-error . coarse) (fine-error . fine)) (list (facts 1d-6) (facts 1d-11))
      (expect (< 8 (/ fine coarse) 13) "10^5 to the fifth root is 10")
      (expect (< fine-error (* 1d-4 coarse-error)))
      (expect (< coarse-error 1d-4)))))

(deftest times-are-reported-once
    (:suite integrators :claim "Every time asked for is reported once and in order: the first, repeated ones and the last too, however few steps there are")
  (expect-equal '((0 1) (1 1) (2 1) (3 1) (4 1))
                (mapcar (lambda (state) (list (first state) (round (realpart (second state)))))
                        (solved (constantly '(0)) '(1) '(0d0 0d0 1d0 1d0 2d0))))
  (expect-equal 1 (length (solved (constantly '(0)) '(1) '(3d0)))))

(deftest jumps-in-the-derivative
    (:suite integrators :claim "With breakpoints a derivative that jumps is integrated to rounding, taken from the right side at each, and asked for nowhere else; without, it takes many more steps")
  (let ((asked '()))
    (flet ((slope (time y)
             (declare (ignore y))
             (push time asked)
             (list (cond ((< time 1) 1) ((< time 2) -5) (t 100)))))
      (multiple-value-bind (states counts)
          (solved #'slope '(0) '(0d0 1d0 1.5d0 2d0 3d0) :breakpoints '(-1d0 0d0 1d0 2d0 3d0 7d0))
        (loop for (nil value) in states
              for expected in '(0 1 -3/2 -4 96)
              do (expect (close-p expected value 1d-9)))
        (expect (notany (lambda (time) (member time '(0d0 1d0 2d0 3d0))) asked))
        (expect (< (* 3 (first counts)) (first (nth-value 1 (solved #'slope '(0) '(0d0 3d0))))))))))

(deftest limits-on-steps
    (:suite integrators :claim "Too many steps and a step that no longer changes the time are both refused, with the time that was reached")
  (let ((c (handler-case (solved (lambda (time y) (declare (ignore time)) (list (* #C(0 1) (first y)))) '(1) '(0d0 1d3) :step-limit 20)
             (step-limit-reached (c) c))))
    (expect-equal 20 (step-limit-reached-steps c))
    (expect (< 0 (step-limit-reached-time c) 1d3)))
  ;; y' = y^2 from 1 has a pole at the time 1
  (expect-signals step-limit-reached
                  (solved (lambda (time y) (declare (ignore time)) (list (* (first y) (first y)))) '(1) '(0d0 2d0) :step-limit 5000)))

#+sbcl
(deftest steps-leave-no-garbage
    (:suite integrators :claim "On SBCL what a step leaves for the garbage collector doesn't grow with the size of the state")
  (flet ((bytes-per-step (size)
           (let* ((g (make-lindblad-generator (number-operator (make-levels size)) (list (cons 1/10 (number-operator (make-levels size))))))
                  (state (table size size (constantly (/ 1d0 size))))
                  (steps 0) (before 0))
             (flet ((bytes (end)
                      (setf before (sb-ext:get-bytes-consed))
                      (setf steps (cl-oqs/integrators:integrate
                                   (cl-oqs::%derivative (cl-oqs::%hermitian-action g) :constant)
                                   (cl-oqs/matrices:matrix-of state) (list 0d0 end) (constantly nil) :relative 1d-6 :absolute 1d-8))
                      (list (- (sb-ext:get-bytes-consed) before) steps)))
               ;; a longer run less a shorter one is all steps
               (destructuring-bind ((few short) (many long)) (list (bytes 1d0) (bytes 20d0))
                 (/ (- many few) (- long short)))))))
    ;; the first calls also make what the Lisp needs for its generic functions
    (bytes-per-step 3)
    (let ((small (bytes-per-step 4)) (large (bytes-per-step 24)))
      (observe :bytes (list small large))
      (expect (< large 6000))
      (expect (< (abs (- large small)) 2000)))))
