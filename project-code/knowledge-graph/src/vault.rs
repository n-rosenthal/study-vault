//! src/vault.rs
//! Importação de documentos Org-mode para um grafo de conhecimento.

use std::collections::HashMap;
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
use crate::org::{OrgEntry, extract_id_links, parse_org_document};
use crate::presets::study_vault_schema;
use crate::provenance::EdgeProvenance;
use crate::schema::{NodeKind, RelationKind};

/// Erros que podem ocorrer durante a importação.
#[derive(Debug)]
pub enum VaultError {
    RootNotDirectory(PathBuf),

    Io {
        path: PathBuf,
        source: io::Error,
    },

    Graph(GraphError),

    DuplicateEntryId {
        id: String,
        first_path: PathBuf,
        first_title: Option<String>,
        first_kind: NodeKind,
        duplicate_path: PathBuf,
        duplicate_title: Option<String>,
        duplicate_kind: NodeKind,
    },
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

            Self::DuplicateEntryId {
                id,
                first_path,
                first_title,
                first_kind,
                duplicate_path,
                duplicate_title,
                duplicate_kind,
            } => {
                writeln!(f, "duplicate Org ID: {id}")?;

                writeln!(
                    f,
                    "  first: {} [{:?}] {}",
                    first_path.display(),
                    first_kind,
                    first_title.as_deref().unwrap_or("(untitled)"),
                )?;

                write!(
                    f,
                    "  again: {} [{:?}] {}",
                    duplicate_path.display(),
                    duplicate_kind,
                    duplicate_title.as_deref().unwrap_or("(untitled)"),
                )
            }
        }
    }
}

impl Error for VaultError {
    fn source(&self) -> Option<&(dyn Error + 'static)> {
        match self {
            Self::Io { source, .. } => Some(source),
            Self::Graph(error) => Some(error),
            Self::RootNotDirectory(_) | Self::DuplicateEntryId { .. } => None,
        }
    }
}

impl From<GraphError> for VaultError {
    fn from(error: GraphError) -> Self {
        Self::Graph(error)
    }
}

/// Referência que não pôde ser resolvida durante a importação.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct UnresolvedLink {
    source_id: String,
    target_id: String,
    relation: RelationKind,
    source_path: PathBuf,
}

impl UnresolvedLink {
    pub fn source_id(&self) -> &str {
        &self.source_id
    }

    pub fn target_id(&self) -> &str {
        &self.target_id
    }

    pub fn relation(&self) -> RelationKind {
        self.relation
    }

    pub fn source_path(&self) -> &Path {
        &self.source_path
    }
}

/// Resultado da importação de um vault.
pub struct VaultImport {
    graph: Graph<OrgEntry, String>,
    unresolved_links: Vec<UnresolvedLink>,
}

impl VaultImport {
    pub fn graph(&self) -> &Graph<OrgEntry, String> {
        &self.graph
    }

    pub fn unresolved_links(&self) -> &[UnresolvedLink] {
        &self.unresolved_links
    }

    pub fn into_graph(self) -> Graph<OrgEntry, String> {
        self.graph
    }
}

/// Classifica um arquivo a partir de seu caminho relativo ao vault.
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

/// Interpreta os valores de NOTE_TYPE.
fn note_type_to_kind(note_type: &str) -> Option<NodeKind> {
    match note_type.trim().to_lowercase().as_str() {
        "autor" | "author" => Some(NodeKind::Author),

        "referencia" | "referência" | "reference" => Some(NodeKind::Reference),

        "conceito" | "concept" => Some(NodeKind::Concept),

        "definicao" | "definição" | "definition" => Some(NodeKind::Definition),

        "formalizacao" | "formalização" | "formalization" => Some(NodeKind::Formalization),

        "realizacao" | "realização" | "realization" => Some(NodeKind::Realization),

        "implementacao" | "implementação" | "implementation" => Some(NodeKind::Implementation),

        "estudo" | "study" | "study-note" => Some(NodeKind::StudyNote),

        "documento" | "document" => Some(NodeKind::Document),

        _ => None,
    }
}

