import 'dart:convert';

/// Builds the self-contained player page that hosts the official Vimeo Player SDK.
/// No download links are requested; Vimeo's own privacy settings apply.
String buildVimeoPlayerHtml({
  required String videoId,
  String? hash,
  int startAtSeconds = 0,
  String accentHex = 'D4AF37',
}) {
  if (!RegExp(r'^\d+$').hasMatch(videoId)) {
    throw ArgumentError.value(videoId, 'videoId', 'must be numeric');
  }
  final url = Uri.https('player.vimeo.com', '/video/$videoId', {
    if (hash != null && hash.isNotEmpty) 'h': hash,
  }).toString();
  final options = jsonEncode({
    'url': url,
    'dnt': true,
    'playsinline': true,
    'title': false,
    'byline': false,
    'portrait': false,
    'pip': false,
    'color': accentHex,
    'autoplay': false,
    'responsive': false,
  });
  final start = startAtSeconds < 0 ? 0 : startAtSeconds;
  return '''<!DOCTYPE html>
<html><head>
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
<style>
  html, body { margin: 0; height: 100%; background: #000; overflow: hidden; }
  #player, #player iframe { position: absolute; inset: 0; width: 100%; height: 100%; border: 0; }
</style>
<script src="https://player.vimeo.com/api/player.js"></script>
</head><body oncontextmenu="return false">
<div id="player"></div>
<script>
  function send(msg) { try { BB.postMessage(JSON.stringify(msg)); } catch (e) {} }
  try {
    var player = new Vimeo.Player('player', $options);
    var lastSent = -10;
    player.ready().then(function () {
      if ($start > 0) { player.setCurrentTime($start).catch(function () {}); }
      send({ event: 'ready' });
    }).catch(function (e) { send({ event: 'error', message: String(e && e.message || e) }); });
    player.on('timeupdate', function (d) {
      if (d.seconds - lastSent >= 5 || d.seconds < lastSent) {
        lastSent = d.seconds;
        send({ event: 'time', seconds: d.seconds, duration: d.duration });
      }
    });
    player.on('pause', function (d) { send({ event: 'pause', seconds: d.seconds, duration: d.duration }); });
    player.on('ended', function (d) { send({ event: 'ended', seconds: d.seconds, duration: d.duration }); });
    player.on('error', function (e) { send({ event: 'error', message: e.message || e.name }); });
    window.bbPause = function () { player.pause().catch(function () {}); };
  } catch (e) { send({ event: 'error', message: String(e) }); }
</script>
</body></html>''';
}

/// Hosts the player page may navigate to; everything else is blocked
/// so students cannot leave the app for vimeo.com.
bool isAllowedPlayerNavigation(String url, String embedDomain) {
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  if (uri.scheme == 'about' || uri.scheme == 'data') return true;
  if (uri.scheme != 'https') return false;
  return uri.host == embedDomain ||
      uri.host == 'player.vimeo.com' ||
      uri.host.endsWith('.vimeocdn.com') ||
      uri.host == 'vimeo.com' && uri.path.startsWith('/api');
}
