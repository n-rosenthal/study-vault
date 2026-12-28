use knowledge_graph::EdgeProvenance;

#[test]
fn creates_provenance_with_location() {
    let provenance = EdgeProvenance::new("estudo/conceitos/algebra.org", Some(12), Some(8));

    assert_eq!(provenance.source(), "estudo/conceitos/algebra.org");

    assert_eq!(provenance.line(), Some(12));
    assert_eq!(provenance.column(), Some(8));
    assert_eq!(provenance.location(), Some((12, 8)));
}

#[test]
fn creates_provenance_without_location() {
    let provenance = EdgeProvenance::new("external-database:record-42", None, None);

    assert_eq!(provenance.line(), None);
    assert_eq!(provenance.column(), None);
    assert_eq!(provenance.location(), None);
}

#[test]
fn provenance_equality_includes_location() {
    let first = EdgeProvenance::new("document.org", Some(10), Some(5));

    let second = EdgeProvenance::new("document.org", Some(10), Some(5));

    let third = EdgeProvenance::new("document.org", Some(11), Some(5));

    assert_eq!(first, second);
    assert_ne!(first, third);
}
