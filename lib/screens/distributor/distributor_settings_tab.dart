import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/router.dart';
import '../../widgets/app_widgets.dart';
import '../coming_soon_screen.dart';
import 'distributor_catalog_screen.dart';
import 'distributor_profile_screen.dart';
import 'distributor_profile_widgets.dart';
import 'distributor_received_tab.dart';
import 'distributor_broadcast_report_screen.dart';
import 'manage/create_invoice_screen.dart';
import 'manage/distributor_pending_payments_screen.dart';
import 'manage/distributor_salesmen_screen.dart';
import 'manage/distributor_support_screen.dart';
import 'manage/manage_schemes_screen.dart';
import 'manage/payments_screen.dart';
import 'manage/retailer_form_history_screen.dart';
import 'manage/retailers_screen.dart';
import 'service/distributor_profile_service.dart';

/// Distributor Settings tab: profile card on top, then menus + submenus,
/// then Logout.
class DistributorSettingsTab extends StatefulWidget {
  /// Opens the Dispatch tab of the shell.
  final VoidCallback onOpenDispatch;

  /// Switches shell tab by index (used by screens pushed from here).
  final ValueChanged<int>? onSelectTab;
  const DistributorSettingsTab({
    super.key,
    required this.onOpenDispatch,
    this.onSelectTab,
  });

  @override
  State<DistributorSettingsTab> createState() => _DistributorSettingsTabState();
}

class _DistributorSettingsTabState extends State<DistributorSettingsTab> {
  DistributorProfile? _profile;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final p = await DistributorProfileService.get();
      if (!mounted) return;
      setState(() => _profile = p);
    } catch (_) {
      // card falls back to placeholder text
    }
  }

  void _push(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  void _soon(String title) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ComingSoonScreen(title: title)),
  );

  Future<void> _openProfile() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const DistributorProfileScreen()),
    );
    _loadProfile();
  }

  Future<void> _confirmLogout() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Logout'),
        content: const Text('Do you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: _danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) await logoutAndGoToLogin(context);
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(
        pad,
        4,
        pad,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        _profileCard(),
        SizedBox(height: context.fit(20)),
        _Section(
          title: 'Manage',
          children: [
            _Tile(
              Icons.inventory_2_outlined,
              'Manage Products',
              () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DistributorCatalogScreen(
                    onSelectTab: widget.onSelectTab,
                    navIndex: 4,
                  ),
                ),
              ),
            ),
            _Tile(
              Icons.campaign_outlined,
              'Broadcast Report',
              () => _push(const DistributorBroadcastReportScreen()),
            ),
            _Tile(
              Icons.local_shipping_outlined,
              'Dispatch Orders History',
              () => _push(const DistributorReceivedScreen()),
            ),
            _Group(Icons.group_outlined, 'Manage Users', [
              _Tile(
                Icons.storefront_outlined,
                'Manage Retailer',
                () => _push(const RetailersScreen()),
                sub: true,
              ),
              _Tile(
                Icons.history_rounded,
                'Retailer Form History',
                () => _push(const RetailerFormHistoryScreen()),
                sub: true,
              ),
              _Tile(
                Icons.badge_outlined,
                'Manage Salesman',
                () => _push(const DistributorSalesmenScreen()),
                sub: true,
              ),
            ]),
            _Group(Icons.account_balance_wallet_outlined, 'Manage Payments', [
              _Tile(
                Icons.payments_outlined,
                'Manage Payments',
                () => _push(const PaymentsScreen()),
                sub: true,
              ),
              _Tile(
                Icons.pending_actions_outlined,
                'Pending Payments',
                () => _push(const DistributorPendingPaymentsScreen()),
                sub: true,
              ),
              _Tile(
                Icons.note_add_outlined,
                'Create Invoice',
                () => _push(const CreateInvoiceScreen()),
                sub: true,
              ),
            ]),
            _Tile(
              Icons.local_offer_outlined,
              'Manage Schemes',
              () => _push(const ManageSchemesScreen()),
            ),
          ],
        ),
        SizedBox(height: context.fit(20)),
        _Section(
          title: 'Help',
          children: [
            _Tile(
              Icons.headset_mic_outlined,
              'Support Tickets',
              () => _push(const DistributorSupportScreen()),
            ),
          ],
        ),
        SizedBox(height: context.fit(20)),
        _Section(
          children: [
            _Tile(
              Icons.logout_rounded,
              'Logout',
              _confirmLogout,
              danger: true,
              showChevron: false,
            ),
          ],
        ),
      ],
    );
  }

  Widget _profileCard() {
    final p = _profile;
    final name = p?.displayName ?? 'Your profile';
    final sub = p?.email ?? p?.mobile ?? 'View and edit profile';
    return _Pressable(
      radius: 18,
      onTap: _openProfile,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
          boxShadow: _softShadow,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.blue.withValues(alpha: 0.25),
                  width: 1.5,
                ),
              ),
              child: ProfileAvatar(
                name: name,
                photoUrl: p?.photoUrl,
                radius: context.fit(26),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Column(
                  key: ValueKey('$name|$sub'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: context.fit(17),
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: context.fit(13),
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const Color _danger = Color(0xFFDC3545);

final List<BoxShadow> _softShadow = [
  BoxShadow(
    color: const Color(0xFF1E2A3B).withValues(alpha: 0.05),
    blurRadius: 14,
    offset: const Offset(0, 4),
  ),
];

const Curve _curve = Curves.easeInOutCubic;

// ───────────────────────── press feedback ─────────────────────────

/// Gentle scale-down on press + ripple. Used for the profile card.
class _Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double radius;
  const _Pressable({
    required this.child,
    required this.onTap,
    this.radius = 16,
  });

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _down ? 0.98 : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(widget.radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(widget.radius),
          onHighlightChanged: (v) => setState(() => _down = v),
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap();
          },
          child: widget.child,
        ),
      ),
    );
  }
}

