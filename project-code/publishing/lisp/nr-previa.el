;;; nr-previa.el --- Prévias (hover) e acesso a campos de notas -*- lexical-binding: t; -*-

;; Gerado por tangle de org/06-previas-e-galeria.org. Edite o .org, não este arquivo.

;;; Code:

(require 'nr-core)
(require 'nr-index)
(require 'nr-export)
(require 'nr-refs)
(require 'json)

(defun nr/--com-arquivo-limpo (arquivo fn)
  "Chama FN num buffer com o conteúdo de ARQUIVO, sem blocos src/example/..."
  (with-temp-buffer
    (let ((coding-system-for-read 'utf-8))
      (insert-file-contents arquivo))
    (nr/--remover-blocos)
    (goto-char (point-min))
    (funcall fn)))

(defun nr/--bloco-definicao (arquivo)
  "Texto do primeiro bloco #+begin_definicao de ARQUIVO, ou nil."
  (nr/--com-arquivo-limpo
   arquivo
   (lambda ()
     (let ((case-fold-search t))
       (when (re-search-forward
              "^[ \t]*#\\+begin_definicao\\b[^\n]*\n\\(\\(?:.*\n\\)*?\\)[ \t]*#\\+end_definicao\\b"
              nil t)
         (let ((s (string-trim (match-string 1))))
           (unless (string-empty-p s) s)))))))

(defun nr/--primeiro-paragrafo (arquivo)
  "Primeiro parágrafo de texto corrido de ARQUIVO (numa linha só), ou nil.
Ignora drawers, palavras-chave, títulos e tabelas."
  (nr/--com-arquivo-limpo
   arquivo
   (lambda ()
     (let (linhas)
       (catch 'fim
         (while (not (eobp))
           (let ((l (buffer-substring-no-properties
                     (line-beginning-position) (line-end-position))))
             (cond
              ((string-match-p "\\`[ \t]*\\(?:#\\|:[A-Za-z_]*:\\|\\*+ \\||\\)" l)
               (when linhas (throw 'fim nil)))
              ((string-blank-p l)
               (when linhas (throw 'fim nil)))
              (t (push (string-trim l) linhas))))
           (forward-line 1)))
       (when linhas (string-join (nreverse linhas) " "))))))

(defun nr/--previa-org (nota)
  "Texto Org da prévia de NOTA: definição, senão descrição, senão 1º parágrafo.
Numa referência, a prévia é a própria referência formatada."
  (or (and (equal (nr/nota-tipo nota) "referencia") (nr/formatar-referencia nota))
      (nr/--bloco-definicao (nr/nota-arquivo nota))
      (let ((d (nr/nota-desc nota)))
        (and d (not (string-empty-p d)) d))
      (nr/--primeiro-paragrafo (nr/nota-arquivo nota))))

(defun nr/--limpar-links-org (texto)
  "TEXTO sem sintaxe de link Org: [[x][desc]] vira desc; [[x]] some."
  (let ((s (replace-regexp-in-string "\\[\\[[^]]*\\]\\[\\([^]]*\\)\\]\\]" "\\1" texto)))
    (replace-regexp-in-string "\\[\\[[^]]*\\]\\]" "" s)))

(defun nr/--org-para-html (org)
  "HTML (sem <html>/<body>) do trecho ORG; texto escapado se o export falhar."
  (let ((nr/--sem-pre-export t))
    (condition-case nil
        (string-trim
         (org-export-string-as (nr/--limpar-links-org org) 'html t
                               '(:with-toc nil :section-numbers nil)))
      (error (concat "<p>" (nr/escapar-html org) "</p>")))))

(defun nr/definicao (id)
  "Texto Org do bloco de definição da nota de ID, ou nil."
  (when-let* ((n (nr/nota-por-id id)))
    (nr/--bloco-definicao (nr/nota-arquivo n))))

(defun nr/campo (id campo)
  "Valor de CAMPO da nota de ID, ou nil se a nota não existe.
CAMPO: :titulo :tipo :status :desc :url :definicao :previa :html."
  (when-let* ((n (nr/nota-por-id id)))
    (pcase campo
      (:titulo (nr/nota-titulo n))
      (:tipo (nr/nota-tipo n))
      (:status (nr/nota-status n))
      (:desc (nr/nota-desc n))
      (:url (nr/url n))
      (:definicao (nr/--bloco-definicao (nr/nota-arquivo n)))
      (:previa (nr/--previa-org n))
      (:html (when-let* ((p (nr/--previa-org n))) (nr/--org-para-html p)))
      (_ (error "Campo desconhecido: %S" campo)))))

(defun nr/previa-dados ()
  "Alist URL → dados de prévia, das notas publicáveis (menos o diário)."
  (let (res)
    (dolist (n (nr/notas t))
      (unless (equal (nr/nota-tipo n) "diario")
        (when-let* ((org (nr/--previa-org n)))
          (push (cons (nr/url n)
                      `((titulo . ,(nr/nota-titulo n))
                        (tipo . ,(nr/nota-tipo n))
                        (status . ,(or (nr/nota-status n) ""))
                        (html . ,(nr/--org-para-html org))))
                res))))
    (nreverse res)))

(defun nr/gerar-previas (&optional destino)
  "Escreve previas.json em DESTINO (padrão: raiz do site gerado)."
  (interactive)
  (let ((destino (or destino (expand-file-name "previas.json" nr/saida)))
        (dados (nr/previa-dados))
        (json-encoding-pretty-print nil))
    (make-directory (file-name-directory destino) t)
    (with-temp-file destino
      (set-buffer-file-coding-system 'utf-8-unix)
      (insert (if dados (json-encode dados) "{}")))
    (message "Prévias: %d → %s" (length dados) destino)
    destino))

(provide 'nr-previa)
;;; nr-previa.el ends here
