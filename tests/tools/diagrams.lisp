;;;; tests/tools/diagrams.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Draws the Hasse diagrams of the classes that the guides in docs/ show.  Its lines come from the classes themselves, and only the
;;;; places of the names are written here.  From the root of the repository, on SBCL:
;;;;   sbcl --non-interactive --no-userinit --load tests/tools/diagrams.lisp
;;;; writes the images in docs/assets/images/hasse/, and in each guide the image and its description between
;;;;   <!-- diagrams.lisp: NAME -->  and  <!-- end of NAME -->
;;;; With CHECK=1 in the environment it writes nothing, and exits 1 when a guide or an image isn't what it would write.  It also exits
;;;; 1 when a class that is a kind of another one is in no diagram.
;;;;
;;;; The diagrams have no background of their own.  Their colors are those of benchmarks/charts.lisp, for light and dark pages.

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(push (uiop:getcwd) asdf:*central-registry*)
(ql:quickload "cl-oqs" :silent t)

(defpackage #:cl-oqs/diagrams
  (:documentation "The tool that draws the diagrams of the classes.")
  (:use #:cl))
(in-package #:cl-oqs/diagrams)

(defparameter *diagrams*
  '(("spaces" "docs/states-and-operators.md" 146
     (cl-oqs:hilbert-space 250 16) (cl-oqs:levels 125 72) (cl-oqs:spin 250 72) (cl-oqs:product-space 385 72)
     (cl-oqs:oscillator 125 128))
    ("generators" "docs/generators.md" 90
     (cl-oqs:evolution-generator 250 16) (cl-oqs:lindblad-generator 145 72) (cl-oqs:bloch-redfield-generator 355 72))
    ("conditions" "docs/conditions.md" 310
     (error 100 16) (cl-oqs:oqs-condition 290 16) (warning 445 16)
     (cl-oqs:oqs-error 186 72) (cl-oqs:oqs-warning 445 72) (cl-oqs:no-fused-multiply-add 405 128) (cl-oqs:no-threads 445 168)
     (cl-oqs:argument-error 186 112 :left) (cl-oqs:dimension-mismatch 186 112 :right)
     (cl-oqs:not-hermitian 186 142 :left) (cl-oqs:negative-rate 186 142 :right)
     (cl-oqs:not-traceless 186 172 :left) (cl-oqs:not-positive 186 172 :right)
     (cl-oqs:unsupported-generator 186 202 :left) (cl-oqs:step-limit-reached 186 202 :right)
     (cl-oqs:several-steady-states 186 232 :left) (cl-oqs:no-steady-state 186 232 :right)
     (cl-oqs:leaked-weight 186 262 :left) (cl-oqs:no-such-source 186 262 :right)
     (cl-oqs:not-converged 186 292 :left))
    ("control" "docs/control.md" 134
     (cl-oqs:control-goal 110 16) (cl-oqs:pulse 340 16)
     (cl-oqs:state-goal 110 56 :right) (cl-oqs:gate-goal 110 86 :right) (cl-oqs:channel-goal 110 116 :right)
     (cl-oqs:sliced-pulse 340 56 :right) (cl-oqs:function-pulse 340 86 :right)))
  "Each diagram: its name, its guide, its height, and the classes in it, each with the middle of its box.  A class with :LEFT or :RIGHT
stands on that side of a line that goes down from the class above, at the place across that is given.")

(defparameter *images* "assets/images/hasse/"
  "The folder of the images, seen from docs/.")

(defparameter *width* 500
  "The width of a diagram in pixels, which is that of the text on the site.")

(defparameter *ink* "#797979"
  "The gray of text, of lines and of the boxes of Common Lisp's own classes.")

(defparameter *blue* "#0578e7"
  "The color of the boxes of the classes of CL-OQS.")

(defvar *problems* 0 "How many things were wrong.")

(defun complain (control &rest arguments)
  "Print a problem and count it."
  (incf *problems*)
  (format t "~&~?~%" control arguments))

;;; ------------------------------------------------------------------
;;; The order of the classes

(defun below-p (class other)
  "True when the class named CLASS is a kind of the one named OTHER, and not the same."
  (and (not (eq class other)) (subtypep class other)))

(defun parents (class classes)
  "Those of CLASSES that CLASS is a kind of with none of CLASSES between them."
  (let ((above (remove-if-not (lambda (other) (below-p class other)) classes)))
    (remove-if (lambda (other) (some (lambda (between) (below-p between other)) above)) above)))

(defun edges (nodes)
  "The lines of the diagram of NODES: conses of a class and one that it is a kind of."
  (let ((classes (mapcar #'first nodes)))
    (loop for class in classes
          append (loop for parent in (parents class classes) collect (cons class parent)))))

(defun check-classes ()
  "Complain about each exported class that is a kind of another one and is in no diagram."
  (let ((exported (loop for symbol being the external-symbols of '#:cl-oqs when (find-class symbol nil) collect symbol))
        (drawn (loop for diagram in *diagrams* append (mapcar #'car (edges (nthcdr 3 diagram))))))
    (dolist (class exported)
      (when (and (parents class exported) (not (member class drawn)))
        (complain "~A is a kind of another class and is in no diagram." class)))))

;;; ------------------------------------------------------------------
;;; Drawing

(defun name-of (class)
  "The name of CLASS as the guides write it."
  (string-downcase (symbol-name class)))

(defun box (node)
  "The left end and the width of the box of NODE."
  (destructuring-bind (class x y &optional side) node
    (declare (ignore y))
    (let ((width (+ 16 (ceiling (* 73/10 (length (name-of class)))))))
      (values (ecase side
                ((nil) (- x (floor width 2)))
                (:left (- x 14 width))
                (:right (+ x 14)))
              width))))

(defun draw-edge (out node parent)
  "Draw the line from NODE up to PARENT on OUT."
  (destructuring-bind ((x y &optional side) (parent-x parent-y)) (list (rest node) (rest parent))
    (unless (and (< parent-y y) (or (null side) (= x parent-x)))
      (complain "~A isn't placed under ~A." (first node) (first parent)))
    (format out "<polyline points=\"~{~D,~D~^ ~}\" fill=\"none\" stroke=\"~A\" stroke-width=\"1.5\"/>~%"
            (if side
                (list (if (eq side :left) (- x 14) (+ x 14)) y x y x (+ parent-y 13))
                (list x (- y 13) parent-x (+ parent-y 13)))
            *ink*)))

(defun draw-node (out node)
  "Draw the box of NODE with its name on OUT."
  (multiple-value-bind (left width) (box node)
    (unless (<= 1 left (+ left width) (1- *width*)) (complain "~A is too wide for its place." (first node)))
    (let ((y (third node)))
      (format out "<rect x=\"~D\" y=\"~D\" width=\"~D\" height=\"26\" rx=\"4\" fill=\"none\" stroke=\"~A\" stroke-width=\"1.5\"/>~%"
              left (- y 13) width
              (if (eq (symbol-package (first node)) (find-package '#:common-lisp)) *ink* *blue*))
      (format out "<text x=\"~D\" y=\"~D\" text-anchor=\"middle\" fill=\"~A\">~A</text>~%"
              (+ left (floor width 2)) (+ y 4) *ink* (name-of (first node))))))

(defun words (names)
  "NAMES with commas, and with \"and\" before the last."
  (format nil "~{~#[~;~A~;~A and ~A~:;~@{~A~#[~; and ~:;, ~]~}~]~}" names))

(defun description (nodes)
  "The order of the classes of NODES in a sentence."
  (let ((edges (edges nodes)))
    (format nil "Hasse diagram of classes, the more general ones higher: ~{~A~^; ~}"
            (loop for (class) in nodes
                  for children = (loop for (child . parent) in edges when (eq parent class) collect (name-of child))
                  when children
                    collect (format nil "~A ~:[is a kind~;are kinds~] of ~A" (words children) (rest children) (name-of class))))))

(defun diagram (nodes height)
  "The SVG of the diagram of NODES, a string.  Its description has a line for each line drawn, which the tests read."
  (let ((edges (edges nodes)))
    (with-output-to-string (out nil :element-type 'character)
      (format out "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"~D\" height=\"~D\" viewBox=\"0 0 ~2:*~D ~D\" role=\"img\" font-family=\"ui-monospace, Menlo, Consolas, Noto Sans Mono, monospace\" font-size=\"12\">~%"
              *width* height)
      (format out "<title>Hasse diagram of classes, the more general ones higher</title>~%<desc>~%~:{~A is a kind of ~A~%~}</desc>~%"
              (loop for (class . parent) in edges collect (list (name-of class) (name-of parent))))
      (loop for (class . parent) in edges do (draw-edge out (assoc class nodes) (assoc parent nodes)))
      (dolist (node nodes) (draw-node out node))
      (format out "</svg>~%"))))

;;; ------------------------------------------------------------------
;;; The files

(defun text-lines (text)
  "The lines of the string TEXT, without the CR of a CR LF."
  (with-input-from-string (in text)
    (loop for line = (read-line in nil) while line collect (string-right-trim '(#\Return) line))))

(defun file-lines (name)
  "The lines of the file NAME, seen from the root of the repository, or NIL when there is none."
  (let ((file (merge-pathnames name (uiop:getcwd))))
    (when (probe-file file)
      (text-lines (uiop:read-file-string file :external-format :utf-8)))))

(defun put-file (name lines)
  "Write LINES to the file NAME, or complain when CHECK is in the environment and they aren't what it has."
  (cond ((not (uiop:getenvp "CHECK"))
         (with-open-file (out (ensure-directories-exist (merge-pathnames name (uiop:getcwd)))
                              :direction :output :if-exists :supersede :element-type 'character :external-format :utf-8)
           (format out "~{~A~%~}" lines)))
        ((not (equal lines (file-lines name)))
         (complain "~A isn't what the classes say.  Run this file without CHECK." name))))

(defun put-diagram (name page height nodes)
  "Write the image NAME of NODES, and its place in the guide PAGE."
  (let* ((image (text-lines (diagram nodes height)))
         (lines (file-lines page))
         (start (position (format nil "<!-- diagrams.lisp: ~A -->" name) lines :test #'string=))
         (end (position (format nil "<!-- end of ~A -->" name) lines :test #'string=)))
    (cond ((not (and start end (< start end))) (complain "~A has no place for ~A." page name))
          ((zerop *problems*)
           (put-file (format nil "docs/~A~A.svg" *images* name) image)
           (put-file page (append (subseq lines 0 (1+ start))
                                  (list "" (format nil "![~A](~A~A.svg)" (description nodes) *images* name) "")
                                  (nthcdr end lines)))))))

(check-classes)
(loop for (name page height . nodes) in *diagrams* do (put-diagram name page height nodes))
(format t "~&~D diagrams, ~:[~D problem~:P~;no problems~]~%" (length *diagrams*) (zerop *problems*) *problems*)
(uiop:quit (if (zerop *problems*) 0 1))
