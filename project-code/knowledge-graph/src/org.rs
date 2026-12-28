//! src/org.rs
//! Leitura e interpretação de documentos Org-mode.

use std::collections::{BTreeMap, HashMap};
use std::path::{Path, PathBuf};

use crate::schema::NodeKind;

// =============================================================
// Proveniência
// =============================================================

/// Localização de uma entidade dentro de um documento.
///
/// As linhas são numeradas a partir de 1 e o intervalo
/// [start_line, end_line] é inclusivo.
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub struct SourceLocation {
    path: PathBuf,
    document_id: Option<String>,
    section_id: Option<String>,
    custom_id: Option<String>,
    heading_path: Vec<String>,
    start_line: usize,
    end_line: usize,
}

impl SourceLocation {
    /// Retorna o caminho relativo ao vault.
    pub fn path(&self) -> &Path {
        &self.path
    }

    /// Retorna o identificador do documento.
    pub fn document_id(&self) -> Option<&str> {
        self.document_id.as_deref()
    }

    /// Retorna o identificador da seção.
    pub fn section_id(&self) -> Option<&str> {
        self.section_id.as_deref()
    }

    /// Retorna o identificador personalizado.
    pub fn custom_id(&self) -> Option<&str> {
        self.custom_id.as_deref()
    }

    /// Retorna a hierarquia dos títulos.
    pub fn heading_path(&self) -> &[String] {
        &self.heading_path
    }

    /// Retorna a primeira linha, numerada a partir de 1.
    pub fn start_line(&self) -> usize {
        self.start_line
    }

    /// Retorna a última linha, inclusive.
    pub fn end_line(&self) -> usize {
        self.end_line
    }

    /// Retorna o intervalo inclusivo de linhas.
    pub fn line_range(&self) -> (usize, usize) {
        (self.start_line, self.end_line)
    }
}

// =============================================================
// Links
// =============================================================

/// Link Org-mode para outro identificador.
///
/// A localização é opcional porque nem toda origem de link
/// fornece informações suficientes para determinar sua posição.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OrgLink {
    target_id: String,
    description: Option<String>,
    line: Option<usize>,
    column: Option<usize>,
}

impl OrgLink {
    /// Retorna o identificador de destino.
    pub fn target_id(&self) -> &str {
        &self.target_id
    }

    /// Retorna a descrição do link, quando existente.
    pub fn description(&self) -> Option<&str> {
        self.description.as_deref()
    }

    /// Retorna a linha de origem, numerada a partir de 1.
    pub fn line(&self) -> Option<usize> {
        self.line
    }

    /// Retorna a coluna de origem, numerada a partir de 1.
    ///
    /// A coluna é contada em caracteres Unicode.
    pub fn column(&self) -> Option<usize> {
        self.column
    }

    /// Retorna a localização do link, quando disponível.
    pub fn location(&self) -> Option<(usize, usize)> {
        Some((self.line?, self.column?))
    }
}

// =============================================================
// Seções
// =============================================================

/// Seção de um documento Org-mode.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OrgSection {
    /// Nível hierárquico da seção.
    level: usize,

    /// Título da seção.
    title: String,

    /// Índice da seção ancestral imediata.
    parent_index: Option<usize>,

    /// Primeira linha da seção.
    start_line: usize,

    /// Última linha da seção, incluindo suas subseções.
    end_line: usize,

    /// Propriedades da seção.
    properties: BTreeMap<String, String>,

    /// Links encontrados no conteúdo da seção.
    links: Vec<OrgLink>,
}

impl OrgSection {
    /// Retorna o nível hierárquico.
    pub fn level(&self) -> usize {
        self.level
    }

    /// Retorna o título.
    pub fn title(&self) -> &str {
        &self.title
    }

    /// Retorna o índice da seção ancestral imediata.
    pub fn parent_index(&self) -> Option<usize> {
        self.parent_index
    }

    /// Retorna as propriedades da seção.
    pub fn properties(&self) -> &BTreeMap<String, String> {
        &self.properties
    }

