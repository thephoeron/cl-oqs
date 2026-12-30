;;;; tests/suite.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

(in-package #:cl-oqs/tests)

(defsuite all :documentation "Every test of CL-OQS.")
(defsuite conditions :parent all :documentation "The conditions and their reports.")
(defsuite contract :parent all
  :documentation "What the rest of the library may expect of the matrix package.")
(defsuite storage :parent all
  :documentation "The storage of matrices, which only the matrix package sees.")
(defsuite sparse :parent all :documentation "Maps between Hermitian matrices, and their sparse factors.")
(defsuite spaces :parent all :documentation "Spaces and operators.")
(defsuite generators :parent all :documentation "Generators of the Lindblad form and others.")
(defsuite integrators :parent all :documentation "Runge-Kutta steps.")
(defsuite evolution :parent all :documentation "Evolution in time, and steady states.")
(defsuite trajectories :parent all :documentation "Quantum trajectories.")
(defsuite states :parent all :documentation "Entropy, and distances between states.")
(defsuite channels :parent all :documentation "Channels, their forms and exact ones.")
(defsuite comparison :parent all :documentation "The results of other libraries.")
(defsuite stable :parent all :documentation "What README.md promises to keep below 1.0.0.")
(defsuite correlations :parent all :documentation "Means at two times, and spectra.")
(defsuite sources :parent all :documentation "The figures of pulsed photon sources.")
(defsuite optimisers :parent all :documentation "Searches for the least value of a function.")
(defsuite control :parent all :documentation "Pulses that make a system do what is wanted.")
(defsuite large-steps :parent all :documentation "Methods for larger systems.")
(defsuite tasks :parent all :documentation "Loops whose steps may be done in any order.")
(defsuite measurements :parent all :documentation "Detectors, their records, and the states that belong to them.")
(defsuite weak-coupling :parent all :documentation "Generators of systems that touch a bath weakly.")
