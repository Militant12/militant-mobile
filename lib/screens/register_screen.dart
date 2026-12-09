import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../services/api_service.dart';
import '../services/language_service.dart';
import 'home_screen.dart';
import '../utils/error_helper.dart';
import '../theme/app_colors.dart';
import '../theme/theme_context.dart';
import '../theme/app_tokens.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  String? _selectedCause;

  bool _isLoading = false;
  String? _errorMessage;

  final List<Map<String, String>> _causes = [
    {'value': 'Anarchisme', 'label': 'Anarchisme'},
    {'value': 'Communisme', 'label': 'Communisme'},
    {'value': 'Anarcho-syndicalisme', 'label': 'Anarcho-syndicalisme'},
    {'value': 'Abolition du travail', 'label': 'Abolition du travail'},
    {'value': 'Décroissance', 'label': 'Décroissance'},
    {'value': 'Antifa', 'label': 'Antifa'},
    {'value': 'Squat / ZAD', 'label': 'Squat / ZAD'},
    {'value': 'No Border', 'label': 'No Border'},
    {'value': 'Féminisme libertaire', 'label': 'Féminisme libertaire'},
    {'value': 'Anticolonialisme', 'label': 'Anticolonialisme'},
    {'value': 'Action directe', 'label': 'Action directe'},
  ];

  void _showLanguageDialog(BuildContext context) {
    final lang = LanguageService.instance;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        title: Text(
          lang.translate('choose_language'),
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildLanguageTile('Français', 'fr'),
            _buildLanguageTile('English', 'en'),
            _buildLanguageTile('Español', 'es'),
            _buildLanguageTile('Esperanto', 'eo'),
          ],
        ),
      ),
    );
  }

  Widget _buildLanguageTile(String name, String code) {
    final isSelected = LanguageService.instance.value.languageCode == code;
    return ListTile(
      title: Text(
        name,
        style: TextStyle(
          color: Theme.of(context).brightness == Brightness.dark
              ? Colors.white
              : Colors.black,
        ),
      ),
      trailing: isSelected
          ? Icon(Icons.check, color: context.colors.onPrimaryContainer)
          : null,
      onTap: () {
        Navigator.pop(context);
        LanguageService.instance.setLanguage(code);
        setState(() {});
      },
    );
  }

  Future<void> _register() async {
    final lang = LanguageService.instance;
    // Validation
    if (_usernameController.text.trim().isEmpty) {
      setState(() {
        _errorMessage = lang.translate('username_required');
      });
      return;
    }

    if (_emailController.text.trim().isEmpty) {
      setState(() {
        _errorMessage = lang.translate('email_required_msg');
      });
      return;
    }

    if (_passwordController.text.length < 6) {
      setState(() {
        _errorMessage = lang.translate('password_min_length_6');
      });
      return;
    }

    if (_passwordController.text != _confirmPasswordController.text) {
      setState(() {
        _errorMessage = lang.translate('passwords_not_match');
      });
      return;
    }

    if (_selectedCause == null) {
      setState(() {
        _errorMessage = lang.translate('choose_main_cause');
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final api = await ApiService.getInstance();

      final result = await api.register(
        _usernameController.text.trim(),
        _emailController.text.trim(),
        _passwordController.text,
        cause: _selectedCause,
        lang: lang.value.languageCode,
      );

      if (result['success'] == true && mounted) {
        if (result['email_verification_required'] == true) {
          final email = _emailController.text.trim();
          await showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (dialogContext) => AlertDialog(
              title: Text(lang.translate('email_verification_sent_title')),
              content: Text(
                lang
                    .translate('email_verification_sent_desc')
                    .replaceAll('{email}', email),
              ),
              actions: [
                TextButton(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    await api.resendEmailVerification(
                      email,
                      lang: lang.value.languageCode,
                    );
                    if (!mounted) return;
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          lang.translate('email_verification_resent'),
                        ),
                      ),
                    );
                  },
                  child: Text(lang.translate('email_verification_resend_btn')),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    if (mounted) {
                      Navigator.of(context).pop();
                    }
                  },
                  child: Text(lang.translate('login')),
                ),
              ],
            ),
          );
          return;
        }

        // Auto-login après inscription
        final loginResult = await api.login(
          _usernameController.text.trim(),
          _passwordController.text,
        );

        if (loginResult['success'] == true && mounted) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const HomeScreen()),
          );
        }
      } else {
        setState(() {
          _errorMessage = result['message'] ?? lang.translate('register_error');
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = getFriendlyErrorMessage(e);
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lang = LanguageService.instance;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: LanguageService.instance.translate('a11y_back'),
          icon: Icon(Icons.arrow_back, color: theme.iconTheme.color),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Language selector at the top
              Align(
                alignment: Alignment.topRight,
                child: TextButton.icon(
                  onPressed: () => _showLanguageDialog(context),
                  icon: Icon(Icons.language, color: context.colors.onPrimaryContainer),
                  label: Text(
                    lang.translate('language_title'),
                    style: TextStyle(color: context.colors.onPrimaryContainer),
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // Logo
              SvgPicture.asset('assets/logo.svg', width: 80, height: 80),
              const SizedBox(height: 24),

              // Titre
              Text(
                lang.translate('create_account'),
                style: TextStyle(
                  color:
                      theme.textTheme.displayLarge?.color ??
                      (context.colors.onSurface),
                  fontSize: AppTokens.fontHeadlineMedium,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                lang.translate('join_community'),
                style: TextStyle(
                  color: context.tokens.textMuted,
                  fontSize: AppTokens.fontBodyMedium,
                ),
              ),
              const SizedBox(height: 32),

              // Message d'erreur
              if (_errorMessage != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: context.colors.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: context.colors.error.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        color: context.colors.error,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(color: context.colors.error),
                        ),
                      ),
                    ],
                  ),
                ),

              // Champ username
              _buildTextField(
                controller: _usernameController,
                label: lang.translate('username_label'),
                icon: Icons.person,
              ),
              const SizedBox(height: 16),

              // Champ email
              _buildTextField(
                controller: _emailController,
                label: lang.translate('email_label'),
                icon: Icons.email,
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 16),

              // Champ cause
              Container(
                decoration: BoxDecoration(
                  color: context.colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedCause,
                  decoration: InputDecoration(
                    labelText: lang.translate('your_main_cause'),
                    labelStyle: TextStyle(
                      color: context.tokens.textMuted,
                    ),
                    prefixIcon: Icon(
                      Icons.flag,
                      color: context.tokens.textMuted,
                    ),
                    filled: true,
                    fillColor: Colors.transparent,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: context.colors.primary),
                    ),
                  ),
                  dropdownColor: isDark
                      ? AppColors.darkSurfaceHigh
                      : Colors.white,
                  style: TextStyle(color: theme.textTheme.bodyLarge?.color),
                  items: _causes.map((cause) {
                    return DropdownMenuItem<String>(
                      value: cause['value'],
                      child: Text(cause['label']!),
                    );
                  }).toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedCause = value;
                    });
                  },
                ),
              ),
              const SizedBox(height: 16),

              // Champ password
              _buildTextField(
                controller: _passwordController,
                label: lang.translate('password_label'),
                icon: Icons.lock,
                isPassword: true,
              ),
              const SizedBox(height: 16),

              // Champ confirmation password
              _buildTextField(
                controller: _confirmPasswordController,
                label: lang.translate('confirm_password'),
                icon: Icons.lock_outline,
                isPassword: true,
              ),
              const SizedBox(height: 24),

              // Bouton inscription
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : () => _register(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.colors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          lang.translate('sign_up'),
                          style: const TextStyle(
                            fontSize: AppTokens.fontBodyLarge,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 16),

              // Lien vers connexion
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${lang.translate('login_link').split('?')[0]}? ',
                    style: TextStyle(
                      color: context.tokens.textMuted,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 0),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      lang.translate('login_button'),
                      style: TextStyle(
                        color: context.colors.onPrimaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool isPassword = false,
    TextInputType? keyboardType,
  }) {
    final theme = Theme.of(context);

    return TextField(
      controller: controller,
      obscureText: isPassword,
      keyboardType: keyboardType,
      style: TextStyle(color: theme.textTheme.bodyLarge?.color),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(
          icon,
          color: context.tokens.textMuted,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }
}
