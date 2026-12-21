import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/models.dart';
import '../../core/profile_service.dart';
import '../../core/router.dart';
import '../../widgets/app_widgets.dart';
import '../change_password_screen.dart';
import '../distributor/distributor_profile_widgets.dart';
import '../notifications_screen.dart';
import '../orderbox_screen.dart';
import '../profile_screen.dart';
import '../salesman/salesman_service.dart';
import '../support_tickets_screen.dart';
import 'leader_assign_task_screen.dart';
import 'leader_live_track_screen.dart';
import 'leader_review_forms_screen.dart';
import 'leader_salesmen_screen.dart';
import 'leader_task_history_screen.dart';
import 'salesman_leader_service.dart';

/// Salesman Leader Settings tab: profile card, team/field shortcuts, account,
/// and Logout (matching SalesmanSettingsTab & DistributorSettingsTab).
class SalesmanLeaderSettingsTab extends StatefulWidget {
  final Session session;
  final VoidCallback onOpenDsr;
  final VoidCallback onOpenSchemes;

  const SalesmanLeaderSettingsTab({
    super.key,
    required this.session,
    required this.onOpenDsr,
    required this.onOpenSchemes,
  });

  @override
  State<SalesmanLeaderSettingsTab> createState() =>
      _SalesmanLeaderSettingsTabState();
}

class _SalesmanLeaderSettingsTabState extends State<SalesmanLeaderSettingsTab> {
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
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFDC3545),
            ),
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
          title: 'Team & Field',
          children: [
            _Tile(
              Icons.location_on_outlined,
              'Live Track',
              () => _push(const LeaderLiveTrackScreen()),
            ),
            _Tile(
              Icons.people_outline_rounded,
              'Manage Salesmen',
              () => _push(const LeaderSalesmenScreen()),
            ),
            _Tile(
              Icons.event_available_outlined,
              'Assign Tasks',
              () => _push(const LeaderAssignTaskScreen()),
            ),
            _Tile(
              Icons.directions_walk_rounded,
              'DSR Visit',
              widget.onOpenDsr,
            ),
            _Tile(
              Icons.checklist_rounded,
              'Task History',
              () => _push(const LeaderTaskHistoryScreen()),
            ),
            _Tile(
              Icons.assignment_turned_in_outlined,
              'Review Forms',
              () => _push(const LeaderReviewFormsScreen()),
            ),
            _Tile(
              Icons.mic_none_rounded,
              'Voice Order',
              () => _push(const OrderboxScreen.salesman()),
            ),
            _Tile(
              Icons.local_offer_outlined,
              'Active Schemes',
              widget.onOpenSchemes,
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
                  route: SalesmanLeaderService.notificationsRoute,
                ),
              ),
            ),
            _Tile(
              Icons.lock_outline_rounded,
              'Change Password',
              () => _push(const ChangePasswordScreen()),
            ),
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
        SizedBox(height: context.fit(22)),
        _logoutButton(),
      ],
    );
  }

  Widget _profileCard() {
    final p = _profile;
    final u = widget.session.user;
    final name = (p?.name?.trim().isNotEmpty == true)
        ? p!.name!.trim()
        : (u.name?.trim().isNotEmpty == true
            ? u.name!.trim()
            : 'Salesman Leader');
    final subtitle = (p?.mobile?.trim().isNotEmpty == true)
        ? p!.mobile!.trim()
        : ((u.mobile?.trim().isNotEmpty == true)
            ? u.mobile!.trim()
            : ((p?.email?.trim().isNotEmpty == true)
                ? p!.email!.trim()
                : (u.email ?? '')));
    final verified = p?.isVerified == true;
    const label = 'Salesman Leader';

    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: _openProfile,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              ProfileAvatar(name: name, photoUrl: p?.photoUrl, radius: 27),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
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
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: context.fit(13),
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _pill(label, AppColors.blue),
                        if (verified) _pill('Verified', AppColors.successText),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      );

  Widget _logoutButton() => Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            HapticFeedback.lightImpact();
            _confirmLogout();
          },
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.logout_rounded, size: 20, color: Color(0xFFDC3545)),
                SizedBox(width: 8),
                Text(
                  'Logout',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFDC3545),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _Section extends StatelessWidget {
  final String title;
  final List<_Tile> children;
  const _Section({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: TextStyle(
              fontSize: context.fit(13.5),
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
            ),
          ),
        ),
        Material(
          color: AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: AppColors.border),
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
  final String title;
  final VoidCallback onTap;
  const _Tile(this.icon, this.title, this.onTap);

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: AppColors.blue, size: 22),
      title: Text(
        title,
        style: TextStyle(
          fontSize: context.fit(15),
          fontWeight: FontWeight.w600,
          color: AppColors.text,
        ),
      ),
      trailing:
          const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
    );
  }
}
