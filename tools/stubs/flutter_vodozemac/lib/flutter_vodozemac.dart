// Matrix est désactivé dans les builds : ce substitut évite d'embarquer la
// bibliothèque native de chiffrement. Pour le réactiver, retirer l'entrée
// dependency_overrides des deux pubspec et compiler avec
// --dart-define=ENABLE_MATRIX_E2EE=true.
Future<void> init() async => throw UnsupportedError(
      'Matrix est désactivé dans ce build.',
    );
