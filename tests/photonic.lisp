;;;; tests/photonic.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The figures of a pulsed emitter, used in CL-PHOTONIC as they are.

(defpackage #:cl-oqs/photonic-tests
  (:use #:cl #:cl-falsify)
  (:import-from #:cl-oqs/tests #:close-p)
  (:export #:all))
(setf (documentation (find-package '#:cl-oqs/photonic-tests) t)
      "Tests of what CL-OQS hands to CL-PHOTONIC.")

(in-package #:cl-oqs/photonic-tests)

(defsuite all :documentation "Photon sources of CL-PHOTONIC from emitters.")

(defun half-rabi (time)
  "Half of the Rabi frequency of a pulse of half a turn, with the standard deviation 1/5."
  (/ (* pi (exp (* -1/2 (expt (* 5 (- time 1)) 2)))) (* 2/5 (sqrt (* 2 pi)))))

(deftest one-visibility-in-two-libraries
    (:suite all :trials 5 :claim "A source of CL-PHOTONIC made from the figures of an emitter has its mean number, and the visibility computed from the emitter, whatever its extra photons are like")
  (with-factors ((dephasing (floats 0.1d0 0.5d0)) (collected (floats 0.2d0 0.9d0)))
    (let ((lower (cl-oqs:lowering-operator (cl-oqs:qubit))))
      (multiple-value-bind (photons g2 overlap)
          (cl-oqs:photon-pulse-figures (cl-oqs:make-lindblad-generator
                                 (cons 'half-rabi (cl-oqs:pauli-operator :x)) (list (cons 1 lower) (cons (* 2 dephasing) #2A((0 0) (0 1)))))
                                #(1 0) lower 0 12 :rate collected :tolerance 1d-5)
        (expect (< 0.05d0 g2 0.3d0))
        (dolist (extra '(:identical :distinguishable))
          (let ((arguments (cl-oqs:photon-source-arguments photons g2 overlap :extra-photon extra)))
            (expect-equal (list photons g2) (list (getf arguments :mean-photons) (getf arguments :g2)))
            (expect (close-p (- overlap g2)
                             (cl-photonic:source-visibility (apply #'cl-photonic:make-photon-source 2 '(0 1) arguments))
                             1d-9))))))))
