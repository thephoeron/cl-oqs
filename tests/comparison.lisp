;;;; tests/comparison.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The results of QuTiP, QuantumOptics.jl and QuantumToolbox.jl, kept as data, against this library.
;;;; Only the smallest size of each problem is run here.  benchmarks/README.md has all of them.

(in-package #:cl-oqs/tests)

(deftest every-problem-has-figures
    (:suite comparison :claim "Every problem of the benchmark was solved by at least one other library, at each of its sizes")
  (let ((figures (cl-oqs/benchmark:figures)))
    (dolist (problem cl-oqs/benchmark:*problems*)
      (dolist (size (cl-oqs/benchmark:problem-sizes problem))
        (expect (find-if (lambda (figure)
                           (and (string= (getf figure :problem) (cl-oqs/benchmark:problem-name problem))
                                (= (getf figure :size) size)))
                         figures))))))

(deftest other-libraries-agree
    (:suite comparison :claim "The results agree with those of the other libraries to 1e-7, and means over trajectories within their standard errors")
  (dolist (problem cl-oqs/benchmark:*problems*)
    (let* ((name (cl-oqs/benchmark:problem-name problem))
           (size (first (cl-oqs/benchmark:problem-sizes problem)))
           (random (search "trajectories" name))
           ;; the figures of a photon source are precise enough with less, and take minutes on slow Lisps
           (own (cl-oqs/benchmark:solve name size (cond ((or random (string= name "source")) 1d-6)
                                                        ;; what is left of a rate over the slowest one is the error
                                                        ((search "iterated" name) 1d-10)
                                                        (t 1d-7)))))
      (dolist (figure (cl-oqs/benchmark:figures))
        (when (and (string= name (getf figure :problem)) (= size (getf figure :size)))
          (expect (< (cl-oqs/benchmark:difference-from figure own) (if random 5 1d-7))))))))
