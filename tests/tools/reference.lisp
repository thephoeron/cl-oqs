;;;; tests/tools/reference.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Makes docs/reference.md and docs/matrices.md from the docstrings, so that they have every exported
;;;; symbol and never say anything else than the code.  From the root of the repository:
;;;;   sbcl --non-interactive --no-userinit --load tests/tools/reference.lisp
;;;; writes the pages.  With CHECK=1 in the environment it writes nothing, and exits 1 when a page isn't
;;;; what it would write, or when the table of the stable surface in README.md doesn't name exactly the
;;;; symbols that tests/stable.lisp pins.  It exits 1 for an exported symbol without documentation too.

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(require :sb-introspect)
(push (uiop:getcwd) asdf:*central-registry*)
(ql:quickload "cl-oqs/tests" :silent t)

(defpackage #:cl-oqs/reference
  (:documentation "The tool that makes the reference from the docstrings.")
  (:use #:cl))
(in-package #:cl-oqs/reference)

(defun file-lines (name)
  "The lines of the file NAME, without the CR of a CR LF."
  (with-open-file (in (merge-pathnames name (uiop:getcwd)) :element-type 'character :external-format :utf-8)
    (loop for line = (read-line in nil) while line collect (string-right-trim '(#\Return) line))))

(defun groups (package)
  "The exports of the package named PACKAGE in the groups that the comments in src/package.lisp make: a list of lists of a
title and symbols."
  (loop with inside = nil and groups = '()
        for line in (file-lines "src/package.lisp")
        for text = (string-trim " " line)
        do (when (uiop:string-prefix-p "(defpackage #:cl-oqs" text)
             (setf inside (string-equal text (format nil "(defpackage #:~A" package))))
           (when inside
             (let ((comment (search ";; " text)) (name (search "#:" text)))
               (cond ((and comment (or (zerop comment) (uiop:string-prefix-p "(:export" text)))
                      (push (list (subseq text (+ 3 comment))) groups))
                     ((and name groups (zerop name))
                      (let ((symbol (find-symbol (string-upcase (string-right-trim ")" (subseq text 2))) package)))
                        (push symbol (cdr (last (first groups)))))))))
        finally (return (reverse groups))))

(defun kinds (symbol)
  "What SYMBOL names: a list of conses of a word and a documentation type."
  (append (when (and (find-class symbol nil) (subtypep symbol 'condition)) '(("condition" . type)))
          (when (and (find-class symbol nil) (not (subtypep symbol 'condition))) '(("class" . type)))
          (when (boundp symbol) '(("variable" . variable)))
          (when (fboundp symbol)
            (list (cons (cond ((macro-function symbol) "macro")
                              ((typep (fdefinition symbol) 'generic-function) "generic function")
                              (t "function"))
                        'function)))))

(defun read-class (symbol)
  "The name of the class whose slot SYMBOL reads, a symbol, or OBJECT when SYMBOL isn't a reader."
  (let ((readers (remove-if-not (lambda (method) (typep method 'sb-mop:standard-reader-method))
                                (ignore-errors (sb-mop:generic-function-methods (fdefinition symbol))))))
    (if readers
        (class-name (first (sb-mop:method-specializers (first readers))))
        (intern "OBJECT" (symbol-package symbol)))))

(defun shown-lambda-list (symbol)
  "The lambda list of the function SYMBOL as the page shows it.  SBCL has names of its own for the argument of a reader, in whose place
the class is shown."
  (let ((*print-case* :downcase) (*package* (symbol-package symbol)) (*print-pretty* nil))
    (format nil "~{~S~^ ~}" (mapcar (lambda (item) (if (and (consp item) (null (cdr item))) (first item) item))
                                    (mapcar (lambda (item) (if (and (consp item) (cddr item)) (subseq item 0 2) item))
                                            (substitute-if (read-class symbol) (lambda (item) (member item '(sb-kernel:instance sb-pcl::object)))
                                                           (sb-introspect:function-lambda-list symbol)))))))

(defun reader-documentation (symbol)
  "The documentation of the slot that SYMBOL reads, when it is the reader of a class or a condition."
  (let ((words nil))
    (dolist (method (ignore-errors (sb-mop:generic-function-methods (fdefinition symbol))) words)
      (when (typep method 'sb-mop:standard-reader-method)
        (setf words (documentation (sb-mop:accessor-method-slot-definition method) t))))))

(defun condition-reader-documentation (symbol)
  "The documentation of the slot of a condition that SYMBOL reads."
  (do-external-symbols (name '#:cl-oqs)
    (when (and (find-class name nil) (subtypep name 'condition))
      (dolist (slot (sb-kernel::condition-classoid-slots (sb-kernel:find-classoid name)))
        (when (member symbol (sb-kernel::condition-slot-readers slot))
          (return-from condition-reader-documentation (sb-kernel::condition-slot-documentation slot)))))))

(defvar *problems* 0 "How many things were wrong.")

(defun complain (control &rest arguments)
  "Print a problem and count it."
  (incf *problems*)
  (format t "~&~?~%" control arguments))

(defun write-page (out package introduction)
  "Write the page for PACKAGE on OUT, after INTRODUCTION."
  (format out "~A~%" introduction)
  (loop for (title . symbols) in (groups package)
        do (format out "~%## ~A~A~%" (char-upcase (char title 0)) (subseq title 1 (position #\, title)))
           (dolist (symbol symbols)
             (unless (kinds symbol) (complain "~A names nothing." symbol))
             (loop for (word . type) in (kinds symbol)
                   for words = (or (documentation symbol type)
                                   (and (eq type 'function) (typep (fdefinition symbol) 'generic-function)
                                        (reader-documentation symbol))
                                   (and (eq type 'function) (condition-reader-documentation symbol)))
                   do (unless words (complain "The ~A ~A has no documentation." word symbol))
                      (when (and (eq type 'function) (search "::" (shown-lambda-list symbol)))
                        (complain "The arguments of ~A have a name from another package." symbol))
                      (format out "~%### ~A `~(~A~)`~%~%```text~%~@[~A~%~%~]~A~%```~%"
                              (string-capitalize word :end 1) symbol
                              (when (eq type 'function)
                                (string-right-trim " " (format nil "~(~A~) ~A" symbol (shown-lambda-list symbol))))
                              words)))))

(defun stable-names ()
  "The names in the first column of README.md's table of the stable surface."
  (loop with inside = nil
        for line in (file-lines "README.md")
        when (uiop:string-prefix-p "## " line)
          do (setf inside (search "stable surface" line :test #'char-equal))
        when (and inside (uiop:string-prefix-p "| `" line))
          collect (subseq line 3 (position #\` line :start 3))))

(defparameter *pages*
  '(("CL-OQS" "docs/reference.md" "# Reference

Every symbol that the package `cl-oqs` exports, with its documentation in the code. This page is made
by [reference.lisp](https://github.com/thephoeron/cl-oqs/blob/main/tests/tools/reference.lisp) and not written by hand. In the texts, words in
capitals are arguments or symbols, `V*` is the adjoint of V, and `(x)` the tensor product. The
[other pages](index.md) explain how the parts work together, with examples.")
    ("CL-OQS/MATRICES" "docs/matrices.md" "# The matrix package

`cl-oqs/matrices` is internal. Its interface can change in any release, and no function of `cl-oqs` takes or
returns one of its matrices.

It has all of the library's linear algebra, so that a better one can replace it one day
([ROADMAP.md](https://github.com/thephoeron/cl-oqs/blob/main/ROADMAP.md#linear-algebra-now-and-later)). Four rules make that possible:

1. No file outside `src/matrices.lisp`, `src/factors.lisp` and `src/sparse.lisp` touches the storage of a matrix.
   [storage.lisp](https://github.com/thephoeron/cl-oqs/blob/main/tests/storage.lisp) checks the sources for it.
2. The operations below work on whole matrices, and what each does is all that callers may rely on.
3. The contract has [tests of its own](https://github.com/thephoeron/cl-oqs/blob/main/tests/contract.lisp), against plain code by the definitions on ordinary
   arrays, as have the [maps between Hermitian matrices](https://github.com/thephoeron/cl-oqs/blob/main/tests/sparse.lisp). A replacement has to pass them.
4. Every operation works in floats, and all but the exponential, the eigenvectors, the steps of a solver and the maps between
   Hermitian matrices work in rationals too, without rounding.

A matrix is dense or sparse, and has double-floats or rationals. A mixture of floats and rationals gives floats. This
page is made from the docstrings by [reference.lisp](https://github.com/thephoeron/cl-oqs/blob/main/tests/tools/reference.lisp)."))
  "The pages: a package, a file and the text that comes first.")

(defun page-text (package introduction)
  "The page for PACKAGE after INTRODUCTION, a string."
  (with-output-to-string (out nil :element-type 'character) (write-page out package introduction)))

(let ((exported (loop for symbol being the external-symbols of '#:cl-oqs collect symbol)))
  (loop for (package file introduction) in *pages*
        for page = (page-text package introduction)
        for grouped = (loop for group in (groups package) append (rest group))
        for difference = (set-exclusive-or grouped (loop for symbol being the external-symbols of package collect symbol))
        do (when difference (complain "In src/package.lisp the groups and the exports of ~A differ by ~{~A~^, ~}." package difference))
           (if (uiop:getenvp "CHECK")
               (unless (equal (file-lines file) (uiop:split-string (string-right-trim '(#\Newline) page) :separator '(#\Newline)))
                 (complain "~A isn't what the docstrings say.  Run this file without CHECK." file))
               (with-open-file (out (merge-pathnames file (uiop:getcwd)) :direction :output :element-type 'character :if-exists :supersede
                                                                         :external-format :utf-8)
                 (write-string page out))))
  (let ((difference (set-exclusive-or (stable-names) (mapcar #'string-downcase cl-oqs/tests::*stable-symbols*)
                                      :test #'string=)))
    (when difference
      (complain "Named in the table of README.md or pinned by the tests, but not both: ~{~A~^, ~}." difference)))
  (format t "~&~D exported symbols, ~:[~D problem~:P~;no problems~]~%" (length exported) (zerop *problems*) *problems*)
  (uiop:quit (if (zerop *problems*) 0 1)))
