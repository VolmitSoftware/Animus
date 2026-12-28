/// Hash routes. Hashes keep pairing secrets out of server logs and work with
/// the single /index.html rewrite.
///
/// ```text
/// #/                                         home
/// #/workspace/<id>                           a workspace
/// #/workspace/<id>/npcs                      the NPC browser
/// #/workspace/<id>/recordings                the recordings list
/// #/workspace/<id>/town[?at=<npcId>]         all its NPCs together, before one of them
/// #/workspace/<id>/new[/<kind>][?folder=&name=]  create a document, prefilled
/// #/workspace/<id>/list/<kind>               every document of one kind; `?show=conversations` for behaviors
/// #/workspace/<id>/sync[?compare=<kind>:<docId>]  push to or pull from a server, or one file side by side with it
/// #/workspace/<id>/<kind>/<docId>?view=code&tab=movement  one document (docId URI-encoded), opened on a tab
/// #/citizens                                 convert a Citizens save locally
/// #/pair/<code>                              a pairing link; `?server=<id>` pairs that server again
/// ```
///
/// A paired server's workspace is `#/workspace/server-<serverId>`. Any other
/// address is a [NotFoundRoute].
library;

import '../model/document_kind.dart';

/// A document's view. [conversation] is the behavior Conversation tab.
enum ViewMode { visual, preview, code, split, conversation }

sealed class EditorRoute {
  const EditorRoute();

  /// Tabs of an NPC that became part of another one, by their old addresses.
  static const Map<String?, String> _movedTabs = <String?, String>{'attributes': 'modules', 'integrations': 'look'};

  static EditorRoute parse(String hash) {
    String text = hash.startsWith('#') ? hash.substring(1) : hash;
    if (text.isEmpty || text == '/') return const HomeRoute();
    final String address = '#$text';
    if (!text.startsWith('/')) return NotFoundRoute(address);
    String query = '';
    final int question = text.indexOf('?');
    if (question >= 0) {
      query = text.substring(question + 1);
      text = text.substring(0, question);
    }
    final List<String> parts = text.substring(1).split('/').where((String part) => part.isNotEmpty).toList();
    if (parts.isEmpty) return const HomeRoute();
    String decode(String part) {
      try {
        return Uri.decodeComponent(part);
      } on Object {
        // A cut code and bytes that are no text throw different kinds.
        return part;
      }
    }

    String? named(String name) {
      for (final String pair in query.split('&')) {
        if (pair.startsWith('$name=') && pair.length > name.length + 1) return decode(pair.substring(name.length + 1));
      }
      return null;
    }

    final NotFoundRoute missing = NotFoundRoute(address, parts.first == 'workspace' && parts.length > 1 ? decode(parts[1]) : null);
    switch (parts.first) {
      case 'workspace':
        if (parts.length == 2) return WorkspaceRoute(decode(parts[1]));
        if (parts.length == 3 && parts[2] == 'npcs') return NpcListRoute(decode(parts[1]));
        if (parts.length == 3 && parts[2] == 'recordings') return RecordingListRoute(decode(parts[1]));
        if (parts.length == 3 && parts[2] == 'town') return TownRoute(decode(parts[1]), at: named('at'));
        if (parts.length == 3 && parts[2] == 'new') return NewDocumentRoute(decode(parts[1]));
        if (parts.length == 3 && parts[2] == 'sync') return SyncRoute(decode(parts[1]), compare: named('compare'));
        if (parts.length == 3 && parts[2] == 'import') return CitizensRoute(workspaceId: decode(parts[1]));
        if (parts.length == 4 && parts[2] == 'new' && parts[3] == NewDocumentRoute.conversationPath) return NewDocumentRoute.conversation(decode(parts[1]));
        if (parts.length == 4 && parts[2] == 'new') {
          String? folder;
          String? name;
          for (final String pair in query.split('&')) {
            if (pair.startsWith('folder=')) folder = decode(pair.substring(7));
            if (pair.startsWith('name=')) name = decode(pair.substring(5));
          }
          final DocumentKind? kind = DocumentKind.parse(parts[3]);
          return kind == null ? NewDocumentRoute(decode(parts[1])) : NewDocumentRoute.prefilled(decode(parts[1]), kind, folder: folder, name: name);
        }
        if (parts.length == 4 && parts[2] == 'list') {
          final DocumentKind? kind = DocumentKind.parse(parts[3]);
          if (kind == null) return missing;
          return KindListRoute(decode(parts[1]), kind, conversations: kind == DocumentKind.behavior && query.split('&').contains('show=conversations'));
        }
        if (parts.length == 4) {
          final DocumentKind? kind = DocumentKind.parse(parts[2]);
          if (kind == null) return missing;
          ViewMode view = ViewMode.visual;
          String? tab;
          for (final String pair in query.split('&')) {
            if (pair.startsWith('view=')) {
              view = ViewMode.values.asNameMap()[pair.substring(5)] ?? ViewMode.visual;
            } else if (pair.startsWith('tab=') && pair.length > 4) {
              tab = decode(pair.substring(4));
            }
          }
          if (kind == DocumentKind.npc || kind == DocumentKind.group) tab = _movedTabs[tab] ?? tab;
          return DocumentRoute(decode(parts[1]), kind, decode(parts[3]), view, tab);
        }
        return missing;
      case 'citizens':
        return parts.length == 1 ? const CitizensRoute() : missing;
      case 'pair':
        if (parts.length > 2) return missing;
        return PairRoute(parts.length == 2 ? parts[1] : '', named('server'));
      default:
        return missing;
    }
  }

