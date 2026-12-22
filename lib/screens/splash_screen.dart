import 'package:material_ui/material_ui.dart';

import '../core/api_client.dart';
import '../core/auth_service.dart';
import '../core/models.dart';
import '../core/router.dart';
import '../core/test_mode.dart';
import '../widgets/app_widgets.dart';

class SplashScreen extends StatefulWidget {
  final Future<bool> Function()? checkToken;
  final Future<Session> Function()? fetchMe;
  final Future<Session?> Function()? loadCachedSession;

  const SplashScreen({
    super.key,
    this.checkToken,
    this.fetchMe,
    this.loadCachedSession,
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  Future<void> _openSession(Session session) async {
    if (!mounted) return;
    if (TestMode.enabled.value) {
      final t = (session.user.userType ?? '').toLowerCase();
      if (!TestMode.mainRoles.contains(t)) {
        await AuthService.logout();
        if (mounted) goToLogin(context);
        return;
      }
    }
    goToSession(context, session);
  }

  Future<void> _boot() async {
    if (mounted) setState(() => _error = null);

    final hasToken = widget.checkToken != null
        ? await widget.checkToken!()
        : await () async {
            await ApiClient.instance.loadToken();
            return ApiClient.instance.hasToken;
          }();
    if (!hasToken) {
      if (mounted) goToLogin(context);
      return;
    }

    try {
      final session = await (widget.fetchMe ??
          () => AuthService.me(receiveTimeout: const Duration(seconds: 12)))();
      await _openSession(session);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 401) {
        goToLogin(context);
        return;
      }
      final cached = await (widget.loadCachedSession ??
          AuthService.loadCachedSession)();
      if (cached != null && mounted) {
        await _openSession(cached);
        return;
      }
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      final cached = await (widget.loadCachedSession ??
          AuthService.loadCachedSession)();
      if (cached != null && mounted) {
        await _openSession(cached);
        return;
      }
      if (!mounted) return;
      setState(() => _error = 'Could not connect to server. Please try again.');
    }
  }

  Future<void> _goLogin() async {
    await ApiClient.instance.clearToken();
    if (mounted) goToLogin(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandLogo(),
              const SizedBox(height: 28),
              if (_error == null)
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else ...[
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.dangerText),
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: _boot, child: const Text('Retry')),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _goLogin,
                  child: const Text('Go to Login'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
