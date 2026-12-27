;;;; cl-oqs.asd

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(asdf:defsystem "cl-oqs"
  :description "Open quantum systems in continuous time: master equations, quantum trajectories, steady states and exact noise channels."
  :version "0.4.0"
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :license "MIT"
  :homepage "https://github.com/thephoeron/cl-oqs"
  :source-control (:git "https://github.com/thephoeron/cl-oqs.git")
  :bug-tracker "https://github.com/thephoeron/cl-oqs/issues"
  :depends-on ((:version "cl-isaac" "2.0.0"))
  :components ((:module "src"
                :serial t
                :components ((:file "package")
                             (:file "conditions")
                             (:file "matrices")
                             (:file "factors")
                             (:file "krylov")
                             (:file "random")
                             (:file "integrators")
                             (:file "optimisers")
                             (:file "arguments")
                             (:file "spaces")
                             (:file "generators")
                             (:file "evolution")
                             (:file "trajectories")
                             (:file "large-steps")
                             (:file "correlations")
                             (:file "sources")
                             (:file "states")
                             (:file "channels")
                             (:file "control"))))
  :in-order-to ((asdf:test-op (asdf:test-op "cl-oqs/tests"))))

(asdf:defsystem "cl-oqs/benchmark"
  :description "The problems on which CL-OQS is timed and compared with other libraries."
  :version "0.4.0"
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :license "MIT"
  :depends-on ("cl-oqs")
  :pathname "benchmarks/"
  :serial t
  :components ((:file "problems") (:file "run")))

;;; cl-falsify is in the Quicklisp dist of 2026-12-26 and later.
(asdf:defsystem "cl-oqs/tests"
  :description "The cl-falsify test suite of CL-OQS."
  :version "0.4.0"
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :license "MIT"
  :depends-on ("cl-oqs" "cl-oqs/benchmark" "cl-falsify")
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
               (:file "krylov")
               (:file "integrators")
               (:file "optimisers")
               (:file "evolution")
               (:file "trajectories")
               (:file "large-steps")
               (:file "correlations")
               (:file "sources")
               (:file "states")
               (:file "channels")
               (:file "control")
               (:file "comparison")
               (:file "stable"))
  :perform (asdf:test-op (op c)
             (uiop:symbol-call '#:cl-falsify '#:test-system "CL-OQS/TESTS:ALL")))

;;; Exact channels and steady states in two other libraries.  open-blackfire isn't in Quicklisp: clone
;;; https://github.com/thephoeron/open-blackfire into ~/quicklisp/local-projects/ first.
(asdf:defsystem "cl-oqs/blackfire-tests"
  :description "Tests of what CL-OQS hands to OPEN-BLACKFIRE and HYPERLATTICES."
  :version "0.4.0"
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :license "MIT"
  :depends-on ("cl-oqs/tests" "hyperlattices" "open-blackfire")
  :pathname "tests/"
  :components ((:file "blackfire"))
  :perform (asdf:test-op (op c)
             (uiop:symbol-call '#:cl-falsify '#:test-system "CL-OQS/BLACKFIRE-TESTS:ALL")))

;;; Photon sources in another library.  cl-photonic isn't in Quicklisp: clone
;;; https://github.com/thephoeron/cl-photonic into ~/quicklisp/local-projects/ first.
(asdf:defsystem "cl-oqs/photonic-tests"
  :description "Tests of what CL-OQS hands to CL-PHOTONIC."
  :version "0.4.0"
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :license "MIT"
  :depends-on ("cl-oqs/tests" "cl-photonic")
  :pathname "tests/"
  :components ((:file "photonic"))
  :perform (asdf:test-op (op c)
             (uiop:symbol-call '#:cl-falsify '#:test-system "CL-OQS/PHOTONIC-TESTS:ALL")))
