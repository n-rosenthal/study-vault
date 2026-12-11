# n-rosenthal.github.io

Site estático com as notas de estudo de Nicolas Rosenthal Dal Corso: métodos formais, álgebra, teoria de ordem e processamento de linguagem natural. Acesse em **https://n-rosenthal.github.io**.

## Este repositório é gerado

Nada aqui é escrito à mão. O conteúdo é produzido a partir das notas em org-mode do repositório [`study-vault`](https://github.com/n-rosenthal/study-vault) e substituído a cada deploy. **Alterações feitas diretamente aqui serão sobrescritas.** Para corrigir ou acrescentar algo, edite as notas no `study-vault`.

## O que o site tem

- notas de estudo e sínteses, com selo de maturidade (semente, crescendo, madura);
- busca local (Pagefind), backlinks e grafo de notas;
- feed Atom (`feed.xml`) e modo escuro.

## Como é gerado

O workflow `publicar.yml` do `study-vault` roda a cada push no `main`: exporta as notas com Emacs, indexa a busca e publica a saída neste repositório. Detalhes do pipeline: [`project-code/publishing`](https://github.com/n-rosenthal/study-vault/tree/main/project-code/publishing).
