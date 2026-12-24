import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class MeteredService {
  // Metered.ca subdomain (e.g. meetra.metered.ca -> 'meetra').
  static const String appSubdomain = String.fromEnvironment(
    'METERED_SUBDOMAIN',
    defaultValue: 'meetra',
  );

  /// Metered API key. Never commit this value: pass it at build time with
  /// `--dart-define=METERED_API_KEY=...` (see README / docs/SECURITY.md).
  /// When it is missing the app falls back to free Google STUN servers.
  static const String apiKey = String.fromEnvironment('METERED_API_KEY');

  // Default fallback ICE Servers (Google STUN) if the API call fails or key is default
  static const List<Map<String, dynamic>> defaultIceServers = [
    {
      'urls': [
        'stun:stun.l.google.com:19302',
        'stun:stun1.l.google.com:19302',
      ],
    }
  ];

  /// Fetches dynamic, time-limited TURN/STUN credentials from Metered.ca
  static Future<List<Map<String, dynamic>>> fetchIceServers() async {
    if (apiKey.isEmpty) {
      debugPrint('MeteredService: API Key not set. Using default STUN servers.');
      return defaultIceServers;
    }

    try {
      final url = Uri.parse('https://$appSubdomain.metered.ca/api/v1/turn/credentials?apiKey=$apiKey');
      final response = await http.get(url).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        debugPrint('MeteredService: Successfully fetched dynamic TURN credentials.');
        
        // Map the structure to expected formats
        return data.map((server) {
          final Map<String, dynamic> mapped = {};
          
          if (server['urls'] != null) {
            mapped['urls'] = server['urls'];
          } else if (server['url'] != null) {
            mapped['urls'] = [server['url']];
          }

          if (server['username'] != null) {
            mapped['username'] = server['username'];
          }
          if (server['credential'] != null) {
            mapped['credential'] = server['credential'];
          }

          return mapped;
        }).toList();
      } else {
        debugPrint('MeteredService: Failed to fetch credentials (HTTP ${response.statusCode}).');
      }
    } catch (e) {
      debugPrint('MeteredService: Error fetching TURN credentials: $e');
    }

    // Return fallback servers on any failure
    return defaultIceServers;
  }
}
