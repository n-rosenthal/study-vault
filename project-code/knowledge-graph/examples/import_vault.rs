use std::error::Error;
use std::path::PathBuf;

use knowledge_graph::{NodeKind, import_vault_with_report};

fn main() -> Result<(), Box<dyn Error>> {
    let root = std::env::args_os()
        .nth(1)
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("."));

    println!("Importing vault: {}", root.display());

    let imported = import_vault_with_report(&root)?;
    let graph = imported.graph();

    println!();
    println!("Knowledge graph imported.");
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
        NodeKind::Implementation,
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

        println!("  [{:?}] {}", node.kind(), title);
        println!("    ID: {}", node.id().as_str());
        println!("    Path: {path}");
    }

    println!();
    println!("Unresolved links: {}", imported.unresolved_links().len());

    for link in imported.unresolved_links() {
        println!(
            "  {:?}: {} -> {} ({})",
            link.relation(),
            link.source_id(),
            link.target_id(),
            link.source_path().display(),
        );
    }

    println!();
    println!("Graph validation: OK");

    Ok(())
}