  String format();

  /// The workspace the page belongs to; null outside a workspace.
  String? get workspaceIdOrNull => switch (this) {
        WorkspaceRoute(:final String workspaceId) => workspaceId,
        DocumentRoute(:final String workspaceId) => workspaceId,
        NpcListRoute(:final String workspaceId) => workspaceId,
        RecordingListRoute(:final String workspaceId) => workspaceId,
        TownRoute(:final String workspaceId) => workspaceId,
        NewDocumentRoute(:final String workspaceId) => workspaceId,
        KindListRoute(:final String workspaceId) => workspaceId,
        SyncRoute(:final String workspaceId) => workspaceId,
        CitizensRoute(:final String? workspaceId) => workspaceId,
        NotFoundRoute(:final String? workspaceId) => workspaceId,
        HomeRoute() || PairRoute() => null,
      };
}

class HomeRoute extends EditorRoute {
  const HomeRoute();

  @override
  String format() => '#/';

  @override
  bool operator ==(Object other) => other is HomeRoute;

  @override
  int get hashCode => 0;
}

/// The import wizard (Citizens, Shopkeepers, Denizen saves). Opened from a
/// workspace's nav it stays in that workspace's frame.
class CitizensRoute extends EditorRoute {
  const CitizensRoute({this.workspaceId});

  final String? workspaceId;

  @override
  String format() => workspaceId == null ? '#/citizens' : '#/workspace/${Uri.encodeComponent(workspaceId!)}/import';

  @override
  bool operator ==(Object other) => other is CitizensRoute && other.workspaceId == workspaceId;

  @override
  int get hashCode => Object.hash(1, workspaceId);
}

class WorkspaceRoute extends EditorRoute {
  const WorkspaceRoute(this.workspaceId);

  final String workspaceId;

  @override
  String format() => '#/workspace/${Uri.encodeComponent(workspaceId)}';

  @override
  bool operator ==(Object other) => other is WorkspaceRoute && other.workspaceId == workspaceId;

  @override
  int get hashCode => workspaceId.hashCode;
}

/// The NPC browser of a workspace.
class NpcListRoute extends EditorRoute {
  const NpcListRoute(this.workspaceId);

  final String workspaceId;

  @override
  String format() => '#/workspace/${Uri.encodeComponent(workspaceId)}/npcs';

  @override
  bool operator ==(Object other) => other is NpcListRoute && other.workspaceId == workspaceId;

  @override
  int get hashCode => Object.hash('npcs', workspaceId);
}

/// The recordings list of a workspace.
class RecordingListRoute extends EditorRoute {
  const RecordingListRoute(this.workspaceId);

  final String workspaceId;

  @override
  String format() => '#/workspace/${Uri.encodeComponent(workspaceId)}/recordings';

  @override
  bool operator ==(Object other) => other is RecordingListRoute && other.workspaceId == workspaceId;

  @override
  int get hashCode => Object.hash('recordings', workspaceId);
}

/// All NPCs of a workspace together, with the player before [at] when it is
/// given.
class TownRoute extends EditorRoute {
  const TownRoute(this.workspaceId, {this.at});

  final String workspaceId;
  final String? at;

  @override
  String format() => '#/workspace/${Uri.encodeComponent(workspaceId)}/town${at == null ? '' : '?at=${Uri.encodeComponent(at!)}'}';

  @override
  bool operator ==(Object other) => other is TownRoute && other.workspaceId == workspaceId && other.at == at;

  @override
  int get hashCode => Object.hash('town', workspaceId, at);
}

/// The New page of a workspace, optionally on one kind's guided step.
class NewDocumentRoute extends EditorRoute {
  const NewDocumentRoute(this.workspaceId, [this.kind])
      : folder = null,
        name = null,
        conversation = false;

  const NewDocumentRoute.inFolder(this.workspaceId, DocumentKind this.kind, String this.folder)
      : name = null,
        conversation = false;

  /// A guided step with its folder and name typed in, as a dropdown's
  /// "+ New" row opens it.
  const NewDocumentRoute.prefilled(this.workspaceId, DocumentKind this.kind, {this.folder, this.name}) : conversation = false;

  /// A new behavior with the Conversation template picked.
  const NewDocumentRoute.conversation(this.workspaceId)
      : kind = DocumentKind.behavior,
        folder = null,
        name = null,
        conversation = true;

  static const String conversationPath = 'conversation';

