;;; nr-refs.el --- Referências (notas) e citações (inline e em bloco) -*- lexical-binding: t; -*-

;; Gerado por tangle de org/07-referencias-e-ontologia.org. Edite o .org, não este arquivo.

;;; Code:

(require 'nr-core)
(require 'nr-index)
(require 'org)
(require 'ol)
(require 'seq)
(require 'subr-x)

(defun nr/--ref-campo (nota campo)
  (plist-get (nr/nota-ref nota) campo))

(defun nr/ref-por-chave (chave)
  "Nota de tipo referencia cuja chave (nome do arquivo sem extensão) é CHAVE."
  (let ((n (nr/nota-por-chave chave)))
    (and n (equal (nr/nota-tipo n) "referencia") n)))

(defun nr/autor-por-chave (chave)
  "Nota de tipo autor cuja chave é CHAVE."
  (let ((n (nr/nota-por-chave chave)))
    (and n (equal (nr/nota-tipo n) "autor") n)))

(defun nr/--item-de-autor (item)
  "Nome (\"Sobrenome, Nome\") de um ITEM de #+REF_AUTOR:, link ou texto."
  (let ((item (string-trim item)))
    (if (string-match "\\`\\[\\[id:\\([^]:\n]+\\)\\(?:\\]\\[\\([^]]*\\)\\)?\\]\\]\\'" item)
        (let* ((id (nr/--limpar-id (match-string 1 item)))
               (desc (match-string 2 item))
               (n (nr/nota-por-id id)))
          (cond (n (nr/nota-titulo n))
                ((and desc (not (string-empty-p desc))) desc)
                (t id)))
      item)))

(defun nr/ref-autores (nota)
  "Lista de nomes (\"Sobrenome, Nome\") dos autores de NOTA (referencia)."
  (mapcar #'nr/--item-de-autor
          (split-string (or (nr/--ref-campo nota :autor) "") "[ \t]*;[ \t]*" t)))

(defun nr/ref-autor-ids (nota)
  "Ids de notas de autor linkados em #+REF_AUTOR: de NOTA."
  (let ((s (or (nr/--ref-campo nota :autor) "")) (pos 0) res)
    (while (string-match "\\[\\[id:\\([^]:\n]+\\)" s pos)
      (push (nr/--limpar-id (match-string 1 s)) res)
      (setq pos (match-end 0)))
    (nreverse res)))

(defun nr/--sobrenome (autor)
  (string-trim (car (split-string autor "," t))))

(defun nr/ref-autor-curto (nota)
  "\"Lang\", \"Lang e Pierce\" ou \"Lang et al.\"; nil sem autor."
  (let ((a (mapcar #'nr/--sobrenome (nr/ref-autores nota))))
    (pcase (length a)
      (0 nil)
      (1 (car a))
      (2 (format "%s e %s" (car a) (cadr a)))
      (_ (format "%s et al." (car a))))))

(defun nr/ref-curta (nota)
  "Forma curta para o texto: \"Lang (2002)\"; sem autor, o título."
  (let ((autor (or (nr/ref-autor-curto nota) (nr/nota-titulo nota)))
        (ano (nr/--ref-campo nota :ano)))
    (if ano (format "%s (%s)" autor ano) autor)))

(defun nr/--org-seguro (s)
  "S sem que _ e ^ virem sub/sobrescrito do Org (vira texto nos dois backends)."
  (and s (replace-regexp-in-string
          "[_^]"
          (lambda (m)
            (format "@@html:%s@@@@latex:%s@@" m
                    (if (equal m "_") "\\_" "\\textasciicircum{}")))
          s t t)))

(defun nr/--ponto (s)
  "S terminando em ponto (sem duplicar)."
  (if (string-suffix-p "." s) s (concat s ".")))

(defun nr/--autores-abnt (nota)
  (let ((a (nr/ref-autores nota)))
    (when a
      (nr/--org-seguro
       (concat
        (mapconcat (lambda (x)
                     (let* ((p (split-string x "," t)) (s (string-trim (car p)))
                            (resto (string-trim (string-join (cdr p) ","))))
                       (if (string-empty-p resto)
                           (upcase s)
                         (format "%s, %s" (upcase s) resto))))
                   (seq-take a 3) "; ")
        (if (> (length a) 3) " et al." ""))))))

(defun nr/--publicacao (local editora ano)
  (let ((corpo (string-join (delq nil (list (nr/--org-seguro editora) ano)) ", ")))
    (unless (string-empty-p corpo)
      (concat (and local (concat (nr/--org-seguro local) ": ")) corpo "."))))

(defun nr/--url-doi (doi)
  (if (string-match-p "\\`https?:" doi) doi (concat "https://doi.org/" doi)))

(defun nr/formatar-referencia (nota)
  "Referência de NOTA em texto Org (uma linha, estilo ABNT simplificado)."
  (let* ((tipo (or (nr/--ref-campo nota :tipo) "livro"))
         (c (lambda (k) (nr/--ref-campo nota k)))
         (cs (lambda (k) (nr/--org-seguro (nr/--ref-campo nota k))))
         (autor (nr/--autores-abnt nota))
         (titulo (nr/--org-seguro (nr/nota-titulo nota)))
         (ed (funcall c :edicao))
         (pub (nr/--publicacao (funcall c :local) (funcall c :editora) (funcall c :ano)))
         (doi (funcall c :doi)) (arxiv (funcall c :arxiv)) (url (funcall c :url))
         (partes
          (pcase tipo
            ("artigo"
             (list (and autor (nr/--ponto autor))
                   (concat titulo ".")
                   (concat (string-join
                            (delq nil (list (and (funcall c :periodico)
                                                 (format "/%s/" (funcall cs :periodico)))
                                            (and (funcall c :volume)
                                                 (format "v. %s" (funcall c :volume)))
                                            (and (funcall c :paginas)
                                                 (format "p. %s" (funcall c :paginas)))
                                            (funcall c :ano)))
                            ", ") ".")
                   (and doi (format "DOI: [[%s][%s]]." (nr/--url-doi doi) doi))
                   (and arxiv (format "arXiv: [[https://arxiv.org/abs/%s][%s]]." arxiv arxiv))))
            ("capitulo"
             (list (and autor (nr/--ponto autor))
                   (concat titulo ".")
                   (and (funcall c :obra) (format "In: /%s/." (funcall cs :obra)))
                   pub
                   (and (funcall c :paginas) (format "p. %s." (funcall c :paginas)))))
            ("web"
             (list (and autor (nr/--ponto autor))
                   (format "/%s/." titulo)
                   (and (funcall c :editora) (nr/--ponto (funcall cs :editora)))
                   (and (funcall c :ano) (concat (funcall c :ano) "."))
                   (and url (format "Disponível em: [[%s][%s]]." url url))
                   (and (funcall c :acesso) (format "Acesso em: %s." (funcall c :acesso)))))
            (_
             (list (and autor (nr/--ponto autor))
                   (format "/%s/." titulo)
                   (and ed (format "%s. ed." ed))
                   pub
                   (and doi (format "DOI: [[%s][%s]]." (nr/--url-doi doi) doi))
                   (and url (format "Disponível em: [[%s][%s]]." url url)))))))
    (string-join (delq nil partes) " ")))

(defun nr/formatar-localizador (params)
  "Texto como \"cap. 1.1, p. 1\" a partir de PARAMS (:cap :sec :par :pag)."
  (let (p)
    (when-let* ((x (plist-get params :cap))) (push (format "cap. %s" x) p))
    (when-let* ((x (plist-get params :sec))) (push (format "seç. %s" x) p))
    (when-let* ((x (plist-get params :par))) (push (format "§ %s" x) p))
    (when-let* ((x (plist-get params :pag)))
      (push (if (string-match-p "[-–,]" x)
                (format "pp. %s" (replace-regexp-in-string "-" "–" x))
              (format "p. %s" x))
            p))
    (string-join (nreverse p) ", ")))

(defun nr/--parse-params (texto)
  "Plist de \":chave valor\" em TEXTO. Valores com espaço vão entre aspas."
  (let ((pos 0) res)
    (while (string-match ":\\([a-z]+\\)[ \t]+\\(\"[^\"]*\"\\|[^ \t\"]+\\)" texto pos)
      (setq pos (match-end 0)
            res (plist-put res (intern (concat ":" (match-string 1 texto)))
                           (string-trim (match-string 2 texto) "\"" "\""))))
    res))

(defun nr/--latex-escape (s)
  (replace-regexp-in-string
   "[&%$#_{}~^\\\\]"
   (lambda (m) (pcase m
                 ("\\" "\\textbackslash{}") ("~" "\\textasciitilde{}")
                 ("^" "\\textasciicircum{}") (_ (concat "\\" m))))
   s t t))

(defun nr/--cita-partes (path)
  "(CHAVE . LOCALIZADOR) de \"chave::localizador\"."
  (let ((p (split-string path "::")))
    (cons (string-trim (car p))
          (let ((l (string-trim (string-join (cdr p) "::"))))
            (unless (string-empty-p l) l)))))

(defun nr/cita-exportar (path desc backend _info)
  (pcase-let* ((`(,chave . ,loc) (nr/--cita-partes path))
               (nota (nr/ref-por-chave chave))
               (url (and nota (nr/nota-publicavel nota) (nr/url nota)))
               (auto (if nota (nr/ref-curta nota) (format "[referência desconhecida: %s]" chave))))
    (cond
     ((org-export-derived-backend-p backend 'html)
      (let ((texto (or desc (nr/escapar-html auto))))
        (format "<cite class=\"cita\">%s%s</cite>"
                (if url (format "<a href=\"%s\">%s</a>" (nr/escapar-html url) texto) texto)
                (if loc (format ", %s" (nr/escapar-html loc)) ""))))
     ((org-export-derived-backend-p backend 'latex)
      (let ((texto (or desc (nr/--latex-escape auto))))
        (format "%s%s"
                (if url (format "\\href{%s%s}{%s}" nr/site-url url texto) texto)
                (if loc (format ", %s" (nr/--latex-escape loc)) ""))))
     (t (format "%s%s" (or desc auto) (if loc (format ", %s" loc) ""))))))

(defun nr/cita-seguir (path _arg)
  (let ((nota (or (nr/ref-por-chave (car (nr/--cita-partes path)))
                  (user-error "Referência desconhecida: %s" path))))
    (find-file (nr/nota-arquivo nota))))

(org-link-set-parameters "cita" :follow #'nr/cita-seguir :export #'nr/cita-exportar)

(defun nr/--fonte-citacao (params html)
  "Bloco export com a linha de fonte de uma citação com PARAMS."
  (let* ((chave (plist-get params :ref))
         (nota (and chave (nr/ref-por-chave chave)))
         (desconhecida (and chave (not nota)))
         (autor (if nota (nr/ref-autor-curto nota) (plist-get params :autor)))
         (obra (cond (nota (nr/nota-titulo nota))
                     (desconhecida (format "[referência desconhecida: %s]" chave))
                     (t (plist-get params :obra))))
         (ano (if nota (nr/--ref-campo nota :ano) (plist-get params :ano)))
         (loc (nr/formatar-localizador params))
         (url (and nota (nr/nota-publicavel nota) (nr/url nota)))
         (cauda (string-join (delq nil (list (and ano (format "(%s)" ano))
                                             (and (not (string-empty-p loc)) loc)))
                             ", ")))
    (if html
        (format "#+begin_export html\n<p class=\"fonte\">— %s%s%s</p>\n#+end_export"
                (if autor (concat (nr/escapar-html autor) ", ") "")
                (if obra
                    (format "<cite>%s</cite>"
                            (if url (format "<a href=\"%s\">%s</a>" (nr/escapar-html url)
                                            (nr/escapar-html obra))
                              (nr/escapar-html obra)))
                  "")
                (if (string-empty-p cauda) "" (concat " " (nr/escapar-html cauda))))
      (format "#+begin_export latex\n\\fonte{%s%s%s}\n#+end_export"
              (if autor (concat (nr/--latex-escape autor) ", ") "")
              (if obra (format "\\textit{%s}" (nr/--latex-escape obra)) "")
              (if (string-empty-p cauda) "" (concat " " (nr/--latex-escape cauda)))))))

(defun nr/--reescrever-citacoes (html)
  "Troca #+ATTR_CITA: + quote por um bloco `citacao' com a fonte. HTML: t ou nil."
  (save-excursion
    (goto-char (point-min))
    (let ((case-fold-search t))
      (while (re-search-forward "^[ \t]*#\\+attr_cita:[ \t]*\\(.*\\)$" nil t)
        (let ((ini (match-beginning 0))
              (params (nr/--parse-params (match-string 1))))
          (when (and (not (save-excursion
                            (goto-char ini)
                            (org-in-block-p '("src" "example" "export" "comment" "verse"))))
                     (save-excursion
                       (forward-line 1)
                       (looking-at-p "[ \t]*#\\+begin_quote\\b"))
                     (re-search-forward "^[ \t]*#\\+end_quote[ \t]*$" nil t))
            (goto-char (match-end 0))
            (insert "\n" (nr/--fonte-citacao params html) "\n#+end_citacao")
            (goto-char ini)
            (delete-region ini (line-end-position))
            (insert "#+begin_citacao"
                    (if (and html (plist-get params :lang))
                        (format "\n#+ATTR_HTML: :lang %s" (plist-get params :lang))
                      ""))))))))

(defun nr/--bloco-referencias (nota)
  "Org com a seção \"Referências\" das obras citadas em NOTA, ou nil."
  (when nota
    (let ((itens (sort (delq nil
                             (mapcar (lambda (ch)
                                       (when-let* ((r (nr/ref-por-chave ch)))
                                         (nr/formatar-referencia r)))
                                     (nr/nota-links-ref nota)))
                       (lambda (a b) (string< (downcase a) (downcase b))))))
      (when itens
        (concat "\n* Referências\n"
                (mapconcat (lambda (i) (concat "- " i)) itens "\n") "\n")))))

(defun nr/--escolher-referencia ()
  "Pergunta uma referência (título [chave]) e devolve a chave."
  (let* ((refs (seq-filter (lambda (n) (equal (nr/nota-tipo n) "referencia")) (nr/notas)))
         (_ (unless refs (user-error "Nenhuma nota de referência no vault")))
         (cands (mapcar (lambda (n) (cons (format "%s [%s]" (nr/ref-curta n) (nr/chave n))
                                          (nr/chave n)))
                        refs))
         (esc (completing-read "Referência: " cands nil t)))
    (cdr (assoc esc cands))))

;;;###autoload
(defun nr/inserir-cita (chave &optional localizador)
  "Insere [[cita:CHAVE::LOCALIZADOR]] no ponto."
  (interactive
   (let ((c (nr/--escolher-referencia)))
     (list c (let ((l (read-string "Localizador (ex.: p. 45; vazio = nenhum): ")))
               (unless (string-empty-p l) l)))))
  (insert (if localizador
              (format "[[cita:%s::%s]]" chave localizador)
            (format "[[cita:%s]]" chave))))

;;;###autoload
(defun nr/inserir-citacao (chave &optional pag)
  "Insere uma citação em bloco (ATTR_CITA + quote) da referência CHAVE."
  (interactive
   (let ((c (nr/--escolher-referencia)))
     (list c (let ((l (read-string "Página (vazio = nenhuma): ")))
               (unless (string-empty-p l) l)))))
  (insert (format "#+ATTR_CITA: :ref %s%s\n#+begin_quote\n\n#+end_quote\n"
                  chave (if pag (format " :pag %s" pag) "")))
  (forward-line -2))

(provide 'nr-refs)
;;; nr-refs.el ends here
