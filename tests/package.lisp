;;;; tests/package.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-user)

(defpackage #:cl-oqs/tests
  (:use #:cl #:cl-oqs #:cl-falsify)
  ;; cl-falsify has a class of this name, which no test needs
  (:shadowing-import-from #:cl-oqs #:generator)
  (:export #:all))
(setf (documentation (find-package '#:cl-oqs/tests) t)
      "The cl-falsify test suite of CL-OQS.")
