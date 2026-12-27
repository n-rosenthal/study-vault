//! src/schema.rs
//! Definição de esquemas e restrições estruturais para grafos.

use std::collections::HashSet;

/// Categoria de um nó de grafo.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum NodeKind {
    // Entidades.
    Person,
    Organization,
    Author,

    // Recursos documentais.
    Document,
    StudyNote,
    Reference,

    // Conhecimento.
    Concept,
    Definition,

    // Desenvolvimento do conhecimento.
    Formalization,
    Realization,

    // Compatibilidade com o modelo anterior.
    Implementation,
}

/// Categoria semântica de uma relação.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum RelationKind {
    // Relações gerais.
    RelatedTo,
    MemberOf,
    DerivedFrom,
    DependsOn,

    // Relações bibliográficas.
    AuthoredBy,
    Cites,

    // Relações conceituais.
    Discusses,
    Defines,

    // Relações formais.
    Formalizes,
    Extends,

    // Relações de realização e implementação.
    Realizes,
    Implements,
}

/// Restrição que determina quais categorias de nós
/// podem participar de determinada relação.
///
/// Uma restrição possui a forma:
///
/// `from --relation--> to`
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct RelationConstraint {
    from: NodeKind,
    relation: RelationKind,
    to: NodeKind,
}

impl RelationConstraint {
    /// Cria uma nova restrição de relação.
    pub const fn new(from: NodeKind, relation: RelationKind, to: NodeKind) -> Self {
        Self { from, relation, to }
    }

    /// Retorna a categoria do nó de origem.
    pub const fn from(&self) -> NodeKind {
        self.from
    }

    /// Retorna a categoria da relação.
    pub const fn relation(&self) -> RelationKind {
        self.relation
    }

    /// Retorna a categoria do nó de destino.
    pub const fn to(&self) -> NodeKind {
        self.to
    }
}

/// Esquema de um grafo.
///
/// Define as categorias de nós permitidas e as restrições
/// aplicáveis às relações entre eles.
///
/// O esquema utiliza uma política de mundo fechado:
/// categorias e relações somente são permitidas quando
/// explicitamente declaradas.
#[derive(Clone, Debug, Default)]
pub struct GraphSchema {
    /// Categorias de nós permitidas.
    node_kinds: HashSet<NodeKind>,

    /// Relações permitidas entre categorias de nós.
    relations: HashSet<RelationConstraint>,
}

impl GraphSchema {
    /// Cria um esquema vazio.
    ///
    /// Inicialmente, nenhuma categoria ou relação é permitida.
    pub fn new() -> Self {
        Self::default()
    }

    /// Permite uma categoria de nó.
    ///
    /// Não estabelece nenhuma restrição sobre as relações
    /// das quais essa categoria pode participar.
    pub fn allow_node_kind(&mut self, kind: NodeKind) -> &mut Self {
        self.node_kinds.insert(kind);
        self
    }

    /// Permite uma relação entre duas categorias de nós.
    ///
    /// As categorias de origem e destino são automaticamente
    /// adicionadas ao conjunto de categorias permitidas.
    pub fn allow_relation(
        &mut self,
        from: NodeKind,
        relation: RelationKind,
        to: NodeKind,
    ) -> &mut Self {
        self.node_kinds.insert(from);
        self.node_kinds.insert(to);

        self.relations
            .insert(RelationConstraint::new(from, relation, to));

        self
    }

    /// Retorna se uma categoria de nó é permitida.
    pub fn allows_node_kind(&self, kind: NodeKind) -> bool {
        self.node_kinds.contains(&kind)
    }

    /// Retorna se uma relação entre duas categorias
    /// de nós é permitida.
    ///
    /// A direção da relação é significativa:
    ///
    /// `A --R--> B` não implica `B --R--> A`.
    pub fn allows_relation(&self, from: NodeKind, relation: RelationKind, to: NodeKind) -> bool {
        self.relations
            .contains(&RelationConstraint::new(from, relation, to))
    }

    /// Retorna o conjunto de categorias de nós permitidas.
    pub fn node_kinds(&self) -> &HashSet<NodeKind> {
        &self.node_kinds
    }

    /// Retorna o conjunto de restrições de relações.
    pub fn relations(&self) -> &HashSet<RelationConstraint> {
        &self.relations
    }

    /// Retorna se o esquema não possui categorias ou relações.
    pub fn is_empty(&self) -> bool {
        self.node_kinds.is_empty() && self.relations.is_empty()
    }

    /// Retorna a quantidade de categorias de nós permitidas.
    pub fn node_kind_count(&self) -> usize {
        self.node_kinds.len()
    }

    /// Retorna a quantidade de relações permitidas.
    pub fn relation_count(&self) -> usize {
        self.relations.len()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn creates_empty_schema() {
        let schema = GraphSchema::new();

        assert!(schema.is_empty());
        assert_eq!(schema.node_kind_count(), 0);
        assert_eq!(schema.relation_count(), 0);
    }

    #[test]
    fn allows_node_kinds() {
        let mut schema = GraphSchema::new();

        schema.allow_node_kind(NodeKind::Person);

        assert!(schema.allows_node_kind(NodeKind::Person));
        assert!(!schema.allows_node_kind(NodeKind::Document));
    }

    #[test]
    fn allows_relations() {
        let mut schema = GraphSchema::new();

        schema.allow_relation(
            NodeKind::Person,
            RelationKind::AuthoredBy,
            NodeKind::Document,
        );

        assert!(schema.allows_relation(
            NodeKind::Person,
            RelationKind::AuthoredBy,
            NodeKind::Document,
        ));
    }

    #[test]
    fn relation_allows_its_node_kinds() {
        let mut schema = GraphSchema::new();

        schema.allow_relation(
            NodeKind::Person,
            RelationKind::AuthoredBy,
            NodeKind::Document,
        );

        assert!(schema.allows_node_kind(NodeKind::Person));
        assert!(schema.allows_node_kind(NodeKind::Document));
    }

    #[test]
    fn rejects_undefined_relations() {
        let mut schema = GraphSchema::new();

        schema.allow_relation(
            NodeKind::Person,
            RelationKind::AuthoredBy,
            NodeKind::Document,
        );

        assert!(!schema.allows_relation(
            NodeKind::Document,
            RelationKind::AuthoredBy,
            NodeKind::Person,
        ));

        assert!(!schema.allows_relation(
            NodeKind::Person,
            RelationKind::Discusses,
            NodeKind::Document,
        ));
    }

    #[test]
    fn allows_self_referential_relations() {
        let mut schema = GraphSchema::new();

        schema.allow_relation(
            NodeKind::Concept,
            RelationKind::RelatedTo,
            NodeKind::Concept,
        );

        assert!(schema.allows_relation(
            NodeKind::Concept,
            RelationKind::RelatedTo,
            NodeKind::Concept,
        ));
    }

    #[test]
    fn does_not_duplicate_constraints() {
        let mut schema = GraphSchema::new();

        schema
            .allow_relation(
                NodeKind::Person,
                RelationKind::AuthoredBy,
                NodeKind::Document,
            )
            .allow_relation(
                NodeKind::Person,
                RelationKind::AuthoredBy,
                NodeKind::Document,
            );

        assert_eq!(schema.relation_count(), 1);
    }
}