  final String workspaceId;
  final DocumentKind? kind;

  /// Where the new document goes: the folder under npcs/ for an NPC, the
  /// namespace for namespaced kinds, the rig for an animation.
  final String? folder;
  final bool conversation;

  /// The name the id is made from.
  final String? name;

  @override
  String format() {
    if (conversation) return '#/workspace/${Uri.encodeComponent(workspaceId)}/new/$conversationPath';
    final String base = '#/workspace/${Uri.encodeComponent(workspaceId)}/new${kind == null ? '' : '/${kind!.wireName}'}';
    if (kind == null) return base;
    final List<String> query = <String>[
      if (folder != null) 'folder=${Uri.encodeComponent(folder!)}',
      if (name != null && name!.isNotEmpty) 'name=${Uri.encodeComponent(name!)}',
    ];
    return query.isEmpty ? base : '$base?${query.join('&')}';
  }

  @override
  bool operator ==(Object other) =>
      other is NewDocumentRoute &&
      other.workspaceId == workspaceId &&
      other.kind == kind &&
      other.folder == folder &&
      other.name == name &&
      other.conversation == conversation;

  @override
  int get hashCode => Object.hash('new', workspaceId, kind, folder, name, conversation);
}

/// Every document of one kind, with New and the problems of each.
class KindListRoute extends EditorRoute {
  const KindListRoute(this.workspaceId, this.kind, {this.conversations = false});

  final String workspaceId;
  final DocumentKind kind;

  /// Of the behaviors, those that read as a conversation.
  final bool conversations;

  @override
  String format() => '#/workspace/${Uri.encodeComponent(workspaceId)}/list/${kind.wireName}${conversations ? '?show=conversations' : ''}';

  @override
  bool operator ==(Object other) => other is KindListRoute && other.workspaceId == workspaceId && other.kind == kind && other.conversations == conversations;

  @override
  int get hashCode => Object.hash('list', workspaceId, kind, conversations);
}

/// Pushing a local workspace to a paired server, or pulling from one.
class SyncRoute extends EditorRoute {
  const SyncRoute(this.workspaceId, {this.compare});

  final String workspaceId;

  /// The `kind:id` of the file that stands side by side with the server.
  final String? compare;

  @override
  String format() => '#/workspace/${Uri.encodeComponent(workspaceId)}/sync${compare == null ? '' : '?compare=${Uri.encodeComponent(compare!)}'}';

  @override
  bool operator ==(Object other) => other is SyncRoute && other.workspaceId == workspaceId && other.compare == compare;

  @override
  int get hashCode => Object.hash('sync', workspaceId, compare);
}

class DocumentRoute extends EditorRoute {
  const DocumentRoute(this.workspaceId, this.kind, this.documentId, [this.view = ViewMode.visual, this.tab]);

  final String workspaceId;
  final DocumentKind kind;
  final String documentId;
  final ViewMode view;

  /// The form tab the page opens on (an NPC's `movement`); null keeps the
  /// one last used.
  final String? tab;

  DocumentRoute withView(ViewMode next) => DocumentRoute(workspaceId, kind, documentId, next, tab);

  DocumentRoute withTab(String? next) => DocumentRoute(workspaceId, kind, documentId, view, next);

  @override
  String format() {
    final String base = '#/workspace/${Uri.encodeComponent(workspaceId)}/${kind.wireName}/${Uri.encodeComponent(documentId)}';
    final List<String> query = <String>[if (view != ViewMode.visual) 'view=${view.name}', if (tab != null) 'tab=${Uri.encodeComponent(tab!)}'];
    return query.isEmpty ? base : '$base?${query.join('&')}';
  }

  @override
  bool operator ==(Object other) =>
      other is DocumentRoute && other.workspaceId == workspaceId && other.kind == kind && other.documentId == documentId && other.view == view && other.tab == tab;

  @override
  int get hashCode => Object.hash(workspaceId, kind, documentId, view, tab);
}

class PairRoute extends EditorRoute {
  const PairRoute([this.code = '', this.serverId]);

  /// The ANM1. pairing code from the link. The pair page keeps it in memory
  /// and swaps the address for the code-free `#/pair`.
  final String code;

  /// The server to pair again.
  final String? serverId;

  @override
  String format() => '#/pair${code.isEmpty ? '' : '/$code'}${serverId == null ? '' : '?server=${Uri.encodeComponent(serverId!)}'}';

  @override
  bool operator ==(Object other) => other is PairRoute && other.code == code && other.serverId == serverId;

  @override
  int get hashCode => Object.hash('pair', code, serverId);
}

/// An address no page answers to; [address] is the hash as it was given.
/// Below a workspace it stays in the frame of that one.
class NotFoundRoute extends EditorRoute {
  const NotFoundRoute(this.address, [this.workspaceId]);

  final String address;
  final String? workspaceId;

  @override
  String format() => address;

  @override
  bool operator ==(Object other) => other is NotFoundRoute && other.address == address;

  @override
  int get hashCode => Object.hash('missing', address);
}