    /// Retorna o identificador Org da seção.
    pub fn id(&self) -> Option<&str> {
        self.properties.get("ID").map(String::as_str)
    }

    /// Retorna o papel semântico da seção.
    pub fn role(&self) -> Option<&str> {
        self.properties.get("ROLE").map(String::as_str)
    }

    /// Retorna o identificador personalizado.
    pub fn custom_id(&self) -> Option<&str> {
        self.properties.get("CUSTOM_ID").map(String::as_str)
    }

    /// Retorna os links encontrados na seção.
    pub fn links(&self) -> &[OrgLink] {
        &self.links
    }

    /// Retorna a primeira linha da seção.
    pub fn start_line(&self) -> usize {
        self.start_line
    }

    /// Retorna a última linha da seção.
    pub fn end_line(&self) -> usize {
        self.end_line
    }

    /// Retorna o intervalo inclusivo de linhas.
    pub fn line_range(&self) -> (usize, usize) {
        (self.start_line, self.end_line)
    }
}

// =============================================================
// Entidades de conhecimento
// =============================================================

/// Entidade de conhecimento extraída de um documento Org-mode.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OrgEntry {
    /// Identidade da entidade.
    id: String,

    /// Categoria semântica.
    kind: NodeKind,

    /// Título da entidade.
    title: Option<String>,

    /// Caminho principal.
    relative_path: PathBuf,

    /// Propriedades da entidade.
    properties: BTreeMap<String, String>,

    /// Keywords associadas ao documento.
    keywords: BTreeMap<String, Vec<String>>,

    /// Links associados à entidade.
    links: Vec<OrgLink>,

    /// Identificador da entidade ancestral.
    parent_id: Option<String>,

    /// Todas as origens documentais da entidade.
    source_paths: Vec<PathBuf>,

    /// Localizações precisas da entidade.
    source_locations: Vec<SourceLocation>,
}

impl OrgEntry {
    /// Retorna o identificador.
    pub fn id(&self) -> &str {
        &self.id
    }

    /// Retorna a categoria.
    pub fn kind(&self) -> NodeKind {
        self.kind
    }

    /// Retorna o título.
    pub fn title(&self) -> Option<&str> {
        self.title.as_deref()
    }

    /// Retorna o caminho principal.
    pub fn relative_path(&self) -> &Path {
        &self.relative_path
    }

    /// Retorna as propriedades.
    pub fn properties(&self) -> &BTreeMap<String, String> {
        &self.properties
    }

    /// Retorna as keywords.
    pub fn keywords(&self) -> &BTreeMap<String, Vec<String>> {
        &self.keywords
    }

    /// Recupera uma keyword pelo nome.
    pub fn keyword(&self, key: &str) -> Option<&[String]> {
        self.keywords
            .get(&key.to_ascii_uppercase())
            .map(Vec::as_slice)
    }

    /// Retorna os links.
    pub fn links(&self) -> &[OrgLink] {
        &self.links
    }

    /// Retorna o identificador da entidade ancestral.
    pub fn parent_id(&self) -> Option<&str> {
        self.parent_id.as_deref()
    }

    /// Retorna todas as origens documentais.
    pub fn source_paths(&self) -> &[PathBuf] {
        &self.source_paths
    }

    /// Retorna as localizações documentais da entidade.
    pub fn source_locations(&self) -> &[SourceLocation] {
        &self.source_locations
    }

    /// Acrescenta uma localização documental.
    ///
    /// Também atualiza a coleção de caminhos, evitando duplicações.
    pub(crate) fn add_source_location(&mut self, location: SourceLocation) {
        if self.source_locations.contains(&location) {
            return;
        }

        if !self.source_paths.contains(&location.path) {
            self.source_paths.push(location.path.clone());
        }

        self.source_locations.push(location);
    }
}

// =============================================================
// Documento Org-mode
// =============================================================

