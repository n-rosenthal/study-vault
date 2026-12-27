use std::fs;
use std::sync::atomic::{AtomicU64, Ordering};

use knowledge_graph::{
    Graph, NodeId, NodeKind, RelationKind, TriplePattern, import_vault_with_report,
};

static NEXT_ID: AtomicU64 = AtomicU64::new(0);

fn temporary_vault() -> std::path::PathBuf {
    let id = NEXT_ID.fetch_add(1, Ordering::Relaxed);

    std::env::temp_dir().join(format!("knowledge-graph-vault-{}-{id}", std::process::id(),))
}

fn create_directories(root: &std::path::Path) {
    for directory in [
        "estudo/conceitos",
        "estudo/definicoes",
        "estudo/formalizacoes",
        "estudo/realizacoes",
        "fontes/autores",
        "fontes/referencias",
    ] {
        fs::create_dir_all(root.join(directory)).unwrap();
    }
}

#[test]
fn imports_multiple_entities_from_one_org_file() {
    let root = temporary_vault();

    create_directories(&root);

    fs::write(
        root.join("estudo/conceitos/operacao-binaria.org"),
        r#"
:PROPERTIES:
:ID: concept--binary-operation
:END:
#+TITLE: Operação Binária
#+NOTE_TYPE: conceito

* Definição
:PROPERTIES:
:ID: definition--binary-operation
:ROLE: definition
:END:

Uma operação binária é...

* Formalização
:PROPERTIES:
:ID: formalization--binary-operation
:ROLE: formalization
:END:

Formalização matemática...

* Realização
:PROPERTIES:
:ID: realization--binary-operation-lean
:ROLE: realization
:LANG: lean4
:END:

Implementação em Lean...
"#,
    )
    .unwrap();

    let imported = import_vault_with_report(&root).unwrap();

    let graph = imported.graph();

    assert_eq!(graph.node_count(), 4);

    assert_eq!(
        graph
            .get_node(&NodeId::new("concept--binary-operation"))
            .unwrap()
            .kind(),
        NodeKind::Concept,
    );

    assert_eq!(
        graph
            .get_node(&NodeId::new("definition--binary-operation"))
            .unwrap()
            .kind(),
        NodeKind::Definition,
    );

    assert_eq!(
        graph
            .get_node(&NodeId::new("formalization--binary-operation"))
            .unwrap()
            .kind(),
        NodeKind::Formalization,
    );

    assert_eq!(
        graph
            .get_node(&NodeId::new("realization--binary-operation-lean"))
            .unwrap()
            .kind(),
        NodeKind::Realization,
    );

    // Definition -> Concept
    assert_eq!(graph.edges_by_relation(RelationKind::Defines).len(), 1,);

    // Formalization -> Concept
    assert_eq!(graph.edges_by_relation(RelationKind::Formalizes).len(), 1,);

    // Realization -> Concept
    assert_eq!(graph.edges_by_relation(RelationKind::Realizes).len(), 1,);

    assert!(graph.validate().is_ok());

    fs::remove_dir_all(root).unwrap();
}

#[test]
fn resolves_reference_authors() {
    let root = temporary_vault();

    create_directories(&root);

    fs::write(
        root.join("fontes/autores/lang.org"),
        r#"
:PROPERTIES:
:ID: author--serge-lang
:END:
#+TITLE: LANG, Serge
#+NOTE_TYPE: autor
"#,
    )
    .unwrap();

    fs::write(
        root.join("fontes/referencias/algebra.org"),
        r#"
:PROPERTIES:
:ID: reference--algebra
:END:
#+TITLE: Algebra
#+NOTE_TYPE: referencia
#+REF_AUTOR: [[id:author--serge-lang]]
#+REF_ANO: 1965
#+REF_EDITORA: Springer
"#,
    )
    .unwrap();

    let imported = import_vault_with_report(&root).unwrap();

    let graph = imported.graph();

    assert_eq!(graph.node_count(), 2);

    assert_eq!(graph.edges_by_relation(RelationKind::AuthoredBy).len(), 1,);

    let reference = graph.get_node(&NodeId::new("reference--algebra")).unwrap();

    assert_eq!(
        reference.attributes().get("ref_ano"),
        Some(&"1965".to_string()),
    );

    assert_eq!(
        reference.attributes().get("ref_editora"),
        Some(&"Springer".to_string()),
    );

    assert!(imported.unresolved_links().is_empty());

    fs::remove_dir_all(root).unwrap();
}

