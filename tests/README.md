# Tests

`(asdf:test-system "cl-oqs")` runs the suite, about 200 tests in ten seconds on SBCL. Each test says in one sentence what it claims, and is held
against a closed form, exact arithmetic, plain code by the definition or a second way to the same number.

| System | What it tests | What it needs |
| --- | --- | --- |
| `cl-oqs/tests` | The library | [cl-falsify](https://github.com/thephoeron/cl-falsify) |
| `cl-oqs/parallel-tests` | The same results with 1, 2, 4 and 7 threads | [lparallel](https://lparallel.org/) too |
| `cl-oqs/blackfire-tests` | Exact channels in open-blackfire, exact states in hyperlattices | Those libraries, from Ultralisp or as local projects |
| `cl-oqs/photonic-tests` | Sources in cl-photonic | That library, from Ultralisp or as a local project |

CI runs the first two. The last two are run by hand, against the versions that are current at each release.

## On LispWorks

LispWorks isn't in CI, so one command does it all: the suite and that of the threads. From the root of the repository, with Quicklisp installed and
CL-ISAAC 2.0.0 or later in its dist or in `local-projects`:

```sh
lw81.exe -build tests/tools/lispworks.lisp
```

On other systems the program has another name. The last line says `LISPWORKS-TOOL: PASSED` or `LISPWORKS-TOOL: FAILED`, after the names of the tests
that didn't pass, and `lispworks-report.txt` has the whole report. In a LispWorks that is already open, load the file. The last run was on 2026-12-30, on LispWorks 8.1.2 for Windows: 196 tests and the 11 of the
threads passed. SBCL has one test more, which counts the bytes that a step leaves for its garbage collector.

## Tools

Each file says in its first lines how to run it, on SBCL from the root of the repository.

| Tool | What it does |
| --- | --- |
| [deliberate-breaks.lisp](tools/deliberate-breaks.lisp) | Breaks the library in about 200 ways, listed in [breaks.sexp](tools/breaks.sexp). Each has to be noticed, and each test has to fail at least once |
| [coverage.lisp](tools/coverage.lisp) | Says which branches of the code the tests reach |
| [examples.lisp](tools/examples.lisp) | Runs every example of the documentation and compares it with what the page says |
| [reference.lisp](tools/reference.lisp) | Makes the reference from the docstrings, and checks that every exported symbol has one |
| [diagrams.lisp](tools/diagrams.lisp) | Draws the diagrams of the classes in the guides, from the classes themselves |
| [strings.lisp](tools/strings.lisp) | Finds strings that couldn't hold every character on LispWorks |
| [lispworks.lisp](tools/lispworks.lisp) | The run on LispWorks |

## Branches that no test reaches

Two of the branches that SBCL counts are taken only one way there. Both are for other Lisps:

| Place | Why |
| --- | --- |
| `%finite-double` in `src/matrices.lisp` | A number too large for a double-float is an error on SBCL. Some Lisps return an infinity, which the test after it finds |
| `%proper-list-p` in `src/arguments.lisp` | `list-length` of a list that ends in an atom is an error on SBCL, so its last test is never false. In unsafe code the standard asks for no error |
