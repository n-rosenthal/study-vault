;;; nr-ontologia.el --- Facetas, obras e verificação da ontologia -*- lexical-binding: t; -*-

;; Gerado por tangle de org/07-referencias-e-ontologia.org. Edite o .org, não este arquivo.

;;; Code:

(require 'nr-core)
(require 'nr-index)
(require 'nr-refs)
(require 'nr-sinteses)
(require 'org)

(defun nr/--link-de-nota (nota)
  "Link Org para NOTA (por id, ou por arquivo se ela não tem id)."
  (let ((titulo (nr/--sem-colchetes (nr/nota-titulo nota))))
    (if (nr/nota-id nota)
        (format "[[id:%s][%s]]" (nr/nota-id nota) titulo)
      (format "[[file:%s][%s]]"
              (file-relative-name (nr/nota-arquivo nota)
                                  (file-name-directory (or (buffer-file-name)
                                                           default-directory)))
              titulo))))

(defun nr/--por-titulo (notas)
  (sort (copy-sequence notas)
        (lambda (a b) (string< (downcase (nr/nota-titulo a)) (downcase (nr/nota-titulo b))))))

(defun nr/facetas (conceito &optional so-publicaveis)
  "Facetas (definição, formalização, realização) que apontam para CONCEITO."
  (nr/--por-titulo
   (seq-filter (lambda (n)
                 (and (member (nr/nota-tipo n) nr/tipos-conceituais)
                      (seq-intersection (nr/nota-conceitos n) (nr/nota-ids conceito) #'equal)
                      (or (not so-publicaveis) (nr/nota-publicavel n))))
               (nr/notas))))

(defun nr/--fonte-curta (nota)
  "\" — Peirce (2002)\" para as fontes de NOTA (definição), ou \"\"."
  (let ((fs (delq nil (mapcar (lambda (k)
                                (if-let* ((r (nr/ref-por-chave k)))
                                    (nr/ref-curta r)
                                  k))
                              (nr/nota-fontes nota)))))
    (if fs (concat " — " (string-join fs "; ")) "")))

(defun org-dblock-write:facetas-do-conceito (params)
  "Lista as facetas do conceito atual (veja org/07-referencias-e-ontologia.org)."
  (let* ((arq (and (buffer-file-name) (expand-file-name (buffer-file-name))))
         (nota (and arq (nr/nota-por-arquivo arq)))
         (so-pub (if (plist-member params :somente-publicaveis)
                     (plist-get params :somente-publicaveis) t))
         (cobertura (if (plist-member params :cobertura) (plist-get params :cobertura) t)))
    (unless (and nota (equal (nr/nota-tipo nota) "conceito"))
      (user-error "facetas-do-conceito só vale numa nota de tipo conceito"))
    (let ((todas (nr/facetas nota so-pub)) linhas faltam)
      (dolist (tp nr/tipos-conceituais)
        (let ((itens (seq-filter (lambda (n) (equal (nr/nota-tipo n) tp)) todas)))
          (if itens
              (progn
                (push (format "- *%s*" (nr/--tipo-prop tp :plural)) linhas)
                (dolist (n itens)
                  (push (concat "  - " (nr/--link-de-nota n) (nr/--fonte-curta n)) linhas)))
            (push (downcase (nr/--tipo-prop tp :plural)) faltam))))
      (insert (if linhas (string-join (nreverse linhas) "\n") "/(nenhuma faceta ainda)/"))
      (when (and cobertura faltam)
        (insert (format "\n\n/Faltam: %s./" (string-join (nreverse faltam) ", ")))))))

(defun nr/obras-do-autor (autor &optional so-publicaveis)
  "Referências cujo #+REF_AUTOR: linka AUTOR (ou repete o nome dele)."
  (nr/--por-titulo
   (seq-filter
    (lambda (n)
      (and (equal (nr/nota-tipo n) "referencia")
           (or (not so-publicaveis) (nr/nota-publicavel n))
           (or (seq-intersection (nr/ref-autor-ids n) (nr/nota-ids autor) #'equal)
               (seq-some (lambda (nome) (string= (downcase nome) (downcase (nr/nota-titulo autor))))
                         (nr/ref-autores n)))))
    (nr/notas))))

(defun org-dblock-write:obras-do-autor (params)
  "Lista as referências do autor atual (veja org/07-referencias-e-ontologia.org)."
  (let* ((arq (and (buffer-file-name) (expand-file-name (buffer-file-name))))
         (nota (and arq (nr/nota-por-arquivo arq)))
         (so-pub (if (plist-member params :somente-publicaveis)
                     (plist-get params :somente-publicaveis) t)))
    (unless (and nota (equal (nr/nota-tipo nota) "autor"))
      (user-error "obras-do-autor só vale numa nota de tipo autor"))
    (let ((obras (nr/obras-do-autor nota so-pub)))
      (insert
       (if obras
           (mapconcat (lambda (n)
                        (concat "- " (nr/--link-de-nota n)
                                (when-let* ((a (nr/--ref-campo n :ano))) (format " (%s)" a))))
                      obras "\n")
         "/(nenhuma obra cadastrada)/")))))

(defun nr/--tipo-do-id (id)
  (when-let* ((n (nr/nota-por-id id))) (nr/nota-tipo n)))

(defun nr/--linka-tipo-p (nota tipos)
  "Non-nil se NOTA linka alguma nota cujo tipo está em TIPOS."
  (seq-some (lambda (id) (member (nr/--tipo-do-id id) tipos)) (nr/nota-links-id nota)))

(defun nr/ontologia-avisos (&optional so-publicaveis)
  "Avisos de ontologia (strings). Com SO-PUBLICAVEIS, só notas publicáveis."
  (let (av)
    (dolist (n (nr/notas so-publicaveis))
      (let* ((tipo (nr/nota-tipo n)) (rel (nr/nota-rel n))
             (aviso (lambda (fmt &rest args)
                      (push (format "%s: %s" rel (apply #'format fmt args)) av))))
        (cond
         ((member tipo nr/tipos-conceituais)
          (if (null (nr/nota-conceitos n))
              (funcall aviso "%s sem #+CONCEITO:" tipo)
            (dolist (id (nr/nota-conceitos n))
              (let ((tp (nr/--tipo-do-id id)))
                (cond ((null tp) (funcall aviso "#+CONCEITO: id inexistente (%s)" id))
                      ((not (equal tp "conceito"))
                       (funcall aviso "#+CONCEITO: %s é %s, não conceito" id tp))))))
          (when (and (equal tipo "definicao") (null (nr/nota-fontes n)))
            (funcall aviso "definição sem #+FONTE:")))
         ((equal tipo "conceito")
          (unless (nr/facetas n)
            (funcall aviso "conceito sem nenhuma faceta (definição, formalização ou realização)")))
         ((equal tipo "estudo")
          (unless (nr/--linka-tipo-p n (cons "conceito" nr/tipos-conceituais))
            (funcall aviso "estudo sem link para nenhum conceito")))
         ((equal tipo "sintese")
          (unless (nr/--linka-tipo-p n '("estudo"))
            (funcall aviso "síntese sem link para nenhum estudo")))
         ((equal tipo "referencia")
          (let ((ids (nr/ref-autor-ids n)))
            (if (and (null ids) (null (nr/ref-autores n)))
                (funcall aviso "referência sem #+REF_AUTOR:")
              (dolist (id ids)
                (let ((tp (nr/--tipo-do-id id)))
                  (cond ((null tp) (funcall aviso "#+REF_AUTOR: id inexistente (%s)" id))
                        ((not (equal tp "autor"))
                         (funcall aviso "#+REF_AUTOR: %s é %s, não autor" id tp))))))))))) 
    (dolist (d nr/indice--chaves-duplicadas)
      (push (format "chave duplicada \"%s\": %s" (car d)
                    (mapconcat (lambda (a) (file-relative-name a nr/vault)) (cdr d) ", "))
            av))
    (nreverse av)))

;;;###autoload
(defun nr/verificar-ontologia ()
  "Mostra os avisos de ontologia (não quebram nada). Sem avisos: \"Ontologia OK\"."
  (interactive)
  (nr/indice-construir)
  (let ((av (nr/ontologia-avisos)))
    (cond
     ((null av) (message "Ontologia OK") nil)
     (noninteractive
      (message "AVISO — ontologia (%d):\n%s" (length av) (mapconcat #'identity av "\n"))
      av)
     (t
      (with-current-buffer (get-buffer-create "*nr-ontologia*")
        (erase-buffer)
        (insert (format "=== Ontologia: %d aviso(s) ===\n" (length av))
                (mapconcat #'identity av "\n") "\n"))
      (pop-to-buffer "*nr-ontologia*")
      av))))

(provide 'nr-ontologia)
;;; nr-ontologia.el ends here
