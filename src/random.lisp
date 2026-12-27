;;;; src/random.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Random numbers from CL-ISAAC.  Internal to the library.
;;;;
;;;; Each run of a stochastic solver has a source of its own, seeded with the seed of the
;;;; whole and the number of the run.  So any run can be repeated alone, and it doesn't matter
;;;; in which order or on which thread the runs are made.

(in-package #:cl-oqs/random)

(defconstant +seed-bits+ (* 32 254)
  "The number of bits that a seed can have.  Two more words of the generator's seed hold the
number of the run.")

(deftype seed ()
  "An integer that a source can be seeded with."
  `(unsigned-byte ,+seed-bits+))

(deftype run-number ()
  "The number of a run."
  '(unsigned-byte 64))

(defun make-source (seed run)
  "A source of random numbers for the run with the number RUN of a computation with SEED.  Each pair
gives a sequence of its own, the same on every Lisp."
  (declare (type seed seed) (type run-number run))
  (let ((context (make-isaac-ctx)) (bits (logior seed (ash run +seed-bits+))))
    (dotimes (word 256 (scramble context))
      (setf (aref (isaac-ctx-randrsl context) word) (ldb (byte 32 (* 32 word)) bits)))))

(defun random-part (source)
  "A random double-float above 0 and below 1, one of 2^52 equally spaced and equally likely ones."
  (let ((bits (logior (ash (ash (rand32 source) -6) 26) (ash (rand32 source) -6))))
    (* (+ bits 0.5d0) #.(expt 2d0 -52))))

(defun normal-deviate (source)
  "A random double-float with the mean 0 and the variance 1, from a normal distribution (Box and Muller 1958, Ann. Math. Stat. 29,
610).  The second number of each pair isn't used, so that no source has more state than its generator."
  (let ((radius (random-part source)))
    (* (sqrt (* -2 (log radius))) (cos (* 2 (coerce pi 'double-float) (random-part source))))))
