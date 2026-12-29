;;;; tests/tools/deliberate-breaks.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Shows that the tests can fail.  Each break in breaks.sexp changes one definition of the library, and
;;;; at least one test of the suites named there has to be falsified.  In the end every test of the library
;;;; has to have been falsified by some break.  From the root of the repository:
;;;;   sbcl --non-interactive --no-userinit --load tests/tools/deliberate-breaks.lisp
;;;; prints a line for each break, and exits 1 if one goes unnoticed or a test is never falsified.  The
;;;; breaks are shared out over JOBS processes, 4 unless the environment says otherwise.  With ONLY=text
;;;; it makes only the breaks with that text in their description or the name of their file.

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(push (uiop:getcwd) asdf:*central-registry*)
(ql:quickload "cl-oqs/tests" :silent t)

(defpackage #:cl-oqs/breaks
  (:documentation "The tool that breaks the library on purpose, to see that the tests notice.")
  (:use #:cl))
(in-package #:cl-oqs/breaks)

(defstruct break-in
  "A break: its DESCRIPTION, the FILE that it changes, the text OLD that it replaces by NEW there, and the
names of the SUITES that should notice.  OLD can also be a list of two texts, of forms that make the break
and of forms that undo it, which are read in the package CL-OQS."
  description file old new suites)

(defun breaks ()
  "The breaks of breaks.sexp."
  (with-open-file (in (merge-pathnames "tests/tools/breaks.sexp" (uiop:getcwd)) :element-type 'character :external-format :utf-8)
    (let ((*package* (find-package '#:cl-oqs/tests)))
      (loop for (description file old new . suites) = (read in nil)
            while description
            when (some (lambda (text) (search (or (uiop:getenv "ONLY") "") text)) (list description file))
              collect (make-break-in :description description :file file :old old :new new :suites suites)))))

(defun occurrences (part text)
  "How often PART is in TEXT."
  (loop for at = (search part text) then (search part text :start2 (1+ at))
        while at count t))

(defun definition-around (file old)
  "The text of the definition in FILE that has the text OLD, which is there once, and the package of FILE."
  (let ((text (remove #\Return (uiop:read-file-string (merge-pathnames file (uiop:getcwd)) :external-format :utf-8))))
    (unless (= 1 (occurrences old text)) (error "~S is ~D times in ~A." old (occurrences old text) file))
    (let* ((at (search old text))
           (start (or (search (format nil "~%(") text :end2 (1+ at) :from-end t) 0))
           (end (or (search (format nil "~%~%(") text :start2 at) (length text)))
           (package (let ((from (+ (search "(in-package #:" text) (length "(in-package #:"))))
                      (find-package (string-upcase (subseq text from (position #\) text :start from)))))))
      (values (subseq text start end) package))))

(defun evaluate (text package)
  "Evaluate every form in TEXT, read in PACKAGE."
  (let ((*package* package))
    (handler-bind ((warning #'muffle-warning))
      (with-input-from-string (in text)
        (loop for form = (read in nil in) until (eq form in) do (eval form))))))

(defun redefine (text package file)
  "Evaluate TEXT, a definition of FILE.  The functions of src/rows.lisp are inline, so what calls them is made again too."
  (evaluate text package)
  (when (string= file "src/rows.lisp")
    (handler-bind ((warning #'muffle-warning))
      (dolist (caller '("src/matrices.lisp" "src/factors.lisp" "src/sparse.lisp"))
        (load (merge-pathnames caller (uiop:getcwd)))))))

(defun fails-p (test)
  "True when the test called TEST fails or doesn't end within 20 seconds.  It runs on a thread of its own, since cl-falsify would
take a timeout for one failed trial and go on with the next."
  (let* ((thread (sb-thread:make-thread (lambda () (cl-falsify:report-results (cl-falsify:run test :print nil)))))
         (results (sb-thread:join-thread thread :timeout 20 :default :hangs)))
    (cond ((eq results :hangs)
           (when (sb-thread:thread-alive-p thread) (sb-thread:terminate-thread thread))
           t)
          (t (member (cl-falsify:result-status (first results)) '(:failed :errored))))))

(defun falsified-in (suites)
  "The names of the tests in SUITES that fail."
  (loop for suite in suites
        append (loop for test in (cl-falsify:list-tests suite)
                     for name = (cl-falsify:test-name test)
                     when (fails-p name) collect name)))

(defun falsified-by (break)
  "The names of the tests in the suites of BREAK that fail while it is in place."
  (if (consp (break-in-old break))
      (destructuring-bind (forms undoing) (break-in-old break)
        (let ((package (find-package '#:cl-oqs)))
          (unwind-protect (progn (evaluate forms package) (falsified-in (break-in-suites break)))
            (evaluate undoing package))))
      (multiple-value-bind (text package) (definition-around (break-in-file break) (break-in-old break))
        (let ((at (search (break-in-old break) text)))
          (unwind-protect
               (progn
                 (redefine (concatenate '(simple-array character (*)) (subseq text 0 at) (break-in-new break)
                                        (subseq text (+ at (length (break-in-old break)))))
                           package (break-in-file break))
                 (falsified-in (break-in-suites break)))
            (redefine text package (break-in-file break)))))))

(defun every-test ()
  "The names of the tests of the library."
  (mapcar #'cl-falsify:result-name (cl-falsify:report-results (cl-falsify:run 'cl-oqs/tests:all :print nil))))

(defun work (part parts)
  "Make every break whose number is PART modulo PARTS, and print what noticed it for the main process."
  (loop for break in (breaks)
        for number from 0
        when (= part (mod number parts))
          do (let ((*print-pretty* nil))
               (format t "~&BREAK ~S ~S~%" number
                       (handler-case (mapcar #'symbol-name (falsified-by break))
                         (error (condition) (list :error (substitute #\Space #\Newline (princ-to-string condition)))))))
             (finish-output)))

(defun main (parts)
  "Share the breaks out over PARTS processes, and report."
  (let* ((breaks (breaks))
         (processes (loop for part below parts
                          collect (uiop:launch-program
                                   (list (first sb-ext:*posix-argv*) "--noinform" "--non-interactive" "--no-userinit"
                                         "--eval" (format nil "(defvar cl-user::*part* '(~D ~D))" part parts)
                                         "--load" "tests/tools/deliberate-breaks.lisp")
                                   :output :stream)))
         (noticed (make-array (length breaks) :initial-element nil))
         (bad 0))
    (dolist (process processes)
      (loop for line = (read-line (uiop:process-info-output process) nil)
            while line
            when (uiop:string-prefix-p "BREAK " line)
              do (with-input-from-string (in line :start 6)
                   (setf (aref noticed (read in)) (read in))))
      (uiop:wait-process process))
    (loop for break in breaks
          for names across noticed
          for wrong = (or (null names) (eq :error (first names)))
          do (when wrong (incf bad))
             (format t "~&~:[falsified~;UNNOTICED~]: ~A (~{~(~A~)~^, ~})~%" wrong (break-in-description break) names))
    (unless (uiop:getenvp "ONLY")
      (let ((never (set-difference (mapcar #'symbol-name (every-test)) (reduce #'append noticed) :test #'equal)))
        (format t "~&~:[Tests that no break falsified: ~{~(~A~)~^, ~}~;Every test was falsified by some break~].~%"
                (null never) never)
        (incf bad (length never))))
    (format t "~&~D breaks, ~D problem~:P.~%" (length breaks) bad)
    (uiop:quit (if (zerop bad) 0 1))))

(if (boundp 'cl-user::*part*)
    (apply #'work (symbol-value 'cl-user::*part*))
    (main (parse-integer (or (uiop:getenvp "JOBS") "4"))))
