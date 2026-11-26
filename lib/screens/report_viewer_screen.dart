import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../ui/kit.dart';

/// Reads the report inside the app: swipe through the pages, pinch to zoom.
class ReportViewerScreen extends StatelessWidget {
  const ReportViewerScreen({super.key, required this.bytes, required this.fileName});
  final Uint8List bytes;
  final String fileName;

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: 'Report',
      actions: [
        HeaderIcon(
          icon: Icons.download_rounded,
          tooltip: 'Save to phone',
          onTap: () async {
            final saved = await FilePicker.saveFile(fileName: fileName, bytes: bytes, mimeType: 'application/pdf', dialogTitle: 'Save report');
            if (context.mounted) toast(context, saved == null ? 'Not saved.' : 'Report saved.');
          },
        ),
        HeaderIcon(
          icon: Icons.ios_share_rounded,
          tooltip: 'Share',
          onTap: () async {
            final dir = await getTemporaryDirectory();
            final f = File(p.join(dir.path, fileName));
            await f.writeAsBytes(bytes, flush: true);
            await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: 'Hysab Barabar report'));
          },
        ),
      ],
      body: PdfPreview(
        build: (format) async => bytes,
        useActions: false,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        allowPrinting: false,
        allowSharing: false,
        scrollViewDecoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest),
        pdfFileName: fileName,
      ),
    );
  }
}
