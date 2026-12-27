;;;; cl-oqs.asd

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(asdf:defsystem "cl-oqs"
  :description "Open quantum systems in continuous time: master equations, quantum trajectories, steady states and exact noise channels."
  :version "0.0.1"
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :license "MIT"
  :homepage "https://github.com/thephoeron/cl-oqs"
  :source-control (:git "https://github.com/thephoeron/cl-oqs.git")
  :bug-tracker "https://github.com/thephoeron/cl-oqs/issues"
  :depends-on ("cl-isaac")
  :components ((:module "src"
                :serial t
                :components ((:file "package")
                             (:file "conditions")
                             (:file "matrices")
                             (:file "factors")
                             (:file "random")
                             (:file "integrators")
                             (:file "arguments")
                             (:file "spaces")
                             (:file "generators")
                             (:file "evolution")
                             (:file "trajectories"))))
  :in-order-to ((asdf:test-op (asdf:test-op "cl-oqs/tests"))))

;;; cl-falsify is in the Quicklisp dist of 2026-12-26 and later.
(asdf:defsystem "cl-oqs/tests"
  :description "The cl-falsify test suite of CL-OQS."
  :version "0.0.1"
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :license "MIT"
  :depends-on ("cl-oqs" "cl-falsify")
  :pathname "tests/"
  :serial t
  :components ((:file "package")
               (:file "reference")
               (:file "suite")
               (:file "conditions")
               (:file "contract")
               (:file "storage")
               (:file "spaces")
               (:file "generators")
               (:file "integrators")
               (:file "evolution")
               (:file "trajectories"))
  :perform (asdf:test-op (op c)
             (uiop:symbol-call '#:cl-falsify '#:test-system "CL-OQS/TESTS:ALL")))
