import 'package:markdown/markdown.dart' as md;

/// Displays model output as plain text while preserving paragraphs and lists.
String aiResponseText(String response) {
  final document = md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    encodeHtml: false,
  );
  return document
      .parse(response)
      .map(_plainText)
      .map((block) => block.trim())
      .where((block) => block.isNotEmpty)
      .join('\n\n');
}

String _plainText(md.Node node) {
  if (node is! md.Element) return node.textContent;
  final children = node.children ?? const <md.Node>[];
  final parts = children.map(_plainText);
  switch (node.tag) {
    case 'ul':
    case 'ol':
      final first = int.tryParse(node.attributes['start'] ?? '') ?? 1;
      return parts.indexed
          .map((entry) {
            final (index, item) = entry;
            final marker = node.tag == 'ol' ? '${first + index}.' : '•';
            return '$marker ${item.trim()}';
          })
          .join('\n');
    case 'li':
      final item = StringBuffer();
      for (final child in children) {
        final nested =
            child is md.Element && (child.tag == 'ol' || child.tag == 'ul');
        if (nested) {
          item.write('\n  ');
          item.write(_plainText(child).replaceAll('\n', '\n  '));
        } else {
          item.write(_plainText(child));
          if (child is md.Element && child.tag == 'p') item.write('\n');
        }
      }
      return item.toString().trim();
    case 'br':
      return '\n';
    case 'img':
      return node.attributes['alt'] ?? '';
    case 'hr':
      return '';
    case 'tr':
      return parts.join(' · ');
    case 'table':
    case 'thead':
    case 'tbody':
      return parts.join('\n');
    case 'blockquote':
      return parts.join('\n\n');
    default:
      return parts.join();
  }
}
