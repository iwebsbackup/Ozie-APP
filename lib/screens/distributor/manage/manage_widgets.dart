import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../core/api_client.dart';
import '../../../widgets/app_widgets.dart';
import '../distributor_widgets.dart';
import 'manage_models.dart';

/// Back-button AppBar used by all management screens.
AppBar manageAppBar(BuildContext context, String title,
        {List<Widget>? actions}) =>
    AppBar(
      backgroundColor: AppColors.card,
      surfaceTintColor: Colors.transparent,
      titleSpacing: 0,
      leading: IconButton(
        tooltip: 'Back',
        icon: const HugeIcon(
            icon: HugeIcons.strokeRoundedChevronLeft,
            color: AppColors.text,
            strokeWidth: 1.5),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: Text(title,
          style: const TextStyle(
              fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.text)),
      actions: actions,
    );

/// One page of a paged list.
class PageResult<T> {
  final List<T> items;
  final PagerInfo page;
  const PageResult(this.items, this.page);
}

/// Loads page 1, then more pages on demand. Stale responses are ignored.
class PagedLoader<T> extends ChangeNotifier {
  PagedLoader(this.fetch);

  final Future<PageResult<T>> Function(int page) fetch;
  final List<T> items = [];
  int page = 1;
  int total = 0;
  bool hasNext = false;
  bool loading = true;
  bool loadingMore = false;
  String? error;

  int _gen = 0;
  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Rebuild listeners after items were edited in place.
  void touch() => _notify();

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> reload({bool silent = false}) async {
    final gen = ++_gen;
    if (!silent) {
      loading = true;
      error = null;
      _notify();
    }
    try {
      final r = await fetch(1);
      if (_disposed || gen != _gen) return;
      items
        ..clear()
        ..addAll(r.items);
      page = 1;
      total = r.page.total;
      hasNext = r.page.hasNext;
      loading = false;
      error = null;
    } on ApiException catch (e) {
      if (_disposed || gen != _gen) return;
      loading = false;
      error = e.message;
    } catch (_) {
      if (_disposed || gen != _gen) return;
      loading = false;
      error = 'Could not load data.';
    }
    _notify();
  }

  Future<void> loadMore() async {
    if (loading || loadingMore || !hasNext) return;
    final gen = _gen;
    loadingMore = true;
    _notify();
    try {
      final r = await fetch(page + 1);
      if (_disposed || gen != _gen) return;
      items.addAll(r.items);
      page += 1;
      hasNext = r.page.hasNext;
    } catch (_) {
      // keep what we have; user can scroll again
    }
    loadingMore = false;
    _notify();
  }
}

/// Pull-to-refresh list with loading / error / empty states and infinite
/// scroll. [header] scrolls together with the list.
class PagedListView<T> extends StatefulWidget {
  final PagedLoader<T> loader;
  final Widget Function(BuildContext, T) itemBuilder;
  final Widget? header;
  final String emptyText;
  final IconData emptyIcon;

  const PagedListView({
    super.key,
    required this.loader,
    required this.itemBuilder,
    this.header,
    this.emptyText = 'Nothing here yet.',
    this.emptyIcon = Icons.inbox_outlined,
  });

  @override
  State<PagedListView<T>> createState() => _PagedListViewState<T>();
}

class _PagedListViewState<T> extends State<PagedListView<T>> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients &&
          _scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) {
        widget.loader.loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    return AnimatedBuilder(
      animation: widget.loader,
      builder: (context, _) {
        final l = widget.loader;
        final empty = l.items.isEmpty;
        // One widget tree for every state, so the header (search box,
        // filters) keeps its state while the list reloads.
        return RefreshIndicator(
          onRefresh: () => l.reload(silent: true),
          child: ListView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(pad, 12, pad, 28),
            children: [
              if (widget.header != null) widget.header!,
              if (empty && l.loading)
                const SizedBox(
                    height: 220,
                    child: Center(child: CircularProgressIndicator())),
              if (empty && !l.loading && l.error != null)
                SizedBox(
                    height: 300,
                    child: ErrorView(message: l.error!, onRetry: l.reload)),
              if (empty && !l.loading && l.error == null)
                Padding(
                  padding: const EdgeInsets.only(top: 60),
                  child: Column(children: [
                    Icon(widget.emptyIcon, size: 44, color: AppColors.muted),
                    const SizedBox(height: 10),
                    Text(widget.emptyText,
                        style: const TextStyle(color: AppColors.muted)),
                  ]),
                ),
              for (final it in l.items) ...[
                widget.itemBuilder(context, it),
                const SizedBox(height: 10),
              ],
              if (l.loadingMore)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Center(
                      child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5))),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Search box that fires [onSearch] 450 ms after typing stops.
class SearchBox extends StatefulWidget {
  final String hint;
  final ValueChanged<String> onSearch;
  const SearchBox({super.key, required this.hint, required this.onSearch});

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  final _c = TextEditingController();
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  void _changed(String v) {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 450), () => widget.onSearch(v));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        onChanged: _changed,
        onSubmitted: widget.onSearch,
        textInputAction: TextInputAction.search,
        style: const TextStyle(fontSize: 14.5, color: AppColors.text),
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle: const TextStyle(fontSize: 14, color: AppColors.muted),
          prefixIcon:
              const Icon(Icons.search_rounded, size: 20, color: AppColors.muted),
          suffixIcon: _c.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    _c.clear();
                    _t?.cancel();
                    widget.onSearch('');
                    setState(() {});
                  },
                ),
          isDense: true,
          filled: true,
          fillColor: AppColors.card,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.border)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.border)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.blue, width: 1.5)),
        ),
      );
}

