//! src/node.rs
//! Implementação de nós para grafos.

use crate::attributes::Attributes;
use crate::id::NodeId;
use crate::schema::NodeKind;

/// Um nó de grafo com valor `T` e atributos de tipo `A`.
#[derive(Clone, Debug, PartialEq)]
pub struct Node<T, A> {
    /// Identificador único do nó.
    id: NodeId,

    /// Categoria do nó.
    kind: NodeKind,

    /// Valor armazenado.
    value: T,

    /// Atributos adicionais.
    attributes: Attributes<A>,
}

impl<T, A> Node<T, A> {
    /// Constrói um novo nó sem atributos.
    pub fn new(id: NodeId, kind: NodeKind, value: T) -> Self {
        Self {
            id,
            kind,
            value,
            attributes: Attributes::new(),
        }
    }

    /// Constrói um novo nó com atributos.
    pub fn with_attributes(
        id: NodeId,
        kind: NodeKind,
        value: T,
        attributes: Attributes<A>,
    ) -> Self {
        Self {
            id,
            kind,
            value,
            attributes,
        }
    }

    /// Retorna o identificador do nó.
    pub fn id(&self) -> &NodeId {
        &self.id
    }

    /// Retorna a categoria do nó.
    pub fn kind(&self) -> NodeKind {
        self.kind
    }

    /// Retorna uma referência ao valor armazenado.
    pub fn value(&self) -> &T {
        &self.value
    }

    /// Retorna uma referência mutável ao valor armazenado.
    pub fn value_mut(&mut self) -> &mut T {
        &mut self.value
    }

    /// Retorna os atributos do nó.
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
}
