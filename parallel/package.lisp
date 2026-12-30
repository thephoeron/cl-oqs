;;;; parallel/package.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-user)

(defpackage #:cl-oqs/parallel
  (:use #:cl #:cl-oqs/conditions)
  (:import-from #:cl-oqs/tasks
                #:*runner*
                #:runner-workers
                #:run-tasks)
  (:export #:with-workers
           #:call-with-workers
           #:worker-count))
(setf (documentation (find-package '#:cl-oqs/parallel) t)
      "Threads for CL-OQS: inside WITH-WORKERS the library's long loops run on several threads, with the same results to the last bit.")
