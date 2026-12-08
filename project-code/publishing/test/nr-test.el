;;; nr-test.el --- Testes do pipeline  -*- lexical-binding: t; -*-
;; Uso: emacs -Q --batch -l test/nr-test.el -f ert-run-tests-batch-and-exit

(require 'ert)
(require 'xml)
(require 'json)

(let ((raiz (file-name-directory
             (directory-file-name (file-name-directory load-file-name)))))
  (add-to-list 'load-path (expand-file-name "lisp" raiz)))
(require 'nr)

;;;; Fixture

(defun nr-test--escrever (raiz rel linhas)
  (let ((arq (expand-file-name rel raiz)))
    (make-directory (file-name-directory arq) t)
    (with-temp-file arq
      (set-buffer-file-coding-system 'utf-8-unix)
      (insert (mapconcat #'identity linhas "\n") "\n"))
    arq))

(defun nr-test--criar-vault (raiz)
  "Cria o vault de exemplo em RAIZ."
  (nr-test--escrever
   raiz "ml/retropropagacao.org"
   '(":PROPERTIES:" ":ID:       id-retro" ":END:"
     "#+TITLE: Retropropagação"
     "#+DATE: [2026-11-12 Thu 20:44]"
     "#+DESCRIPTION: Como o gradiente é calculado camada a camada."
     "#+STATUS: crescendo"
     "#+FILETAGS: :ml:estudo:publish:"
     ""
     "* Ideia"
     "Usa o [[id:id-grad][Gradiente]] e a regra da cadeia. Ação e coração."
     ""
     "#+begin_definicao"
     "Uma definição qualquer."
     "#+end_definicao"
     ""
     "#+begin_margem"
     "Nota de margem sobre a regra da cadeia."
     "#+end_margem"
     ""
     "Exemplo de código (o link abaixo é só texto):"
     ""
     "#+begin_src emacs-lisp"
     ";; veja [[id:xxxx][exemplo]] e :ID: fake"
     "(+ 1 2)"
     "#+end_src"))
  (nr-test--escrever
   raiz "ml/gradiente.org"
   '(":PROPERTIES:" ":ID:       id-grad" ":END:"
     "#+TITLE: Gradiente"
     "#+DATE: 2026-11-10"
     "#+DESCRIPTION: Derivadas parciais em vetor."
     "#+STATUS: madura"
     "#+FILETAGS: :ml:estudo:publish:"
     ""
     "* Definição"
     "Base da [[id:id-retro][Retropropagação]]."))
  (nr-test--escrever
   raiz "ml/sintese-ml.org"
   '(":PROPERTIES:" ":ID:       id-sint" ":END:"
     "#+TITLE: Síntese: Aprendizado de Máquina"
     "#+DATE: 2026-11-13"
     "#+NOTE_TYPE: sintese"
     "#+FILETAGS: :ml:sintese:publish:"
     ""
     "* Notas de estudo"
     "#+BEGIN: notas-por-tag :tag \"ml\" :tipo \"estudo\" :resumo t"
     "#+END:"))
  (nr-test--escrever
   raiz "ml/rascunho.org"
   '(":PROPERTIES:" ":ID:       id-rasc" ":END:"
     "#+TITLE: Rascunho secreto" "#+FILETAGS: :ml:estudo:"
     "* Texto" "Ainda não está pronto."))
  (nr-test--escrever
   raiz "ml/privada.org"
   '(":PROPERTIES:" ":ID:       id-privada" ":END:"
     "#+TITLE: Nota privada" "#+FILETAGS: :ml:estudo:publish:private:"
     "* Texto" "Não pode sair."))
  (nr-test--escrever
   raiz "private/segredo.org"
   '(":PROPERTIES:" ":ID:       id-segredo" ":END:"
     "#+TITLE: Segredo de família" "#+FILETAGS: :ml:estudo:publish:"
     "* Texto" "Esta nota tem a tag mas está em private/."))
  (nr-test--escrever
   raiz ".oculto/x.org"
   '("#+TITLE: Oculto" "#+FILETAGS: :publish:" "* Texto"))
  (nr-test--escrever
   raiz "diario/2026-11.org"
   '("#+TITLE: Diário de novembro"
     "* Dia 09"
     ":PROPERTIES:" ":CREATED: [2026-11-09 Mon 21:00]" ":END:"
     "Antes do intervalo."
     "* Dia 10"
     ":PROPERTIES:" ":CREATED: [2026-11-10 Tue 21:00]" ":END:"
     "Entrada do dia 10."
     "** Detalhe do dia 10"
     "Sub-heading que não deve duplicar."
     "* Dia 12"
     ":PROPERTIES:" ":CREATED: [2026-11-12 Thu 08:00]" ":END:"
     "Entrada do dia 12, ação e coração."
     "* Dia 11"
     ":PROPERTIES:" ":CREATED: [2026-11-11 Wed 19:00]" ":END:"
     "Entrada do dia 11 (fora de ordem no arquivo)."
     "* Dia 14"
     ":PROPERTIES:" ":CREATED: [2026-11-14 Sat 19:00]" ":END:"
     "Depois do intervalo.")))

(defmacro nr-test--com-vault (&rest corpo)
  "Executa CORPO com um vault de exemplo e diretórios temporários."
  (declare (indent 0))
  `(let* ((base (make-temp-file "nr-test-" t))
          (nr/vault (file-name-as-directory (expand-file-name "vault" base)))
          (nr/saida (file-name-as-directory (expand-file-name "site" base)))
          (nr/exports (file-name-as-directory (expand-file-name "exports" base)))
          (nr/cache (file-name-as-directory (expand-file-name "cache" base)))
          (nr/diario-dir (expand-file-name "diario/" nr/vault))
          (nr/site-url "https://x.test")
          (nr/autor "Nicolas")
          (nr/indice nil) (nr/indice--por-id nil) (nr/indice--backlinks nil)
          (nr/indice--por-chave nil) (nr/indice--chaves-duplicadas nil)
          (org-publish-cache nil)
          (process-environment (cons "CI=" process-environment)))
     (unwind-protect
         (progn (nr-test--criar-vault nr/vault)
                (cl-letf (((symbol-function 'nr/indexar-busca) #'ignore))
                  ,@corpo))
       (delete-directory base t))))

(defun nr-test--ler (arquivo)
  (with-temp-buffer
    (let ((coding-system-for-read 'utf-8)) (insert-file-contents arquivo))
    (buffer-string)))

(defun nr-test--site (rel) (nr-test--ler (expand-file-name rel nr/saida)))

(defun nr-test--titulos (notas) (mapcar #'nr/nota-titulo notas))

;;;; Índice e privacidade

(ert-deftest nr-test-indice-publicaveis ()
  (nr-test--com-vault
    (nr/indice-construir)
    (should (equal (sort (nr-test--titulos (nr/notas t)) #'string<)
                   '("Gradiente" "Retropropagação" "Síntese: Aprendizado de Máquina")))
    (should-not (nr/nota-publicavel (nr/nota-por-id "id-rasc")))
    (should-not (nr/nota-publicavel (nr/nota-por-id "id-privada")))
    (should-not (nr/nota-publicavel (nr/nota-por-id "id-segredo")))
    (should-not (seq-some (lambda (n) (string-prefix-p ".oculto" (nr/nota-rel n))) (nr/notas)))))

(ert-deftest nr-test-indice-ignora-blocos-de-codigo ()
  (nr-test--com-vault
    (nr/indice-construir)
    (let ((retro (nr/nota-por-id "id-retro")))
      (should (equal (nr/nota-links-id retro) '("id-grad")))
      (should (equal (nr/nota-ids retro) '("id-retro")))
      (should-not (nr/nota-por-id "fake")))))

(ert-deftest nr-test-metadados ()
  (nr-test--com-vault
    (nr/indice-construir)
    (let ((retro (nr/nota-por-id "id-retro")))
      (should (equal (nr/nota-data retro) "2026-11-12"))
      (should (equal (nr/nota-status retro) "crescendo"))
      (should (equal (nr/nota-tipo retro) "estudo"))
      (should (equal (nr/tags-visiveis retro) '("ml" "estudo")))
      (should (equal (nr/url retro) "/ml/retropropagacao.html")))
    (should (equal (nr/nota-tipo (nr/nota-por-id "id-sint")) "sintese"))))

(ert-deftest nr-test-backlinks ()
  (nr-test--com-vault
    (nr/indice-construir)
    (should (equal (nr-test--titulos (nr/backlinks (nr/nota-por-id "id-retro"))) '("Gradiente")))
    (should (equal (nr-test--titulos (nr/backlinks (nr/nota-por-id "id-grad"))) '("Retropropagação")))))

(ert-deftest nr-test-vault-em-caminho-com-nome-proibido ()
  "Um vault dentro de ~/project-code/... não pode excluir tudo."
  (let* ((base (make-temp-file "nr-test-" t))
         (nr/vault (file-name-as-directory (expand-file-name "project-code/vault" base)))
         (nr/indice nil) (nr/indice--por-id nil) (nr/indice--backlinks nil))
    (unwind-protect
        (progn (nr-test--criar-vault nr/vault)
               (nr/indice-construir)
               (should (= 3 (length (nr/notas t))))
               (should (nr/diretorio-proibido-p (expand-file-name "private/segredo.org" nr/vault)))
               (should-not (nr/diretorio-proibido-p (expand-file-name "ml/gradiente.org" nr/vault)))
               (should (string-match-p (nr/regexp-diretorios-proibidos) "private/segredo.org"))
               (should (string-match-p (nr/regexp-diretorios-proibidos) "a/b/diario/x.org"))
               (should (string-match-p (nr/regexp-diretorios-proibidos) ".oculto/x.org"))
               (should-not (string-match-p (nr/regexp-diretorios-proibidos) "ml/gradiente.org"))
               (should-not (string-match-p (nr/regexp-diretorios-proibidos) "ml/meu-private/x.org"))
               (should (string-match-p (nr/regexp-exclusao) "ml/rascunho.org"))
               (should-not (string-match-p (nr/regexp-exclusao) "ml/gradiente.org")))
      (delete-directory base t))))

;;;; Verificador de links

(ert-deftest nr-test-links-ok ()
  (nr-test--com-vault
    (nr/indice-construir)
    (should-not (nr/links-erros))
    (should-not (nr/links-desconhecidos))))

(ert-deftest nr-test-links-id-com-aspas ()
  "[[id: \"foo\"]] (com espaço e aspas) resolve para :ID: foo."
  (nr-test--com-vault
    (nr-test--escrever
     nr/vault "ml/aspas.org"
     '(":PROPERTIES:" ":ID: id-aspas" ":END:"
       "#+TITLE: Aspas" "#+FILETAGS: :ml:estudo:publish:"
       "* T" "Veja [[id: \"id-grad\"]] e [[id: \"ainda-nao\"]]."))
    (nr/indice-construir)
    (should (equal (nr/nota-links-id (nr/nota-por-id "id-aspas"))
                   '("id-grad" "ainda-nao")))
    (should-not (nr/links-erros))
    (should (= 1 (length (nr/links-desconhecidos))))
    (should (string-match-p "ainda-nao" (car (nr/links-desconhecidos))))))

(ert-deftest nr-test-links-desconhecidos-nao-quebram ()
  (nr-test--com-vault
    (nr-test--escrever
     nr/vault "ml/futura.org"
     '(":PROPERTIES:" ":ID: id-futura" ":END:"
       "#+TITLE: Futura" "#+FILETAGS: :ml:estudo:publish:"
       "* T" "Ver [[id:nota-b][B]]."))
    (nr/indice-construir)
    (should-not (nr/links-erros))
    (should-not (nr/verificar-links))
    (let ((nr/links-permitir-desconhecidos nil))
      (should-not (nr/verificar-links)))))

(ert-deftest nr-test-links-problemas ()
  (nr-test--com-vault
    (nr-test--escrever
     nr/vault "ml/ruim.org"
     '(":PROPERTIES:" ":ID: id-ruim" ":END:"
       "#+TITLE: Ruim" "#+FILETAGS: :ml:estudo:publish:"
       "* Links"
       "Para [[id:id-segredo][o segredo]], [[id:nao-existe][nada]],"
       "[[file:../private/segredo.org][arquivo privado]], [[file:falta.png]] e"
       "[[id:id-grad][um bom]]."))
    (nr/indice-construir)
    (let ((p (nr/links-erros)))
      (should (= 3 (length p)))
      (should (seq-some (lambda (s) (string-match-p "não publicada.*Segredo" s)) p))
      (should (seq-some (lambda (s) (string-match-p "arquivo não publicado" s)) p))
      (should (seq-some (lambda (s) (string-match-p "arquivo inexistente (falta.png)" s)) p)))
    (let ((d (nr/links-desconhecidos)))
      (should (= 1 (length d)))
      (should (string-match-p "id ainda não criado (nao-existe)" (car d))))
    (should-error (nr/verificar-links))))

;;;; Blocos dinâmicos

(ert-deftest nr-test-dblock ()
  (nr-test--com-vault
    (should (= 1 (nr/atualizar-dblocks)))
    (let ((s (nr-test--ler (expand-file-name "ml/sintese-ml.org" nr/vault))))
      (should (string-match-p "\\[\\[id:id-retro\\]\\[Retropropagação\\]\\] — 2026-11-12 · crescendo" s))
      (should (string-match-p "\\[\\[id:id-grad\\]\\[Gradiente\\]\\] — 2026-11-10 · madura" s))
      (should (string-match-p "Como o gradiente é calculado" s))
      (should (< (string-match "Retropropagação\\]\\]" s) (string-match "Gradiente\\]\\]" s)))
      (should-not (string-match-p "Rascunho\\|Nota privada\\|Segredo" s)))
    (should (= 0 (nr/atualizar-dblocks)))))

;;;; Publicação de ponta a ponta

(ert-deftest nr-test-publicacao-completa ()
  (nr-test--com-vault
    (nr/atualizar-dblocks)
    (nr/publicar t)
    (dolist (f '("index.html" "feed.xml" "grafo.json" "grafo.html" "css/site.css"
                 "previas.json" "css/previa.css" "js/previa.js"
                 "css/galeria.css" "js/galeria.js"
                 "css/estudo.css" "css/sintese.css" "js/grafo-local.js"
                 "ml/retropropagacao.html" "ml/gradiente.html" "ml/sintese-ml.html"))
      (should (file-exists-p (expand-file-name f nr/saida))))
    (dolist (f '("ml/rascunho.html" "ml/privada.html" "private" "diario" ".oculto"))
      (should-not (file-exists-p (expand-file-name f nr/saida))))
    (let ((todo (mapconcat #'nr-test--ler
                           (directory-files-recursively nr/saida "\\.\\(html\\|json\\|xml\\)\\'")
                           "\n")))
      (dolist (proibido '("Rascunho secreto" "Nota privada" "Segredo de família"
                          "Diário de novembro" "Entrada do dia"))
        (should-not (string-search proibido todo))))
    (let ((h (nr-test--site "ml/retropropagacao.html")))
      (should (string-search "selo-crescendo" h))
      (should (string-search "min de leitura" h))
      (should (string-search "criada em 2026-11-12" h))
      (should (string-search "atualizada em" h))
      (should (string-search "data-pagefind-filter=\"tipo[data-v]\" data-v=\"estudo\"" h))
      (should (string-search "data-pagefind-filter=\"tag[data-v]\" data-v=\"ml\"" h))
      (should (string-search "data-pagefind-filter=\"status[data-v]\" data-v=\"crescendo\"" h))
      (should (string-search "og:title\" content=\"Retropropagação\"" h))
      (should (string-search "og:description" h))
      (should (string-search "href=\"/css/estudo.css\"" h))
      (should (string-search "href=\"/css/site.css\"" h))
      (should (string-search "/js/grafo-local.js" h))
      (should (string-search "href=\"/ml/gradiente.html\"" h))
      (should (string-search "class=\"definicao\"" h))
      (should (string-search "class=\"margem\"" h))
      (should (string-search "og:url\" content=\"https://x.test/ml/retropropagacao.html\"" h))
      (when nr/og-imagens
        (should (string-search "og:image\" content=\"https://x.test/og/ml/retropropagacao.png\"" h))
        (should (file-exists-p (expand-file-name "og/ml/retropropagacao.png" nr/saida)))
        (should-not (file-exists-p (expand-file-name "og/ml/rascunho.png" nr/saida)))
        (should-not (file-exists-p (expand-file-name "og/private" nr/saida))))
      (should (string-search "id:xxxx" h))
      (should (string-search "Citada em" h))
      (should (string-search "<html lang=\"pt-BR\"" h))
      (should-not (string-search "file:///" h)))
    (let ((h (nr-test--site "ml/gradiente.html")))
      (should (string-search "<ul class=\"backlinks\">" h))
      (should (string-search "<a href=\"/ml/retropropagacao.html\">Retropropagação</a>" h)))
    (let ((h (nr-test--site "ml/sintese-ml.html")))
      (should (string-search "href=\"/css/sintese.css\"" h))
      (should (string-search "/ml/retropropagacao.html" h))
      (should (string-search "/ml/gradiente.html" h)))
    (let ((h (nr-test--site "index.html")))
      (should (string-search "Estudos" h))
      (should (string-search "Sínteses" h))
      (should (string-search "id=\"search\"" h))
      (should (string-search "js/galeria.js" h))
      (should (string-search "class=\"card tipo-estudo\"" h))
      (should (string-search "/js/previa.js" (nr-test--site "ml/gradiente.html")))
      (should (string-search "data-pagefind-ignore" h))
      (should (< (string-search "ml/retropropagacao.html" h)
                 (string-search "ml/gradiente.html" h))))
    (let* ((g (json-parse-string (nr-test--site "grafo.json") :object-type 'alist :array-type 'list))
           (nos (alist-get 'nodes g)) (arestas (alist-get 'links g)))
      (should (= 3 (length nos)))
      (should (= 3 (length arestas)))
      (should (equal (alist-get 'url (car nos)) "/ml/gradiente.html")))
    (let* ((xml (xml-parse-file (expand-file-name "feed.xml" nr/saida)))
           (entradas (xml-get-children (car xml) 'entry)))
      (should (= 3 (length entradas)))
      (should (string-search "https://x.test/ml/gradiente.html"
                             (nr-test--site "feed.xml"))))))

(ert-deftest nr-test-link-para-nota-privada-vira-texto ()
  (nr-test--com-vault
    (nr-test--escrever
     nr/vault "ml/vaza.org"
     '(":PROPERTIES:" ":ID: id-vaza" ":END:"
       "#+TITLE: Vaza" "#+FILETAGS: :ml:estudo:publish:"
       "* Texto" "Veja [[id:id-segredo][o segredo]] e [[id:id-grad]]."))
    (nr/indice-construir)
    (nr/projetos-definir)
    (let ((org-publish-timestamp-directory (expand-file-name "timestamps/" nr/cache)))
      (org-publish "estudos" t))
    (let ((h (nr-test--site "ml/vaza.html")))
      (should (string-search "o segredo" h))
      (should-not (string-search "private/segredo" h))
      (should-not (string-search "id-segredo" h))
      (should (string-search "href=\"/ml/gradiente.html\">Gradiente</a>" h)))))

;;;; LaTeX

(defun nr-test--latex (arquivo)
  (with-current-buffer (find-file-noselect arquivo)
    (prog1 (org-export-as 'latex nil nil nil)
      (set-buffer-modified-p nil)
      (kill-buffer))))

(ert-deftest nr-test-latex-link-privado-vira-texto ()
  (nr-test--com-vault
    (nr-test--escrever
     nr/vault "ml/vaza.org"
     '(":PROPERTIES:" ":ID: id-vaza" ":END:" "#+TITLE: Vaza"
       "* Texto" "Veja [[id:id-segredo][o segredo]]."))
    (nr/indice-construir)
    (let ((tex (nr-test--latex (expand-file-name "ml/vaza.org" nr/vault))))
      (should (string-search "o segredo" tex))
      (should-not (string-search "\\href" tex)))))

;;;; Diário

(ert-deftest nr-test-diario-coletar ()
  (nr-test--com-vault
    (let ((e (nr/diario-coletar "2026-11-10" "2026-11-12")))
      (should (= 3 (length e)))
      (should (string-search "Entrada do dia 10" (cdr (nth 0 e))))
      (should (string-search "Entrada do dia 11" (cdr (nth 1 e))))
      (should (string-search "Entrada do dia 12" (cdr (nth 2 e))))
      (should (string-search "Detalhe do dia 10" (cdr (nth 0 e))))
      (should (= 1 (cl-count-if (lambda (x) (string-search "Detalhe do dia 10" (cdr x))) e))))
    (should-not (nr/diario-coletar "2027-01-01" "2027-01-31"))))

(ert-deftest nr-test-diario-niveis ()
  (should (equal (nr/diario-normalizar-nivel "*** T\n**** S\ntexto") "* T\n** S\ntexto"))
  (should (equal (nr/diario-normalizar-nivel "* T\n** S") "* T\n** S")))

(ert-deftest nr-test-diario-tex ()
  (nr-test--com-vault
    (let* ((tex-arq (nr/exportar-diario "2026-11-10" "2026-11-12" t))
           (tex (nr-test--ler tex-arq)))
      (should (string-prefix-p nr/exports tex-arq))
      (should (string-search "\\usepackage{diario}" tex))
      (should-not (string-search "nrurl" tex))
      (should (string-search "Entrada do dia 10" tex))
      (should-not (string-search "Antes do intervalo" tex)))
    (should-error (nr/exportar-diario "2027-01-01" "2027-01-02" t) :type 'user-error)))

;;;; Utilidades

(ert-deftest nr-test-utilidades ()
  (should (equal (nr/escapar-html "a<b & \"c\"") "a&lt;b &amp; &quot;c&quot;"))
  (should (equal (nr/data-curta "[2026-11-12 Thu 20:44]") "2026-11-12"))
  (should-not (nr/data-curta "sem data"))
  (should (equal (nr/--tags ":ml:estudo:publish:") '("ml" "estudo" "publish"))))

;;;; Modelos de nota

(ert-deftest nr-test-cabecalho-e-nova-nota ()
  (nr-test--com-vault
    (let* ((arq (nr/criar-nota "estudo" "Retropropagação & Cia" :tags '("ml")))
           (n (nr/nota-ler arq)))
      (should (string-suffix-p "estudos/retropropagacao-cia.org" arq))
      (should (equal (nr/nota-titulo n) "Retropropagação & Cia"))
      (should (equal (nr/nota-tipo n) "estudo"))
      (should (equal (nr/nota-tags n) '("ml" "estudo")))
      (should (equal (nr/nota-status n) "semente"))
      (should (nr/nota-id n))
      (should-not (nr/nota-publicavel n))
      (should-error (nr/criar-nota "estudo" "Retropropagação & Cia") :type 'user-error))
    (let ((n (nr/nota-ler (nr/criar-nota "sintese" "Visão computacional"
                                         :tags '("cv") :publicar t))))
      (should (nr/nota-publicavel n))
      (should (equal (nr/nota-tipo n) "sintese")))
    (should (string-search "#+BEGIN: notas-por-tag :tag \"cv\""
                           (nr-test--ler (expand-file-name "sinteses/visao-computacional.org"
                                                           nr/vault))))
    (should-error (nr/cabecalho "inexistente" "x"))
    (should (equal (nr/--slug "Ação & Coração — parte 2") "acao-coracao-parte-2"))))

;;;; Sinônimos de tipo/status (study, growing...) e índice sem notas escondidas

(ert-deftest nr-test-sinonimos-e-indice ()
  (should (equal (nr/normalizar-tipo "Study") "estudo"))
  (should (equal (nr/normalizar-tipo nil) "estudo"))
  (should (equal (nr/normalizar-tipo "outro") "outro"))
  (should (equal (nr/normalizar-status "Growing") "crescendo"))
  (should-not (nr/normalizar-status ""))
  (nr-test--com-vault
    (nr-test--escrever
     nr/vault "estudos/ingles.org"
     '(":PROPERTIES:" ":ID: id-en" ":END:" "#+TITLE: Nota inglesa"
       "#+NOTE_TYPE: study" "#+STATUS: growing" "#+FILETAGS: :publish:" "* T" "x"))
    (nr-test--escrever
     nr/vault "estudos/estranha.org"
     '(":PROPERTIES:" ":ID: id-es" ":END:" "#+TITLE: Nota estranha"
       "#+NOTE_TYPE: ensaio" "#+FILETAGS: :publish:" "* T" "x"))
    (nr/indice-construir)
    (let ((n (nr/nota-por-id "id-en")))
      (should (equal (nr/nota-tipo n) "estudo"))
      (should (equal (nr/nota-status n) "crescendo")))
    (let ((idx (nr/sitemap "T" nil)))
      (should (string-search "Nota inglesa" idx))
      (should (string-match-p "\\* Estudos\n[^*]*Nota inglesa" idx))
      (should (string-match-p "\\* Outras\n[^*]*Nota estranha" idx)))))

;;;; Modo privado e várias vaults

(ert-deftest nr-test-modo-privado ()
  (nr-test--com-vault
    (nr-test--escrever
     nr/vault "diario/2026-12-02.org"
     '(":PROPERTIES:" ":ID: id-dia" ":END:" "#+TITLE: 2026-12-02"
       "#+DATE: [2026-12-02 Wed]" "#+NOTE_TYPE: diario" "* 10:00" "Hoje estudei."))
    (nr-test--escrever
     nr/vault "ml/oculta.org"
     '(":PROPERTIES:" ":ID: id-oculta" ":END:" "#+TITLE: Oculta"
       "#+FILETAGS: :private:" "* T" "x"))
    (nr-test--escrever
     nr/vault "ml/sem-tag.org"
     '(":PROPERTIES:" ":ID: id-sem" ":END:" "#+TITLE: Sem tag" "* T" "x"))
    (nr/indice-construir)
    (should-not (nr/nota-publicavel (nr/nota-por-id "id-dia")))
    (should-not (nr/nota-publicavel (nr/nota-por-id "id-sem")))
    (should-not (string-search "Diário" (nr/sitemap "T" nil)))
    (let ((nr/modo 'privado)
          (nr/diretorios-proibidos (nr/--proibidos-do-modo 'privado)))
      (nr/indice-construir)
      (should (nr/nota-publicavel (nr/nota-por-id "id-dia")))
      (should (nr/nota-publicavel (nr/nota-por-id "id-sem")))
      (should-not (nr/nota-publicavel (nr/nota-por-id "id-oculta")))
      (let ((idx (nr/sitemap "T" nil)))
        (should (string-match-p "\\* Diário\n[^*]*2026-12-02" idx))
        (should (string-search "Sem tag" idx))
        (should-not (string-search "Oculta" idx)))
      (nr/gerar-feed)
      (should-not (string-search "2026-12-02" (nr-test--site "feed.xml")))
      (let ((process-environment (cons "CI=true" process-environment)))
        (should (string-search "Modo privado"
                               (cadr (should-error (nr/publicar)))))))))

(ert-deftest nr-test-sem-qr-code ()
  (nr-test--com-vault
    (nr/indice-construir)
    (let ((arq (expand-file-name "ml/retropropagacao.org" nr/vault)))
      (should (string-search "nrurl" (nr-test--latex arq)))
      (let ((nr/qr-codigo nil))
        (should-not (string-search "nrurl" (nr-test--latex arq)))))))

(ert-deftest nr-test-usar-vault ()
  (nr-test--com-vault
    (let* ((outra (file-name-as-directory (expand-file-name "privada" base)))
           (nr/vaults `(("publica" :vault ,nr/vault :modo publico)
                        ("privada" :vault ,outra :modo privado
                         :url "http://localhost:9000/")))
           (nr/modo nr/modo) (nr/qr-codigo nr/qr-codigo) (nr/og-imagens nr/og-imagens)
           (nr/diretorios-proibidos nr/diretorios-proibidos)
           (nr/vault-atual nil) (org-publish-project-alist nil)
           (publica nr/vault))
      (nr-test--escrever
       outra "estudos/a.org"
       '(":PROPERTIES:" ":ID: id-a" ":END:" "#+TITLE: A" "* T" "x"))
      (nr/usar-vault "privada")
      (should (equal nr/vault outra))
      (should (eq nr/modo 'privado))
      (should (equal nr/site-url "http://localhost:9000"))
      (should (equal nr/saida (expand-file-name "_site/" outra)))
      (should (equal nr/diario-dir (expand-file-name "diario/" outra)))
      (should-not nr/qr-codigo)
      (should-not nr/og-imagens)
      (should (nr/nota-publicavel (nr/nota-por-id "id-a")))
      (should-not (nr/nota-por-id "id-retro"))
      (should (equal (plist-get (cdar org-publish-project-alist) :base-directory) outra))
      (nr/usar-vault "publica")
      (should (equal nr/vault publica))
      (should (eq nr/modo 'publico))
      (should nr/qr-codigo)
      (should (nr/nota-publicavel (nr/nota-por-id "id-retro")))
      (should-not (nr/nota-por-id "id-a"))
      (should-error (nr/usar-vault "nada") :type 'user-error))))

;;;; Comandos de nota de diário e estudo

(ert-deftest nr-test-nova-nota-diario ()
  (nr-test--com-vault
    (let ((arq (expand-file-name "2026-12-01.org" nr/diario-dir)))
      (save-window-excursion
        (nr/nova-nota-diario "2026-12-01" "Primeira")
        (should (file-exists-p arq))
        (kill-buffer (current-buffer))
        (nr/nova-nota-diario "2026-12-01")
        (kill-buffer (current-buffer)))
      (let ((s (nr-test--ler arq)))
        (should (string-search "#+NOTE_TYPE: diario" s))
        (should-not (string-search "publish" s))
        (should (string-search "— Primeira" s))
        (should (= 2 (cl-count ?* (replace-regexp-in-string "[^*\n]" "" s))))
        (should (= 2 (length (nr/diario-coletar "2026-12-01" "2026-12-01"))))))
    (let ((c (car (nr/capture-templates))))
      (should (equal (car c) "d")))
    (should (keymapp nr/mapa-nova))))

;;;; Notas relacionadas

(ert-deftest nr-test-relacionadas ()
  (nr-test--com-vault
    (nr-test--escrever
     nr/vault "ml/cadeia.org"
     '(":PROPERTIES:" ":ID: id-cadeia" ":END:" "#+TITLE: Regra da cadeia"
       "#+DATE: 2026-11-01" "#+FILETAGS: :ml:calculo:estudo:publish:" "* T" "Texto."))
    (nr-test--escrever
     nr/vault "ia/solta.org"
     '(":PROPERTIES:" ":ID: id-solta" ":END:" "#+TITLE: Solta"
       "#+FILETAGS: :ia:estudo:publish:" "* T" "Texto."))
    (nr-test--escrever
     nr/vault "ml/sonda.org"
     '(":PROPERTIES:" ":ID: id-sonda" ":END:" "#+TITLE: Sonda"
       "#+FILETAGS: :ml:estudo:publish:" "* Relacionadas"
       "#+BEGIN: notas-relacionadas :limite 5" "#+END:"))
    (nr/indice-construir)
    (let ((retro (nr/nota-por-id "id-retro")) (grad (nr/nota-por-id "id-grad")))
      (should (equal (plist-get (nr/afinidade retro grad) :pontos) 5))
      (should (equal (plist-get (nr/afinidade retro grad) :tags) '("ml"))))
    (nr/atualizar-dblocks)
    (let ((s (nr-test--ler (expand-file-name "ml/sonda.org" nr/vault))))
      (dolist (esperado '("Gradiente" "Regra da cadeia" "Retropropagação"))
        (should (string-search esperado s)))
      (should (string-search "(em comum: ml)" s))
      (should-not (string-search "Solta" s))
      (should-not (string-search "Rascunho" s))
      (should-not (string-search "Sonda]]" s))
      (should (< (string-search "Gradiente" s) (string-search "Regra da cadeia" s))))))

;;;; Tipos conceituais, prévias e galeria

(defun nr-test--fixture-definicoes (raiz)
  (nr-test--escrever
   raiz "estudo/definicoes/conjunto.org"
   '(":PROPERTIES:" ":ID: algebra--set--def" ":END:"
     "#+TITLE: Conjunto" "#+DATE: 2026-11-20" "#+NOTE_TYPE: definition"
     "#+STATUS: seed" "#+FILETAGS: :algebra:publish:"
     ""
     "#+begin_definicao"
     "Um *conjunto* é uma coleção de objetos, os seus elementos."
     "#+end_definicao"
     ""
     "* Notação"
     "Compare com [[id: \"algebra--magma--def\"]]."))
  (nr-test--escrever
   raiz "estudo/conceitos/magma.org"
   '(":PROPERTIES:" ":ID: algebra--magma--def" ":END:"
     "#+TITLE: Magma secreto" "#+NOTE_TYPE: definicao"
     "#+FILETAGS: :algebra:private:"
     "" "#+begin_definicao" "Segredo." "#+end_definicao")))

(ert-deftest nr-test-tipos-conceituais ()
  (nr-test--com-vault
    (nr-test--fixture-definicoes nr/vault)
    (nr/indice-construir)
    (let ((n (nr/nota-por-id "algebra--set--def")))
      (should (equal (nr/nota-tipo n) "definicao"))
      (should (equal (nr/nota-status n) "semente"))
      (should (nr/nota-publicavel n)))
    (should (equal (nr/normalizar-tipo "Formalização") "formalizacao"))
    (should (equal (nr/normalizar-tipo "realization") "realizacao"))
    (dolist (tp nr/tipos-conceituais)
      (should (assoc tp nr/modelos))
      (should (assoc tp nr/tipos-de-nota)))
    (let* ((arq (nr/criar-nota "formalizacao" "Conjunto em Lean"
                               :tags '("algebra") :id "algebra--set--lean"))
           (n (nr/nota-ler arq)))
      (should (string-suffix-p "estudo/formalizacoes/conjunto-em-lean.org" arq))
      (should (equal (nr/nota-id n) "algebra--set--lean"))
      (should (equal (nr/nota-tipo n) "formalizacao")))
    (let ((n (nr/nota-ler (nr/criar-nota "definicao" "Grupo" :publicar t))))
      (should (equal (nr/nota-tipo n) "definicao"))
      (should (nr/nota-publicavel n))
      (should (nr/--bloco-definicao (nr/nota-arquivo n))))
    (should (equal (nr/id-semantico "Álgebra" "Magma Semigrupo" "lean")
                   "algebra--magma-semigrupo--lean"))))

(ert-deftest nr-test-previas ()
  (nr-test--com-vault
    (nr-test--fixture-definicoes nr/vault)
    (nr/indice-construir)
    (should (equal (nr/definicao "algebra--set--def")
                   "Um *conjunto* é uma coleção de objetos, os seus elementos."))
    (should (equal (nr/campo "algebra--set--def" :titulo) "Conjunto"))
    (should (equal (nr/campo "algebra--set--def" :url) "/estudo/definicoes/conjunto.html"))
    (should (string-search "conjunto" (nr/campo "algebra--set--def" :html)))
    (should-not (nr/campo "nao-existe" :titulo))
    ;; sem bloco: descrição; sem descrição: primeiro parágrafo
    (should (equal (nr/campo "id-grad" :previa) "Derivadas parciais em vetor."))
    (let* ((d (nr/previa-dados))
           (c (cdr (assoc "/estudo/definicoes/conjunto.html" d))))
      (should c)
      (should (equal (alist-get 'tipo c) "definicao"))
      (should (string-search "coleção de objetos" (alist-get 'html c)))
      (should (assoc "/ml/gradiente.html" d))
      (should-not (assoc "/estudo/conceitos/magma.html" d)))
    (let ((arq (nr/gerar-previas)))
      (should-not (string-search "Magma" (nr-test--ler arq)))
      (should-not (string-search "Segredo" (nr-test--ler arq)))
      (should (json-parse-string (nr-test--ler arq))))))

(ert-deftest nr-test-galeria ()
  (nr-test--com-vault
    (nr-test--fixture-definicoes nr/vault)
    (nr/indice-construir)
    (let ((idx (nr/sitemap "T" nil)))
      (should (string-match-p "\\* Definições\n[^*]*Conjunto" idx))
      (should (string-search "data-tipo=\"definicao\"" idx))
      (should (string-search "class=\"chip\"" idx))
      (should (string-search "href=\"/estudo/definicoes/conjunto.html\"" idx))
      (should (string-search "coleção de objetos" idx))
      (should-not (string-search "Magma" idx))
      (should-not (string-search "Segredo" idx)))
    (should (equal (nr/--texto-plano "Um *conjunto* e [[id:x][link]]")
                   "Um conjunto e link"))))

;;;; Ontologia, referências e citações

(defun nr-test--criar-refs (raiz)
  (nr-test--escrever
   raiz "referencias/pierce-2002-tapl.org"
   '(":PROPERTIES:" ":ID: ref-tapl" ":END:" "#+TITLE: Types and Programming Languages"
     "#+NOTE_TYPE: referencia" "#+REF_TIPO: livro" "#+REF_AUTOR: Pierce, Benjamin C."
     "#+REF_ANO: 2002" "#+REF_EDITORA: MIT Press" "#+REF_LOCAL: Cambridge"
     "#+FILETAGS: :referencia:publish:" "* Resumo" "Livro."))
  (nr-test--escrever
   raiz "referencias/privada-2020-obra.org"
   '(":PROPERTIES:" ":ID: ref-priv" ":END:" "#+TITLE: Obra & Cia_1"
     "#+NOTE_TYPE: referencia" "#+REF_AUTOR: Silva, Ana" "#+REF_ANO: 2020"
     "#+FILETAGS: :referencia:" "* Resumo" "x"))
  (nr-test--escrever
   raiz "ml/cita.org"
   '(":PROPERTIES:" ":ID: id-cita" ":END:" "#+TITLE: Estudo com citações"
     "#+FILETAGS: :publish:" "* Texto"
     "Veja [[cita:pierce-2002-tapl::p. 1]] e [[cita:privada-2020-obra::cap. 2, § 3]]."
     ""
     "#+ATTR_CITA: :ref pierce-2002-tapl :cap 1.1 :pag 1 :lang en"
     "#+begin_quote"
     "Modern software engineering recognizes /formal methods/."
     "#+end_quote"
     ""
     "Alguns métodos formais são a lógica de Hoare."
     ""
     "#+begin_src org"
     "#+ATTR_CITA: :ref pierce-2002-tapl"
     "#+begin_quote"
     "dentro do código, não deve mudar"
     "#+end_quote"
     "#+end_src")))

(defun nr-test--criar-ontologia (raiz)
  "Conceito com definição (fonte), formalização, uma faceta privada e um autor."
  (nr-test--criar-refs raiz)
  (nr-test--escrever
   raiz "fontes/autores/pierce-benjamin.org"
   '(":PROPERTIES:" ":ID: autor-pierce" ":END:" "#+TITLE: Pierce, Benjamin C."
     "#+NOTE_TYPE: autor" "#+FILETAGS: :autor:publish:"
     "* Obras" "#+BEGIN: obras-do-autor" "#+END:"))
  (nr-test--escrever
   raiz "estudo/conceitos/sistemas-de-tipos.org"
   '(":PROPERTIES:" ":ID: c-tipos" ":END:" "#+TITLE: Sistemas de tipos"
     "#+NOTE_TYPE: conceito" "#+FILETAGS: :tipos:publish:"
     "* Facetas" "#+BEGIN: facetas-do-conceito" "#+END:"))
  (nr-test--escrever
   raiz "estudo/definicoes/tipos-def.org"
   '(":PROPERTIES:" ":ID: d-tipos" ":END:" "#+TITLE: Sistemas de tipos (definição)"
     "#+NOTE_TYPE: definicao" "#+CONCEITO: [[id:c-tipos]]" "#+FONTE: pierce-2002-tapl"
     "#+FILETAGS: :tipos:publish:" "* Texto" "Um sistema de tipos classifica termos."))
  (nr-test--escrever
   raiz "estudo/formalizacoes/tipos-form.org"
   '(":PROPERTIES:" ":ID: f-tipos" ":END:" "#+TITLE: Sistemas de tipos (formalização)"
     "#+NOTE_TYPE: formalizacao" "#+CONCEITO: c-tipos"
     "#+FILETAGS: :tipos:publish:" "* Texto" "Regras de tipagem."))
  (nr-test--escrever
   raiz "estudo/definicoes/tipos-secreta.org"
   '(":PROPERTIES:" ":ID: d-secreta" ":END:" "#+TITLE: Definição secreta"
     "#+NOTE_TYPE: definicao" "#+CONCEITO: [[id:c-tipos]]" "#+FILETAGS: :tipos:"
     "* Texto" "x")))

(ert-deftest nr-test-ontologia-tabela ()
  ;; as três tabelas de tipo concordam
  (dolist (e nr/ontologia)
    (let ((tp (car e)))
      (should (nr/--tipo-prop tp :cor))
      (should (nr/--tipo-prop tp :dir))
      (should (assoc tp nr/modelos))
      (should (assoc tp nr/tipos-de-nota))
      (should (assoc tp nr/sitemap-grupos))
      (should (assoc tp nr/rotulos-de-tipo))))
  (should (equal (nr/tipos-da-familia 'fundamento) '("definicao" "formalizacao" "realizacao")))
  (should (equal (nr/tipos-da-familia 'fonte) '("referencia" "autor")))
  (should (equal nr/tipos-conceituais (nr/tipos-da-familia 'fundamento)))
  (should (equal (nr/normalizar-tipo "Referência") "referencia"))
  (should (equal (nr/normalizar-tipo "author") "autor"))
  (should (member "referencia" nr/tags-genericas))
  ;; o índice do site tem um grupo por tipo, na ordem da ontologia
  (should (equal (car (nth 0 nr/sitemap-grupos)) "sintese"))
  (should (equal (car (car (last nr/sitemap-grupos))) nil)))

(ert-deftest nr-test-ref-formatacao ()
  (nr-test--com-vault
    (nr-test--criar-refs nr/vault)
    (nr-test--escrever
     nr/vault "referencias/art.org"
     '(":PROPERTIES:" ":ID: ref-art" ":END:" "#+TITLE: Um artigo" "#+NOTE_TYPE: referencia"
       "#+REF_TIPO: artigo" "#+REF_AUTOR: Lamport, Leslie; Shostak, Robert; Pease, Marshall"
       "#+REF_PERIODICO: ACM TOPLAS" "#+REF_VOLUME: 4" "#+REF_PAGINAS: 382-401"
       "#+REF_ANO: 1982" "#+REF_DOI: 10.1145/357172.357176"))
    (nr-test--escrever
     nr/vault "referencias/site.org"
     '(":PROPERTIES:" ":ID: ref-web" ":END:" "#+TITLE: Pagina" "#+NOTE_TYPE: referencia"
       "#+REF_TIPO: web" "#+REF_AUTOR: Org Mode" "#+REF_URL: https://orgmode.org"
       "#+REF_ACESSO: 2026-11-19"))
    (nr/indice-construir)
    (let ((livro (nr/ref-por-chave "pierce-2002-tapl"))
          (art (nr/ref-por-chave "art")) (web (nr/ref-por-chave "site")))
      (should (equal (nr/formatar-referencia livro)
                     "PIERCE, Benjamin C. /Types and Programming Languages/. Cambridge: MIT Press, 2002."))
      (should (equal (nr/ref-curta livro) "Pierce (2002)"))
      (should (equal (nr/ref-curta art) "Lamport et al. (1982)"))
      (should (equal (nr/formatar-referencia art)
                     "LAMPORT, Leslie; SHOSTAK, Robert; PEASE, Marshall. Um artigo. /ACM TOPLAS/, v. 4, p. 382-401, 1982. DOI: [[https://doi.org/10.1145/357172.357176][10.1145/357172.357176]]."))
      (should (equal (nr/formatar-referencia web)
                     "ORG MODE. /Pagina/. Disponível em: [[https://orgmode.org][https://orgmode.org]]. Acesso em: 2026-11-19.")))
    (should (equal (nr/formatar-localizador '(:cap "1.1" :pag "1")) "cap. 1.1, p. 1"))
    (should (equal (nr/formatar-localizador '(:pag "3-5")) "pp. 3–5"))
    (should (equal (nr/formatar-localizador '(:cap "1.10" :par "2")) "cap. 1.10, § 2"))
    (should (equal (nr/--parse-params ":ref a :cap 1.10 :autor \"B. Pierce\"")
                   '(:ref "a" :cap "1.10" :autor "B. Pierce")))))

(ert-deftest nr-test-autor-em-nota ()
  "#+REF_AUTOR: [[id:...]] usa o título da nota do autor; ref e autor se enxergam."
  (nr-test--com-vault
    (nr-test--criar-ontologia nr/vault)
    (nr-test--escrever
     nr/vault "referencias/pierce-2002-tapl.org"
     '(":PROPERTIES:" ":ID: ref-tapl" ":END:" "#+TITLE: Types and Programming Languages"
       "#+NOTE_TYPE: referencia" "#+REF_AUTOR: [[id:autor-pierce]]; Lee, Ana"
       "#+REF_ANO: 2002" "#+FILETAGS: :referencia:publish:" "* Resumo" "x"))
    (nr/indice-construir)
    (let ((ref (nr/ref-por-chave "pierce-2002-tapl"))
          (autor (nr/autor-por-chave "pierce-benjamin")))
      (should (equal (nr/ref-autores ref) '("Pierce, Benjamin C." "Lee, Ana")))
      (should (equal (nr/ref-curta ref) "Pierce e Lee (2002)"))
      (should (equal (nr/ref-autor-ids ref) '("autor-pierce")))
      (should (equal (nr-test--titulos (nr/obras-do-autor autor))
                     '("Types and Programming Languages")))
      ;; a referência linka o autor (grafo/backlinks)
      (should (member ref (nr/backlinks autor))))
    (nr/atualizar-dblocks)
    (let ((s (nr-test--ler (expand-file-name "fontes/autores/pierce-benjamin.org" nr/vault))))
      (should (string-search
               "- [[id:ref-tapl][Types and Programming Languages]] (2002)" s))
      (should-not (string-search "Obra & Cia" s)))
    (should (= 0 (nr/atualizar-dblocks)))))

(ert-deftest nr-test-citacoes-html ()
  (nr-test--com-vault
    (nr-test--criar-refs nr/vault)
    (nr/publicar)
    (let ((h (nr-test--site "ml/cita.html"))
          (r (nr-test--site "referencias/pierce-2002-tapl.html")))
      ;; inline: referência publicável vira link; privada vira texto, sem link
      (should (string-search "<cite class=\"cita\"><a href=\"/referencias/pierce-2002-tapl.html\">Pierce (2002)</a>, p. 1</cite>" h))
      (should (string-search "<cite class=\"cita\">Silva (2020), cap. 2, § 3</cite>" h))
      ;; bloco
      (should (string-search "<div class=\"citacao\"" h))
      (should (string-search "<blockquote lang=\"en\">" h))
      (should (string-search "<p class=\"fonte\">— Pierce, <cite><a href=\"/referencias/pierce-2002-tapl.html\">Types and Programming Languages</a></cite> (2002), cap. 1.1, p. 1</p>" h))
      ;; o bloco dentro de src não muda
      (should (string-search "#+ATTR_CITA: :ref pierce-2002-tapl" h))
      ;; lista de referências (só as citadas)
      (should (string-search "Referências" h))
      (should (string-search "PIERCE, Benjamin C." h))
      (should (string-search "SILVA, Ana" h))
      (should (string-search "content=\"Nicolas\"" h))
      ;; página da referência: ficha + "Citada em"
      (should (string-search "PIERCE, Benjamin C." r))
      (should (string-search "Estudo com citações" r))
      (should (string-search "Citada em" r))
      ;; a prévia da referência (hover) é a própria ficha
      (should (string-search "PIERCE, Benjamin C." (nr-test--site "previas.json"))))
    ;; a privada não ganha página nem prévia
    (should-not (file-exists-p (expand-file-name "referencias/privada-2020-obra.html" nr/saida)))
    (should-not (string-search "privada-2020-obra" (nr-test--site "previas.json")))
    ;; o índice do site tem o grupo Referências
    (should (string-match-p "Referências" (nr-test--site "index.html")))))

(ert-deftest nr-test-citacoes-latex ()
  (nr-test--com-vault
    (nr-test--criar-refs nr/vault)
    (nr/indice-construir)
    (let ((tex (nr-test--latex (expand-file-name "ml/cita.org" nr/vault))))
      (should (string-search "\\begin{citacao}" tex))
      (should (string-search "\\fonte{Pierce, \\textit{Types and Programming Languages} (2002), cap. 1.1, p. 1}" tex))
      (should (string-search "\\href{https://x.test/referencias/pierce-2002-tapl.html}{Pierce (2002)}, p. 1" tex))
      (should (string-search "Silva (2020), cap. 2, § 3" tex))
      (should (string-search "\\section{Referências}" tex))
      (should (string-search "PIERCE, Benjamin C." tex))
      (should (string-search "Obra \\& Cia\\_1" tex))
      (should (string-search "\\author{Nicolas}" tex)))))

(ert-deftest nr-test-citacoes-indice-e-links ()
  (nr-test--com-vault
    (nr-test--criar-refs nr/vault)
    (nr/indice-construir)
    (let ((ref (nr/nota-por-id "ref-tapl")) (est (nr/nota-por-id "id-cita")))
      (should (equal (nr/nota-links-ref est) '("pierce-2002-tapl" "privada-2020-obra")))
      (should (member est (nr/backlinks ref))))               ; "Citada em"
    (should-not (nr/links-erros))                            ; privada citada: só texto
    (should-not (nr/links-desconhecidos))
    (nr-test--escrever
     nr/vault "ml/quebrada.org"
     '(":PROPERTIES:" ":ID: id-q" ":END:" "#+TITLE: Q" "#+FILETAGS: :publish:" "* T"
       "[[cita:nao-existe::p. 1]]" "#+ATTR_CITA: :ref tambem-nao"
       "#+begin_quote" "x" "#+end_quote"))
    (nr/indice-construir)
    (let ((p (nr/links-desconhecidos)))                      ; só avisa: não quebra o build
      (should (seq-find (lambda (s) (string-search "referência desconhecida (nao-existe)" s)) p))
      (should (seq-find (lambda (s) (string-search "referência desconhecida (tambem-nao)" s)) p)))
    (should-not (nr/links-erros))))

(ert-deftest nr-test-facetas-do-conceito ()
  (nr-test--com-vault
    (nr-test--criar-ontologia nr/vault)
    (nr/indice-construir)
    (let ((c (nr/nota-por-id "c-tipos")))
      (should (equal (nr/nota-conceitos (nr/nota-por-id "d-tipos")) '("c-tipos")))
      (should (equal (nr/nota-conceitos (nr/nota-por-id "f-tipos")) '("c-tipos")))   ; id puro
      (should (equal (nr/nota-fontes (nr/nota-por-id "d-tipos")) '("pierce-2002-tapl")))
      (should (equal (nr-test--titulos (nr/facetas c t))
                     '("Sistemas de tipos (definição)" "Sistemas de tipos (formalização)")))
      (should (= 3 (length (nr/facetas c)))))          ; com a privada
    (nr/atualizar-dblocks)
    (let ((s (nr-test--ler (expand-file-name "estudo/conceitos/sistemas-de-tipos.org" nr/vault))))
      (should (string-search "- *Definições*\n  - [[id:d-tipos][Sistemas de tipos (definição)]] — Pierce (2002)" s))
      (should (string-search "- *Formalizações*\n  - [[id:f-tipos][Sistemas de tipos (formalização)]]" s))
      (should (string-search "/Faltam: realizações./" s))
      (should-not (string-search "secreta" s)))        ; faceta privada nunca vaza
    (should (= 0 (nr/atualizar-dblocks)))
    ;; a faceta linka o conceito: entra no grafo e nos backlinks
    (should (member (nr/nota-por-id "d-tipos") (nr/backlinks (nr/nota-por-id "c-tipos"))))))

(ert-deftest nr-test-ontologia-avisos ()
  (nr-test--com-vault
    (nr-test--criar-ontologia nr/vault)
    (nr-test--escrever
     nr/vault "estudo/definicoes/solta.org"
     '(":PROPERTIES:" ":ID: d-solta" ":END:" "#+TITLE: Solta" "#+NOTE_TYPE: definicao"
       "#+FILETAGS: :publish:" "* T" "x"))
    (nr-test--escrever
     nr/vault "estudo/formalizacoes/errada.org"
     '(":PROPERTIES:" ":ID: f-errada" ":END:" "#+TITLE: Errada" "#+NOTE_TYPE: formalizacao"
       "#+CONCEITO: [[id:id-retro]]" "#+FILETAGS: :publish:" "* T" "x"))
    (nr-test--escrever
     nr/vault "estudo/conceitos/vazio.org"
     '(":PROPERTIES:" ":ID: c-vazio" ":END:" "#+TITLE: Vazio" "#+NOTE_TYPE: conceito"
       "#+FILETAGS: :publish:" "* T" "x"))
    (nr-test--escrever
     nr/vault "fontes/referencias/sem-autor.org"
     '(":PROPERTIES:" ":ID: ref-sa" ":END:" "#+TITLE: Sem autor" "#+NOTE_TYPE: referencia"
       "#+FILETAGS: :publish:" "* T" "x"))
    (nr-test--escrever
     nr/vault "fontes/referencias/autor-errado.org"
     '(":PROPERTIES:" ":ID: ref-ae" ":END:" "#+TITLE: Autor errado" "#+NOTE_TYPE: referencia"
       "#+REF_AUTOR: [[id:c-tipos]]" "#+FILETAGS: :publish:" "* T" "x"))
    (nr/indice-construir)
    (let ((av (nr/ontologia-avisos t)))
      (cl-flet ((tem (re) (seq-some (lambda (s) (string-match-p re s)) av)))
        (should (tem "solta.org: definicao sem #\\+CONCEITO:"))
        (should (tem "solta.org: definição sem #\\+FONTE:"))
        (should (tem "errada.org: #\\+CONCEITO: id-retro é estudo, não conceito"))
        (should (tem "vazio.org: conceito sem nenhuma faceta"))
        (should (tem "sem-autor.org: referência sem #\\+REF_AUTOR:"))
        (should (tem "autor-errado.org: #\\+REF_AUTOR: c-tipos é conceito, não autor"))
        (should (tem "retropropagacao.org: estudo sem link para nenhum conceito"))
        (should (tem "sintese-ml.org: síntese sem link para nenhum estudo"))
        ;; o que está certo não é acusado
        (should-not (tem "tipos-def.org"))
        (should-not (tem "sistemas-de-tipos.org"))
        (should-not (tem "pierce-benjamin"))))
    ;; verificar-ontologia só avisa (nunca levanta erro)
    (should (nr/verificar-ontologia))))

(ert-deftest nr-test-chave-duplicada ()
  (nr-test--com-vault
    (nr-test--criar-refs nr/vault)
    (nr-test--escrever
     nr/vault "outra/pierce-2002-tapl.org"
     '(":PROPERTIES:" ":ID: ref-dup" ":END:" "#+TITLE: Duplicada" "#+NOTE_TYPE: referencia"
       "#+REF_AUTOR: X, Y" "#+FILETAGS: :publish:" "* T" "x"))
    (nr/indice-construir)
    (should (seq-some (lambda (s) (string-match-p "chave duplicada \"pierce-2002-tapl\"" s))
                      (nr/ontologia-avisos)))))

(ert-deftest nr-test-criar-referencia-autor-faceta ()
  (nr-test--com-vault
    (let* ((arq (nr/criar-nota "referencia" "Algebra"
                               :ref '(:tipo "livro" :autor "Lang, Serge" :ano "2002")
                               :base (nr/--chave-sugerida "Lang, Serge" "2002" "Algebra")
                               :tags '("referencia")))
           (n (nr/nota-ler arq)))
      (should (string-suffix-p "fontes/referencias/lang-2002-algebra.org" arq))
      (should (equal (nr/nota-tipo n) "referencia"))
      (should (equal (plist-get (nr/nota-ref n) :autor) "Lang, Serge"))
      (should (equal (plist-get (nr/nota-ref n) :ano) "2002"))
      (should-not (nr/nota-publicavel n)))
    (let ((n (nr/nota-ler (nr/criar-nota "autor" "Lang, Serge" :tags '("autor")))))
      (should (equal (nr/nota-tipo n) "autor"))
      (should (string-suffix-p "fontes/autores/lang-serge.org" (nr/nota-arquivo n)))
      (should (string-search "#+BEGIN: obras-do-autor" (nr-test--ler (nr/nota-arquivo n)))))
    (let* ((arq (nr/criar-nota "definicao" "Grupo (definição)" :conceito "c-grupo"
                               :fonte "lang-2002-algebra" :publicar t))
           (n (nr/nota-ler arq)))
      (should (string-suffix-p "estudo/definicoes/grupo-definicao.org" arq))
      (should (equal (nr/nota-conceitos n) '("c-grupo")))
      (should (equal (nr/nota-fontes n) '("lang-2002-algebra")))
      (should (nr/nota-publicavel n)))
    (let ((n (nr/nota-ler (nr/criar-nota "conceito" "Grupo"))))
      (should (string-search "#+BEGIN: facetas-do-conceito"
                             (nr-test--ler (nr/nota-arquivo n)))))
    (should (equal (nr/--chave-sugerida "Pierce, Benjamin C." "2002" "Types and Programming")
                   "pierce-2002-types"))))

;;;; Imagens og:image

(ert-deftest nr-test-og-quebra-linhas ()
  (should (equal (nr/--quebrar-linhas "um dois tres quatro cinco" 10 3)
                 '("um dois" "tres" "quatro…")))
  (should (equal (nr/--quebrar-linhas "curto" 24 3) '("curto"))))

(ert-deftest nr-test-og-gera-png ()
  (skip-unless (nr/--conversor-svg))
  (nr-test--com-vault
    (nr/indice-construir)
    (let ((retro (nr/nota-por-id "id-retro")))
      (should (string-search "Retropropagação" (nr/og-svg retro)))
      (should (string-search "CRESCENDO" (nr/og-svg retro)))
      (should (equal (nr/og-caminho retro) "/og/ml/retropropagacao.png")))
    (should (= 3 (nr/gerar-og)))
    (with-temp-buffer
      (set-buffer-multibyte nil)
      (insert-file-contents-literally (expand-file-name "og/ml/retropropagacao.png" nr/saida) nil 0 4)
      (should (equal (buffer-string) "\211PNG")))))

;;; nr-test.el ends here
