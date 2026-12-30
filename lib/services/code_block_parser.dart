/// Parses chat message text into plain text and fenced code blocks
/// (` ```lang\n...\n``` `).
class CodeBlockSegment {
  const CodeBlockSegment.text(this.text)
      : isCode = false,
        language = null;
  const CodeBlockSegment.code(this.text, this.language) : isCode = true;

  final bool isCode;
  final String text;
  final String? language;
}

final RegExp _fence = RegExp(r'```([^\n`]*)\r?\n([\s\S]*?)```');

List<CodeBlockSegment> parseCodeSegments(String body) {
  final blocks = <CodeBlockSegment>[];
  var cursor = 0;
  for (final match in _fence.allMatches(body)) {
    if (match.start > cursor) {
      final text = body.substring(cursor, match.start);
      if (text.trim().isNotEmpty) blocks.add(CodeBlockSegment.text(text));
    }
    var code = match.group(2) ?? '';
    if (code.endsWith('\n')) code = code.substring(0, code.length - 1);
    if (code.endsWith('\r')) code = code.substring(0, code.length - 1);
    final lang = (match.group(1) ?? '').trim();
    blocks.add(CodeBlockSegment.code(code, lang.isEmpty ? null : lang));
    cursor = match.end;
  }
  if (cursor < body.length) {
    final tail = body.substring(cursor);
    if (tail.trim().isNotEmpty) blocks.add(CodeBlockSegment.text(tail));
  }
  if (blocks.isEmpty) blocks.add(CodeBlockSegment.text(body));
  return blocks;
}
