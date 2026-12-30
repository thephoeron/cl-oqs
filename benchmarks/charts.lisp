;;;; benchmarks/charts.lisp

;;;; Copyright (c) 2026 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; Draws the charts of docs/benchmarks.md and writes its tables, both from
;;;; benchmarks/figures/measurements.sexp.  From the root of the repository, on SBCL:
;;;;   sbcl --non-interactive --no-userinit --load benchmarks/charts.lisp
;;;; writes the images in docs/assets/images/benchmarks/, and in the page whatever stands between
;;;;   <!-- charts.lisp: NAME -->  and  <!-- end of NAME -->
;;;; for each name in *EXHIBITS*.  The rest of the page is written by hand.  With CHECK=1 in the environment
;;;; it writes nothing, and exits 1 when the page or an image isn't what it would write.  Either way it wants the version in
;;;; cl-oqs.asd in every table of times, so that a release without new measurements is noticed.
;;;;
;;;; The charts have no background of their own.  Each color has nearly the same contrast on white and on
;;;; #0d1117, GitHub's dark page: 4.30 to 4.40 to 1.  Both the colors and that idea are from the charts of
;;;; open-blackfire.  A mark also has a shape of its own, for readers who see two of the colors as one.

(require :asdf)

(defpackage #:cl-oqs/charts
  (:documentation "The tool that draws the charts of the benchmarks and writes their tables.")
  (:use #:cl))
(in-package #:cl-oqs/charts)

(defparameter *page* "docs/benchmarks.md"
  "The page that the tables are written into, seen from the root of the repository.")

(defparameter *images* "assets/images/benchmarks/"
  "The folder of the images, seen from docs/.")

(defvar *problems* 0 "How many things were wrong.")

(defun complain (control &rest arguments)
  "Print a problem and count it."
  (incf *problems*)
  (format t "~&~?~%" control arguments))

;;; ------------------------------------------------------------------
;;; The measurements

(defun read-measurements ()
  "The tables of benchmarks/figures/measurements.sexp, a list of lists of a name, the headings and the rows."
  (with-open-file (in (merge-pathnames "benchmarks/figures/measurements.sexp" (uiop:getcwd))
                      :element-type 'character :external-format :utf-8)
    (let ((*read-eval* nil) (*package* (find-package '#:cl-oqs/charts)))
      (loop for form = (read in nil) while form collect form))))

(defparameter *measurements* (read-measurements)
  "What READ-MEASUREMENTS returned when this file was loaded.")

(defun headings-of (name)
  "The headings of the columns of numbers in the table NAME."
  (second (assoc name *measurements*)))

(defun rows-of (name &optional problems)
  "The rows of the table NAME: all of them, or those of PROBLEMS, in the order of the table."
  (let ((rows (cddr (assoc name *measurements*))))
    (if problems
        (remove-if-not (lambda (row) (member (first row) problems :test #'string=)) rows)
        rows)))

(defun amount (text)
  "The number in TEXT, a string of a decimal number, which can have an exponent, and perhaps a unit after a space: exact, and
in seconds when the unit is ms or s.  NIL for a number in standard errors."
  (let* ((space (position #\Space text))
         (unit (if space (subseq text (1+ space)) ""))
         (exponent (position #\e text :end space))
         (digits (subseq text 0 (or exponent space)))
         (point (position #\. digits))
         (whole (parse-integer (remove #\. digits)))
         (power (- (if exponent (parse-integer text :start (1+ exponent) :end space) 0)
                   (if point (- (length digits) point 1) 0))))
    (cond ((string= unit "ms") (* whole (expt 10 (- power 3))))
          ((member unit '("" "s") :test #'string=) (* whole (expt 10 power)))
          ((string= unit "standard errors") nil)
          (t (error "~S has a unit that isn't known." text)))))

;;; ------------------------------------------------------------------
;;; Drawing

(defparameter *width* 500
  "The width of a chart in pixels, which is that of the text on the site.")

(defparameter *ink* "#797979"
  "The gray of text and lines.")

(defparameter *looks*
  '(("CL-OQS 1.0.0" "#0578e7" :dot)
    ("QuTiP" "#cd5400" :triangle)
    ("QuantumOptics.jl" "#e11f97" :square)
    ("QuantumToolbox.jl" "#038d25" :diamond)
    (:before "#0578e7" :ring)
    (:between "#0578e7" :frame)
    (:after "#0578e7" :dot))
  "The color and the shape of each library's marks, and of those before a change, right after it, and now.")

(defvar *drawing* (make-broadcast-stream)
  "The stream that a chart is written to.")

(defun escaped (text)
  "TEXT with the characters that mean something in SVG as character references."
  (with-output-to-string (out nil :element-type 'character)
    (loop for character across text
          do (case character
               (#\& (write-string "&amp;" out))
               (#\< (write-string "&lt;" out))
               (#\> (write-string "&gt;" out))
               (t (write-char character out))))))

(defun draw-text (x y text &key (anchor "start") bold)
  "Write TEXT at X and Y.  ANCHOR is start, middle or end, the part of it that stands at X."
  (format *drawing* "<text x=\"~D\" y=\"~D\" text-anchor=\"~A\"~:[~; font-weight=\"700\"~] fill=\"~A\">~A</text>~%"
          x y anchor bold *ink* (escaped text)))

(defun draw-line (from-x from-y to-x to-y &key (color *ink*) (width 1) (opacity "0.4"))
  "Draw a straight line."
  (format *drawing* "<line x1=\"~D\" y1=\"~D\" x2=\"~D\" y2=\"~D\" stroke=\"~A\" stroke-width=\"~D\" stroke-opacity=\"~A\"/>~%"
          from-x from-y to-x to-y color width opacity))

(defun draw-mark (x y look)
  "Draw the mark of LOOK, a key of *LOOKS*, with its middle at X and Y."
  (destructuring-bind (color shape) (rest (assoc look *looks* :test #'equal))
    (flet ((polygon (&rest offsets)
             (format *drawing* "<polygon points=\"~{~D,~D~^ ~}\" fill=\"none\" stroke=\"~A\" stroke-width=\"2\"/>~%"
                     (loop for (right down) on offsets by #'cddr collect (+ x right) collect (+ y down)) color)))
      (ecase shape
        (:dot (format *drawing* "<circle cx=\"~D\" cy=\"~D\" r=\"5\" fill=\"~A\"/>~%" x y color))
        (:ring (format *drawing* "<circle cx=\"~D\" cy=\"~D\" r=\"4\" fill=\"none\" stroke=\"~A\" stroke-width=\"2\"/>~%" x y color))
        (:triangle (polygon 0 -5 5 4 -5 4))
        (:square (polygon -4 -4 4 -4 4 4 -4 4))
        ;; Large enough to be seen around a dot.
        (:frame (polygon -7 -7 7 -7 7 7 -7 7))
        (:diamond (polygon 0 -6 6 0 0 6 -6 0))))))

(defun text-width (text)
  "About how wide TEXT is in pixels, a little more rather than less."
  (loop for character across text
        sum (cond ((upper-case-p character) 9) ((find character " .,:iljtf1-") 5) (t 7))))

(defun draw-legend (entries y)
  "Draw ENTRIES, lists of a look and its name, in a row at the height Y."
  (loop with x = 6
        for (look name) in entries
        do (draw-mark x (- y 4) look)
           (draw-text (+ x 13) y name)
           (incf x (+ 13 (text-width name) 18))))

;;; A scale is a list of a function from a number to a coordinate, and the numbers and names of its lines.

(defun log-scale (numbers names left right)
  "The scale from LEFT to RIGHT on which equal steps are equal factors, over the powers of ten around the positive NUMBERS.  NAMES is a
function from the exponent of a line to its name, or to NIL for a line without one."
  (let* ((low (loop for power downfrom 3 while (> (expt 10 power) (reduce #'min numbers)) finally (return power)))
         (high (loop for power from low while (< (expt 10 power) (reduce #'max numbers)) finally (return power))))
    (list (lambda (number)
            (round (+ left (* (- right left) (/ (- (log (float number 1d0) 10d0) low) (- high low))))))
          (loop for power from low to high collect (list (expt 10 power) (funcall names power))))))

(defun seconds-name (power)
  "10^POWER seconds in words."
  (cond ((>= power 0) (format nil "~D s" (expt 10 power)))
        ((= power -1) "0.1 s")
        ((>= power -3) (format nil "~D ms" (expt 10 (+ power 3))))
        (t (format nil "0.~A1 ms" (make-string (- -4 power) :initial-element #\0 :element-type 'character)))))

(defun power-name (power)
  "10^POWER as the tables write it, for every other POWER."
  (when (evenp power) (format nil "1e~D" power)))

(defun linear-scale (from to names left right &optional (step 1))
  "The scale from LEFT to RIGHT on which equal steps are equal differences, with a line at every STEP from FROM to TO, whose name is
what the function NAMES makes of the number."
  (list (lambda (number) (round (+ left (* (- right left) (/ (- number from) (- to from))))))
        (loop for number from from to to by step collect (list number (funcall names number)))))

(defun draw-rows (rows scale caption left top)
  "Draw ROWS under each other from the height TOP: lists of a label, a size or NIL, marks, which are lists of a look and a number, and
perhaps a note for the right end.  Labels and sizes stand on the left of LEFT, where the plot begins.  A label that is the same as the one
above isn't repeated.  CAPTION, a string, says under the plot what SCALE is.  Returns the height that all of it takes."
  (destructuring-bind (place lines) scale
    (let* ((heights (loop with y = (- top 4) and above = nil
                          for (label) in rows
                          do (incf y (if (or (null above) (string= label above)) 19 25))
                             (setf above label)
                          collect y))
           (bottom (+ 14 (first (last heights)))))
      (loop for (number name) in lines
            for x = (funcall place number)
            do (draw-line x top x bottom)
               (when name (draw-text x (+ bottom 16) name :anchor "middle")))
      (draw-text (+ 10 (funcall place (first (first (last lines))))) (+ bottom 34) caption :anchor "end")
      (loop with above = nil
            for (label size marks note) in rows
            for y in heights
            for places = (mapcar (lambda (mark) (funcall place (second mark))) marks)
            do (unless (equal label above) (draw-text 0 (+ y 4) label))
               (setf above label)
               (when size (draw-text (- left 14) (+ y 4) (princ-to-string size) :anchor "end"))
               (when (rest places)
                 (draw-line (reduce #'min places) y (reduce #'max places) y :width 2))
               ;; The first mark of a row is drawn last, over the others.
               (loop for (look) in (reverse marks) for x in (reverse places)
                     do (draw-mark x y look))
               (when note (draw-text *width* (+ y 4) note :anchor "end" :bold t)))
      (+ bottom 42))))

(defun chart (title legend rows scale caption left)
  "The SVG of ROWS, as DRAW-ROWS takes them, under LEGEND, as DRAW-LEGEND takes it: a string.  TITLE is for readers who can't see it."
  (let* ((height 0)
         (inside (with-output-to-string (*drawing* nil :element-type 'character)
                   (draw-legend legend 14)
                   (setf height (draw-rows rows scale caption left 26)))))
    (format nil "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"~D\" height=\"~D\" viewBox=\"0 0 ~2:*~D ~D\" role=\"img\" font-family=\"Noto Sans, Helvetica, Arial, sans-serif\" font-size=\"12\">~%<title>~A</title>~%~A</svg>~%"
            *width* height (escaped title) inside)))

;;; ------------------------------------------------------------------
;;; The charts

(defparameter *time-caption* "Time, each line ten times the one before; less is better"
  "What stands under a scale of times.")

(defun library-legend (names)
  "The entries of a legend for the libraries NAMES."
  (mapcar (lambda (name) (list name name)) names))

(defun library-marks (names texts)
  "The marks of the libraries NAMES at the amounts of TEXTS, strings or NIL for none."
  (loop for name in names for text in texts
        when text collect (list name (amount text))))

(defun amounts-in (rows)
  "The numbers of all marks in ROWS."
  (loop for (nil nil marks) in rows append (mapcar #'second marks)))

(defun times-chart (title problems)
  "The chart of the times of PROBLEMS in every library."
  (let* ((names (headings-of :times))
         (rows (loop for (problem size . cells) in (rows-of :times problems)
                     collect (list problem size (library-marks names (mapcar #'first cells))))))
    (chart title (library-legend names) rows (log-scale (amounts-in rows) #'seconds-name 200 480) *time-caption* 200)))

(defun agreement-chart (title)
  "The chart of the largest differences in results, for the problems without trajectories."
  (let* ((names (headings-of :agreement))
         (rows (loop for (problem . cells) in (rows-of :agreement)
                     unless (search "trajectories" problem)
                       collect (list problem nil (library-marks names cells)))))
    (chart title (library-legend names) rows (log-scale (amounts-in rows) #'power-name 180 480)
           "Largest difference from CL-OQS 1.0.0; less is better" 180)))

(defun release-chart (title)
  "The chart of how much longer version 1.0.0 takes than 0.9.0: a row for each problem, with a mark for each size."
  (let* ((all (rows-of :beside-0.9.0))
         (rows (loop for problem in (remove-duplicates (mapcar #'first all) :test #'string= :from-end t)
                     collect (list problem nil (loop for (nil nil nil nil percent) in (rows-of :beside-0.9.0 (list problem))
                                                     collect (list :after (parse-integer percent))))))
         (most (* 10 (max 1 (ceiling (reduce #'max (mapcar #'abs (amounts-in rows))) 10)))))
    (chart title '((:after "Version 1.0.0, a mark for each size")) rows
           (linear-scale (- most) most (lambda (number) (cond ((zerop number) "the same") ((zerop (mod number 20)) (format nil "~@D %" number)))) 200 470 10)
           "How much longer it takes than version 0.9.0" 200)))

(defun sparse-chart (title)
  "The chart of the times with versions 0.8.0, 0.9.0 and 1.0.0."
  (let ((rows (loop for (problem size before between now factor) in (rows-of :since-0.8.0)
                    collect (list problem size
                                  (list* (list :after (amount now)) (list :between (amount between))
                                         (when before (list (list :before (amount before)))))
                                  (and factor (format nil "~A ×" factor))))))
    (chart title '((:before "0.8.0") (:between "0.9.0") (:after "1.0.0, and how many times as fast as 0.8.0 it is")) rows
           (log-scale (amounts-in rows) #'seconds-name 200 440) *time-caption* 200)))

(defun loops-chart (title)
  "The chart of the times with versions 0.4.0, 0.5.0 and 1.0.0 on each Lisp."
  (let ((rows (loop for (problem size lisp before between now factor) in (rows-of :since-0.4.0)
                    collect (list (format nil "~A ~D" problem size) (subseq lisp 0 (position #\Space lisp))
                                  (list (list :after (amount now)) (list :between (amount between)) (list :before (amount before)))
                                  (format nil "~A ×" factor)))))
    (chart title '((:before "0.4.0") (:between "0.5.0") (:after "1.0.0, and how many times as fast as 0.4.0 it is")) rows
           (log-scale (amounts-in rows) #'seconds-name 245 440) *time-caption* 245)))

(defun threads-chart (title)
  "The chart of how many times as fast each loop is on more threads, with version 0.5.0 and with 1.0.0."
  (let ((rows (loop for (nil name version nil two four) in (rows-of :threads)
                    collect (list name version (list (list :after (amount four)) (list :before (amount two)))))))
    (chart title '((:before "2 threads") (:after "4 threads")) rows
           (linear-scale 0 4 (lambda (number) (if (= number 1) "1 thread" (format nil "~D ×" number))) 200 480)
           "Times as fast as the same version on one thread; more is better" 200)))

;;; ------------------------------------------------------------------
;;; The tables.  Those with a column for each library have to fit in the 500 pixels of the site, so long names can break.

(defun narrow (heading)
  "HEADING with a place to break after its first word when it is the name of a library in Julia."
  (if (uiop:string-prefix-p "Quantum" heading)
      (format nil "Quantum&#8203;~A" (subseq heading 7))
      heading))

(defun unbroken (text)
  "TEXT, a number with a unit, so that the two stay on one line."
  (uiop:frob-substrings text '(" ") "&nbsp;"))

(defun table (headings rows &optional (words 1))
  "The lines of a table in Markdown.  Its first WORDS columns are words, on the left, and the others numbers, on the right."
  (flet ((row (cells) (format nil "|~{ ~A |~}" cells)))
    (list* (row headings)
           (row (loop for nil in headings for column from 0 collect (if (< column words) "---" "---:")))
           (mapcar #'row rows))))

(defun code (name)
  "NAME as code in Markdown."
  (format nil "`~A`" name))

(defun times-table (problems)
  "The table of the times and errors of PROBLEMS."
  (table (list* "Problem" "Size" (mapcar #'narrow (headings-of :times)))
         (loop for (problem size . cells) in (rows-of :times problems)
               collect (list* (code problem) size
                              (loop for (time error) in cells
                                    collect (if time (format nil "~A~@[, ~A~]" (unbroken time) error) "none"))))))

(defun agreement-table ()
  "The table of the largest differences in results."
  (table (cons "Problem" (mapcar #'narrow (headings-of :agreement)))
         (loop for (problem . cells) in (rows-of :agreement)
               collect (cons (code problem) (mapcar (lambda (cell) (or cell "none")) cells)))))

(defun release-table ()
  "The table of the times with versions 0.9.0 and 1.0.0."
  (table (list* "Problem" "Size" (headings-of :beside-0.9.0))
         (loop for (problem size before now percent) in (rows-of :beside-0.9.0)
               collect (list (code problem) size (unbroken before) (unbroken now)
                             (if (string= percent "0") "none" (format nil "~@D&nbsp;%" (parse-integer percent)))))))

(defun sparse-table ()
  "The table of the times with versions 0.8.0, 0.9.0 and 1.0.0."
  (table (list* "Problem" "Size" (headings-of :since-0.8.0))
         (loop for (problem size before between now factor) in (rows-of :since-0.8.0)
               collect (list (code problem) size (if before (unbroken before) "left out") (unbroken between) (unbroken now) (or factor "")))))

(defun loops-table ()
  "The table of the times with versions 0.4.0, 0.5.0 and 1.0.0."
  (table (list* "Problem" "Lisp" (headings-of :since-0.4.0))
         (loop for (problem size lisp before between now factor) in (rows-of :since-0.4.0)
               collect (list (format nil "~A ~D" (code problem) size) lisp (unbroken before) (unbroken between) (unbroken now) factor))
         2))

(defun threads-table ()
  "The table of the times on more threads, with versions 0.5.0 and 1.0.0."
  (table (list* "Loop" "Version" (headings-of :threads))
         (loop for (loop-text nil version time two four) in (rows-of :threads)
               collect (list loop-text version (unbroken time) (format nil "~A times as fast" two) (format nil "~A times as fast" four)))
         2))

;;; ------------------------------------------------------------------
;;; The page

(defparameter *time-groups*
  '(("times-evolution" "Times to follow a state with CL-OQS 1.0.0 and three other libraries, by problem and size"
     "cavity" "cavity-in-time" "jaynes-cummings" "particle" "oscillator" "oscillator-by-actions" "oscillator-by-kraus" "weak-coupling")
    ("times-steady-states" "Times to find a steady state with CL-OQS 1.0.0 and three other libraries, by problem and size"
     "jaynes-cummings-steady" "oscillator-steady" "jaynes-cummings-iterated" "oscillator-iterated" "chain-iterated")
    ("times-trajectories" "Times of 100 runs with CL-OQS 1.0.0 and three other libraries, by problem and size"
     "oscillator-trajectories" "homodyne-trajectories")
    ("times-light-and-gates" "Times for averages at two times, spectra, a photon source, a gate and a pulse, with CL-OQS 1.0.0 and three other libraries"
     "jaynes-cummings-pairs" "jaynes-cummings-spectrum" "source" "gate" "slices"))
  "The charts of times: a name, a title and the problems.")

(defparameter *exhibits*
  (append
   (loop for (name title . problems) in *time-groups*
         collect (let ((title title) (problems problems))
                   (list name title (lambda () (times-chart title problems)) (lambda () (times-table problems)))))
   (loop for (name title draw write)
           in (list (list "agreement" "Largest differences between the results of CL-OQS 1.0.0 and those of three libraries, by problem"
                          #'agreement-chart #'agreement-table)
                    (list "beside-0.9.0" "How much longer version 1.0.0 takes than 0.9.0, by problem and size" #'release-chart #'release-table)
                    (list "since-0.8.0" "Times of versions 0.8.0, 0.9.0 and 1.0.0, by problem and size" #'sparse-chart #'sparse-table)
                    (list "since-0.4.0" "Times of versions 0.4.0, 0.5.0 and 1.0.0, by problem and Lisp" #'loops-chart #'loops-table)
                    (list "threads" "How many times as fast six loops are on two and four threads, with versions 0.5.0 and 1.0.0" #'threads-chart #'threads-table))
         collect (let ((title title) (draw draw))
                   (list name title (lambda () (funcall draw title)) write))))
  "Every chart with its table: a name, a title, a function that returns the SVG and one that returns the lines of the table.")

(defun exhibit-lines (exhibit)
  "What stands in the page for EXHIBIT, a list of lines: the image, and its table folded away."
  (destructuring-bind (name title draw write) exhibit
    (declare (ignore draw))
    (append (list "" (format nil "![~A](~A~A.svg)" title *images* name) ""
                  "<details markdown=\"1\"><summary>The numbers</summary>" "")
            (funcall write)
            (list "" "</details>" ""))))

(defun text-lines (text)
  "The lines of the string TEXT, without the CR of a CR LF."
  (with-input-from-string (in text)
    (loop for line = (read-line in nil) while line collect (string-right-trim '(#\Return) line))))

(defun file-lines (name)
  "The lines of the file NAME, seen from the root of the repository, or NIL when there is none."
  (let ((file (merge-pathnames name (uiop:getcwd))))
    (when (probe-file file)
      (text-lines (uiop:read-file-string file :external-format :utf-8)))))

(defun filled-page (lines)
  "LINES, those of the page, with what stands between each pair of markers made anew."
  (dolist (exhibit *exhibits* lines)
    (let* ((name (first exhibit))
           (start (position (format nil "<!-- charts.lisp: ~A -->" name) lines :test #'string=))
           (end (position (format nil "<!-- end of ~A -->" name) lines :test #'string=)))
      (if (and start end (< start end))
          (setf lines (append (subseq lines 0 (1+ start)) (exhibit-lines exhibit) (nthcdr end lines)))
          (complain "~A has no place for ~A." *page* name)))))

(defun put-file (name lines)
  "Write LINES to the file NAME, or complain when CHECK is in the environment and they aren't what it has."
  (cond ((not (uiop:getenvp "CHECK"))
         (with-open-file (out (ensure-directories-exist (merge-pathnames name (uiop:getcwd)))
                              :direction :output :if-exists :supersede :element-type 'character :external-format :utf-8)
           (format out "~{~A~%~}" lines)))
        ((not (equal lines (file-lines name)))
         (complain "~A isn't what the measurements say.  Run this file without CHECK." name))))

(defun check-measurements ()
  "Complain about each problem with times that no chart shows, and each that a chart names and has none."
  (let ((shown (loop for (nil nil . problems) in *time-groups* append problems))
        (measured (remove-duplicates (mapcar #'first (rows-of :times)) :test #'string=)))
    (dolist (problem (set-exclusive-or shown measured :test #'string=))
      (complain "~A is in the charts or in the measurements, but not in both." problem))))

(defun library-version ()
  "The version of the library, from cl-oqs.asd."
  (let ((*read-eval* nil))
    (with-open-file (in (merge-pathnames "cl-oqs.asd" (uiop:getcwd)) :element-type 'character :external-format :utf-8)
      (let ((text (loop for line = (read-line in) when (search ":version" line) return line)))
        (read-from-string text t nil :start (position #\" text))))))

(defun mentions-p (version tree)
  "True when a string in TREE, a tree of conses, has VERSION in it."
  (if (consp tree)
      (or (mentions-p version (car tree)) (mentions-p version (cdr tree)))
      (and (stringp tree) (search version tree) t)))

(defun check-version ()
  "Complain about each table of times, and about the page, when the version that the library has now isn't in it."
  (let ((version (library-version)))
    (dolist (table *measurements*)
      (unless (or (eq :agreement (first table)) (mentions-p version table))
        (complain "~(~A~) has nothing about version ~A.  Measure it, as benchmarks/README.md says." (first table) version)))
    (dolist (heading '("## Results of ~A" "## Times of ~A"))
      (unless (find (format nil heading version) (file-lines *page*) :test #'string=)
        (complain "~A has no heading ~S." *page* (format nil heading version))))))

(defun put-all ()
  "Write the page and every image, or check them, unless something is wrong with the measurements or the page."
  (check-measurements)
  (check-version)
  (let ((page (filled-page (file-lines *page*))))
    (when (zerop *problems*)
      (put-file *page* page)
      (loop for (name nil draw) in *exhibits*
            do (put-file (format nil "docs/~A~A.svg" *images* name) (text-lines (funcall draw)))))))

(put-all)
(format t "~&~D charts, ~:[~D problem~:P~;no problems~]~%" (length *exhibits*) (zerop *problems*) *problems*)
(uiop:quit (if (zerop *problems*) 0 1))
