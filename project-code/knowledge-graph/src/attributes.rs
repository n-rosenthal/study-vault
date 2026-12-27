//! src/attributes.rs
//! Representação de atributos associados aos elementos de um grafo.

use std::collections::BTreeMap;

/// Conjunto de atributos identificados por nomes.
///
/// Cada atributo associa uma chave `String` a um valor de tipo `V`.
///
/// Utilizamos `BTreeMap` para garantir uma ordem determinística
/// durante a iteração sobre os atributos.
pub type Attributes<V> = BTreeMap<String, V>;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn creates_empty_attributes() {
        let attributes: Attributes<String> = Attributes::new();

        assert!(attributes.is_empty());
    }

    #[test]
    fn inserts_and_retrieves_attributes() {
        let mut attributes = Attributes::new();

        attributes.insert("name".into(), "Alan Turing".to_string());
        attributes.insert("field".into(), "Computer Science".to_string());

        assert_eq!(attributes.get("name"), Some(&"Alan Turing".to_string()));
    }

    #[test]
    fn replaces_existing_attributes() {
        let mut attributes = Attributes::new();

        attributes.insert("name".into(), "Alan".to_string());

        let previous = attributes.insert("name".into(), "Alan Turing".to_string());

        assert_eq!(previous, Some("Alan".to_string()));
        assert_eq!(attributes.get("name"), Some(&"Alan Turing".to_string()));
    }

    #[test]
    fn iterates_in_key_order() {
        let mut attributes = Attributes::new();

        attributes.insert("z".into(), 3);
        attributes.insert("a".into(), 1);
        attributes.insert("m".into(), 2);

        let keys: Vec<&String> = attributes.keys().collect();

        assert_eq!(
            keys,
            vec![&"a".to_string(), &"m".to_string(), &"z".to_string(),]
        );
    }
}
