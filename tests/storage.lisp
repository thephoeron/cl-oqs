;;;; tests/storage.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

;;; Tests of the storage itself, which only this library's own matrix package has, and
;;; that nothing outside the package touches it.

(deftest sparse-rows
    (:suite storage :claim "A sparse matrix keeps the nonzero entries of each row in rising order of their columns")
  (let ((s (cl-oqs/matrices:sparse-of (cl-oqs/matrices:matrix-of #2A((0 5 0 #C(0 1)) (0 0 0 0) (7 0 0 0))))))
    (expect-equal '(0 2 2 3) (coerce (cl-oqs/matrices::sparse-matrix-starts s) 'list))
    (expect-equal '(1 3 0) (coerce (cl-oqs/matrices::sparse-matrix-places s) 'list))
    (expect-equal '(5 #C(0 1) 7) (coerce (cl-oqs/matrices::exact-sparse-entries s) 'list))
    (expect (eq s (cl-oqs/matrices:sparse-of s)))
    (let ((f (cl-oqs/matrices:floating s)))
      (expect-equal '(5d0 0d0 7d0) (coerce (cl-oqs/matrices::float-sparse-re f) 'list))
      (expect-equal '(0d0 1d0 0d0) (coerce (cl-oqs/matrices::float-sparse-im f) 'list))
      (expect (eq f (cl-oqs/matrices:floating f))))))

(deftest matrices-print-short
    (:suite storage :claim "A matrix prints as its kind and its size, whatever is in it")
  (let ((text (let ((*package* (find-package '#:cl-oqs/matrices)))
                (prin1-to-string (cl-oqs/matrices:zero-matrix 2 30)))))
    (expect (search "FLOAT-MATRIX 2 x 30" text :test #'char-equal))))

(deftest kinds-are-not-mixed
    (:suite storage :claim "Copying or adding rationals into a matrix of floats without a conversion is a fault, and is caught as one")
  (expect-signals simple-error (cl-oqs/matrices:copy-into (cl-oqs/matrices:zero-matrix 1 1)
                                                          (cl-oqs/matrices:zero-matrix 1 1 t)))
  (expect-signals error (cl-oqs/matrices:add-scaled (cl-oqs/matrices:zero-matrix 1 1) 1
                                                    (cl-oqs/matrices:zero-matrix 1 1 t))))

(defun source-files (folder)
  "The Lisp files in FOLDER of this repository."
  (directory (merge-pathnames "*.lisp" (asdf:system-relative-pathname "cl-oqs" folder))))

(defun file-text (file)
  "The text of FILE, with one character for the end of a line, whichever way it was written."
  (with-open-file (in file :element-type 'character :external-format uiop:*utf-8-external-format*)
    (with-output-to-string (out nil :element-type 'character)
      (loop for line = (read-line in nil)
            while line
            do (write-line (string-right-trim '(#\Return) line) out)))))

(defparameter *matrix-files* '("matrices" "factors" "sparse" "slices" "runs" "congruences" "real-maps" "stabilised")
  "The files of the matrix package.")

(deftest storage-stays-inside
    (:suite storage :claim "No other file of the library names the storage of a matrix or an internal symbol of the matrix package")
  (let ((files (remove-if (lambda (file) (member (pathname-name file) *matrix-files* :test #'string-equal))
                          (source-files "src/")))
        (names (loop for prefix in '("float-matrix-" "exact-matrix-" "sparse-matrix-" "float-sparse-" "exact-sparse-")
                     append (loop for part in '("re" "im" "entries" "starts" "places")
                                  collect (concatenate '(simple-array character (*)) prefix part)))))
    (expect (> (length files) 3))
    (dolist (file files)
      (let ((text (string-downcase (file-text file))))
        (dolist (name (cons "matrices::" names))
          (expect-equal nil (search name text) :description (format nil "~A in ~A" name (pathname-name file))))))))
