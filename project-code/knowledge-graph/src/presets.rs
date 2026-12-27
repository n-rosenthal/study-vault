//! src/presets.rs
//! Esquemas predefinidos para domínios de conhecimento.

use crate::schema::{GraphSchema, NodeKind, RelationKind};

/// Esquema para representação do conhecimento no study-vault.
pub fn study_vault_schema() -> GraphSchema {
    use NodeKind::*;
    use RelationKind::*;

    let mut schema = GraphSchema::new();

    let kinds = [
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
    ];

    for kind in kinds {
        schema.allow_node_kind(kind);
    }

    // ---------------------------------------------------------
    // Navegação: qualquer categoria pode apontar para outra.
    // ---------------------------------------------------------

    for from in kinds {
        for to in kinds {
            schema.allow_relation(from, LinksTo, to);
        }
    }

    // ---------------------------------------------------------
    // Autoria.
    // ---------------------------------------------------------

    let authored_resources = [
        Document,
        StudyNote,
        Reference,
        Concept,
        Definition,
        Formalization,
        Realization,
        Implementation,
    ];

    let authors = [Author, Person, Organization];

    for resource in authored_resources {
        for author in authors {
            schema.allow_relation(resource, AuthoredBy, author);
        }
    }

    // ---------------------------------------------------------
    // Citações e referências.
    // ---------------------------------------------------------

    for resource in [
        Document,
        StudyNote,
        Concept,
        Definition,
        Formalization,
        Realization,
        Implementation,
    ] {
        schema.allow_relation(resource, Cites, Reference);
    }

    // ---------------------------------------------------------
    // Conceitos e definições.
    // ---------------------------------------------------------

    schema.allow_relation(Definition, Defines, Concept);

    for resource in [
        Document,
        StudyNote,
        Definition,
        Formalization,
        Realization,
        Implementation,
    ] {
        schema.allow_relation(resource, Discusses, Concept);
    }

    schema.allow_relation(Concept, RelatedTo, Concept);

    // ---------------------------------------------------------
    // Formalizações.
    // ---------------------------------------------------------

    schema.allow_relation(Formalization, Formalizes, Concept);

    schema.allow_relation(Formalization, Extends, Formalization);

    schema.allow_relation(Formalization, DerivedFrom, Definition);

    // ---------------------------------------------------------
    // Realizações.
    // ---------------------------------------------------------

    schema.allow_relation(Realization, Realizes, Concept);

    schema.allow_relation(Realization, Realizes, Formalization);

    schema.allow_relation(Realization, DerivedFrom, Formalization);

    schema.allow_relation(Realization, DependsOn, Realization);

    schema.allow_relation(Realization, DependsOn, Formalization);

    // ---------------------------------------------------------
    // Implementações.
    // ---------------------------------------------------------

    for target in [Concept, Formalization] {
        schema.allow_relation(Implementation, Implements, target);

        schema.allow_relation(Implementation, DependsOn, target);
    }

    schema.allow_relation(Implementation, DependsOn, Implementation);

    // ---------------------------------------------------------
    // Proveniência.
    // ---------------------------------------------------------

    for resource in [Definition, Formalization, Realization] {
        schema.allow_relation(resource, DerivedFrom, Reference);
    }

    schema.allow_relation(StudyNote, DerivedFrom, Document);

    schema.allow_relation(StudyNote, DerivedFrom, StudyNote);

    // ---------------------------------------------------------
    // Relações institucionais.
    // ---------------------------------------------------------

    schema.allow_relation(Person, MemberOf, Organization);

    schema
}

/// Nome anterior do esquema, mantido por compatibilidade.
pub fn org_knowledge_schema() -> GraphSchema {
    study_vault_schema()
}
