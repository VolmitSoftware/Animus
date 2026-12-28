import 'package:web/web.dart' as web;

/// An element with [styles] of its own.
web.HTMLElement styled(String tag, Map<String, String> styles) {
  final web.HTMLElement element = web.document.createElement(tag) as web.HTMLElement;
  for (final MapEntry<String, String> each in styles.entries) {
    element.style.setProperty(each.key, each.value);
  }
  return element;
}
