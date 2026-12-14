/// A place DTO that may be safely displayed in any UI, regardless of the
/// current vault/device lock state.  Contains only an id and a displayable
/// label — no coordinates, notes, addresses, or any sensitive metadata.
class MaskedPlace {
  const MaskedPlace({
    required this.id,
    required this.displayLabel,
  });

  final String id;
  final String displayLabel; // e.g. place name without sensitive metadata
}