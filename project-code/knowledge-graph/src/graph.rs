//! src/graph.rs
//! Implementação e gerenciamento de grafos direcionados.

use std::collections::{HashMap, HashSet};

use crate::attributes::Attributes;
use crate::edge::Edge;
use crate::error::GraphError;
use crate::id::{EdgeId, NodeId};
use crate::node::Node;
use crate::schema::{GraphSchema, RelationKind};

/// Um grafo direcionado, cujos nós armazenam valores de tipo `T`
/// e cujos nós, arestas e próprio grafo possuem atributos de tipo `A`.
///
/// A estrutura mantém índices de adjacência para permitir consultas
/// eficientes às arestas incidentes em cada nó.
///
/// Os campos internos são privados para preservar a integridade
/// estrutural do grafo.
pub struct Graph<T, A> {
    /// Nós indexados por seus identificadores.
    nodes: HashMap<NodeId, Node<T, A>>,

    /// Arestas indexadas por seus identificadores.
    edges: HashMap<EdgeId, Edge<A>>,

    /// Índice das arestas que partem de cada nó.
    outgoing: HashMap<NodeId, HashSet<EdgeId>>,

    /// Índice das arestas que chegam a cada nó.
    incoming: HashMap<NodeId, HashSet<EdgeId>>,

    /// Atributos do próprio grafo.
    attributes: Attributes<A>,

    /// Esquema que define as relações permitidas.
    schema: GraphSchema,

    /// Próximo identificador numérico disponível.
    ///
    /// `None` indica que o espaço de identificadores foi esgotado.
    next_edge_id: Option<u64>,
}

impl<T, A> Graph<T, A> {
    /// Constrói um grafo vazio associado a um esquema.
    pub fn new(schema: GraphSchema) -> Self {
        Self {
            nodes: HashMap::new(),
            edges: HashMap::new(),
            outgoing: HashMap::new(),
            incoming: HashMap::new(),
            attributes: Attributes::new(),
            schema,
            next_edge_id: Some(0),
        }
    }

    /// Constrói um grafo vazio com esquema e atributos.
    pub fn with_attributes(schema: GraphSchema, attributes: Attributes<A>) -> Self {
        Self {
            nodes: HashMap::new(),
            edges: HashMap::new(),
            outgoing: HashMap::new(),
            incoming: HashMap::new(),
            attributes,
            schema,
            next_edge_id: Some(0),
        }
    }

    // ---------------------------------------------------------
    // Nós
    // ---------------------------------------------------------

    /// Insere um nó no grafo.
    ///
    /// A operação verifica:
    ///
    /// - se o identificador já está sendo utilizado;
    /// - se a categoria do nó é permitida pelo esquema.
    ///
    /// Inicializa também os índices de adjacência do novo nó.
    pub fn insert_node(&mut self, node: Node<T, A>) -> Result<(), GraphError> {
        let id = node.id().clone();

        if self.nodes.contains_key(&id) {
            return Err(GraphError::DuplicateNodeId(id));
        }

        if !self.schema.allows_node_kind(node.kind()) {
            return Err(GraphError::NodeKindNotAllowed(node.kind()));
        }

        self.outgoing.entry(id.clone()).or_default();
        self.incoming.entry(id.clone()).or_default();

        self.nodes.insert(id, node);

        Ok(())
    }

    /// Remove um nó e todas as suas arestas incidentes.
    ///
    /// Retorna o nó removido ou `None` caso ele não exista.
    pub fn remove_node(&mut self, id: &NodeId) -> Option<Node<T, A>> {
        if !self.nodes.contains_key(id) {
            return None;
        }

        // Coleta as arestas de entrada e saída.
        // O HashSet evita remover duas vezes uma aresta
        // que conecta o nó a si próprio.
        let mut incident_edges = HashSet::new();

        if let Some(edges) = self.outgoing.get(id) {
            incident_edges.extend(edges.iter().copied());
        }

        if let Some(edges) = self.incoming.get(id) {
            incident_edges.extend(edges.iter().copied());
        }

        // Remove todas as arestas incidentes.
        for edge_id in incident_edges {
            self.remove_edge(edge_id);
        }

        // Remove os índices do nó.
        self.outgoing.remove(id);
        self.incoming.remove(id);

        // Remove e retorna o nó.
        self.nodes.remove(id)
    }

    /// Recupera um nó por seu identificador.
    pub fn get_node(&self, id: &NodeId) -> Option<&Node<T, A>> {
        self.nodes.get(id)
    }

