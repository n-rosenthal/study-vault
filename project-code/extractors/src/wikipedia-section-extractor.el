;;; wikipedia-section-extractor.el --- Extrai seções da Wikipédia -*- lexical-binding: t; -*-

(require 'url)
(require 'url-util)
(require 'json)
(require 'cl-lib)
(require 'org)

(define-error 'wikipedia-api-retry
  "Wikipedia API: erro transitório (429 ou 5xx); retry possível")

(defvar wikipedia-api-url "https://en.wikipedia.org/w/api.php"
  "URL base da API da Wikipédia.")

(defvar wikipedia-api-user-agent
  (format "study-vault-extractor/0.1 (Emacs %s) contato@example.org"
          emacs-version)
  "User-Agent enviado à API da Wikipédia.
A política da Wikimedia exige identificação clara com contato;
sem isso, a API aplica 429 agressivamente.")

(defvar wikipedia-api-timeout 30
  "Timeout (segundos) para chamadas HTTP.")

(defvar wikipedia-api-min-interval 0.5
  "Intervalo mínimo (segundos) entre chamadas consecutivas à API.")

(defvar wikipedia-api-max-retries 4
  "Número máximo de tentativas em 429/5xx (incluindo a primeira).")

(defvar wikipedia-api-retry-delay 2.0
  "Delay base (segundos) entre tentativas; dobra a cada retry.")

(defvar wikipedia--last-call-time 0
  "Timestamp (float-time) da última chamada bem-sucedida.")

(defvar wikipedia-api-buffer-name "*wikipedia-section-extractor*"
  "Nome do buffer temporário de edição de seção.")

(defvar wikipedia-api-output-dir
  (expand-file-name "~/study-vault/estudo/sections/")
  "Diretório de saída para os arquivos gerados.")

(defvar wikipedia-api-output-file
  (expand-file-name "wikipedia_sections.jsonl" wikipedia-api-output-dir)
  "Arquivo JSONL onde as seções extraídas são armazenadas.")

(defvar wikipedia-api-output-org
  (expand-file-name "wikipedia_sections.org" wikipedia-api-output-dir)
  "Arquivo Org onde as seções editadas são inseridas.")

(defun wikipedia--build-query-string (params)
  "Constrói query string a partir de PARAMS.
PARAMS é lista de pares (KEY . VALUE). KEY pode ser símbolo ou string;
VALUE pode ser string, número ou símbolo (convertido via `format')."
  (mapconcat
   (lambda (pair)
     (let* ((raw-key (car pair))
            (raw-val (cdr pair))
            (key (if (symbolp raw-key) (symbol-name raw-key) raw-key))
            (val (if (stringp raw-val) raw-val (format "%s" raw-val))))
       (concat (url-hexify-string key)
               "="
               (url-hexify-string val))))
   params "&"))

(defun wikipedia-api--http-get (url)
  "Faz GET em URL com User-Agent configurado.
Retorna buffer ou nil em falha de rede."
  (let ((url-request-extra-headers
         (list (cons "User-Agent" wikipedia-api-user-agent))))
    (url-retrieve-synchronously url nil nil wikipedia-api-timeout)))

(defun wikipedia-api--call-once (action args)
  "Uma tentativa de chamada à API.
Sinaliza `wikipedia-api-retry' em 429/5xx; erro definitivo nos demais."
  (let* ((params (append (list (cons 'action action)
                               (cons 'format "json"))
                         args))
         (query-string (wikipedia--build-query-string params))
         (full-url (concat wikipedia-api-url "?" query-string))
         (json-object-type 'alist)
         (json-array-type 'list)
         (buf (wikipedia-api--http-get full-url)))
    (unless (buffer-live-p buf)
      (error "wikipedia-api-call: falha de rede ao conectar a %s"
             wikipedia-api-url))
    (unwind-protect
        (with-current-buffer buf
          (goto-char (point-min))
          (unless (looking-at "HTTP/[0-9.]+ \\([0-9]+\\)")
            (error "wikipedia-api-call: resposta HTTP malformada"))
          (let ((code (string-to-number (match-string 1))))
            (cond
             ((and (>= code 200) (< code 300))
              (goto-char (point-min))
              (unless (re-search-forward "^$" nil t)
                (error "wikipedia-api-call: cabeçalho HTTP malformado"))
              (json-read))
             ((or (= code 429) (>= code 500))
              (signal 'wikipedia-api-retry (list (format "HTTP %d" code))))
             (t
              (error "wikipedia-api-call: HTTP %d de %s" code full-url)))))
      (when (buffer-live-p buf)
        (kill-buffer buf)))))

(defun wikipedia-api-call (action &optional args)
  "Chama a API da Wikipédia com ACTION e ARGS.
ACTION é string (\"query\", \"parse\"). ARGS é lista de pares (KEY . VALUE)
ou nil. Retorna a resposta JSON parseada como alist."
  (unless (stringp action)
    (error "wikipedia-api-call: ACTION deve ser string, recebeu: %S" action))
  (unless (listp args)
    (error "wikipedia-api-call: ARGS deve ser lista ou nil, recebeu: %S" args))
  ;; Rate-limit: garante intervalo mínimo entre chamadas.
  (let ((elapsed (- (float-time) wikipedia--last-call-time)))
    (when (< elapsed wikipedia-api-min-interval)
      (sleep-for (- wikipedia-api-min-interval elapsed))))
  (let ((attempt 1)
        (delay wikipedia-api-retry-delay)
        result)
    (while (and (null result) (<= attempt wikipedia-api-max-retries))
      (condition-case err
          (setq result (wikipedia-api--call-once action args))
        (wikipedia-api-retry
         (if (< attempt wikipedia-api-max-retries)
             (progn
               (message "wikipedia-api-call: tentativa %d/%d falhou (%s); retry em %.1fs"
                        attempt wikipedia-api-max-retries (cadr err) delay)
               (sleep-for delay)
               (setq delay (* delay 2))
               (setq attempt (1+ attempt)))
           (error "wikipedia-api-call: %s após %d tentativas"
                  (cadr err) wikipedia-api-max-retries)))))
    (setq wikipedia--last-call-time (float-time))
    result))

(defun wikipedia-get-page-data (title)
  "Obtém metadados das seções, wikitexto completo e URL canônica de TITLE.
Usa UMA chamada: `action=parse&prop=sections|wikitext&redirects=1'.
Retorna plist (:title :sections :wikitext :url), ou nil se a página não existir."
  (let* ((result (wikipedia-api-call "parse"
                                     `((page . ,title)
                                       (prop . "sections|wikitext")
                                       (redirects . "1"))))
         (parse (alist-get 'parse result))
         (err (alist-get 'error result)))
    (when (or err (null parse))
      (cl-return-from wikipedia-get-page-data nil))
    (let* ((resolved (alist-get 'title parse))
           (sections-raw (alist-get 'sections parse))
           (wikitext (or (alist-get '* (alist-get 'wikitext parse)) ""))
           (url (format "https://en.wikipedia.org/wiki/%s"
                        (url-hexify-string
                         (replace-regexp-in-string " " "_" resolved)
                         '(?\/)))))
      (list :title resolved
            :sections (mapcar (lambda (s)
                                (cons (string-to-number (alist-get 'index s))
                                      (alist-get 'line s)))
                              sections-raw)
            :wikitext wikitext
            :url url))))

(defun wikipedia--parse-heading (line)
  "Interpreta LINE como cabeçalho wiki. Retorna (LEVEL . NAME) ou nil."
  (when (string-match "^=\\(=\\{0,5\\}\\)[ \t]*\\([^=][^=\n]*?\\)[ \t]*=\\(=\\{0,5\\}\\)[ \t]*$"
                      line)
    (let ((left (1+ (length (match-string 1 line))))
          (name (string-trim (match-string 2 line)))
          (right (1+ (length (match-string 3 line)))))
      (when (= left right)
        (cons left name)))))

(defun wikipedia--split-wikitext (wikitext)
  "Divide WIKITEXT em (LEAD . SECTIONS).
SECTIONS é lista de (NAME . CONTENT) em ordem de documento.
CONTENT inclui subseções (semântica equivalente a `section=N' da API)."
  (let* ((lines (split-string (or wikitext "") "\n"))
         (n (length lines))
         (headings (cl-loop for line in lines
                            for i from 0
                            for parsed = (wikipedia--parse-heading line)
                            when parsed collect (cons i parsed)))
         (lead-end (if headings (car (car headings)) n))
         (lead (string-join (cl-subseq lines 0 lead-end) "\n"))
         (sections nil)
         (k 0))
    (dolist (heading headings)
      (let* ((idx (car heading))
             (lvl (car (cdr heading)))
             (name (cdr (cdr heading)))
             (rest (nthcdr (1+ k) headings))
             (end-idx (or (cl-loop for h2 in rest
                                   for lvl2 = (car (cdr h2))
                                   when (<= lvl2 lvl) return (car h2))
                          n))
             (content (if (<= (1+ idx) end-idx)
                          (string-join (cl-subseq lines (1+ idx) end-idx) "\n")
                        "")))
        (push (cons name content) sections))
      (setq k (1+ k)))
    (cons lead (nreverse sections))))

(defun wikipedia-api-search-first (query)
  "Retorna o título do primeiro resultado de busca para QUERY, ou nil."
  (let* ((result (wikipedia-api-call "query"
                                     `((list . "search")
                                       (srsearch . ,query)
                                       (srlimit . "1"))))
         (hits (alist-get 'search (alist-get 'query result))))
    (when hits
      (alist-get 'title (car hits)))))

(defun wikipedia-get-sections (title)
  "Retorna lista de pares (ÍNDICE . NOME) das seções de TITLE.
Usa cache se TITLE coincide com a página carregada; senão, chama a API."
  (if (and wikipedia-current-sections
           (equal title wikipedia-current-title))
      wikipedia-current-sections
    (let* ((result (wikipedia-api-call "parse"
                                       `((page . ,title)
                                         (prop . "sections"))))
           (sections (alist-get 'sections (alist-get 'parse result))))
      (mapcar (lambda (s)
                (cons (string-to-number (alist-get 'index s))
                      (alist-get 'line s)))
              sections))))

(defun wikipedia-get-section-content (title index)
  "Retorna o wikitexto da seção INDEX (0 = lead) de TITLE.
Usa o wikitexto em cache se disponível; senão, chama a API."
  (if (and wikipedia-current-wikitext
           (equal title wikipedia-current-title))
      (let ((split (wikipedia--split-wikitext wikipedia-current-wikitext)))
        (if (<= index 0)
            (car split)
          (let ((pair (nth (1- index) (cdr split))))
            (or (cdr pair) ""))))
    (let* ((result (wikipedia-api-call "parse"
                                       `((page . ,title)
                                         (section . ,(number-to-string index))
                                         (prop . "wikitext"))))
           (wikitext (alist-get '* (alist-get 'wikitext (alist-get 'parse result)))))
      wikitext)))

(defun wikipedia-get-page-url (title)
  "Retorna URL canônica de TITLE.
Usa cache se disponível; senão, constrói a partir do título."
  (if (and wikipedia-current-url
           (equal title wikipedia-current-title))
      wikipedia-current-url
    (format "https://en.wikipedia.org/wiki/%s"
            (url-hexify-string
             (replace-regexp-in-string " " "_" title)
             '(?\/)))))

(defun wikipedia-write-sections-to-jsonl (title &optional filename)
  "Grava todas as seções de TITLE em FILENAME (JSONL).
Usa o wikitexto em cache: zero chamadas de rede."
  (unless (and wikipedia-current-wikitext
               (equal title wikipedia-current-title))
    (user-error "wikipedia-write-sections-to-jsonl: página '%s' não está em cache; rode `wikipedia-api-load' antes"
                title))
  (let* ((filename (or filename wikipedia-api-output-file))
         (split (wikipedia--split-wikitext wikipedia-current-wikitext))
         (sections-contents (cdr split)))
    (make-directory (file-name-directory filename) t)
    (with-temp-file filename
      (dolist (pair wikipedia-current-sections)
        (let* ((idx (car pair))
               (name (cdr pair))
               (content-pair (nth (1- idx) sections-contents))
               (content (or (cdr content-pair) "")))
          (insert (json-encode `((section . ,name)
                                 (index . ,idx)
                                 (content . ,content))))
          (insert "\n"))))))

(defvar wikipedia-current-title nil
  "Título resolvido da página atualmente carregada.")

(defvar wikipedia-current-sections nil
  "Lista de pares (ÍNDICE . NOME) da página atualmente carregada.")

(defvar wikipedia-current-wikitext nil
  "Wikitexto completo da página atualmente carregada.")

(defvar wikipedia-current-url nil
  "URL canônica da página atualmente carregada.")

(defvar wikipedia-editing-section nil
  "Seção atualmente em edição (par ÍNDICE . NOME), ou nil.")

;;;###autoload
(defun wikipedia-api-load (title)
  "Carrega TITLE, extrai seções e persiste em JSONL.
Se a página exata não existir, tenta o primeiro resultado de busca."
  (interactive "sTítulo da página da Wikipédia: ")
  (let* ((data (wikipedia-get-page-data title))
         (data (or data
                   (when-let ((hit (wikipedia-api-search-first title)))
                     (message "Título '%s' não existe; usando resultado da busca: '%s'"
                              title hit)
                     (wikipedia-get-page-data hit)))))
    (unless data
      (user-error "Página não encontrada: %s" title))
    (setq wikipedia-current-title (plist-get data :title))
    (setq wikipedia-current-sections (plist-get data :sections))
    (setq wikipedia-current-wikitext (plist-get data :wikitext))
    (setq wikipedia-current-url (plist-get data :url))
    (wikipedia-write-sections-to-jsonl wikipedia-current-title)
    (message "Carregadas %d seções de '%s' (salvas em %s)"
             (length wikipedia-current-sections)
             wikipedia-current-title
             wikipedia-api-output-file)))

;;;###autoload
(defun wikipedia-load (title)
  "Alias de `wikipedia-api-load'."
  (interactive "sTítulo da página da Wikipédia: ")
  (wikipedia-api-load title))

(defun wikipedia-select-section ()
  "Seleciona uma seção interativamente.
Retorna o par (ÍNDICE . NOME) escolhido."
  (interactive)
  (unless wikipedia-current-sections
    (user-error "Nenhuma página carregada — rode `wikipedia-api-load' antes"))
  (let* ((names (mapcar #'cdr wikipedia-current-sections))
         (selected (completing-read "Selecione a seção: " names)))
    (cl-find-if (lambda (s) (string= (cdr s) selected))
                wikipedia-current-sections)))

;;;###autoload
(defun wikipedia-edit-section (section)
  "Edita SECTION (par ÍNDICE . NOME) no buffer de edição."
  (interactive (list (wikipedia-select-section)))
  (when (null section)
    (user-error "Nenhuma seção selecionada"))
  (setq wikipedia-editing-section section)
  (let* ((index (car section))
         (content (wikipedia-get-section-content wikipedia-current-title index)))
    (with-current-buffer (get-buffer-create wikipedia-api-buffer-name)
      (erase-buffer)
      (insert (or content ""))
      (text-mode)
      (display-buffer (current-buffer)))))

;;;###autoload
(defun wikipedia-insert-section-to-org (&optional section)
  "Insere SECTION (ou a última editada) em um arquivo Org.
Se SECTION e `wikipedia-editing-section' forem nil, prompt para escolher."
  (interactive)
  (let ((section (or section
                     wikipedia-editing-section
                     (wikipedia-select-section))))
    (when (null section)
      (user-error "Nenhuma seção disponível"))
    (let* ((index (car section))
           (name (cdr section))
           (content (with-current-buffer (get-buffer-create wikipedia-api-buffer-name)
                      (buffer-string)))
           (url (wikipedia-get-page-url wikipedia-current-title))
           (file wikipedia-api-output-org))
      (make-directory (file-name-directory file) t)
      (with-current-buffer (find-file-noselect file)
        (org-mode)
        (goto-char (point-max))
        (insert (format "* %s\n" name))
        (org-set-property "SOURCE" "Wikipedia")
        (org-set-property "URL" url)
        (org-set-property "SECTION-INDEX" (number-to-string index))
        (insert content "\n")))))

;;;###autoload
(defun wikipedia-api-selftest ()
  "Testa o fluxo completo com a página \"Emacs\".
Útil para validar instalação e detectar 429/User-Agent."
  (interactive)
  (message "1) Chamada crua (query)...")
  (let ((raw (wikipedia-api-call "query" '((titles . "Emacs")))))
    (unless (alist-get 'query raw)
      (error "Falha: resposta sem :query"))
    (message "   OK: %d chaves" (length raw)))
  (message "2) Fetch combinado (parse sections|wikitext)...")
  (let ((data (wikipedia-get-page-data "Emacs")))
    (unless data
      (error "Falha: wikipedia-get-page-data retornou nil"))
    (message "   OK: título='%s', %d seções, wikitext=%d chars"
             (plist-get data :title)
             (length (plist-get data :sections))
             (length (plist-get data :wikitext))))
  (message "3) Load completo + JSONL...")
  (wikipedia-api-load "Emacs")
  (unless wikipedia-current-sections
    (error "Falha: nenhuma seção carregada"))
  (message "   OK: %d seções carregadas" (length wikipedia-current-sections))
  (message "4) Extração local da seção 1...")
  (let ((content (wikipedia-get-section-content wikipedia-current-title 1)))
    (unless (and content (> (length content) 0))
      (error "Falha: seção 1 vazia"))
    (message "   OK: %d chars" (length content)))
  (message "wikipedia-api-selftest: PASSOU"))
