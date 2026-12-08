;;; concerto-ts-mode.el --- Tree-sitter major mode for Concerto CTO -*- lexical-binding: t; -*-

;; Copyright 2026 Accord Project Contributors

;; Author: Accord Project Contributors
;; Maintainer: Accord Project Contributors
;; SPDX-License-Identifier: Apache-2.0
;; Version: 0.1.0
;; Package-Requires: ((emacs "29.1"))
;; Keywords: languages
;; URL: https://github.com/accordproject/concerto-tree-sitter

;;; Commentary:

;; Major mode for editing Concerto CTO files using Emacs 29+'s built-in
;; tree-sitter support.  It provides font-lock, Imenu, indentation,
;; defun navigation and comment handling for `//' and `/* */'.
;;
;; The Concerto grammar must be installed first:
;;
;;   M-x concerto-ts-mode-install-grammar
;;
;; Emacs 29 and 30 load grammars built with tree-sitter ABI 14 or lower.
;; If the grammar fails to load, rebuild it with:
;;
;;   tree-sitter generate --abi 14

;;; Code:

(require 'treesit)

(defgroup concerto-ts nil
  "Tree-sitter support for the Concerto CTO language."
  :group 'languages
  :prefix "concerto-ts-")

(defcustom concerto-ts-mode-indent-offset 2
  "Number of spaces used for indentation in `concerto-ts-mode'."
  :type 'integer
  :safe 'integerp
  :group 'concerto-ts)

(defconst concerto-ts-mode--grammar-recipe
  '(concerto "https://github.com/accordproject/concerto-tree-sitter")
  "Recipe for `treesit-install-language-grammar' to fetch the Concerto grammar.")

;;;###autoload
(defun concerto-ts-mode-install-grammar ()
  "Download and compile the Concerto tree-sitter grammar."
  (interactive)
  (let ((treesit-language-source-alist
         (if (assq 'concerto treesit-language-source-alist)
             treesit-language-source-alist
           (cons concerto-ts-mode--grammar-recipe
                 treesit-language-source-alist))))
    (treesit-install-language-grammar 'concerto)))

(defvar concerto-ts-mode--syntax-table
  (let ((table (make-syntax-table)))
    ;; Comments: // line comments and /* block comments */.
    (modify-syntax-entry ?/ ". 124b" table)
    (modify-syntax-entry ?* ". 23" table)
    (modify-syntax-entry ?\n "> b" table)
    ;; Strings may use double or single quotes.
    (modify-syntax-entry ?\" "\"" table)
    (modify-syntax-entry ?' "\"" table)
    (modify-syntax-entry ?\\ "\\" table)
    ;; Identifiers may contain `_' and `$'.
    (modify-syntax-entry ?_ "_" table)
    (modify-syntax-entry ?$ "_" table)
    table)
  "Syntax table for `concerto-ts-mode'.")

(defvar concerto-ts-mode--font-lock-settings
  (treesit-font-lock-rules
   :language 'concerto
   :feature 'comment
   '([(line_comment) (block_comment)] @font-lock-comment-face)

   :language 'concerto
   :feature 'string
   '((string_literal) @font-lock-string-face
     (escape_sequence) @font-lock-escape-face
     (regex_literal) @font-lock-regexp-face
     (uri) @font-lock-string-face)

   :language 'concerto
   :feature 'keyword
   '(["abstract" "as" "asset" "by" "concept" "concerto" "default"
      "enum" "event" "extends" "from" "identified" "import" "length"
      "map" "namespace" "optional" "participant" "range" "regex"
      "scalar" "transaction" "version"]
     @font-lock-keyword-face)

   :language 'concerto
   :feature 'type
   '(["Boolean" "DateTime" "Double" "Integer" "Long" "String"]
     @font-lock-builtin-face
     (primitive_type) @font-lock-builtin-face
     (concept_declaration name: (type_identifier) @font-lock-type-face)
     (asset_declaration name: (type_identifier) @font-lock-type-face)
     (participant_declaration name: (type_identifier) @font-lock-type-face)
     (transaction_declaration name: (type_identifier) @font-lock-type-face)
     (event_declaration name: (type_identifier) @font-lock-type-face)
     (enum_declaration name: (type_identifier) @font-lock-type-face)
     (scalar_declaration name: (type_identifier) @font-lock-type-face)
     (map_declaration name: (type_identifier) @font-lock-type-face)
     (extends_clause (type_identifier) @font-lock-type-face)
     (object_field type: (type_identifier) @font-lock-type-face)
     (relationship_field type: (type_identifier) @font-lock-type-face)
     (map_key_type type: (type_identifier) @font-lock-type-face)
     (map_value_property type: (type_identifier) @font-lock-type-face)
     (map_value_relationship type: (type_identifier) @font-lock-type-face)
     (decorator_identifier_ref (type_identifier) @font-lock-type-face)
     (import_single type: (identifier) @font-lock-type-face)
     (type_list_item (identifier) @font-lock-type-face)
     (aliased_type
      original: (identifier) @font-lock-type-face
      alias: (identifier) @font-lock-type-face))

   :language 'concerto
   :feature 'constant
   '((boolean_literal) @font-lock-constant-face
     (namespace_path) @font-lock-constant-face
     (import_path) @font-lock-constant-face)

   :language 'concerto
   :feature 'property
   '((string_field name: (identifier) @font-lock-property-name-face)
     (boolean_field name: (identifier) @font-lock-property-name-face)
     (datetime_field name: (identifier) @font-lock-property-name-face)
     (integer_field name: (identifier) @font-lock-property-name-face)
     (long_field name: (identifier) @font-lock-property-name-face)
     (double_field name: (identifier) @font-lock-property-name-face)
     (object_field name: (identifier) @font-lock-property-name-face)
     (relationship_field name: (identifier) @font-lock-property-name-face)
     (enum_property name: (identifier) @font-lock-property-name-face)
     (identified_by field: (identifier) @font-lock-property-name-face))

   :language 'concerto
   :feature 'decorator
   '((decorator "@" @font-lock-preprocessor-face
                name: (identifier) @font-lock-preprocessor-face))

   :language 'concerto
   :feature 'number
   '((signed_integer) @font-lock-number-face
     (signed_real) @font-lock-number-face
     (signed_number) @font-lock-number-face))
  "Tree-sitter font-lock settings for `concerto-ts-mode'.")

