;;; nr-galeria.el --- Índice do site como galeria de cartões -*- lexical-binding: t; -*-

;; Gerado por tangle de org/06-previas-e-galeria.org. Edite o .org, não este arquivo.

;;; Code:

(require 'nr-core)
(require 'nr-index)
(require 'nr-previa)
(require 'nr-sinteses)
(require 'nr-relacionadas)

(defconst nr/tipos-de-nota-conhecidos
  '("definicao" "formalizacao" "realizacao"
    "sintese" "estudo" "conceito" "diario")
  "Tipos que aparecem em secções próprias do índice.
Qualquer outro tipo cai na secção \"Outras\".")

(defconst nr/sitemap-grupos
  '(("definicao"    . "Definições")
    ("formalizacao" . "Formalizações")
    ("realizacao"   . "Realizações")
    ("sintese"      . "Sínteses")
    ("estudo"       . "Estudos")
    ("conceito"     . "Conceitos")
    ("diario"       . "Diário")
    ;; (nil . ...) é a secção "Outras": tudo que não está acima.
    (nil            . "Outras"))
  "Grupos do índice do site. Car é o tipo (ou nil para \"Outras\").")

(defconst nr/rotulos-de-tipo
  '(("definicao" . "Definição") ("formalizacao" . "Formalização")
    ("realizacao" . "Realização") ("sintese" . "Síntese")
    ("estudo" . "Estudo") ("conceito" . "Conceito") ("diario" . "Diário"))
  "Rótulo singular de cada tipo, para os cartões.")

(defun nr/--rotulo-tipo (tipo)
  (or (cdr (assoc tipo nr/rotulos-de-tipo)) (capitalize tipo)))

(defun nr/--texto-plano (org)
  "ORG sem links nem marcas de ênfase, em uma linha."
  (let ((s (nr/--limpar-links-org (or org ""))))
    (setq s (replace-regexp-in-string
             "\\([*=~]\\)\\([^ \n*=~]\\(?:[^\n]*?[^ \n*=~]\\)?\\)\\1" "\\2" s))
    (string-trim (replace-regexp-in-string "[ \t\n]+" " " s))))

(defun nr/--resumo-do-card (nota)
  "Texto curto (≤ 170 caracteres) do cartão de NOTA."
  (let* ((d (nr/nota-desc nota))
         (org (or (and d (not (string-empty-p d)) d) (nr/--previa-org nota))))
    (truncate-string-to-width (nr/--texto-plano org) 170 nil nil "…")))

(defun nr/--tags-do-card (nota)
  (seq-remove (lambda (tg) (member tg nr/tags-genericas)) (nr/tags-visiveis nota)))

(defun nr/--card-html (nota)
  "HTML (uma linha) do cartão de NOTA."
  (let* ((tipo (nr/nota-tipo nota))
         (status (nr/nota-status nota))
         (tags (nr/--tags-do-card nota))
         (resumo (nr/--resumo-do-card nota))
         (busca (downcase (string-join (list (nr/nota-titulo nota) resumo
                                             (string-join tags " "))
                                       " "))))
    (format (concat "<article class=\"card tipo-%s\" data-tipo=\"%s\" data-tags=\"%s\""
                    " data-busca=\"%s\"><a class=\"card-link\" href=\"%s\">"
                    "<span class=\"card-topo\"><span class=\"card-tipo\">%s</span>%s</span>"
                    "<strong class=\"card-titulo\">%s</strong>%s"
                    "<span class=\"card-pe\"><span class=\"card-tags\">%s</span>"
                    "<time>%s</time></span></a></article>")
            (nr/escapar-html tipo) (nr/escapar-html tipo)
            (nr/escapar-html (string-join tags " "))
            (nr/escapar-html busca)
            (nr/escapar-html (nr/url nota))
            (nr/escapar-html (nr/--rotulo-tipo tipo))
            (if status
                (format "<span class=\"selo selo-%s\">%s</span>"
                        (if (member status '("semente" "crescendo" "madura")) status "outro")
                        (nr/escapar-html status))
              "")
            (nr/escapar-html (nr/nota-titulo nota))
            (if (string-empty-p resumo)
                ""
              (format "<span class=\"card-resumo\">%s</span>" (nr/escapar-html resumo)))
            (nr/escapar-html (mapconcat (lambda (tg) (concat "#" tg)) tags " "))
            (nr/escapar-html (nr/nota-data nota)))))

(defun nr/--chip-html (grupo valor rotulo n)
  (format "<button type=\"button\" class=\"chip\" data-grupo=\"%s\" data-valor=\"%s\" aria-pressed=\"false\">%s <small>%d</small></button>"
          grupo (nr/escapar-html valor) (nr/escapar-html rotulo) n))

(defconst nr/galeria-max-tags 12 "Quantas tags aparecem como filtro.")

(defun nr/--barra-html (notas)
  "HTML da barra de filtros (texto, tipos presentes e tags mais usadas)."
  (let (tipos tags)
    (dolist (g nr/sitemap-grupos)
      (when (car g)
        (let ((n (seq-count (lambda (x) (equal (nr/nota-tipo x) (car g))) notas)))
          (when (> n 0)
            (push (nr/--chip-html "tipo" (car g) (cdr g) n) tipos)))))
    (let (freq)
      (dolist (n notas)
        (dolist (tg (nr/--tags-do-card n))
          (cl-incf (alist-get tg freq 0 nil #'equal))))
      (setq freq (sort freq (lambda (a b) (or (> (cdr a) (cdr b))
                                              (and (= (cdr a) (cdr b))
                                                   (string< (car a) (car b)))))))
      (dolist (f (seq-take freq nr/galeria-max-tags))
        (push (nr/--chip-html "tag" (car f) (concat "#" (car f)) (cdr f)) tags)))
    (concat
     "<div class=\"galeria-barra\">\n"
     "<div class=\"galeria-busca\"><input id=\"filtro-notas\" type=\"search\""
     " placeholder=\"Filtrar por título, resumo ou tag\" aria-label=\"Filtrar notas\">"
     "<span class=\"galeria-contagem\" aria-live=\"polite\"></span></div>\n"
     "<div class=\"chips\" role=\"group\" aria-label=\"Tipo\">"
     (mapconcat #'identity (nreverse tipos) "") "</div>\n"
     "<div class=\"chips\" role=\"group\" aria-label=\"Tags\">"
     (mapconcat #'identity (nreverse tags) "") "</div>\n"
     "</div>\n")))

(defconst nr/busca-html
  (concat
   "#+begin_export html\n"
   "<link href=\"/pagefind/pagefind-ui.css\" rel=\"stylesheet\">\n"
   "<script src=\"/pagefind/pagefind-ui.js\"></script>\n"
   "<div id=\"search\"></div>\n"
   "<script>\n"
   "window.addEventListener('DOMContentLoaded', function () {\n"
   "  if (typeof PagefindUI === 'undefined') { return; }\n"
   "  new PagefindUI({\n"
   "    element: '#search',\n"
   "    showSubResults: true,\n"
   "    showImages: false,\n"
   "    translations: {\n"
   "      placeholder: 'Buscar no texto das notas',\n"
   "      zero_results: 'Nenhum resultado para [SEARCH_TERM]',\n"
   "      one_result: '[COUNT] resultado para [SEARCH_TERM]',\n"
   "      many_results: '[COUNT] resultados para [SEARCH_TERM]'\n"
   "    }\n"
   "  });\n"
   "});\n"
   "</script>\n"
   "#+end_export\n"))

(defun nr/--grupo-html (grupo notas)
  "Secção Org de GRUPO (tipo . rótulo) com os cartões das NOTAS desse tipo.
Devolve \"\" se o grupo está vazio."
  (let* ((tipo (car grupo))
         (itens (seq-filter
                 (lambda (n)
                   (if tipo
                       (equal (nr/nota-tipo n) tipo)
                     (not (member (nr/nota-tipo n) nr/tipos-de-nota-conhecidos))))
                 notas)))
    (if itens
        (concat "* " (cdr grupo) "\n"
                "#+begin_export html\n<div class=\"cards\">\n"
                (mapconcat #'nr/--card-html itens "\n")
                "\n</div>\n#+end_export\n\n")
      "")))

(defun nr/galeria-conteudo (titulo)
  "Conteúdo de index.org: busca, barra de filtros e um grupo de cartões por tipo."
  (let ((notas (nr/--ordenar-notas (nr/notas t) 'recentes)))
    (concat
     "#+TITLE: " titulo "\n"
     "#+NOTE_TYPE: indice\n"
     "#+OPTIONS: toc:nil num:nil\n"
     "#+HTML_HEAD: <link rel=\"stylesheet\" href=\"/css/galeria.css\">\n"
     "#+HTML_HEAD: <script defer src=\"/js/galeria.js\"></script>\n\n"
     nr/busca-html "\n"
     "#+begin_export html\n<div data-pagefind-ignore>\n"
     (nr/--barra-html notas)
     "#+end_export\n"
     (mapconcat (lambda (g) (nr/--grupo-html g notas)) nr/sitemap-grupos "")
     "#+begin_export html\n</div>\n#+end_export\n")))

(provide 'nr-galeria)
;;; nr-galeria.el ends here