// ───────────────────────── section card ─────────────────────────

class _Section extends StatelessWidget {
  final String? title;
  final List<Widget> children;
  const _Section({this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 8),
            child: Text(
              title!.toUpperCase(),
              style: TextStyle(
                fontSize: context.fit(11.5),
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
                color: AppColors.muted,
              ),
            ),
          ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
            boxShadow: _softShadow,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const _Divider(),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => const Divider(
    height: 1,
    thickness: 1,
    indent: 64,
    endIndent: 14,
    color: AppColors.border,
  );
}

// ───────────────────────── icon chip ─────────────────────────

class _IconChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final bool active;
  final double size;
  const _IconChip(
    this.icon, {
    required this.color,
    this.active = false,
    this.size = 38,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: _curve,
      width: context.fit(size),
      height: context.fit(size),
      decoration: BoxDecoration(
        color: active
            ? color.withValues(alpha: 0.16)
            : color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: context.fit(size * 0.55), color: color),
    );
  }
}

// ───────────────────────── tile ─────────────────────────

class _Tile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool sub;
  final bool danger;
  final bool showChevron;
  const _Tile(
    this.icon,
    this.label,
    this.onTap, {
    this.sub = false,
    this.danger = false,
    this.showChevron = true,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = danger ? _danger : AppColors.text;
    final chipColor = danger ? _danger : AppColors.blue;

    return Material(
      color: sub ? AppColors.bg.withValues(alpha: 0.55) : Colors.transparent,
      child: InkWell(
        splashColor: chipColor.withValues(alpha: 0.08),
        highlightColor: chipColor.withValues(alpha: 0.05),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            sub ? 34 : 14,
            sub ? 11 : 12,
            14,
            sub ? 11 : 12,
          ),
          child: Row(
            children: [
              _IconChip(
                icon,
                color: sub ? AppColors.muted : chipColor,
                size: sub ? 32 : 38,
              ),
              SizedBox(width: sub ? 12 : 14),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: context.fit(sub ? 14.5 : 15.5),
                    fontWeight: sub ? FontWeight.w500 : FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
              if (showChevron)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.muted.withValues(alpha: 0.7),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── expandable group ─────────────────────────

class _Group extends StatefulWidget {
  final IconData icon;
  final String label;
  final List<Widget> children;
  const _Group(this.icon, this.label, this.children);

  @override
  State<_Group> createState() => _GroupState();
}

class _GroupState extends State<_Group> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: _curve,
    reverseCurve: _curve,
  );
  bool _open = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _toggle() {
    HapticFeedback.selectionClick();
    setState(() => _open = !_open);
    _open ? _c.forward() : _c.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: _open
              ? AppColors.blue.withValues(alpha: 0.04)
              : Colors.transparent,
          child: InkWell(
            splashColor: AppColors.blue.withValues(alpha: 0.08),
            highlightColor: AppColors.blue.withValues(alpha: 0.05),
            onTap: _toggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                children: [
                  _IconChip(widget.icon, color: AppColors.blue, active: _open),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: context.fit(15.5),
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  RotationTransition(
                    turns: Tween<double>(begin: 0, end: 0.5).animate(_t),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 22,
                      color: _open ? AppColors.blue : AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ClipRect(
          child: SizeTransition(
            sizeFactor: _t,
            axisAlignment: -1,
            child: FadeTransition(
              opacity: _t,
              child: Column(
                children: [
                  for (final c in widget.children) ...[const _Divider(), c],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