    /// Recupera um nó com acesso mutável.
    ///
    /// A identidade e a categoria permanecem imutáveis.
    pub fn get_node_mut(&mut self, id: &NodeId) -> Option<&mut Node<T, A>> {
        self.nodes.get_mut(id)
    }

    /// Retorna se o grafo contém determinado nó.
    pub fn contains_node(&self, id: &NodeId) -> bool {
        self.nodes.contains_key(id)
    }

    /// Retorna um iterador sobre os nós.
    pub fn nodes(&self) -> impl Iterator<Item = &Node<T, A>> {
        self.nodes.values()
    }

    // ---------------------------------------------------------
    // Arestas
    // ---------------------------------------------------------

    /// Insere uma aresta sem atributos.
    ///
    /// Verifica a existência dos nós de origem e destino
    /// e a validade da relação segundo o esquema.
    ///
    /// Retorna o identificador da aresta criada.
    pub fn insert_edge(
        &mut self,
        from: NodeId,
        relation: RelationKind,
        to: NodeId,
    ) -> Result<EdgeId, GraphError> {
        self.insert_edge_with_attributes(from, relation, to, Attributes::new())
    }

    /// Insere uma aresta associada à sua proveniência.
    ///
    /// Ao contrário de [`insert_edge`], este método reutiliza uma
    /// aresta existente quando encontra outra com a mesma origem,
    /// relação e destino.
    ///
    /// Nesse caso, acrescenta a proveniência à aresta existente,
    /// evitando duplicatas de proveniência.
    ///
    /// Se não existir uma aresta correspondente, cria uma nova.
    ///
    /// A possibilidade de inserir arestas paralelas continua
    /// disponível por meio de [`insert_edge`].
    ///
    /// Retorna o identificador da aresta criada ou reutilizada.
    pub fn insert_edge_with_provenance(
        &mut self,
        from: NodeId,
        relation: RelationKind,
        to: NodeId,
        provenance: crate::provenance::EdgeProvenance,
    ) -> Result<EdgeId, GraphError> {
        // Procura uma aresta com a mesma tripla.
        let existing_id = self.outgoing.get(&from).and_then(|edge_ids| {
            edge_ids.iter().find_map(|edge_id| {
                self.edges.get(edge_id).and_then(|edge| {
                    (edge.relation() == relation && edge.to() == &to).then_some(*edge_id)
                })
            })
        });

        if let Some(edge_id) = existing_id {
            // Reutiliza a aresta e acrescenta a proveniência.
            if let Some(edge) = self.edges.get_mut(&edge_id) {
                edge.add_provenance(provenance);
            }

            return Ok(edge_id);
        }

        // Não há aresta equivalente: cria uma nova.
        let edge_id = self.insert_edge(from, relation, to)?;

        // Registra a proveniência inicial.
        if let Some(edge) = self.edges.get_mut(&edge_id) {
            edge.add_provenance(provenance);
        }

        Ok(edge_id)
    }

    /// Insere uma aresta com atributos.
    ///
    /// A geração do identificador e a atualização dos índices
    /// são responsabilidades exclusivas do grafo.
    pub fn insert_edge_with_attributes(
        &mut self,
        from: NodeId,
        relation: RelationKind,
        to: NodeId,
        attributes: Attributes<A>,
    ) -> Result<EdgeId, GraphError> {
        // Verifica a existência do nó de origem.
        let from_kind = self
            .nodes
            .get(&from)
            .ok_or_else(|| GraphError::UnknownSource(from.clone()))?
            .kind();

        // Verifica a existência do nó de destino.
        let to_kind = self
            .nodes
            .get(&to)
            .ok_or_else(|| GraphError::UnknownTarget(to.clone()))?
            .kind();

        // Verifica a validade semântica da relação.
        if !self.schema.allows_relation(from_kind, relation, to_kind) {
            return Err(GraphError::InvalidRelation {
                from: from_kind,
                relation,
                to: to_kind,
            });
        }

        // Obtém o próximo identificador disponível.
        let raw_id = self.next_edge_id.ok_or(GraphError::EdgeIdExhausted)?;

        // Prepara o próximo identificador.
        self.next_edge_id = raw_id.checked_add(1);

        let id = EdgeId::new(raw_id);

        // Constrói a aresta.
        let edge = Edge::with_attributes(id, from.clone(), relation, to.clone(), attributes);

        // Armazena a aresta.
        self.edges.insert(id, edge);

        // Atualiza os índices de adjacência.
        self.outgoing.entry(from).or_default().insert(id);

        self.incoming.entry(to).or_default().insert(id);

        Ok(id)
    }

