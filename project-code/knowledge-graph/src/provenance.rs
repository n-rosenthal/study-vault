//! Proveniência de elementos do grafo.

use std::path::Path;

/// Origem documental ou computacional de uma aresta.
///
/// O tipo não depende de Org-mode. `source` pode representar
/// um caminho, uma URL, um identificador de registro ou
/// qualquer outra referência à fonte.
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub struct EdgeProvenance {
    source: String,
    line: Option<usize>,
    column: Option<usize>,
}

impl EdgeProvenance {
    /// Cria uma nova proveniência.
    ///
    /// A linha e a coluna são opcionais porque nem todas
    /// as fontes oferecem localização textual.
    pub fn new(source: impl Into<String>, line: Option<usize>, column: Option<usize>) -> Self {
        Self {
            source: source.into(),
            line,
            column,
        }
    }

    /// Cria uma proveniência associada a um caminho.
    pub fn from_path(path: impl AsRef<Path>, line: Option<usize>, column: Option<usize>) -> Self {
        Self::new(
            path.as_ref().to_string_lossy().replace('\\', "/"),
            line,
            column,
        )
    }

    /// Retorna a identificação da fonte.
    pub fn source(&self) -> &str {
        &self.source
    }

    /// Retorna a linha de origem, numerada a partir de 1.
    pub fn line(&self) -> Option<usize> {
        self.line
    }

    /// Retorna a coluna de origem, numerada a partir de 1.
    pub fn column(&self) -> Option<usize> {
        self.column
    }

    /// Retorna a localização textual, quando disponível.
    pub fn location(&self) -> Option<(usize, usize)> {
        Some((self.line?, self.column?))
    }
}
