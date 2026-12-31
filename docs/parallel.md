# Threads

The system `cl-oqs/parallel` does the long loops of the library on several threads:

```text
(ql:quickload "cl-oqs/parallel")

(cl-oqs/parallel:with-workers (4)
  (trajectory-means generator vector times observables :runs 10000))
```

`with-workers` starts the threads, returns the values of its body, and ends the threads, however the body is left. The number is best
that of the cores. `worker-count` says how many there are, and `call-with-workers` is the same as a function.

## What runs on threads

| Loop | In |
| --- | --- |
| Groups of 32 runs | `trajectory-means` |
| Frequencies | `emission-spectrum` |
| Slices of a pulse, and steps in time of a search | `optimise-slices`, `optimise-functions` |
| Rows of a product of large dense matrices, which make the columns of a channel | `evolution-matrix`, `evolution-channel`, and the exponential methods |

[The benchmark](benchmarks.md#threads) has the gain: in version 1.0.0, 2.1 to 3.1 times as fast with four threads for the first three, and 1.5 to 2.1 times for
channels, whose elimination stays on one thread.

Of loops within each other only the outermost runs on threads, and one that is too short stays where it is. Evolution by Runge-Kutta steps and a
single steady state stay on one thread.

## The same results

Every result has the same bits with any number of threads. No step of a loop reads what another writes, sums are added in one order, and the random
numbers of a trajectory depend on its seed and its number alone. When steps signal errors, the caller gets the one that a single thread would have
met first, in its own thread.

## Functions of your own

Coefficients and rates that are functions of time are called by the threads. So they must not write to anything that they share. A thread doesn't
see what `let` has bound to a special variable in the caller, so close over the value instead.

## Which Lisps have threads

The threads are those of [lparallel](https://lparallel.org/), which Quicklisp loads with the system. It loads on SBCL, Clozure CL, ECL, ABCL and Clasp. On CLISP
and CMUCL it doesn't, and `with-workers` signals a `no-threads`, a warning, and does everything on one thread. With the sources of bordeaux-threads
of December 2026 lparallel loads on CMUCL 21f, but its workers stop with an error, and CMUCL would run them all on one processor anyway.

The system `cl-oqs` itself starts no thread and doesn't depend on lparallel.