    /// Remove uma aresta pelo identificador.
    ///
    /// Atualiza automaticamente os índices de adjacência.
    /// Retorna a aresta removida ou `None` caso não exista.
    pub fn remove_edge(&mut self, id: EdgeId) -> Option<Edge<A>> {
        let edge = self.edges.remove(&id)?;

        if let Some(edges) = self.outgoing.get_mut(edge.from()) {
            edges.remove(&id);
        }

        if let Some(edges) = self.incoming.get_mut(edge.to()) {
            edges.remove(&id);
        }

        Some(edge)
    }

    /// Recupera uma aresta pelo identificador.
    pub fn get_edge(&self, id: EdgeId) -> Option<&Edge<A>> {
        self.edges.get(&id)
    }

    /// Recupera uma aresta com acesso mutável aos seus atributos.
    pub fn get_edge_mut(&mut self, id: EdgeId) -> Option<&mut Edge<A>> {
        self.edges.get_mut(&id)
    }

    /// Retorna se o grafo contém determinada aresta.
    pub fn contains_edge(&self, id: EdgeId) -> bool {
        self.edges.contains_key(&id)
    }

    /// Retorna um iterador sobre as arestas.
    pub fn edges(&self) -> impl Iterator<Item = &Edge<A>> {
        self.edges.values()
    }

    // ---------------------------------------------------------
    // Consultas de adjacência
    // ---------------------------------------------------------

    /// Retorna as arestas de saída de um nó.
    ///
    /// Retorna `None` quando o nó não existe.
    pub fn outgoing_edges(&self, id: &NodeId) -> Option<Vec<&Edge<A>>> {
        let edge_ids = self.outgoing.get(id)?;

        Some(
            edge_ids
                .iter()
                .filter_map(|edge_id| self.edges.get(edge_id))
                .collect(),
        )
    }

    /// Retorna as arestas de entrada de um nó.
    ///
    /// Retorna `None` quando o nó não existe.
    pub fn incoming_edges(&self, id: &NodeId) -> Option<Vec<&Edge<A>>> {
        let edge_ids = self.incoming.get(id)?;

        Some(
            edge_ids
                .iter()
                .filter_map(|edge_id| self.edges.get(edge_id))
                .collect(),
        )
    }

    /// Retorna os nós alcançados diretamente por um nó.
    ///
    /// Cada nó aparece apenas uma vez, mesmo que existam
    /// múltiplas arestas conectando o mesmo par de nós.
    ///
    /// Retorna `None` quando o nó não existe.
    pub fn successors(&self, id: &NodeId) -> Option<Vec<&Node<T, A>>> {
        let edge_ids = self.outgoing.get(id)?;

        let mut seen = HashSet::new();
        let mut successors = Vec::new();

        for edge_id in edge_ids {
            let Some(edge) = self.edges.get(edge_id) else {
                continue;
            };

            if seen.insert(edge.to().clone()) {
                if let Some(node) = self.nodes.get(edge.to()) {
                    successors.push(node);
                }
            }
        }

        Some(successors)
    }

    /// Retorna os nós que possuem arestas direcionadas ao nó dado.
    ///
    /// Cada nó aparece apenas uma vez.
    ///
    /// Retorna `None` quando o nó não existe.
    pub fn predecessors(&self, id: &NodeId) -> Option<Vec<&Node<T, A>>> {
        let edge_ids = self.incoming.get(id)?;

        let mut seen = HashSet::new();
        let mut predecessors = Vec::new();

        for edge_id in edge_ids {
            let Some(edge) = self.edges.get(edge_id) else {
                continue;
            };

            if seen.insert(edge.from().clone()) {
                if let Some(node) = self.nodes.get(edge.from()) {
                    predecessors.push(node);
                }
            }
        }

        Some(predecessors)
    }

    /// Retorna o grau de saída de um nó.
    ///
    /// A contagem considera arestas, não vizinhos distintos.
    pub fn out_degree(&self, id: &NodeId) -> Option<usize> {
        self.outgoing.get(id).map(HashSet::len)
    }

    /// Retorna o grau de entrada de um nó.
    ///
    /// A contagem considera arestas, não vizinhos distintos.
    pub fn in_degree(&self, id: &NodeId) -> Option<usize> {
        self.incoming.get(id).map(HashSet::len)
    }

    // ---------------------------------------------------------
    // Atributos do grafo
    // ---------------------------------------------------------

    /// Retorna os atributos do grafo.
    pub fn attributes(&self) -> &Attributes<A> {
        &self.attributes
    }

    /// Recupera um atributo do grafo.
    pub fn get_attribute(&self, key: &str) -> Option<&A> {
        self.attributes.get(key)
    }