/// Documento Org-mode interpretado.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OrgDocument {
    /// Caminho relativo ao vault.
    relative_path: PathBuf,

    /// Título do documento.
    title: Option<String>,

    /// Identificador Org do documento.
    org_id: Option<String>,

    /// Propriedades do documento.
    properties: BTreeMap<String, String>,

    /// Keywords do documento.
    keywords: BTreeMap<String, Vec<String>>,

    /// Links encontrados fora das seções.
    root_links: Vec<OrgLink>,

    /// Todos os links encontrados no documento.
    id_links: Vec<OrgLink>,

    /// Seções do documento.
    sections: Vec<OrgSection>,

    /// Quantidade de linhas do documento.
    line_count: usize,
}

impl OrgDocument {
    /// Retorna o caminho relativo.
    pub fn relative_path(&self) -> &Path {
        &self.relative_path
    }

    /// Retorna o título.
    pub fn title(&self) -> Option<&str> {
        self.title.as_deref()
    }

    /// Retorna o identificador Org.
    pub fn org_id(&self) -> Option<&str> {
        self.org_id.as_deref()
    }

    /// Retorna as propriedades.
    pub fn properties(&self) -> &BTreeMap<String, String> {
        &self.properties
    }

    /// Retorna as keywords.
    pub fn keywords(&self) -> &BTreeMap<String, Vec<String>> {
        &self.keywords
    }

    /// Recupera uma keyword pelo nome.
    pub fn keyword(&self, key: &str) -> Option<&[String]> {
        self.keywords
            .get(&key.to_ascii_uppercase())
            .map(Vec::as_slice)
    }

    /// Retorna todos os links encontrados.
    pub fn id_links(&self) -> &[OrgLink] {
        &self.id_links
    }

    /// Retorna as seções.
    pub fn sections(&self) -> &[OrgSection] {
        &self.sections
    }

    /// Retorna a quantidade de linhas.
    pub fn line_count(&self) -> usize {
        self.line_count
    }

    /// Converte o documento em entidades de conhecimento.
    ///
    /// O documento produz uma entidade raiz.
    ///
    /// Seções que possuem :ID: e :ROLE: reconhecido
    /// produzem entidades adicionais.
    ///
    /// Links encontrados em seções sem identidade própria
    /// são atribuídos à entidade ancestral identificada
    /// mais próxima.
    pub fn entries(&self, root_id: String, root_kind: NodeKind) -> Vec<OrgEntry> {
        // -----------------------------------------------------
        // Entidade raiz.
        // -----------------------------------------------------

        let root_location = SourceLocation {
            path: self.relative_path.clone(),
            document_id: self.org_id.clone(),
            section_id: None,
            custom_id: None,
            heading_path: Vec::new(),
            start_line: 1,
            end_line: self.line_count.max(1),
        };

        let mut result = vec![OrgEntry {
            id: root_id.clone(),
            kind: root_kind,
            title: self.title.clone(),
            relative_path: self.relative_path.clone(),
            properties: self.properties.clone(),
            keywords: self.keywords.clone(),
            links: self.root_links.clone(),
            parent_id: None,
            source_paths: vec![self.relative_path.clone()],
            source_locations: vec![root_location],
        }];

        // -----------------------------------------------------
        // Identificação das seções que representam entidades.
        // -----------------------------------------------------

        let mut entity_sections: HashMap<usize, (String, NodeKind)> = HashMap::new();

        for (index, section) in self.sections.iter().enumerate() {
            let Some(id) = section.id().filter(|id| !id.is_empty()) else {
                continue;
            };

            let Some(kind) = section.role().and_then(role_to_node_kind) else {
                continue;
            };

            entity_sections.insert(index, (id.to_string(), kind));
        }

        // Índice da seção -> índice da entidade em `result`.
        let mut section_entry_indices: HashMap<usize, usize> = HashMap::new();

        // -----------------------------------------------------
        // Primeira passagem: construir entidades das seções.
        // -----------------------------------------------------

        for (index, section) in self.sections.iter().enumerate() {
            let Some((id, kind)) = entity_sections.get(&index) else {
                continue;
            };

            // Procura a entidade ancestral mais próxima.
            let mut ancestor = section.parent_index;
            let mut parent_id = root_id.clone();

            while let Some(parent_index) = ancestor {
                if let Some((ancestor_id, _)) = entity_sections.get(&parent_index) {
                    parent_id = ancestor_id.clone();
                    break;
                }

                ancestor = self.sections[parent_index].parent_index;
            }

            let location = SourceLocation {
                path: self.relative_path.clone(),
                document_id: self.org_id.clone(),
                section_id: Some(id.clone()),
                custom_id: section.custom_id().map(str::to_string),
                heading_path: section_heading_path(&self.sections, index),
                start_line: section.start_line(),
                end_line: section.end_line(),
            };

            let entry_index = result.len();

            result.push(OrgEntry {
                id: id.clone(),
                kind: *kind,
                title: Some(section.title.clone()),
                relative_path: self.relative_path.clone(),
                properties: section.properties.clone(),
                keywords: BTreeMap::new(),
                links: Vec::new(),
                parent_id: Some(parent_id),
                source_paths: vec![self.relative_path.clone()],
                source_locations: vec![location],
            });

            section_entry_indices.insert(index, entry_index);
        }

        // -----------------------------------------------------
        // Segunda passagem: distribuir os links.
        //
        // Se uma seção não representa uma entidade, seus links
        // pertencem à entidade ancestral mais próxima.
        // -----------------------------------------------------

        for (index, section) in self.sections.iter().enumerate() {
            let owner_index = if let Some(entry_index) = section_entry_indices.get(&index) {
                *entry_index
            } else {
                let mut ancestor = section.parent_index;
                let mut owner = 0;

                while let Some(parent_index) = ancestor {
                    if let Some(entry_index) = section_entry_indices.get(&parent_index) {
                        owner = *entry_index;
                        break;
                    }

                    ancestor = self.sections[parent_index].parent_index;
                }

                owner
            };

            result[owner_index]
                .links
                .extend(section.links.iter().cloned());
        }

        result
    }
}

