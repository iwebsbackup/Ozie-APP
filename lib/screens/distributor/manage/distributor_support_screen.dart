import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api_client.dart';
import '../../../widgets/ai_assistant_fab.dart';
import '../../../widgets/app_widgets.dart';
import '../distributor_widgets.dart';
import 'manage_models.dart';
import 'manage_service.dart';
import 'manage_widgets.dart';

const _ticketTypes = [
  'Order Issue',
  'Payment Issue',
  'Product Issue',
  'Account Issue',
  'Technical Issue',
  'Other',
];

const _blueBg = Color(0xFFEAF2FD);
const _amberBg = Color(0xFFFFF4E0);

IconData _typeIcon(String type) => switch (type.toLowerCase()) {
      'order issue' => Icons.shopping_bag_outlined,
      'payment issue' => Icons.payments_outlined,
      'product issue' => Icons.inventory_2_outlined,
      'account issue' => Icons.person_outline_rounded,
      'technical issue' => Icons.build_outlined,
      _ => Icons.help_outline_rounded,
    };

Color _statusColor(String s) => switch (s.toLowerCase()) {
      'solved' => AppColors.successText,
      'pending' => kAmber,
      _ => AppColors.blue,
    };

Color _statusBg(String s) => switch (s.toLowerCase()) {
      'solved' => AppColors.successBg,
      'pending' => _amberBg,
      _ => _blueBg,
    };

IconData _statusIcon(String s) => switch (s.toLowerCase()) {
      'solved' => Icons.check_circle_rounded,
      'pending' => Icons.schedule_rounded,
      _ => Icons.mark_email_unread_rounded,
    };

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "2026-12-04 10:20:00" -> "04 Dec 2026"
String _fmtDate(String raw) {
  final d = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
  if (d == null) return shortDate(raw);
  return '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';
}

/// Distributor -> Support Tickets. Data from v1/distributor/support-tickets.
class DistributorSupportScreen extends StatefulWidget {
  const DistributorSupportScreen({super.key});

  @override
  State<DistributorSupportScreen> createState() =>
      _DistributorSupportScreenState();
}

class _DistributorSupportScreenState extends State<DistributorSupportScreen> {
  late final PagedLoader<Ticket> _loader;
  String _status = '';
  TicketPage? _first;

  @override
  void initState() {
    super.initState();
    // Hide the floating AI assistant button on this screen.
    AiAssistantFab.setAssistantOpen(true);
    _loader = PagedLoader<Ticket>(_fetch)..reload();
  }

  @override
  void dispose() {
    AiAssistantFab.setAssistantOpen(false);
    _loader.dispose();
    super.dispose();
  }

  Future<PageResult<Ticket>> _fetch(int page) async {
    final r =
        await DistributorManageService.getTickets(page: page, status: _status);
    if (page == 1) _first = r;
    return PageResult(r.items, r.page);
  }

  void _setStatus(String v) {
    if (v == _status) return;
    setState(() => _status = v);
    _loader.reload();
  }

  Future<void> _new() async {
    final created = await showManageSheet<bool>(
      context,
      title: 'Raise a ticket',
      child: const _NewTicketForm(),
    );
    if (created == true) _loader.reload(silent: true);
  }

  Future<void> _open(Ticket t) async {
    final changed = await showManageSheet<bool>(
      context,
      title: t.number.isEmpty ? 'Ticket' : t.number,
      child: _TicketDetail(ticket: t),
    );
    if (changed == true) _loader.reload(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: manageAppBar(context, 'Support Tickets', actions: [
        IconButton(
          tooltip: 'New ticket',
          onPressed: _new,
          icon: const Icon(Icons.add_circle_outline_rounded,
              color: AppColors.blue),
        ),
        const SizedBox(width: 4),
      ]),
      body: AnimatedBuilder(
        animation: _loader,
        builder: (context, _) => PagedListView<Ticket>(
          loader: _loader,
          emptyText: _status.isEmpty
              ? 'No tickets yet.\nTap "Raise a ticket" if you need help.'
              : 'No ${_status[0].toUpperCase()}${_status.substring(1)} tickets.',
          emptyIcon: Icons.support_agent_rounded,
          header: _header(),
          itemBuilder: (_, t) => _TicketCard(ticket: t, onTap: () => _open(t)),
        ),
      ),
    );
  }