    /// Insere ou substitui um atributo do grafo.
    ///
    /// Retorna o valor anterior, caso exista.
    pub fn insert_attribute(&mut self, key: impl Into<String>, value: A) -> Option<A> {
        self.attributes.insert(key.into(), value)
    }

    /// Remove um atributo do grafo.
    pub fn remove_attribute(&mut self, key: &str) -> Option<A> {
        self.attributes.remove(key)
    }

    // ---------------------------------------------------------
    // Esquema
    // ---------------------------------------------------------

    /// Retorna o esquema associado ao grafo.
    pub fn schema(&self) -> &GraphSchema {
        &self.schema
    }

    // ---------------------------------------------------------
    // Informações estruturais
    // ---------------------------------------------------------

    /// Retorna a quantidade de nós.
    pub fn node_count(&self) -> usize {
        self.nodes.len()
    }

    /// Retorna a quantidade de arestas.
    pub fn edge_count(&self) -> usize {
        self.edges.len()
    }

    /// Retorna se o grafo não contém nós nem arestas.
    pub fn is_empty(&self) -> bool {
        self.nodes.is_empty() && self.edges.is_empty()
    }

    // ---------------------------------------------------------
    // Validação
    // ---------------------------------------------------------

    /// Verifica a integridade estrutural e semântica do grafo.
    ///
    /// Verifica:
    ///
    /// - a validade das categorias dos nós;
    /// - a existência das extremidades das arestas;
    /// - a validade das relações segundo o esquema;
    /// - a consistência dos índices de adjacência.
    pub fn validate(&self) -> Result<(), GraphError> {
        // Verifica se os índices possuem uma entrada para
        // cada nó e somente para nós existentes.
        if self.outgoing.len() != self.nodes.len() || self.incoming.len() != self.nodes.len() {
            return Err(GraphError::AdjacencyIndexInconsistent);
        }

        // Valida os nós.
        for (id, node) in &self.nodes {
            if node.id() != id {
                return Err(GraphError::AdjacencyIndexInconsistent);
            }

            if !self.schema.allows_node_kind(node.kind()) {
                return Err(GraphError::NodeKindNotAllowed(node.kind()));
            }

            if !self.outgoing.contains_key(id) || !self.incoming.contains_key(id) {
                return Err(GraphError::AdjacencyIndexInconsistent);
            }
        }

        // Valida as arestas.
        for (id, edge) in &self.edges {
            if edge.id() != *id {
                return Err(GraphError::AdjacencyIndexInconsistent);
            }

            let from_kind = self
                .nodes
                .get(edge.from())
                .ok_or_else(|| GraphError::UnknownSource(edge.from().clone()))?
                .kind();

            let to_kind = self
                .nodes
                .get(edge.to())
                .ok_or_else(|| GraphError::UnknownTarget(edge.to().clone()))?
                .kind();

            if !self
                .schema
                .allows_relation(from_kind, edge.relation(), to_kind)
            {
                return Err(GraphError::InvalidRelation {
                    from: from_kind,
                    relation: edge.relation(),
                    to: to_kind,
                });
            }

            // Cada aresta deve aparecer nos dois índices.
            if !self
                .outgoing
                .get(edge.from())
                .is_some_and(|ids| ids.contains(id))
            {
                return Err(GraphError::AdjacencyIndexInconsistent);
            }

            if !self
                .incoming
                .get(edge.to())
                .is_some_and(|ids| ids.contains(id))
            {
                return Err(GraphError::AdjacencyIndexInconsistent);
            }
        }

        // Verifica se os índices não contêm referências
        // a arestas inexistentes ou associadas aos nós errados.
        for (node_id, edge_ids) in &self.outgoing {
            if !self.nodes.contains_key(node_id) {
                return Err(GraphError::AdjacencyIndexInconsistent);
            }

            for edge_id in edge_ids {
                let Some(edge) = self.edges.get(edge_id) else {
                    return Err(GraphError::AdjacencyIndexInconsistent);
                };

                if edge.from() != node_id {
                    return Err(GraphError::AdjacencyIndexInconsistent);
                }
            }
        }

        for (node_id, edge_ids) in &self.incoming {
            if !self.nodes.contains_key(node_id) {
                return Err(GraphError::AdjacencyIndexInconsistent);
            }

            for edge_id in edge_ids {
                let Some(edge) = self.edges.get(edge_id) else {
                    return Err(GraphError::AdjacencyIndexInconsistent);
                };

                if edge.to() != node_id {
                    return Err(GraphError::AdjacencyIndexInconsistent);
                }
            }
        }

        Ok(())
    }
}
