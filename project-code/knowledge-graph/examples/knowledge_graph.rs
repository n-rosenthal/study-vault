use knowledge_graph::{Graph, GraphSchema, Node, NodeId, NodeKind, RelationKind};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    // Define o esquema.
    let mut schema = GraphSchema::new();

    schema
        .allow_relation(
            NodeKind::Person,
            RelationKind::AuthoredBy,
            NodeKind::Document,
        )
        .allow_relation(NodeKind::Person, RelationKind::RelatedTo, NodeKind::Person);

    // Constrói o grafo.
    let mut graph: Graph<String, String> = Graph::new(schema);

    // Constrói os nós.
    let person = Node::new(
        NodeId::new("person-001"),
        NodeKind::Person,
        "Alan Turing".to_string(),
    );

    let document = Node::new(
        NodeId::new("document-001"),
        NodeKind::Document,
        "Computing Machinery and Intelligence".to_string(),
    );

    // Insere os nós.
    graph.insert_node(person)?;
    graph.insert_node(document)?;

    // Estabelece uma relação.
    let edge_id = graph.insert_edge(
        NodeId::new("person-001"),
        RelationKind::AuthoredBy,
        NodeId::new("document-001"),
    )?;

    // Consulta a estrutura.
    println!("Nodes: {}", graph.node_count());
    println!("Edges: {}", graph.edge_count());

    let successors = graph.successors(&NodeId::new("person-001")).unwrap();

    for node in successors {
        println!("Successor: {}", node.value());
    }

    // Verifica as invariantes.
    graph.validate()?;

    // Remove uma aresta.
    graph.remove_edge(edge_id);

    // Verifica novamente.
    graph.validate()?;

    Ok(())
}
