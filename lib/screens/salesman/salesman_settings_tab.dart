import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/models.dart';
import '../../core/profile_service.dart';
import '../../core/router.dart';
import '../../widgets/app_widgets.dart';
import '../change_password_screen.dart';
import '../dispatch_screen.dart';
import '../distributor/distributor_profile_widgets.dart';
import '../invoices_screen.dart';
import '../notifications_screen.dart';
import '../orderbox_screen.dart';
import '../profile_screen.dart';
import '../support_tickets_screen.dart';
import 'salesman_assign_task_screen.dart';
import 'salesman_collections_screen.dart';
import 'salesman_orders_screen.dart';
import 'salesman_place_order_screen.dart';
import 'salesman_portfolio_screen.dart';
import 'salesman_retailer_info_screen.dart';
import 'salesman_service.dart';

/// Salesman Settings tab: profile card on top, work & account shortcuts,
/// then Logout (same look & feel as DistributorSettingsTab).
class SalesmanSettingsTab extends StatefulWidget {
  final Session session;
  final VoidCallback onOpenDsr;
  final VoidCallback onOpenSchemes;

  const SalesmanSettingsTab({
    super.key,
    required this.session,
    required this.onOpenDsr,
    required this.onOpenSchemes,
  });

  @override
  State<SalesmanSettingsTab> createState() => _SalesmanSettingsTabState();
}

class _SalesmanSettingsTabState extends State<SalesmanSettingsTab> {
  ProfileData? _profile;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final p = await ProfileService.get();
      if (!mounted) return;
      setState(() => _profile = p);
    } catch (_) {
      // Falls back to session user info
    }
  }

  void _push(Widget screen) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _openProfile() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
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
        24 + kBottomNavSpace + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        _profileCard(),
        SizedBox(height: context.fit(20)),
        _Section(
          title: 'Field & Sales',
          children: [
            _Tile(
              Icons.directions_walk_rounded,
              'DSR & Assigned Outlets',
              widget.onOpenDsr,
            ),
            _Tile(
              Icons.event_available_outlined,
              'Assign Tasks',
              () => _push(SalesmanAssignTaskScreen(session: widget.session)),
            ),
            _Tile(
              Icons.storefront_outlined,
              'Retailers & Outlets Portfolio',
              () => _push(SalesmanPortfolioScreen(session: widget.session)),
            ),
            _Tile(
              Icons.badge_outlined,
              'Salesman Details',
              () => _push(SalesmanRetailerInfoScreen(session: widget.session)),
            ),
            _Tile(
              Icons.local_offer_outlined,
              'Active Schemes',
              widget.onOpenSchemes,
            ),
            _Tile(
              Icons.add_shopping_cart_rounded,
              'Place Orders',
              () => _push(SalesmanPlaceOrderScreen(session: widget.session)),
            ),
            _Tile(
              Icons.mic_none_rounded,
              'Voice Order',
              () => _push(const OrderboxScreen.salesman()),
            ),
            _Tile(
              Icons.receipt_long_outlined,
              'Approved Orders',
              () => _push(SalesmanOrdersScreen(session: widget.session)),
            ),
            _Tile(
              Icons.local_shipping_outlined,
              'Dispatch',
              () => _push(
                const DispatchScreen(
                  fetchDispatch: SalesmanService.getDispatchHistory,
                  allowMarkReceived: false,
                ),
              ),
            ),
            _Tile(
              Icons.description_outlined,
              'Invoices',
              () => _push(
                const InvoicesScreen(
                  fetchInvoices: SalesmanService.getInvoices,
                ),
              ),
            ),
            _Tile(
              Icons.credit_card_outlined,
              'Collections',
              () => _push(SalesmanCollectionsScreen(session: widget.session)),
            ),
          ],
        ),
        SizedBox(height: context.fit(20)),
        _Section(
          title: 'Account',
          children: [
            _Tile(
              Icons.person_outline_rounded,
              'My Account',
              _openProfile,
            ),
            _Tile(
              Icons.notifications_none_rounded,
              'Notifications',
              () => _push(
                const NotificationsScreen(
                  route: SalesmanService.notificationsRoute,
                ),
              ),
            ),
            _Tile(
              Icons.lock_outline_rounded,
              'Change Password',
              () => _push(const ChangePasswordScreen()),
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
              () => _push(
                const SupportTicketsScreen(
                  fetchTickets: SalesmanService.getSupportTickets,
                  submitTicket: SalesmanService.submitSupportTicket,
                  rateTicket: SalesmanService.rateSupportTicket,
                ),
              ),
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
    final u = widget.session.user;
    final p = _profile;
    final name = (p?.name != null && p!.name!.trim().isNotEmpty)
        ? p.name!.trim()
        : u.displayName;
    final sub = p?.email ?? p?.mobile ?? u.email ?? u.mobile ?? 'View and edit profile';

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          HapticFeedback.selectionClick();
          _openProfile();
        },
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
                if (i > 0)
                  const Divider(
                    height: 1,
                    thickness: 1,
                    indent: 64,
                    endIndent: 14,
                    color: AppColors.border,
                  ),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  final bool showChevron;
  const _Tile(
    this.icon,
    this.label,
    this.onTap, {
    this.danger = false,
    this.showChevron = true,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = danger ? _danger : AppColors.text;
    final chipColor = danger ? _danger : AppColors.blue;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        splashColor: chipColor.withValues(alpha: 0.08),
        highlightColor: chipColor.withValues(alpha: 0.05),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              Container(
                width: context.fit(38),
                height: context.fit(38),
                decoration: BoxDecoration(
                  color: chipColor.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: context.fit(21), color: chipColor),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: context.fit(15.5),
                    fontWeight: FontWeight.w600,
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
