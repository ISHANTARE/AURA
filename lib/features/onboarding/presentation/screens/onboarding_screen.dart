import 'package:aura/core/config/ai_providers.dart';
import 'package:aura/core/security/secret_store.dart';
import 'package:aura/core/services/permission_rationale_service.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import 'package:aura/core/constants/colors.dart';
import 'package:aura/core/constants/spacing.dart';
import 'package:aura/core/constants/typography.dart';
import 'package:aura/core/providers/providers.dart';
import 'package:aura/core/router/app_router.dart';
import 'package:aura/features/settings/presentation/screens/privacy_policy_screen.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _apiKeyController = TextEditingController();
  String? _nameError;
  int _currentPage = 0;

  // Selected workspaces for Screen 3
  final Set<String> _selectedWorkspaces = {'Personal', 'Work'};

  @override
  void dispose() {
    _pageController.dispose();
    _nameController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  bool get _isNameValid {
    final name = _nameController.text.trim();
    return name.length >= 2 && name.toLowerCase() != 'your name';
  }

  Future<void> _completeOnboarding() async {
    final name = _nameController.text.trim();
    if (_isNameValid) { await ref.read(userNameProvider.notifier).setName(name); }
    final key = _apiKeyController.text.trim();
    if (key.isNotEmpty) { await const SecretStore().writeApiKey(AiProvider.gemini.baseUrl, key); }

    // Persist selected workspaces into SQLite so they appear in the Workspaces tab.
    if (_selectedWorkspaces.isNotEmpty) {
      const uuid = Uuid();
      final workspaceDao = ref.read(workspaceDaoProvider);
      final now = DateTime.now().millisecondsSinceEpoch;
      // Colour palette cycled for visual variety
      const colours = ['#C8FF00', '#00D4FF', '#FF6B6B', '#A78BFA', '#34D399', '#FBBF24'];
      int colourIdx = 0;
      for (final wsName in _selectedWorkspaces) {
        try {
          await workspaceDao.insertWorkspace(
            WorkspacesCompanion.insert(
              id: uuid.v4(),
              name: wsName,
              colorHex: Value(colours[colourIdx % colours.length]),
              iconKey: const Value('folder'),
              createdAt: now,
              updatedAt: now,
            ),
          );
          colourIdx++;
        } catch (e) {
          // IDs are fresh UUIDs, so this can only be a real DB failure â€”
          // log it instead of pretending duplicates were skipped.
          debugPrint('Onboarding: workspace "$wsName" insert failed: $e');
        }
      }
    }

    // Gate lives in Riverpod so Reset App Data can invalidate it later.
    await ref.read(onboardingGateProvider.notifier).complete();
    if (mounted) context.go(Routes.home);
  }

  void _nextPage() {
    if (_currentPage == 0) {
      final name = _nameController.text.trim();
      if (!_isNameValid) {
        setState(() => _nameError =
            name.isEmpty ? 'Please enter your name to continue' : 'Please enter a real name (not a placeholder)');
        return;
      }
      setState(() => _nameError = null);
      ref.read(userNameProvider.notifier).setName(name);
    }
    if (_currentPage < 3) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      _completeOnboarding();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuraColors.bgBase,
      body: SafeArea(
        child: Column(
          children: [
            // Top Bar with Skip
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Dot Indicators
                  Row(
                    children: List.generate(5, (index) {
                      final isSelected = _currentPage == index;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.only(right: 8),
                        width: isSelected ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          color: isSelected
                              ? Theme.of(context).colorScheme.primary
                              : AuraColors.borderMuted,
                        ),
                      );
                    }),
                  ),
                  TextButton(
                    onPressed: _completeOnboarding,
                    child: Text('Skip →', style: AuraTypography.bodySmall),
                  ),
                ],
              ),
            ),

            // PageView Content
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (idx) => setState(() => _currentPage = idx),
                children: [
                  _buildWelcomeSlide(),
                  _buildPermissionsSlide(),
                    _buildAiSetupSlide(),
                    _buildWorkspacesSlide(),
                  _buildTryItNowSlide(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Slide 1: Welcome
  Widget _buildWelcomeSlide() {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(AuraSpacing.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
                    blurRadius: 32,
                    spreadRadius: 8,
                  ),
                ],
              ),
              child: Center(
                child: Text('A', style: AuraTypography.orbLabel.copyWith(fontSize: 28, color: Colors.white)),
              ),
            ),
            const SizedBox(height: AuraSpacing.xl),
            Text('AURA', style: AuraTypography.display),
            const SizedBox(height: AuraSpacing.sm),
            Text('AI-Unified Reality Assistant', style: AuraTypography.body),
            const SizedBox(height: AuraSpacing.lg),
            Text(
              'One tap. You speak.\nLife organizes itself.',
              textAlign: TextAlign.center,
              style: AuraTypography.sectionHeader,
            ),
            const SizedBox(height: AuraSpacing.xl),

            // Name Input Field
            Container(
              padding: const EdgeInsets.all(AuraSpacing.md),
              decoration: BoxDecoration(
                color: AuraColors.bgCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AuraColors.border, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'What should AURA call you?',
                    style: AuraTypography.label.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _nameController,
                    style: AuraTypography.cardTitle,
                    decoration: InputDecoration(
                      hintText: 'Enter your name',
                      hintStyle: AuraTypography.body,
                      errorText: _nameError,
                      filled: true,
                      fillColor: AuraColors.bgElevated,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: AuraColors.border),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AuraSpacing.xl),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _nextPage,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(
                  'GET STARTED →',
                  style: AuraTypography.buttonText.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Slide 2: Permissions
  Widget _buildPermissionsSlide() {
    return Padding(
      padding: const EdgeInsets.all(AuraSpacing.xl),
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(LucideIcons.shieldCheck, size: 48, color: AuraColors.accentBlue),
            const SizedBox(height: 16),
            Text('Permissions for AURA', style: AuraTypography.display.copyWith(fontSize: 26)),
            const SizedBox(height: 8),
            Text(
              'AURA works as a voice assistant. To unlock its full power, please grant permissions below.',
              style: AuraTypography.bodySmall,
            ),
            const SizedBox(height: 24),

            _PermissionItem(
              icon: LucideIcons.layers,
              title: 'Floating Orb Overlay',
              desc: 'Allows the AURA orb to float above all apps.',
              onRequest: () async {
                await PermissionRationaleService.requestOverlayWithRationale(context);
              },
            ),
            const SizedBox(height: 16),
            _PermissionItem(
              icon: LucideIcons.mic,
              title: 'Microphone Access',
              desc: 'Required for real-time voice capture.',
              onRequest: () async {
                await PermissionRationaleService.requestMicrophoneWithRationale(context);
              },
            ),
            const SizedBox(height: 16),
            _PermissionItem(
              icon: LucideIcons.bell,
              title: 'Notifications',
              desc: 'Ensures deadlines and reminders reach you.',
              onRequest: () async {
                await PermissionRationaleService.requestNotificationWithRationale(context);
              },
            ),
            const SizedBox(height: 16),
            _PermissionItem(
              icon: LucideIcons.alarmClock,
              title: 'Alarms & Exact Reminders',
              desc: 'Lets AURA wake you and alert you at the exact minute.',
              onRequest: () async {
                await Permission.scheduleExactAlarm.request();
              },
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => PrivacyPolicyScreen.open(context),
              child: const Text('Privacy policy'),
            ),
            const SizedBox(height: 12),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _nextPage,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(
                  'CONTINUE →',
                  style: AuraTypography.buttonText.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Slide 3: First Workspaces
    // Slide: AI Engine Setup (UX-02)
  Widget _buildAiSetupSlide() {
    return Padding(
      padding: const EdgeInsets.all(AuraSpacing.xl),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(LucideIcons.sparkles, size: 48, color: AuraColors.accentOrange),
            const SizedBox(height: 16),
            Text('Connect AI Engine', style: AuraTypography.display.copyWith(fontSize: 26)),
            const SizedBox(height: 8),
            Text(
              'AURA can use Google Gemini to turn what you say into tasks, deadlines, and reminders.',
              style: AuraTypography.bodySmall,
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _apiKeyController,
              decoration: InputDecoration(
                labelText: 'Gemini API Key (Optional)',
                hintText: 'AIzaSy...',
                prefixIcon: const Icon(LucideIcons.key),
                filled: true,
                fillColor: AuraColors.bgCard,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AuraColors.accentOrange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AuraColors.accentOrange.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.alertCircle, size: 20, color: AuraColors.accentOrange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'If skipped, voice capture operates in offline rule-based mode. You can set this later in Settings.',
                      style: AuraTypography.bodySmall.copyWith(color: AuraColors.accentOrange),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorkspacesSlide() {
    const suggestions = ['Personal', 'Work', 'Health', 'Finance', 'Projects', 'Studies'];

    return Padding(
      padding: const EdgeInsets.all(AuraSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('What are you working on?', style: AuraTypography.display.copyWith(fontSize: 24)),
          const SizedBox(height: 8),
          Text(
            'Select your initial workspaces. You can add or rename more anytime.',
            style: AuraTypography.bodySmall,
          ),
          const SizedBox(height: 24),

          Wrap(
            spacing: 10,
            runSpacing: 12,
            children: suggestions.map((ws) {
              final isSelected = _selectedWorkspaces.contains(ws);
              return GestureDetector(
                onTap: () {
                  setState(() {
                    if (isSelected) {
                      _selectedWorkspaces.remove(ws);
                    } else {
                      _selectedWorkspaces.add(ws);
                    }
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Theme.of(context).colorScheme.primary
                        : AuraColors.cardOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? Theme.of(context).colorScheme.primary
                          : AuraColors.borderOf(context),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    ws,
                    style: AuraTypography.badgeText.copyWith(
                      color: isSelected ? Colors.white : AuraColors.textPrimaryOf(context),
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const Spacer(),

          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _selectedWorkspaces.isNotEmpty ? _nextPage : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Text(
                'CONTINUE →',
                style: AuraTypography.buttonText.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Slide 4: Try It Now
  Widget _buildTryItNowSlide() {
    return Padding(
      padding: const EdgeInsets.all(AuraSpacing.xl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('You\'re all set.', style: AuraTypography.display),
          const SizedBox(height: 8),
          Text(
            'Try AURA now by tapping the orb below and speaking your first thought.',
            textAlign: TextAlign.center,
            style: AuraTypography.bodySmall,
          ),
          const SizedBox(height: 32),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AuraColors.bgCard,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AuraColors.border, width: 1),
              boxShadow: const [
                BoxShadow(color: AuraColors.shadow, blurRadius: 10, offset: Offset(0, 3)),
              ],
            ),
            child: Text(
              '"ML assignment due Friday 11:59 PM, remind me 1 day before."',
              textAlign: TextAlign.center,
              style: AuraTypography.bodyMedium.copyWith(fontStyle: FontStyle.italic),
            ),
          ),
          const SizedBox(height: 40),

          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
                  blurRadius: 28,
                  spreadRadius: 6,
                ),
              ],
            ),
            child: Center(
              child: Text('A', style: AuraTypography.orbLabel.copyWith(fontSize: 26, color: Colors.white)),
            ),
          ),
          const SizedBox(height: 12),
          Text('Tap orb to speak', style: AuraTypography.bodySmall),

          const Spacer(),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _completeOnboarding,
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Text(
                'OPEN AURA →',
                style: AuraTypography.buttonText.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String desc;
  final VoidCallback onRequest;

  const _PermissionItem({
    required this.icon,
    required this.title,
    required this.desc,
    required this.onRequest,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AuraColors.bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AuraColors.border, width: 1),
      ),
      child: Row(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AuraTypography.cardTitle),
                Text(desc, style: AuraTypography.bodySmall),
              ],
            ),
          ),
          OutlinedButton(
            onPressed: onRequest,
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: Theme.of(context).colorScheme.primary),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: Text(
              'GRANT',
              style: AuraTypography.badgeText.copyWith(
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
