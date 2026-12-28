import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_client.dart';
import '../core/constants.dart';
import '../repositories/air_quality_repository.dart';

const bool kUseMock = String.fromEnvironment('USE_MOCK', defaultValue: 'false') == 'true';
const String kApiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: '');

final useMockProvider = Provider<bool>((ref) => kUseMock);
final apiBaseUrlProvider = Provider<String>((ref) {
  final configured = kApiBaseUrl.trim();
  // Default to the local Wrangler dev server so the app runs out of the box during development.
  return configured.isEmpty ? AppConstants.defaultApiBaseUrl : configured;
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final baseUrl = ref.watch(apiBaseUrlProvider);
  return ApiClient(baseUrl: baseUrl);
});

final airQualityRepositoryProvider = Provider<AirQualityRepository>((ref) {
  final useMock = ref.watch(useMockProvider);
  final apiClient = ref.watch(apiClientProvider);
  if (useMock) {
    return LocalStorageLocationRepository();
  }
  return ApiAirQualityRepository(apiClient: apiClient);
});

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  static const _storageKey = 'theme_mode_v1';

  ThemeModeNotifier() : super(ThemeMode.system) {
    _restore();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_storageKey);
      final mode = switch (saved) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
      if (mounted && mode != state) state = mode;
    } catch (_) {
      // Preferences are unavailable on some test/embedded environments.
    }
  }

  Future<void> _persist(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        switch (mode) {
          ThemeMode.light => 'light',
          ThemeMode.dark => 'dark',
          ThemeMode.system => 'system',
        },
      );
    } catch (_) {
      // Ignore persistence failures.
    }
  }

  void toggleTheme(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final next = brightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark;
    setThemeMode(next);
  }

  void setThemeMode(ThemeMode mode) {
    state = mode;
    _persist(mode);
  }
}

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier();
});

class AdminKeyNotifier extends StateNotifier<String?> {
  AdminKeyNotifier() : super(null);

  void setKey(String? key) {
    final trimmed = key?.trim();
    state = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}

final adminKeyProvider = StateNotifierProvider<AdminKeyNotifier, String?>((ref) {
  return AdminKeyNotifier();
});
