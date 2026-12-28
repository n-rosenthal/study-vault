//! Implementação de arestas para grafos.

use crate::attributes::Attributes;
use crate::id::{EdgeId, NodeId};
use crate::provenance::EdgeProvenance;
use crate::schema::RelationKind;

/// Uma aresta de grafo que conecta dois nós por meio
/// de uma relação identificada por `RelationKind`.
///
/// Seus atributos são valores de tipo `A`.
///
/// Uma aresta também pode registrar múltiplas proveniências,
/// identificando as fontes que justificam sua existência.
#[derive(Clone, Debug, PartialEq)]
pub struct Edge<A> {
    /// Identificador único da aresta.
    id: EdgeId,

    /// Identificador do nó de origem.
    from: NodeId,

    /// Tipo semântico da relação.
    relation: RelationKind,

    /// Identificador do nó de destino.
    to: NodeId,

    /// Atributos adicionais da aresta.
    attributes: Attributes<A>,

    /// Fontes que justificam a existência da aresta.
    provenance: Vec<EdgeProvenance>,
}

impl<A> Edge<A> {
    /// Constrói uma nova aresta com atributos.
    pub(crate) fn with_attributes(
        id: EdgeId,
        from: NodeId,
        relation: RelationKind,
        to: NodeId,
        attributes: Attributes<A>,
    ) -> Self {
        Self {
            id,
            from,
            relation,
            to,
            attributes,
            provenance: Vec::new(),
        }
    }

    /// Retorna o identificador da aresta.
    pub const fn id(&self) -> EdgeId {
        self.id
    }

    /// Retorna o identificador do nó de origem.
    pub fn from(&self) -> &NodeId {
        &self.from
    }

    /// Retorna o tipo da relação.
    pub const fn relation(&self) -> RelationKind {
        self.relation
    }

    /// Retorna o identificador do nó de destino.
    pub fn to(&self) -> &NodeId {
        &self.to
    }

    /// Retorna os atributos da aresta.
    pub fn attributes(&self) -> &Attributes<A> {
        &self.attributes
    }

    /// Recupera um atributo pelo nome.
    pub fn get_attribute(&self, key: &str) -> Option<&A> {
        self.attributes.get(key)
    }

    /// Insere ou substitui um atributo.
    ///
    /// Retorna o valor anterior, caso exista.
    pub fn insert_attribute(&mut self, key: impl Into<String>, value: A) -> Option<A> {
        self.attributes.insert(key.into(), value)
    }

    /// Remove um atributo.
    ///
    /// Retorna o valor removido, caso exista.
    pub fn remove_attribute(&mut self, key: &str) -> Option<A> {
        self.attributes.remove(key)
    }

    /// Retorna as proveniências da aresta.
    pub fn provenance(&self) -> &[EdgeProvenance] {
        &self.provenance
    }

    /// Acrescenta uma proveniência, evitando duplicatas.
    ///
    /// Retorna `true` se a proveniência foi acrescentada.
    pub(crate) fn add_provenance(&mut self, provenance: EdgeProvenance) -> bool {
        if self.provenance.contains(&provenance) {
            return false;
        }

        self.provenance.push(provenance);
        true
    }
}
