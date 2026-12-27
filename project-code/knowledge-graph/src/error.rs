//! src/error.rs
//! Tipos de erro da biblioteca.

use std::fmt;

use crate::id::NodeId;
use crate::schema::{NodeKind, RelationKind};

/// Erros que podem ocorrer durante operações sobre grafos.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum GraphError {
    /// Já existe um nó com esse identificador.
    DuplicateNodeId(NodeId),

    /// A categoria do nó não está permitida pelo esquema.
    NodeKindNotAllowed(NodeKind),

    /// O nó de origem não existe.
    UnknownSource(NodeId),

    /// O nó de destino não existe.
    UnknownTarget(NodeId),

    /// A relação não é permitida pelo esquema.
    InvalidRelation {
        from: NodeKind,
        relation: RelationKind,
        to: NodeKind,
    },

    /// Não existem mais identificadores numéricos disponíveis.
    EdgeIdExhausted,

    /// Os índices de adjacência apresentam inconsistências.
    AdjacencyIndexInconsistent,
}

impl fmt::Display for GraphError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::DuplicateNodeId(id) => {
                write!(f, "duplicate node identifier: {}", id.as_str())
            }

            Self::NodeKindNotAllowed(kind) => {
                write!(f, "node kind not allowed: {:?}", kind)
            }

            Self::UnknownSource(id) => {
                write!(f, "unknown source node: {}", id.as_str())
            }

            Self::UnknownTarget(id) => {
                write!(f, "unknown target node: {}", id.as_str())
            }

            Self::InvalidRelation { from, relation, to } => {
                write!(
                    f,
                    "invalid relation: {:?} --{:?}--> {:?}",
                    from, relation, to
                )
            }

            Self::EdgeIdExhausted => {
                write!(f, "edge identifier space exhausted")
            }

            Self::AdjacencyIndexInconsistent => {
                write!(f, "adjacency indexes are inconsistent")
            }
        }
    }
}

impl std::error::Error for GraphError {}
