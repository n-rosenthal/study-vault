//! Knowledge Graph
//!
//! Biblioteca para representação e manipulação de grafos
//! de conhecimento.

pub mod attributes;
pub mod edge;
pub mod error;
pub mod graph;
pub mod id;
pub mod node;
pub mod schema;

pub mod org;
pub mod presets;
pub mod query;
pub mod traversal;
pub mod vault;

// Reexportações da API pública.

pub use attributes::Attributes;
pub use edge::Edge;
pub use error::GraphError;
pub use graph::Graph;
pub use id::{EdgeId, NodeId};
pub use node::Node;
pub use schema::{GraphSchema, NodeKind, RelationConstraint, RelationKind};

pub use org::{OrgDocument, OrgLink, parse_org_document};
pub use query::{TripleMatch, TriplePattern};

pub use presets::{org_knowledge_schema, study_vault_schema};

pub use vault::{VaultError, classify_vault_path, import_vault};
