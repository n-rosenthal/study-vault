;;; nr-core.el --- Configuração, caminhos e utilidades -*- lexical-binding: t; -*-

;; Gerado por tangle de org/01-nucleo.org. Edite o .org, não este arquivo.

;;; Code:

(require 'cl-lib)   ; cl-pushnew, cl-defstruct (usados em nr-index)
(require 'seq)      ; seq-some, seq-filter
(require 'subr-x)   ; string-trim, string-empty-p, string-remove-suffix

(defgroup nr nil
  "Pipeline de publicação org → PDF e web."
  :group 'org
  :prefix "nr/")

(defconst nr/projeto-dir
  (file-name-directory
   (directory-file-name
    (file-name-directory (or load-file-name buffer-file-name default-directory))))
  "Raiz deste projeto (diretório pai de lisp/).")

(defconst nr/assets-dir (expand-file-name "assets/" nr/projeto-dir)
  "Diretório com estilos LaTeX, CSS, JS e páginas estáticas.")

(defun nr/--diretorio-env (variavel padrao)
  "Diretório de VARIAVEL de ambiente, ou PADRAO, sempre com barra final."
  (file-name-as-directory (expand-file-name (or (getenv variavel) padrao))))

(defcustom nr/vault (nr/--diretorio-env "NR_VAULT" "~/org/roam/")
  "Raiz do vault de notas."
  :type 'directory :group 'nr)

(defcustom nr/saida (nr/--diretorio-env "NR_SAIDA" "~/site/public/")
  "Diretório onde o site é gerado."
  :type 'directory :group 'nr)

(defcustom nr/exports (nr/--diretorio-env "NR_EXPORTS" "~/org/exports/")
  "Onde ficam os PDFs avulsos (mantenha fora do vault)."
  :type 'directory :group 'nr)

(defcustom nr/cache (nr/--diretorio-env "NR_CACHE" "~/.cache/nr-publicacao/")
  "Cache do ox-publish."
  :type 'directory :group 'nr)

(defcustom nr/site-url
  (string-remove-suffix "/" (or (getenv "NR_SITE_URL") "https://n-rosenthal.github.io"))
  "URL base do site, sem barra final."
  :type 'string :group 'nr)

(defcustom nr/autor (or (getenv "NR_AUTOR") "n-rosenthal")
  "Autor usado nos documentos gerados."
  :type 'string :group 'nr)

(defcustom nr/titulo-do-site "study-vault"
  "Título do índice e do feed."
  :type 'string :group 'nr)

(defcustom nr/modo
  (if (equal (getenv "NR_MODO") "privado") 'privado 'publico)
  "Modo do pipeline.
`publico': só vai para o site a nota com a tag de publicar, fora dos
diretórios proibidos. `privado' (vault local, nunca na Internet): inclui
tudo, inclusive o diário, exceto notas com a tag de privada."
  :type '(choice (const publico) (const privado)) :group 'nr)

(defconst nr/--proibidos-publico
  '("diario" "private" "templates" "project-code" "_site" "node_modules"))

(defconst nr/--proibidos-privado '("_site" "node_modules" "exports"))

(defun nr/--proibidos-do-modo (&optional modo)
  "Diretórios proibidos padrão para MODO (padrão: `nr/modo')."
  (copy-sequence (if (eq (or modo nr/modo) 'privado)
                     nr/--proibidos-privado
                   nr/--proibidos-publico)))

(defcustom nr/diretorios-proibidos (nr/--proibidos-do-modo)
  "Diretórios (relativos ao vault) cujo conteúdo nunca vai para o site."
  :type '(repeat string) :group 'nr)

(defcustom nr/tag-publicar "publish"
  "Tag em #+FILETAGS: que torna uma nota publicável."
  :type 'string :group 'nr)

(defcustom nr/tag-privada "private"
  "Tag em #+FILETAGS: que impede a publicação, mesmo com a tag de publicar."
  :type 'string :group 'nr)

(defcustom nr/qr-codigo (not (eq nr/modo 'privado))
  "Se non-nil, o PDF de nota publicável traz QR code e URL da versão web."
  :type 'boolean :group 'nr)

;;;; Caminhos e privacidade
(defun nr/diretorio-proibido-p (arquivo)
  "Non-nil se ARQUIVO está em diretório proibido ou oculto do vault."
  (let ((rel (file-relative-name arquivo nr/vault)))
    (and (not (string-prefix-p ".." rel))
         (seq-some (lambda (d)
                     (or (member d nr/diretorios-proibidos)
                         (string-prefix-p "." d)))
                   (butlast (split-string rel "/" t))))))

(defun nr/regexp-diretorios-proibidos ()
  "Regexp (para :exclude do ox-publish) dos diretórios proibidos do vault.
O ox-publish compara o :exclude com o caminho *relativo* à raiz do projeto
(por exemplo \"private/x.org\"), então a regexp não contém o caminho do vault."
  (concat "\\`\\(?:.*/\\)?"
          "\\(?:" (mapconcat #'regexp-quote nr/diretorios-proibidos "\\|")
          "\\|\\.[^/]+\\)/"))

(defun nr/arquivos-org ()
  "Todos os .org do vault, sem descer em diretórios ocultos nem pegar backups."
  (mapcar #'expand-file-name   ; nr/vault pode ser "~/...": o índice usa caminhos absolutos
          (directory-files-recursively
           nr/vault "\\`[^.#][^/]*\\.org\\'" nil
           (lambda (dir)
             (not (string-prefix-p "." (file-name-nondirectory (directory-file-name dir))))))))

;;;; Ontologia dos tipos de nota
(defconst nr/ontologia
  '(("sintese"      :familia conhecimento :ordem 10 :rotulo "Síntese"      :plural "Sínteses"      :cor "#2e7d4f" :dir "sinteses/")
    ("estudo"       :familia conhecimento :ordem 20 :rotulo "Estudo"       :plural "Estudos"       :cor "#1f4e8c" :dir "estudos/")
    ("conceito"     :familia conhecimento :ordem 30 :rotulo "Conceito"     :plural "Conceitos"     :cor "#6a3d9a" :dir "estudo/conceitos/")
    ("definicao"    :familia fundamento   :ordem 40 :rotulo "Definição"    :plural "Definições"    :cor "#1f6f8b" :dir "estudo/definicoes/")
    ("formalizacao" :familia fundamento   :ordem 50 :rotulo "Formalização" :plural "Formalizações" :cor "#b5446e" :dir "estudo/formalizacoes/")
    ("realizacao"   :familia fundamento   :ordem 60 :rotulo "Realização"   :plural "Realizações"   :cor "#c2631a" :dir "estudo/realizacoes/")
    ("referencia"   :familia fonte        :ordem 70 :rotulo "Referência"   :plural "Referências"   :cor "#8a6d1f" :dir "fontes/referencias/")
    ("autor"        :familia fonte        :ordem 80 :rotulo "Autor"        :plural "Autores"       :cor "#5d6b3a" :dir "fontes/autores/")
    ("diario"       :familia diario       :ordem 90 :rotulo "Diário"       :plural "Diário"        :cor "#1f4e8c" :dir "diario/"))
  "Tipos de nota (#+NOTE_TYPE:) e suas propriedades. Veja a seção Ontologia.")

(defun nr/--tipo-prop (tipo prop)
  "Propriedade PROP de TIPO em `nr/ontologia', ou nil."
  (plist-get (cdr (assoc tipo nr/ontologia)) prop))

(defun nr/tipos-da-familia (familia)
  "Tipos de FAMILIA (símbolo), na ordem do índice."
  (mapcar #'car
          (sort (seq-filter (lambda (e) (eq (plist-get (cdr e) :familia) familia))
                            (copy-sequence nr/ontologia))
                (lambda (a b) (< (plist-get (cdr a) :ordem) (plist-get (cdr b) :ordem))))))

(defconst nr/tipos-conceituais '("definicao" "formalizacao" "realizacao")
  "Facetas de um conceito: enunciado, forma formal e implementação.")

(defconst nr/tipos-fonte '("referencia" "autor")
  "Tipos da família =fonte=.")

;;;; Texto
(defconst nr/sinonimos-tipo
  '(("definition" . "definicao")
    ("concept" . "conceito")
    ("study" . "estudo")
    ("synthesis" . "sintese")
    ("formalization" . "formalizacao")
    ("realization"   . "realizacao")
    ("reference" . "referencia")
    ("author" . "autor")
    ("journal" . "diario")
    ("síntese" . "sintese")
    ("diário" . "diario")
    ("definição" . "definicao")
    ("formalização" . "formalizacao")
    ("realização" . "realizacao")
    ("referência" . "referencia"))
  "Nomes alternativos de #+NOTE_TYPE: e seu nome canônico.")

(defconst nr/sinonimos-status
  '(("seed" . "semente") ("growing" . "crescendo") ("mature" . "madura")
    ("evergreen" . "madura"))
  "Nomes alternativos de #+STATUS: e seu nome canônico.")

(defun nr/normalizar-tipo (tipo)
  "TIPO em minúsculas, com sinônimos (study, journal...) trocados pelo canônico."
  (let ((tipo (downcase (string-trim (or tipo "estudo")))))
    (or (cdr (assoc tipo nr/sinonimos-tipo)) tipo)))

(defun nr/normalizar-status (status)
  "STATUS em minúsculas com sinônimos trocados pelo canônico; nil se vazio."
  (when (and status (not (string-empty-p (string-trim status))))
    (let ((s (downcase (string-trim status))))
      (or (cdr (assoc s nr/sinonimos-status)) s))))

(defun nr/escapar-html (texto)
  "Escapa TEXTO para uso em HTML/XML, inclusive em atributos."
  (let ((s (or texto "")))
    (dolist (par '(("&" . "&amp;") ("<" . "&lt;") (">" . "&gt;") ("\"" . "&quot;")) s)
      (setq s (replace-regexp-in-string (car par) (cdr par) s t t)))))

(defun nr/data-curta (texto)
  "AAAA-MM-DD contido em TEXTO, ou nil."
  (when (and texto (string-match "[0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}" texto))
    (match-string 0 texto)))

(defun nr/adicionar-hook-pre-export (funcao)
  "Registra FUNCAO (recebe BACKEND) antes do processamento de export.
Org >= 9.7 usa `org-export-before-processing-functions'; antes, `-hook'."
  (require 'ox)
  (add-hook (if (boundp 'org-export-before-processing-functions)
                'org-export-before-processing-functions
              'org-export-before-processing-hook)
            funcao))

(provide 'nr-core)
;;; nr-core.el ends here