  Widget _header() {
    final s = _first;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _HelpBanner(onTap: _new),
        const SizedBox(height: 14),
        if (s != null) ...[
          Row(children: [
            Expanded(
              child: _SummaryTile(
                label: 'Open',
                count: s.open,
                status: 'open',
                selected: _status == 'open',
                onTap: () => _setStatus(_status == 'open' ? '' : 'open'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SummaryTile(
                label: 'Pending',
                count: s.pending,
                status: 'pending',
                selected: _status == 'pending',
                onTap: () => _setStatus(_status == 'pending' ? '' : 'pending'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SummaryTile(
                label: 'Solved',
                count: s.solved,
                status: 'solved',
                selected: _status == 'solved',
                onTap: () => _setStatus(_status == 'solved' ? '' : 'solved'),
              ),
            ),
          ]),
          const SizedBox(height: 14),
        ],
        FilterRow(
          options: const [
            MapEntry('All', ''),
            MapEntry('Open', 'open'),
            MapEntry('Pending', 'pending'),
            MapEntry('Solved', 'solved'),
          ],
          value: _status,
          onChanged: _setStatus,
        ),
      ]),
    );
  }
}

// ───────────────────────────── list widgets ─────────────────────────────

class _HelpBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _HelpBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.blue, Color(0xFF3B8BEB)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.support_agent_rounded,
              color: Colors.white, size: 26),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Need help?',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
                SizedBox(height: 2),
                Text('Raise a ticket and our team will get back to you.',
                    style: TextStyle(
                        fontSize: 12.5, height: 1.3, color: Colors.white70)),
              ]),
        ),
        const SizedBox(width: 10),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.blue,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            minimumSize: const Size(0, 38),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: onTap,
          child: const Text('New',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
        ),
      ]),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  final String label;
  final int count;
  final String status;
  final bool selected;
  final VoidCallback onTap;
  const _SummaryTile({
    required this.label,
    required this.count,
    required this.status,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = _statusColor(status);
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: selected ? c : AppColors.border,
                width: selected ? 1.6 : 1),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                  color: _statusBg(status), shape: BoxShape.circle),
              child: Icon(_statusIcon(status), size: 17, color: c),
            ),
            const SizedBox(height: 10),
            Text('$count',
                style: TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w800, color: c)),
            const SizedBox(height: 1),
            Text(label,
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted)),
          ]),
        ),
      ),
    );
  }
}

class _TicketCard extends StatelessWidget {
  final Ticket ticket;
  final VoidCallback onTap;
  const _TicketCard({required this.ticket, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = ticket;
    final c = _statusColor(t.status);
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(width: 4, color: c),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: _statusBg(t.status),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(_typeIcon(t.type), size: 18, color: c),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(t.number,
                                      style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.muted)),
                                  Text(t.type,
                                      style: const TextStyle(
                                          fontSize: 12, color: AppColors.muted)),
                                ]),
                          ),
                          StatusPill(label: t.status, color: c),
                        ]),
                        const SizedBox(height: 10),
                        Text(t.subject,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text)),
                        if (t.description.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(t.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 13,
                                  height: 1.35,
                                  color: AppColors.muted)),
                        ],
                        const SizedBox(height: 10),
                        Row(children: [
                          const Icon(Icons.calendar_today_outlined,
                              size: 13, color: AppColors.muted),
                          const SizedBox(width: 5),
                          Text(_fmtDate(t.createdAt),
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.muted)),
                          if (t.attachmentUrl.isNotEmpty) ...[
                            const SizedBox(width: 12),
                            const Icon(Icons.attach_file_rounded,
                                size: 14, color: AppColors.muted),
                            const Text('Attachment',
                                style: TextStyle(
                                    fontSize: 12, color: AppColors.muted)),
                          ],
                          const Spacer(),
                          if (t.canRate)
                            const Text('Rate',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.blue)),
                          const Icon(Icons.chevron_right_rounded,
                              size: 20, color: AppColors.muted),
                        ]),
                      ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────────── detail sheet ─────────────────────────────

class _TicketDetail extends StatefulWidget {
  final Ticket ticket;
  const _TicketDetail({required this.ticket});

  @override
  State<_TicketDetail> createState() => _TicketDetailState();
}

