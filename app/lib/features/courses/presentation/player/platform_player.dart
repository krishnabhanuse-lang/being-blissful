// Picks the WebView player on Android and an <iframe> player on the web.
export 'platform_player_io.dart' if (dart.library.js_interop) 'platform_player_web.dart';
