//! src/traversal.rs
//! Algoritmos de travessia e exploração de grafos.

use std::collections::{HashMap, HashSet, VecDeque};

use crate::graph::Graph;
use crate::id::NodeId;
use crate::node::Node;

impl<T, A> Graph<T, A> {
    /// Busca em largura (Breadth-First Search).
    ///
    /// Retorna os nós alcançáveis a partir de `start`,
    /// na ordem em que são visitados.
    ///
    /// Cada nó aparece no máximo uma vez.
    ///
    /// Retorna `None` caso o nó inicial não exista.
    ///
    /// A ordem entre nós adjacentes não é determinística,
    /// pois os índices de adjacência utilizam HashSet.
    pub fn bfs(&self, start: &NodeId) -> Option<Vec<&Node<T, A>>> {
        self.get_node(start)?;

        let mut visited = HashSet::new();
        let mut queue = VecDeque::new();
        let mut result = Vec::new();

        visited.insert(start.clone());
        queue.push_back(start.clone());

        while let Some(current_id) = queue.pop_front() {
            let current = self.get_node(&current_id)?;
            result.push(current);

            let successors = self.successors(&current_id)?;

            for successor in successors {
                let successor_id = successor.id().clone();

                if visited.insert(successor_id.clone()) {
                    queue.push_back(successor_id);
                }
            }
        }

        Some(result)
    }

    /// Busca em profundidade (Depth-First Search).
    ///
    /// Retorna os nós alcançáveis a partir de `start`,
    /// na ordem em que são visitados.
    ///
    /// Cada nó aparece no máximo uma vez.
    ///
    /// Retorna `None` caso o nó inicial não exista.
    ///
    /// A ordem entre nós adjacentes não é determinística.
    pub fn dfs(&self, start: &NodeId) -> Option<Vec<&Node<T, A>>> {
        self.get_node(start)?;

        let mut visited = HashSet::new();
        let mut stack = Vec::new();
        let mut result = Vec::new();

        stack.push(start.clone());

        while let Some(current_id) = stack.pop() {
            if !visited.insert(current_id.clone()) {
                continue;
            }

            let current = self.get_node(&current_id)?;
            result.push(current);

            let successors = self.successors(&current_id)?;

            // Invertendo a sequência, preservamos a ordem
            // de iteração na exploração com a pilha.
            for successor in successors.into_iter().rev() {
                let successor_id = successor.id().clone();

                if !visited.contains(&successor_id) {
                    stack.push(successor_id);
                }
            }
        }

        Some(result)
    }

    /// Encontra um caminho mínimo entre dois nós.
    ///
    /// Utiliza BFS, retornando uma sequência de nós
    /// que começa em `start` e termina em `goal`.
    ///
    /// O caminho possui o menor número possível de arestas.
    ///
    /// Retorna `None` quando:
    ///
    /// - o nó inicial não existe;
    /// - o nó de destino não existe;
    /// - não existe um caminho direcionado entre eles.
    ///
    /// O resultado não é necessariamente único.
    pub fn shortest_path(&self, start: &NodeId, goal: &NodeId) -> Option<Vec<&Node<T, A>>> {
        self.get_node(start)?;
        self.get_node(goal)?;

        if start == goal {
            return Some(vec![self.get_node(start)?]);
        }

        let mut visited = HashSet::new();
        let mut queue = VecDeque::new();

        // Armazena o predecessor de cada nó descoberto.
        let mut predecessors: HashMap<NodeId, NodeId> = HashMap::new();

        visited.insert(start.clone());
        queue.push_back(start.clone());

        let mut found = false;

        while let Some(current_id) = queue.pop_front() {
            let successors = self.successors(&current_id)?;

            for successor in successors {
                let successor_id = successor.id().clone();

                if !visited.insert(successor_id.clone()) {
                    continue;
                }

                predecessors.insert(successor_id.clone(), current_id.clone());

                if successor_id == *goal {
                    found = true;
                    break;
                }

                queue.push_back(successor_id);
            }

            if found {
                break;
            }
        }

        if !found {
            return None;
        }

        // Reconstrói o caminho a partir do destino.
        let mut path = vec![goal.clone()];
        let mut current_id = goal.clone();

        while current_id != *start {
            current_id = predecessors.get(&current_id)?.clone();
            path.push(current_id.clone());
        }

        path.reverse();

        // Converte os identificadores em referências aos nós.
        path.iter().map(|id| self.get_node(id)).collect()
    }
}
