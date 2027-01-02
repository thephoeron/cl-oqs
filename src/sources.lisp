;;;; src/sources.lisp

;;;; Copyright (c) 2026-2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The figures of a pulsed photon source, from the emitter in it.
;;;;
;;;; Let V take a photon from the system, with the jump rate R, and let <...> be means in the evolving
;;;; state.  With
;;;;
;;;;   m = the integral over t of R <V*V>(t), the mean number of photons in a pulse,
;;;;   G = twice the integral over t < u of R^2 <V*(t) V*(u) V(u) V(t)>, the mean number of pairs,
;;;;   J = twice the integral over t < u of |R <V*(t) V(u)>|^2,
;;;;
;;;; the g2 of the pulse is G / m^2, and the overlap is J / m^2.
;;;;
;;;; What the overlap means.  Send the pulses of two such emitters, which don't know of each other and
;;;; have no fixed phase, into a balanced beam splitter.  Its outputs are c = (a + b) / sqrt 2 and
;;;; d = (a - b) / sqrt 2 for the inputs a and b.  In <c*(t) d*(u) d(u) c(t)>, terms with an odd number of
;;;; a, and those with two a* and two b, vanish on average over the phase.  What is left, summed over both
;;;; orders of the times, is a mean number of coincidences of
;;;;
;;;;   N = (2 G + 2 m^2 - 2 J) / 4 = (m^2 / 2) (1 + G / m^2 - J / m^2),
;;;;
;;;; so the raw visibility 1 - 2 N / m^2 is the overlap less g2, for any emitter.  J / m^2 is also the trace
;;;; of the square of the normalised density matrix of one photon, <V*(t) V(u)> R / m, which is 1 when
;;;; every photon is in the same wave packet.

