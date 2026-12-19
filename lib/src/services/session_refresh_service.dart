import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/app_config.dart';

/// Refreshes the persisted Supabase session in the background.
///
/// This is deliberately UI-free: it never calls the Google sign-in plugin, so
/// it cannot raise the Credential Manager chooser (AGENT_SKILLS §2.1). A
/// network failure while offline is swallowed — the locally cached session in
/// Hive stays authoritative for routing, so an expired access token can never
/// force a logout or a redirect back to the welcome gate.
class SessionRefreshService {
  const SessionRefreshService();

  /// Attempts a token refresh. Returns `true` only when it succeeded.
  Future<bool> refresh() async {
    if (!AppConfig.isSupabaseConfigured) return false;
    try {
      final SupabaseClient client = Supabase.instance.client;
      if (client.auth.currentSession == null) return false;
      await client.auth.refreshSession();
      return true;
    } catch (_) {
      // Offline, timeout or an invalid refresh token: keep the cached session.
      return false;
    }
  }
}
