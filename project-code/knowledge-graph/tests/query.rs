use knowledge_graph::{Graph, GraphSchema, Node, NodeId, NodeKind, RelationKind, TriplePattern};

fn sample_graph() -> Graph<String, String> {
    let mut schema = GraphSchema::new();

    schema
        .allow_relation(
            NodeKind::Person,
            RelationKind::AuthoredBy,
            NodeKind::Document,
        )
        .allow_relation(
            NodeKind::Person,
            RelationKind::MemberOf,
            NodeKind::Organization,
        )
        .allow_relation(
            NodeKind::Document,
            RelationKind::Discusses,
            NodeKind::Concept,
        );

    let mut graph = Graph::new(schema);

    let nodes = [
        ("person-001", NodeKind::Person),
        ("person-002", NodeKind::Person),
        ("document-001", NodeKind::Document),
        ("document-002", NodeKind::Document),
        ("organization-001", NodeKind::Organization),
        ("concept-001", NodeKind::Concept),
    ];

    for (id, kind) in nodes {
        graph
            .insert_node(Node::new(NodeId::new(id), kind, id.to_string()))
            .unwrap();
    }

    let edges = [
        ("person-001", RelationKind::AuthoredBy, "document-001"),
        ("person-001", RelationKind::AuthoredBy, "document-002"),
        ("person-002", RelationKind::AuthoredBy, "document-001"),
        ("person-001", RelationKind::MemberOf, "organization-001"),
        ("document-001", RelationKind::Discusses, "concept-001"),
    ];

    for (from, relation, to) in edges {
        graph
            .insert_edge(NodeId::new(from), relation, NodeId::new(to))
            .unwrap();
    }

    graph
}

#[test]
fn queries_all_edges() {
    let graph = sample_graph();

    let results = graph.query(TriplePattern::new());

    assert_eq!(results.len(), 5);
}

#[test]
fn queries_by_relation() {
    let graph = sample_graph();

    let pattern = TriplePattern::new().with_relation(RelationKind::AuthoredBy);

    let results = graph.query(pattern);

    assert_eq!(results.len(), 3);

    assert!(
        results
            .iter()
            .all(|result| { result.edge().relation() == RelationKind::AuthoredBy })
    );
}

#[test]
fn queries_by_node_kinds() {
    let graph = sample_graph();

    let pattern = TriplePattern::new()
        .with_from_kind(NodeKind::Person)
        .with_to_kind(NodeKind::Document);

    let results = graph.query(pattern);

    assert_eq!(results.len(), 3);

    assert!(results.iter().all(|result| {
        result.from().kind() == NodeKind::Person && result.to().kind() == NodeKind::Document
    }));
}

#[test]
fn queries_complete_relation_patterns() {
    let graph = sample_graph();

    let pattern = TriplePattern::new()
        .with_from_kind(NodeKind::Document)
        .with_relation(RelationKind::Discusses)
        .with_to_kind(NodeKind::Concept);

    let results = graph.query(pattern);

    assert_eq!(results.len(), 1);

    assert_eq!(results[0].from().id().as_str(), "document-001");

    assert_eq!(results[0].to().id().as_str(), "concept-001");
}

#[test]
fn retrieves_edges_by_relation() {
    let graph = sample_graph();

    let edges = graph.edges_by_relation(RelationKind::AuthoredBy);

    assert_eq!(edges.len(), 3);
}

#[test]
fn retrieves_successors_by_relation() {
    let graph = sample_graph();

    let successors = graph
        .successors_by_relation(&NodeId::new("person-001"), RelationKind::AuthoredBy)
        .unwrap();

    assert_eq!(successors.len(), 2);
}

#[test]
fn retrieves_predecessors_by_relation() {
    let graph = sample_graph();

    let predecessors = graph
        .predecessors_by_relation(&NodeId::new("document-001"), RelationKind::AuthoredBy)
        .unwrap();

    assert_eq!(predecessors.len(), 2);
}

#[test]
fn returns_empty_results_for_unmatched_patterns() {
    let graph = sample_graph();

    let results = graph.query(
        TriplePattern::new()
            .with_relation(RelationKind::Discusses)
            .with_from_kind(NodeKind::Person),
    );

    assert!(results.is_empty());
}

#[test]
fn returns_none_for_unknown_node_in_relation_queries() {
    let graph = sample_graph();

    assert!(
        graph
            .successors_by_relation(&NodeId::new("unknown"), RelationKind::AuthoredBy,)
            .is_none()
    );
}
