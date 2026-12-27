use std::collections::HashSet;

use knowledge_graph::{Graph, GraphSchema, Node, NodeId, NodeKind, RelationKind};

fn sample_graph() -> Graph<String, String> {
    let mut schema = GraphSchema::new();

    schema.allow_relation(
        NodeKind::Concept,
        RelationKind::RelatedTo,
        NodeKind::Concept,
    );

    let mut graph = Graph::new(schema);

    for id in ["a", "b", "c", "d", "isolated"] {
        graph
            .insert_node(Node::new(
                NodeId::new(id),
                NodeKind::Concept,
                id.to_string(),
            ))
            .unwrap();
    }

    let edges = [("a", "b"), ("a", "c"), ("b", "d"), ("c", "d"), ("d", "a")];

    for (from, to) in edges {
        graph
            .insert_edge(NodeId::new(from), RelationKind::RelatedTo, NodeId::new(to))
            .unwrap();
    }

    graph
}

fn node_ids(nodes: &[&Node<String, String>]) -> HashSet<String> {
    nodes
        .iter()
        .map(|node| node.id().as_str().to_string())
        .collect()
}

#[test]
fn breadth_first_search_visits_reachable_nodes() {
    let graph = sample_graph();

    let traversal = graph.bfs(&NodeId::new("a")).unwrap();

    assert_eq!(traversal[0].id().as_str(), "a");

    let visited = node_ids(&traversal);

    assert_eq!(
        visited,
        HashSet::from([
            "a".to_string(),
            "b".to_string(),
            "c".to_string(),
            "d".to_string(),
        ])
    );
}

#[test]
fn depth_first_search_visits_reachable_nodes() {
    let graph = sample_graph();

    let traversal = graph.dfs(&NodeId::new("a")).unwrap();

    assert_eq!(traversal[0].id().as_str(), "a");

    let visited = node_ids(&traversal);

    assert_eq!(
        visited,
        HashSet::from([
            "a".to_string(),
            "b".to_string(),
            "c".to_string(),
            "d".to_string(),
        ])
    );
}

#[test]
fn shortest_path_finds_minimum_path() {
    let graph = sample_graph();

    let path = graph
        .shortest_path(&NodeId::new("a"), &NodeId::new("d"))
        .unwrap();

    assert_eq!(path.len(), 3);

    assert_eq!(path.first().unwrap().id().as_str(), "a");
    assert_eq!(path.last().unwrap().id().as_str(), "d");

    // Verifica se cada par consecutivo possui uma aresta.
    for pair in path.windows(2) {
        let edges = graph.outgoing_edges(pair[0].id()).unwrap();

        assert!(edges.iter().any(|edge| edge.to() == pair[1].id()));
    }
}

#[test]
fn shortest_path_returns_single_node_for_same_origin_and_destination() {
    let graph = sample_graph();

    let path = graph
        .shortest_path(&NodeId::new("a"), &NodeId::new("a"))
        .unwrap();

    assert_eq!(path.len(), 1);
    assert_eq!(path[0].id().as_str(), "a");
}

#[test]
fn traversal_returns_none_for_unknown_start() {
    let graph = sample_graph();

    assert!(graph.bfs(&NodeId::new("unknown")).is_none());

    assert!(graph.dfs(&NodeId::new("unknown")).is_none());
}

#[test]
fn shortest_path_returns_none_when_destination_is_unreachable() {
    let graph = sample_graph();

    assert!(
        graph
            .shortest_path(&NodeId::new("a"), &NodeId::new("isolated"),)
            .is_none()
    );
}

#[test]
fn traversal_handles_cycles() {
    let graph = sample_graph();

    // Existe um ciclo: a -> b -> d -> a.
    let traversal = graph.bfs(&NodeId::new("a")).unwrap();

    let visited = node_ids(&traversal);

    assert_eq!(visited.len(), 4);
}
