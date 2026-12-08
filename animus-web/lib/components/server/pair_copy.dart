/// What the pairing screens say when a link cannot be used: one plain cause,
/// the one thing to do next, and whether a new link is needed. Pure Dart.
library;

import '../../services/server/error_copy.dart';
import '../../services/server/server_pairing.dart';

/// The in-game command that makes a pairing link.
const String pairCommand = '/animus editor pair';

/// The in-game step, one line.
const String pairStep = 'Run $pairCommand as an operator in game, or animus editor pair in the server console. Open the link or paste it here.';

/// The next step whenever the link itself is spent.
const String newLinkStep = 'Make a fresh link on your server with $pairCommand, then open or paste it.';

class PairProblem {
  const PairProblem(this.title, this.next, {this.newLink = false});

  /// What happened, one sentence.
  final String title;

  /// The one thing to do next, one sentence.
  final String next;

  /// The link cannot work again: offer the field for a new one.
  final bool newLink;

  @override
  String toString() => '$title $next';
}

/// A pasted or opened link that is not a pairing link.
const PairProblem notALink = PairProblem('This is not a pairing link.', 'Copy the whole link from game chat or the server console.', newLink: true);

/// A link whose ten minutes are up, found before anything is sent.
const PairProblem expiredLink = PairProblem('This link expired.', newLinkStep, newLink: true);

/// How this browser is listed on the server, from its user agent: "Chrome on
/// macOS", or "Web editor" when it cannot tell.
String browserName(String userAgent) {
  final String browser = switch (userAgent) {
    final String ua when ua.contains('Edg/') => 'Edge',
    final String ua when ua.contains('OPR/') => 'Opera',
    final String ua when ua.contains('Firefox/') => 'Firefox',
    final String ua when ua.contains('Chrome/') => 'Chrome',
    final String ua when ua.contains('Safari/') => 'Safari',
    _ => '',
  };
  final String system = switch (userAgent) {
    final String ua when ua.contains('iPhone') || ua.contains('iPad') => 'iOS',
    final String ua when ua.contains('Android') => 'Android',
    final String ua when ua.contains('Mac OS X') || ua.contains('Macintosh') => 'macOS',
    final String ua when ua.contains('Windows') => 'Windows',
    final String ua when ua.contains('Linux') => 'Linux',
    _ => '',
  };
  if (browser.isEmpty) return 'Web editor';
  return system.isEmpty ? browser : '$browser on $system';
}

/// A loopback or private-network address, as a browser treats it for its
/// local network access prompt.
bool isLocalAddress(String? url) {
  if (url == null) return false;
  final Uri? uri = Uri.tryParse(url);
  final String host = uri?.host ?? '';
  if (host == 'localhost' || host == '127.0.0.1' || host == '::1' || host.endsWith('.local')) return true;
  final List<int?> parts = host.split('.').map(int.tryParse).toList();
  if (parts.length != 4 || parts.any((int? part) => part == null)) return false;
  final int first = parts[0]!, second = parts[1]!;
  return first == 10 || first == 127 || (first == 192 && second == 168) || (first == 172 && second >= 16 && second <= 31);
}

/// The one adapter from a refused pairing to what the pair page says: the
/// typed failure ([PairingRefused.failure]) picks the words; a refusal
/// outside those cases is worded by its code. [pageOrigin] is this page's
/// origin, [directUrl] the address the link names.
PairProblem pairProblemFor(PairingRefused refused, {required String pageOrigin, String? directUrl}) =>
    _problem(refused.failure, refused.code, pageOrigin: pageOrigin, directUrl: directUrl, copy: refused.copy);

const PairProblem _blocked = PairProblem('The browser blocked the connection to your server.',
    'Allow local network access for this site in the settings next to the address, then press Pair again.');

const PairProblem _silent = PairProblem('The server did not answer.', 'Check that it is running, then press Pair again.');

const PairProblem _relay = PairProblem('Could not reach the server through the relay.',
    'Run /animus editor status on the server to check the relay connection, then press Pair again.');

/// The problem for a refusal [code]: a server `error-code`, the browser's
/// own (such as `unreachable`) or a typed failure's code.
PairProblem pairProblemOf(String code, {required String pageOrigin, String? directUrl, ErrorCopy? copy}) =>
    _problem(PairingFailure.of(code), code, pageOrigin: pageOrigin, directUrl: directUrl, copy: copy);

PairProblem _problem(PairingFailure failure, String code, {required String pageOrigin, String? directUrl, ErrorCopy? copy}) => switch (failure) {
      PairingFailure.used => const PairProblem('This link was already used.', newLinkStep, newLink: true),
      PairingFailure.revoked => const PairProblem('This link was revoked.', newLinkStep, newLink: true),
      PairingFailure.unknown => const PairProblem('The server does not know this link.', newLinkStep, newLink: true),
      PairingFailure.expired => expiredLink,
      PairingFailure.originNotAllowed => PairProblem('The server does not accept this editor\'s address.',
          'On the server, add $pageOrigin to allowedOrigins under [editor] in config.toml, then press Pair again.'),
      PairingFailure.localNetworkBlocked => _blocked,
      PairingFailure.relayUnavailable => _relay,
      PairingFailure.unreachable => _unanswered(pageOrigin, directUrl),
      PairingFailure.wrongServer => const PairProblem('A different server answered.', newLinkStep, newLink: true),
      PairingFailure.other => _untyped(code, pageOrigin: pageOrigin, directUrl: directUrl, copy: copy),
    };

/// No answer: a page served over https reaching a server on this machine or
/// the local network meets the browser's local network permission first.
PairProblem _unanswered(String pageOrigin, String? directUrl) =>
    pageOrigin.startsWith('https://') && isLocalAddress(directUrl) ? _blocked : _silent;

/// A refusal no [PairingFailure] covers, worded by its own code.
PairProblem _untyped(String code, {required String pageOrigin, String? directUrl, ErrorCopy? copy}) => switch (code) {
      'no-path' => const PairProblem('This link has no server address.', newLinkStep, newLink: true),
      'relay-unreachable' || 'server-offline' => _relay,
      'no-answer' || 'timeout' || 'dropped' || 'closed' => _unanswered(pageOrigin, directUrl),
      'rate-limited' || 'busy' => const PairProblem('The server is busy.', 'Wait a few seconds, then press Pair again.'),
      _ => PairProblem(copy?.cause ?? 'The server refused the link.', copy?.next ?? 'Press Pair again, or make a new link.'),
    };
