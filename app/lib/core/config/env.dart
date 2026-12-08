/// Public configuration passed with --dart-define. Never put secrets here:
/// Vimeo tokens and service keys live only in Supabase Edge Function secrets.
class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// Supabase publishable key (sb_publishable_...) or the legacy anon key.
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY',
      defaultValue: String.fromEnvironment('SUPABASE_ANON_KEY'));

  /// Domain whitelisted in Vimeo "Where can this video be embedded?".
  /// The player page is loaded with this origin so Vimeo's domain lock accepts it.
  static const vimeoEmbedDomain =
      String.fromEnvironment('VIMEO_EMBED_DOMAIN', defaultValue: 'app.beingblissful.co.in');

  static bool get isConfigured => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}
