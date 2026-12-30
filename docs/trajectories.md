# Trajectories

A trajectory is one run of an experiment in which every jump is noticed: a pure state that changes smoothly, and
jumps at random moments. The mean over many runs is the state that the master equation gives. A vector has far
fewer entries than a density matrix, so for a large system the mean over some hundred runs can be the cheaper way,
though its error falls only with the root of their number.

```lisp
(defparameter *atom*
  (make-lindblad-generator #2A((0 1/2) (1/2 0))
                           (list (cons 1/10 (lowering-operator (qubit))))))

(defparameter *run* (run-trajectory *atom* #(1 0) '(0 10 20 30) :seed 1))
*run*                                   ; => #<TRAJECTORY with 4 times and 1 jump>
(length (trajectory-vectors *run*))     ; => 4
(mapcar #'cdr (trajectory-jumps *run*)) ; => (0)
```

Each jump is a cons of its time and its place in the generator's list of jumps.

## Means

```lisp
(defparameter *means*
  (multiple-value-list
   (trajectory-means *atom* #(1 0) '(3) (list (number-operator (qubit))) :runs 400)))
(format nil "~,3F" (aref (first *means*) 0 0))   ; => "0.893"
(format nil "~,3F" (aref (second *means*) 0 0))  ; => "0.013"
```

The second array has the standard errors. The master equation gives 0.887 here. The errors are estimated from the
same runs. If only a few of them have jumped, both the mean and its error can be off, so look at the third value,
the mean number of jumps.

## The same run again

The random numbers of a run come from CL-ISAAC, from a generator of its own that is made from `:seed` and the
number of the run. So run 17 of a mean can be made again alone, with `:run 17`, and is the same to the last bit on
the same Lisp. Runs are added up in groups of 32 whose order is fixed, so a mean doesn't depend on how the work is
split either. On another Lisp the random numbers are the same, but the last bits of a sine or a root may not be.

## How a run is made

Between jumps the vector follows Schrödinger's equation with H - (i/2) (the sum of R J\*J), which makes it shorter.
A random number between 0 and 1 is drawn, and the next jump comes when the square of the norm has fallen to it. That
moment is found within the step by halving an interval, to the last digit of the time. Which jump it is, is drawn by
the weights R |J V|² (Dalibard, Castin and Mølmer 1992; Plenio and Knight 1998). `:tolerance` bounds the estimated
error of each step, as in [evolution](evolution.md#what-each-guarantees), and is 1e-6 by default, since the error of a
mean over runs is far larger.
