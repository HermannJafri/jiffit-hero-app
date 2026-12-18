import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/app_language.dart';
import '../../../core/theme.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/hero_stats_provider.dart';
import '../../../core/api_error.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _uploadingPhoto = false;

  /// The profile photo, straight from the camera.
  ///
  /// A hero's photo is shown to the customer whose door they are about to
  /// knock on, which only means anything if it is a picture of the person who
  /// will be standing there. Taking it here rather than picking one leaves
  /// nothing to choose from.
  Future<void> _changeProfilePicture() async {
    final l10n = context.l10n;
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (file == null || !mounted) return;

    setState(() => _uploadingPhoto = true);
    try {
      final bytes = await file.readAsBytes();
      final formData = FormData.fromMap({
        'photo': MultipartFile.fromBytes(
          bytes,
          filename: file.name.isEmpty ? 'photo.jpg' : file.name,
          contentType: DioMediaType('image', 'jpeg'),
        ),
      });
      await dio.post(APIEndpoints.profilePicture, data: formData);
      await ref.read(authProvider.notifier).refreshHero();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.text('Profile photo updated!')),
            backgroundColor: context.jf.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(apiErrorMessage(e, fallback: l10n.text('Upload failed'))),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _logout() async {
    final l10n = context.l10n;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.text('Logout')),
        content: Text(l10n.text('Are you sure you want to logout?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.text('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              l10n.text('Logout'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      await ref.read(authProvider.notifier).logout();
      if (mounted) context.go('/welcome');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hero = ref.watch(authProvider).hero;

    // Profile (earnings, personal details, leaves, help, etc.) is always
    // reachable, online or not — only the "Go Online" toggle on Home is
    // shift-locked. A hero outside their shift still needs to see their
    // earnings and reach support.
    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new,
            size: 20,
            color: context.jf.textPrimary,
          ),
          onPressed: () => context.pop(),
        ),
        title: Text(
          l10n.text('Profile'),
          style: TextStyle(
            color: context.jf.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: context.jf.divider),
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Profile card ──────────────────────────────────────────────
            Container(
              color: context.jf.surface,
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(
                children: [
                  Row(
                    children: [
                      GestureDetector(
                        onTap: _changeProfilePicture,
                        child: Stack(
                          children: [
                            CircleAvatar(
                              radius: 36,
                              backgroundColor: context.jf.brand.withAlpha(30),
                              child: _uploadingPhoto
                                  ? SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        color: context.jf.brand,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : hero?.profilePhotoUrl != null
                                  ? ClipOval(
                                      child: CachedNetworkImage(
                                        imageUrl: hero!.profilePhotoUrl!,
                                        width: 72,
                                        height: 72,
                                        fit: BoxFit.cover,
                                        errorWidget: (_, __, ___) => Icon(
                                          Icons.person,
                                          size: 40,
                                          color: context.jf.brand,
                                        ),
                                      ),
                                    )
                                  : Icon(
                                      Icons.person,
                                      size: 40,
                                      color: context.jf.brand,
                                    ),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: context.jf.brandFill,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.camera_alt,
                                  size: 13,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hero?.name ?? l10n.text('Hero'),
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: context.jf.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            if (hero != null && hero.jobRoles.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: context.jf.brand.withAlpha(20),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  hero.jobRoles.map((r) => r.name).join(', '),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.jf.brand,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Icon(
                                  Icons.star,
                                  size: 14,
                                  color: Color(0xFFF59E0B),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  l10n.text('4.9 Rating'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.jf.textSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Stats row
                  Consumer(
                    builder: (_, statsRef, _) {
                      final stats = statsRef.watch(heroStatsProvider);
                      final completed = stats.maybeWhen(
                        data: (s) => s.completedOrders,
                        orElse: () => 0,
                      );
                      final onTime = stats.maybeWhen(
                        data: (s) => s.onTimePct,
                        orElse: () => null,
                      );
                      return Row(
                        children: [
                          _StatBox(
                            icon: Icons.shopping_bag_outlined,
                            label: l10n.text('Completed Orders'),
                            value: '$completed',
                            iconColor: context.jf.brand,
                          ),
                          const SizedBox(width: 12),
                          _StatBox(
                            icon: Icons.check_circle_outline,
                            label: l10n.text('On-Time Completed'),
                            // A dash, not 0%: see HeroStats.onTimePct.
                            value: onTime == null ? '—' : '$onTime%',
                            iconColor: context.jf.success,
                          ),
                        ],
                      );
                    },
                  ),

                  const SizedBox(height: 16),

                  // Share buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final name = hero?.name ?? 'Hero Partner';
                            final role =
                                (hero != null && hero.jobRoles.isNotEmpty)
                                    ? hero.jobRoles.map((r) => r.name).join(', ')
                                    : 'Service Professional';
                            final text = Uri.encodeComponent(
                              '👋 Hi! I\'m $name, a $role at Jiffit.\n📲 Book me: https://jiffit.in',
                            );
                            final url = Uri.parse('https://wa.me/?text=$text');
                            if (await canLaunchUrl(url)) {
                              launchUrl(
                                url,
                                mode: LaunchMode.externalApplication,
                              );
                            }
                          },
                          icon: const Icon(Icons.share, size: 16),
                          label: Text(context.l10n.text('Share on WhatsApp')),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: context.jf.brand,
                            side: BorderSide(color: context.jf.divider),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            final name = hero?.name ?? 'Hero Partner';
                            final role =
                                (hero != null && hero.jobRoles.isNotEmpty)
                                    ? hero.jobRoles.map((r) => r.name).join(', ')
                                    : 'Service Professional';
                            Share.share(
                              '👋 Hi! I\'m $name, a $role at Jiffit.\n📲 Book me: https://jiffit.in',
                              subject: 'Book $name on Jiffit',
                            );
                          },
                          icon: const Icon(Icons.ios_share, size: 16),
                          label: Text(context.l10n.text('Share')),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: context.jf.brand,
                            side: BorderSide(color: context.jf.divider),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 8),

            // ── Quick Actions ─────────────────────────────────────────────
            _Section(
              title: l10n.text('Quick Actions'),
              items: [
                _MenuItem(
                  icon: Icons.work_outline,
                  label: l10n.text('My Bookings'),
                  onTap: () => context.push('/bookings'),
                ),
                _MenuItem(
                  icon: Icons.badge_outlined,
                  label: l10n.text('Share Visit Card'),
                  onTap: () => context.push('/profile/visit-card'),
                ),
                _MenuItem(
                  icon: Icons.coffee_outlined,
                  label: l10n.text('Take a Break'),
                  onTap: () => context.push('/break'),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // ── Account ───────────────────────────────────────────────────
            _Section(
              title: l10n.text('Account'),
              items: [
                _MenuItem(
                  icon: Icons.history,
                  label: l10n.text('Work History'),
                  onTap: () => context.push('/profile/work-history'),
                ),
                _MenuItem(
                  icon: Icons.group_outlined,
                  label: l10n.text('My Team'),
                  onTap: () => context.push('/team'),
                ),
                _MenuItem(
                  icon: Icons.event_available_outlined,
                  label: l10n.text('Holiday Calendar'),
                  onTap: () => context.push('/holidays'),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // ── Learning & Growth ─────────────────────────────────────────
            _Section(
              title: l10n.text('Learning & Growth'),
              items: [
                _MenuItem(
                  icon: Icons.school_outlined,
                  label: l10n.text('Training Modules'),
                  onTap: () => context.push('/profile/training'),
                ),
                _MenuItem(
                  icon: Icons.workspace_premium_outlined,
                  label: l10n.text('Certificates'),
                  onTap: () => context.push('/profile/certificates'),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // ── Financial & Documents ─────────────────────────────────────
            _Section(
              title: l10n.text('Financial & Documents'),
              items: [
                _MenuItem(
                  icon: Icons.storefront_outlined,
                  label: l10n.text('Jiffit Shop'),
                  onTap: () => context.push('/shop'),
                ),
                _MenuItem(
                  icon: Icons.account_balance_wallet_outlined,
                  label: l10n.text('Personal & Financial Details'),
                  onTap: () => context.push('/profile/personal-financial'),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // ── Referral ───────────────────────────────────────────────────
            _Section(
              title: l10n.text('Referral'),
              items: [
                _MenuItem(
                  icon: Icons.card_giftcard_outlined,
                  label: l10n.text('Share & Earn'),
                  onTap: () => context.push('/share-earn'),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // ── Settings ──────────────────────────────────────────────────
            Container(
              color: context.jf.surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
                    child: Text(
                      l10n.text('Setting'),
                      style: TextStyle(
                        fontSize: 12,
                        color: context.jf.textSecondary,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  _MenuItem(
                    icon: Icons.language,
                    label: l10n.text('Language Settings'),
                    onTap: () => context.push('/profile/language'),
                  ),
                  _MenuItem(
                    icon: Icons.help_outline,
                    label: l10n.text('Help & FAQs'),
                    onTap: () => context.push('/profile/help'),
                  ),
                  _MenuItem(
                    icon: Icons.delete_outline,
                    label: l10n.text('Delete Account'),
                    onTap: () => context.push('/profile/delete-account'),
                    labelColor: context.jf.danger,
                    iconColor: context.jf.danger,
                  ),
                  _MenuItem(
                    icon: Icons.logout,
                    label: l10n.text('Logout'),
                    onTap: _logout,
                  ),
                  _MenuItem(
                    icon: Icons.description_outlined,
                    label: l10n.text('Terms & Conditions'),
                    onTap: () => context.push('/terms'),
                  ),
                  _MenuItem(
                    icon: Icons.privacy_tip_outlined,
                    label: l10n.text('Privacy Policy'),
                    onTap: () => context.push('/privacy'),
                  ),
                  _MenuItem(
                    icon: Icons.info_outline,
                    label: l10n.text('About Jiffit'),
                    onTap: () => context.push('/about'),
                  ),
                ],
              ),
            ),

            // ── Version ───────────────────────────────────────────────────
            Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(context.l10n.text('version 1.0.0'),
                  style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Reusable widgets ──────────────────────────────────────────────────────────

class _StatBox extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color iconColor;

  const _StatBox({
    required this.icon,
    required this.label,
    required this.value,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border.all(color: context.jf.divider),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: context.jf.textPrimary,
                  ),
                ),
                Text(
                  context.l10n.text(label),
                  style: TextStyle(fontSize: 10, color: context.jf.textSecondary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> items;

  const _Section({required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: context.jf.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(
              context.l10n.text(title),
              style: TextStyle(
                fontSize: 12,
                color: context.jf.textSecondary,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
            ),
          ),
          ...items,
        ],
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? labelColor;
  final Color? iconColor;

  const _MenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.labelColor,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: iconColor ?? context.jf.textSecondary),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                context.l10n.text(label),
                style: TextStyle(
                  fontSize: 14,
                  color: labelColor ?? context.jf.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 20,
              color: labelColor ?? context.jf.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
