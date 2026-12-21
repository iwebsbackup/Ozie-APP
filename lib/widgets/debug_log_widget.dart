import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/debug_log.dart';

/// Floating draggable "LOG" pill button + expandable in-app log console.
class DebugBoxOverlay extends StatefulWidget {
  final Widget child;
  const DebugBoxOverlay({super.key, required this.child});

  @override
  State<DebugBoxOverlay> createState() => _DebugBoxOverlayState();
}

class _DebugBoxOverlayState extends State<DebugBoxOverlay> {
  bool _open = false;
  double _left = 10;
  double _bottom = 96;

  @override
  Widget build(BuildContext context) {
    if (!kShowDebugBox) return widget.child;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth > 0 ? constraints.maxWidth : 360.0;
        final maxH = constraints.maxHeight > 0 ? constraints.maxHeight : 640.0;
        final clampedLeft = _left.clamp(8.0, (maxW - 110).clamp(8.0, maxW));
        final clampedBottom = _bottom.clamp(16.0, (maxH - 80).clamp(16.0, maxH));

        return Stack(
          textDirection: TextDirection.ltr,
          children: [
            widget.child,
            if (_open)
              Positioned(
                left: 8,
                right: 8,
                bottom: 24,
                child: SafeArea(
                  child: Material(
                    color: Colors.transparent,
                    child: DebugLogPanel(
                      height: (maxH * 0.58).clamp(260.0, 520.0),
                      onClose: () => setState(() => _open = false),
                    ),
                  ),
                ),
              )
            else
              Positioned(
                left: clampedLeft,
                bottom: clampedBottom,
                child: SafeArea(
                  child: Material(
                    color: Colors.transparent,
                    child: GestureDetector(
                      onPanUpdate: (d) {
                        setState(() {
                          _left = (_left + d.delta.dx)
                              .clamp(8.0, (maxW - 110).clamp(8.0, maxW));
                          _bottom = (_bottom - d.delta.dy)
                              .clamp(16.0, (maxH - 80).clamp(16.0, maxH));
                        });
                      },
                      onTap: () => setState(() => _open = true),
                      child: const _FloatingLogPill(),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _FloatingLogPill extends StatelessWidget {
  const _FloatingLogPill();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<DebugLogEntry>>(
      valueListenable: DebugLog.entries,
      builder: (_, list, _) {
        final errCount =
            list.where((e) => e.level == DebugLogLevel.error).length;
        final hasErr = errCount > 0;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: hasErr ? const Color(0xE6B91C1C) : const Color(0xE6111827),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: hasErr ? Colors.redAccent : Colors.white24,
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                hasErr ? Icons.bug_report : Icons.terminal,
                color: Colors.white,
                size: 14,
              ),
              const SizedBox(width: 5),
              Text(
                hasErr
                    ? 'LOG ${list.length} (${errCount}E)'
                    : 'LOG ${list.length}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Reusable log console widget that displays live [DebugLog.entries] with
/// tag filtering, keyword search, copy-all, tap-to-copy line, and clear.
class DebugLogPanel extends StatefulWidget {
  final double height;
  final VoidCallback? onClose;

  const DebugLogPanel({
    super.key,
    this.height = 380,
    this.onClose,
  });

  @override
  State<DebugLogPanel> createState() => _DebugLogPanelState();
}

class _DebugLogPanelState extends State<DebugLogPanel> {
  static const List<String> _filters = [
    'ALL',
    'ERR',
    'API',
    'PUSH',
    'NAV',
    'AUTH',
    'APP',
  ];

  String _selectedFilter = 'ALL';
  String _search = '';
  String? _statusBanner;
  Timer? _bannerTimer;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _showBanner(String text) {
    _bannerTimer?.cancel();
    setState(() => _statusBanner = text);
    _bannerTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _statusBanner = null);
    });
  }

  List<DebugLogEntry> _applyFilter(List<DebugLogEntry> all) {
    final q = _search.trim().toLowerCase();
    return all.where((e) {
      if (_selectedFilter == 'ERR') {
        if (e.level != DebugLogLevel.error && e.level != DebugLogLevel.warn) {
          return false;
        }
      } else if (_selectedFilter != 'ALL') {
        if (e.tag != _selectedFilter) return false;
      }
      if (q.isNotEmpty) {
        return e.formatted.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  Color _entryColor(DebugLogEntry e) {
    if (e.level == DebugLogLevel.error) return const Color(0xFFFCA5A5);
    if (e.level == DebugLogLevel.warn) return const Color(0xFFFCD34D);
    switch (e.tag) {
      case 'API':
        return const Color(0xFF67E8F9);
      case 'PUSH':
        return const Color(0xFFD8B4FE);
      case 'NAV':
        return const Color(0xFF93C5FD);
      case 'AUTH':
        return const Color(0xFFA7F3D0);
      default:
        return const Color(0xFF86EFAC);
    }
  }

  Future<void> _copyEntries(List<DebugLogEntry> visible) async {
    final text = visible.map((e) => e.formatted).join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    _showBanner('Copied ${visible.length} logs');
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: const Color(0xF20B1220),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24),
        boxShadow: const [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ValueListenableBuilder<List<DebugLogEntry>>(
        valueListenable: DebugLog.entries,
        builder: (_, allEntries, _) {
          final visible = _applyFilter(allEntries);
          final errCount = allEntries
              .where((e) => e.level == DebugLogLevel.error)
              .length;

          return Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 4, 4),
                child: Row(
                  children: [
                    const Icon(Icons.terminal,
                        color: Colors.greenAccent, size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Debug Logs (${visible.length}/${allEntries.length})'
                        '${errCount > 0 ? ' • ${errCount}E' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed:
                          visible.isEmpty ? null : () => _copyEntries(visible),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.lightBlueAccent,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 30),
                      ),
                      child: const Text('Copy', style: TextStyle(fontSize: 12)),
                    ),
                    TextButton(
                      onPressed: allEntries.isEmpty
                          ? null
                          : () {
                              DebugLog.clear();
                              _showBanner('Cleared');
                            },
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.amberAccent,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 30),
                      ),
                      child:
                          const Text('Clear', style: TextStyle(fontSize: 12)),
                    ),
                    if (widget.onClose != null)
                      IconButton(
                        onPressed: widget.onClose,
                        icon: const Icon(Icons.close,
                            color: Colors.white70, size: 18),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                      ),
                  ],
                ),
              ),

              // Filter chips
              SizedBox(
                height: 30,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  scrollDirection: Axis.horizontal,
                  itemCount: _filters.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, idx) {
                    final f = _filters[idx];
                    final selected = _selectedFilter == f;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedFilter = f),
                      child: Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        decoration: BoxDecoration(
                          color: selected
                              ? (f == 'ERR'
                                  ? Colors.redAccent
                                  : Colors.blueAccent)
                              : Colors.white10,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          f,
                          style: TextStyle(
                            color: selected ? Colors.white : Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              // Search bar
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
                child: SizedBox(
                  height: 32,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _search = v),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    decoration: InputDecoration(
                      hintText: 'Search endpoint, error, tag...',
                      hintStyle:
                          const TextStyle(color: Colors.white38, fontSize: 11.5),
                      prefixIcon: const Icon(Icons.search,
                          color: Colors.white54, size: 16),
                      suffixIcon: _search.isEmpty
                          ? null
                          : GestureDetector(
                              onTap: () {
                                _searchCtrl.clear();
                                setState(() => _search = '');
                              },
                              child: const Icon(Icons.clear,
                                  color: Colors.white54, size: 16),
                            ),
                      filled: true,
                      fillColor: Colors.white10,
                      contentPadding: const EdgeInsets.symmetric(vertical: 0),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ),

              if (_statusBanner != null)
                Container(
                  width: double.infinity,
                  color: Colors.green.withValues(alpha: 0.25),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  child: Text(
                    _statusBanner!,
                    style: const TextStyle(
                      color: Colors.greenAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),

              const Divider(height: 1, color: Colors.white24),

              // Log entries list (newest at top)
              Expanded(
                child: visible.isEmpty
                    ? const Center(
                        child: Text(
                          'No logs yet',
                          style: TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(8),
                        reverse: true,
                        itemCount: visible.length,
                        itemBuilder: (_, i) {
                          final entry = visible[visible.length - 1 - i];
                          return InkWell(
                            onTap: () async {
                              await Clipboard.setData(
                                ClipboardData(text: entry.formatted),
                              );
                              _showBanner('Line copied');
                            },
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 5),
                              child: Text(
                                entry.formatted,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  height: 1.3,
                                  color: _entryColor(entry),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
