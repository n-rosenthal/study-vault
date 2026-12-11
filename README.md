# study-vault

Notas de estudo em [org-mode](https://orgmode.org/) sobre **métodos formais, álgebra, teoria de ordem e processamento de linguagem natural**, mais o pipeline em Emacs Lisp que transforma essas notas em **PDFs** e em um **site estático**.

O site publicado é gerado a partir deste repositório e enviado para [n-rosenthal.github.io](https://n-rosenthal.github.io).

## O que há aqui

| Pasta | Conteúdo |
|---|---|
| `estudo/conceitos/` | Notas curtas de conceito: conjuntos, relações, relações de equivalência e de ordem, reticulados, magmas e semigrupos, operações binárias, métricas. Várias têm versões de implementação em **Lean 4**, **Maude** e **Rust**. |
| `estudo/definicoes/` | Definições formais isoladas (conjunto, produto cartesiano, relação binária, grupo etc.). |
| `estudos/` | Estudos mais longos, em geral com formalização em Lean 4 e implementação em Rust: pré-ordens e diagramas de Hasse, grafos, reticulados e pontos fixos, anéis de polinômios, módulos e forma normal de Smith, álgebra booleana, produto tensorial, grupos de Galois, listas encadeadas. Também há notas de PLN, de IHC/UX e de transformação de texto, com scripts em `estudos/code/`. |
| `sinteses/` | Sínteses que juntam várias notas: introdução aos métodos formais, PLN, modelagem de tópicos. |
| `project-code/publishing/` | O pipeline de publicação (veja abaixo). |

As notas usam `#+FILETAGS`, `#+STATUS` (`semente`, `crescendo` ou `madura`) e `#+NOTE_TYPE` para controlar como são exportadas. Só vão para o site as notas com a tag `publish`; a tag `private` bloqueia a publicação.

## Pipeline de publicação

Em `project-code/publishing/` há um pipeline em Emacs Lisp literate que gera:

- PDFs das notas de estudo e das sínteses, via LuaLaTeX;
- um site estático com busca (Pagefind), backlinks, grafo global e local, selo de maturidade, feed Atom e modo escuro.

O código-fonte está nos arquivos `org/*.org`; o diretório `lisp/` e os demais arquivos são gerados por *tangle* e não devem ser editados à mão. A documentação completa está em [`project-code/publishing/README.org`](project-code/publishing/README.org).

Comandos principais (a partir de `project-code/publishing/`):

```bash
make tangle   # regenera lisp/, assets/ e scripts a partir dos .org
make test     # roda os testes ERT (test/nr-test.el)
make build    # gera o site em _site/
```

Requisitos: Emacs com Org 9.6 ou superior; para PDF, LuaLaTeX e `latexmk`; para a busca, Node.

## Publicação automática

O workflow [`.github/workflows/publicar.yml`](.github/workflows/publicar.yml) roda a cada push no `main`: instala as dependências, executa os testes, gera o site, indexa a busca e publica o resultado no repositório do site. Antes de publicar, ele confere que nenhum conteúdo de `diario/` ou `private/` entrou na saída.

O deploy usa o segredo `DEPLOY_KEY` do repositório.

## Licença

Ainda não definida. Até que seja, todos os direitos reservados ao autor.
