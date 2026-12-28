/// What the pairing page says when a link gave no pairing, and how this
/// browser is listed on the server.
library;

import '../../services/server/error_copy.dart';
import '../../services/server/local_network.dart';
import '../../services/server/server_pairing.dart';

class PairProblem {
  const PairProblem(this.title, {this.next = '', this.newLink = false, this.wait});

  final String title;

  /// What to do about it, when [title] does not say it.
  final String next;

  /// The link cannot work again.
  final bool newLink;

  /// How long the server takes no other attempt.
  final Duration? wait;

  @override
  String toString() => next.isEmpty ? title : '$title $next';
}

const PairProblem notALink = PairProblem('This is not a pairing link.', newLink: true);

const PairProblem _blocked = PairProblem('The browser blocked the connection to your server.', next: 'Allow local network access for this site.');

const PairProblem _silent = PairProblem('The server did not answer.');

/// Browsers give a page opened from disk no origin that a server could allow.
const PairProblem _fromDisk = PairProblem('Servers do not accept an editor opened from disk.', next: 'Open the pairing link itself.');

/// The problem behind a refused pairing. [pageOrigin] is this page's origin,
/// [directUrl] the address the link names.
PairProblem pairProblem(PairingRefused refused, {required String pageOrigin, String? directUrl}) {
  final PairProblem unanswered = pageOrigin.startsWith('file:')
      ? _fromDisk
      : directUrl != null && browserMayBlock(pageOrigin, directUrl)
          ? _blocked
          : _silent;
  return switch (refused.failure) {
    PairingFailure.used => const PairProblem('This link was already used.', newLink: true),
    PairingFailure.expired => const PairProblem('This link expired.', newLink: true),
    PairingFailure.revoked => const PairProblem('This link was revoked.', newLink: true),
    PairingFailure.unknown => const PairProblem('The server does not know this link.', newLink: true),
    PairingFailure.wrongServer => const PairProblem('A different server answered.', newLink: true),
    PairingFailure.originNotAllowed || PairingFailure.localNetworkBlocked || PairingFailure.relayUnavailable || PairingFailure.relayUnreachable when pageOrigin.startsWith('file:') => _fromDisk,
    PairingFailure.originNotAllowed => PairProblem('The server does not accept this editor\'s address.', next: 'Add $pageOrigin to allowedOrigins under [editor] in config.toml.'),
    PairingFailure.localNetworkBlocked => _blocked,
    PairingFailure.relayUnavailable => const PairProblem('The server is not connected to the relay.'),
    PairingFailure.relayUnreachable => const PairProblem('The relay did not answer.'),
    PairingFailure.unreachable => unanswered,
    PairingFailure.other => switch (refused.code) {
        'no-answer' || 'timeout' || 'server-offline' || 'dropped' || 'closed' => unanswered,
        'rate-limited' when refused.retryAfter != null => pairingLimit(refused.retryAfter!),
        _ => PairProblem(refused.copy.cause, next: refused.copy.next),
      },
  };
}

/// The pairing limit with [left] of its wait to go.
PairProblem pairingLimit(Duration left) => PairProblem('Too many pairing attempts.', next: 'Try again in ${(left.inMilliseconds / 1000).ceil()} s.', wait: left);

/// How this browser is listed on the server, from its user agent: "Chrome on
/// macOS".
String browserName(String userAgent) {
  final String browser = switch (userAgent) {
    final String ua when ua.contains('Edg/') => 'Edge',
    final String ua when ua.contains('OPR/') => 'Opera',
    final String ua when ua.contains('Firefox/') => 'Firefox',
    final String ua when ua.contains('Chrome/') => 'Chrome',
    final String ua when ua.contains('Safari/') => 'Safari',
    _ => 'Browser',
  };
  final String system = switch (userAgent) {
    final String ua when ua.contains('iPhone') || ua.contains('iPad') => 'iOS',
    final String ua when ua.contains('Android') => 'Android',
    final String ua when ua.contains('Mac OS X') || ua.contains('Macintosh') => 'macOS',
    final String ua when ua.contains('Windows') => 'Windows',
    final String ua when ua.contains('Linux') => 'Linux',
    _ => '',
  };
  return system.isEmpty ? browser : '$browser on $system';
}
