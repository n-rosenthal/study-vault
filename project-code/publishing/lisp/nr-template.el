;;; nr-template.el --- Cabeçalhos e notas novas por tipo -*- lexical-binding: t; -*-

;; Gerado por tangle de org/05-extras.org. Edite o .org, não este arquivo.

;;; Code:

(require 'nr-core)
(require 'org-id)
(require 'ucs-normalize)
(require 'nr-diario)
(require 'nr-refs)

(defconst nr/modelos
  '(("conceito"     :status t   :corpo nr/--corpo-conceito)
    ("definicao"    :status t   :corpo nr/--corpo-definicao    :rel ("CONCEITO" "FONTE"))
    ("formalizacao" :status t   :corpo nr/--corpo-formalizacao :rel ("CONCEITO"))
    ("realizacao"   :status t   :corpo nr/--corpo-realizacao   :rel ("CONCEITO"))
    ("estudo"       :status t   :corpo nr/--corpo-estudo)
    ("sintese"      :status t   :corpo nr/--corpo-sintese)
    ("referencia"   :status nil :corpo nr/--corpo-referencia   :ref t)
    ("autor"        :status nil :corpo nr/--corpo-autor)
    ("diario"       :status nil :corpo nr/--corpo-diario))
  "Modelos por #+NOTE_TYPE:: :status, :corpo e cabeçalhos de relação.
O diretório vem de `nr/ontologia'. :rel lista cabeçalhos em branco
(#+CONCEITO:, #+FONTE:); :ref acrescenta os #+REF_*:.")

(defun nr/--corpo-conceito (_tags)
  (concat "* Definição\n\n* Intuição\n\n"
          "* Facetas\n#+BEGIN: facetas-do-conceito\n#+END:\n\n"
          "* Exemplos\n\n* Veja também\n"))

(defun nr/--corpo-referencia (_tags)
  (concat "* Resumo\n\n* Pontos úteis\n\n* Citações\n"))

(defun nr/--corpo-autor (_tags)
  (concat "* Sobre\n\n* Obras\n#+BEGIN: obras-do-autor\n#+END:\n"))

(defun nr/--corpo-definicao (_tags)
  (concat "#+begin_definicao\nEscreva aqui o enunciado em uma ou duas frases: "
          "é o texto que aparece ao passar o mouse sobre o nome.\n#+end_definicao\n\n"
          "* Notação\n\n* Exemplos\n\n* Veja também\n"))

(defun nr/--corpo-formalizacao (_tags)
  (concat "* Enunciado formal\n\n* Construção ou prova\n\n"
          "* Correspondência com a definição\n"))

(defun nr/--corpo-realizacao (_tags)
  (concat "* Implementação\n\n* Como executar\n\n"
          "* Correspondência com a definição\n"))

(defun nr/--corpo-estudo (_tags)
  (concat "* Ideia central\n\n* Detalhes\n\n* Exemplos\n\n* Perguntas em aberto\n"))

(defun nr/--corpo-sintese (tags)
  (let ((tag (or (car (remove nr/tag-publicar tags)) "TAG")))
    (concat "* Notas de estudo\n"
            (format "#+BEGIN: notas-por-tag :tag \"%s\" :tipo \"estudo\" :resumo t\n" tag)
            "#+END:\n\n"
            "* Relacionadas\n"
            "#+BEGIN: notas-relacionadas :limite 5\n"
            "#+END:\n")))

(defun nr/--corpo-diario (_tags) "")

(defun nr/--valor-relacao (chave plist)
  "Valor inicial do cabeçalho de relação CHAVE (CONCEITO ou FONTE) em PLIST."
  (pcase chave
    ("CONCEITO" (if-let* ((c (plist-get plist :conceito))) (format "[[id:%s]]" c) ""))
    ("FONTE" (or (plist-get plist :fonte) ""))
    (_ "")))

(defun nr/--campos-ref-texto (ref)
  "Linhas #+REF_*: para o plist REF (os campos básicos saem mesmo em branco)."
  (let ((chaves (delete-dups (append '(:tipo :autor :ano :editora :local)
                                     (cl-loop for (k _v) on ref by #'cddr collect k)))))
    (mapconcat (lambda (k)
                 (format "#+REF_%s: %s\n" (upcase (substring (symbol-name k) 1))
                         (or (plist-get ref k) "")))
               chaves "")))

(defun nr/cabecalho (tipo titulo &rest plist)
  "Texto do cabeçalho de uma nota de TIPO com TITULO.
PLIST aceita :tags (lista), :descricao, :status, :data (AAAA-MM-DD), :id,
:publicar (non-nil adiciona a tag de publicação), :conceito (id do conceito de
uma faceta), :fonte (chave da referência de uma definição) e :ref (plist dos
#+REF_*:, em notas de referência)."
  (let* ((cfg (cdr (or (assoc tipo nr/modelos)
                       (error "Tipo de nota desconhecido: %s" tipo))))
         (tags (delete-dups
                (append (plist-get plist :tags)
                        (unless (equal tipo "diario") (list tipo))
                        (and (plist-get plist :publicar) (list nr/tag-publicar)))))
         (id (or (plist-get plist :id) (org-id-uuid)))
         (data (or (plist-get plist :data) (format-time-string "%Y-%m-%d")))
         (status (or (plist-get plist :status) "semente")))
    (concat ":PROPERTIES:\n"
            (format ":ID:       %s\n" id)
            ":END:\n"
            (format "#+TITLE: %s\n" titulo)
            (format "#+DATE: [%s]\n" (format-time-string
                                      "%Y-%m-%d %a"
                                      (date-to-time (concat data " 12:00:00"))))
            (format "#+DESCRIPTION: %s\n" (or (plist-get plist :descricao) ""))
            (if (plist-get cfg :status) (format "#+STATUS: %s\n" status) "")
            (format "#+NOTE_TYPE: %s\n" tipo)
            (if tags (format "#+FILETAGS: :%s:\n" (string-join tags ":")) "")
            (mapconcat (lambda (k) (format "#+%s: %s\n" k (nr/--valor-relacao k plist)))
                       (plist-get cfg :rel) "")
            (if (plist-get cfg :ref) (nr/--campos-ref-texto (plist-get plist :ref)) "")
            "\n")))

(defun nr/--slug (texto)
  "TEXTO em minúsculas, sem acentos, com hífens (slug de arquivo)."
  (let* ((s (ucs-normalize-NFD-string (downcase texto)))
         (s (replace-regexp-in-string "[\u0300-\u036f]" "" s))
         (s (replace-regexp-in-string "[^a-z0-9]+" "-" s)))
    (string-trim s "-" "-")))

(defun nr/criar-nota (tipo titulo &rest plist)
  "Cria o arquivo de uma nota nova e devolve o caminho. PLIST: `nr/cabecalho'.
PLIST também aceita :base, o nome do arquivo sem extensão (a chave, em notas de
referência e autor); sem ele, o título vira o nome."
  (let* ((cfg (cdr (assoc tipo nr/modelos)))
         (dir (if (equal tipo "diario")
                  nr/diario-dir
                (expand-file-name (or (nr/--tipo-prop tipo :dir)
                                      (user-error "Tipo sem diretório na ontologia: %s" tipo))
                                  nr/vault)))
         (base (cond ((equal tipo "diario")
                      (or (plist-get plist :data) (format-time-string "%Y-%m-%d")))
                     ((plist-get plist :base) (nr/--slug (plist-get plist :base)))
                     (t (nr/--slug titulo))))
         (arq (expand-file-name (concat base ".org") dir)))
    (when (string-empty-p base) (user-error "Título inválido: %S" titulo))
    (when (file-exists-p arq) (user-error "Já existe: %s" arq))
    (make-directory dir t)
    (with-temp-file arq
      (set-buffer-file-coding-system 'utf-8-unix)
      (insert (apply #'nr/cabecalho tipo titulo plist)
              (funcall (plist-get cfg :corpo) (plist-get plist :tags))))
    arq))

(defun nr/id-semantico (dominio conceito sufixo)
  "Id no formato dominio--conceito--sufixo (ex.: algebra--set--def)."
  (format "%s--%s--%s" (nr/--slug dominio) (nr/--slug conceito) sufixo))

;;;###autoload
(defun nr/nova-nota (tipo titulo tags publicar &optional id)
  "Cria uma nota nova (e a abre). Sem confirmação explícita, ela fica privada.
ID opcional (ex.: \"algebra--set--def\"); sem ele, um UUID."
  (interactive
   (let* ((tipo (completing-read "Tipo: " (mapcar #'car nr/modelos) nil t nil nil "estudo"))
          (titulo (read-string "Título: "))
          (tags (split-string (read-string "Tags (separadas por espaço): ") " " t))
          (publicar (y-or-n-p "Publicar no site? "))
          (id (when (member tipo nr/tipos-conceituais)
                (let ((s (read-string "Id semântico (vazio = UUID): ")))
                  (unless (string-empty-p s) s)))))
     (list tipo titulo tags publicar id)))
  (find-file (nr/criar-nota tipo titulo :tags tags :publicar publicar :id id)))

;;;###autoload
(defun nr/nova-nota-estudo (titulo &optional tags)
  "Cria uma nota de estudo privada com TITULO e a abre.
Com prefixo (\\[universal-argument]) pergunta também se ela é publicada."
  (interactive
   (list (read-string "Título: ")
         (split-string (read-string "Tags (espaço): ") " " t)))
  (find-file (nr/criar-nota "estudo" titulo :tags tags
                            :publicar (and current-prefix-arg
                                           (y-or-n-p "Publicar no site? ")))))

;;;###autoload
(defun nr/nova-nota-conceito (titulo &optional tags)
  "Cria uma nota de conceito privada com TITULO e a abre.
Com prefixo (\\[universal-argument]) pergunta também se ela é publicada."
  (interactive
   (list (read-string "Título: ")
         (split-string (read-string "Tags (espaço): ") " " t)))
  (find-file (nr/criar-nota "conceito" titulo :tags tags
                            :publicar (and current-prefix-arg
                                           (y-or-n-p "Publicar no site? ")))))

(defun nr/--chave-sugerida (autor ano titulo)
  "Chave no formato sobrenome-ano-palavra (ex.: pierce-2002-types)."
  (let* ((primeiro (car (split-string (or autor "") ";" t)))
         (sobrenome (and primeiro (car (split-string primeiro "," t))))
         (palavra (seq-find (lambda (p) (> (length p) 3))
                            (split-string (nr/--slug titulo) "-" t))))
    (string-join (delq nil (list (and sobrenome (nr/--slug sobrenome))
                                 (and ano (not (string-empty-p ano)) ano)
                                 palavra))
                 "-")))

;;;###autoload
(defun nr/nova-referencia (titulo tipo autor ano chave)
  "Cria uma nota de referência (privada) e a abre."
  (interactive
   (let* ((titulo (read-string "Título da obra: "))
          (tipo (completing-read "Tipo: " '("livro" "artigo" "capitulo" "web") nil t nil nil "livro"))
          (autor (read-string "Autor(es) (Sobrenome, Nome; ...): "))
          (ano (read-string "Ano: "))
          (chave (read-string "Chave: " (nr/--chave-sugerida autor ano titulo))))
     (list titulo tipo autor ano chave)))
  (find-file (nr/criar-nota "referencia" titulo :base chave :tags '("referencia")
                            :ref (list :tipo tipo :autor autor :ano ano))))

;;;###autoload
(defun nr/nova-autor (nome)
  "Cria uma nota de autor (NOME = \"Sobrenome, Nome\") e a abre."
  (interactive "sNome (Sobrenome, Nome): ")
  (find-file (nr/criar-nota "autor" nome :tags '("autor"))))

;;;###autoload
(defun nr/nova-faceta (tipo titulo &optional conceito-id publicar)
  "Cria uma definição, formalização ou realização ligada a um conceito.
No buffer de um conceito usa-o; senão pergunta qual. Com prefixo, pergunta
se publica. O título padrão é \"CONCEITO (faceta)\"."
  (interactive
   (let* ((atual (and (buffer-file-name) (nr/nota-por-arquivo (buffer-file-name))))
          (conceito (if (and atual (equal (nr/nota-tipo atual) "conceito"))
                        atual
                      (let* ((cs (seq-filter (lambda (n) (equal (nr/nota-tipo n) "conceito"))
                                             (nr/notas)))
                             (cands (mapcar (lambda (n) (cons (nr/nota-titulo n) n)) cs)))
                        (unless cands (user-error "Nenhum conceito no vault"))
                        (cdr (assoc (completing-read "Conceito: " cands nil t) cands)))))
          (tipo (completing-read "Faceta: " nr/tipos-conceituais nil t))
          (titulo (read-string "Título: "
                               (format "%s (%s)" (nr/nota-titulo conceito)
                                       (downcase (nr/--tipo-prop tipo :rotulo))))))
     (list tipo titulo (nr/nota-id conceito)
           (and current-prefix-arg (y-or-n-p "Publicar no site? ")))))
  (unless (member tipo nr/tipos-conceituais)
    (user-error "Faceta inválida: %s" tipo))
  (find-file (nr/criar-nota tipo titulo :conceito conceito-id :publicar publicar)))

(defun nr/--entrada-diario (&optional titulo data)
  "Texto de uma entrada nova do diário; :CREATED: é DATA (padrão hoje) + hora."
  (format "* %s%s\n:PROPERTIES:\n:CREATED:  %s\n:END:\n\n"
          (format-time-string "%H:%M")
          (if (and titulo (not (string-empty-p titulo))) (concat " — " titulo) "")
          (format-time-string
           "[%Y-%m-%d %a %H:%M]"
           (date-to-time (concat (or data (format-time-string "%Y-%m-%d"))
                                 (format-time-string " %H:%M:%S"))))))

;;;###autoload
(defun nr/nova-nota-diario (&optional data titulo)
  "Abre o diário do dia DATA (AAAA-MM-DD; padrão hoje) e inicia uma entrada.
O arquivo é `nr/diario-dir'/AAAA-MM-DD.org; se já existe, só acrescenta
uma entrada com a hora atual. Com prefixo, pergunta a data."
  (interactive
   (list (when current-prefix-arg (org-read-date nil nil nil "Data: "))
         (read-string "Título da entrada (opcional): ")))
  (let* ((data (or data (format-time-string "%Y-%m-%d")))
         (arq (expand-file-name (concat data ".org") nr/diario-dir)))
    (unless (file-exists-p arq)
      (nr/criar-nota "diario" data :data data))
    (find-file arq)
    (goto-char (point-max))
    (unless (bolp) (insert "\n"))
    (insert (nr/--entrada-diario titulo data))
    (save-buffer)))

;;;; Atalhos e org-capture

(defvar nr/mapa-nova (make-sparse-keymap) "Atalhos para criar notas.")
(define-key nr/mapa-nova (kbd "e") #'nr/nova-nota-estudo)
(define-key nr/mapa-nova (kbd "d") #'nr/nova-nota-diario)
(define-key nr/mapa-nova (kbd "n") #'nr/nova-nota)
(define-key nr/mapa-nova (kbd "c") #'nr/nova-nota-conceito)
(define-key nr/mapa-nova (kbd "f") #'nr/nova-faceta)
(define-key nr/mapa-nova (kbd "r") #'nr/nova-referencia)
(define-key nr/mapa-nova (kbd "a") #'nr/nova-autor)
(define-key nr/mapa-nova (kbd "i") #'nr/inserir-cita)
(define-key nr/mapa-nova (kbd "b") #'nr/inserir-citacao)

(defun nr/instalar-atalhos (&optional prefixo)
  "Liga PREFIXO (padrão \"C-c n\") ao mapa `nr/mapa-nova'."
  (global-set-key (kbd (or prefixo "C-c n")) nr/mapa-nova))

(defun nr/capture-diario ()
  "Para `org-capture': vai ao diário de hoje (criando-o) e posiciona no fim."
  (let ((arq (expand-file-name (format-time-string "%Y-%m-%d.org") nr/diario-dir)))
    (unless (file-exists-p arq)
      (nr/criar-nota "diario" (format-time-string "%Y-%m-%d")))
    (set-buffer (find-file-noselect arq))
    (goto-char (point-max))))

(defun nr/capture-templates ()
  "Modelo de `org-capture' para uma entrada de diário (tecla \"d\").
Uso: (add-to-list \='org-capture-templates (car (nr/capture-templates)))."
  (list `("d" "Entrada de diário" plain (function nr/capture-diario)
          ,(concat "* %<%H:%M> — %?\n:PROPERTIES:\n:CREATED:  %U\n:END:\n")
          :empty-lines-before 1 :unnarrowed t)))

(provide 'nr-template)
;;; nr-template.el ends here