// =============================================================
// Funções auxiliares de classificação
// =============================================================

/// Converte uma propriedade ROLE em categoria de nó.
pub(crate) fn role_to_node_kind(role: &str) -> Option<NodeKind> {
    match role.trim().to_lowercase().as_str() {
        "definition" | "definicao" | "definição" => Some(NodeKind::Definition),

        "formalization" | "formalizacao" | "formalização" => Some(NodeKind::Formalization),

        "realization" | "realizacao" | "realização" => Some(NodeKind::Realization),

        "implementation" | "implementacao" | "implementação" => Some(NodeKind::Implementation),

        _ => None,
    }
}

/// Constrói a hierarquia de títulos de uma seção.
fn section_heading_path(sections: &[OrgSection], index: usize) -> Vec<String> {
    let mut path = Vec::new();
    let mut current = Some(index);

    while let Some(section_index) = current {
        let section = &sections[section_index];

        path.push(section.title.clone());
        current = section.parent_index;
    }

    path.reverse();
    path
}

// =============================================================
// Funções auxiliares do parser
// =============================================================

/// Interpreta títulos de seção Org-mode.
///
/// Exemplos:
///
/// ```text
/// * Seção
/// ** Subseção
/// *** Subsubseção
/// ```
fn parse_heading(line: &str) -> Option<(usize, String)> {
    let level = line.chars().take_while(|c| *c == '*').count();

    if level == 0 {
        return None;
    }

    let remainder = line.get(level..)?;

    if !remainder
        .chars()
        .next()
        .is_some_and(|character| character.is_whitespace())
    {
        return None;
    }

    Some((level, remainder.trim().to_string()))
}

/// Interpreta diretivas #+KEY: VALUE.
fn parse_keyword(line: &str) -> Option<(String, String)> {
    if !line.get(..2)?.eq_ignore_ascii_case("#+") {
        return None;
    }

    let directive = &line[2..];
    let (key, value) = directive.split_once(':')?;

    let key = key.trim().to_ascii_uppercase();

    if key.is_empty() {
        return None;
    }

    Some((key, value.trim().to_string()))
}

