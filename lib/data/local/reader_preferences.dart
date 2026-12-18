import 'package:shared_preferences/shared_preferences.dart';

enum ReaderThemeMode {
  sepia('Paper'),
  light('Light'),
  dark('Dark');

  const ReaderThemeMode(this.label);
  final String label;

  static ReaderThemeMode fromName(String? raw) {
    return ReaderThemeMode.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => ReaderThemeMode.sepia,
    );
  }
}

enum ReaderViewMode {
  bilingual('Urdu + Hindi'),
  hindiOnly('Only Hindi');

  const ReaderViewMode(this.label);
  final String label;

  static ReaderViewMode fromName(String? raw) {
    return ReaderViewMode.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => ReaderViewMode.bilingual,
    );
  }
}

class ReaderSettingsState {
  const ReaderSettingsState({
    this.themeMode = ReaderThemeMode.sepia,
    this.viewMode = ReaderViewMode.bilingual,
    this.fontScale = 1.0,
    this.showGlossaryHints = true,
  });

  final ReaderThemeMode themeMode;
  final ReaderViewMode viewMode;
  final double fontScale;
  final bool showGlossaryHints;

  ReaderSettingsState copyWith({
    ReaderThemeMode? themeMode,
    ReaderViewMode? viewMode,
    double? fontScale,
    bool? showGlossaryHints,
  }) {
    return ReaderSettingsState(
      themeMode: themeMode ?? this.themeMode,
      viewMode: viewMode ?? this.viewMode,
      fontScale: fontScale ?? this.fontScale,
      showGlossaryHints: showGlossaryHints ?? this.showGlossaryHints,
    );
  }
}

class ReaderPreferencesStore {
  const ReaderPreferencesStore(this._prefs);

  final SharedPreferences _prefs;

  static const _keyTheme = 'reader_theme';
  static const _keyViewMode = 'reader_view_mode';
  static const _keyFontScale = 'reader_font_scale';
  static const _keyGlossaryHints = 'reader_glossary_hints';

  ReaderSettingsState load() {
    final scale = _prefs.getDouble(_keyFontScale) ?? 1.0;
    return ReaderSettingsState(
      themeMode: ReaderThemeMode.fromName(_prefs.getString(_keyTheme)),
      viewMode: ReaderViewMode.fromName(_prefs.getString(_keyViewMode)),
      fontScale: scale.clamp(0.75, 1.8),
      showGlossaryHints: _prefs.getBool(_keyGlossaryHints) ?? true,
    );
  }

  Future<void> save(ReaderSettingsState state) async {
    await Future.wait([
      _prefs.setString(_keyTheme, state.themeMode.name),
      _prefs.setString(_keyViewMode, state.viewMode.name),
      _prefs.setDouble(_keyFontScale, state.fontScale),
      _prefs.setBool(_keyGlossaryHints, state.showGlossaryHints),
    ]);
  }
}
