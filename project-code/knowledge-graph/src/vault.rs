//! src/vault.rs
//! Importação de um vault Org-mode para um grafo de conhecimento.

use std::error::Error;
use std::fmt;
use std::fs;
use std::io;
use std::path::{Component, Path, PathBuf};

use crate::attributes::Attributes;
use crate::error::GraphError;
use crate::graph::Graph;
use crate::id::NodeId;
use crate::node::Node;
use crate::org::{OrgDocument, parse_org_document};
use crate::presets::study_vault_schema;
use crate::schema::NodeKind;

/// Erros durante a importação de um vault.
#[derive(Debug)]
pub enum VaultError {
    RootNotDirectory(PathBuf),

    Io { path: PathBuf, source: io::Error },

    Graph(GraphError),
}

impl fmt::Display for VaultError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::RootNotDirectory(path) => {
                write!(f, "vault root is not a directory: {}", path.display())
            }

            Self::Io { path, source } => {
                write!(f, "I/O error at {}: {}", path.display(), source)
            }

            Self::Graph(error) => {
                write!(f, "graph error: {error}")
            }
        }
    }
}

impl Error for VaultError {
    fn source(&self) -> Option<&(dyn Error + 'static)> {
        match self {
            Self::Io { source, .. } => Some(source),
            Self::Graph(error) => Some(error),
            Self::RootNotDirectory(_) => None,
        }
    }
}

impl From<GraphError> for VaultError {
    fn from(error: GraphError) -> Self {
        Self::Graph(error)
    }
}

/// Determina a categoria semântica de um documento
/// a partir de seu caminho relativo ao vault.
///
/// Apenas os diretórios explicitamente conhecidos são
/// reconhecidos nesta primeira versão.
pub fn classify_vault_path(path: &Path) -> Option<NodeKind> {
    let mut components = path.components();

    let first = match components.next()? {
        Component::Normal(value) => value.to_str()?,
        _ => return None,
    };

    let second = match components.next()? {
        Component::Normal(value) => value.to_str()?,
        _ => return None,
    };

    match (first, second) {
        ("estudo", "conceitos") => Some(NodeKind::Concept),

        ("estudo", "definicoes") => Some(NodeKind::Definition),

        ("estudo", "formalizacoes") => Some(NodeKind::Formalization),

        ("estudo", "realizacoes") => Some(NodeKind::Realization),

        ("fontes", "autores") => Some(NodeKind::Author),

        ("fontes", "referencias") => Some(NodeKind::Reference),

        _ => None,
    }
}

/// Importa os documentos Org-mode reconhecidos pelo esquema
/// do vault.
///
/// Identificadores:
///
/// - utiliza `:ID:` quando disponível;
/// - caso contrário, utiliza `file:<caminho-relativo>`.
///
/// Arquivos que não sejam `.org` ou que estejam fora dos
/// diretórios reconhecidos são ignorados.
pub fn import_vault(root: impl AsRef<Path>) -> Result<Graph<OrgDocument, String>, VaultError> {
    let root = root.as_ref();

    if !root.is_dir() {
        return Err(VaultError::RootNotDirectory(root.to_path_buf()));
    }

    let root = root.canonicalize().map_err(|source| VaultError::Io {
        path: root.to_path_buf(),
        source,
    })?;

    let mut files = Vec::new();

    collect_org_files(&root, &root, &mut files)?;

    // A ordenação torna a importação previsível.
    files.sort();

    let mut graph: Graph<OrgDocument, String> = Graph::new(study_vault_schema());

    for file_path in files {
        let relative_path = file_path
            .strip_prefix(&root)
            .expect("collected file must belong to vault")
            .to_path_buf();

        let kind = classify_vault_path(&relative_path)
            .expect("collected file must belong to a recognized directory");

        let source = fs::read_to_string(&file_path).map_err(|source| VaultError::Io {
            path: file_path.clone(),
            source,
        })?;

        let document = parse_org_document(relative_path.clone(), &source);

        // Identidade primária: propriedade Org :ID:.
        //
        // Identidade alternativa: caminho relativo.
        let id = match document.org_id() {
            Some(org_id) => org_id.to_string(),

            None => {
                let path = relative_path.to_string_lossy().replace('\\', "/");

                format!("file:{path}")
            }
        };

        // Atributos pesquisáveis do documento.
        let mut attributes: Attributes<String> = Attributes::new();

        attributes.insert("format".into(), "org".into());

        attributes.insert(
            "path".into(),
            relative_path.to_string_lossy().replace('\\', "/"),
        );

        if let Some(title) = document.title() {
            attributes.insert("title".into(), title.to_string());
        }

        if let Some(org_id) = document.org_id() {
            attributes.insert("org_id".into(), org_id.to_string());
        }

        // Preserva alguns metadados Org-mode importantes
        // como atributos indexáveis.
        for key in ["DESCRIPTION", "DATE", "STATUS", "NOTE_TYPE", "FILETAGS"] {
            if let Some(values) = document.keyword(key) {
                attributes.insert(key.to_ascii_lowercase(), values.join("\n"));
            }
        }

        let node = Node::with_attributes(NodeId::new(id), kind, document, attributes);

        graph.insert_node(node)?;
    }

    // Verifica as invariantes do grafo resultante.
    graph.validate().map_err(VaultError::Graph)?;

    Ok(graph)
}

/// Percorre recursivamente o vault e identifica arquivos Org-mode.
fn collect_org_files(
    root: &Path,
    directory: &Path,
    files: &mut Vec<PathBuf>,
) -> Result<(), VaultError> {
    let entries = fs::read_dir(directory).map_err(|source| VaultError::Io {
        path: directory.to_path_buf(),
        source,
    })?;

    for entry in entries {
        let entry = entry.map_err(|source| VaultError::Io {
            path: directory.to_path_buf(),
            source,
        })?;

        let path = entry.path();

        let file_type = entry.file_type().map_err(|source| VaultError::Io {
            path: path.clone(),
            source,
        })?;

        // Não seguimos links simbólicos nesta implementação.
        if file_type.is_dir() {
            collect_org_files(root, &path, files)?;
            continue;
        }

        if !file_type.is_file() {
            continue;
        }

        let is_org_file = path
            .extension()
            .and_then(|extension| extension.to_str())
            .is_some_and(|extension| extension.eq_ignore_ascii_case("org"));

        if !is_org_file {
            continue;
        }

        let relative_path = path.strip_prefix(root).expect("file must belong to vault");

        if classify_vault_path(relative_path).is_some() {
            files.push(path);
        }
    }

    Ok(())
}
