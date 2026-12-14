/// Recherche locale dans les messages d'une conversation.
library;

const String _accented = 'àáâãäåçèéêëìíîïñòóôõöùúûüýÿĉĝĥĵŝŭ';
const String _plain = 'aaaaaaceeeeiiiinooooouuuuyycghjsu';

const List<String> _technicalPrefixes = [
  '__militant_wallpaper__:',
  '__militant_group_call__:',
];

/// Minuscules sans accents, caractère pour caractère : les positions trouvées
/// restent valables dans le texte d'origine.
String foldForSearch(String text) {
  final buffer = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    final lower = char.toLowerCase();
    final single = lower.length == 1 ? lower : char;
    final index = _accented.indexOf(single);
    buffer.write(index < 0 ? single : _plain[index]);
  }
  return buffer.toString();
}

String messageText(dynamic message) =>
    message is Map ? (message['content'] ?? '').toString() : '';

/// Faux pour les messages internes (fond d'écran, appels de groupe).
bool isVisibleMessage(dynamic message) =>
    !_technicalPrefixes.any(messageText(message).trim().startsWith);

bool isSearchableMessage(dynamic message) =>
    messageText(message).trim().isNotEmpty && isVisibleMessage(message);

/// Du plus récent au plus ancien : les pages de groupe arrivent à l'envers.
int compareNewestFirst(dynamic a, dynamic b) {
  final byDate = '${b['created_at']}'.compareTo('${a['created_at']}');
  if (byDate != 0) return byDate;
  return (int.tryParse('${b['id']}') ?? 0).compareTo(
    int.tryParse('${a['id']}') ?? 0,
  );
}

bool _isLowSurrogate(String text, int index) =>
    index > 0 &&
    index < text.length &&
    text.codeUnitAt(index) >= 0xDC00 &&
    text.codeUnitAt(index) <= 0xDFFF;

List<dynamic> searchMessages(List<dynamic> messages, String query) {
  final needle = foldForSearch(query.trim());
  if (needle.isEmpty) return const [];
  return messages
      .where(
        (message) =>
            isSearchableMessage(message) &&
            foldForSearch(messageText(message)).contains(needle),
      )
      .toList();
}

/// Extrait centré sur la première occurrence, avec ses bornes dans l'extrait.
({String text, int start, int end}) searchExcerpt(
  String content,
  String query, {
  int before = 30,
  int after = 90,
}) {
  final flat = content.replaceAll(RegExp(r'\s'), ' ');
  final needle = foldForSearch(query.trim());
  final found = needle.isEmpty ? -1 : foldForSearch(flat).indexOf(needle);
  if (found < 0) return (text: flat, start: 0, end: 0);

  var from = found > before ? found - before : 0;
  final matchEnd = found + needle.length;
  var to = matchEnd + after < flat.length ? matchEnd + after : flat.length;
  // Ne jamais couper un émoji en deux.
  if (_isLowSurrogate(flat, from)) from--;
  if (_isLowSurrogate(flat, to)) to++;
  final head = from > 0 ? '…' : '';
  final tail = to < flat.length ? '…' : '';
  final start = head.length + found - from;
  return (
    text: '$head${flat.substring(from, to)}$tail',
    start: start,
    end: start + needle.length,
  );
}
