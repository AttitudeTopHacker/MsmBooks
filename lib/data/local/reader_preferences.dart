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
  hindiOnly('Only Hindi'),
  urduOnly('Only Urdu');

  const ReaderViewMode(this.label);
  final String label;

  bool get showsUrdu => this != ReaderViewMode.hindiOnly;
  bool get showsHindi => this != ReaderViewMode.urduOnly;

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
    this.urduFontScale = 1.0,
    this.hindiFontScale = 1.0,
    this.showGlossaryHints = true,
  });

  final ReaderThemeMode themeMode;
  final ReaderViewMode viewMode;
  final double urduFontScale;
  final double hindiFontScale;
  final bool showGlossaryHints;

  ReaderSettingsState copyWith({
    ReaderThemeMode? themeMode,
    ReaderViewMode? viewMode,
    double? urduFontScale,
    double? hindiFontScale,
    bool? showGlossaryHints,
  }) {
    return ReaderSettingsState(
      themeMode: themeMode ?? this.themeMode,
      viewMode: viewMode ?? this.viewMode,
      urduFontScale: urduFontScale ?? this.urduFontScale,
      hindiFontScale: hindiFontScale ?? this.hindiFontScale,
      showGlossaryHints: showGlossaryHints ?? this.showGlossaryHints,
    );
  }
}

class ReaderPreferencesStore {
  const ReaderPreferencesStore(this._prefs);

  final SharedPreferences _prefs;

  static const _keyTheme = 'reader_theme';
  static const _keyViewMode = 'reader_view_mode';
  static const _keyLegacyFontScale = 'reader_font_scale';
  static const _keyUrduFontScale = 'reader_urdu_font_scale';
  static const _keyHindiFontScale = 'reader_hindi_font_scale';
  static const _keyGlossaryHints = 'reader_glossary_hints';

  ReaderSettingsState load() {
    final legacyScale = _prefs.getDouble(_keyLegacyFontScale) ?? 1.0;
    final urduScale = _prefs.getDouble(_keyUrduFontScale) ?? legacyScale;
    final hindiScale = _prefs.getDouble(_keyHindiFontScale) ?? legacyScale;
    return ReaderSettingsState(
      themeMode: ReaderThemeMode.fromName(_prefs.getString(_keyTheme)),
      viewMode: ReaderViewMode.fromName(_prefs.getString(_keyViewMode)),
      urduFontScale: urduScale.clamp(0.70, 2.0),
      hindiFontScale: hindiScale.clamp(0.60, 2.0),
      showGlossaryHints: _prefs.getBool(_keyGlossaryHints) ?? true,
    );
  }

  Future<void> save(ReaderSettingsState state) async {
    await Future.wait([
      _prefs.setString(_keyTheme, state.themeMode.name),
      _prefs.setString(_keyViewMode, state.viewMode.name),
      _prefs.setDouble(_keyUrduFontScale, state.urduFontScale),
      _prefs.setDouble(_keyHindiFontScale, state.hindiFontScale),
      _prefs.setBool(_keyGlossaryHints, state.showGlossaryHints),
    ]);
  }
}
