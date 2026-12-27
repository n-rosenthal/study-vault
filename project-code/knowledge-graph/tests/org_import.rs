use std::fs;
use std::path::Path;
use std::sync::atomic::{AtomicU64, Ordering};

use knowledge_graph::{NodeKind, classify_vault_path, import_vault, parse_org_document};

#[test]
fn classifies_vault_directories() {
    assert_eq!(
        classify_vault_path(Path::new("estudo/conceitos/compilador.org")),
        Some(NodeKind::Concept),
    );

    assert_eq!(
        classify_vault_path(Path::new("estudo/definicoes/definition-1-set.org")),
        Some(NodeKind::Definition),
    );

    assert_eq!(
        classify_vault_path(Path::new("estudo/formalizacoes/stlc.org")),
        Some(NodeKind::Formalization),
    );

    assert_eq!(
        classify_vault_path(Path::new("estudo/realizacoes/magmas-em-rust.org")),
        Some(NodeKind::Realization),
    );

    assert_eq!(
        classify_vault_path(Path::new("fontes/autores/aho.org")),
        Some(NodeKind::Author),
    );

    assert_eq!(
        classify_vault_path(Path::new("fontes/referencias/dragon-book.org")),
        Some(NodeKind::Reference),
    );

    assert_eq!(
        classify_vault_path(Path::new("diario/2026-12-27.org")),
        None,
    );
}

#[test]
fn parses_org_metadata() {
    let source = r#"
:PROPERTIES:
:ID:       concept--binary-relation
:END:
#+TITLE: Relação Binária
#+LANGUAGE: pt-br
#+STATUS: developing
#+FILETAGS: :mathematics:relations:

* Definition

Uma relação binária é...

Veja também [[id:concept--cartesian-product][Produto cartesiano]].
"#;

    let document = parse_org_document("estudo/conceitos/relacao.org".into(), source);

    assert_eq!(document.org_id(), Some("concept--binary-relation"),);

    assert_eq!(document.title(), Some("Relação Binária"),);

    assert_eq!(document.keyword("LANGUAGE").unwrap()[0], "pt-br",);

    assert_eq!(document.id_links().len(), 1);

    assert_eq!(
        document.id_links()[0].target_id(),
        "concept--cartesian-product",
    );

    assert_eq!(
        document.id_links()[0].description(),
        Some("Produto cartesiano"),
    );
}

#[test]
fn parses_documents_without_org_id() {
    let source = r#"
#+TITLE: Documento sem identificador
#+STATUS: draft
"#;

    let document = parse_org_document("estudo/conceitos/example.org".into(), source);

    assert_eq!(document.org_id(), None);

    assert_eq!(document.title(), Some("Documento sem identificador"),);
}

static NEXT_ID: AtomicU64 = AtomicU64::new(0);

fn temporary_vault() -> std::path::PathBuf {
    let id = NEXT_ID.fetch_add(1, Ordering::Relaxed);

    std::env::temp_dir().join(format!("knowledge-graph-test-{}-{id}", std::process::id(),))
}

#[test]
fn imports_org_documents_from_vault() {
    let root = temporary_vault();

    let directories = [
        "estudo/conceitos",
        "estudo/definicoes",
        "estudo/formalizacoes",
        "estudo/realizacoes",
        "fontes/autores",
        "fontes/referencias",
    ];

    for directory in directories {
        fs::create_dir_all(root.join(directory)).unwrap();
    }

    let files = [
        (
            "estudo/conceitos/relacao.org",
            ":PROPERTIES:\n:ID: concept--relation\n:END:\n#+TITLE: Relação\n",
        ),
        (
            "estudo/definicoes/relation.org",
            ":PROPERTIES:\n:ID: definition--relation\n:END:\n#+TITLE: Definição de relação\n",
        ),
        (
            "estudo/formalizacoes/relation.org",
            ":PROPERTIES:\n:ID: formalization--relation\n:END:\n#+TITLE: Formalização de relação\n",
        ),
        (
            "estudo/realizacoes/relation.org",
            ":PROPERTIES:\n:ID: realization--relation\n:END:\n#+TITLE: Realização de relação\n",
        ),
        (
            "fontes/autores/aho.org",
            ":PROPERTIES:\n:ID: author--aho\n:END:\n#+TITLE: Alfred Aho\n",
        ),
        (
            "fontes/referencias/dragon-book.org",
            ":PROPERTIES:\n:ID: reference--dragon-book\n:END:\n#+TITLE: Compilers\n",
        ),
    ];

    for (relative_path, content) in files {
        let path = root.join(relative_path);
        fs::write(path, content).unwrap();
    }

    // Arquivos que não sejam Org-mode devem ser ignorados.
    fs::write(root.join("estudo/conceitos/image.png"), b"not an org file").unwrap();

    let graph = import_vault(&root).unwrap();

    assert_eq!(graph.node_count(), 6);
    assert_eq!(graph.edge_count(), 0);

    assert_eq!(
        graph
            .nodes()
            .filter(|n| n.kind() == NodeKind::Concept)
            .count(),
        1,
    );

    assert_eq!(
        graph
            .nodes()
            .filter(|n| n.kind() == NodeKind::Definition)
            .count(),
        1,
    );

    assert_eq!(
        graph
            .nodes()
            .filter(|n| n.kind() == NodeKind::Formalization)
            .count(),
        1,
    );

    assert_eq!(
        graph
            .nodes()
            .filter(|n| n.kind() == NodeKind::Realization)
            .count(),
        1,
    );

    assert_eq!(
        graph
            .nodes()
            .filter(|n| n.kind() == NodeKind::Author)
            .count(),
        1,
    );

    assert_eq!(
        graph
            .nodes()
            .filter(|n| n.kind() == NodeKind::Reference)
            .count(),
        1,
    );

    assert!(graph.validate().is_ok());

    fs::remove_dir_all(root).unwrap();
}