/// Determina uma relação entre uma entidade e sua seção ancestral.
fn hierarchy_relation(child: NodeKind, parent: NodeKind) -> Option<RelationKind> {
    use NodeKind::*;
    use RelationKind::*;

    match (child, parent) {
        (Definition, Concept) => Some(Defines),

        (Formalization, Concept) => Some(Formalizes),

        (Formalization, Definition) => Some(DerivedFrom),

        (Realization, Concept | Formalization) => Some(Realizes),

        (Implementation, Concept | Formalization) => Some(Implements),

        _ => None,
    }
}

/// Importa o vault e retorna o grafo acompanhado de um relatório.
///
/// São percorridos somente `estudo/` e `fontes/`.
pub fn import_vault_with_report(root: impl AsRef<Path>) -> Result<VaultImport, VaultError> {
    let root = root.as_ref();

    if !root.is_dir() {
        return Err(VaultError::RootNotDirectory(root.to_path_buf()));
    }

    let root = root.canonicalize().map_err(|source| VaultError::Io {
        path: root.to_path_buf(),
        source,
    })?;

    let mut files = Vec::new();

    // Percorremos somente os domínios conhecidos.
    for directory in ["estudo", "fontes"] {
        let path = root.join(directory);

        if path.is_dir() {
            collect_org_files(&root, &path, &mut files)?;
        }
    }

    files.sort();

    // ---------------------------------------------------------
    // Primeira etapa: extrair entidades dos documentos.
    // ---------------------------------------------------------

    let mut entries: Vec<OrgEntry> = Vec::new();

    // ID documental -> (conteúdo normalizado, caminho original, categoria).
    let mut seen_documents: HashMap<String, (String, PathBuf, NodeKind)> = HashMap::new();

    for file_path in files {
        let relative_path = file_path
            .strip_prefix(&root)
            .expect("file must belong to vault")
            .to_path_buf();

        let source = fs::read_to_string(&file_path).map_err(|source| VaultError::Io {
            path: file_path.clone(),
            source,
        })?;

        let document = parse_org_document(relative_path.clone(), &source);

        // NOTE_TYPE tem precedência sobre a classificação
        // baseada no caminho.
        let kind = document
            .keyword("NOTE_TYPE")
            .and_then(|values| values.first())
            .and_then(|value| note_type_to_kind(value))
            .or_else(|| classify_vault_path(&relative_path))
            .expect("document must belong to a recognized category");

        // Usa :ID: quando disponível.
        // Caso contrário, identifica pelo caminho relativo.
        let root_id = match document.org_id() {
            Some(id) => id.to_string(),

            None => {
                let path = relative_path.to_string_lossy().replace('\\', "/");

                format!("file:{path}")
            }
        };

        // ---------------------------------------------------------
        // Reconhecimento de documentos espelhados.
        // ---------------------------------------------------------

        // Normalizamos finais de linha para que CRLF e LF sejam
        // considerados equivalentes.
        let normalized_source = source.replace("\r\n", "\n").replace('\r', "\n");

        if let Some((previous_source, _, previous_kind)) = seen_documents.get(&root_id) {
            if previous_source == &normalized_source && *previous_kind == kind {
                // O documento já foi importado e é idêntico.
                // Incorporamos apenas sua localização alternativa.

                let duplicate_entries = document.entries(root_id, kind);

                for duplicate in duplicate_entries {
                    if let Some(existing) = entries
                        .iter_mut()
                        .find(|entry| entry.id() == duplicate.id())
                    {
                        for location in duplicate.source_locations() {
                            existing.add_source_location(location.clone());
                        }
                    } else {
                        entries.push(duplicate);
                    }
                }

                continue;
            }
        } else {
            seen_documents.insert(
                root_id.clone(),
                (normalized_source, relative_path.clone(), kind),
            );
        }

        let mut document_entries = document.entries(root_id, kind);

        entries.append(&mut document_entries);
    }

    // ---------------------------------------------------------
    // Verificação de unicidade dos identificadores.
    // ---------------------------------------------------------

    let mut seen_ids: HashMap<String, (PathBuf, Option<String>, NodeKind)> = HashMap::new();

    for entry in &entries {
        let id = entry.id().to_string();

        if let Some((first_path, first_title, first_kind)) = seen_ids.get(&id) {
            return Err(VaultError::DuplicateEntryId {
                id,

                first_path: first_path.clone(),
                first_title: first_title.clone(),
                first_kind: *first_kind,

                duplicate_path: entry.relative_path().to_path_buf(),
                duplicate_title: entry.title().map(str::to_string),
                duplicate_kind: entry.kind(),
            });
        }

        seen_ids.insert(
            id,
            (
                entry.relative_path().to_path_buf(),
                entry.title().map(str::to_string),
                entry.kind(),
            ),
        );
    }

    // ---------------------------------------------------------
    // Segunda etapa: construir os nós.
    // ---------------------------------------------------------

    let mut graph: Graph<OrgEntry, String> = Graph::new(study_vault_schema());

    let mut kinds: HashMap<String, NodeKind> = HashMap::new();

    for entry in &entries {
        let id = entry.id().to_string();

        let node = Node::with_attributes(
            NodeId::new(id.clone()),
            entry.kind(),
            entry.clone(),
            entry_attributes(entry),
        );

        // IDs duplicados produzem GraphError.
        graph.insert_node(node)?;

        kinds.insert(id, entry.kind());
    }

    let mut unresolved_links = Vec::new();

    // ---------------------------------------------------------
    // Terceira etapa: relações hierárquicas.
    // ---------------------------------------------------------

    for entry in &entries {
        let Some(parent_id) = entry.parent_id() else {
            continue;
        };

        let Some(parent_kind) = kinds.get(parent_id) else {
            continue;
        };

        let Some(relation) = hierarchy_relation(entry.kind(), *parent_kind) else {
            continue;
        };

        for provenance in entry_provenances(entry, None, None, true) {
            connect_or_record(
                &mut graph,
                &kinds,
                &mut unresolved_links,
                entry,
                parent_id,
                relation,
                provenance,
            )?;
        }
    }

    // ---------------------------------------------------------
    // Quarta etapa: links presentes no conteúdo.
    //
    // Um link Org comum produz LinksTo, sem atribuir
    // indevidamente uma semântica mais específica.
    // ---------------------------------------------------------

    for entry in &entries {
        for link in entry.links() {
            for provenance in entry_provenances(entry, link.line(), link.column(), false) {
                connect_or_record(
                    &mut graph,
                    &kinds,
                    &mut unresolved_links,
                    entry,
                    link.target_id(),
                    RelationKind::LinksTo,
                    provenance,
                )?;
            }
        }
    }

    // ---------------------------------------------------------
    // Quinta etapa: relações declaradas explicitamente
    // em keywords Org-mode.
    // ---------------------------------------------------------

    let directives = [
        ("REF_AUTOR", RelationKind::AuthoredBy),
        ("AUTHOR_ID", RelationKind::AuthoredBy),
        ("REFERENCE", RelationKind::Cites),
        ("REF_ID", RelationKind::Cites),
        ("CONCEPT", RelationKind::Discusses),
        ("DEFINES", RelationKind::Defines),
        ("FORMALIZES", RelationKind::Formalizes),
        ("REALIZES", RelationKind::Realizes),
        ("IMPLEMENTS", RelationKind::Implements),
        ("DERIVED_FROM", RelationKind::DerivedFrom),
        ("DEPENDS_ON", RelationKind::DependsOn),
        ("RELATED_TO", RelationKind::RelatedTo),
    ];

    for entry in &entries {
        // Keywords do arquivo pertencem à entidade raiz.
        // As entidades das seções não devem duplicar essas relações.
        if entry.parent_id().is_some() {
            continue;
        }

        for (keyword, relation) in directives {
            let Some(values) = entry.keyword(keyword) else {
                continue;
            };

            for value in values {
                for link in extract_id_links(value) {
                    for provenance in entry_provenances(entry, None, None, false) {
                        connect_or_record(
                            &mut graph,
                            &kinds,
                            &mut unresolved_links,
                            entry,
                            link.target_id(),
                            relation,
                            provenance,
                        )?;
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------
    // Sexta etapa: validar o grafo.
    // ---------------------------------------------------------

    graph.validate()?;

    Ok(VaultImport {
        graph,
        unresolved_links,
    })
}

/// Importa um vault e retorna somente o grafo.
///
/// Para obter informações sobre referências não resolvidas,
/// utilize `import_vault_with_report`.
pub fn import_vault(root: impl AsRef<Path>) -> Result<Graph<OrgEntry, String>, VaultError> {
    Ok(import_vault_with_report(root)?.into_graph())
}

/// Insere uma relação ou registra a referência como não resolvida.
/// Insere uma relação ou registra a referência como não resolvida.
fn connect_or_record(
    graph: &mut Graph<OrgEntry, String>,
    kinds: &HashMap<String, NodeKind>,
    unresolved: &mut Vec<UnresolvedLink>,
    source: &OrgEntry,
    target_id: &str,
    relation: RelationKind,
    provenance: EdgeProvenance,
) -> Result<(), VaultError> {
    if !kinds.contains_key(target_id) {
        unresolved.push(UnresolvedLink {
            source_id: source.id().to_string(),
            target_id: target_id.to_string(),
            relation,
            source_path: source.relative_path().to_path_buf(),
        });

        return Ok(());
    }

    graph.insert_edge_with_provenance(
        NodeId::new(source.id()),
        relation,
        NodeId::new(target_id),
        provenance,
    )?;

    Ok(())
}

/// Produz as proveniências correspondentes aos caminhos de origem
/// de uma entidade.
///
/// Quando `section_start` é verdadeiro, tenta recuperar a linha
/// inicial da seção correspondente a cada caminho.
///
/// Links no conteúdo podem fornecer linha e coluna diretamente.
/// Keywords, por enquanto, fornecem apenas o caminho.
fn entry_provenances(
    entry: &OrgEntry,
    line: Option<usize>,
    column: Option<usize>,
    section_start: bool,
) -> Vec<EdgeProvenance> {
    let paths: Vec<&Path> = if entry.source_paths().is_empty() {
        vec![entry.relative_path()]
    } else {
        entry.source_paths().iter().map(PathBuf::as_path).collect()
    };

    paths
        .into_iter()
        .map(|path| {
            let source_line = line.or_else(|| {
                if section_start {
                    entry
                        .source_locations()
                        .iter()
                        .find(|location| location.path() == path)
                        .map(|location| location.start_line())
                } else {
                    None
                }
            });

            EdgeProvenance::from_path(path, source_line, column)
        })
        .collect()
}

/// Constrói os atributos indexáveis de uma entidade Org.
fn entry_attributes(entry: &OrgEntry) -> Attributes<String> {
    let mut attributes = Attributes::new();

    attributes.insert("format".into(), "org".into());

    attributes.insert(
        "path".into(),
        entry.relative_path().to_string_lossy().replace('\\', "/"),
    );

    attributes.insert("kind".into(), format!("{:?}", entry.kind()));

    if let Some(title) = entry.title() {
        attributes.insert("title".into(), title.to_string());
    }

    let source_paths = entry
        .source_paths()
        .iter()
        .map(|path| path.to_string_lossy().replace('\\', "/"))
        .collect::<Vec<_>>()
        .join("\n");

    attributes.insert("source_paths".into(), source_paths);

    // Preserva todas as propriedades do drawer.
    for (key, value) in entry.properties() {
        if key == "ID" {
            attributes.insert("org_id".into(), value.clone());
        }

        attributes.insert(
            format!("property:{}", key.to_ascii_lowercase()),
            value.clone(),
        );
    }

    // Preserva todas as keywords, inclusive REF_TIPO,
    // REF_ANO, REF_EDITORA, REF_LOCAL, FILETAGS etc.
    for (key, values) in entry.keywords() {
        let value = values.join("\n");
        let normalized = key.to_ascii_lowercase();

        attributes.insert(normalized.clone(), value.clone());

        attributes.insert(format!("keyword:{normalized}"), value);
    }

    attributes
}

/// Percorre recursivamente um diretório e coleta arquivos Org.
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

        // Links simbólicos não são seguidos.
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
