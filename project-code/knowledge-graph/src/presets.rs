//! src/presets.rs
//! Esquemas predefinidos para domínios de conhecimento.

use crate::schema::{GraphSchema, NodeKind, RelationKind};

/// Cria um esquema para o vault acadêmico e técnico.
pub fn study_vault_schema() -> GraphSchema {
    use NodeKind::*;
    use RelationKind::*;

    let mut schema = GraphSchema::new();

    // Categorias permitidas.
    for kind in [
        Person,
        Organization,
        Author,
        Document,
        StudyNote,
        Reference,
        Concept,
        Definition,
        Formalization,
        Realization,
        Implementation,
    ] {
        schema.allow_node_kind(kind);
    }

    // ---------------------------------------------------------
    // Autoria
    // ---------------------------------------------------------

    let authored_resources = [
        Document,
        StudyNote,
        Concept,
        Definition,
        Formalization,
        Realization,
        Reference,
        Implementation,
    ];

    let authors = [Author, Person, Organization];

    for resource in authored_resources {
        for author in authors {
            schema.allow_relation(resource, AuthoredBy, author);
        }
    }

    // ---------------------------------------------------------
    // Referências bibliográficas
    // ---------------------------------------------------------

    let citable_resources = [
        Document,
        StudyNote,
        Concept,
        Definition,
        Formalization,
        Realization,
        Implementation,
    ];

    for resource in citable_resources {
        schema.allow_relation(resource, Cites, Reference);
    }

    // ---------------------------------------------------------
    // Conceitos e definições
    // ---------------------------------------------------------

    schema.allow_relation(Definition, Defines, Concept);

    for resource in [
        Document,
        StudyNote,
        Formalization,
        Realization,
        Implementation,
    ] {
        schema.allow_relation(resource, Discusses, Concept);
    }

    // ---------------------------------------------------------
    // Formalizações
    // ---------------------------------------------------------

    schema.allow_relation(Formalization, Formalizes, Concept);

    schema.allow_relation(Formalization, Extends, Formalization);

    // ---------------------------------------------------------
    // Realizações
    // ---------------------------------------------------------

    schema.allow_relation(Realization, Realizes, Formalization);

    schema.allow_relation(Realization, Realizes, Concept);

    // Compatibilidade com implementações tradicionais.
    schema.allow_relation(Implementation, Implements, Formalization);

    // ---------------------------------------------------------
    // Dependências
    // ---------------------------------------------------------

    for target in [Realization, Formalization] {
        schema.allow_relation(Realization, DependsOn, target);
    }

    for target in [Implementation, Formalization] {
        schema.allow_relation(Implementation, DependsOn, target);
    }

    // ---------------------------------------------------------
    // Relações conceituais
    // ---------------------------------------------------------

    schema.allow_relation(Concept, RelatedTo, Concept);

    // ---------------------------------------------------------
    // Proveniência
    // ---------------------------------------------------------

    schema.allow_relation(Definition, DerivedFrom, Reference);

    schema.allow_relation(Formalization, DerivedFrom, Definition);

    schema.allow_relation(Formalization, DerivedFrom, Reference);

    schema.allow_relation(Realization, DerivedFrom, Formalization);

    schema.allow_relation(Realization, DerivedFrom, Reference);

    // Relações institucionais.
    schema.allow_relation(Person, MemberOf, Organization);

    schema
}

/// Alias para compatibilidade com o nome anterior.
pub fn org_knowledge_schema() -> GraphSchema {
    study_vault_schema()
}
