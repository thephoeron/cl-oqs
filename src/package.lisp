;;;; src/package.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The packages of CL-OQS.
;;;;
;;;;   cl-oqs/conditions   what the library signals; CL-OQS exports all of it too
;;;;   cl-oqs/tasks        internal: loops whose steps may be computed in any order
;;;;   cl-oqs/matrices     internal: all of the linear algebra, behind a contract
;;;;   cl-oqs/random       internal: random numbers, a source for each run
;;;;   cl-oqs/integrators  internal: Runge-Kutta steps, which know no physics
;;;;   cl-oqs              spaces, generators, solvers and channels
;;;;
;;;; Each package gets its docstring from SETF DOCUMENTATION after its
;;;; DEFPACKAGE, because ABCL 1.9.2 dropped DEFPACKAGE's :DOCUMENTATION option.

(in-package #:cl-user)

(defpackage #:cl-oqs/conditions
  (:use #:cl)
  (:export #:oqs-condition
           #:oqs-condition-operator
           #:oqs-error
           #:argument-error
           #:argument-error-name
           #:argument-error-value
           #:argument-error-expected
           #:dimension-mismatch
           #:dimension-mismatch-expected
           #:dimension-mismatch-actual
           #:not-hermitian
           #:not-hermitian-deviation
           #:not-hermitian-tolerance
           #:negative-rate
           #:negative-rate-rate
           #:negative-rate-time
           #:not-traceless
           #:not-traceless-index
           #:not-traceless-trace
           #:not-positive
           #:not-positive-weight
           #:unsupported-generator
           #:unsupported-generator-generator
           #:unsupported-generator-reason
           #:step-limit-reached
           #:step-limit-reached-time
           #:step-limit-reached-steps
           #:several-steady-states
           #:several-steady-states-count
           #:several-steady-states-smallest-kept
           #:several-steady-states-largest-dropped
           #:no-steady-state
           #:no-steady-state-smallest-kept
           #:leaked-weight
           #:leaked-weight-weight
           #:leaked-weight-tolerance
           #:no-such-source
           #:no-such-source-value
           #:no-such-source-reason
           #:not-converged
           #:not-converged-residual
           #:not-converged-tolerance
           #:not-converged-steps
           #:oqs-warning
           #:no-fused-multiply-add
           #:no-threads
           #:no-threads-requested))
(setf (documentation (find-package '#:cl-oqs/conditions) t)
      "The condition hierarchy of CL-OQS, shared by its packages.")

(defpackage #:cl-oqs/tasks
  (:use #:cl)
  (:export #:*runner*
           #:*followed-variables*
           #:following
           #:*least-work*
           #:runner-workers
           #:run-tasks
           #:map-tasks
           #:mapcar-tasks))
(setf (documentation (find-package '#:cl-oqs/tasks) t)
      "Internal: loops whose steps may be computed in any order.")

(defpackage #:cl-oqs/matrices
  (:use #:cl #:cl-oqs/conditions #:cl-oqs/tasks)
  (:export ;; numbers that are too small
           #:without-underflow
           ;; the loops that do the work
           #:*fused-multiply-add*
           ;; the kinds of matrix
           #:matrix
           #:matrix-rows
           #:matrix-columns
           #:exact-p
           #:sparse-p
           ;; making matrices, and leaving them
           #:matrix-of
           #:sparse-of
           #:dense-of
           #:array-of
           #:floating
           #:zero-matrix
           #:zero-like
           #:identity-matrix
           #:unit-column
           #:copy-of
           #:copy-into
           ;; arithmetic
           #:clear
           #:add-scaled
           #:add-product
           #:add-kronecker
           #:add-adjoint
           #:product
           #:scaled
           #:combination
           #:adjoint
           #:transposed
           #:conjugated
           #:kronecker
           ;; rearranging
           #:reshaped
           #:realigned
           #:submatrix
           #:traced-out
           ;; numbers from matrices
           #:matrix-trace
           #:trace-of-product
           #:inner-product
           #:largest-entry
           #:one-norm
           #:frobenius-norm
           #:asymmetry
           ;; factors
           #:factorise
           #:factorisation-rank
           #:factorisation-smallest-kept
           #:factorisation-largest-dropped
           #:solve
           #:null-vectors
           #:ldl
           #:exponential
           #:exponential-derivative
           #:hermitian-eigen
           ;; maps that are functions
           #:exponential-action
           #:solve-by-iteration
           ;; sparse maps between Hermitian matrices
           #:hermitian-map
           #:map-image
           #:map-norm
           #:traced-map
           #:reached-steady-matrix
           #:approximate-inverse
           #:steady-directions
           #:resolvent
           ;; generators on states as vectors of reals
           #:make-planes
           #:sliced-map
           #:sliced-map-padding
           #:sliced-map-count
           #:sliced-map-size
           #:map-planes
           #:needed-numbers
           #:restricted-map
           #:some-numbers
           #:make-turner
           #:turn-into
           #:mean-rows
           #:new-places
           #:map-region
           #:larger-region
           #:longest-part
           #:follow-by-series
           ;; runs with jumps
           #:make-run-maps
           #:follow-runs
           #:row-means
           ;; steps without garbage
           #:make-numbers
           #:combine-into
           #:error-size
           #:widest-front
           #:stabilised-steady-state
           ;; maps of small systems
           #:real-map-of
           #:matrix-of-real-map
           #:real-combination
           #:real-product
           #:real-exponential
           #:numbers-of-state
           #:state-of-numbers
           #:real-image
           ;; sums of terms A S A*
           #:make-congruences
           #:enter-state
           #:leave-state
           #:mean-now
           #:take-congruences
           #:congruence-of))
(setf (documentation (find-package '#:cl-oqs/matrices) t)
      "The linear algebra of CL-OQS: whole operations on matrices whose storage
nothing outside this package sees.  Internal to the library.")

(defpackage #:cl-oqs/random
  (:use #:cl)
  (:import-from #:cl-isaac
                #:make-isaac-ctx
                #:isaac-ctx-randrsl
                #:rand32
                #:scramble)
  (:export #:seed
           #:run-number
           #:make-source
           #:random-part
           #:normal-deviate))
(setf (documentation (find-package '#:cl-oqs/random) t)
      "Random numbers from CL-ISAAC, a source for each run.  Internal to the library.")

(defpackage #:cl-oqs/integrators
  (:use #:cl #:cl-oqs/conditions)
  (:import-from #:cl-oqs/matrices
                #:zero-like
                #:copy-of
                #:copy-into
                #:clear
                #:make-numbers
                #:combine-into
                #:error-size
                #:turn-into)
  (:export #:integrate))
(setf (documentation (find-package '#:cl-oqs/integrators) t)
      "Runge-Kutta steps with step control.  Internal to the library.")

(defpackage #:cl-oqs/optimisers
  (:use #:cl)
  (:export #:minimise-within-bounds
           #:minimise-by-simplex))
(setf (documentation (find-package '#:cl-oqs/optimisers) t)
      "Searches for the least value of a function.  Internal to the library.")

(defpackage #:cl-oqs
  (:use #:cl #:cl-oqs/conditions #:cl-oqs/tasks #:cl-oqs/matrices)
  (:import-from #:cl-oqs/integrators
                #:integrate)
  (:import-from #:cl-oqs/random
                #:seed
                #:run-number
                #:make-source
                #:random-part
                #:normal-deviate)
  (:import-from #:cl-oqs/optimisers
                #:minimise-within-bounds
                #:minimise-by-simplex)
  (:export ;; the conditions, from CL-OQS/CONDITIONS
           #:oqs-condition
           #:oqs-condition-operator
           #:oqs-error
           #:argument-error
           #:argument-error-name
           #:argument-error-value
           #:argument-error-expected
           #:dimension-mismatch
           #:dimension-mismatch-expected
           #:dimension-mismatch-actual
           #:not-hermitian
           #:not-hermitian-deviation
           #:not-hermitian-tolerance
           #:negative-rate
           #:negative-rate-rate
           #:negative-rate-time
           #:not-traceless
           #:not-traceless-index
           #:not-traceless-trace
           #:not-positive
           #:not-positive-weight
           #:unsupported-generator
           #:unsupported-generator-generator
           #:unsupported-generator-reason
           #:step-limit-reached
           #:step-limit-reached-time
           #:step-limit-reached-steps
           #:several-steady-states
           #:several-steady-states-count
           #:several-steady-states-smallest-kept
           #:several-steady-states-largest-dropped
           #:no-steady-state
           #:no-steady-state-smallest-kept
           #:leaked-weight
           #:leaked-weight-weight
           #:leaked-weight-tolerance
           #:no-such-source
           #:no-such-source-value
           #:no-such-source-reason
           #:not-converged
           #:not-converged-residual
           #:not-converged-tolerance
           #:not-converged-steps
           #:oqs-warning
           #:no-fused-multiply-add
           #:no-threads
           #:no-threads-requested
           ;; vector code
           #:*fused-multiply-add*
           ;; spaces and operators
           #:hilbert-space
           #:space-dimension
           #:levels
           #:make-levels
           #:qubit
           #:oscillator
           #:make-oscillator
           #:spin
           #:make-spin
           #:spin-quantum-number
           #:product-space
           #:make-product-space
           #:product-space-factors
           #:identity-operator
           #:lowering-operator
           #:raising-operator
           #:number-operator
           #:spin-operator
           #:pauli-operator
           #:transition-operator
           #:basis-vector
           #:coherent-vector
           #:density-operator
           #:tensor-product
           #:operator-on
           #:partial-trace
           #:operator-product
           #:operator-combination
           #:operator-adjoint
           #:expectation
           ;; generators
           #:evolution-generator
           #:evolution-generator-dimension
           #:evolution-generator-time-dependence
           #:evolution-generator-breakpoints
           #:evolution-generator-action
           #:evolution-generator-matrix
           #:evolution-generator-exact-p
           #:lindblad-generator
           #:make-lindblad-generator
           #:make-evolution-generator-from-coefficients
           #:evolution-generator-hamiltonian
           #:evolution-generator-jumps
           #:evolution-generators-equal-p
           ;; generators of weak coupling to baths
           #:bloch-redfield-generator
           #:make-bloch-redfield-generator
           #:make-secular-generator
           ;; evolution and steady states
           #:evolve
           #:evolve-means
           #:evolution-matrix
           #:steady-state
           #:steady-state-by-iteration
           #:state-positive-p
           ;; averages at two times, and spectra
           #:two-time-means
           #:emission-spectrum
           ;; pulsed photon sources
           #:photon-pulse-figures
           #:photon-source-arguments
           ;; trajectories
           #:trajectory
           #:trajectory-times
           #:trajectory-vectors
           #:trajectory-jumps
           #:run-trajectory
           #:trajectory-means
           ;; detectors, and what they show
           #:detector
           #:make-detector
           #:detector-kind
           #:detector-jump
           #:detector-efficiency
           #:detector-phase
           #:run-measurement
           #:measured-run
           #:measured-run-times
           #:measured-run-states
           #:measured-run-record
           #:measurement-record
           #:make-measurement-record
           #:measurement-record-detectors
           #:measurement-record-times
           #:measurement-record-numbers
           #:states-of-record
           #:measurement-means
           ;; entropy and distances
           #:state-entropy
           #:trace-distance
           #:state-fidelity
           ;; channels
           #:quantum-channel
           #:quantum-channel-dimension
           #:evolution-channel
           #:make-quantum-channel
           #:quantum-channel-matrix
           #:quantum-channel-choi
           #:quantum-channel-kraus
           #:apply-channel
           #:compose-channels
           #:process-fidelity
           #:average-fidelity
           #:restrict-channel
           #:exact-channel
           ;; control: goals and problems
           #:control-goal
           #:state-goal
           #:gate-goal
           #:channel-goal
           #:make-state-goal
           #:make-gate-goal
           #:make-channel-goal
           #:control-problem
           #:control-problem-goal
           #:make-control-problem
           ;; control: pulses
           #:pulse
           #:sliced-pulse
           #:function-pulse
           #:make-sliced-pulse
           #:make-function-pulse
           #:random-harmonics
           #:pulse-duration
           #:pulse-amplitudes
           #:pulse-functions
           #:pulse-coefficients
           #:pulse-amplitude
           #:pulse-generator
           #:pulse-cost
           ;; control: searches
           #:optimise-slices
           #:optimise-functions))
(setf (documentation (find-package '#:cl-oqs) t)
      "Open quantum systems in continuous time: master equations, quantum
trajectories, steady states, and the exact noise channel of a driven gate.")

(defpackage #:cl-oqs/control
  (:use)
  (:import-from #:cl-oqs
                #:control-goal
                #:state-goal
                #:gate-goal
                #:channel-goal
                #:make-state-goal
                #:make-gate-goal
                #:make-channel-goal
                #:control-problem
                #:control-problem-goal
                #:make-control-problem
                #:pulse
                #:sliced-pulse
                #:function-pulse
                #:make-sliced-pulse
                #:make-function-pulse
                #:random-harmonics
                #:pulse-duration
                #:pulse-amplitudes
                #:pulse-functions
                #:pulse-coefficients
                #:pulse-amplitude
                #:pulse-generator
                #:pulse-cost
                #:optimise-slices
                #:optimise-functions)
  (:export #:control-goal
           #:state-goal
           #:gate-goal
           #:channel-goal
           #:make-state-goal
           #:make-gate-goal
           #:make-channel-goal
           #:control-problem
           #:control-problem-goal
           #:make-control-problem
           #:pulse
           #:sliced-pulse
           #:function-pulse
           #:make-sliced-pulse
           #:make-function-pulse
           #:random-harmonics
           #:pulse-duration
           #:pulse-amplitudes
           #:pulse-functions
           #:pulse-coefficients
           #:pulse-amplitude
           #:pulse-generator
           #:pulse-cost
           #:optimise-slices
           #:optimise-functions))
(setf (documentation (find-package '#:cl-oqs/control) t)
      "The part of CL-OQS that looks for pulses: goals, problems, pulses and two searches.  Everything here is
exported from CL-OQS as well.")
