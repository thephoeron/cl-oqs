;;;; src/vectors.lisp

;;;; Copyright (c) 2027 the cl-oqs authors: Claude (Anthropic), author, and
;;;; "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-oqs/LICENSE for more information.

;;;; The loops of src/loops.lisp in vector code, which src/vector-code.lisp writes, and which of them this processor can run.

(in-package #:cl-oqs/matrices)

(defvar *vector-loops*
  (macrolet ((loops-of (name width fused)
               "The MAKE-LOOPS form for vectors of WIDTH, or NIL when this sb-simd lacks them."
               (when (%instruction width "-SAP-REF")
                 `(make-loops :name ,name
                              :sparse-rows ,(%sparse-rows width fused)
                              :dense-rows ,(%dense-rows width fused)
                              :real-rows ,(%real-rows width fused)
                              :slices ,(%slices width fused)
                              :sum ,(%sum width fused)
                              :products ,(%products width fused)
                              :turn ,(%turn width fused)
                              :errors ,(%errors width)))))
    (list (list '("AVX512F") nil (loops-of :avx-512 8 nil))
          (list '("AVX2") nil (loops-of :avx2 4 nil))
          (list '("AVX512F" "FMA") t (loops-of :fused-avx-512 8 t))
          (list '("AVX2" "FMA") t (loops-of :fused-avx2 4 t))))
  "For each form, the fastest first: the names of the sets of instructions that it needs, whether it has a fused multiply-add, and its
LOOPS, or NIL.")

(defun %processor-has-p (name)
  "True when this processor, and the operating system, have the set of instructions NAME."
  (let ((package (find-package "SB-SIMD-INTERNALS")))
    (when package
      (flet ((call (name &rest arguments) (apply (find-symbol name package) arguments)))
        (call "INSTRUCTION-SET-AVAILABLE-P" (call "FIND-INSTRUCTION-SET" (intern name :keyword)))))))

(defun find-vector-loops ()
  "Set *LOOPS-HERE* and *FUSED-LOOPS-HERE* to what this processor can run."
  (flet ((those (fused)
           (loop for (needs kind loops) in *vector-loops*
                 when (and loops (eq fused kind) (every #'%processor-has-p needs))
                   collect loops)))
    (setf *loops-here* (append (those nil) (list *plain-loops*))
          *fused-loops-here* (those t))))

(find-vector-loops)

;; a saved image may start on another processor
(pushnew 'find-vector-loops sb-ext:*init-hooks*)