#[test]
fn reports_unresolved_author_ids() {
    let root = temporary_vault();

    create_directories(&root);

    fs::write(
        root.join("fontes/referencias/algebra.org"),
        r#"
:PROPERTIES:
:ID: reference--algebra
:END:
#+TITLE: Algebra
#+NOTE_TYPE: referencia
#+REF_AUTOR: [[id:ref--aho]]
"#,
    )
    .unwrap();

    let imported = import_vault_with_report(&root).unwrap();

    assert_eq!(imported.unresolved_links().len(), 1);

    let unresolved = &imported.unresolved_links()[0];

    assert_eq!(unresolved.source_id(), "reference--algebra",);

    assert_eq!(unresolved.target_id(), "ref--aho",);

    assert_eq!(unresolved.relation(), RelationKind::AuthoredBy,);

    fs::remove_dir_all(root).unwrap();
}

#[test]
fn imports_org_navigation_links() {
    let root = temporary_vault();

    create_directories(&root);

    fs::write(
        root.join("estudo/conceitos/a.org"),
        r#"
:PROPERTIES:
:ID: concept--a
:END:
#+TITLE: Conceito A
#+NOTE_TYPE: conceito

* Descrição

Relacionado a [[id:concept--b][Conceito B]].
"#,
    )
    .unwrap();

    fs::write(
        root.join("estudo/conceitos/b.org"),
        r#"
:PROPERTIES:
:ID: concept--b
:END:
#+TITLE: Conceito B
#+NOTE_TYPE: conceito
"#,
    )
    .unwrap();

    let imported = import_vault_with_report(&root).unwrap();

    let graph = imported.graph();

    assert_eq!(graph.node_count(), 2);

    assert_eq!(graph.edges_by_relation(RelationKind::LinksTo).len(), 1,);

    let source = graph.get_node(&NodeId::new("concept--a")).unwrap();

    let target = graph.get_node(&NodeId::new("concept--b")).unwrap();

    assert_eq!(
        graph
            .successors_by_relation(source.id(), RelationKind::LinksTo,)
            .unwrap()
            .len(),
        1,
    );

    assert_eq!(target.value().title(), Some("Conceito B"));

    assert!(graph.validate().is_ok());

    fs::remove_dir_all(root).unwrap();
}

#[test]
fn semantic_query_finds_definitions() {
    let root = temporary_vault();

    create_directories(&root);

    fs::write(
        root.join("estudo/conceitos/group.org"),
        r#"
:PROPERTIES:
:ID: concept--group
:END:
#+TITLE: Grupo
#+NOTE_TYPE: conceito

* Definição
:PROPERTIES:
:ID: definition--group
:ROLE: definition
:END:
"#,
    )
    .unwrap();

    let imported = import_vault_with_report(&root).unwrap();

    let graph: &Graph<_, _> = imported.graph();

    let results = graph.query(
        TriplePattern::new()
            .with_from_kind(NodeKind::Definition)
            .with_relation(RelationKind::Defines)
            .with_to_kind(NodeKind::Concept),
    );

    assert_eq!(results.len(), 1);

    assert_eq!(results[0].from().id().as_str(), "definition--group",);

    assert_eq!(results[0].to().id().as_str(), "concept--group",);

    fs::remove_dir_all(root).unwrap();
}
