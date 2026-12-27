//! src/org.rs
//! Leitura de metadados e referências de documentos Org-mode.

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

/// Um link Org-mode que referencia outro documento por ID.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OrgLink {
    target_id: String,
    description: Option<String>,
}

impl OrgLink {
    pub fn target_id(&self) -> &str {
        &self.target_id
    }

    pub fn description(&self) -> Option<&str> {
        self.description.as_deref()
    }
}

/// Representação dos metadados de um documento Org-mode.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OrgDocument {
    relative_path: PathBuf,
    title: Option<String>,
    org_id: Option<String>,
    properties: BTreeMap<String, String>,
    keywords: BTreeMap<String, Vec<String>>,
    id_links: Vec<OrgLink>,
}

impl OrgDocument {
    pub fn relative_path(&self) -> &Path {
        &self.relative_path
    }

    pub fn title(&self) -> Option<&str> {
        self.title.as_deref()
    }

    pub fn org_id(&self) -> Option<&str> {
        self.org_id.as_deref()
    }

    pub fn properties(&self) -> &BTreeMap<String, String> {
        &self.properties
    }

    pub fn keywords(&self) -> &BTreeMap<String, Vec<String>> {
        &self.keywords
    }

    pub fn keyword(&self, key: &str) -> Option<&[String]> {
        self.keywords
            .get(&key.to_ascii_uppercase())
            .map(Vec::as_slice)
    }

    pub fn id_links(&self) -> &[OrgLink] {
        &self.id_links
    }
}

/// Converte um documento Org-mode em sua representação
/// de metadados.
///
/// Apenas o primeiro property drawer é interpretado como
/// conjunto de propriedades do documento.
pub fn parse_org_document(relative_path: PathBuf, source: &str) -> OrgDocument {
    let mut properties = BTreeMap::new();
    let mut keywords: BTreeMap<String, Vec<String>> = BTreeMap::new();

    let mut in_properties = false;
    let mut properties_drawer_seen = false;

    for raw_line in source.lines() {
        let line = raw_line.trim();

        if line.eq_ignore_ascii_case(":PROPERTIES:") {
            if !properties_drawer_seen {
                properties_drawer_seen = true;
                in_properties = true;
            }

            continue;
        }

        if in_properties {
            if line.eq_ignore_ascii_case(":END:") {
                in_properties = false;
                continue;
            }

            if let Some(property) = line.strip_prefix(':') {
                if let Some((key, value)) = property.split_once(':') {
                    properties.insert(key.trim().to_ascii_uppercase(), value.trim().to_string());
                }
            }

            continue;
        }

        // Diretivas Org-mode: #+TITLE:, #+AUTHOR:, etc.
        if let Some(keyword) = parse_keyword(line) {
            keywords.entry(keyword.0).or_default().push(keyword.1);
        }
    }

    let title = keywords
        .get("TITLE")
        .and_then(|values| values.first())
        .cloned();

    let org_id = properties.get("ID").filter(|id| !id.is_empty()).cloned();

    let id_links = extract_id_links(source);

    OrgDocument {
        relative_path,
        title,
        org_id,
        properties,
        keywords,
        id_links,
    }
}

/// Interpreta uma diretiva #+KEY: VALUE.
fn parse_keyword(line: &str) -> Option<(String, String)> {
    let prefix = line.get(..2)?;

    if !prefix.eq_ignore_ascii_case("#+") {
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

/// Extrai links da forma:
///
/// [[id:identifier]]
/// [[id:identifier][description]]
///
/// A extração é textual e preliminar: ainda não distingue links
/// presentes em blocos de código, comentários ou exemplos literais.
fn extract_id_links(source: &str) -> Vec<OrgLink> {
    let mut links = Vec::new();
    let mut cursor = 0;

    while cursor < source.len() {
        let Some(relative_start) = source[cursor..].find("[[id:") else {
            break;
        };

        let target_start = cursor + relative_start + 5;
        let remaining = &source[target_start..];

        let close_plain = remaining.find("]]");
        let close_description = remaining.find("][");

        let description_first = match (close_plain, close_description) {
            (Some(plain), Some(description)) => description < plain,
            (None, Some(_)) => true,
            _ => false,
        };

        if description_first {
            let description_start = target_start + close_description.unwrap() + 2;

            let target_end = target_start + close_description.unwrap();

            let target_id = source[target_start..target_end].trim().to_string();

            let Some(description_end) = source[description_start..].find("]]") else {
                break;
            };

            let description =
                source[description_start..description_start + description_end].to_string();

            cursor = description_start + description_end + 2;

            if !target_id.is_empty() {
                links.push(OrgLink {
                    target_id,
                    description: Some(description),
                });
            }
        } else if let Some(end) = close_plain {
            let target_id = remaining[..end].trim().to_string();

            cursor = target_start + end + 2;

            if !target_id.is_empty() {
                links.push(OrgLink {
                    target_id,
                    description: None,
                });
            }
        } else {
            break;
        }
    }

    links
}
