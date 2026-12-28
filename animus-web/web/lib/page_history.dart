import 'package:arcane_ui/arcane_ui.dart' show RouteHistory;
import 'package:web/web.dart' as web;

/// The address behind the `#`, hosted and from disk: servers print pairing
/// links in that form.
class PageHistory implements RouteHistory {
  const PageHistory();

  @override
  Uri get location {
    final String hash = web.window.location.hash;
    return Uri.tryParse(hash.length > 1 ? hash.substring(1) : '/') ?? Uri(path: '/');
  }

  @override
  Stream<Uri> get changes => web.window.onPopState.map((web.PopStateEvent _) => location);

  @override
  void write(Uri location, {required bool replace}) {
    if (replace) {
      web.window.history.replaceState(null, '', '#$location');
    } else {
      web.window.history.pushState(null, '', '#$location');
    }
  }

  @override
  void back() => web.window.history.back();
}