/// Horizontal single-select chips. First option is usually "All" with ''.
class FilterRow extends StatelessWidget {
  final List<MapEntry<String, String>> options; // label -> value
  final String value;
  final ValueChanged<String> onChanged;
  const FilterRow(
      {super.key,
      required this.options,
      required this.value,
      required this.onChanged});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: options.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final o = options[i];
            final sel = o.value == value;
            return InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => onChanged(o.value),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: sel ? AppColors.blue : AppColors.card,
                  borderRadius: BorderRadius.circular(20),
                  border:
                      Border.all(color: sel ? AppColors.blue : AppColors.border),
                ),
                child: Text(o.key,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: sel ? Colors.white : AppColors.text)),
              ),
            );
          },
        ),
      );
}

/// Row of small summary tiles.
class StatRow extends StatelessWidget {
  final List<StatItem> items;
  const StatRow(this.items, {super.key});

  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(items[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 11.5, color: AppColors.muted)),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(items[i].value,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: items[i].color ?? AppColors.text)),
                    ),
                  ]),
            ),
          ),
        ],
      ]);
}

class StatItem {
  final String label;
  final String value;
  final Color? color;
  const StatItem(this.label, this.value, {this.color});
}

/// White rounded card, optionally tappable.
class ManageCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  const ManageCard({super.key, required this.child, this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: child,
          ),
        ),
      );
}

/// "label ........ value" line.
class InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  final bool bold;
  const InfoRow(this.label, this.value, {super.key, this.color, this.bold = false});

  @override
  Widget build(BuildContext context) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 118,
          child: Text(label,
              style: const TextStyle(fontSize: 13, color: AppColors.muted)),
        ),
        Expanded(
          child: Text(value,
              textAlign: TextAlign.right,
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                  color: color ?? AppColors.text)),
        ),
      ]),
    );
  }
}

/// Bottom sheet shell with a title and scrolling body.
Future<T?> showManageSheet<T>(BuildContext context,
    {required String title, required Widget child}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.88),
        child: SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 10),
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(4))),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
              child: Row(children: [
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text)),
                ),
                IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded)),
              ]),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                child: child,
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}

/// Filled text field with the same look as the checkout screen.
class FormBox extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final TextInputType? type;
  final int lines;
  final int? maxLen;
  final bool required;
  final bool obscure;
  final TextCapitalization caps;
  final String? Function(String)? extra;

  const FormBox(
    this.label,
    this.controller, {
    super.key,
    this.type,
    this.lines = 1,
    this.maxLen,
    this.required = false,
    this.obscure = false,
    this.caps = TextCapitalization.none,
    this.extra,
  });

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: w));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: type,
        textCapitalization: caps,
        obscureText: obscure,
        minLines: obscure ? 1 : lines,
        maxLines: obscure ? 1 : lines,
        maxLength: maxLen,
        style: const TextStyle(fontSize: 14, color: AppColors.text),
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          labelStyle: const TextStyle(fontSize: 13, color: AppColors.muted),
          counterText: '',
          isDense: true,
          filled: true,
          fillColor: AppColors.inputBg,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          border: border(AppColors.border),
          enabledBorder: border(AppColors.border),
          focusedBorder: border(AppColors.blue, 1.5),
          errorBorder: border(AppColors.dangerText),
          focusedErrorBorder: border(AppColors.dangerText, 1.5),
        ),
        validator: (v) {
          final t = (v ?? '').trim();
          if (required && t.isEmpty) return 'Required';
          if (extra != null && t.isNotEmpty) return extra!(t);
          return null;
        },
      ),
    );
  }
}

/// Full-width primary button with spinner.
class PrimaryBtn extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback? onPressed;
  const PrimaryBtn(this.label, {super.key, this.busy = false, this.onPressed});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 48,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.blue,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: busy ? null : onPressed,
          child: busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.5, color: Colors.white))
              : Text(label,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
        ),
      );
}

String shortDate(String raw) {
  if (raw.length >= 10) return raw.substring(0, 10);
  return raw;
}

void debugManage(Object e) => debugPrint('[manage] $e');
