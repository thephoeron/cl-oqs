;;;; parallel-tests/package.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-user)

(defpackage #:cl-oqs/parallel-tests
  (:use #:cl #:cl-oqs #:cl-oqs/parallel #:cl-falsify)
  (:shadowing-import-from #:cl-oqs #:generator)
  (:import-from #:cl-oqs/tests
                #:long-loops
                #:driven-atom
                #:*lower*
                #:shuffled-runner)
  (:export #:all))
(setf (documentation (find-package '#:cl-oqs/parallel-tests) t) "The cl-falsify test suite of cl-oqs/parallel.")
