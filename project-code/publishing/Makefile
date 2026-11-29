.RECIPEPREFIX := >
EMACS ?= emacs
VAULT ?= $(HOME)/org/roam

PORTA ?= 8080
NR_SAIDA ?= $(HOME)/site/public

.PHONY: tangle test compile build servir clean instalar-ci

tangle:
> $(EMACS) -Q --batch -l scripts/tangle.el

test: tangle
> $(EMACS) -Q --batch -l test/nr-test.el -f ert-run-tests-batch-and-exit

compile: tangle
> $(EMACS) -Q --batch -L lisp --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile lisp/*.el
> rm -f lisp/*.elc

build: tangle
> $(EMACS) -Q --batch -l scripts/build.el

servir:
> @echo "Servindo $(NR_SAIDA) em http://localhost:$(PORTA) (Ctrl+C para parar)"
> python3 -m http.server $(PORTA) --bind 127.0.0.1 --directory "$(NR_SAIDA)"

clean:
> rm -f lisp/*.elc

instalar-ci:
> mkdir -p $(VAULT)/.github/workflows
> cp .github/workflows/publicar.yml $(VAULT)/.github/workflows/publicar.yml
> @echo "Workflow copiado para $(VAULT)/.github/workflows/. Ajuste PUBLISHING_DIR e NR_SITE_URL."
