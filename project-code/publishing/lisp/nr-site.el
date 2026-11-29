;;; nr-site.el --- Publicação do site (ox-publish), feed e verificação -*- lexical-binding: t; -*-

;; Gerado por tangle de org/03-site.org. Edite o .org, não este arquivo.

;;; Code:

(require 'nr-core)
(require 'nr-index)
(require 'nr-export)
(require 'nr-sinteses)
(require 'nr-relacionadas)
(require 'nr-grafo)
(require 'nr-og)
(require 'nr-diario)
(require 'ox-publish)

(defcustom nr/usar-cache nil
  "Se non-nil, usa o cache do ox-publish (mais rápido, menos correto)."
  :type 'boolean :group 'nr)

(defcustom nr/atualizar-dblocks-ao-publicar nil
  "Se non-nil, atualiza os blocos dinâmicos do vault antes de publicar.
No CI (variável de ambiente CI) isso sempre acontece."
  :type 'boolean :group 'nr)

(defcustom nr/feed-limite 30
  "Número de entradas do feed Atom."
  :type 'integer :group 'nr)

(defconst nr/status-validos '("semente" "crescendo" "madura"))

(defun nr/ci-p ()
  "Non-nil se rodando em integração contínua (variável CI não vazia)."
  (let ((v (getenv "CI"))) (and v (not (string-empty-p v)))))

;;;; Metadados de página

(defun nr/git-data (arquivo)
  "Data (AAAA-MM-DD) do último commit de ARQUIVO; senão, a da modificação."
  (let ((default-directory (file-name-directory arquivo)))
    (or (ignore-errors
          (with-temp-buffer
            (when (zerop (call-process "git" nil '(t nil) nil "log" "-1" "--format=%cs"
                                       "--" (file-name-nondirectory arquivo)))
              (let ((s (string-trim (buffer-string))))
                (and (not (string-empty-p s)) s)))))
        (format-time-string
         "%Y-%m-%d" (file-attribute-modification-time (file-attributes arquivo))))))

(defun nr/minutos-de-leitura (nota)
  (max 1 (ceiling (nr/nota-palavras nota) 200.0)))

(defconst nr/nav-html
  (concat "<nav class=\"nav\"><a href=\"/\">Início</a>"
          "<a href=\"/grafo.html\">Grafo</a>"
          "<a href=\"/feed.xml\">Feed</a></nav>"))

(defun nr/preamble (info)
  "Preâmbulo HTML: navegação e linha de metadados da nota."
  (let* ((arq (plist-get info :input-file))
         (nota (and arq (nr/nota-por-arquivo arq))))
    (if (null nota)
        nr/nav-html
      (let ((status (nr/nota-status nota)))
        (concat
         nr/nav-html
         "<div class=\"meta-nota\">"
         (when status
           (format "<span class=\"selo selo-%s\">%s</span>"
                   (if (member status nr/status-validos) status "outro")
                   (nr/escapar-html status)))
         (format "<span>%d min de leitura</span>" (nr/minutos-de-leitura nota))
         (format "<span>criada em %s</span>" (nr/nota-data nota))
         (format "<span>atualizada em %s</span>" (nr/git-data arq))
         "</div>")))))

;;;; Índice do site (sitemap)

(defconst nr/busca-html
  "#+begin_export html
<link href=\"/pagefind/pagefind-ui.css\" rel=\"stylesheet\">
<script src=\"/pagefind/pagefind-ui.js\"></script>
<div id=\"search\"></div>
<script>
window.addEventListener('DOMContentLoaded', function () {
  if (typeof PagefindUI === 'undefined') { return; }
  new PagefindUI({
    element: '#search',
    showSubResults: true,
    showImages: false,
    translations: {
      placeholder: 'Buscar nas notas',
      zero_results: 'Nenhum resultado para [SEARCH_TERM]',
      one_result: '[COUNT] resultado para [SEARCH_TERM]',
      many_results: '[COUNT] resultados para [SEARCH_TERM]'
    }
  });
});
</script>
#+end_export
")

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

(defun nr/--item-do-indice (nota)
  (format "- [[file:%s][%s]] — %s%s"
          (nr/nota-rel nota)
          (nr/--sem-colchetes (nr/nota-titulo nota))
          (nr/nota-data nota)
          (if (nr/nota-status nota) (format " · %s" (nr/nota-status nota)) "")))

(defun nr/sitemap-grupo-html (grupo notas)
  "Secção Org de um GRUPO (par tipo . rótulo) com as NOTAS desse tipo.
Devolve \"\" se o grupo está vazio."
  (let* ((tipo (car grupo))
         (rotulo (cdr grupo))
         (itens (seq-filter
                 (lambda (n)
                   (if tipo
                       (equal (nr/nota-tipo n) tipo)
                     (not (member (nr/nota-tipo n) nr/tipos-de-nota-conhecidos))))
                 notas)))
    (if itens
        (concat "* " rotulo "\n"
                (mapconcat #'nr/--item-do-indice itens "\n")
                "\n\n")
      "")))

(defun nr/sitemap (titulo _lista)
  "Conteúdo de index.org, montado a partir do índice do vault (ignora _LISTA)."
  (let ((notas (nr/--ordenar-notas (nr/notas t) 'recentes)))
    (concat
     "#+TITLE: " titulo "\n"
     "#+NOTE_TYPE: indice\n"
     "#+OPTIONS: toc:nil num:nil\n\n"
     nr/busca-html "\n"
     "#+begin_export html\n<div data-pagefind-ignore>\n#+end_export\n"
     (mapconcat (lambda (grupo) (nr/sitemap-grupo-html grupo notas))
                nr/sitemap-grupos "")
     "#+begin_export html\n</div>\n#+end_export\n")))

;;;; Feed Atom

(defun nr/gerar-feed ()
  "Gera feed.xml (Atom) com as notas publicáveis mais recentes."
  (interactive)
  (when (string-search "SEU-USUARIO" nr/site-url)
    (message "AVISO: nr/site-url ainda é o padrão (%s); defina NR_SITE_URL" nr/site-url))
  (let* ((notas (seq-take
                 (nr/--ordenar-notas
                  (seq-remove (lambda (n) (equal (nr/nota-tipo n) "diario")) (nr/notas t))
                  'recentes)
                 nr/feed-limite))
         (destino (expand-file-name "feed.xml" nr/saida))
         (atualizado (if notas (nr/nota-data (car notas)) (format-time-string "%Y-%m-%d"))))
    (make-directory nr/saida t)
    (with-temp-file destino
      (set-buffer-file-coding-system 'utf-8-unix)
      (insert "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n"
              "<feed xmlns=\"http://www.w3.org/2005/Atom\" xml:lang=\"pt\">\n"
              (format "  <title>%s</title>\n" (nr/escapar-html nr/titulo-do-site))
              (format "  <link href=\"%s/feed.xml\" rel=\"self\"/>\n" nr/site-url)
              (format "  <link href=\"%s/\"/>\n" nr/site-url)
              (format "  <id>%s/</id>\n" nr/site-url)
              (format "  <updated>%sT00:00:00Z</updated>\n" atualizado))
      (dolist (n notas)
        (let ((url (concat nr/site-url (nr/url n))))
          (insert "  <entry>\n"
                  (format "    <title>%s</title>\n" (nr/escapar-html (nr/nota-titulo n)))
                  (format "    <link href=\"%s\"/>\n" (nr/escapar-html url))
                  (format "    <id>%s</id>\n" (nr/escapar-html url))
                  (format "    <updated>%sT00:00:00Z</updated>\n" (nr/nota-data n))
                  (if (nr/nota-desc n)
                      (format "    <summary>%s</summary>\n" (nr/escapar-html (nr/nota-desc n)))
                    "")
                  "  </entry>\n")))
      (insert "</feed>\n"))
    (message "Feed: %d entradas → %s" (length notas) destino)
    destino))

;;;; Verificador de links

(defcustom nr/links-permitir-desconhecidos t
  "Se non-nil, links para ids que ainda não existem são avisos, não erros.
Isto permite forward references entre notas (ex.: uma nota menciona
[[id:nota-b]] antes de nota-b ter sido criada)."
  :type 'boolean :group 'nr)

(defun nr/links-erros ()
  "Problemas de link que QUEBRAM o build.
Inclui: ficheiro inexistente, ficheiro `.org` não publicado,
link para nota existente mas não publicável (risco de privacidade)."
  (let (erros)
    (dolist (n (nr/notas t))
      (let ((rel (nr/nota-rel n)))
        (dolist (id (delete-dups (copy-sequence (nr/nota-links-id n))))
          (let ((alvo (nr/nota-por-id id)))
            (when (and alvo (not (nr/nota-publicavel alvo)))
              (push (format "%s: aponta para nota não publicada \"%s\""
                            rel (nr/nota-titulo alvo))
                    erros))))
        (dolist (caminho (delete-dups (copy-sequence (nr/nota-links-arq n))))
          (let ((abs (expand-file-name caminho (file-name-directory (nr/nota-arquivo n)))))
            (cond
             ((not (file-exists-p abs))
              (push (format "%s: arquivo inexistente (%s)" rel caminho) erros))
             ((and (string-suffix-p ".org" abs)
                   (let ((alvo (nr/nota-por-arquivo abs)))
                     (or (null alvo) (not (nr/nota-publicavel alvo)))))
              (push (format "%s: aponta para arquivo não publicado (%s)" rel caminho)
                    erros)))))))
    (nreverse erros)))

(defun nr/links-desconhecidos ()
  "Links para ids que ainda não existem no índice (avisos, não erros).
Estes podem ser forward references válidas — o utilizador decide."
  (let (avisos)
    (dolist (n (nr/notas t))
      (let ((rel (nr/nota-rel n)))
        (dolist (id (delete-dups (copy-sequence (nr/nota-links-id n))))
          (unless (nr/nota-por-id id)
            (push (format "%s: id ainda não criado (%s)" rel id) avisos)))))
    (nreverse avisos)))

(defun nr/verificar-links ()
  "Verifica links. Erros quebram o build; ids desconhecidos só avisam.
Em modo batch (CI), erros viram exit non-zero; avisos vão para o log."
  (interactive)
  (let ((erros (nr/links-erros))
        (desconhecidos (unless (null nr/links-permitir-desconhecidos)
                         (nr/links-desconhecidos))))
    (when desconhecidos
      (message "AVISO — %d link(s) para ids ainda não criados:\n%s"
               (length desconhecidos)
               (mapconcat #'identity desconhecidos "\n")))
    (cond
     ((null erros) (message "Links OK") nil)
     (noninteractive
      (message "LINKS COM PROBLEMA:\n%s" (mapconcat #'identity erros "\n"))
      (error "%d link(s) com problema" (length erros)))
     (t
      (with-current-buffer (get-buffer-create "*nr-links*")
        (erase-buffer)
        (insert "=== Erros ===\n"
                (mapconcat #'identity erros "\n") "\n")
        (when desconhecidos
          (insert "\n=== Avisos (ids ainda não criados) ===\n"
                  (mapconcat #'identity desconhecidos "\n") "\n")))
      (pop-to-buffer (current-buffer))
      erros))))

;;;; Projeto ox-publish

(defun nr/regexp-exclusao ()
  "Regexp (para :exclude) de diretórios proibidos e de todo arquivo não publicável.
O ox-publish compara o :exclude com caminhos *relativos* ao vault."
  (let ((fora (mapcar #'nr/nota-rel (seq-remove #'nr/nota-publicavel (nr/notas)))))
    (mapconcat #'identity
               (delq nil
                     (list (nr/regexp-diretorios-proibidos)
                           (when fora (concat "\\`" (regexp-opt fora) "\\'"))))
               "\\|")))

(defun nr/projetos-definir ()
  "Define `org-publish-project-alist'. Chame depois de (re)construir o índice."
  (setq org-publish-project-alist
        `(("estudos-org"
           :base-directory ,nr/vault
           :base-extension "org"
           :recursive t
           :publishing-directory ,nr/saida
           :exclude ,(nr/regexp-exclusao)
           :publishing-function org-html-publish-to-html
           :with-toc t
           :section-numbers nil
           :html-doctype "html5"
           :html-html5-fancy t
           :html-validation-link nil
           :html-head-include-default-style nil
           :html-head-include-scripts nil
           :html-preamble nr/preamble
           :html-postamble nil
           :auto-sitemap t
           :sitemap-filename "index.org"
           :sitemap-title ,nr/titulo-do-site
           :sitemap-function nr/sitemap)
          ("estudos-anexos"
           :base-directory ,nr/vault
           :base-extension "png\\|jpg\\|jpeg\\|gif\\|svg\\|webp\\|pdf"
           :recursive t
           :publishing-directory ,nr/saida
           :exclude ,(nr/regexp-diretorios-proibidos)
           :publishing-function org-publish-attachment)
          ("estudos-static"
           :base-directory ,(expand-file-name "site/" nr/assets-dir)
           :base-extension "css\\|js\\|png\\|jpg\\|svg\\|woff2\\|html"
           :recursive t
           :publishing-directory ,nr/saida
           :publishing-function org-publish-attachment)
          ("estudos" :components ("estudos-org" "estudos-anexos" "estudos-static")))))

;;;; Várias vaults

(defcustom nr/vaults nil
  "Vaults conhecidas, para `nr/usar-vault'.
Cada item é (NOME :vault DIR [:saida DIR :exports DIR :cache DIR :url URL
:modo publico|privado :autor TEXTO :qr BOOL :og BOOL :proibidos LISTA])."
  :type 'sexp :group 'nr)

(defvar nr/vault-atual nil "Nome da vault escolhida por `nr/usar-vault'.")

(defun nr/--dir (caminho)
  (file-name-as-directory (expand-file-name caminho)))

(defun nr/--opcao (cfg chave padrao)
  "Valor de CHAVE em CFG, ou PADRAO se a chave não existe."
  (if (plist-member cfg chave) (plist-get cfg chave) padrao))

;;;###autoload
(defun nr/usar-vault (nome)
  "Passa a operar sobre a vault NOME de `nr/vaults'.
Ajusta caminhos, modo e URL, reconstrói o índice e redefine os projetos."
  (interactive
   (list (completing-read "Vault: " (mapcar #'car nr/vaults) nil t nil nil nr/vault-atual)))
  (let* ((cfg (or (cdr (assoc nome nr/vaults)) (user-error "Vault desconhecida: %s" nome)))
         (vault (or (plist-get cfg :vault) (user-error "Vault %s sem :vault" nome)))
         (modo (or (plist-get cfg :modo) 'publico))
         (privado (eq modo 'privado)))
    (unless (memq modo '(publico privado))
      (user-error "Modo inválido em %s: %S (use publico ou privado)" nome modo))
    (setq nr/vault (nr/--dir vault)
          nr/modo modo
          nr/saida (nr/--dir (or (plist-get cfg :saida) (expand-file-name "_site/" nr/vault)))
          nr/exports (nr/--dir (or (plist-get cfg :exports)
                                   (expand-file-name "exports/" nr/vault)))
          nr/cache (nr/--dir (or (plist-get cfg :cache)
                                 (expand-file-name ".cache-nr/" nr/vault)))
          nr/site-url (string-remove-suffix
                       "/" (or (plist-get cfg :url)
                               (if privado "http://localhost:8080" nr/site-url)))
          nr/autor (or (plist-get cfg :autor) nr/autor)
          nr/diretorios-proibidos (or (plist-get cfg :proibidos) (nr/--proibidos-do-modo modo))
          nr/qr-codigo (and (nr/--opcao cfg :qr (not privado)) t)
          nr/og-imagens (and (nr/--opcao cfg :og (not privado)) (nr/--conversor-svg) t)
          nr/diario-dir (expand-file-name "diario/" nr/vault)
          nr/indice nil nr/indice--por-id nil nr/indice--backlinks nil
          nr/vault-atual nome)
    (nr/indice-construir)
    (nr/projetos-definir)
    (message "Vault %s (%s): %d notas, %d no site"
             nome modo (hash-table-count nr/indice) (length (nr/notas t)))))

;;;; Busca (Pagefind)

(defcustom nr/pagefind-versao "1.3.0"
  "Versão do Pagefind usada via npx (fixada para builds reprodutíveis)."
  :type 'string :group 'nr)

(defun nr/indexar-busca ()
  "Roda o Pagefind sobre o site gerado (configuração em pagefind.yml)."
  (interactive)
  (if-let* ((npx (executable-find "npx")))
      (let ((default-directory nr/projeto-dir))
        (message "Indexando a busca (Pagefind %s)..." nr/pagefind-versao)
        (unless (zerop (call-process npx nil "*nr-pagefind*" nil
                                     "-y" (concat "pagefind@" nr/pagefind-versao)
                                     "--site" (directory-file-name nr/saida)))
          (error "Pagefind falhou; veja o buffer *nr-pagefind*")))
    (message "npx não encontrado: busca não indexada")))

;;;; Publicação

(defun nr/publicar (&optional forcar)
  "Publica o site completo. Com FORCAR, ignora o cache do ox-publish."
  (interactive "P")
  (when (and (eq nr/modo 'privado) (nr/ci-p))
    (error "Modo privado não pode rodar no CI (publicaria o diário e notas privadas)"))
  (nr/indice-construir)
  (when (or (nr/ci-p) nr/atualizar-dblocks-ao-publicar)
    (nr/atualizar-dblocks)
    (nr/indice-construir))
  (nr/verificar-links)
  (nr/projetos-definir)
  (make-directory nr/saida t)
  (let ((org-publish-timestamp-directory (file-name-as-directory
                                          (expand-file-name "timestamps/" nr/cache)))
        (org-publish-cache nil))
    (make-directory org-publish-timestamp-directory t)
    (org-publish "estudos" (or forcar (not nr/usar-cache))))
  (nr/gerar-grafo)
  (nr/gerar-feed)
  (nr/gerar-og)
  (unless (nr/ci-p)
    (nr/indexar-busca))
  (message "Site publicado em %s" nr/saida))

(provide 'nr-site)
;;; nr-site.el ends here
