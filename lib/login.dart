import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:jeepnear/services/jeepnear_repository.dart';
import 'package:jeepnear/supabase_config.dart';
import 'package:jeepnear/theme/app_colors.dart';
import 'package:jeepnear/widgets/exhaust_smoke_painter.dart';

enum _AuthFormMode { signIn, registerCommuter, requestDriver }

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.onStartExitAnimation,
    this.onExitAnimationComplete,
  });

  final VoidCallback? onStartExitAnimation;
  final VoidCallback? onExitAnimationComplete;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  // Driver requirement fields
  final _licenseController = TextEditingController();
  final _franchiseController = TextEditingController();
  final _plateController = TextEditingController();
  final _bodyController = TextEditingController();
  final _operatorController = TextEditingController();
  String? _selectedRouteId;

  _AuthFormMode _mode = _AuthFormMode.signIn;
  bool _obscurePassword = true;
  bool _acceptedTerms = false;
  bool _showBannerText = false;
  bool _showLoginCard = false;
  bool _isExiting = false;
  late final AnimationController _arriveController;
  late final AnimationController _exitController;
  Timer? _cardRevealTimer;
  String _errorMessage = '';
  String _successMessage = '';

  @override
  void initState() {
    super.initState();
    _arriveController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );
    _exitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _arriveController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _showBannerText = true);
        _cardRevealTimer?.cancel();
        _cardRevealTimer = Timer(const Duration(milliseconds: 350), () {
          if (mounted) {
            setState(() => _showLoginCard = true);
          }
        });
      }
    });
    _exitController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        widget.onExitAnimationComplete?.call();
      }
    });
    _arriveController.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await JeepNearRepository.instance.ensureRoutesLoaded();
      if (!mounted) return;
      final routes = JeepNearRepository.instance.routes;
      if (_selectedRouteId == null && routes.isNotEmpty) {
        setState(() => _selectedRouteId = routes.first.id);
      }
    });
  }

  @override
  void dispose() {
    _cardRevealTimer?.cancel();
    _arriveController.dispose();
    _exitController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _licenseController.dispose();
    _franchiseController.dispose();
    _plateController.dispose();
    _bodyController.dispose();
    _operatorController.dispose();
    super.dispose();
  }

  void _playExitAndComplete() {
    if (!mounted || _isExiting) return;
    setState(() => _isExiting = true);
    _arriveController.stop();
    _exitController.forward(from: 0);
  }

  void _signInDemo(String role) {
    if (_isExiting) return;
    widget.onStartExitAnimation?.call();
    JeepNearRepository.instance.signInDemoRole(role);
    _playExitAndComplete();
  }

  Future<void> _submit() async {
    if (_isExiting) return;
    final repo = JeepNearRepository.instance;
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    setState(() {
      _errorMessage = '';
      _successMessage = '';
    });

    if (_mode != _AuthFormMode.signIn && !_acceptedTerms) {
      setState(
        () => _errorMessage =
            'Please agree to the Terms & Conditions and Privacy Policy to continue.',
      );
      return;
    }

    if (_mode == _AuthFormMode.requestDriver) {
      if (_nameController.text.trim().isEmpty ||
          email.isEmpty ||
          _phoneController.text.trim().isEmpty ||
          _licenseController.text.trim().isEmpty ||
          _franchiseController.text.trim().isEmpty ||
          _plateController.text.trim().isEmpty ||
          _bodyController.text.trim().isEmpty) {
        setState(
          () => _errorMessage =
              'Please complete all required driver verification fields.',
        );
        return;
      }

      final err = await repo.submitDriverApplication(
        fullName: _nameController.text,
        email: email,
        phone: _phoneController.text,
        licenseNumber: _licenseController.text,
        franchiseNumber: _franchiseController.text,
        plateNumber: _plateController.text,
        bodyNumber: _bodyController.text,
        operatorName: _operatorController.text,
        routeId: _selectedRouteId,
      );

      if (!mounted) return;
      if (err != null) {
        setState(() => _errorMessage = err);
      } else {
        setState(() {
          _mode = _AuthFormMode.signIn;
          _successMessage =
              'Driver application submitted! An Administrator will verify your LTO License and LTFRB Franchise before activating your account.';
        });
      }
      return;
    }

    if (email.isEmpty || password.isEmpty) {
      setState(() => _errorMessage = 'Please enter your email and password.');
      return;
    }
    if (_mode == _AuthFormMode.registerCommuter &&
        _nameController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Please enter your full name.');
      return;
    }

    widget.onStartExitAnimation?.call();
    String? err;
    try {
      err = _mode == _AuthFormMode.registerCommuter
          ? await repo.registerCommuter(
              fullName: _nameController.text,
              email: email,
              password: password,
              phone: _phoneController.text,
            )
          : await repo.signIn(email: email, password: password);
    } catch (e) {
      err = e.toString();
    }

    if (!mounted) return;
    if (err != null) {
      widget.onExitAnimationComplete?.call();
      setState(() => _errorMessage = err!);
    } else {
      _playExitAndComplete();
    }
  }

  void _switchMode(_AuthFormMode next) {
    setState(() {
      _mode = next;
      _acceptedTerms = false;
      _errorMessage = '';
      _successMessage = '';
    });
  }

  void _showTermsDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Terms & Conditions & Privacy Notice'),
        content: const SingleChildScrollView(
          child: Text(
            '1. Data Privacy (RA 10173):\n'
            'JeepNear collects your name, email, mobile number, and live GPS location solely to display nearby jeepneys, broadcast commuter waiting signals, and coordinate Bacolod–Talisay–Silay transit monitoring.\n\n'
            '2. Driver Verification:\n'
            'Driver applicants submit their LTO Driver’s License No., LTFRB Franchise/CPC No., and Jeepney Plate/Body numbers for Administrator verification prior to account activation.\n\n'
            '3. Location & ETA Disclaimer:\n'
            'Arrival times and seat availability are real-time estimates provided for commuter convenience. JeepNear is a monitoring platform and not a transport operator.\n\n'
            '4. Acceptable Use:\n'
            'False waiting signals, impersonation, or misuse of driver/commuter accounts may result in account deactivation by the Administrator.',
            style: TextStyle(fontSize: 13, height: 1.45),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              setState(() => _acceptedTerms = true);
              Navigator.of(ctx).pop();
            },
            child: const Text('I Agree'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final repo = JeepNearRepository.instance;

    String title;
    String subtitle;
    String primaryLabel;
    switch (_mode) {
      case _AuthFormMode.registerCommuter:
        title = 'Create Commuter Account';
        subtitle = 'Register as a commuter to locate nearby jeepneys.';
        primaryLabel = 'Create Commuter Account';
        break;
      case _AuthFormMode.requestDriver:
        title = 'Request Driver Account';
        subtitle =
            'Submit your jeepney & license requirements for Administrator approval.';
        primaryLabel = 'Submit Driver Request';
        break;
      case _AuthFormMode.signIn:
        title = 'Sign In to JeepNear';
        subtitle = 'Drivers and Commuters use their registered account.';
        primaryLabel = 'Sign In';
        break;
    }

    final screenWidth = MediaQuery.sizeOf(context).width;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1D64E8), AppColors.primaryDark],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        children: [
                          AnimatedBuilder(
                            animation: Listenable.merge([
                              _arriveController,
                              _exitController,
                            ]),
                            builder: (context, child) {
                              double dx;
                              double dy;
                              double smokeProgress = 0;
                              double smokeIntensity = 0;
                              bool smokeRepeat = false;
                              if (_isExiting) {
                                final tExit = Curves.easeInCubic.transform(
                                  _exitController.value,
                                );
                                dx = tExit * (screenWidth * 0.5 + 120.0);
                                dy =
                                    math.sin(
                                      _exitController.value * 10 * math.pi,
                                    ) *
                                    2.2;
                                smokeProgress = _exitController.value;
                                smokeIntensity = 1.0;
                                smokeRepeat = false;
                              } else {
                                final tArrive = Curves.easeOutCubic.transform(
                                  _arriveController.value,
                                );
                                dx =
                                    (1.0 - tArrive) *
                                    -(screenWidth * 0.5 + 90.0);
                                dy =
                                    (1.0 - tArrive) *
                                    math.sin(
                                      _arriveController.value * 24 * math.pi,
                                    ) *
                                    2.0;
                                if (_arriveController.value < 1.0) {
                                  smokeProgress = _arriveController.value * 5.0;
                                  smokeIntensity =
                                      ((1.0 - _arriveController.value) / 0.15)
                                          .clamp(0.0, 1.0);
                                  smokeRepeat = true;
                                }
                              }
                              return Transform.translate(
                                offset: Offset(dx, dy),
                                child: Stack(
                                  alignment: Alignment.center,
                                  clipBehavior: Clip.none,
                                  children: [
                                    if (smokeIntensity > 0)
                                      Positioned(
                                        left: -26,
                                        bottom: 6,
                                        child: CustomPaint(
                                          size: const Size(76, 48),
                                          painter: ExhaustSmokePainter(
                                            progress: smokeProgress,
                                            intensity: smokeIntensity,
                                            repeat: smokeRepeat,
                                          ),
                                        ),
                                      ),
                                    child!,
                                  ],
                                ),
                              );
                            },
                            child: Image.asset(
                              'assets/images/jeepney_icon.png',
                              width: 118,
                              height: 58,
                              fit: BoxFit.contain,
                            ),
                          ),
                          const SizedBox(height: 12),
                          AnimatedOpacity(
                            opacity: _showBannerText ? 1.0 : 0.0,
                            duration: const Duration(milliseconds: 350),
                            child: Column(
                              children: [
                                RichText(
                                  text: const TextSpan(
                                    style: TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.3,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: 'Jeep',
                                        style: TextStyle(color: Colors.white),
                                      ),
                                      TextSpan(
                                        text: 'Near',
                                        style:
                                            TextStyle(color: Color(0xFFFACC15)),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Bacolod City Real-Time Jeepney Monitor',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    IgnorePointer(
                      ignoring: !_showLoginCard,
                      child: AnimatedOpacity(
                        opacity: _showLoginCard ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 450),
                        curve: Curves.easeOut,
                        child: AnimatedSlide(
                          offset: _showLoginCard
                              ? Offset.zero
                              : const Offset(0, 0.06),
                          duration: const Duration(milliseconds: 450),
                          curve: Curves.easeOutCubic,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: AppColors.card(context: context, radius: 20),
                    child: ListenableBuilder(
                      listenable: repo,
                      builder: (context, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              color: c.text,
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            subtitle,
                            style: TextStyle(color: c.textMuted, fontSize: 13),
                          ),
                          const SizedBox(height: 18),
                          if (_mode != _AuthFormMode.signIn) ...[
                            TextField(
                              controller: _nameController,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Full Name *',
                                prefixIcon: Icon(Icons.person_outline_rounded),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _phoneController,
                              keyboardType: TextInputType.phone,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: _mode == _AuthFormMode.requestDriver
                                    ? 'Mobile Number *'
                                    : 'Mobile Number (optional)',
                                prefixIcon: const Icon(Icons.phone_outlined),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Email Address *',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                          ),
                          if (_mode != _AuthFormMode.requestDriver) ...[
                            const SizedBox(height: 12),
                            TextField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              onSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: 'Password *',
                                prefixIcon:
                                    const Icon(Icons.lock_outline_rounded),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (_mode == _AuthFormMode.requestDriver) ...[
                            const SizedBox(height: 12),
                            TextField(
                              controller: _licenseController,
                              textCapitalization: TextCapitalization.characters,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: "LTO Driver's License No. *",
                                hintText: 'e.g. F02-18-004512',
                                prefixIcon: Icon(Icons.badge_outlined),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _franchiseController,
                              textCapitalization: TextCapitalization.characters,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'LTFRB Franchise / CPC No. *',
                                hintText: 'e.g. VI-2024-00981',
                                prefixIcon: Icon(Icons.verified_outlined),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _plateController,
                                    textCapitalization:
                                        TextCapitalization.characters,
                                    textInputAction: TextInputAction.next,
                                    decoration: const InputDecoration(
                                      labelText: 'Plate No. *',
                                      hintText: 'FWE-412',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _bodyController,
                                    textCapitalization:
                                        TextCapitalization.characters,
                                    textInputAction: TextInputAction.next,
                                    decoration: const InputDecoration(
                                      labelText: 'Body No. *',
                                      hintText: 'JN-101',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _selectedRouteId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Assigned Route *',
                                prefixIcon: Icon(Icons.route_rounded),
                              ),
                              items: [
                                for (final r in repo.routes)
                                  DropdownMenuItem(
                                    value: r.id,
                                    child: Text(
                                      r.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (val) =>
                                  setState(() => _selectedRouteId = val),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _operatorController,
                              textInputAction: TextInputAction.done,
                              decoration: const InputDecoration(
                                labelText: 'Operator / Cooperative Name',
                                prefixIcon:
                                    Icon(Icons.business_center_outlined),
                              ),
                            ),
                          ],
                          if (_mode != _AuthFormMode.signIn) ...[
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Checkbox(
                                  value: _acceptedTerms,
                                  onChanged: (val) => setState(
                                    () => _acceptedTerms = val ?? false,
                                  ),
                                ),
                                Expanded(
                                  child: Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        'I agree to the ',
                                        style: TextStyle(
                                          color: c.textMuted,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      GestureDetector(
                                        onTap: _showTermsDialog,
                                        child: const Text(
                                          'Terms & Conditions and Privacy Policy',
                                          style: TextStyle(
                                            color: AppColors.primary,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            decoration:
                                                TextDecoration.underline,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (_errorMessage.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.danger.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color:
                                      AppColors.danger.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Text(
                                _errorMessage,
                                style: const TextStyle(
                                  color: AppColors.danger,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                          if (_successMessage.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.success.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color:
                                      AppColors.success.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                _successMessage,
                                style: const TextStyle(
                                  color: AppColors.success,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              shape: const StadiumBorder(),
                            ),
                            onPressed: (repo.isLoading || _isExiting)
                                ? null
                                : _submit,
                            child: (repo.isLoading || _isExiting)
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(primaryLabel),
                          ),
                          const SizedBox(height: 14),
                          if (_mode == _AuthFormMode.signIn) ...[
                            Row(
                              children: [
                                Expanded(child: Divider(color: c.border)),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Text(
                                    'or',
                                    style: TextStyle(
                                      color: c.textMuted,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                Expanded(child: Divider(color: c.border)),
                              ],
                            ),
                            const SizedBox(height: 14),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                side: const BorderSide(
                                  color: AppColors.primary,
                                ),
                                minimumSize: const Size(0, 46),
                                shape: const StadiumBorder(),
                              ),
                              onPressed: () =>
                                  _switchMode(_AuthFormMode.registerCommuter),
                              icon: const Icon(Icons.person_add_alt_1_rounded),
                              label: const Text('Create Commuter Account'),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFB45309),
                                side: const BorderSide(
                                  color: Color(0xFFD97706),
                                ),
                                minimumSize: const Size(0, 46),
                                shape: const StadiumBorder(),
                              ),
                              onPressed: () =>
                                  _switchMode(_AuthFormMode.requestDriver),
                              icon: const Icon(Icons.badge_outlined),
                              label: const Text('Request Driver Account'),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '*Subject to admin approval',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: c.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          ] else
                            TextButton(
                              onPressed: () =>
                                  _switchMode(_AuthFormMode.signIn),
                              child: const Text(
                                'Already have an account? Back to Sign In',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (!SupabaseConfig.isConfigured) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: AppColors.card(context: context, radius: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.science_outlined,
                                size: 18,
                                color: AppColors.accent,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Bacolod Pilot Demo Mode',
                                style: TextStyle(
                                  color: c.text,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Test each user role flow immediately:',
                            style: TextStyle(color: c.textMuted, fontSize: 12),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ActionChip(
                                avatar: const Icon(
                                  Icons.person_pin_circle,
                                  size: 18,
                                ),
                                label: const Text('Commuter'),
                                onPressed: _isExiting
                                    ? null
                                    : () => _signInDemo('commuter'),
                              ),
                              ActionChip(
                                avatar: const Icon(
                                  Icons.directions_bus,
                                  size: 18,
                                ),
                                label: const Text('Driver'),
                                onPressed: _isExiting
                                    ? null
                                    : () => _signInDemo('driver'),
                              ),
                              ActionChip(
                                avatar: const Icon(
                                  Icons.admin_panel_settings,
                                  size: 18,
                                ),
                                label: const Text('Admin Notice'),
                                onPressed: _isExiting
                                    ? null
                                    : () => _signInDemo('admin'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  }
}
