# Discord Rich Presence (OAuth2 PKCE)

Skift uses Discord Social SDK OAuth2 S256 PKCE (`openid sdk.social_layer_presence`) over standard HTTPS and Discord Gateway v10 WebSockets — no `discord_partner_sdk.aar` or native C++ SDK download is required.

## Discord Developer Portal configuration

1. Open application `1587715210075045891` (or override via `--dart-define=LARRBI_DISCORD_CLIENT_ID=...`) in the [Discord Developer Portal](https://discord.com/developers/applications).
2. Under **OAuth2 → General**:
   - Enable **Public Client** (required for PKCE without a client secret).
   - Add `skift://auth/discord` to **Redirects** (and `http://127.0.0.1:43823/auth/discord` if using Windows desktop).
3. Under **Discord Social SDK**, enable the Social SDK on the application so Discord authorizes the `sdk.social_layer_presence` scope.

## Verify on device

- Open Settings → Discord Rich Presence in Skift and tap **Sign in with Discord**.
- Complete consent in the browser; it returns to Skift via `skift://auth/discord`, exchanges the PKCE code for rotating OAuth2 tokens (stored in `FlutterSecureStorage`), and connects to Gateway v10 with `Bearer <access_token>`.
- Play, pause, and skip tracks to confirm the Rich Presence card, timestamps, and proxied cover art update on your Discord profile.
