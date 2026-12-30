/// Verified endpoint definitions matching `Skift Web` PHP handlers.
///
/// Provenance: verified directly against `Skift Web/api.php`,
/// `Skift Web/api/ai.php`, `Skift Web/api-qr-auth.php`, and `includes/*.php`.
///
/// NOTE: `Skift Web` currently authenticates user sessions via HTML form POST
/// in `login.php` (PHP session cookie + CSRF) and protects API calls with
/// optional `X-API-Key` / `Authorization: Bearer` headers (`includes/api_guard.php`).
/// No stateless JSON mobile email/password login endpoint exists in `Skift Web` yet.
class SkiftEndpoints {
  const SkiftEndpoints._();

  static const String apiPhp = '/api.php';
  static const String aiPhp = '/api/ai.php';
  static const String qrAuthPhp = '/api-qr-auth.php';
  static const String separatePhp = '/api/separate.php';

  // Verified `api.php?action=...` actions
  static const String bootstrap = 'bootstrap';
  static const String ytmHome = 'ytm_home';
  static const String ytmSearch = 'ytm_search';
  static const String ytmBrowse = 'ytm_browse';
  static const String ytmRelated = 'ytm_related';
  static const String ytStream = 'yt_stream';

  static const String scDiscover = 'sc_discover';
  static const String scSearch = 'sc_search';
  static const String scResolve = 'sc_resolve';
  static const String scPlaylist = 'sc_playlist';
  static const String scRelated = 'sc_related';
  static const String scUser = 'sc_user';
  static const String scStream = 'sc_stream';

  static const String radioStations = 'radio_stations';
  static const String radioSearch = 'radio_search';
  static const String radioCountries = 'radio_countries';
  static const String radioStream = 'radio_stream';
  static const String radioClick = 'radio_click';

  static const String lyricsGet = 'lyrics_get';
  static const String trackCredits = 'track_credits';
  static const String autoeqCatalog = 'autoeq_catalog';
  static const String autoeqProfile = 'autoeq_profile';

  static const String aiStatus = 'ai_status';
  static const String separateStems = 'separate_stems';
  static const String stemStatus = 'stem_status';

  static const String userRegister = 'user_register';
  static const String userVerify = 'user_verify';
}
