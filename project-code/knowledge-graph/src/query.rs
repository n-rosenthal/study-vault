//! src/query.rs
//! Consultas sobre padrões de relações em grafos de conhecimento.

use std::collections::HashSet;

use crate::edge::Edge;
use crate::graph::Graph;
use crate::id::NodeId;
use crate::node::Node;
use crate::schema::{NodeKind, RelationKind};

/// Padrão de consulta sobre uma relação.
///
/// Cada componente é opcional. Componentes não especificados
/// não restringem os resultados.
///
/// Exemplo:
///
/// `(Person)-[AuthoredBy]->(Document)`
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct TriplePattern {
    from_kind: Option<NodeKind>,
    relation: Option<RelationKind>,
    to_kind: Option<NodeKind>,
}

impl TriplePattern {
    /// Cria um padrão sem restrições.
    pub const fn new() -> Self {
        Self {
            from_kind: None,
            relation: None,
            to_kind: None,
        }
    }

    /// Restringe a categoria do nó de origem.
    pub const fn with_from_kind(mut self, kind: NodeKind) -> Self {
        self.from_kind = Some(kind);
        self
    }

    /// Restringe o tipo da relação.
    pub const fn with_relation(mut self, relation: RelationKind) -> Self {
        self.relation = Some(relation);
        self
    }

    /// Restringe a categoria do nó de destino.
    pub const fn with_to_kind(mut self, kind: NodeKind) -> Self {
        self.to_kind = Some(kind);
        self
    }

    /// Retorna a categoria de origem especificada.
    pub const fn from_kind(&self) -> Option<NodeKind> {
        self.from_kind
    }

    /// Retorna a relação especificada.
    pub const fn relation(&self) -> Option<RelationKind> {
        self.relation
    }

    /// Retorna a categoria de destino especificada.
    pub const fn to_kind(&self) -> Option<NodeKind> {
        self.to_kind
    }

    /// Verifica se uma tripla satisfaz o padrão.
    pub fn matches(&self, from: NodeKind, relation: RelationKind, to: NodeKind) -> bool {
        self.from_kind.is_none_or(|kind| kind == from)
            && self.relation.is_none_or(|kind| kind == relation)
            && self.to_kind.is_none_or(|kind| kind == to)
    }
}

/// Resultado de uma consulta sobre uma relação.
///
/// Contém referências aos nós de origem e destino e à aresta
/// que estabelece a relação entre eles.
pub struct TripleMatch<'a, T, A> {
    from: &'a Node<T, A>,
    edge: &'a Edge<A>,
    to: &'a Node<T, A>,
}

impl<'a, T, A> TripleMatch<'a, T, A> {
    fn new(from: &'a Node<T, A>, edge: &'a Edge<A>, to: &'a Node<T, A>) -> Self {
        Self { from, edge, to }
    }

    /// Retorna o nó de origem.
    pub fn from(&self) -> &'a Node<T, A> {
        self.from
    }

    /// Retorna a aresta que estabelece a relação.
    pub fn edge(&self) -> &'a Edge<A> {
        self.edge
    }

    /// Retorna o nó de destino.
    pub fn to(&self) -> &'a Node<T, A> {
        self.to
    }
}

impl<T, A> Graph<T, A> {
    /// Executa uma consulta baseada em um padrão de relações.
    ///
    /// Retorna todas as triplas que satisfazem o padrão.
    ///
    /// A ordem dos resultados não é determinística,
    /// pois o armazenamento interno utiliza HashMap.
    ///
    /// A complexidade temporal é O(E).
    pub fn query(&self, pattern: TriplePattern) -> Vec<TripleMatch<'_, T, A>> {
        self.edges()
            .filter_map(|edge| {
                let from = self.get_node(edge.from())?;
                let to = self.get_node(edge.to())?;

                pattern
                    .matches(from.kind(), edge.relation(), to.kind())
                    .then_some(TripleMatch::new(from, edge, to))
            })
            .collect()
    }

    /// Retorna todas as arestas de determinado tipo de relação.
    pub fn edges_by_relation(&self, relation: RelationKind) -> Vec<&Edge<A>> {
        self.edges()
            .filter(|edge| edge.relation() == relation)
            .collect()
    }

    /// Retorna os sucessores de um nó conectados por determinada relação.
    ///
    /// Cada nó aparece apenas uma vez, mesmo que existam
    /// arestas paralelas.
    ///
    /// Retorna `None` caso o nó de origem não exista.
    pub fn successors_by_relation(
        &self,
        id: &NodeId,
        relation: RelationKind,
    ) -> Option<Vec<&Node<T, A>>> {
        let edges = self.outgoing_edges(id)?;

        let mut seen = HashSet::new();
        let mut result = Vec::new();

        for edge in edges {
            if edge.relation() != relation {
                continue;
            }

            if seen.insert(edge.to().clone()) {
                if let Some(node) = self.get_node(edge.to()) {
                    result.push(node);
                }
            }
        }

        Some(result)
    }

    /// Retorna os predecessores de um nó conectados por determinada relação.
    ///
    /// Cada nó aparece apenas uma vez, mesmo que existam
    /// arestas paralelas.
    ///
    /// Retorna `None` caso o nó de destino não exista.
    pub fn predecessors_by_relation(
        &self,
        id: &NodeId,
        relation: RelationKind,
    ) -> Option<Vec<&Node<T, A>>> {
        let edges = self.incoming_edges(id)?;

        let mut seen = HashSet::new();
        let mut result = Vec::new();

        for edge in edges {
            if edge.relation() != relation {
                continue;
            }

            if seen.insert(edge.from().clone()) {
                if let Some(node) = self.get_node(edge.from()) {
                    result.push(node);
                }
            }
        }

        Some(result)
    }
}
