use std::path::PathBuf;

use knowledge_graph::org::parse_org_document;

#[test]
fn links_have_precise_line_and_column() {
    let source = "\
#+TITLE: Documento

Texto [[id:concept-a]].
    Texto [[id:concept-b][Conceito B]].
";

    let document = parse_org_document(PathBuf::from("test.org"), source);

    let links = document.id_links();

    assert_eq!(links.len(), 2);

    assert_eq!(links[0].target_id(), "concept-a");
    assert_eq!(links[0].line(), Some(3));
    assert_eq!(links[0].column(), Some(7));

    assert_eq!(links[1].target_id(), "concept-b");
    assert_eq!(links[1].line(), Some(4));
    assert_eq!(links[1].column(), Some(11));

    assert_eq!(links[0].location(), Some((3, 7)));
    assert_eq!(links[1].location(), Some((4, 11)));
}

#[test]
fn links_after_unicode_text_have_correct_columns() {
    let source = "Conceito: áéí [[id:concept-a]]";

    let document = parse_org_document(PathBuf::from("unicode.org"), source);

    let links = document.id_links();

    assert_eq!(links.len(), 1);
    assert_eq!(links[0].line(), Some(1));
    assert_eq!(links[0].column(), Some(15));
}

#[test]
fn links_inside_sections_keep_their_locations() {
    let source = "\
#+TITLE: Documento

* Seção
Texto [[id:concept-a]].

** Subseção
Texto [[id:concept-b]].
";

    let document = parse_org_document(PathBuf::from("sections.org"), source);

    let sections = document.sections();

    assert_eq!(sections.len(), 2);

    assert_eq!(sections[0].links().len(), 1);
    assert_eq!(sections[0].links()[0].target_id(), "concept-a");
    assert_eq!(sections[0].links()[0].line(), Some(4));

    assert_eq!(sections[1].links().len(), 1);
    assert_eq!(sections[1].links()[0].target_id(), "concept-b");
    assert_eq!(sections[1].links()[0].line(), Some(7));
}
