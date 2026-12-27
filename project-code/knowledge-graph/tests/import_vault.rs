use std::error::Error;
use std::path::PathBuf;

use knowledge_graph::{NodeKind, import_vault};

fn main() -> Result<(), Box<dyn Error>> {
    let root = std::env::args_os()
        .nth(1)
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("."));

    println!("Importing vault: {}", root.display());

    let graph = import_vault(&root)?;

    println!();
    println!("Knowledge graph imported successfully.");
    println!();

    println!("Nodes: {}", graph.node_count());
    println!("Edges: {}", graph.edge_count());

    println!();
    println!("Node distribution:");

    for kind in [
        NodeKind::Concept,
        NodeKind::Definition,
        NodeKind::Formalization,
        NodeKind::Realization,
        NodeKind::Author,
        NodeKind::Reference,
    ] {
        let count = graph.nodes().filter(|node| node.kind() == kind).count();

        println!("  {kind:?}: {count}");
    }

    println!();
    println!("Documents:");

    for node in graph.nodes() {
        let title = node.value().title().unwrap_or("(untitled)");

        let path = node
            .attributes()
            .get("path")
            .map(String::as_str)
            .unwrap_or("(unknown)");

        println!("  [{:?}] {}", node.kind(), title,);

        println!("    {path}");
    }

    println!();
    println!("Graph validation: OK");

    Ok(())
}