(in-package #:cl-oqs)

;;; ------------------------------------------------------------------
;;; Quadrature

(defun %legendre (order x)
  "The Legendre polynomial of ORDER, at least 1, at X, and its derivative there."
  (loop with last = 1d0 and now = x
        for k from 2 to order
        do (psetf last now
                  now (/ (- (* (1- (* 2 k)) x now) (* (1- k) last)) k))
        finally (return (values now (/ (* order (- last (* x now))) (- 1 (* x x)))))))

(defun %gauss-rule (order)
  "The nodes and weights of Gauss's rule of ORDER on the interval from 0 to 1, as conses in rising order,
by Newton's method from the usual guesses."
  (loop for k from order downto 1
        collect (let ((x (cos (/ (* pi (- k 0.25d0)) (+ order 0.5d0)))))
                  (loop repeat 8
                        do (multiple-value-bind (value slope) (%legendre order x) (decf x (/ value slope))))
                  (let ((slope (nth-value 1 (%legendre order x))))
                    (cons (float (/ (1+ x) 2) 1d0)
                          (float (/ (* (- 1 (* x x)) slope slope)) 1d0))))))

(defparameter *pulse-rule* (%gauss-rule 8)
  "The rule for each panel of an integral over a pulse.")

(defconstant +most-panels+ 128
  "The most panels into which a part of time is cut.  The work goes as the square of their number.")

(defun %nodes-between (low high)
  "The nodes and weights of *PULSE-RULE* from the time LOW to HIGH, as conses."
  (loop for (node . weight) in *pulse-rule*
        collect (cons (+ low (* node (- high low))) (* weight (- high low)))))

(defun %panels (parts count)
  "The times at which each of PARTS, conses (LOW . HIGH), is cut into COUNT equal panels, as conses."
  (loop for (low . high) in parts
        append (loop with length = (/ (- high low) count)
                     for k below count
                     collect (cons (+ low (* k length)) (if (= k (1- count)) high (+ low (* (1+ k) length)))))))

;;; ------------------------------------------------------------------
;;; The integrals

(defun %pair-integrals (generator state time later v v-adjoint number tolerance step-limit)
  "The integrals over the nodes LATER, conses (TIME . WEIGHT) after TIME, of <V*(t) V*(u) V(u) V(t)> and of
|<V*(t) V(u)>|^2, for t = TIME and the STATE then, with V, its adjoint and NUMBER, their product."
  (flet ((integral (matrix observable measure)
           (loop for value across (%means-after 'photon-pulse-figures generator nil matrix observable time
                                                (loop for (node) in later collect (- node time))
                                                :runge-kutta nil tolerance step-limit)
                 for (nil . weight) in later
                 sum (* weight (funcall measure value)))))
    (values (integral (product v state v-adjoint) number #'realpart)
            (integral (product state v-adjoint) v (lambda (value) (expt (abs value) 2))))))

(defun %pulse-integrals (generator state operator start panels tolerance step-limit)
  "The integrals m, G and J of the head of this file with the rate 1, over PANELS."
  (let* ((v (sparse-of operator)) (v-adjoint (adjoint v)) (number (sparse-of (product v-adjoint v)))
         (nodes (loop for (low . high) in panels collect (%nodes-between low high)))
         (states '()) (mean 0) (pairs 0) (overlap 0))
    (%follow 'photon-pulse-figures generator state (mapcar #'car (reduce #'append nodes))
             (lambda (number state) (declare (ignore number)) (push (copy-of state) states))
             start :runge-kutta nil tolerance step-limit)
    (setf states (nreverse states))
    (loop for ((nil . high) . nil) on panels
          for (own . others) on nodes
          for rest = (reduce #'append others)
          do (loop for (time . weight) in own
                   for state = (pop states)
                   do (incf mean (* weight (realpart (trace-of-product number state))))
                      (multiple-value-bind (g j)
                          (%pair-integrals generator state time (append (%nodes-between time high) rest)
                                           v v-adjoint number tolerance step-limit)
                        (incf pairs (* 2 weight g))
                        (incf overlap (* 2 weight j)))))
    (values mean pairs overlap)))

(defun photon-pulse-figures (generator state operator start end &key (rate 1) (tolerance 1d-6) (step-limit 1000000))
  "The figures of the pulse of light that a system sends out through OPERATOR, which takes a photon from it,
between the times START and END, when it is in STATE at START and evolves under GENERATOR.  Three
double-floats:

- the mean number of photons, for photons that come at RATE times the mean of V* V, V being OPERATOR: give
  the rate of the jump, times the part of the light that is collected;
- g2, the mean number of pairs of photons over the square of the mean number, which is 1 for laser light and
  0 for a single photon;
- the overlap of the photons of two such pulses, from emitters that don't know of each other: the raw
  visibility of Hong, Ou and Mandel's interference on a balanced beam splitter is the overlap less g2.

RATE changes only the first.  The integrals are done by Gauss's rule on 2, 4, 8 and more panels between
breakpoints, until doubling the panels changes no figure by more than TOLERANCE.  A STEP-LIMIT-REACHED says that 128 panels weren't enough,
as when a drive jumps at a time that isn't a breakpoint, or when a solver needs more than STEP-LIMIT steps.  END has to be late enough for
the light to have ended, and nothing checks that."
  (without-underflow
    (%check-generator 'photon-pulse-figures generator)
    (%check-real 'photon-pulse-figures 'rate rate :least 0)
    (%check-options 'photon-pulse-figures :tolerance tolerance :step-limit step-limit)
    (let ((operator (floating (%matrix 'photon-pulse-figures 'operator operator :dimension (evolution-generator-dimension generator))))
          (end (first (%check-times 'photon-pulse-figures (list end) start)))
          (start (%double start)))
      (flet ((figures (count)
               (multiple-value-bind (mean pairs overlap)
                   (%pulse-integrals generator state operator start
                                     (%panels (%parts-of-time generator start end) count)
                                     (* 1d-2 tolerance) step-limit)
                 (unless (plusp mean)
                   (%refuse 'photon-pulse-figures 'operator (array-of operator) "an operator through which light comes out"))
                 (list mean (/ pairs (* mean mean)) (/ overlap (* mean mean))))))
        (loop for count = 2 then (* 2 count)
              for last = nil then now
              for now = (figures count)
              until (and last (every (lambda (a b) (<= (abs (- a b)) tolerance)) last now))
              do (when (>= count +most-panels+) (error 'step-limit-reached :operator 'photon-pulse-figures :time end :steps count))
              finally (return (values (* rate (first now)) (second now) (third now))))))))

;;; ------------------------------------------------------------------
;;; For cl-photonic

(defun photon-source-arguments (mean-photons g2 overlap &key (extra-photon :identical))
  "The keyword arguments with which CL-PHOTONIC's MAKE-PHOTON-SOURCE makes a source with the figures that
PHOTON-PULSE-FIGURES returns: a list of :MEAN-PHOTONS, :G2, :OVERLAP and :EXTRA-PHOTON and their values.

There each pulse holds a main photon and now and then an extra one.  EXTRA-PHOTON says what the extra one is
like: :IDENTICAL, as when the emitter is excited twice, or :DISTINGUISHABLE, as light of the laser.  The
overlap there is that of the main photons alone.  It is chosen so that two pulses have the raw visibility
OVERLAP - G2 in both cases.

Not every light is of that kind.  Signals a NO-SUCH-SOURCE when G2 is above 1/2, which needs more than two
photons in a pulse, when MEAN-PHOTONS is more than such a pulse can hold, or when the overlap would have to be
more than 1.  Nothing is changed to fit, but for errors up to 1e-6."
  (%check-real 'photon-source-arguments 'mean-photons mean-photons :least 0)
  (%check-real 'photon-source-arguments 'g2 g2)
  (%check-real 'photon-source-arguments 'overlap overlap :least 0)
  (unless (member extra-photon '(:identical :distinguishable))
    (%refuse 'photon-source-arguments 'extra-photon extra-photon ":IDENTICAL or :DISTINGUISHABLE"))
  (flet ((within (value most reason)
           (cond ((<= 0 value most) value)
                 ((<= -1d-6 value 0) 0)
                 ((<= most value (+ most 1d-6)) most)
                 (t (error 'no-such-source :operator 'photon-source-arguments :value value :reason reason)))))
    (let* ((g2 (within g2 1/2 "g2 has to be from 0 to 1/2 with at most two photons in a pulse"))
           (ratio (/ g2 (+ (- 1 g2) (sqrt (float (- 1 (* 2 g2)) 1d0)))))
           (most (1+ ratio)))
      (list :mean-photons (within mean-photons (if (zerop g2) 1 most)
                                  "a pulse with this g2 can't hold as many photons as that on average")
            :g2 g2
            :overlap (within (if (eq extra-photon :identical) overlap (* overlap most most)) 1
                             "main photons can't overlap by more than 1")
            :extra-photon extra-photon))))