/// Identifica blocos Org-mode cujo conteúdo não deve
/// ser interpretado como texto normal.
fn opaque_block_start(line: &str) -> Option<String> {
    if !line.get(..2)?.eq_ignore_ascii_case("#+") {
        return None;
    }

    let directive = &line[2..];

    let name = directive.split_whitespace().next()?.to_ascii_uppercase();

    let block = name.strip_prefix("BEGIN_")?;

    match block {
        "SRC" | "EXAMPLE" | "EXPORT" | "COMMENT" => Some(block.to_string()),

        _ => None,
    }
}

// =============================================================
// Parser Org-mode
// =============================================================

/// Interpreta um documento Org-mode.
///
/// Reconhece:
///
/// - :PROPERTIES: e :END:;
/// - #+TITLE:, #+NOTE_TYPE: e outras keywords;
/// - hierarquia de seções;
/// - :ID:, :ROLE: e :CUSTOM_ID:;
/// - links [[id:...]];
/// - blocos SRC, EXAMPLE, EXPORT e COMMENT.
///
/// Os intervalos das seções incluem suas subseções.
///
/// Este parser não pretende implementar integralmente
/// a gramática do Org-mode.
pub fn parse_org_document(relative_path: PathBuf, source: &str) -> OrgDocument {
    let lines: Vec<&str> = source.lines().collect();

    let mut properties = BTreeMap::new();

    let mut keywords: BTreeMap<String, Vec<String>> = BTreeMap::new();

    let mut root_links = Vec::new();

    let mut sections: Vec<OrgSection> = Vec::new();

    // Pilha de hierarquia:
    // (nível, índice da seção).
    let mut section_stack: Vec<(usize, usize)> = Vec::new();

    let mut current_section: Option<usize> = None;

    let mut opaque_block: Option<String> = None;

    let mut index = 0;

    while index < lines.len() {
        let raw_line = lines[index];
        let line = raw_line.trim();

        // -----------------------------------------------------
        // Blocos opacos: não interpretamos seu conteúdo.
        // -----------------------------------------------------

        if let Some(block) = &opaque_block {
            let end_directive = format!("#+END_{block}");

            if line.eq_ignore_ascii_case(&end_directive) {
                opaque_block = None;
            }

            index += 1;
            continue;
        }

        if let Some(block) = opaque_block_start(line) {
            opaque_block = Some(block);
            index += 1;
            continue;
        }

        // -----------------------------------------------------
        // Cabeçalhos de seções.
        // -----------------------------------------------------

        if let Some((level, title)) = parse_heading(line) {
            let current_line = index + 1;

            // Fecha todas as seções abertas que possuam
            // nível igual ou superior ao novo cabeçalho.
            while section_stack
                .last()
                .is_some_and(|(parent_level, _)| *parent_level >= level)
            {
                let (_, closed_index) = section_stack.pop().expect("stack is not empty");

                sections[closed_index].end_line = current_line
                    .saturating_sub(1)
                    .max(sections[closed_index].start_line);
            }

            // A seção ancestral imediata é a última seção
            // ainda aberta na pilha.
            let parent_index = section_stack.last().map(|(_, parent_index)| *parent_index);

            let section_index = sections.len();

            sections.push(OrgSection {
                level,
                title,
                parent_index,
                start_line: current_line,
                end_line: current_line,
                properties: BTreeMap::new(),
                links: Vec::new(),
            });

            section_stack.push((level, section_index));

            current_section = Some(section_index);

            index += 1;
            continue;
        }

        // -----------------------------------------------------
        // Property drawers.
        // -----------------------------------------------------

        if line.eq_ignore_ascii_case(":PROPERTIES:") {
            let mut drawer = BTreeMap::new();

            index += 1;

            while index < lines.len() {
                let property_line = lines[index].trim();

                if property_line.eq_ignore_ascii_case(":END:") {
                    break;
                }

                if let Some(property) = property_line.strip_prefix(':') {
                    if let Some((key, value)) = property.split_once(':') {
                        drawer.insert(key.trim().to_ascii_uppercase(), value.trim().to_string());
                    }
                }

                index += 1;
            }

            // Associa o drawer à seção corrente ou ao documento.
            if let Some(section_index) = current_section {
                sections[section_index].properties.extend(drawer);
            } else {
                properties.extend(drawer);
            }

            // Avança além de :END:.
            index += 1;
            continue;
        }

        // -----------------------------------------------------
        // Keywords.
        // -----------------------------------------------------

        if let Some((key, value)) = parse_keyword(line) {
            keywords.entry(key).or_default().push(value);

            index += 1;
            continue;
        }

        // -----------------------------------------------------
        // Comentários.
        // -----------------------------------------------------

        if line == "#" || line.starts_with("# ") {
            index += 1;
            continue;
        }

        // -----------------------------------------------------
        // Links no conteúdo.
        // -----------------------------------------------------

        let links = extract_id_links_at(raw_line, index + 1);

        if let Some(section_index) = current_section {
            sections[section_index].links.extend(links);
        } else {
            root_links.extend(links);
        }

        index += 1;
    }

    // ---------------------------------------------------------
    // Fecha as seções restantes ao chegar ao fim do documento.
    // ---------------------------------------------------------

    while let Some((_, section_index)) = section_stack.pop() {
        sections[section_index].end_line = lines.len().max(sections[section_index].start_line);
    }

    // ---------------------------------------------------------
    // Metadados do documento.
    // ---------------------------------------------------------

    let title = keywords
        .get("TITLE")
        .and_then(|values| values.first())
        .cloned();

    let org_id = properties.get("ID").filter(|id| !id.is_empty()).cloned();

    // ---------------------------------------------------------
    // Links globais.
    // ---------------------------------------------------------

    let mut id_links = root_links.clone();

    for section in &sections {
        id_links.extend(section.links.iter().cloned());
    }

    OrgDocument {
        relative_path,
        title,
        org_id,
        properties,
        keywords,
        root_links,
        id_links,
        sections,
        line_count: lines.len(),
    }
}

