class QuickNoteFormatter {
  const QuickNoteFormatter._();

  static String formatLine({
    required String emoji,
    required String note,
    required DateTime now,
  }) {
    final String stamp =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return '$emoji $note · $stamp';
  }

  static String append({
    required String existingNotes,
    required String emoji,
    required String note,
    required DateTime now,
  }) {
    final String line = formatLine(emoji: emoji, note: note, now: now);
    final String existing = existingNotes.trim();
    return existing.isEmpty ? line : '$existing\n$line';
  }
}
