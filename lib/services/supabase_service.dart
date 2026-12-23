import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase client singleton and helper methods.
class SupabaseService {
  SupabaseService._();

  static const _url = 'https://delknimidhqermqjlfja.supabase.co';
  static const _anonKey =
      'sb_publishable_ATMMxw1bEICrfw2MdFN6hw_DvLjc5V1';

  static SupabaseClient get client => Supabase.instance.client;

  static Future<void> initialize() async {
    await Supabase.initialize(url: _url, anonKey: _anonKey);
  }

  // ── Auth ──────────────────────────────────────────────────────────────────

  static User? get currentUser => client.auth.currentUser;
  static Session? get currentSession => client.auth.currentSession;
  static bool get isSignedIn => currentUser != null;

  static Stream<AuthState> get authStateChanges =>
      client.auth.onAuthStateChange;

  static Future<AuthResponse> signIn(String email, String password) =>
      client.auth.signInWithPassword(email: email, password: password);

  static Future<AuthResponse> signUp(String email, String password) =>
      client.auth.signUp(email: email, password: password);

  static Future<void> signOut() => client.auth.signOut();

  static Future<void> sendPasswordReset(String email) =>
      client.auth.resetPasswordForEmail(email);

  // ── Profile ───────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>?> fetchProfile(String userId) =>
      client.from('profiles').select().eq('id', userId).maybeSingle();

  static Future<void> upsertProfile(Map<String, dynamic> data) =>
      client.from('profiles').upsert(data);

  /// Creates an organization with the signed-in user as its CRP and returns its
  /// Supabase UUID.
  static Future<String> createOrganization({
    required String name,
    required String code,
  }) =>
      client.rpc<String>('create_organization',
          params: {'org_name': name, 'org_code': code});

  // ── Org Members (Change 5) ────────────────────────────────────────────────

  /// Returns all user profiles that belong to [orgId].
  static Future<List<Map<String, dynamic>>> fetchOrgMembers(
      String orgId) async {
    final rows = await client
        .from('profiles')
        .select('id, name, email, role, license_verified, license_number')
        .eq('organization_id', orgId)
        .order('name');
    return List<Map<String, dynamic>>.from(rows);
  }

  /// Changes a member's role. The server allows this to a CRP of the same
  /// organization only.
  static Future<void> updateMemberRole(String userId, String role) =>
      client.rpc<void>('set_member_role',
          params: {'member_id': userId, 'new_role': role});

  /// Removes a member from the organization, under the same rule.
  static Future<void> removeOrgMember(String userId) =>
      client.rpc<void>('remove_member', params: {'member_id': userId});

  // ── Concurrence Polling (Change 5) ───────────────────────────────────────

  /// Polls Supabase for the latest concurrence status of a mission.
  /// Used as the online polling fallback instead of Realtime subscriptions.
  static Future<String?> fetchRemoteConcurrenceStatus({
    required String missionRef,
    required String organizationId,
  }) async {
    try {
      final result = await client
          .from('missions')
          .select('crp_concurrence_status')
          .eq('mission_ref', missionRef)
          .eq('organization_id', organizationId)
          .maybeSingle();
      return result?['crp_concurrence_status'] as String?;
    } catch (_) {
      return null;
    }
  }

  // ── Remote CRP Concurrence (Change 5) ─────────────────────────────────────

  /// Returns missions in [orgId] that need CRP concurrence but have not yet
  /// received a decision.  Called on every CRP alert-refresh when online.
  static Future<List<Map<String, dynamic>>> fetchPendingConcurrences(
      String orgId) async {
    try {
      final rows = await client
          .from('missions')
          .select('mission_ref, title')
          .eq('organization_id', orgId)
          .eq('crp_concurrence_required', true)
          .eq('crp_concurrence_status', '')
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(rows as List);
    } catch (_) {
      return [];
    }
  }

  /// Writes the CRP's decision directly to the Supabase missions row so the
  /// RPIC's 60-second poll picks it up without waiting for a full sync cycle.
  static Future<void> updateConcurrenceDecision({
    required String missionRef,
    required String orgId,
    required String status,
  }) =>
      client
          .from('missions')
          .update({'crp_concurrence_status': status})
          .eq('mission_ref', missionRef)
          .eq('organization_id', orgId);

  // ── Mission Documents ─────────────────────────────────────────────────────

  /// Uploads a document file to the `mission-documents` bucket.
  /// Returns the storage path on success, null on failure.
  static Future<String?> uploadMissionDocument(
      String orgId, String missionRef, String localPath) async {
    try {
      final file = File(localPath);
      if (!await file.exists()) return null;
      final filename = localPath.split(RegExp(r'[/\\]')).last;
      final storagePath = '$orgId/$missionRef/$filename';
      await client.storage
          .from('mission-documents')
          .upload(storagePath, file,
              fileOptions: const FileOptions(upsert: true));
      return storagePath;
    } catch (e) {
      debugPrint('[SupabaseService] doc upload failed for $localPath: $e');
      return null;
    }
  }
}