(defconst concerto-ts-mode--member-regexp
  (rx (or "_field" "enum_property" "map_key_type"
          "map_value_property" "map_value_relationship")
      eos)
  "Regexp matching members that can start with a decorator on its own line.")

(defvar concerto-ts-mode--indent-rules
  `((concerto
     ;; Continuation lines of a multi-line block comment keep their indent.
     ((parent-is "block_comment") no-indent 0)
     ;; Top level: namespace, imports and declarations start at column 0.
     ((parent-is "source_file") column-0 0)
     ((parent-is "import_list") column-0 0)
     ((parent-is "declaration_list") column-0 0)
     ;; Closing delimiters line up with the line that opened them.
     ((node-is "}") parent-bol 0)
     ((node-is ")") parent-bol 0)
     ;; Bodies and multi-line decorator arguments.
     ((parent-is "class_body") parent-bol concerto-ts-mode-indent-offset)
     ((parent-is "enum_body") parent-bol concerto-ts-mode-indent-offset)
     ((parent-is "map_body") parent-bol concerto-ts-mode-indent-offset)
     ((parent-is "decorator_arguments") parent-bol concerto-ts-mode-indent-offset)
     ((parent-is "decorator_arg_list") parent-bol concerto-ts-mode-indent-offset)
     ;; `o Type name' on the line after a decorator belongs to the same member.
     ((parent-is ,concerto-ts-mode--member-regexp) parent-bol 0)
     ;; Fallback, e.g. for blank lines in unexpected places.
     (no-node parent-bol 0)))
  "Tree-sitter indentation rules for `concerto-ts-mode'.")

(defun concerto-ts-mode--defun-name (node)
  "Return the declared name of the declaration NODE, or nil."
  (when-let* ((name (treesit-node-child-by-field-name node "name")))
    (treesit-node-text name t)))

(defconst concerto-ts-mode--defun-regexp
  (rx bos (or "concept" "asset" "participant" "transaction"
              "event" "enum" "scalar" "map")
      "_declaration" eos)
  "Regexp matching node types that count as defuns.")

(defvar concerto-ts-mode--imenu-settings
  `(("Concept" "\\`concept_declaration\\'" nil concerto-ts-mode--defun-name)
    ("Asset" "\\`asset_declaration\\'" nil concerto-ts-mode--defun-name)
    ("Participant" "\\`participant_declaration\\'" nil concerto-ts-mode--defun-name)
    ("Transaction" "\\`transaction_declaration\\'" nil concerto-ts-mode--defun-name)
    ("Event" "\\`event_declaration\\'" nil concerto-ts-mode--defun-name)
    ("Enum" "\\`enum_declaration\\'" nil concerto-ts-mode--defun-name)
    ("Scalar" "\\`scalar_declaration\\'" nil concerto-ts-mode--defun-name)
    ("Map" "\\`map_declaration\\'" nil concerto-ts-mode--defun-name))
  "Tree-sitter Imenu settings for `concerto-ts-mode'.")

;;;###autoload
(define-derived-mode concerto-ts-mode prog-mode "Concerto"
  "Major mode for editing Concerto CTO files, using tree-sitter."
  :syntax-table concerto-ts-mode--syntax-table
  ;; Comment handling works without the grammar, so set it up first.
  (setq-local comment-start "// ")
  (setq-local comment-end "")
  (setq-local comment-start-skip "\\(?://+\\|/\\*+\\)\\s *")
  (setq-local block-comment-start "/* ")
  (setq-local block-comment-end " */")
  (setq-local electric-indent-chars
              (append "{}()" electric-indent-chars))
  ;; `treesit-ready-p' warns when the grammar is missing; the buffer then
  ;; stays usable as a plain `prog-mode' buffer.
  (when (treesit-ready-p 'concerto)
    (treesit-parser-create 'concerto)
    (setq-local treesit-font-lock-settings concerto-ts-mode--font-lock-settings)
    (setq-local treesit-font-lock-feature-list
                '((comment string)
                  (keyword type)
                  (constant property decorator number)
                  ()))
    (setq-local treesit-simple-indent-rules concerto-ts-mode--indent-rules)
    (setq-local treesit-defun-type-regexp concerto-ts-mode--defun-regexp)
    (setq-local treesit-defun-name-function #'concerto-ts-mode--defun-name)
    (setq-local treesit-simple-imenu-settings concerto-ts-mode--imenu-settings)
    (treesit-major-mode-setup)))

;;;###autoload
(add-to-list 'auto-mode-alist '("\\.cto\\'" . concerto-ts-mode))

(provide 'concerto-ts-mode)

;;; concerto-ts-mode.el ends here