// =============================================================
// Extração de links
// =============================================================

/// Extrai links Org-mode da forma:
///
/// [[id:identifier]]
/// [[id:identifier][description]]
///
/// A localização não é informada nesta função.
pub(crate) fn extract_id_links(source: &str) -> Vec<OrgLink> {
    extract_id_links_internal(source, None)
}

/// Extrai links Org-mode registrando sua linha de origem.
fn extract_id_links_at(source: &str, line: usize) -> Vec<OrgLink> {
    extract_id_links_internal(source, Some(line))
}

/// Implementação compartilhada da extração de links.
fn extract_id_links_internal(source: &str, line: Option<usize>) -> Vec<OrgLink> {
    let mut links = Vec::new();
    let mut cursor = 0;

    while cursor < source.len() {
        let Some(relative_start) = source[cursor..].find("[[id:") else {
            break;
        };

        let link_start = cursor + relative_start;
        let target_start = link_start + 5;

        let remaining = &source[target_start..];

        let close_plain = remaining.find("]]");
        let close_description = remaining.find("][");

        let description_first = match (close_plain, close_description) {
            (Some(plain), Some(description)) => description < plain,
            (None, Some(_)) => true,
            _ => false,
        };

        let (target_id, description, next_cursor) = if description_first {
            let separator = close_description.expect("description separator must exist");

            let target_id = remaining[..separator].trim().to_string();

            let description_start = target_start + separator + 2;

            let Some(description_end) = source[description_start..].find("]]") else {
                break;
            };

            let description =
                source[description_start..description_start + description_end].to_string();

            (
                target_id,
                Some(description),
                description_start + description_end + 2,
            )
        } else if let Some(end) = close_plain {
            (
                remaining[..end].trim().to_string(),
                None,
                target_start + end + 2,
            )
        } else {
            break;
        };

        if !target_id.is_empty() {
            // A coluna é baseada em caracteres Unicode,
            // não em bytes.
            let column = source[..link_start].chars().count() + 1;

            links.push(OrgLink {
                target_id,
                description,
                line,
                column: line.map(|_| column),
            });
        }

        cursor = next_cursor;
    }

    links
}
