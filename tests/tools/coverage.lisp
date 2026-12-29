;;;; tests/tools/coverage.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Branch coverage of cl-oqs under its cl-falsify suite, on SBCL with sb-cover.  From the root of
;;;; the repository:
;;;;   sbcl --non-interactive --no-userinit --load tests/tools/coverage.lisp
;;;; writes an HTML report to ./coverage/, prints the branches that were reached in each file and the
;;;; lines of those that weren't, and exits 1 if the suite fails.

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(require :sb-cover)
(push (uiop:getcwd) asdf:*central-registry*)
(ql:quickload '("cl-falsify" "cl-isaac") :silent t)

(defpackage #:cl-oqs/coverage
  (:documentation "The tool that measures which branches the tests take.")
  (:use #:cl))
(in-package #:cl-oqs/coverage)

(defun page-lines (page)
  "The lines of the file PAGE."
  (with-open-file (in page :element-type 'character :external-format :latin-1)
    (loop for line = (read-line in nil) while line collect line)))

(defun missed-lines (lines)
  "The numbers of the source lines in LINES, a page of the report, with a branch of which only one way was
taken, or none."
  (loop with number = 0 and missed = '()
        for line in lines
        when (search "class='line-number'" line)
          do (incf number)
             (when (some (lambda (state) (search (format nil "class='state-~D'" state) line)) '(6 9 10)) (push number missed))
        finally (return (nreverse missed))))

(defun print-summary ()
  "Print, for each file of the report, how many of its branches were taken both ways, and the lines of the
others."
  (dolist (page (directory (merge-pathnames "coverage/*.html" (uiop:getcwd))))
    (let* ((lines (page-lines page))
           (title (find "Coverage report" lines :test #'search))
           (branches (find "<td>branch</td>" lines :test #'search)))
      (when (and title branches)
        (let ((numbers (loop with text = (substitute #\Space #\< (substitute #\Space #\> branches))
                             for word in (uiop:split-string text)
                             for number = (parse-integer word :junk-allowed t)
                             when (and number (every #'digit-char-p word)) collect number)))
          (format t "~&~A: ~D of ~D branches~@[, not both ways on the lines ~{~D~^, ~}~]~%"
                  (subseq title (1+ (position #\/ title :from-end t :end (search " <br" title))) (search " <br" title))
                  (first numbers) (second numbers) (missed-lines lines)))))))


(declaim (optimize sb-cover:store-coverage-data))
(asdf:load-system "cl-oqs" :force '("cl-oqs"))
(declaim (optimize (sb-cover:store-coverage-data 0)))
(asdf:load-system "cl-oqs/tests" :force '("cl-oqs/tests"))
(let ((report (funcall (find-symbol "RUN" "CL-FALSIFY") (find-symbol "ALL" "CL-OQS/TESTS"))))
  (sb-cover:report (merge-pathnames "coverage/" (uiop:getcwd)))
  (print-summary)
  (uiop:quit (if (funcall (find-symbol "REPORT-PASSED-P" "CL-FALSIFY") report) 0 1)))
