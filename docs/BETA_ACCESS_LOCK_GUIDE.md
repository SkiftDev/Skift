# Larrbi Beta Access Lock & Remote Kill-Switch Guide

This guide explains how to set up and operate Larrbi's remote beta access lock. The lock applies to **both logged-in users and local/guest mode (not logged in)**, enforces a **24-hour offline lease**, and persists a **sticky lock** (airplane mode cannot bypass it). Admin lock management is handled in the web admin panel (`admin.php`).

---

## 1. One-Time Supabase Setup

Run the access-control migration in Supabase **before** distributing a beta APK:

1. Open your Supabase project dashboard (`https://supabase.com/dashboard`).
2. Go to **SQL Editor** → **New Query**.
3. Open `supabase/app_access_control.sql` (already included in `supabase/schema.sql`), paste its contents, and click **Run**.
4. Verify the default policy row exists:

```sql
select platform, is_enabled, allow_guest_mode, min_build_number, lease_hours, beta_expires_at
from public.app_access_control;
```

Expected result: one row with `platform = 'all'`, `is_enabled = true`, `allow_guest_mode = true`, `min_build_number = 1`, `lease_hours = 24`.

5. Verify the public RPC works (returns `allowed: true`):

```sql
select public.check_app_access('android', 1, 'test_device');
```

---

## 2. Applying the Lock (Web Admin Panel or Supabase SQL)

### Option 1: Larrbi Web Admin Panel (Recommended — No Supabase Login Needed)

Once `supabase/app_access_control.sql` has been run once:

1. Open `admin.php` and sign in with your `is_admin = true` account.
2. Open **Governance & Devices → App Beta Lock** in the sidebar.
3. Click **Lock App Now** / **Unlock App Now** for an instant global kill switch, or edit guest/local mode, minimum build number, offline lease hours, scheduled shutdown, title, message, and action URL, then click **Save Access Policy**.
4. To ban a single device ID (`lrb_...`), use **Governance & Devices → Device & IP Bans** in `admin.php`.

### Option 2: Direct Supabase SQL Editor or Table Editor

You can also edit `public.app_access_control` directly in **Table Editor → `app_access_control`**, or run any of the SQL commands below in **SQL Editor**.

### A. Close the App Globally (Kill Switch — Blocks Logged-In & Local/Guest Mode)

```sql
update public.app_access_control
set
  is_enabled   = false,
  lock_title   = 'Larrbi Beta is Closed',
  lock_message = 'Public beta testing has ended. Thank you for trying Larrbi.',
  action_url   = '' -- optional link shown as a "More Info" button
where platform = 'all';
```

### B. Re-Open the App Globally

```sql
update public.app_access_control
set is_enabled = true
where platform = 'all';
```

### C. Disable Only Local / Guest Mode (Require Sign-In)

```sql
update public.app_access_control
set allow_guest_mode = false
where platform = 'all';
```

Re-enable guest/local mode:

```sql
update public.app_access_control
set allow_guest_mode = true
where platform = 'all';
```

### D. Force-Expire Old Beta APKs (Minimum Build Gate)

When you ship a newer beta build (e.g., build `2`), bump `min_build_number` so all older leaked/public APKs lock with **Update Required**:

```sql
update public.app_access_control
set
  min_build_number = 2,
  lock_message     = 'This beta build is no longer supported. Please install the latest Larrbi beta.',
  action_url       = 'https://larrbi.app' -- optional download link
where platform = 'all';
```

When building the new APK, pass the matching build number (and bump the `+N` suffix in `pubspec.yaml`):

```powershell
flutter build apk --release --target-platform android-arm64 --dart-define=LARRBI_BUILD_NUMBER=2
```

### E. Schedule an Automatic Beta Shutdown Date (UTC)

```sql
update public.app_access_control
set
  beta_expires_at = '2026-12-31T23:59:59Z',
  lock_title      = 'Larrbi Beta Period Ended',
  lock_message    = 'This beta testing window has closed. Stay tuned for the next release.'
where platform = 'all';
```

Clear the scheduled deadline:

```sql
update public.app_access_control
set beta_expires_at = null
where platform = 'all';
```

### F. Ban a Single Device (Works Even in Local / Guest Mode)

Each install generates a persistent `Device ID` (e.g., `lrb_...`) stored in Android Keystore. To block one abusive device:

```sql
insert into public.banned_devices (device_hash, reason)
values ('lrb_paste_device_id_here', 'Abuse detected during beta testing.')
on conflict (device_hash) do update
set reason = excluded.reason;
```

Unban the device:

```sql
delete from public.banned_devices
where lower(device_hash) = lower('lrb_paste_device_id_here');
```

### G. Adjust the Offline Lease Duration (1–168 Hours)

Default is `24` hours. To shorten it (e.g., `6` hours during an active test):

```sql
update public.app_access_control
set lease_hours = 6
where platform = 'all';
```

### H. Lock Only One Platform (Optional)

By default, every platform falls back to `platform = 'all'`. To lock only Android while leaving Web/Desktop open, insert an `'android'` override row:

```sql
insert into public.app_access_control (platform, is_enabled, lock_title, lock_message)
values ('android', false, 'Android Beta Paused', 'Android beta access is temporarily paused.')
on conflict (platform) do update
set
  is_enabled   = excluded.is_enabled,
  lock_title   = excluded.lock_title,
  lock_message = excluded.lock_message;
```

Remove the platform override (falls back to `'all'`):

```sql
delete from public.app_access_control where platform = 'android';
```

---

## 3. How Enforcement Works on User Devices

- **Checks run automatically** on cold startup (before Frame 1 — instant lock on restart), every time the app resumes from background, every 20 seconds while in the foreground, and whenever auth state changes.
- **When locked:** active audio playback stops immediately, open modals/screens are popped, and a non-dismissible full-screen lock screen replaces the app.
- **Sticky lock:** once a device receives `allowed: false`, the lock is saved in Android Keystore (`FlutterSecureStorage`). Turning on Airplane Mode will **not** unlock the app — it stays locked until Supabase returns `allowed: true`.
- **24-hour offline lease:** previously verified devices can play offline files for up to `lease_hours` (default `24h`). After `24h` offline — or if the user rolls their device clock backwards — the app locks until reconnected.
- **First launch offline:** a brand-new install that has never contacted Supabase fails closed (`Verification Required`) until it connects once.

---

## 4. Quick Test Checklist Before Publishing the Beta APK

1. Run `supabase/app_access_control.sql` in Supabase SQL Editor.
2. Build and install the release APK (`flutter build apk --release --target-platform android-arm64`).
3. Open the app **logged out (local mode)** with internet on → confirm it opens normally.
4. Set `is_enabled = false` in Supabase → resume the app (or tap **Try again**) → confirm playback stops and **Larrbi Beta is Closed** appears.
5. Turn on **Airplane Mode** and relaunch the app → confirm it **stays locked**.
6. Set `is_enabled = true` in Supabase (or click **Unlock App Now** in `admin.php`), turn internet back on, and tap **Try again** → confirm it unlocks.
