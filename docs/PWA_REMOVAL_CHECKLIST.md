# Deferred Web PWA Removal Checklist (Execute ONLY When Mobile App Is Ready to Deploy)

> **Status:** DO NOT EXECUTE YET. `Larrbi Web` has been left completely untouched while the Flutter Android & iOS app is being developed. Follow this exact verified checklist when you are ready to deprecate the web PWA in favor of the native mobile apps.

All file paths below were verified directly inside `c:\xampp\htdocs\Larrbi-App\Larrbi Web`.

---

## Phase 1 — Unregister Existing User Service Workers (Critical First Step)

Do **not** simply delete `sw.js` on day one, or users who already installed the PWA may remain stuck on cached old assets. Deploy a **kill-switch `sw.js`** for 1–2 release cycles first:

```js
// Temporary replacement for Larrbi Web/sw.js during rollout
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.map((k) => caches.delete(k))))
      .then(() => self.registration.unregister())
      .then(() => self.clients.matchAll({ type: 'window' }))
      .then((clients) => {
        clients.forEach((client) => client.navigate(client.url));
      })
  );
});
```

---

## Phase 2 — Remove PWA Files & Hooks from `Larrbi Web`

### 1. Files to Remove (after kill-switch period)
- `Larrbi Web/manifest.json`
- `Larrbi Web/sw.js` (remove only after existing clients have cycled through the Phase 1 kill-switch)
- `Larrbi Web/includes/pwa-head.php`
- `Larrbi Web/assets/js/pwa-install.js`
- `Larrbi Web/assets/js/pwa-navigation.js`
- `Larrbi Web/assets/img/icon/pwa/` (keep `apple-touch-icon-180.png` only if you still want Safari bookmark icons)

### 2. Remove `pwa-head.php` Include from All 13 Verified PHP Pages
Every one of these files currently includes `includes/pwa-head.php`:
1. `Larrbi Web/account.php`
2. `Larrbi Web/api-docs.php`
3. `Larrbi Web/audio-cutter.php`
4. `Larrbi Web/audio-reverse.php`
5. `Larrbi Web/forgot-password.php`
6. `Larrbi Web/format-converter.php`
7. `Larrbi Web/index.php`
8. `Larrbi Web/login.php`
9. `Larrbi Web/qr.php`
10. `Larrbi Web/radio.php`
11. `Larrbi Web/signup.php`
12. `Larrbi Web/studio.php`
13. `Larrbi Web/transition.php`

Replace the `pwa-head.php` include with plain favicon + viewport meta tags (and optionally Apple Smart App Banner `<meta name="apple-itunes-app" content="app-id=YOUR_APP_ID">` + Play Store download CTA on mobile browsers).

### 3. Clean Up `Larrbi Web/.htaccess`
Remove the PWA manifest MIME block:
```apache
# PWA Manifest & MIME types
<IfModule mod_mime.c>
    AddType application/manifest+json .webmanifest
    AddType application/json .json
</IfModule>
```
(Keep `AddType application/json .json` if your Apache host relies on it for JSON responses.)

### 4. Verify Removal
- Open Chrome DevTools -> **Application** -> **Manifest** (should show no manifest).
- Open **Application** -> **Service Workers** (should show no registered worker for Larrbi origin).
- Confirm `api.php`, `api/ai.php`, `api/separate.php`, `api-qr-auth.php`, and `api-account.php` continue serving the Flutter Android & iOS apps without interruption.
