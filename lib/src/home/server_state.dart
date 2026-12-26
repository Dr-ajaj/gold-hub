import 'package:http/http.dart' as http;

/// How a shop's server is doing, from `shop_pings` (v018).
enum ServerState { ok, nearSleep, asleep, unknown }

ServerState serverState(Map<String, dynamic>? ping, DateTime now) {
  if (ping == null) return ServerState.unknown;
  if (ping['status'] == 540) return ServerState.asleep;
  final last = DateTime.tryParse('${ping['last_ok'] ?? ''}');
  if (last == null) return ServerState.unknown;
  return now.difference(last) > const Duration(days: 2)
      ? ServerState.nearSleep
      : ServerState.ok;
}

/// «نشّط»: one call to the shop's server now. Returns the HTTP status, null
/// when it did not answer at all.
Future<int?> pingServer(String url, String key) async {
  try {
    final r = await http
        .post(
          Uri.parse(
            '${url.replaceAll(RegExp(r'/+$'), '')}/rest/v1/rpc/keep_alive',
          ),
          headers: {'apikey': key, 'Content-Type': 'application/json'},
          body: '{}',
        )
        .timeout(const Duration(seconds: 20));
    return r.statusCode;
  } catch (_) {
    return null;
  }
}

/// The shop project's page in the Supabase dashboard (to resume it).
Uri? dashboardUrl(String serverUrl) {
  final host = Uri.tryParse(serverUrl)?.host ?? '';
  return host.endsWith('.supabase.co')
      ? Uri.parse(
          'https://supabase.com/dashboard/project/${host.split('.').first}',
        )
      : null;
}
