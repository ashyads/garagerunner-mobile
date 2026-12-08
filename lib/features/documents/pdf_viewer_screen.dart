import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import 'pdf_store.dart';

/// Opens the PDF at [url] inside the app (an invoice, a ledger's invoice
/// or a receipt): Save on top, Print and Share at the bottom. [onShare]
/// opens the document's own Share to Client sheet; without it, Share
/// hands the file to another app.
Future<void> openPdf(
  BuildContext context,
  String url, {
  required String title,
  void Function(BuildContext context)? onShare,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        PdfViewerScreen(source: (url: url, name: title), onShare: onShare),
  ),
);

class PdfViewerScreen extends ConsumerWidget {
  const PdfViewerScreen({super.key, required this.source, this.onShare});

  final PdfSource source;
  final void Function(BuildContext context)? onShare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = pdfViewStore(source);
    final s = ref.watch(provider);
    final store = ref.read(provider.notifier);

    Future<void> run(Future<String?> Function() action) async {
      final err = await action();
      if (err != null && context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(err)));
      }
    }

    return Scaffold(
      backgroundColor: AppColors.slate100,
      // Pages scroll behind the pinned action bar.
      extendBody: true,
      appBar: PageHeader(
        title: source.name,
        showBack: true,
        actions: [
          if (s.ready)
            AppButton.negative(
              label: 'Save',
              icon: LucideIcons.download,
              size: AppButtonSize.small,
              onPressed: s.busy != null ? null : () => run(store.save),
            ),
        ],
      ),
      bottomNavigationBar: !s.ready
          ? null
          : PinnedActionBar(
              child: Row(
                children: [
                  Expanded(
                    child: AppButton.negative(
                      label: 'Print',
                      icon: LucideIcons.printer,
                      expand: true,
                      onPressed: s.busy != null ? null : () => run(store.print),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppButton.positive(
                      label: 'Share',
                      icon: LucideIcons.send,
                      expand: true,
                      onPressed: s.busy != null
                          ? null
                          : onShare != null
                          ? () => onShare!(context)
                          : () => run(store.share),
                    ),
                  ),
                ],
              ),
            ),
      body: switch (s) {
        PdfViewState(loading: true) => const Center(
          child: CircularProgressIndicator(color: AppColors.action),
        ),
        PdfViewState(:final error?) => _Message(
          error: error,
          onRetry: store.load,
        ),
        PdfViewState(:final path?, :final pages) => Builder(
          builder: (inner) => LayoutBuilder(
            builder: (context, box) {
              final width = (box.maxWidth - 24).clamp(200.0, 2000.0);
              final px = (width * MediaQuery.devicePixelRatioOf(context))
                  .round();
              return ListView.separated(
                padding: EdgeInsets.fromLTRB(
                  12,
                  12,
                  12,
                  pinnedBarInset(inner, 16),
                ),
                itemCount: pages,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (_, i) =>
                    _Page(path: path, index: i, width: px, pages: pages),
              );
            },
          ),
        ),
        _ => const SizedBox.shrink(),
      },
    );
  }
}

/// One page, pinch to zoom.
class _Page extends ConsumerWidget {
  const _Page({
    required this.path,
    required this.index,
    required this.width,
    required this.pages,
  });

  final String path;
  final int index;
  final int width;
  final int pages;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final image = ref.watch(
      pdfPageProvider((path: path, index: index, width: width)),
    );
    return Semantics(
      label: 'Page ${index + 1} of $pages',
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(4),
          boxShadow: [
            BoxShadow(
              color: Tone.navy.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: image.when(
          data: (bytes) => InteractiveViewer(
            // One finger scrolls the pages; two fingers zoom.
            panEnabled: false,
            maxScale: 4,
            child: Image.memory(bytes, fit: BoxFit.fitWidth),
          ),
          loading: () => const AspectRatio(
            aspectRatio: 1 / 1.414,
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.action,
              ),
            ),
          ),
          error: (_, _) => AspectRatio(
            aspectRatio: 1 / 1.414,
            child: Center(
              child: Text(
                'Page ${index + 1} could not be shown.',
                style: AppText.sm.copyWith(color: Tone.muted),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.error, required this.onRetry});

  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.fileX, size: 36, color: Tone.faint),
          const SizedBox(height: 12),
          Text(
            error,
            textAlign: TextAlign.center,
            style: AppText.sm.copyWith(color: Tone.body),
          ),
          const SizedBox(height: 16),
          AppButton.negative(
            label: 'Try Again',
            icon: LucideIcons.rotateCcw,
            onPressed: onRetry,
          ),
        ],
      ),
    ),
  );
}