class _TicketDetailState extends State<_TicketDetail> {
  late Ticket _t = widget.ticket;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final t = await DistributorManageService.getTicket(widget.ticket.id);
      if (mounted) setState(() => _t = t);
    } catch (_) {
      // list data is already shown
    }
  }

  Future<void> _rate(bool satisfied) async {
    setState(() => _busy = true);
    try {
      await DistributorManageService.rateTicket(_t.id, satisfied: satisfied);
      if (!mounted) return;
      showStatus(context, 'Thanks for your feedback.');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showStatus(context, 'Could not send feedback.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    final c = _statusColor(t.status);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // status banner
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _statusBg(t.status),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          Icon(_statusIcon(t.status), color: c, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              switch (t.status.toLowerCase()) {
                'solved' => 'Solved${t.solvedAt.isEmpty ? '' : ' on ${_fmtDate(t.solvedAt)}'}',
                'pending' => 'In progress. We are working on it.',
                _ => 'Open. Waiting for the support team.',
              },
              style: TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w700, color: c),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      Text(t.subject,
          style: const TextStyle(
              fontSize: 17,
              height: 1.25,
              fontWeight: FontWeight.w800,
              color: AppColors.text)),
      const SizedBox(height: 8),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.inputBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(t.description,
            style: const TextStyle(
                fontSize: 14, height: 1.45, color: AppColors.text)),
      ),
      const SizedBox(height: 10),
      InfoRow('Type', t.type),
      InfoRow('Order', t.orderId),
      InfoRow('Raised on', _fmtDate(t.createdAt)),
      if (t.attachmentUrl.isNotEmpty) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => openUrlExternal(context, t.attachmentUrl),
          icon: const Icon(Icons.attach_file_rounded, size: 18),
          label: const Text('View attachment'),
        ),
      ],
      if (t.solution.isNotEmpty) ...[
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.successBg.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.verified_outlined,
                  size: 18, color: AppColors.successText),
              SizedBox(width: 6),
              Text('Solution',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.successText)),
            ]),
            const SizedBox(height: 6),
            Text(t.solution,
                style: const TextStyle(
                    fontSize: 14, height: 1.45, color: AppColors.text)),
          ]),
        ),
      ],
      if (t.rating.isNotEmpty) ...[
        const SizedBox(height: 10),
        InfoRow('Your feedback',
            t.rating[0].toUpperCase() + t.rating.substring(1)),
      ],
      if (t.canRate) ...[
        const SizedBox(height: 16),
        const Text('Was this resolved to your satisfaction?',
            style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.text)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.successText,
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _busy ? null : () => _rate(true),
              icon: const Icon(Icons.thumb_up_alt_outlined, size: 18),
              label: const Text('Satisfied'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.dangerText,
                side: const BorderSide(color: AppColors.dangerText),
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _busy ? null : () => _rate(false),
              icon: const Icon(Icons.thumb_down_alt_outlined, size: 18),
              label: const Text('Not satisfied'),
            ),
          ),
        ]),
      ],
    ]);
  }
}

// ───────────────────────────── new ticket sheet ─────────────────────────────

class _NewTicketForm extends StatefulWidget {
  const _NewTicketForm();

  @override
  State<_NewTicketForm> createState() => _NewTicketFormState();
}

class _NewTicketFormState extends State<_NewTicketForm> {
  final _form = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _desc = TextEditingController();
  final _order = TextEditingController();
  String _type = _ticketTypes.first;
  bool _busy = false;
  PlatformFile? _file;

  static const _maxBytes = 5 * 1024 * 1024; // matches API limit

  @override
  void dispose() {
    _subject.dispose();
    _desc.dispose();
    _order.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final f = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
      );
      if (f == null) return;
      final size = await f.length() ?? 0;
      if (size <= 0 || size > _maxBytes) {
        if (mounted) {
          showStatus(context, 'Attachment must be under 5 MB.', error: true);
        }
        return;
      }
      setState(() => _file = f);
    } catch (_) {
      if (mounted) showStatus(context, 'Could not open the file.', error: true);
    }
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      List<int>? bytes;
      if (_file != null) bytes = await _file!.readAsBytes();
      final no = await DistributorManageService.createTicket(
        type: _type,
        subject: _subject.text,
        description: _desc.text,
        orderId: _order.text,
        attachment: bytes,
        attachmentName: _file?.name ?? 'attachment',
      );
      if (!mounted) return;
      showStatus(context, no.isEmpty ? 'Ticket created.' : 'Ticket $no created.');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showStatus(context, 'Could not create ticket.', error: true);
    }
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.text)),
      );

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _label('What is this about?'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in _ticketTypes)
            ChoiceChip(
              avatar: Icon(_typeIcon(t),
                  size: 16,
                  color: _type == t ? Colors.white : AppColors.muted),
              label: Text(t),
              selected: _type == t,
              showCheckmark: false,
              selectedColor: AppColors.blue,
              backgroundColor: AppColors.inputBg,
              side: BorderSide(
                  color: _type == t ? AppColors.blue : AppColors.border),
              labelStyle: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _type == t ? Colors.white : AppColors.text),
              onSelected: _busy ? null : (_) => setState(() => _type = t),
            ),
        ]),
        const SizedBox(height: 16),
        FormBox('Subject', _subject,
            required: true,
            maxLen: 255,
            caps: TextCapitalization.sentences),
        FormBox('Describe the issue', _desc,
            required: true,
            lines: 4,
            maxLen: 10000,
            caps: TextCapitalization.sentences),
        FormBox('Order ID or order number (optional)', _order),
        _attachTile(),
        const SizedBox(height: 16),
        PrimaryBtn('Submit ticket', busy: _busy, onPressed: _submit),
      ]),
    );
  }

  Widget _attachTile() {
    final f = _file;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _busy ? null : _pickFile,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.inputBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(children: [
          Icon(f == null ? Icons.attach_file_rounded : Icons.description_outlined,
              size: 20, color: AppColors.blue),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(f == null ? 'Attach a file (optional)' : f.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text)),
                  if (f == null)
                    const Text('PDF, JPG, PNG or WEBP, up to 5 MB',
                        style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
                ]),
          ),
          if (f != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Remove',
              onPressed: _busy ? null : () => setState(() => _file = null),
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
        ]),
      ),
    );
  }
}